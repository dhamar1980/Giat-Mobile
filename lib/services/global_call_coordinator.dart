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
  bool _isDialogShowing = false;
  bool _isInVideoCall = false;
  String? _activeChatChannelKey;
  String? _activeDialogSessionId;
  final Set<String> _handledSessionIds = {};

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

  void registerActiveChatChannel(String? channelKey) {
    _activeChatChannelKey = channelKey;
  }

  void unregisterActiveChatChannel(String? channelKey) {
    if (channelKey == null || _activeChatChannelKey == channelKey) {
      _activeChatChannelKey = null;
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

    _pollTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) {
      _checkIncomingCall();
    });
    unawaited(_checkIncomingCall());
  }

  void stop() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _myRole = null;
    _resolvedUserId = null;
    _activeChatChannelKey = null;
    _isDialogShowing = false;
    _activeDialogSessionId = null;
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
    if (_isTest || _myRole == null || _isInVideoCall) return;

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
    final status = signal.status.toLowerCase();
    final sessionId = signal.roomId.isNotEmpty
        ? signal.roomId
        : (row['session_id'] ?? '').toString();

    if (status == 'ended' || status == 'rejected') {
      _dismissStaleDialogIfNeeded(sessionId);
      return;
    }

    if (status != 'ringing') return;

    // Jika room chat untuk pasangan ini sedang aktif terbuka, biarkan room chat yang menampilkan modal
    if (_activeChatChannelKey != null && _activeChatChannelKey == channelKey) {
      return;
    }
    if (_isDialogShowing || _isInVideoCall) return;
    if (sessionId.isNotEmpty && _handledSessionIds.contains(sessionId)) {
      return;
    }

    final navState = NavigationService.navigatorKey.currentState;
    final ctx = navState?.overlay?.context ?? NavigationService.currentContext;
    if (ctx == null || !ctx.mounted) return;

    _showGlobalIncomingDialog(
      ctx: ctx,
      signal: signal,
      consultationId: consultationId,
      channelKey: channelKey,
      idPasien: (row['id_pasien'] ?? '').toString(),
      idDokter: (row['id_dokter'] ?? '').toString(),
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
    final nav = NavigationService.navigatorKey.currentState;
    if (nav != null && nav.canPop()) {
      _isDialogShowing = false;
      _activeDialogSessionId = null;
      nav.pop();
    }
  }

  void _showGlobalIncomingDialog({
    required BuildContext ctx,
    required CallSignalModel signal,
    required String consultationId,
    required String channelKey,
    required String idPasien,
    required String idDokter,
  }) {
    final sessionId = signal.roomId.isNotEmpty
        ? signal.roomId
        : 'giat-webrtc-$consultationId';
    _isDialogShowing = true;
    _activeDialogSessionId = sessionId;
    RingtonePlayer().playRingtone();

    final isDokter = _myRole == 'dokter';
    final partnerId = isDokter ? idPasien : idDokter;
    final callerName = signal.callerName.isNotEmpty
        ? signal.callerName
        : (isDokter ? 'Pasien GIAT' : 'Dokter GIAT');

    showDialog(
      context: ctx,
      barrierDismissible: false,
      builder: (dialogCtx) => IncomingCallDialog(
        callerName: callerName,
        callerRole: isDokter ? 'Pasien GIAT' : 'Dokter Konsultasi GIAT',
        onReject: () async {
          RingtonePlayer().stop();
          _isDialogShowing = false;
          _activeDialogSessionId = null;
          _handledSessionIds.add(sessionId);
          Navigator.of(dialogCtx).pop();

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
            partnerId: partnerId,
          );
        },
        onAccept: () async {
          RingtonePlayer().stop();
          _isDialogShowing = false;
          _activeDialogSessionId = null;
          _handledSessionIds.add(sessionId);
          Navigator.of(dialogCtx).pop();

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
            partnerId: partnerId,
          );

          final nav = NavigationService.navigatorKey.currentState;
          if (nav == null) return;

          _isInVideoCall = true;
          if (isDokter) {
            await nav.push(
              MaterialPageRoute(
                builder: (_) => DokterVideoCallScreen(
                  patientName: callerName,
                  specialty: DokterProfileState.instance.specialty,
                  consultationId: consultationId,
                  isCaller: false,
                  roomId: sessionId,
                  partnerId: partnerId,
                ),
              ),
            );
          } else {
            await nav.push(
              MaterialPageRoute(
                builder: (_) => KonsultasiVideoCallScreen(
                  doctorName: callerName,
                  specialty: 'Dokter Konsultasi GIAT',
                  consultationId: consultationId,
                  isCaller: false,
                  roomId: sessionId,
                  partnerId: partnerId,
                ),
              ),
            );
          }
          _isInVideoCall = false;
        },
      ),
    ).then((_) {
      _isDialogShowing = false;
      _activeDialogSessionId = null;
    });
  }
}
