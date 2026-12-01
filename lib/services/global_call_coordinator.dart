import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/call_signal_model.dart';
import '../screens/dokter/konsultasi/dokter_video_call_screen.dart';
import '../screens/dokter/models/dokter_models.dart';
import '../screens/pasien/konsultasi/konsultasi_video_call_screen.dart';
import '../widgets/incoming_call_dialog.dart';
import 'firebase_realtime_service.dart';
import 'konsultasi_api_service.dart';
import 'navigation_service.dart';
import 'ringtone_player.dart';
import 'storage_service.dart';
import 'supabase_admin_service.dart';
import 'supabase_signaling_service.dart';

/// Koordinator Panggilan Video Global GIAT.
/// Memastikan Dokter maupun Pasien tetap menerima pop-up panggilan video masuk
/// meskipun sedang berada di halaman Beranda, Daftar Konsultasi, Jadwal, atau Profil
/// (tidak sedang membuka layar room chat), sekaligus mencegah duplikasi dialog
/// jika layar room chat sudah terbuka.
class GlobalCallCoordinator {
  GlobalCallCoordinator._();
  static final GlobalCallCoordinator instance = GlobalCallCoordinator._();

  bool get _isTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Timer? _pollTimer;
  String? _myRole;
  String? _resolvedUserId;
  bool _isChecking = false;
  bool _isDialogShowing = false;
  bool _isInVideoCall = false;
  String? _activeChatChannelKey;
  String? _activePartnerId;
  String? _activePartnerName;
  String? _activePartnerSpecialty;
  String? _activePartnerAvatarUrl;
  List<String>? _activeAllConsultationIds;
  String? _activeDialogSessionId;
  BuildContext? _activeDialogContext;
  final Set<String> _handledSessionIds = {};

  bool get isInVideoCall => _isInVideoCall;
  bool get isDialogShowing => _isDialogShowing;

  void setInVideoCall(bool value) {
    _isInVideoCall = value;
  }

  void markSessionHandled(String? sessionId) {
    if (sessionId != null && sessionId.trim().isNotEmpty) {
      _handledSessionIds.add(sessionId.trim());
    }
  }

  bool isSessionHandled(String? sessionId) {
    if (sessionId == null || sessionId.trim().isEmpty) return false;
    return _handledSessionIds.contains(sessionId.trim());
  }

  void registerActiveChatChannel(
    String? channelKey, {
    String? partnerId,
    String? partnerName,
    String? partnerSpecialty,
    String? partnerAvatarUrl,
    List<String>? allConsultationIds,
  }) {
    _activeChatChannelKey = channelKey;
    _activePartnerId = partnerId;
    _activePartnerName = partnerName;
    _activePartnerSpecialty = partnerSpecialty;
    _activePartnerAvatarUrl = partnerAvatarUrl;
    _activeAllConsultationIds = allConsultationIds;
  }

  void unregisterActiveChatChannel(String? channelKey) {
    if (channelKey == null || _activeChatChannelKey == channelKey) {
      _activeChatChannelKey = null;
      _activePartnerId = null;
      _activePartnerName = null;
      _activePartnerSpecialty = null;
      _activePartnerAvatarUrl = null;
      _activeAllConsultationIds = null;
    }
  }

  Future<void> start({required String role}) async {
    if (_isTest || kIsWeb) return;
    final cleanRole = role.toLowerCase().trim();
    if (cleanRole != 'pasien' && cleanRole != 'dokter') return;

    if (_pollTimer != null && _myRole == cleanRole) return;
    stop();

    _myRole = cleanRole;
    _resolvedUserId = null;

    _pollTimer = Timer.periodic(const Duration(milliseconds: 700), (_) {
      _checkIncomingCall();
    });
    unawaited(_checkIncomingCall());
  }

