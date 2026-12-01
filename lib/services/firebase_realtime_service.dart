import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import '../models/chat_message_model.dart';
import '../models/call_signal_model.dart';
import 'supabase_admin_service.dart';
import 'supabase_signaling_service.dart';

/// Layanan Firebase Realtime Database untuk Sinkronisasi Chat & Video Call Signaling (<100ms)
/// Mendukung Dual-Layer: Native Firebase SDK + Direct RTDB REST API (sesuai backend Giat-Web)
class FirebaseRealtimeService {
  static final FirebaseRealtimeService _instance = FirebaseRealtimeService._internal();
  factory FirebaseRealtimeService() => _instance;
  FirebaseRealtimeService._internal();

  static const String rtdbUrl =
      'https://giat-3ac67-default-rtdb.asia-southeast1.firebasedatabase.app';

  bool get _isTestEnv => Platform.environment.containsKey('FLUTTER_TEST');

  late final Dio _rtdbDio = Dio(
    BaseOptions(
      baseUrl: rtdbUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );

  FirebaseDatabase? _database;

  bool get _isNativeSupported {
    if (_isTestEnv) return false;
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  FirebaseDatabase? get _db {
    if (!_isNativeSupported) return null;
    if (_database != null) return _database;
    try {
      if (Firebase.apps.isNotEmpty) {
        _database = FirebaseDatabase.instanceFor(
          app: Firebase.app(),
          databaseURL: rtdbUrl,
        );
        debugPrint('🔥 FirebaseRealtimeService connected to: $rtdbUrl');
      } else {
        _database = FirebaseDatabase.instance;
      }
    } catch (e) {
      debugPrint('⚠️ FirebaseDatabase instance error: $e');
      _database = null;
    }
    return _database;
  }

  // =========================================================================
  // 1. DIRECT RTDB REST METHODS (Kompatibel 100% dengan FirebaseService.php di backend)
  // =========================================================================

  Future<bool> writeRest(String path, dynamic data, {String method = 'PUT'}) async {
    if (_isTestEnv) return true;
    try {
      final cleanPath = path.startsWith('/') ? path.substring(1) : path;
      final url = '/$cleanPath.json';
      Response res;
      if (method.toUpperCase() == 'POST') {
        res = await _rtdbDio.post(url, data: data);
      } else if (method.toUpperCase() == 'PATCH') {
        res = await _rtdbDio.patch(url, data: data);
      } else if (method.toUpperCase() == 'DELETE') {
        res = await _rtdbDio.delete(url);
      } else {
        res = await _rtdbDio.put(url, data: data);
      }
      return (res.statusCode ?? 400) >= 200 && (res.statusCode ?? 400) < 300;
    } catch (e) {
      debugPrint('⚠️ Firebase RTDB REST write error ($path): $e');
      return false;
    }
  }

  Future<dynamic> getRest(String path) async {
    if (_isTestEnv) return null;
    try {
      final cleanPath = path.startsWith('/') ? path.substring(1) : path;
      final url = '/$cleanPath.json';
      final res = await _rtdbDio.get(url);
      return res.data;
    } catch (e) {
      debugPrint('⚠️ Firebase RTDB REST read error ($path): $e');
      return null;
    }
  }

  /// Ambil riwayat seluruh pesan langsung dari node konsultasi/{id}/messages di Firebase
  Future<List<ChatMessage>> fetchMessagesDirectly(dynamic consultationId) async {
    if (_isTestEnv) return [];
    final cId = consultationId.toString();
    final List<ChatMessage> list = [];
    try {
      final data = await getRest('konsultasi/$cId/messages');
      if (data is Map) {
        data.forEach((key, val) {
          if (val is Map) {
            final map = Map<String, dynamic>.from(val);
            if (!map.containsKey('id') || map['id'] == null || map['id'].toString().isEmpty) {
              map['id'] = key.toString();
            }
            list.add(ChatMessage.fromMap(map));
          }
        });
        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      }
    } catch (e) {
      debugPrint('⚠️ fetchMessagesDirectly error: $e');
    }
    return list;
  }

  // =========================================================================
  // 2. REALTIME LISTENERS (Native WebSocket + REST Polling Fallback)
  // =========================================================================

  /// 1. Mendengarkan pesan baru secara realtime (Supabase PG Realtime Sync + Firebase RTDB)
  Stream<ChatMessage> listenMessages(dynamic consultationId) {
    final cId = consultationId.toString();
    final controller = StreamController<ChatMessage>.broadcast();
    final Set<String> emittedIds = {};

    StreamSubscription? nativeSub;
    Timer? pollTimer;

    void emitMap(Map<dynamic, dynamic> raw, {String? fallbackId}) {
      final map = Map<dynamic, dynamic>.from(raw);
      final id = (map['id'] ?? fallbackId ?? '').toString().trim();
      map['id'] = id;
      if (id.isNotEmpty && !emittedIds.contains(id)) {
        emittedIds.add(id);
        controller.add(ChatMessage.fromMap(map));
      }
    }

    // A. Native Firebase onChildAdded listener (jika terautentikasi Firebase)
    final db = _db;
    if (db != null) {
      try {
        final ref = db.ref('konsultasi/$cId/messages');
        nativeSub = ref.onChildAdded.listen((event) {
          final raw = event.snapshot.value;
          if (raw is Map) {
            emitMap(raw, fallbackId: event.snapshot.key);
          }
        }, onError: (err) {
          debugPrint('⚠️ Native onChildAdded notice: $err');
        });
      } catch (e) {
        debugPrint('⚠️ Setup native listenMessages notice: $e');
      }
    }

    // B. Supabase PostgreSQL + Firebase REST sync interval (setiap 1.2 detik)
    if (!_isTestEnv) {
      Future<void> pollMessagesOnce() async {
        if (controller.isClosed) return;
        try {
          if (!kIsWeb && cId.isNotEmpty) {
            final pgMsgs = await SupabaseAdminService.instance
                .fetchConsultationMessages(cId);
            for (final m in pgMsgs) {
              if (controller.isClosed) break;
              emitMap(m);
            }
          }
        } catch (_) {}

        try {
          final data = await getRest('konsultasi/$cId/messages');
          if (data is Map && !controller.isClosed) {
            data.forEach((key, val) {
              if (val is Map) {
                emitMap(val, fallbackId: key?.toString());
              }
            });
          }
        } catch (_) {}
      }

      Future.microtask(pollMessagesOnce);
      pollTimer = Timer.periodic(
        const Duration(milliseconds: 1200),
        (_) => pollMessagesOnce(),
      );
    }

    controller.onCancel = () {
      nativeSub?.cancel();
      pollTimer?.cancel();
    };

    return controller.stream;
  }

  /// 2. Mendengarkan status lawan bicara sedang mengetik (Supabase PG + Firebase RTDB)
  Stream<bool> listenTyping(dynamic consultationId, String partnerRole) {
    final cId = consultationId.toString();
    final role = partnerRole.toLowerCase();
    final controller = StreamController<bool>.broadcast();
    bool lastVal = false;

    StreamSubscription? nativeSub;
    Timer? pollTimer;

    void emitTyping(bool current) {
      if (current != lastVal && !controller.isClosed) {
        lastVal = current;
        controller.add(current);
      }
    }

    final db = _db;
    if (db != null) {
      try {
        final ref = db.ref('konsultasi/$cId/typing/$role');
        nativeSub = ref.onValue.listen((event) {
          final val = event.snapshot.value;
          bool current = false;
          if (val is bool) current = val;
          if (val is num) current = val == 1;
          if (val is String) current = val.toLowerCase() == 'true';
          emitTyping(current);
        }, onError: (_) {});
      } catch (_) {}
    }

    if (!_isTestEnv) {
      SignalingChannelInfo? resolvedChannel;
      pollTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) async {
        if (controller.isClosed) return;
        try {
          resolvedChannel ??= await resolveSignalingChannel(
            cId,
            myRole: role == 'dokter' ? 'pasien' : 'dokter',
          );
          final pgRow = await _pgSignaling.fetchLatestSignal(
            channelKey: resolvedChannel!.channelKey,
            signalType: 'typing',
            senderRole: role,
            maxAgeSeconds: 6,
          );
          if (pgRow != null && pgRow['payload'] is Map) {
            final isTyping = (pgRow['payload'] as Map)['is_typing'] == true;
            emitTyping(isTyping);
            return;
          }
          if (lastVal) {
            emitTyping(false);
          }

          final val = await getRest('konsultasi/$cId/typing/$role');
          if (val != null) {
            bool current = false;
            if (val is bool) current = val;
            if (val is num) current = val == 1;
            if (val is String) current = val.toLowerCase() == 'true';
            emitTyping(current);
          }
        } catch (_) {}
      });
    }

    controller.onCancel = () {
      nativeSub?.cancel();
      pollTimer?.cancel();
    };

    return controller.stream;
  }

