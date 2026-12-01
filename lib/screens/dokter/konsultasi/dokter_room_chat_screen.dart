import 'dart:async';
import 'package:giat/widgets/giat_background.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/dokter_models.dart';
import '../resep/dokter_review_resep_sheet.dart';
import 'dokter_video_call_screen.dart';
import '../../../models/user_model.dart';
import '../../../models/chat_message_model.dart';
import '../../../models/call_signal_model.dart';
import '../../../services/konsultasi_api_service.dart';
import '../../../services/firebase_realtime_service.dart';
import '../../../services/global_call_coordinator.dart';
import '../../../services/ringtone_player.dart';
import '../../../services/storage_service.dart';
import '../../../widgets/incoming_call_dialog.dart';
import '../../../widgets/typing_indicator_widget.dart';
import '../../../utils/time_utils.dart';
import '../../../services/supabase_admin_service.dart';
import '../../../config/api_config.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RUANG CHAT DOKTER-PASIEN (Realtime Chat & Video Call GIAT Telemedicine)
// ─────────────────────────────────────────────────────────────────────────────

class _ChatMessage {
  final String? id;
  final String sender; // 'doctor' | 'patient' | 'prescription'
  final String text;
  final String time;
  final List<DokterPrescriptionItem>? prescriptionItems;

  const _ChatMessage({
    this.id,
    required this.sender,
    required this.text,
    required this.time,
    this.prescriptionItems,
  });
}

class DokterRoomChatScreen extends StatefulWidget {
  final DokterPatient patient;
  final String? consultationId;
  final List<String>? allConsultationIds;
  final String? scheduledDate;
  final String? scheduledTime;
  final String? scheduledEndTime;
  final String? consultationStatus;

  const DokterRoomChatScreen({
    super.key,
    required this.patient,
    this.consultationId,
    this.allConsultationIds,
    this.scheduledDate,
    this.scheduledTime,
    this.scheduledEndTime,
    this.consultationStatus,
  });

  @override
  State<DokterRoomChatScreen> createState() => _DokterRoomChatScreenState();
}

class _DokterRoomChatScreenState extends State<DokterRoomChatScreen> {
  static const _darkGreen = Color(0xFF065A37);

  final TextEditingController _textCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  final KonsultasiApiService _apiService = KonsultasiApiService();
  final FirebaseRealtimeService _firebaseService = FirebaseRealtimeService();
  final RingtonePlayer _ringtonePlayer = RingtonePlayer();

  UserModel? _currentUser;
  StreamSubscription? _msgSub;
  StreamSubscription? _typingSub;
  StreamSubscription? _callSub;
  Timer? _typingDebounce;
  Timer? _scheduleWatchTimer;

  bool _isPatientTyping = false;
  bool _isIncomingCallModalShowing = false;
  bool _isInVideoCall = false;
  String? _registeredChannelKey;
  final Set<String> _handledCallSessionIds = {};

  late String _activeConsultationId;
  String get _consultationId => _activeConsultationId;

  List<String> _allConsultationIds = [];
  String? _scheduledDate;
  String? _scheduledTime;
  String? _scheduledEndTime;
  String? _consultationStatus;

  late List<_ChatMessage> _messages;

  ConsultationScheduleEvaluation get _scheduleEvaluation {
    final hasScheduleData = (_scheduledDate != null && _scheduledDate!.trim().isNotEmpty) ||
        (_scheduledTime != null && _scheduledTime!.trim().isNotEmpty) ||
        (_consultationStatus != null && _consultationStatus!.trim().isNotEmpty);
    if (!hasScheduleData) {
      return const ConsultationScheduleEvaluation(
        phase: ConsultationSchedulePhase.active,
        formattedDate: 'Jadwal Aktif',
        formattedTimeRange: 'Sesi Aktif',
      );
    }
    return TimeUtils.evaluateConsultationSchedule(
      tanggalKonsultasi: _scheduledDate,
      jamMulai: _scheduledTime,
      jamSelesai: _scheduledEndTime,
      status: _consultationStatus,
    );
  }

  bool get _isChatLocked => _scheduleEvaluation.isChatLocked;

  bool _isSystemNotification(
    String rawText, {
    String? tipe,
    String? senderRole,
  }) {
    final text = rawText.trim();
    if (text.isEmpty) return false;
    final lower = text.toLowerCase();
    final tipeLower = (tipe ?? '').toLowerCase().trim();
    final roleLower = (senderRole ?? '').toLowerCase().trim();

    if (tipeLower == 'system' ||
        tipeLower == 'notification' ||
        tipeLower == 'info' ||
        roleLower == 'system' ||
        roleLower == 'admin' ||
        roleLower == 'bot') {
      return true;
    }

    if (lower.contains('pembayaran midtrans berhasil') ||
        lower.contains('pembayaran berhasil dikonfirmasi') ||
        lower.contains('pembayaran konsultasi berhasil') ||
        lower.contains('sesi konsultasi telah aktif') ||
        lower.contains('sesi konsultasi telah dimulai') ||
        (lower.startsWith('pembayaran ') && lower.contains('berhasil'))) {
      return true;
    }

    return false;
  }

