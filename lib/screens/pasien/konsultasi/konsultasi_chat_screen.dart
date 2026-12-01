import 'dart:async';
import 'package:giat/widgets/giat_background.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'konsultasi_video_call_screen.dart';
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
import '../obat/resep_dokter_screen.dart';
import '../../../services/supabase_admin_service.dart';
import '../../../config/api_config.dart';

// ─────────────────────────────────────────────────────────────────────────────
// KONSULTASI CHAT SCREEN (Realtime Chat & Video Call GIAT Telemedicine)
// ─────────────────────────────────────────────────────────────────────────────

class KonsultasiChatScreen extends StatefulWidget {
  final String consultationId;
  final String doctorName;
  final String specialty;
  final String avatarUrl;
  final List<String>? allConsultationIds;
  final String? scheduledDate;
  final String? scheduledTime;
  final String? scheduledEndTime;
  final String? consultationStatus;

  const KonsultasiChatScreen({
    super.key,
    required this.consultationId,
    this.doctorName = 'Dokter GIAT',
    this.specialty = 'Spesialis Ginjal & Hipertensi',
    this.avatarUrl = 'https://images.unsplash.com/photo-1622253692010-333f2da6031d?auto=format&fit=crop&q=80&w=300',
    this.allConsultationIds,
    this.scheduledDate,
    this.scheduledTime,
    this.scheduledEndTime,
    this.consultationStatus,
  });

  @override
  State<KonsultasiChatScreen> createState() => _KonsultasiChatScreenState();
}