  final SupabaseSignalingService _pgSignaling = SupabaseSignalingService.instance;

  Future<SignalingChannelInfo> resolveSignalingChannel(
    dynamic consultationId, {
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
  }) {
    return _pgSignaling.resolveChannelInfo(
      consultationId.toString(),
      allConsultationIds: allConsultationIds,
      partnerId: partnerId,
      myRole: myRole,
    );
  }

  /// 3. Mendengarkan sinyal panggilan video masuk (Primary: Supabase PG Canonical Channel + Secondary: Firebase RTDB)
  Stream<CallSignalModel?> listenCallSignaling(
    dynamic consultationId, {
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
  }) {
    final cId = consultationId.toString();
    final controller = StreamController<CallSignalModel?>.broadcast();
    String lastSignalKey = '';
    bool hasReceivedAny = false;

    StreamSubscription? nativeSub;
    Timer? pollTimer;

    void emitIfChanged(Map<dynamic, dynamic> rawMap, {bool fromInitial = false}) {
      final model = CallSignalModel.fromMap(rawMap);
      final st = model.status.toLowerCase();
      if (st.isEmpty) return;

      // Abaikan status ended/rejected lama saat listener pertama kali menyala
      if (!hasReceivedAny && (st == 'ended' || st == 'rejected')) {
        hasReceivedAny = true;
        lastSignalKey = '${model.status}|${model.roomId}|${model.callerRole}';
        return;
      }

      hasReceivedAny = true;
      final sigKey = '${model.status}|${model.roomId}|${model.callerRole}';
      if (sigKey != lastSignalKey) {
        lastSignalKey = sigKey;
        controller.add(model);
      }
    }

    if (!_isTestEnv) {
      SignalingChannelInfo? resolvedChannel;

      Future<void> pollOnce() async {
        if (controller.isClosed) return;
        try {
          resolvedChannel ??= await resolveSignalingChannel(
            cId,
            allConsultationIds: allConsultationIds,
            partnerId: partnerId,
            myRole: myRole,
          );
          final pgRow = await _pgSignaling.fetchLatestSignal(
            channelKey: resolvedChannel!.channelKey,
            signalType: 'call_status',
          );
          if (pgRow != null && pgRow['payload'] is Map && !controller.isClosed) {
            final payload = Map<String, dynamic>.from(pgRow['payload'] as Map);
            emitIfChanged(payload);
            return;
          }

          // Fallback Firebase REST jika PG belum ada data
          final val = await getRest('konsultasi/$cId/call_signaling');
          if (val is Map && !controller.isClosed) {
            emitIfChanged(Map<dynamic, dynamic>.from(val));
          }
        } catch (_) {}
      }

      Future.microtask(pollOnce);
      pollTimer = Timer.periodic(const Duration(milliseconds: 700), (_) => pollOnce());
    }

    final db = _db;
    if (db != null) {
      try {
        final ref = db.ref('konsultasi/$cId/call_signaling');
        nativeSub = ref.onValue.listen((event) {
          final val = event.snapshot.value;
          if (val is Map) {
            emitIfChanged(Map<dynamic, dynamic>.from(val));
          }
        }, onError: (_) {});
      } catch (_) {}
    }

    controller.onCancel = () {
      nativeSub?.cancel();
      pollTimer?.cancel();
    };

    return controller.stream;
  }

