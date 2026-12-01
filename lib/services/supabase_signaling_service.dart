import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:postgres/postgres.dart';
import '../constants/api_constants.dart';
import 'supabase_admin_service.dart';

class SignalingChannelInfo {
  final String channelKey;
  final String consultationId;
  final String? idPasien;
  final String? idDokter;

  const SignalingChannelInfo({
    required this.channelKey,
    required this.consultationId,
    this.idPasien,
    this.idDokter,
  });
}

/// Dedicated Supabase PostgreSQL Signaling Client untuk WebRTC & Call Signaling.
/// Menggunakan koneksi PG terpisah dengan serialized async lock agar polling cepat
/// tidak pernah bertabrakan dengan query modul lain dan tidak bergantung pada auth Firebase RTDB.
class SupabaseSignalingService {
  SupabaseSignalingService._();
  static final SupabaseSignalingService instance = SupabaseSignalingService._();

  bool get _isTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Connection? _conn;
  Future<Connection>? _openingFuture;
  Future<void> _opLock = Future<void>.value();
  bool _tableEnsured = false;

  final Map<String, SignalingChannelInfo> _channelCache = {};

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final prev = _opLock;
    final completer = Completer<void>();
    _opLock = completer.future;
    return prev.then((_) async {
      try {
        return await action();
      } finally {
        if (!completer.isCompleted) {
          completer.complete();
        }
      }
    });
  }

  Future<Connection> _getConnection() async {
    if (_conn != null && _conn!.isOpen) {
      return _conn!;
    }
    if (_openingFuture != null) {
      return _openingFuture!;
    }
    _openingFuture = _openConnection();
    try {
      _conn = await _openingFuture!;
      return _conn!;
    } finally {
      _openingFuture = null;
    }
  }

  Future<Connection> _openConnection() async {
    final endpoints = <Map<String, dynamic>>[
      {
        'host': ApiConstants.supabasePoolerHost,
        'port': ApiConstants.supabaseDirectPort,
        'user': ApiConstants.supabasePoolerUser,
        'queryMode': QueryMode.extended,
      },
      {
        'host': ApiConstants.supabasePoolerHost,
        'port': ApiConstants.supabasePoolerPort,
        'user': ApiConstants.supabasePoolerUser,
        'queryMode': QueryMode.simple,
      },
      {
        'host': ApiConstants.supabaseDirectHost,
        'port': ApiConstants.supabaseDirectPort,
        'user': ApiConstants.supabaseDirectUser,
        'queryMode': QueryMode.extended,
      },
    ];

    Object? lastErr;
    for (final ep in endpoints) {
      try {
        final conn = await Connection.open(
          Endpoint(
            host: ep['host'] as String,
            port: ep['port'] as int,
            database: ApiConstants.supabaseDatabase,
            username: ep['user'] as String,
            password: ApiConstants.supabasePassword,
          ),
          settings: ConnectionSettings(
            sslMode: SslMode.require,
            connectTimeout: const Duration(seconds: 6),
            queryTimeout: const Duration(seconds: 10),
            queryMode: ep['queryMode'] as QueryMode,
          ),
        );
        return conn;
      } catch (e) {
        lastErr = e;
      }
    }
    throw Exception('Supabase Signaling PG unavailable: $lastErr');
  }

  Future<Result> _exec(String sql, {Map<String, dynamic>? parameters}) {
    return _synchronized(() async {
      try {
        final conn = await _getConnection();
        await _ensureTableInternal(conn);
        return await conn.execute(
          Sql.named(sql),
          parameters: parameters ?? const {},
        );
      } catch (_) {
        try {
          await _conn?.close();
        } catch (_) {}
        _conn = null;
        _tableEnsured = false;
        final conn = await _getConnection();
        await _ensureTableInternal(conn);
        return await conn.execute(
          Sql.named(sql),
          parameters: parameters ?? const {},
        );
      }
    });
  }

  Future<void> _ensureTableInternal(Connection conn) async {
    if (_tableEnsured) return;
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS konsultasi_webrtc_signals (
        id BIGSERIAL PRIMARY KEY,
        channel_key TEXT NOT NULL,
        id_konsultasi TEXT,
        id_pasien TEXT,
        id_dokter TEXT,
        signal_type TEXT NOT NULL,
        sender_role TEXT NOT NULL,
        session_id TEXT NOT NULL DEFAULT '',
        payload JSONB NOT NULL DEFAULT '{}'::jsonb,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await conn.execute('''
      CREATE INDEX IF NOT EXISTS idx_webrtc_sig_channel
      ON konsultasi_webrtc_signals (channel_key, signal_type, id)
    ''');
    await conn.execute('''
      CREATE INDEX IF NOT EXISTS idx_webrtc_sig_pasien
      ON konsultasi_webrtc_signals (id_pasien, signal_type, updated_at DESC)
    ''');
    await conn.execute('''
      CREATE INDEX IF NOT EXISTS idx_webrtc_sig_dokter
      ON konsultasi_webrtc_signals (id_dokter, signal_type, updated_at DESC)
    ''');
    _tableEnsured = true;
  }

  /// Resolves a deterministic canonical channel key (`pair_<idPasien>_<idDokter>`)
  /// so Pasien and Dokter ALWAYS share the exact same signaling channel even if
  /// they opened different `consultationId` rows for the same pair.
  Future<SignalingChannelInfo> resolveChannelInfo(
    String consultationId, {
    List<String>? allConsultationIds,
    String? partnerId,
    String? myRole,
  }) async {
    final cleanId = consultationId.trim();
    if (_isTest || kIsWeb) {
      return SignalingChannelInfo(
        channelKey: cleanId.isNotEmpty ? cleanId : 'default',
        consultationId: cleanId,
      );
    }

    final cacheKey = '$cleanId|${partnerId ?? ''}|${myRole ?? ''}';
    if (_channelCache.containsKey(cacheKey)) {
      return _channelCache[cacheKey]!;
    }

    final candidateIds = <String>{
      if (cleanId.isNotEmpty) cleanId,
      ...?allConsultationIds?.map((e) => e.trim()).where((e) => e.isNotEmpty),
    }.toList();

    try {
      for (final cid in candidateIds) {
        final rows = await _exec(
          '''
          SELECT TRIM(id) AS id, TRIM(id_pasien) AS id_pasien, TRIM(id_dokter) AS id_dokter
          FROM konsultasi
          WHERE TRIM(id) = @cid
          LIMIT 1
          ''',
          parameters: {'cid': cid},
        );
        if (rows.isNotEmpty) {
          final m = rows.first.toColumnMap();
          final pid = m['id_pasien']?.toString().trim() ?? '';
          final did = m['id_dokter']?.toString().trim() ?? '';
          if (pid.isNotEmpty && did.isNotEmpty) {
            final info = SignalingChannelInfo(
              channelKey: 'pair_${pid}_$did',
              consultationId: cid,
              idPasien: pid,
              idDokter: did,
            );
            _channelCache[cacheKey] = info;
            return info;
          }
        }
      }

      // Fallback: if consultationId wasn't found (e.g. Dokter opened via patient.id),
      // resolve pair from partnerId + current logged-in user ID
      final roleLower = (myRole ?? '').toLowerCase().trim();
      final pClean = (partnerId ?? '').trim();
      if (roleLower == 'dokter') {
        final myDocId = await SupabaseAdminService.instance.resolveCurrentDokterId();
        final pid = pClean.isNotEmpty ? pClean : cleanId;
        if (myDocId != null && myDocId.isNotEmpty && pid.isNotEmpty) {
          final rows = await _exec(
            '''
            SELECT TRIM(id) AS id, TRIM(id_pasien) AS id_pasien, TRIM(id_dokter) AS id_dokter
            FROM konsultasi
            WHERE TRIM(id_pasien) = @pid AND TRIM(id_dokter) = @did
            ORDER BY COALESCE(updated_at, created_at) DESC
            LIMIT 1
            ''',
            parameters: {'pid': pid, 'did': myDocId},
          );
          if (rows.isNotEmpty) {
            final m = rows.first.toColumnMap();
            final foundCid = m['id']?.toString().trim() ?? cleanId;
            final info = SignalingChannelInfo(
              channelKey: 'pair_${pid}_$myDocId',
              consultationId: foundCid,
              idPasien: pid,
              idDokter: myDocId,
            );
            _channelCache[cacheKey] = info;
            return info;
          }
          final info = SignalingChannelInfo(
            channelKey: 'pair_${pid}_$myDocId',
            consultationId: cleanId,
            idPasien: pid,
            idDokter: myDocId,
          );
          _channelCache[cacheKey] = info;
          return info;
        }
      } else if (roleLower == 'pasien') {
        final myPatId = await SupabaseAdminService.instance.resolveCurrentPasienId();
        final did = pClean.isNotEmpty ? pClean : cleanId;
        if (myPatId != null && myPatId.isNotEmpty && did.isNotEmpty) {
          final rows = await _exec(
            '''
            SELECT TRIM(id) AS id
            FROM konsultasi
            WHERE TRIM(id_pasien) = @pid AND TRIM(id_dokter) = @did
            ORDER BY COALESCE(updated_at, created_at) DESC
            LIMIT 1
            ''',
            parameters: {'pid': myPatId, 'did': did},
          );
          final foundCid = rows.isNotEmpty
              ? (rows.first.toColumnMap()['id']?.toString().trim() ?? cleanId)
              : cleanId;
          final info = SignalingChannelInfo(
            channelKey: 'pair_${myPatId}_$did',
            consultationId: foundCid,
            idPasien: myPatId,
            idDokter: did,
          );
          _channelCache[cacheKey] = info;
          return info;
        }
      }
    } catch (e) {
      debugPrint('⚠️ resolveChannelInfo notice: $e');
    }

    return SignalingChannelInfo(
      channelKey: cleanId.isNotEmpty ? cleanId : 'default',
      consultationId: cleanId,
    );
  }

  Map<String, dynamic> _decodePayload(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return {};
  }

  Future<bool> upsertSignal({
    required SignalingChannelInfo channel,
    required String signalType,
    required String senderRole,
    required Map<String, dynamic> payload,
    String sessionId = '',
    bool replacePerRole = false,
  }) async {
    if (_isTest || kIsWeb) return true;
    try {
      final jsonStr = jsonEncode(payload);
      if (replacePerRole) {
        await _exec(
          '''
          WITH del AS (
            DELETE FROM konsultasi_webrtc_signals
            WHERE channel_key = @ck
              AND signal_type = @st
              AND sender_role = @sr
          )
          INSERT INTO konsultasi_webrtc_signals
            (channel_key, id_konsultasi, id_pasien, id_dokter, signal_type, sender_role, session_id, payload, created_at, updated_at)
          VALUES
            (@ck, @cid, @pid, @did, @st, @sr, @sid, @payload::jsonb, NOW(), NOW())
          ''',
          parameters: {
            'ck': channel.channelKey,
            'cid': channel.consultationId,
            'pid': channel.idPasien,
            'did': channel.idDokter,
            'st': signalType,
            'sr': senderRole.toLowerCase(),
            'sid': sessionId,
            'payload': jsonStr,
          },
        );
      } else {
        await _exec(
          '''
          WITH del AS (
            DELETE FROM konsultasi_webrtc_signals
            WHERE channel_key = @ck
              AND signal_type = @st
          )
          INSERT INTO konsultasi_webrtc_signals
            (channel_key, id_konsultasi, id_pasien, id_dokter, signal_type, sender_role, session_id, payload, created_at, updated_at)
          VALUES
            (@ck, @cid, @pid, @did, @st, @sr, @sid, @payload::jsonb, NOW(), NOW())
          ''',
          parameters: {
            'ck': channel.channelKey,
            'cid': channel.consultationId,
            'pid': channel.idPasien,
            'did': channel.idDokter,
            'st': signalType,
            'sr': senderRole.toLowerCase(),
            'sid': sessionId,
            'payload': jsonStr,
          },
        );
      }
      return true;
    } catch (e) {
      debugPrint('⚠️ SupabaseSignalingService upsertSignal ($signalType) error: $e');
      return false;
    }
  }

  Future<bool> insertCandidate({
    required SignalingChannelInfo channel,
    required String senderRole,
    required String sessionId,
    required Map<String, dynamic> payload,
  }) async {
    if (_isTest || kIsWeb) return true;
    try {
      await _exec(
        '''
        INSERT INTO konsultasi_webrtc_signals
          (channel_key, id_konsultasi, id_pasien, id_dokter, signal_type, sender_role, session_id, payload, created_at, updated_at)
        VALUES
          (@ck, @cid, @pid, @did, 'candidate', @sr, @sid, @payload::jsonb, NOW(), NOW())
        ''',
        parameters: {
          'ck': channel.channelKey,
          'cid': channel.consultationId,
          'pid': channel.idPasien,
          'did': channel.idDokter,
          'sr': senderRole.toLowerCase(),
          'sid': sessionId,
          'payload': jsonEncode(payload),
        },
      );
      return true;
    } catch (e) {
      debugPrint('⚠️ SupabaseSignalingService insertCandidate error: $e');
      return false;
    }
  }

  Future<void> clearWebRtcNegotiation(
    SignalingChannelInfo channel, {
    String? sessionId,
  }) async {
    if (_isTest || kIsWeb) return;
    try {
      final sid = (sessionId ?? '').trim();
      if (sid.isNotEmpty) {
        await _exec(
          '''
          DELETE FROM konsultasi_webrtc_signals
          WHERE channel_key = @ck
            AND signal_type IN ('offer', 'answer', 'candidate', 'media_state')
            AND (session_id = @sid OR session_id = '')
          ''',
          parameters: {'ck': channel.channelKey, 'sid': sid},
        );
      } else {
        await _exec(
          '''
          DELETE FROM konsultasi_webrtc_signals
          WHERE channel_key = @ck
            AND signal_type IN ('offer', 'answer', 'candidate', 'media_state')
          ''',
          parameters: {'ck': channel.channelKey},
        );
      }
    } catch (e) {
      debugPrint('⚠️ clearWebRtcNegotiation error: $e');
    }
  }

  /// Marks `call_status` as ended ONLY if the latest `call_status` on the channel
  /// still belongs to `sessionId` (or if `sessionId` is empty). This guarantees
  /// delayed cleanup from Call #1 can never overwrite Call #2's `ringing`/`accepted`.
  Future<bool> clearCallStatusIfSession({
    required SignalingChannelInfo channel,
    required String senderRole,
    required String sessionId,
    required Map<String, dynamic> payload,
  }) async {
    if (_isTest || kIsWeb) return true;
    try {
      final sid = sessionId.trim();
      final jsonStr = jsonEncode(payload);
      await _exec(
        '''
        WITH newest AS (
          SELECT session_id
          FROM konsultasi_webrtc_signals
          WHERE channel_key = @ck
            AND signal_type = 'call_status'
          ORDER BY id DESC
          LIMIT 1
        ),
        del AS (
          DELETE FROM konsultasi_webrtc_signals
          WHERE channel_key = @ck
            AND signal_type = 'call_status'
            AND (@sid = '' OR session_id = @sid OR session_id = '')
        )
        INSERT INTO konsultasi_webrtc_signals
          (channel_key, id_konsultasi, id_pasien, id_dokter, signal_type, sender_role, session_id, payload, created_at, updated_at)
        SELECT @ck, @cid, @pid, @did, 'call_status', @sr, @sid, @payload::jsonb, NOW(), NOW()
        WHERE @sid = ''
           OR NOT EXISTS (SELECT 1 FROM newest)
           OR EXISTS (SELECT 1 FROM newest WHERE session_id = @sid OR session_id = '')
        ''',
        parameters: {
          'ck': channel.channelKey,
          'cid': channel.consultationId,
          'pid': channel.idPasien,
          'did': channel.idDokter,
          'sr': senderRole.toLowerCase(),
          'sid': sid,
          'payload': jsonStr,
        },
      );
      return true;
    } catch (e) {
      debugPrint('⚠️ clearCallStatusIfSession error: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchLatestSignal({
    required String channelKey,
    required String signalType,
    String? senderRole,
    int? maxAgeSeconds,
  }) async {
    if (_isTest || kIsWeb) return null;
    try {
      final hasRole = senderRole != null && senderRole.isNotEmpty;
      final ageFilter = maxAgeSeconds != null
          ? "AND updated_at >= NOW() - make_interval(secs => $maxAgeSeconds)"
          : '';
      final rows = await _exec(
        '''
        SELECT id, id_konsultasi, id_pasien, id_dokter, sender_role, session_id, payload, updated_at
        FROM konsultasi_webrtc_signals
        WHERE channel_key = @ck
          AND signal_type = @st
          ${hasRole ? 'AND sender_role = @sr' : ''}
          $ageFilter
        ORDER BY id DESC
        LIMIT 1
        ''',
        parameters: {
          'ck': channelKey,
          'st': signalType,
          if (hasRole) 'sr': senderRole.toLowerCase(),
        },
      );
      if (rows.isEmpty) return null;
      final row = rows.first.toColumnMap();
      final payload = _decodePayload(row['payload']);
      return {
        'row_id': row['id'],
        'id_konsultasi': row['id_konsultasi']?.toString() ?? '',
        'id_pasien': row['id_pasien']?.toString() ?? '',
        'id_dokter': row['id_dokter']?.toString() ?? '',
        'sender_role': row['sender_role']?.toString() ?? '',
        'session_id': row['session_id']?.toString() ?? '',
        'payload': payload,
      };
    } catch (e) {
      debugPrint('⚠️ fetchLatestSignal ($signalType) notice: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchCandidates({
    required String channelKey,
    required String senderRole,
    int afterId = 0,
    String? sessionId,
  }) async {
    if (_isTest || kIsWeb) return [];
    try {
      final sid = (sessionId ?? '').trim();
      final rows = await _exec(
        '''
        SELECT id, session_id, payload
        FROM konsultasi_webrtc_signals
        WHERE channel_key = @ck
          AND signal_type = 'candidate'
          AND sender_role = @sr
          AND id > @afterId
          ${sid.isNotEmpty ? 'AND session_id = @sid' : ''}
        ORDER BY id ASC
        LIMIT 100
        ''',
        parameters: {
          'ck': channelKey,
          'sr': senderRole.toLowerCase(),
          'afterId': afterId,
          if (sid.isNotEmpty) 'sid': sid,
        },
      );
      return rows.map((r) {
        final m = r.toColumnMap();
        return {
          'row_id': m['id'] is int ? m['id'] as int : int.tryParse(m['id'].toString()) ?? 0,
          'session_id': m['session_id']?.toString() ?? '',
          'payload': _decodePayload(m['payload']),
        };
      }).toList();
    } catch (e) {
      debugPrint('⚠️ fetchCandidates notice: $e');
      return [];
    }
  }

  /// Fetches the newest active call_status signal targeting this user (even if
  /// they are on Home / Jadwal / List screen and not inside the chat room yet).
  Future<Map<String, dynamic>?> fetchIncomingCallForUser({
    required String myRole,
    required String myUserId,
  }) async {
    if (_isTest || kIsWeb || myUserId.trim().isEmpty) return null;
    try {
      final roleLower = myRole.toLowerCase().trim();
      final isDokter = roleLower == 'dokter';
      final rows = await _exec(
        '''
        SELECT id, channel_key, id_konsultasi, id_pasien, id_dokter, sender_role, session_id, payload, updated_at
        FROM konsultasi_webrtc_signals
        WHERE ${isDokter ? 'id_dokter = @uid' : 'id_pasien = @uid'}
          AND signal_type = 'call_status'
          AND sender_role = @callerRole
          AND updated_at >= NOW() - INTERVAL '45 seconds'
        ORDER BY id DESC
        LIMIT 1
        ''',
        parameters: {
          'uid': myUserId.trim(),
          'callerRole': isDokter ? 'pasien' : 'dokter',
        },
      );
      if (rows.isEmpty) return null;
      final row = rows.first.toColumnMap();
      final payload = _decodePayload(row['payload']);
      return {
        'row_id': row['id'],
        'channel_key': row['channel_key']?.toString() ?? '',
        'id_konsultasi': row['id_konsultasi']?.toString() ?? '',
        'id_pasien': row['id_pasien']?.toString() ?? '',
        'id_dokter': row['id_dokter']?.toString() ?? '',
        'sender_role': row['sender_role']?.toString() ?? '',
        'session_id': row['session_id']?.toString() ?? '',
        'payload': payload,
      };
    } catch (e) {
      debugPrint('⚠️ fetchIncomingCallForUser notice: $e');
      return null;
    }
  }
}