  bool _isAutoGeneratedChat(
    String rawText, {
    String? tipe,
    String? senderRole,
  }) {
    final text = rawText.trim();
    if (text.isEmpty) return true;
    if (_isSystemNotification(rawText, tipe: tipe, senderRole: senderRole)) {
      return false;
    }
    final lower = text.toLowerCase();
    final tipeLower = (tipe ?? '').toLowerCase().trim();

    if (tipeLower == 'auto') {
      return true;
    }

    if (tipeLower == 'prescription' ||
        lower.startsWith('resep obat elektronik') ||
        lower.startsWith('resep digital')) {
      return false;
    }

    if (lower == 'konsultasi keluhan kesehatan ginjal pasien giat' ||
        lower.startsWith('konsultasi dijadwalkan pada') ||
        lower.startsWith('halo, ada yang bisa saya bantu hari ini') ||
        lower ==
            'halo dok, saya ingin berkonsultasi mengenai hasil pemeriksaan ginjal saya.' ||
        lower ==
            'halo dokter, selamat sore. saya ingin konsultasi hasil tes kreatinin saya.' ||
        lower == 'halo dokter dari test backend') {
      return true;
    }

    return false;
  }

  @override
  void initState() {
    super.initState();
    _activeConsultationId = widget.consultationId ?? widget.patient.id;
    _allConsultationIds = [
      if (_activeConsultationId.isNotEmpty) _activeConsultationId,
      ...?widget.allConsultationIds?.where((id) => id.trim().isNotEmpty),
    ].toSet().toList();
    _scheduledDate = widget.scheduledDate;
    _scheduledTime = widget.scheduledTime;
    _scheduledEndTime = widget.scheduledEndTime;
    _consultationStatus = widget.consultationStatus;
    _messages = [];

    _scheduleWatchTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });

    _initSessionAndListeners();
  }

  Future<void> _initSessionAndListeners() async {
    _currentUser = await StorageService().getUser();
    _setupRealtimeListeners();
    _loadMessages();
  }

  Future<void> _loadMessages() async {
    try {
      // 0. Sinkronkan informasi jadwal & kumpulan ID konsultasi pasangan dokter-pasien dari Supabase
      try {
        final schedInfo = await SupabaseAdminService.instance.fetchConsultationScheduleInfo(_consultationId);
        if (schedInfo != null && mounted) {
          final latestId = (schedInfo['id'] ?? schedInfo['id_konsultasi'])?.toString().trim();
          final tgl = schedInfo['tanggal_konsultasi']?.toString();
          final jm = schedInfo['jam_mulai']?.toString();
          final js = schedInfo['jam_selesai']?.toString();
          final st = (schedInfo['status'] ?? schedInfo['status_konsultasi'])?.toString();
          final rawAllIds = (schedInfo['all_consultation_ids'] ?? '').toString();
          final incomingEval = TimeUtils.evaluateConsultationSchedule(
            tanggalKonsultasi: tgl,
            jamMulai: jm,
            jamSelesai: js,
            status: st,
          );
          final shouldApplySchedule = (latestId == null ||
                  latestId.isEmpty ||
                  latestId == _activeConsultationId) ||
              !incomingEval.isCompleted ||
              _scheduleEvaluation.isCompleted;
          if (shouldApplySchedule) {
            if (latestId != null && latestId.isNotEmpty && latestId != _activeConsultationId) {
              _activeConsultationId = latestId;
              if (!_allConsultationIds.contains(latestId)) {
                _allConsultationIds.add(latestId);
              }
            }
            if (tgl != null && tgl.trim().isNotEmpty) {
              _scheduledDate = tgl;
            }
            if (jm != null && jm.trim().isNotEmpty) {
              _scheduledTime = jm;
            }
            if (js != null && js.trim().isNotEmpty) {
              _scheduledEndTime = js;
            }
            if (st != null && st.trim().isNotEmpty) {
              _consultationStatus = st;
            }
          }
          if (rawAllIds.isNotEmpty) {
            for (final part in rawAllIds.split(',')) {
              final p = part.trim();
              if (p.isNotEmpty && !_allConsultationIds.contains(p)) {
                _allConsultationIds.add(p);
              }
            }
          }
          setState(() {});
        }
      } catch (_) {}

      // 1. Tandai pesan dari pasien sebagai telah dibaca oleh dokter di Supabase
      try {
        final myId = _currentUser?.id?.toString();
        await SupabaseAdminService.instance.markConsultationMessagesAsRead(
          _consultationId,
          readerId: myId,
        );
      } catch (_) {}

      final List<_ChatMessage> loaded = [];
      final Set<String> loadedIds = {};

      final res = await _apiService.getMessages(_consultationId);
      if (res.success && res.data != null && res.data!.isNotEmpty) {
        for (var item in res.data!) {
          if (item is Map) {
            final senderRole = (item['sender_role'] ?? item['role'] ?? '').toString().toLowerCase();
            final tipe = (item['tipe'] ?? item['type'] ?? '').toString();
            final text = (item['pesan'] ?? item['message'] ?? item['text'] ?? '').toString();
            if (_isAutoGeneratedChat(
              text,
              tipe: tipe,
              senderRole: senderRole,
            )) {
              continue;
            }

            final isSystem = _isSystemNotification(
              text,
              tipe: tipe,
              senderRole: senderRole,
            );
            final senderId = (item['id_sender'] ?? item['sender_id'] ?? '').toString();
            final myId = _currentUser?.id?.toString() ?? '';
            final id = (item['id'] ?? item['id_pesan'] ?? '').toString();

            final bool isDoctor = !isSystem &&
                ((senderRole == 'dokter') ||
                    (myId.isNotEmpty && senderId.isNotEmpty && senderId == myId));
            final senderKey = isSystem ? 'system' : (isDoctor ? 'doctor' : 'patient');
            final time = TimeUtils.formatChatTime(item['created_at']);

            if (id.isNotEmpty) loadedIds.add(id);
            final chatMsg = _ChatMessage(
              id: id,
              sender: senderKey,
              text: text,
              time: time,
            );
            if (isSystem) {
              loaded.insert(0, chatMsg);
            } else {
              loaded.add(chatMsg);
            }
          }
        }
      }

      final idsToFetch = <String>{
        ..._allConsultationIds.where((id) => id.trim().isNotEmpty),
        _consultationId,
      }.toList();
      final List<ChatMessage> fbMessages = [];
      for (final cId in idsToFetch) {
        final msgs = await _firebaseService.fetchMessagesDirectly(cId);
        fbMessages.addAll(msgs);
      }
      fbMessages.sort((a, b) => a.createdAt.compareTo(b.createdAt));

      for (var fbMsg in fbMessages) {
        if (_isAutoGeneratedChat(
          fbMsg.pesan,
          tipe: fbMsg.tipe,
          senderRole: fbMsg.senderRole,
        )) {
          continue;
        }
        final isSystem = _isSystemNotification(
          fbMsg.pesan,
          tipe: fbMsg.tipe,
          senderRole: fbMsg.senderRole,
        );
        final isDoctor = !isSystem &&
            ((fbMsg.senderRole.toLowerCase() == 'dokter') ||
                (_currentUser != null &&
                    fbMsg.idSender.isNotEmpty &&
                    fbMsg.idSender == _currentUser!.id.toString()));
        final senderKey = isSystem ? 'system' : (isDoctor ? 'doctor' : 'patient');

        final bool alreadyExists = (fbMsg.id.isNotEmpty && loadedIds.contains(fbMsg.id)) ||
            loaded.any((m) => m.text == fbMsg.pesan);

        if (!alreadyExists) {
          if (fbMsg.id.isNotEmpty) loadedIds.add(fbMsg.id);
          final timeStr = TimeUtils.formatChatTime(fbMsg.createdAt);

          final chatMsg = _ChatMessage(
            id: fbMsg.id,
            sender: senderKey,
            text: fbMsg.pesan,
            time: timeStr,
          );
          if (isSystem) {
            loaded.insert(0, chatMsg);
          } else {
            loaded.add(chatMsg);
          }
        }
      }

      // 3. Muat resep obat elektronik real jika sudah diterbitkan untuk konsultasi / pasien ini
      try {
        final rx = await SupabaseAdminService.instance.fetchResepForKonsultasi(
          _consultationId,
          patientId: widget.patient.id,
        );
        if (rx != null) {
          final rawItems = rx['items'] as List<dynamic>? ?? [];
          final List<DokterPrescriptionItem> items = rawItems.map<DokterPrescriptionItem>((it) {
            return DokterPrescriptionItem(
              id: (it['id'] ?? 'item_${DateTime.now().millisecondsSinceEpoch}').toString(),
              medicineName: (it['nama_obat'] ?? 'Obat').toString(),
              dose: (it['dosis'] ?? '-').toString(),
              frequency: (it['aturan_pakai'] ?? '3x1').toString(),
              quantity: (it['jumlah'] ?? 1).toString(),
              duration: '3 hari',
              usageTime: (it['waktu_penggunaan'] ?? 'Sesudah Makan').toString(),
              specialNotes: (it['catatan_khusus'] ?? '').toString(),
            );
          }).toList();

          final timeStr = TimeUtils.formatChatTime(rx['updated_at'] ?? rx['created_at']);
          final rxId = 'rx_${rx['id'] ?? rx['id_resep']}';

          // Bersihkan pesan plain-text placeholder resep jika ada dari backend/firebase
          loaded.removeWhere((m) =>
              m.sender != 'prescription' &&
              (m.text.startsWith('Resep Obat Elektronik Diterbitkan') ||
                  m.text.startsWith('Resep Digital Diterbitkan')));

          final existingIdx = loaded.indexWhere((m) => m.sender == 'prescription' || m.id == rxId);
          final rxCardMsg = _ChatMessage(
            id: rxId,
            sender: 'prescription',
            text: 'Resep Obat Elektronik Diterbitkan',
            time: timeStr,
            prescriptionItems: items,
          );

          if (existingIdx != -1) {
            loaded[existingIdx] = rxCardMsg;
          } else {
            loaded.add(rxCardMsg);
          }
        }
      } catch (e) {
        debugPrint('⚠️ Error fetchResepForKonsultasi in room chat: $e');
      }

      if (mounted && loaded.isNotEmpty) {
        setState(() {
          _messages = loaded;
        });
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint('⚠️ Error _loadMessages (Doctor): $e');
    }
  }

  Future<void> _loadPrescriptionCardRealtime() async {
    try {
      final rx = await SupabaseAdminService.instance.fetchResepForKonsultasi(
        _consultationId,
        patientId: widget.patient.id,
      );
      if (rx != null && mounted) {
        final rawItems = rx['items'] as List<dynamic>? ?? [];
        final List<DokterPrescriptionItem> items = rawItems.map<DokterPrescriptionItem>((it) {
          return DokterPrescriptionItem(
            id: (it['id'] ?? 'item_${DateTime.now().millisecondsSinceEpoch}').toString(),
            medicineName: (it['nama_obat'] ?? 'Obat').toString(),
            dose: (it['dosis'] ?? '-').toString(),
            frequency: (it['aturan_pakai'] ?? '3x1').toString(),
            quantity: (it['jumlah'] ?? 1).toString(),
            duration: '3 hari',
            usageTime: (it['waktu_penggunaan'] ?? 'Sesudah Makan').toString(),
            specialNotes: (it['catatan_khusus'] ?? '').toString(),
          );
        }).toList();

        final timeStr = TimeUtils.formatChatTime(rx['updated_at'] ?? rx['created_at']);
        final rxId = 'rx_${rx['id'] ?? rx['id_resep']}';

        setState(() {
          _messages.removeWhere((m) =>
              m.sender == 'prescription' ||
              (m.text.startsWith('Resep Obat Elektronik Diterbitkan') ||
                  m.text.startsWith('Resep Digital Diterbitkan')));
          _messages.add(_ChatMessage(
            id: rxId,
            sender: 'prescription',
            text: 'Resep Obat Elektronik Diterbitkan',
            time: timeStr,
            prescriptionItems: items,
          ));
        });
        _scrollToBottom();
      }
    } catch (_) {}
  }

  void _setupRealtimeListeners() {
    // 1. Mendengarkan pesan realtime dari Firebase (<100ms)
    _msgSub = _firebaseService.listenMessages(_consultationId).listen((ChatMessage msg) {
      if (!mounted) return;
      if (_isAutoGeneratedChat(
        msg.pesan,
        tipe: msg.tipe,
        senderRole: msg.senderRole,
      )) {
        return;
      }

      final isRx = (msg.tipe.toLowerCase() == 'prescription') ||
          msg.pesan.startsWith('Resep Obat Elektronik Diterbitkan') ||
          msg.pesan.startsWith('Resep Digital Diterbitkan');
      if (isRx) {
        _loadPrescriptionCardRealtime();
        return;
      }
      final isSystem = _isSystemNotification(
        msg.pesan,
        tipe: msg.tipe,
        senderRole: msg.senderRole,
      );
      final isDoctor = !isSystem &&
          ((msg.senderRole.toLowerCase() == 'dokter') ||
              (_currentUser != null &&
                  msg.idSender.isNotEmpty &&
                  msg.idSender == _currentUser!.id.toString()));
      final senderKey = isSystem ? 'system' : (isDoctor ? 'doctor' : 'patient');

      final exists = _messages.any((m) =>
          (m.id != null && msg.id.isNotEmpty && m.id == msg.id) ||
          ((m.id == null || m.id!.isEmpty || m.id!.startsWith('msg_')) &&
              m.text == msg.pesan &&
              m.sender == senderKey));

      if (!exists) {
        final timeStr = TimeUtils.formatChatTime(msg.createdAt);
        final chatMsg = _ChatMessage(
          id: msg.id,
          sender: senderKey,
          text: msg.pesan,
          time: timeStr,
        );

        setState(() {
          if (isSystem) {
            _messages.insert(0, chatMsg);
          } else {
            _messages.add(chatMsg);
          }
        });
        _scrollToBottom();
      }
    });

    // 2. Mendengarkan status pasien sedang mengetik
    _typingSub?.cancel();
    _typingSub = _firebaseService.listenTyping(_consultationId, 'pasien').listen((isTyping) {
      if (!mounted) return;
      setState(() {
        _isPatientTyping = isTyping;
      });
    });

    // 3. Mendengarkan Call Signaling (Supabase PG Canonical Channel + Firebase RTDB)
    unawaited(
      _firebaseService
          .resolveSignalingChannel(
        _consultationId,
        allConsultationIds: _allConsultationIds,
        partnerId: widget.patient.id,
        myRole: 'dokter',
      )
          .then((info) {
        if (!mounted) return;
        _registeredChannelKey = info.channelKey;
        GlobalCallCoordinator.instance.registerActiveChatChannel(info.channelKey);
      }),
    );

    _callSub?.cancel();
    _callSub = _firebaseService
        .listenCallSignaling(
      _consultationId,
      allConsultationIds: _allConsultationIds,
      partnerId: widget.patient.id,
      myRole: 'dokter',
    )
        .listen((signal) {
      if (!mounted || signal == null) return;

      final status = signal.status.toLowerCase();
      final callerRole = signal.callerRole.toLowerCase();
      final sid = signal.roomId;

      if (status == 'ringing' &&
          callerRole != 'dokter' &&
          !_isIncomingCallModalShowing &&
          !_isInVideoCall &&
          (sid.isEmpty ||
              (!_handledCallSessionIds.contains(sid) &&
                  !GlobalCallCoordinator.instance.isSessionHandled(sid)))) {
        _showIncomingCallModal(signal);
      } else if (status == 'ended' || status == 'rejected') {
        _ringtonePlayer.stop();
        if (_isIncomingCallModalShowing && Navigator.canPop(context)) {
          _isIncomingCallModalShowing = false;
          Navigator.pop(context);
        }
      }
    });
  }

  @override
  void dispose() {
    GlobalCallCoordinator.instance.unregisterActiveChatChannel(_registeredChannelKey);
    _scheduleWatchTimer?.cancel();
    _msgSub?.cancel();
    _typingSub?.cancel();
    _callSub?.cancel();
    _typingDebounce?.cancel();
    _ringtonePlayer.stop();
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onTextChanged(String text) {
    if (_isChatLocked) return;
    _apiService.sendTypingStatus(_consultationId, true);
    _firebaseService.updateTypingStatus(_consultationId, 'dokter', true);

    if (_typingDebounce?.isActive ?? false) _typingDebounce!.cancel();
    _typingDebounce = Timer(const Duration(seconds: 2), () {
      _apiService.sendTypingStatus(_consultationId, false);
      _firebaseService.updateTypingStatus(_consultationId, 'dokter', false);
    });
  }

  void _sendMessage() async {
    if (_isChatLocked) return;
    final text = _textCtrl.text.trim();
    if (text.isEmpty) return;
    _textCtrl.clear();

    _typingDebounce?.cancel();
    _apiService.sendTypingStatus(_consultationId, false);
    _firebaseService.updateTypingStatus(_consultationId, 'dokter', false);

    final now = DateTime.now();
    final timeStr = TimeUtils.formatChatTime(now);
    final formattedCreatedAt = DateTime.now().toUtc().toIso8601String();
    final tempMsgId = 'msg_${DateTime.now().millisecondsSinceEpoch}';

    setState(() {
      _messages.add(_ChatMessage(
        id: tempMsgId,
        sender: 'doctor',
        text: text,
        time: timeStr,
      ));
    });
    _scrollToBottom();

    final myId = _currentUser?.id?.toString() ?? '1';
    final myName = _currentUser?.nama.isNotEmpty == true ? _currentUser!.nama : 'Dokter GIAT';

    // 1. Langsung push ke Firebase RTDB (<100ms sync)
    final chatMsg = ChatMessage(
      id: tempMsgId,
      idSender: myId,
      senderName: myName,
      senderRole: 'dokter',
      pesan: text,
      tipe: 'text',
      createdAt: formattedCreatedAt,
    );
    await _firebaseService.pushMessage(_consultationId, chatMsg);

    // 2. Kirim pesan ke API backend Laravel (audit log, validasi & persistensi DB relasional)
    try {
      final res = await _apiService.sendMessage(_consultationId, pesan: text);
      if (res.success && res.data != null) {
        final serverId = res.data!['id'] ?? res.data!['id_pesan'];
        if (serverId != null && mounted) {
          final idx = _messages.indexWhere((m) => m.id == tempMsgId);
          if (idx != -1) {
            _messages[idx] = _ChatMessage(
              id: serverId.toString(),
              sender: 'doctor',
              text: text,
              time: timeStr,
            );
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ Gagal simpan pesan ke REST API: $e');
    }
  }

  Future<void> _startOutgoingCall() async {
    if (_isChatLocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_scheduleEvaluation.lockBannerSubtitle),
          backgroundColor: const Color(0xFFD97706),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }
    if (_isInVideoCall) return;

    final roomId = 'giat-webrtc-$_consultationId-${DateTime.now().millisecondsSinceEpoch}';
    unawaited(_apiService.startVideoCall(_consultationId));

    await _firebaseService.clearWebRtcRoom(
      _consultationId,
      allConsultationIds: _allConsultationIds,
      partnerId: widget.patient.id,
      myRole: 'dokter',
    );
    await _firebaseService.updateCallSignal(
      _consultationId,
      CallSignalModel(
        status: 'ringing',
        callerId: _currentUser?.id?.toString() ?? '1',
        callerName: _currentUser?.nama ?? 'Dokter GIAT',
        callerRole: 'dokter',
        roomId: roomId,
      ),
      allConsultationIds: _allConsultationIds,
      partnerId: widget.patient.id,
    );

    if (!mounted) return;
    _isInVideoCall = true;
    GlobalCallCoordinator.instance.setInVideoCall(true);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DokterVideoCallScreen(
          patientName: widget.patient.name,
          specialty: DokterProfileState.instance.specialty,
          patientAvatarUrl: ApiConfig.resolveImageUrl(widget.patient.avatarUrl ?? ''),
          consultationId: _consultationId,
          isCaller: true,
          roomId: roomId,
          allConsultationIds: _allConsultationIds,
          partnerId: widget.patient.id,
        ),
      ),
    );
    GlobalCallCoordinator.instance.setInVideoCall(false);
    _isInVideoCall = false;
  }

  void _showIncomingCallModal(CallSignalModel signal) {
    _isIncomingCallModalShowing = true;
    _ringtonePlayer.playRingtone();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => IncomingCallDialog(
        callerName: signal.callerName.isNotEmpty ? signal.callerName : widget.patient.name,
        callerRole: 'Pasien GIAT',
        callerAvatar: ApiConfig.resolveImageUrl(widget.patient.avatarUrl ?? ''),
        onReject: () async {
          _ringtonePlayer.stop();
          _isIncomingCallModalShowing = false;
          if (signal.roomId.isNotEmpty) {
            _handledCallSessionIds.add(signal.roomId);
            GlobalCallCoordinator.instance.markSessionHandled(signal.roomId);
          }
          Navigator.pop(ctx);
          unawaited(_apiService.respondCallSignal(_consultationId, 'reject'));
          await _firebaseService.updateCallSignal(
            _consultationId,
            CallSignalModel(
              status: 'rejected',
              callerId: _currentUser?.id?.toString() ?? '',
              callerName: _currentUser?.nama ?? 'Dokter',
              callerRole: 'dokter',
              roomId: signal.roomId,
            ),
            allConsultationIds: _allConsultationIds,
            partnerId: widget.patient.id,
          );
        },
        onAccept: () async {
          _ringtonePlayer.stop();
          _isIncomingCallModalShowing = false;
          if (signal.roomId.isNotEmpty) {
            _handledCallSessionIds.add(signal.roomId);
            GlobalCallCoordinator.instance.markSessionHandled(signal.roomId);
          }
          Navigator.pop(ctx);
          unawaited(_apiService.respondCallSignal(_consultationId, 'accept'));

          final roomId = signal.roomId.isNotEmpty
              ? signal.roomId
              : 'giat-webrtc-$_consultationId';
          await _firebaseService.updateCallSignal(
            _consultationId,
            CallSignalModel(
              status: 'accepted',
              callerId: _currentUser?.id?.toString() ?? '',
              callerName: _currentUser?.nama ?? 'Dokter GIAT',
              callerRole: 'dokter',
              roomId: roomId,
            ),
            allConsultationIds: _allConsultationIds,
            partnerId: widget.patient.id,
          );

          if (!mounted) return;
          _isInVideoCall = true;
          GlobalCallCoordinator.instance.setInVideoCall(true);
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DokterVideoCallScreen(
                patientName: widget.patient.name,
                specialty: DokterProfileState.instance.specialty,
                patientAvatarUrl: ApiConfig.resolveImageUrl(widget.patient.avatarUrl ?? ''),
                consultationId: _consultationId,
                isCaller: false,
                roomId: roomId,
                allConsultationIds: _allConsultationIds,
                partnerId: widget.patient.id,
              ),
            ),
          );
          GlobalCallCoordinator.instance.setInVideoCall(false);
          _isInVideoCall = false;
        },
      ),
    ).then((_) {
      _isIncomingCallModalShowing = false;
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(0.0);
      }
    });
  }

  void _openPrescriptionModal() async {
    final publishedItems = await Navigator.of(context).push<List<DokterPrescriptionItem>>(
      MaterialPageRoute(
        builder: (_) => DokterReviewResepScreen(
          patient: widget.patient,
          consultationId: _activeConsultationId,
        ),
      ),
    );

    if (publishedItems != null && publishedItems.isNotEmpty && mounted) {
      final timeStr = TimeUtils.formatChatTime(DateTime.now());
      final rxTempId = 'rx_${DateTime.now().millisecondsSinceEpoch}';

      setState(() {
        _messages.removeWhere((m) =>
            m.sender == 'prescription' ||
            m.text.startsWith('Resep Obat Elektronik Diterbitkan') ||
            m.text.startsWith('Resep Digital Diterbitkan'));
        _messages.add(_ChatMessage(
          id: rxTempId,
          sender: 'prescription',
          text: 'Resep Obat Elektronik Diterbitkan',
          time: timeStr,
          prescriptionItems: publishedItems,
        ));
      });
      _scrollToBottom();

      final itemsSummary = publishedItems.map((p) => '${p.medicineName} (${p.quantity})').join(', ');
      final myId = _currentUser?.id?.toString() ?? '1';
      final myName = _currentUser?.nama.isNotEmpty == true ? _currentUser!.nama : 'Dokter GIAT';

      // 1. Kirim pesan realtime ke Firebase RTDB (<100ms sync)
      try {
        final chatMsg = ChatMessage(
          id: rxTempId,
          idSender: myId,
          senderName: myName,
          senderRole: 'dokter',
          pesan: 'Resep Obat Elektronik Diterbitkan: $itemsSummary',
          tipe: 'prescription',
          createdAt: DateTime.now().toUtc().toIso8601String(),
        );
        await _firebaseService.pushMessage(_consultationId, chatMsg);
      } catch (_) {}

      // 2. Kirim pesan sinyal ke API backend
      try {
        await _apiService.sendMessage(
          _consultationId,
          pesan: 'Resep Obat Elektronik Diterbitkan: $itemsSummary',
          tipe: 'prescription',
        );
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.patient;
    final List<Widget> chronologicalItems = [
      // "Hari Ini" Date Badge (Sesuai Desain Room Chat Pasien)
      Center(
        child: Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF1E293B), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            'Hari Ini',
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
            ),
          ),
        ),
      ),

      // Messages
      ..._messages.map((msg) {
        if (msg.sender == 'system') {
          return _buildSystemNotificationCard(msg);
        }
        if (msg.sender == 'prescription') {
          return _buildPrescriptionMessageCard(msg);
        }
        final isDoctor = msg.sender == 'doctor';
        return isDoctor
            ? _buildDoctorMessageBubble(msg)
            : _buildPatientMessageBubble(msg, p.initials);
      }),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FF),
      body: Stack(
        children: [
          // ── Background Topography (Identik dengan Room Chat Pasien) ──
          Positioned.fill(
            child: CustomPaint(
              painter: _ChatTopographyPainter(),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // ── Custom Header / App Bar ──
                _buildHeaderBar(p),

                // ── Message List (Langsung menampilkan chat terbaru di bawah tanpa scroll dari atas) ──
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ListView(
                      controller: _scrollCtrl,
                      reverse: true,
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      children: chronologicalItems.reversed.toList(),
                    ),
                  ),
                ),

                // Indikator Pasien Sedang Mengetik
                if (_isPatientTyping)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TypingIndicatorWidget(partnerName: p.name),
                  ),

                // ── Bottom Chat Input Bar (Identik dengan Room Chat Pasien) ──
                _buildInputBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // CUSTOM APP BAR / HEADER (Identik dengan Desain Pasien, Hanya Video Call)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildHeaderBar(DokterPatient p) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Tombol Kembali Berbentuk Pill Hijau
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: _darkGreen, width: 1.2),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.arrow_back_rounded, size: 16, color: _darkGreen),
                  const SizedBox(width: 4),
                  Text(
                    'Kembali',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _darkGreen,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(width: 10),

          // Avatar Pasien & Detail
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: p.avatarUrl != null && p.avatarUrl!.isNotEmpty
                        ? Image.network(
                            ApiConfig.resolveImageUrl(p.avatarUrl!),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Center(
                              child: Text(
                                p.initials,
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w800,
                                  color: _darkGreen,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          )
                        : Center(
                            child: Text(
                              p.initials,
                              style: GoogleFonts.inter(
                                fontWeight: FontWeight.w800,
                                color: _darkGreen,
                                fontSize: 15,
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        '${p.gender}, ${p.age} thn • Pasien',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFF22C55E),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Online Sekarang',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF16A34A),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Tombol Video Call (Hanya Video Call, Tanpa Telepon Suara)
          GestureDetector(
            onTap: _startOutgoingCall,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Center(
                child: Icon(
                  Icons.videocam_outlined,
                  size: 24,
                  color: _darkGreen,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showEditConsultationIdDialog() {
    final ctrl = TextEditingController(text: _activeConsultationId);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.tune_rounded, color: _darkGreen, size: 20),
            const SizedBox(width: 8),
            Text(
              'Ganti Consultation ID',
              style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ID sesi konsultasi saat ini:',
              style: GoogleFonts.inter(fontSize: 12.5, color: const Color(0xFF64748B)),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              style: GoogleFonts.jetBrainsMono(fontSize: 12),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                hintText: 'Contoh UUID: 2940f5ab-...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _darkGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              final newId = ctrl.text.trim();
              if (newId.isNotEmpty && newId != _activeConsultationId) {
                Navigator.pop(ctx);
                setState(() {
                  _activeConsultationId = newId;
                });
                _msgSub?.cancel();
                _typingSub?.cancel();
                _callSub?.cancel();
                _setupRealtimeListeners();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('ID Konsultasi diganti ke: $_activeConsultationId'),
                    backgroundColor: _darkGreen,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              } else {
                Navigator.pop(ctx);
              }
            },
            child: const Text('Terapkan'),
          ),
        ],
      ),
    );
  }


  // ───────────────────────────────────────────────────────────────────────────
  // SYSTEM NOTIFICATION CARD (Centered Info Banner — Bukan Chat Pasien/Dokter)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildSystemNotificationCard(_ChatMessage msg) {
    final text = msg.text.trim();
    final time = msg.time.trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFA7F3D0), width: 1.1),
          boxShadow: [
            BoxShadow(
              color: _darkGreen.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: const Color(0xFFD1FAE5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.verified_rounded,
                size: 18,
                color: Color(0xFF059669),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Pemberitahuan Sistem • Sesi Aktif',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _darkGreen,
                          ),
                        ),
                      ),
                      if (time.isNotEmpty)
                        Text(
                          time,
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF047857),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    text,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1E293B),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // DOCTOR MESSAGE BUBBLE (Right Aligned - Hijau Tua Sesuai Pasien Chat Sisi Kanan)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildDoctorMessageBubble(_ChatMessage msg) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 290),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _darkGreen,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
            boxShadow: [
              BoxShadow(
                color: _darkGreen.withValues(alpha: 0.25),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                msg.text,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  const Spacer(),
                  Text(
                    msg.time,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.done_all_rounded, size: 14, color: Color(0xFF67E8F9)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // PATIENT MESSAGE BUBBLE (Left Aligned - Mint Lembut Sesuai Pasien Chat Sisi Kiri)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildPatientMessageBubble(_ChatMessage msg, String patientInitials) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Mini Patient Avatar Photo or Inisial
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: (widget.patient.avatarUrl != null && widget.patient.avatarUrl!.isNotEmpty)
                ? Image.network(
                    ApiConfig.resolveImageUrl(widget.patient.avatarUrl!),
                    width: 34,
                    height: 34,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF86EFAC), width: 1),
                      ),
                      child: Center(
                        child: Text(
                          patientInitials,
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _darkGreen,
                          ),
                        ),
                      ),
                    ),
                  )
                : Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF86EFAC), width: 1),
                    ),
                    child: Center(
                      child: Text(
                        patientInitials,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _darkGreen,
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 8),

          // Bubble Mint
          Flexible(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 280),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F8F5),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                  bottomLeft: Radius.circular(4),
                ),
                border: Border.all(color: const Color(0xFF86EFAC), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    msg.text,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF0F172A),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      const Spacer(),
                      Text(
                        msg.time,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.done_all_rounded, size: 14, color: Color(0xFF0284C7)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // RESEP DIGITAL MESSAGE CARD
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildPrescriptionMessageCard(_ChatMessage msg) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF10B981), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF10B981).withValues(alpha: 0.12),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.receipt_long_rounded, color: _darkGreen, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Resep Digital Diterbitkan',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'Diberikan oleh Dr. Andi Pratama',
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 20, color: Color(0xFFE2E8F0)),
              if (msg.prescriptionItems != null)
                ...msg.prescriptionItems!.map((item) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.check_circle_rounded, size: 16, color: _darkGreen),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${item.medicineName} (${item.quantity}) - ${item.frequency}',
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Text(
                    'Terkirim ke Pasien di Menu Resep Dokter',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: _darkGreen,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // BOTTOM INPUT BAR (Dengan Kunci Jadwal Otomatis di Luar Hari & Jam Konsultasi)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildInputBar() {
    final eval = _scheduleEvaluation;
    if (eval.isChatLocked) {
      final isWaiting = eval.isWaiting;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isWaiting ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
          border: Border(
            top: BorderSide(
              color: isWaiting ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0),
              width: 1.2,
            ),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isWaiting ? const Color(0xFFFEF3C7) : const Color(0xFFE2E8F0),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isWaiting ? Icons.schedule_rounded : Icons.lock_outline_rounded,
                size: 20,
                color: isWaiting ? const Color(0xFFD97706) : const Color(0xFF475569),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    eval.lockBannerTitle,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isWaiting ? const Color(0xFF92400E) : const Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    eval.lockBannerSubtitle,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: isWaiting ? const Color(0xFFB45309) : const Color(0xFF64748B),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Tombol Lampiran (+) untuk Resep Digital Dokter
          GestureDetector(
            onTap: _openPrescriptionModal,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: const Icon(
                Icons.add_rounded,
                size: 24,
                color: Color(0xFF475569),
              ),
            ),
          ),

          const SizedBox(width: 10),

          // Message Input Field Capsule
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(26),
              ),
              child: TextField(
                controller: _textCtrl,
                onChanged: _onTextChanged,
                onSubmitted: (_) => _sendMessage(),
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: const Color(0xFF0F172A),
                ),
                decoration: InputDecoration(
                  hintText: 'Ketik pesan...',
                  hintStyle: GoogleFonts.inter(
                    fontSize: 14,
                    color: const Color(0xFF94A3B8),
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
            ),
          ),

          const SizedBox(width: 10),

          // Send Button
          GestureDetector(
            onTap: _sendMessage,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _darkGreen,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: _darkGreen.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Center(
                child: Icon(
                  Icons.send_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CHAT TOPOGRAPHY BACKGROUND PAINTER
// ─────────────────────────────────────────────────────────────────────────────

class _ChatTopographyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    GiatBackgroundPainter.paintBackground(
      canvas,
      size,
      showGradient: false,
      showLines: true,
    );
    }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