  // =========================================================================
  // 2B. WEBRTC P2P SIGNALING (SDP Offer/Answer, ICE Candidates & Media State)
  // =========================================================================

  int _candidateSeq = 0;

  /// Bersihkan room signaling WebRTC sebelum memulai sesi baru atau setelah selesai
  Future<void> clearWebRtcRoom(
    dynamic consultationId, {
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
    String? sessionId,
  }) async {
    final cId = consultationId.toString();
    if (cId.isEmpty) return;

    if (!_isTestEnv) {
      try {
        final channel = await resolveSignalingChannel(
          cId,
          allConsultationIds: allConsultationIds,
          partnerId: partnerId,
          myRole: myRole,
        );
        await _pgSignaling.clearWebRtcNegotiation(
          channel,
          sessionId: sessionId,
        );
      } catch (e) {
        debugPrint('⚠️ clearWebRtcRoom PG notice: $e');
      }
    }

    if (sessionId == null || sessionId.isEmpty) {
      unawaited(writeRest('konsultasi/$cId/webrtc', null, method: 'DELETE'));
      try {
        final db = _db;
        if (db != null) {
          unawaited(db.ref('konsultasi/$cId/webrtc').remove().catchError((_) {}));
        }
      } catch (_) {}
    }
  }

  /// Publikasikan SDP Offer dari pemanggil (Caller)
  Future<void> publishWebRtcOffer(
    dynamic consultationId,
    Map<String, dynamic> offerPayload, {
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
  }) async {
    final cId = consultationId.toString();
    final sessionId = (offerPayload['session_id'] ?? '').toString();
    final senderRole = (offerPayload['sender_role'] ?? myRole ?? 'pasien').toString();

    if (!_isTestEnv) {
      final channel = await resolveSignalingChannel(
        cId,
        allConsultationIds: allConsultationIds,
        partnerId: partnerId,
        myRole: senderRole,
      );
      await _pgSignaling.upsertSignal(
        channel: channel,
        signalType: 'offer',
        senderRole: senderRole,
        sessionId: sessionId,
        payload: offerPayload,
      );
    }

    unawaited(writeRest('konsultasi/$cId/webrtc/offer', offerPayload, method: 'PUT'));
    try {
      final db = _db;
      if (db != null) {
        unawaited(db.ref('konsultasi/$cId/webrtc/offer').set(offerPayload).catchError((_) {}));
      }
    } catch (_) {}
  }