  void stop() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _myRole = null;
    _resolvedUserId = null;
    _isChecking = false;
    _activeChatChannelKey = null;
    _activePartnerId = null;
    _activePartnerName = null;
    _activePartnerSpecialty = null;
    _activePartnerAvatarUrl = null;
    _activeAllConsultationIds = null;
    _isDialogShowing = false;
    _activeDialogSessionId = null;
    _activeDialogContext = null;
  }

  Future<String?> _ensureUserId() async {
    if (_resolvedUserId != null && _resolvedUserId!.isNotEmpty) {
      return _resolvedUserId;
    }
    if (_myRole == 'dokter') {
      _resolvedUserId = await SupabaseAdminService.instance.resolveCurrentDokterId();
    } else if (_myRole == 'pasien') {
      _resolvedUserId = await SupabaseAdminService.instance.resolveCurrentPasienId();
    }
    if (_resolvedUserId == null || _resolvedUserId!.isEmpty) {
      final user = await StorageService().getUser();
      if (user != null && user.id.trim().isNotEmpty) {
        _resolvedUserId = user.id.trim();
      }
    }
    return _resolvedUserId;
  }

  Future<void> _checkIncomingCall() async {
    if (_isTest || _isChecking || _myRole == null || _isInVideoCall) return;
    _isChecking = true;

    try {
      final uid = await _ensureUserId();
      if (uid == null || uid.isEmpty) return;

      final row = await SupabaseSignalingService.instance.fetchIncomingCallForUser(
        myRole: _myRole!,
        myUserId: uid,
      );
      if (row == null) {
        _dismissStaleDialogIfNeeded(null);
        return;
      }

      final channelKey = (row['channel_key'] ?? '').toString();
      final consultationId = (row['id_konsultasi'] ?? '').toString();
      final payload = row['payload'] is Map
          ? Map<String, dynamic>.from(row['payload'] as Map)
          : <String, dynamic>{};

      final signal = CallSignalModel.fromMap(payload);
      final isDokter = _myRole == 'dokter';
      final partnerId = isDokter
          ? (row['id_pasien'] ?? '').toString()
          : (row['id_dokter'] ?? '').toString();

      handleRealtimeSignal(
        signal: signal,
        consultationId: consultationId,
        channelKey: channelKey,
        partnerId: partnerId,
        myRole: _myRole,
      );
    } finally {
      _isChecking = false;
    }
  }

  /// Single unified entry point for presenting & dismissing incoming call dialogs.
  /// Both the global 700ms poll and any active chat-room stream funnel through here,
  /// ensuring at most one dialog can ever appear across the entire app.
  void handleRealtimeSignal({
    required CallSignalModel signal,
    required String consultationId,
    String? channelKey,
    String? partnerId,
    String? myRole,
    BuildContext? fallbackContext,
  }) {
    final effectiveRole = (myRole ?? _myRole ?? '').toLowerCase().trim();
    if (effectiveRole != 'pasien' && effectiveRole != 'dokter') return;
    _myRole ??= effectiveRole;

    final status = signal.status.toLowerCase();
    final sessionId = signal.roomId.isNotEmpty
        ? signal.roomId
        : 'giat-webrtc-$consultationId';

    if (status == 'ended' || status == 'rejected') {
      if (sessionId.isNotEmpty) {
        _handledSessionIds.add(sessionId);
      }
      _dismissStaleDialogIfNeeded(sessionId);
      return;
    }

    if (status != 'ringing') return;

    // Abaikan panggilan keluar milik sendiri
    final callerRole = signal.callerRole.toLowerCase().trim();
    if (callerRole == effectiveRole) return;

    if (_isDialogShowing || _isInVideoCall) return;
    if (_handledSessionIds.contains(sessionId)) return;

    final navState = NavigationService.navigatorKey.currentState;
    final ctx = navState?.overlay?.context ??
        NavigationService.currentContext ??
        fallbackContext;
    if (ctx == null || !ctx.mounted) return;

    final matchesActiveChat = _activeChatChannelKey != null &&
        channelKey != null &&
        _activeChatChannelKey == channelKey;

    _showGlobalIncomingDialog(
      ctx: ctx,
      signal: signal,
      consultationId: consultationId,
      sessionId: sessionId,
      isDokter: effectiveRole == 'dokter',
      partnerId: partnerId ?? (matchesActiveChat ? (_activePartnerId ?? '') : ''),
      partnerNameHint: matchesActiveChat ? _activePartnerName : null,
      partnerSpecialtyHint: matchesActiveChat ? _activePartnerSpecialty : null,
      partnerAvatarHint: matchesActiveChat ? _activePartnerAvatarUrl : null,
      allConsultationIds: matchesActiveChat ? _activeAllConsultationIds : null,
    );
  }

  void _dismissStaleDialogIfNeeded(String? sessionId) {
    if (!_isDialogShowing) return;
    if (sessionId != null &&
        _activeDialogSessionId != null &&
        sessionId.isNotEmpty &&
        _activeDialogSessionId!.isNotEmpty &&
        sessionId != _activeDialogSessionId) {
      return;
    }
    RingtonePlayer().stop();
    final dCtx = _activeDialogContext;
    _isDialogShowing = false;
    _activeDialogSessionId = null;
    _activeDialogContext = null;
    if (dCtx != null && dCtx.mounted) {
      final nav = Navigator.maybeOf(dCtx);
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
    }
  }

  void _showGlobalIncomingDialog({
    required BuildContext ctx,
    required CallSignalModel signal,
    required String consultationId,
    required String sessionId,
    required bool isDokter,
    required String partnerId,
    String? partnerNameHint,
    String? partnerSpecialtyHint,
    String? partnerAvatarHint,
    List<String>? allConsultationIds,
  }) {
    _isDialogShowing = true;
    _activeDialogSessionId = sessionId;
    _handledSessionIds.add(sessionId);
    RingtonePlayer().playRingtone();

    final callerName = signal.callerName.isNotEmpty
        ? signal.callerName
        : (partnerNameHint != null && partnerNameHint.isNotEmpty)
            ? partnerNameHint
            : (isDokter ? 'Pasien GIAT' : 'Dokter GIAT');

    final callerRoleLabel = isDokter
        ? 'Pasien GIAT'
        : (partnerSpecialtyHint != null && partnerSpecialtyHint.isNotEmpty
            ? partnerSpecialtyHint
            : 'Dokter Konsultasi GIAT');

    final callerAvatar = partnerAvatarHint ?? '';

    showDialog(
      context: ctx,
      barrierDismissible: false,
      builder: (dialogCtx) {
        _activeDialogContext = dialogCtx;
        return IncomingCallDialog(
          callerName: callerName,
          callerRole: callerRoleLabel,
          callerAvatar: callerAvatar,
          onReject: () async {
            RingtonePlayer().stop();
            _isDialogShowing = false;
            _activeDialogSessionId = null;
            _activeDialogContext = null;
            _handledSessionIds.add(sessionId);
            if (dialogCtx.mounted && Navigator.of(dialogCtx).canPop()) {
              Navigator.of(dialogCtx).pop();
            }

            final user = await StorageService().getUser();
            unawaited(KonsultasiApiService().respondCallSignal(consultationId, 'reject'));
            await FirebaseRealtimeService().updateCallSignal(
              consultationId,
              CallSignalModel(
                status: 'rejected',
                callerId: user?.id ?? '',
                callerName: user?.nama ?? (isDokter ? 'Dokter' : 'Pasien'),
                callerRole: _myRole ?? 'dokter',
                roomId: sessionId,
              ),
              allConsultationIds: allConsultationIds,
              partnerId: partnerId.isNotEmpty ? partnerId : null,
            );
          },
          onAccept: () async {
            RingtonePlayer().stop();
            _isDialogShowing = false;
            _isInVideoCall = true;
            _activeDialogSessionId = null;
            _activeDialogContext = null;
            _handledSessionIds.add(sessionId);
            if (dialogCtx.mounted && Navigator.of(dialogCtx).canPop()) {
              Navigator.of(dialogCtx).pop();
            }

            final nav = NavigationService.navigatorKey.currentState ??
                Navigator.maybeOf(ctx);
            if (nav == null) {
              _isInVideoCall = false;
              return;
            }

            unawaited(() async {
              final user = await StorageService().getUser();
              unawaited(KonsultasiApiService().respondCallSignal(consultationId, 'accept'));
              await FirebaseRealtimeService().updateCallSignal(
                consultationId,
                CallSignalModel(
                  status: 'accepted',
                  callerId: user?.id ?? '',
                  callerName: user?.nama ?? (isDokter ? 'Dokter GIAT' : 'Pasien GIAT'),
                  callerRole: _myRole ?? 'dokter',
                  roomId: sessionId,
                ),
                allConsultationIds: allConsultationIds,
                partnerId: partnerId.isNotEmpty ? partnerId : null,
              );
            }());

            try {
              if (isDokter) {
                await nav.push(
                  MaterialPageRoute(
                    builder: (_) => DokterVideoCallScreen(
                      patientName: callerName,
                      specialty: DokterProfileState.instance.specialty,
                      patientAvatarUrl: callerAvatar,
                      consultationId: consultationId,
                      isCaller: false,
                      roomId: sessionId,
                      allConsultationIds: allConsultationIds,
                      partnerId: partnerId.isNotEmpty ? partnerId : null,
                    ),
                  ),
                );
              } else {
                await nav.push(
                  MaterialPageRoute(
                    builder: (_) => KonsultasiVideoCallScreen(
                      doctorName: callerName,
                      specialty: callerRoleLabel,
                      avatarUrl: callerAvatar,
                      consultationId: consultationId,
                      isCaller: false,
                      roomId: sessionId,
                      allConsultationIds: allConsultationIds,
                      partnerId: partnerId.isNotEmpty ? partnerId : null,
                    ),
                  ),
                );
              }
            } finally {
              _isInVideoCall = false;
            }
          },
        );
      },
    ).then((_) {
      _isDialogShowing = false;
      _activeDialogSessionId = null;
      _activeDialogContext = null;
    });
  }
}