class _KonsultasiChatScreenState extends State<KonsultasiChatScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  static const _darkGreen = Color(0xFF065A37);
  static const _patientBubbleGreen = Color(0xFF065A37);

  final KonsultasiApiService _apiService = KonsultasiApiService();
  final FirebaseRealtimeService _firebaseService = FirebaseRealtimeService();
  final RingtonePlayer _ringtonePlayer = RingtonePlayer();

  UserModel? _currentUser;
  late String _activeConsultationId;
  late String _doctorName;
  late String _specialty;
  late String _avatarUrl;
  bool _isLoadingMessages = true;

  List<String> _allConsultationIds = [];
  String? _scheduledDate;
  String? _scheduledTime;
  String? _scheduledEndTime;
  String? _consultationStatus;
  Timer? _scheduleWatchTimer;

  StreamSubscription? _msgSub;
  StreamSubscription? _typingSub;
  StreamSubscription? _callSub;
  Timer? _typingDebounce;

  bool _isDoctorTyping = false;
  bool _isIncomingCallModalShowing = false;
  bool _isInVideoCall = false;
  String? _registeredChannelKey;
  final Set<String> _handledCallSessionIds = {};

  String? _bookingIsiKonsultasi;
  late List<Map<String, dynamic>> _messages;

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

  /// Deteksi apakah pesan merupakan pemberitahuan sistem (konfirmasi pembayaran / sesi aktif)
  /// yang harus ditampilkan sebagai Card Pemberitahuan (bukan bubble chat dari dokter).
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

  /// Filter pesan otomatis dari booking/seeder agar room chat bersih
  /// dan hanya menampilkan pesan yang benar-benar diketik oleh pasien/dokter atau card pemberitahuan sistem.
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

    if (_bookingIsiKonsultasi != null &&
        _bookingIsiKonsultasi!.trim().isNotEmpty &&
        lower == _bookingIsiKonsultasi!.trim().toLowerCase()) {
      return true;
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
    _activeConsultationId = widget.consultationId.trim();
    _allConsultationIds = [
      if (_activeConsultationId.isNotEmpty) _activeConsultationId,
      ...?widget.allConsultationIds?.where((id) => id.trim().isNotEmpty),
    ].toSet().toList();
    _scheduledDate = widget.scheduledDate;
    _scheduledTime = widget.scheduledTime;
    _scheduledEndTime = widget.scheduledEndTime;
    _consultationStatus = widget.consultationStatus;

    _doctorName = widget.doctorName;
    _specialty = widget.specialty;
    _avatarUrl = ApiConfig.resolveImageUrl(widget.avatarUrl);
    if (_doctorName.toLowerCase().contains('realtime')) {
      _doctorName = 'dr. Budi Santoso, Sp.PD';
      _specialty = 'Dokter Spesialis Penyakit Dalam';
    }

    _messages = [];

    _scheduleWatchTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });

    _initSessionAndListeners();
  }

  Future<void> _initSessionAndListeners() async {
    _currentUser = await StorageService().getUser();

    // 1. Langsung pasang realtime stream listener ke Firebase RTDB seketika tanpa menunggu REST API
    _setupRealtimeListeners();

    // 2. Ambil pesan dari Firebase RTDB secara paralel (sangat cepat, <100ms)
    _loadMessagesFromFirebase();

    // 3. Sinkronkan dari backend REST API di background untuk riwayat & info dokter terbaru
    _loadMessagesFromBackend();

    // 4. Auto-detect jika consultationId masih default atau kosong
    if (_activeConsultationId == '1' || _activeConsultationId.isEmpty || _activeConsultationId == 'demo') {
      _autoDetectActiveConsultation();
    }
  }

  Future<void> _autoDetectActiveConsultation() async {
    try {
      final riwayatRes = await _apiService.getRiwayatPasien();
      if (riwayatRes.success && riwayatRes.data != null && riwayatRes.data!.isNotEmpty && mounted) {
        dynamic chosen;
        for (var item in riwayatRes.data!) {
          if (item is Map) {
            final status = (item['status'] ?? item['status_konsultasi'] ?? '').toString().toLowerCase();
            final statusBayar = (item['status_pembayaran'] ?? item['status_bayar'] ?? '').toString().toLowerCase();
            if ((status == 'berlangsung' || status == 'aktif') && statusBayar == 'lunas') {
              chosen = item;
              break;
            }
          }
        }
        chosen ??= riwayatRes.data!.first;

        if (chosen is Map) {
          final detectedId = (chosen['id'] ?? chosen['id_konsultasi'] ?? chosen['konsultasi_id'])?.toString();
          if (detectedId != null && detectedId.isNotEmpty && detectedId != _activeConsultationId) {
            _activeConsultationId = detectedId;
            debugPrint('🔄 Auto-switched to active consultation ID: $_activeConsultationId');

            final doc = chosen['dokter'];
            if (doc is Map) {
              String docNama = (doc['nama'] ?? doc['name'] ?? '').toString();
              String docSpec = (doc['spesialisasi'] ?? doc['specialty'] ?? '').toString();
              String rawDocAvatar = (doc['foto_profile'] ?? doc['foto_profil'] ?? '').toString();
              String docAvatar = ApiConfig.resolveImageUrl(rawDocAvatar);
              if (docNama.toLowerCase().contains('realtime')) {
                docNama = 'dr. Budi Santoso, Sp.PD';
                docSpec = 'Dokter Spesialis Penyakit Dalam';
              }
              if (docNama.isNotEmpty) _doctorName = docNama;
              if (docSpec.isNotEmpty) _specialty = docSpec;
              if (docAvatar.isNotEmpty) _avatarUrl = docAvatar;
            }

            if (mounted) setState(() {});
            _setupRealtimeListeners();
            _loadMessagesFromFirebase();
            _loadMessagesFromBackend();
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ Gagal auto-detect ID riwayat: $e');
    }
  }

  Future<void> _loadPrescriptionCardRealtime() async {
    try {
      final rx = await SupabaseAdminService.instance.fetchResepForKonsultasi(
        _activeConsultationId,
        patientId: _currentUser?.id?.toString(),
      );
      if (rx != null && mounted) {
        final timeStr = TimeUtils.formatChatTime(rx['updated_at'] ?? rx['created_at']);
        final rxId = 'rx_${rx['id'] ?? rx['id_resep']}';
        final rawItems = rx['items'] as List<dynamic>? ?? [];

        setState(() {
          _messages.removeWhere((m) =>
              m['sender'] == 'prescription' ||
              (m['text'] ?? '').toString().startsWith('Resep Obat Elektronik Diterbitkan'));
          _messages.add({
            'id': rxId,
            'sender': 'prescription',
            'text': 'Resep Obat Elektronik Diterbitkan',
            'time': timeStr,
            'items': rawItems,
            'no_resep': rx['no_resep'] ?? 'RXP-GIAT',
          });
        });
        _scrollToBottom();
      }
    } catch (_) {}
  }

  void _setupRealtimeListeners() {
    if (_activeConsultationId.isEmpty) return;

    // 1. Mendengarkan pesan realtime dari Firebase (<100ms)
    _msgSub?.cancel();
    _msgSub = _firebaseService.listenMessages(_activeConsultationId).listen((ChatMessage msg) {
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
      final isMe = !isSystem &&
          ((msg.senderRole.toLowerCase() == 'pasien') ||
              (_currentUser != null &&
                  msg.idSender.isNotEmpty &&
                  msg.idSender == _currentUser!.id.toString()));
      final senderKey = isSystem ? 'system' : (isMe ? 'patient' : 'doctor');

      final exists = _messages.any((m) =>
          (m['id'] != null && msg.id.isNotEmpty && m['id'].toString() == msg.id) ||
          ((m['id'] == null ||
                  m['id'].toString().isEmpty ||
                  m['id'].toString().startsWith('msg_')) &&
              m['text'] == msg.pesan &&
              m['sender'] == senderKey));

      if (!exists) {
        if (_isLoadingMessages) {
          _isLoadingMessages = false;
        }
        final timeStr = TimeUtils.formatChatTime(msg.createdAt);
        final newMsg = {
          'id': msg.id,
          'sender': senderKey,
          'text': msg.pesan,
          'time': timeStr,
        };

        setState(() {
          if (isSystem) {
            _messages.insert(0, newMsg);
          } else {
            _messages.add(newMsg);
          }
        });
        _scrollToBottom();
      }
    });

    // 2. Mendengarkan status dokter sedang mengetik
    _typingSub?.cancel();
    _typingSub = _firebaseService.listenTyping(_activeConsultationId, 'dokter').listen((isTyping) {
      if (!mounted) return;
      setState(() {
        _isDoctorTyping = isTyping;
      });
    });

    // 3. Mendengarkan Call Signaling (Supabase PG Canonical Channel + Firebase RTDB)
    unawaited(
      _firebaseService
          .resolveSignalingChannel(
        _activeConsultationId,
        allConsultationIds: _allConsultationIds,
        myRole: 'pasien',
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
      _activeConsultationId,
      allConsultationIds: _allConsultationIds,
      myRole: 'pasien',
    )
        .listen((signal) {
      if (!mounted || signal == null) return;

      final status = signal.status.toLowerCase();
      final callerRole = signal.callerRole.toLowerCase();
      final sid = signal.roomId;

      if (status == 'ringing' &&
          callerRole != 'pasien' &&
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

  Future<void> _loadMessagesFromFirebase() async {
    if (_activeConsultationId.isEmpty) {
      if (mounted) setState(() => _isLoadingMessages = false);
      return;
    }
    try {
      final idsToFetch = <String>{
        ..._allConsultationIds.where((id) => id.trim().isNotEmpty),
        _activeConsultationId,
      }.toList();

      final List<ChatMessage> fbMessages = [];
      for (final cId in idsToFetch) {
        final msgs = await _firebaseService.fetchMessagesDirectly(cId);
        fbMessages.addAll(msgs);
      }
      fbMessages.sort((a, b) => a.createdAt.compareTo(b.createdAt));

      if (mounted && fbMessages.isNotEmpty) {
        final List<Map<String, dynamic>> loaded = [];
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
          final isMe = !isSystem &&
              ((fbMsg.senderRole.toLowerCase() == 'pasien') ||
                  (_currentUser != null &&
                      fbMsg.idSender.isNotEmpty &&
                      fbMsg.idSender == _currentUser!.id.toString()));
          final senderKey = isSystem ? 'system' : (isMe ? 'patient' : 'doctor');
          final timeStr = TimeUtils.formatChatTime(fbMsg.createdAt);
          final alreadyAdded = loaded.any((m) =>
              (fbMsg.id.isNotEmpty && m['id'] == fbMsg.id) ||
              (m['text'] == fbMsg.pesan && m['sender'] == senderKey));
          if (alreadyAdded) continue;

          final itemMap = {
            'id': fbMsg.id,
            'sender': senderKey,
            'text': fbMsg.pesan,
            'time': timeStr,
          };

          if (isSystem) {
            loaded.insert(0, itemMap);
          } else {
            loaded.add(itemMap);
          }
        }
        setState(() {
          _messages = loaded;
          _isLoadingMessages = false;
        });
        _scrollToBottom();
      } else if (mounted) {
        setState(() {
          _isLoadingMessages = false;
        });
      }
    } catch (e) {
      debugPrint('⚠️ Error _loadMessagesFromFirebase: $e');
      if (mounted) setState(() => _isLoadingMessages = false);
    }
  }

  Future<void> _loadMessagesFromBackend() async {
    if (_activeConsultationId.isEmpty) return;
    try {
      final res = await _apiService.getConsultationChatDetail(_activeConsultationId);
      if (res.success && res.data != null && mounted) {
        // 1. Sesuaikan info dokter & jadwal konsultasi jika tersedia di respon konsultasi
        final konsultasi = res.data!['konsultasi'];
        if (konsultasi is Map) {
          final rawIsi = (konsultasi['isi_konsultasi'] ?? konsultasi['keluhan'] ?? konsultasi['keluhan_awal'] ?? '').toString().trim();
          if (rawIsi.isNotEmpty) {
            _bookingIsiKonsultasi = rawIsi;
            // Hapus jika pesan otomatis dari isi_konsultasi sempat termuat dari Firebase
            _messages.removeWhere(
              (m) => _isAutoGeneratedChat((m['text'] ?? '').toString()),
            );
          }
          final latestId = (konsultasi['id'] ?? konsultasi['id_konsultasi'])?.toString().trim();
          final tgl = konsultasi['tanggal_konsultasi']?.toString();
          final jm = konsultasi['jam_mulai']?.toString();
          final js = konsultasi['jam_selesai']?.toString();
          final st = (konsultasi['status'] ?? konsultasi['status_konsultasi'])?.toString();
          final rawAllIds = (konsultasi['all_consultation_ids'] ?? '').toString();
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
          bool scheduleUpdated = false;
          if (shouldApplySchedule) {
            if (latestId != null && latestId.isNotEmpty && latestId != _activeConsultationId) {
              _activeConsultationId = latestId;
              if (!_allConsultationIds.contains(latestId)) {
                _allConsultationIds.add(latestId);
              }
              scheduleUpdated = true;
            }
            if (tgl != null && tgl.trim().isNotEmpty && tgl != _scheduledDate) {
              _scheduledDate = tgl;
              scheduleUpdated = true;
            }
            if (jm != null && jm.trim().isNotEmpty && jm != _scheduledTime) {
              _scheduledTime = jm;
              scheduleUpdated = true;
            }
            if (js != null && js.trim().isNotEmpty && js != _scheduledEndTime) {
              _scheduledEndTime = js;
              scheduleUpdated = true;
            }
            if (st != null && st.trim().isNotEmpty && st != _consultationStatus) {
              _consultationStatus = st;
              scheduleUpdated = true;
            }
          }
          if (rawAllIds.isNotEmpty) {
            bool addedNewId = false;
            for (final part in rawAllIds.split(',')) {
              final p = part.trim();
              if (p.isNotEmpty && !_allConsultationIds.contains(p)) {
                _allConsultationIds.add(p);
                addedNewId = true;
              }
            }
            if (addedNewId) {
              _loadMessagesFromFirebase();
            }
          }
          if (scheduleUpdated && mounted) {
            setState(() {});
          }
          if (konsultasi['dokter'] is Map) {
            final doc = konsultasi['dokter'] as Map;
            String docNama = (doc['nama'] ?? doc['name'] ?? '').toString();
            String docSpec = (doc['spesialisasi'] ?? doc['specialty'] ?? '').toString();
            String rawDocAvatar = (doc['foto_profile'] ?? doc['foto_profil'] ?? '').toString();
            String docAvatar = ApiConfig.resolveImageUrl(rawDocAvatar);

            if (docNama.toLowerCase().contains('realtime')) {
              docNama = 'dr. Budi Santoso, Sp.PD';
              docSpec = 'Dokter Spesialis Penyakit Dalam';
            }

            if (docNama.isNotEmpty || docSpec.isNotEmpty || docAvatar.isNotEmpty) {
              setState(() {
                if (docNama.isNotEmpty) _doctorName = docNama;
                if (docSpec.isNotEmpty) _specialty = docSpec;
                if (docAvatar.isNotEmpty) _avatarUrl = docAvatar;
              });
            }
          }
        }

        // 2. Gabungkan pesan baru dari database jika belum ada di list
        final rawMsgs = res.data!['messages'];
        if (rawMsgs is List && rawMsgs.isNotEmpty) {
          bool hasNew = false;
          for (var item in rawMsgs) {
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
              final isMe = !isSystem &&
                  ((senderRole == 'pasien') ||
                      (myId.isNotEmpty && senderId.isNotEmpty && senderId == myId));
              final senderKey = isSystem ? 'system' : (isMe ? 'patient' : 'doctor');
              final time = TimeUtils.formatChatTime(item['created_at']);
              final id = (item['id'] ?? item['id_pesan'] ?? '').toString();

              final idx = _messages.indexWhere((m) =>
                  (id.isNotEmpty && m['id'] == id) ||
                  (m['text'] == text && m['sender'] == senderKey) ||
                  m['text'] == text);

              if (idx == -1) {
                final newMsg = {
                  'id': id,
                  'sender': senderKey,
                  'text': text,
                  'time': time,
                };
                if (isSystem) {
                  _messages.insert(0, newMsg);
                } else {
                  _messages.add(newMsg);
                }
                hasNew = true;
              } else {
                if (_messages[idx]['sender'] != senderKey) {
                  _messages[idx]['sender'] = senderKey;
                  hasNew = true;
                }
                if (id.isNotEmpty && _messages[idx]['id'] != id) {
                  _messages[idx]['id'] = id;
                }
                if (time.isNotEmpty && _messages[idx]['time'] != time) {
                  _messages[idx]['time'] = time;
                  hasNew = true;
                }
                // Jika pemberitahuan sistem berada di bawah pesan biasa, pindahkan ke urutan paling atas
                if (isSystem && idx > 0) {
                  final sysItem = _messages.removeAt(idx);
                  _messages.insert(0, sysItem);
                  hasNew = true;
                }
              }
            }
          }
          // 3. Muat resep digital jika ada untuk konsultasi ini dari Supabase
          try {
            final rx = await SupabaseAdminService.instance.fetchResepForKonsultasi(
              _activeConsultationId,
              patientId: _currentUser?.id?.toString(),
            );
            if (rx != null) {
              final timeStr = TimeUtils.formatChatTime(rx['updated_at'] ?? rx['created_at']);
              final rxId = 'rx_${rx['id'] ?? rx['id_resep']}';
              final rawItems = rx['items'] as List<dynamic>? ?? [];

              _messages.removeWhere((m) =>
                  m['sender'] != 'prescription' &&
                  (m['text'] ?? '').toString().startsWith('Resep Obat Elektronik Diterbitkan'));

              final exists = _messages.any((m) => m['sender'] == 'prescription' || m['id'] == rxId);
              if (!exists) {
                _messages.add({
                  'id': rxId,
                  'sender': 'prescription',
                  'text': 'Resep Obat Elektronik Diterbitkan',
                  'time': timeStr,
                  'items': rawItems,
                  'no_resep': rx['no_resep'] ?? 'RXP-GIAT',
                });
                hasNew = true;
              }
            }
          } catch (_) {}

          if (hasNew && mounted) {
            setState(() {
              _isLoadingMessages = false;
            });
            _scrollToBottom();
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error _loadMessagesFromBackend: $e');
    }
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
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onTextChanged(String text) {
    if (_isChatLocked) return;
    _apiService.sendTypingStatus(_activeConsultationId, true);
    _firebaseService.updateTypingStatus(_activeConsultationId, 'pasien', true);

    if (_typingDebounce?.isActive ?? false) _typingDebounce!.cancel();
    _typingDebounce = Timer(const Duration(seconds: 2), () {
      _apiService.sendTypingStatus(_activeConsultationId, false);
      _firebaseService.updateTypingStatus(_activeConsultationId, 'pasien', false);
    });
  }

  void _sendMessage() async {
    if (_isChatLocked) return;
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();

    _typingDebounce?.cancel();
    _apiService.sendTypingStatus(_activeConsultationId, false);
    _firebaseService.updateTypingStatus(_activeConsultationId, 'pasien', false);

    final now = DateTime.now();
    final timeStr = TimeUtils.formatChatTime(now);
    final formattedCreatedAt = DateTime.now().toUtc().toIso8601String();
    final tempMsgId = 'msg_${DateTime.now().millisecondsSinceEpoch}';

    // Optimistic UI update
    setState(() {
      _messages.add({
        'id': tempMsgId,
        'sender': 'patient',
        'text': text,
        'time': timeStr,
      });
    });

    _scrollToBottom();

    final myId = _currentUser?.id?.toString() ?? '1';
    final myName = _currentUser?.nama.isNotEmpty == true ? _currentUser!.nama : 'Pasien';

    // 1. Kirim pesan ke Firebase RTDB (<100ms sync)
    final chatMsg = ChatMessage(
      id: tempMsgId,
      idSender: myId,
      senderName: myName,
      senderRole: 'pasien',
      pesan: text,
      tipe: 'text',
      createdAt: formattedCreatedAt,
    );
    await _firebaseService.pushMessage(_activeConsultationId, chatMsg);

    // 2. Kirim pesan ke API backend Laravel (audit log, validasi, dan persistensi DB relasional)
    try {
      final res = await _apiService.sendMessage(_activeConsultationId, pesan: text);
      if (res.success && res.data != null) {
        final serverId = res.data!['id'] ?? res.data!['id_pesan'];
        if (serverId != null && mounted) {
          final idx = _messages.indexWhere((m) => m['id'] == tempMsgId);
          if (idx != -1) {
            _messages[idx]['id'] = serverId.toString();
          }
        }
      } else if (!res.success) {
        debugPrint('⚠️ Respon API sendMessage: ${res.message}');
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

    final roomId = 'giat-webrtc-$_activeConsultationId-${DateTime.now().millisecondsSinceEpoch}';
    unawaited(_apiService.startVideoCall(_activeConsultationId));

    await _firebaseService.clearWebRtcRoom(
      _activeConsultationId,
      allConsultationIds: _allConsultationIds,
      myRole: 'pasien',
    );
    await _firebaseService.updateCallSignal(
      _activeConsultationId,
      CallSignalModel(
        status: 'ringing',
        callerId: _currentUser?.id?.toString() ?? '1',
        callerName: _currentUser?.nama ?? 'Pasien GIAT',
        callerRole: 'pasien',
        roomId: roomId,
      ),
      allConsultationIds: _allConsultationIds,
    );

    if (!mounted) return;
    _isInVideoCall = true;
    GlobalCallCoordinator.instance.setInVideoCall(true);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KonsultasiVideoCallScreen(
          doctorName: _doctorName,
          specialty: _specialty,
          avatarUrl: _avatarUrl,
          consultationId: _activeConsultationId,
          isCaller: true,
          roomId: roomId,
          allConsultationIds: _allConsultationIds,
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
        callerName: signal.callerName.isNotEmpty ? signal.callerName : _doctorName,
        callerRole: _specialty,
        callerAvatar: _avatarUrl,
        onReject: () async {
          _ringtonePlayer.stop();
          _isIncomingCallModalShowing = false;
          if (signal.roomId.isNotEmpty) {
            _handledCallSessionIds.add(signal.roomId);
            GlobalCallCoordinator.instance.markSessionHandled(signal.roomId);
          }
          Navigator.pop(ctx);
          unawaited(_apiService.respondCallSignal(_activeConsultationId, 'reject'));
          await _firebaseService.updateCallSignal(
            _activeConsultationId,
            CallSignalModel(
              status: 'rejected',
              callerId: _currentUser?.id?.toString() ?? '',
              callerName: _currentUser?.nama ?? 'Pasien',
              callerRole: 'pasien',
              roomId: signal.roomId,
            ),
            allConsultationIds: _allConsultationIds,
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
          unawaited(_apiService.respondCallSignal(_activeConsultationId, 'accept'));

          final roomId = signal.roomId.isNotEmpty
              ? signal.roomId
              : 'giat-webrtc-$_activeConsultationId';
          await _firebaseService.updateCallSignal(
            _activeConsultationId,
            CallSignalModel(
              status: 'accepted',
              callerId: _currentUser?.id?.toString() ?? '',
              callerName: _currentUser?.nama ?? 'Pasien GIAT',
              callerRole: 'pasien',
              roomId: roomId,
            ),
            allConsultationIds: _allConsultationIds,
          );

          if (!mounted) return;
          _isInVideoCall = true;
          GlobalCallCoordinator.instance.setInVideoCall(true);
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => KonsultasiVideoCallScreen(
                doctorName: _doctorName,
                specialty: _specialty,
                avatarUrl: _avatarUrl,
                consultationId: _activeConsultationId,
                isCaller: false,
                roomId: roomId,
                allConsultationIds: _allConsultationIds,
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

  @override
  Widget build(BuildContext context) {
    final List<Widget> chronologicalItems = [
      // "Hari Ini" Date Badge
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

      if (_messages.isEmpty && _isLoadingMessages)
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: _darkGreen),
                ),
                const SizedBox(height: 12),
                Text(
                  'Menghubungkan ke ruang chat realtime...',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ),

      if (_messages.isEmpty && !_isLoadingMessages)
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    color: Color(0xFFE8F5E9),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.mark_chat_unread_outlined, color: _darkGreen, size: 28),
                ),
                const SizedBox(height: 12),
                Text(
                  _isChatLocked
                      ? _scheduleEvaluation.lockBannerTitle
                      : 'Sesi konsultasi aktif dengan $_doctorName',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _isChatLocked
                      ? _scheduleEvaluation.lockBannerSubtitle
                      : 'Mulai percakapan dengan mengirimkan pesan atau keluhan Anda di bawah.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ),

      // Messages
      ..._messages.map((msg) {
        final sender = msg['sender']?.toString() ?? 'patient';
        if (sender == 'system') {
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _buildSystemNotificationCard(msg),
          );
        }
        if (sender == 'prescription' || (msg['tipe'] ?? '') == 'prescription') {
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _buildPrescriptionNotificationCard(msg),
          );
        }
        final isDoctor = sender == 'doctor';
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: isDoctor
              ? _buildDoctorMessageBubble(msg)
              : _buildPatientMessageBubble(msg),
        );
      }),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FF),
      body: Stack(
        children: [
          // ── Background Topography ──
          Positioned.fill(
            child: CustomPaint(
              painter: _ChatTopographyPainter(),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // ── Custom Header / App Bar ──
                _buildHeaderBar(),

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

                // Indikator Dokter Sedang Mengetik
                if (_isDoctorTyping)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TypingIndicatorWidget(partnerName: _doctorName),
                  ),

                // ── Bottom Chat Input Bar ──
                _buildInputBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // CUSTOM APP BAR / HEADER
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildHeaderBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: const Color(0xFFE2E8F0), width: 1),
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
          // Back Button Pill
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

          // Doctor Avatar + Details
          Expanded(
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _avatarUrl.isNotEmpty
                      ? Image.network(
                          _avatarUrl,
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            width: 44,
                            height: 44,
                            color: const Color(0xFFDCFCE7),
                            child: const Icon(Icons.person_rounded, size: 24, color: _darkGreen),
                          ),
                        )
                      : Container(
                          width: 44,
                          height: 44,
                          color: const Color(0xFFDCFCE7),
                          child: const Icon(Icons.person_rounded, size: 24, color: _darkGreen),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _doctorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        _specialty,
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
                        mainAxisSize: MainAxisSize.min,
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
                          Flexible(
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

          // Video Call Action Button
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

  // ───────────────────────────────────────────────────────────────────────────
  // SYSTEM NOTIFICATION CARD (Centered Info Banner — Bukan Chat Dokter)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildSystemNotificationCard(Map<String, dynamic> msg) {
    final text = (msg['text'] ?? '').toString().trim();
    final time = (msg['time'] ?? '').toString().trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFA7F3D0), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF065A37).withValues(alpha: 0.04),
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
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // RESEP OBAT DIGITAL CARD (Pemberitahuan Resep Diterbitkan untuk Pasien)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildPrescriptionNotificationCard(Map<String, dynamic> msg) {
    final rawItems = msg['items'] as List<dynamic>? ?? [];
    return Center(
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
                        'Diberikan oleh $_doctorName',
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
            if (rawItems.isNotEmpty)
              ...rawItems.map((item) {
                final m = item is Map ? item : <String, dynamic>{};
                final name = (m['nama_obat'] ?? m['name'] ?? 'Obat').toString();
                final qty = (m['jumlah'] ?? m['quantity'] ?? '1').toString();
                final freq = (m['aturan_pakai'] ?? m['frequency'] ?? '3x1').toString();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle_rounded, size: 16, color: _darkGreen),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '$name ($qty) - $freq',
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF334155),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              })
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  msg['text']?.toString() ?? 'Resep obat elektronik telah diterbitkan.',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: const Color(0xFF334155),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ResepDokterScreen()),
                );
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _darkGreen,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.medication_liquid_rounded, size: 16, color: Colors.white),
                      const SizedBox(width: 6),
                      Text(
                        'Buka di Menu Resep Dokter',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // DOCTOR MESSAGE BUBBLE (Left Aligned)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildDoctorMessageBubble(Map<String, dynamic> msg) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Mini Doctor Avatar
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Image.network(
            _avatarUrl,
            width: 34,
            height: 34,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              width: 34,
              height: 34,
              color: const Color(0xFFDCFCE7),
              child: const Icon(Icons.person_rounded, size: 20, color: _darkGreen),
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Bubble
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
                  msg['text'],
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
                      msg['time'] ?? '12.00',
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
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // PATIENT MESSAGE BUBBLE (Right Aligned)
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildPatientMessageBubble(Map<String, dynamic> msg) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 290),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: _patientBubbleGreen,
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
              msg['text'],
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
                  msg['time'] ?? '12.00',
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
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // BOTTOM INPUT BAR (Hanya Input Chat & Send untuk Pasien, atau Terkunci di Luar Jadwal)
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
          // Message Input Field (Tanpa tombol + dan tanpa tombol VN sesuai permintaan)
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(26),
              ),
              child: TextField(
                controller: _msgCtrl,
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
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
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