  /// Publikasikan SDP Answer dari penerima (Callee)
  Future<void> publishWebRtcAnswer(
    dynamic consultationId,
    Map<String, dynamic> answerPayload, {
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
  }) async {
    final cId = consultationId.toString();
    final sessionId = (answerPayload['session_id'] ?? '').toString();
    final senderRole = (answerPayload['sender_role'] ?? myRole ?? 'dokter').toString();

    if (!_isTestEnv) {
      final channel = await resolveSignalingChannel(
        cId,
        allConsultationIds: allConsultationIds,
        partnerId: partnerId,
        myRole: senderRole,
      );
      await _pgSignaling.upsertSignal(
        channel: channel,
        signalType: 'answer',
        senderRole: senderRole,
        sessionId: sessionId,
        payload: answerPayload,
      );
    }

    unawaited(writeRest('konsultasi/$cId/webrtc/answer', answerPayload, method: 'PUT'));
    try {
      final db = _db;
      if (db != null) {
        unawaited(db.ref('konsultasi/$cId/webrtc/answer').set(answerPayload).catchError((_) {}));
      }
    } catch (_) {}
  }

  /// Mendengarkan SDP Offer secara realtime
  Stream<Map<String, dynamic>> listenWebRtcOffer(
    dynamic consultationId, {
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
  }) {
    return _listenWebRtcSdpNode(
      consultationId,
      'offer',
      allConsultationIds: allConsultationIds,
      partnerId: partnerId,
      myRole: myRole,
    );
  }

  /// Mendengarkan SDP Answer secara realtime
  Stream<Map<String, dynamic>> listenWebRtcAnswer(
    dynamic consultationId, {
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
  }) {
    return _listenWebRtcSdpNode(
      consultationId,
      'answer',
      allConsultationIds: allConsultationIds,
      partnerId: partnerId,
      myRole: myRole,
    );
  }

  Stream<Map<String, dynamic>> _listenWebRtcSdpNode(
    dynamic consultationId,
    String nodeName, {
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
  }) {
    final cId = consultationId.toString();
    final controller = StreamController<Map<String, dynamic>>.broadcast();
    String lastKey = '';

    StreamSubscription? nativeSub;
    Timer? pollTimer;

    void emitSdp(Map<dynamic, dynamic> raw) {
      final map = Map<String, dynamic>.from(raw);
      final sdp = (map['sdp'] ?? '').toString();
      final sessionId = (map['session_id'] ?? '').toString();
      if (sdp.isEmpty) return;
      final dedupKey = '$sessionId|${sdp.hashCode}';
      if (dedupKey != lastKey) {
        lastKey = dedupKey;
        controller.add(map);
      }
    }

    if (!_isTestEnv) {
      SignalingChannelInfo? resolvedChannel;

      Future<void> pollOnce() async {
        if (controller.isClosed) return;
        try {
          resolvedChannel ??= await resolveSignalingChannel(
            cId,
            allConsultationIds: allConsultationIds,
            partnerId: partnerId,
            myRole: myRole,
          );
          final pgRow = await _pgSignaling.fetchLatestSignal(
            channelKey: resolvedChannel!.channelKey,
            signalType: nodeName,
          );
          if (pgRow != null && pgRow['payload'] is Map && !controller.isClosed) {
            emitSdp(Map<dynamic, dynamic>.from(pgRow['payload'] as Map));
            return;
          }

          final val = await getRest('konsultasi/$cId/webrtc/$nodeName');
          if (val is Map && !controller.isClosed) {
            emitSdp(Map<dynamic, dynamic>.from(val));
          }
        } catch (_) {}
      }

      Future.microtask(pollOnce);
      pollTimer = Timer.periodic(const Duration(milliseconds: 600), (_) => pollOnce());
    }

    final db = _db;
    if (db != null) {
      try {
        final ref = db.ref('konsultasi/$cId/webrtc/$nodeName');
        nativeSub = ref.onValue.listen((event) {
          final val = event.snapshot.value;
          if (val is Map) {
            emitSdp(Map<dynamic, dynamic>.from(val));
          }
        }, onError: (_) {});
      } catch (_) {}
    }

    controller.onCancel = () {
      nativeSub?.cancel();
      pollTimer?.cancel();
    };

    return controller.stream;
  }

  /// Kirim ICE Candidate lokal ke Supabase PG & Firebase RTDB
  Future<void> addWebRtcCandidate(
    dynamic consultationId, {
    required bool isCaller,
    required Map<String, dynamic> candidateData,
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
  }) async {
    final cId = consultationId.toString();
    final bucket = isCaller ? 'caller_candidates' : 'callee_candidates';
    final senderTag = isCaller ? 'caller' : 'callee';
    final sessionId = (candidateData['session_id'] ?? '').toString();

    if (!_isTestEnv) {
      final channel = await resolveSignalingChannel(
        cId,
        allConsultationIds: allConsultationIds,
        partnerId: partnerId,
        myRole: myRole,
      );
      await _pgSignaling.insertCandidate(
        channel: channel,
        senderRole: senderTag,
        sessionId: sessionId,
        payload: candidateData,
      );
    }

    _candidateSeq++;
    final candId = 'cand_${DateTime.now().microsecondsSinceEpoch}_$_candidateSeq';
    unawaited(
      writeRest('konsultasi/$cId/webrtc/$bucket/$candId', candidateData, method: 'PUT'),
    );
    try {
      final db = _db;
      if (db != null) {
        unawaited(
          db.ref('konsultasi/$cId/webrtc/$bucket/$candId').set(candidateData).catchError((_) {}),
        );
      }
    } catch (_) {}
  }

  /// Mendengarkan ICE Candidates dari lawan bicara secara realtime
  Stream<Map<String, dynamic>> listenWebRtcCandidates(
    dynamic consultationId, {
    required bool listenCallerCandidates,
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
    String? sessionId,
  }) {
    final cId = consultationId.toString();
    final bucket = listenCallerCandidates ? 'caller_candidates' : 'callee_candidates';
    final targetTag = listenCallerCandidates ? 'caller' : 'callee';
    final controller = StreamController<Map<String, dynamic>>.broadcast();
    final Set<String> emittedCandidates = {};
    int lastPgId = 0;

    StreamSubscription? nativeSub;
    Timer? pollTimer;

    void emitCandidate(Map<dynamic, dynamic> raw) {
      final map = Map<String, dynamic>.from(raw);
      final candStr = (map['candidate'] ?? '').toString();
      if (candStr.isEmpty) return;
      final candSession = (map['session_id'] ?? '').toString();
      if (sessionId != null &&
          sessionId.isNotEmpty &&
          candSession.isNotEmpty &&
          candSession != sessionId) {
        return;
      }
      final mid = (map['sdpMid'] ?? '').toString();
      final lineIdx = (map['sdpMLineIndex'] ?? '').toString();
      final sig = '$candSession|$mid|$lineIdx|$candStr';
      if (!emittedCandidates.contains(sig)) {
        emittedCandidates.add(sig);
        controller.add(map);
      }
    }

    if (!_isTestEnv) {
      SignalingChannelInfo? resolvedChannel;

      Future<void> pollOnce() async {
        if (controller.isClosed) return;
        try {
          resolvedChannel ??= await resolveSignalingChannel(
            cId,
            allConsultationIds: allConsultationIds,
            partnerId: partnerId,
            myRole: myRole,
          );
          final pgRows = await _pgSignaling.fetchCandidates(
            channelKey: resolvedChannel!.channelKey,
            senderRole: targetTag,
            afterId: lastPgId,
            sessionId: sessionId,
          );
          for (final item in pgRows) {
            if (controller.isClosed) break;
            final rId = item['row_id'] as int? ?? 0;
            if (rId > lastPgId) lastPgId = rId;
            if (item['payload'] is Map) {
              emitCandidate(Map<dynamic, dynamic>.from(item['payload'] as Map));
            }
          }

          if (pgRows.isEmpty) {
            final val = await getRest('konsultasi/$cId/webrtc/$bucket');
            if (val is Map && !controller.isClosed) {
              val.forEach((_, item) {
                if (item is Map) emitCandidate(Map<dynamic, dynamic>.from(item));
              });
            }
          }
        } catch (_) {}
      }

      Future.microtask(pollOnce);
      pollTimer = Timer.periodic(const Duration(milliseconds: 650), (_) => pollOnce());
    }

    final db = _db;
    if (db != null) {
      try {
        final ref = db.ref('konsultasi/$cId/webrtc/$bucket');
        nativeSub = ref.onChildAdded.listen((event) {
          final val = event.snapshot.value;
          if (val is Map) {
            emitCandidate(Map<dynamic, dynamic>.from(val));
          }
        }, onError: (_) {});
      } catch (_) {}
    }

    controller.onCancel = () {
      nativeSub?.cancel();
      pollTimer?.cancel();
    };

    return controller.stream;
  }

  /// Sinkronisasi status kamera & mikrofon ke lawan bicara
  Future<void> updatePeerMediaState(
    dynamic consultationId, {
    required String role,
    required bool audioEnabled,
    required bool videoEnabled,
    List<String>? allConsultationIds,
    String? partnerId,
  }) async {
    final cId = consultationId.toString();
    final roleKey = role.toLowerCase();
    final payload = {
      'audio_enabled': audioEnabled,
      'video_enabled': videoEnabled,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    };

    if (!_isTestEnv) {
      try {
        final channel = await resolveSignalingChannel(
          cId,
          allConsultationIds: allConsultationIds,
          partnerId: partnerId,
          myRole: roleKey,
        );
        await _pgSignaling.upsertSignal(
          channel: channel,
          signalType: 'media_state',
          senderRole: roleKey,
          payload: payload,
          replacePerRole: true,
        );
      } catch (_) {}
    }

    unawaited(writeRest('konsultasi/$cId/webrtc/media_state/$roleKey', payload, method: 'PUT'));
    try {
      final db = _db;
      if (db != null) {
        unawaited(db.ref('konsultasi/$cId/webrtc/media_state/$roleKey').set(payload).catchError((_) {}));
      }
    } catch (_) {}
  }

  /// Mendengarkan status kamera & mikrofon lawan bicara
  Stream<Map<String, dynamic>> listenPeerMediaState(
    dynamic consultationId, {
    required String partnerRole,
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
  }) {
    final cId = consultationId.toString();
    final roleKey = partnerRole.toLowerCase();
    final controller = StreamController<Map<String, dynamic>>.broadcast();
    String lastSig = '';

    StreamSubscription? nativeSub;
    Timer? pollTimer;

    void emitMedia(Map<dynamic, dynamic> raw) {
      final map = Map<String, dynamic>.from(raw);
      final sig = '${map['audio_enabled']}|${map['video_enabled']}';
      if (sig != lastSig) {
        lastSig = sig;
        controller.add(map);
      }
    }

    if (!_isTestEnv) {
      SignalingChannelInfo? resolvedChannel;

      Future<void> pollOnce() async {
        if (controller.isClosed) return;
        try {
          resolvedChannel ??= await resolveSignalingChannel(
            cId,
            allConsultationIds: allConsultationIds,
            partnerId: partnerId,
            myRole: myRole,
          );
          final pgRow = await _pgSignaling.fetchLatestSignal(
            channelKey: resolvedChannel!.channelKey,
            signalType: 'media_state',
            senderRole: roleKey,
          );
          if (pgRow != null && pgRow['payload'] is Map && !controller.isClosed) {
            emitMedia(Map<dynamic, dynamic>.from(pgRow['payload'] as Map));
            return;
          }

          final val = await getRest('konsultasi/$cId/webrtc/media_state/$roleKey');
          if (val is Map && !controller.isClosed) {
            emitMedia(Map<dynamic, dynamic>.from(val));
          }
        } catch (_) {}
      }

      pollTimer = Timer.periodic(const Duration(milliseconds: 1100), (_) => pollOnce());
    }

    final db = _db;
    if (db != null) {
      try {
        final ref = db.ref('konsultasi/$cId/webrtc/media_state/$roleKey');
        nativeSub = ref.onValue.listen((event) {
          final val = event.snapshot.value;
          if (val is Map) {
            emitMedia(Map<dynamic, dynamic>.from(val));
          }
        }, onError: (_) {});
      } catch (_) {}
    }

    controller.onCancel = () {
      nativeSub?.cancel();
      pollTimer?.cancel();
    };

    return controller.stream;
  }

  // =========================================================================
  // 3. MUTATION METHODS (Dual Push: Supabase PG Primary + Firebase RTDB Mirror)
  // =========================================================================

  /// Update status mengetik (Supabase PG + Firebase RTDB)
  Future<void> updateTypingStatus(dynamic consultationId, String myRole, bool isTyping) async {
    final cId = consultationId.toString();
    final role = myRole.toLowerCase();

    if (!_isTestEnv) {
      try {
        final channel = await resolveSignalingChannel(cId, myRole: role);
        unawaited(
          _pgSignaling.upsertSignal(
            channel: channel,
            signalType: 'typing',
            senderRole: role,
            payload: {
              'is_typing': isTyping,
              'timestamp': DateTime.now().millisecondsSinceEpoch,
            },
            replacePerRole: true,
          ),
        );
      } catch (_) {}
    }

    unawaited(writeRest('konsultasi/$cId/typing/$role', isTyping, method: 'PUT'));
    try {
      final db = _db;
      if (db != null) {
        unawaited(db.ref('konsultasi/$cId/typing/$role').set(isTyping).catchError((_) {}));
      }
    } catch (_) {}
  }

  /// Update sinyal panggilan video (Primary: Supabase PG Canonical Channel + Secondary: Firebase RTDB)
  Future<void> updateCallSignal(
    dynamic consultationId,
    CallSignalModel signal, {
    List<String>? allConsultationIds,
    String? partnerId,
  }) async {
    final cId = consultationId.toString();
    final signalMap = signal.toMap();

    if (!_isTestEnv) {
      try {
        final channel = await resolveSignalingChannel(
          cId,
          allConsultationIds: allConsultationIds,
          partnerId: partnerId,
          myRole: signal.callerRole,
        );
        await _pgSignaling.upsertSignal(
          channel: channel,
          signalType: 'call_status',
          senderRole: signal.callerRole,
          sessionId: signal.roomId,
          payload: signalMap,
        );
      } catch (e) {
        debugPrint('⚠️ updateCallSignal PG notice: $e');
      }
    }

    unawaited(writeRest('konsultasi/$cId/call_signaling', signalMap, method: 'PUT'));
    try {
      final db = _db;
      if (db != null) {
        unawaited(db.ref('konsultasi/$cId/call_signaling').set(signalMap).catchError((_) {}));
      }
    } catch (_) {}
  }

  /// Akhiri atau reset sinyal panggilan
  Future<void> clearCallSignal(
    dynamic consultationId, {
    String? roomId,
    String? myRole,
    List<String>? allConsultationIds,
    String? partnerId,
  }) async {
    final cId = consultationId.toString();
    final payload = {
      'status': 'ended',
      if (roomId != null && roomId.isNotEmpty) 'room_id': roomId,
      if (myRole != null && myRole.isNotEmpty) 'caller_role': myRole,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };

    if (!_isTestEnv) {
      try {
        final channel = await resolveSignalingChannel(
          cId,
          allConsultationIds: allConsultationIds,
          partnerId: partnerId,
          myRole: myRole,
        );
        await _pgSignaling.clearCallStatusIfSession(
          channel: channel,
          senderRole: (myRole ?? 'system').toLowerCase(),
          sessionId: roomId ?? '',
          payload: payload,
        );
      } catch (e) {
        debugPrint('⚠️ clearCallSignal PG notice: $e');
      }
    }

    unawaited(writeRest('konsultasi/$cId/call_signaling', payload, method: 'PATCH'));
    try {
      final db = _db;
      if (db != null) {
        unawaited(db.ref('konsultasi/$cId/call_signaling').update(payload).catchError((_) {}));
      }
    } catch (_) {}
  }

  /// Push pesan chat langsung ke Firebase RTDB (Sesuai skema FirebaseService.php di backend)
  Future<String?> pushMessage(dynamic consultationId, ChatMessage message) async {
    final cId = consultationId.toString();
    final messageId = message.id.isNotEmpty
        ? message.id
        : DateTime.now().millisecondsSinceEpoch.toString();

    final payload = {
      'id': messageId,
      'id_sender': message.idSender,
      'sender_name': message.senderName,
      'sender_role': message.senderRole,
      'pesan': message.pesan,
      'tipe': message.tipe,
      'attachment_url': message.attachmentUrl,
      'created_at': message.createdAt.isNotEmpty
          ? message.createdAt
          : DateTime.now().toIso8601String(),
    };

    // 1. Tulis via Firebase REST API
    final ok = await writeRest('konsultasi/$cId/messages/$messageId', payload, method: 'PUT');
    if (ok) {
      debugPrint('🔥 Pesan berhasil dipush ke Firebase RTDB via REST: $messageId');
    }

    // 2. Update session_info
    await writeRest('konsultasi/$cId/session_info', {
      'status_konsultasi': 'berlangsung',
      'updated_at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    }, method: 'PATCH');

    // 3. Tulis via Native SDK jika tersedia
    try {
      final db = _db;
      if (db != null) {
        await db.ref('konsultasi/$cId/messages/$messageId').set(payload);
      }
    } catch (e) {
      debugPrint('⚠️ pushMessage native notice: $e');
    }

    return messageId;
  }
}

