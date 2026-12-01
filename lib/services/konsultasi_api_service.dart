import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'api_client.dart';
import 'api_response.dart';
import 'satusehat_service.dart';
import 'storage_service.dart';
import 'supabase_admin_service.dart';

/// Service for all `/konsultasi` API endpoints
class KonsultasiApiService {
  static final KonsultasiApiService _instance = KonsultasiApiService._internal();
  factory KonsultasiApiService() => _instance;
  KonsultasiApiService._internal();

  final ApiClient _client = ApiClient();

  // =========================================================================
  // 1. INFORMASI DOKTER & BOOKING
  // =========================================================================

  /// GET /konsultasi/kategori-dokter
  Future<ApiResponse<List<dynamic>>> getKategoriDokter() async {
    try {
      final response = await _client.dio.get('/konsultasi/kategori-dokter');
      final raw = response.data;
      List<dynamic> list = [];
      if (raw?['data'] is List) {
        list = raw['data'] as List;
      } else if (raw is List) {
        list = raw;
      }
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat kategori dokter.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// GET /konsultasi/dokter (Bisa kirim query ?spesialisasi=... atau ?search=... atau ?kategori=...)
  Future<ApiResponse<List<dynamic>>> getDokterList({String? kategori, String? spesialisasi, String? search}) async {
    if (!_isTest) {
      try {
        final sbDoctors = await SupabaseAdminService.instance.fetchAllDokterJemberList(
          search: search,
          spesialisasi: spesialisasi ?? kategori,
        );
        if (sbDoctors.isNotEmpty) {
          return ApiResponse.success(
            message: 'Berhasil memuat daftar dokter Rumah Sakit Jember dari Supabase.',
            data: sbDoctors,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }
    try {
      final Map<String, dynamic> qParams = {};
      final spec = spesialisasi ?? (kategori != 'Semua' ? kategori : null);
      if (spec != null && spec.isNotEmpty) {
        qParams['spesialisasi'] = spec;
        qParams['kategori'] = spec;
      }
      if (search != null && search.isNotEmpty) {
        qParams['search'] = search;
      }
      final response = await _client.dio.get('/konsultasi/dokter', queryParameters: qParams);
      final raw = response.data;
      List<dynamic> list = [];
      if (raw?['data'] is List) {
        list = raw['data'] as List;
      } else if (raw is List) {
        list = raw;
      }
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat daftar dokter.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// GET /konsultasi/dokter/{id}
  Future<ApiResponse<Map<String, dynamic>>> getDokterDetail(
    dynamic id, {
    String? doctorName,
  }) async {
    if (!_isTest) {
      try {
        final idStr = id?.toString().trim() ?? '';
        final sbDoc = await SupabaseAdminService.instance.fetchDokterProfile(
          dokterId: idStr.length >= 30 ? idStr : null,
          doctorName: doctorName ?? (idStr.length < 30 ? idStr : null),
        );
        if (sbDoc != null) {
          return ApiResponse.success(
            message: 'Berhasil memuat profil & jadwal dokter dari Supabase.',
            data: sbDoc,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }
    try {
      final response = await _client.dio.get('/konsultasi/dokter/$id');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat profil dokter.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// Mengambil daftar slot jam konsultasi dokter yang telah dibooking pasien pada tanggal mendatang
  Future<Map<String, List<String>>> getBookedSlotsForDoctor({
    dynamic doctorId,
    String? doctorName,
  }) async {
    if (_isTest) return {};
    return SupabaseAdminService.instance.fetchDoctorBookedTimeSlots(
      dokterId: doctorId?.toString(),
      doctorName: doctorName,
    );
  }

  /// GET /midtrans/config
  Future<ApiResponse<Map<String, dynamic>>> getMidtransConfig() async {
    try {
      final response = await _client.dio.get('/midtrans/config');
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat konfigurasi Midtrans.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/booking
  /// Body: {"id_dokter": "...", "tanggal_konsultasi": "...", "isi_konsultasi": "..."}
  /// Otomatis membuat Snap Token & Redirect URL Midtrans
  Future<ApiResponse<Map<String, dynamic>>> bookingDokter(Map<String, dynamic> payload) async {
    try {
      final response = await _client.dio.post('/konsultasi/booking', data: payload);
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      final bookedId = (data?['id'] ?? data?['id_konsultasi'])?.toString();
      if (bookedId != null && bookedId.isNotEmpty) {
        unawaited(
          SatuSehatService.instance.syncKonsultasiToSatuSehat(
            idKonsultasi: bookedId,
            idDokter: payload['id_dokter']?.toString(),
            keluhanAtauDiagnosis: (payload['isi_konsultasi'] ?? payload['keluhan'])?.toString(),
          ),
        );
      }
      return ApiResponse.success(
        message: raw?['message'] ?? 'Booking jadwal konsultasi berhasil dibuat.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      Map<String, dynamic>? errData;
      int? status;
      if (e is DioException) {
        status = e.response?.statusCode;
        final rawErr = e.response?.data;
        if (rawErr is Map && rawErr['data'] is Map) {
          errData = Map<String, dynamic>.from(rawErr['data'] as Map);
        }
      }
      return ApiResponse(
        success: false,
        message: ApiClient.getErrorMessage(e),
        data: errData,
        statusCode: status,
      );
    }
  }

  /// GET /konsultasi/{id}
  Future<ApiResponse<Map<String, dynamic>>> getDetailKonsultasi(dynamic id) async {
    try {
      final response = await _client.dio.get('/konsultasi/$id');
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat rincian konsultasi.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/{id}/snap-token (fallback GET /konsultasi/{id}/snap-token)
  /// Body: {"force_new": false}
  Future<ApiResponse<Map<String, dynamic>>> getSnapToken(
    dynamic id, {
    bool forceNew = false,
  }) async {
    try {
      dynamic response;
      try {
        response = await _client.dio.post(
          '/konsultasi/$id/snap-token',
          data: {'force_new': forceNew},
        );
      } on DioException catch (dioErr) {
        if (dioErr.response?.statusCode == 405 || dioErr.response?.statusCode == 404) {
          response = await _client.dio.get(
            '/konsultasi/$id/snap-token',
            queryParameters: {'force_new': forceNew},
          );
        } else {
          rethrow;
        }
      }
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat Snap Token konsultasi.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/{id}/bayar
  /// Body: {"metode_pembayaran": "midtrans_snap", "mode": "snap"}
  Future<ApiResponse<Map<String, dynamic>>> bayarKonsultasi(dynamic id, Map<String, dynamic> payload) async {
    try {
      final response = await _client.dio.post('/konsultasi/$id/bayar', data: payload);
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Instruksi pembayaran berhasil diproses.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// GET /konsultasi/{id}/status-bayar (Auto-Sync Live ke Midtrans API v2)
  Future<ApiResponse<Map<String, dynamic>>> cekStatusPembayaran(dynamic id) async {
    try {
      final response = await _client.dio.get('/konsultasi/$id/status-bayar');
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memeriksa status pembayaran.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  // =========================================================================
  // 2. CHAT KONSULTASI & VIDEO CALL
  // =========================================================================

  /// GET /konsultasi/{id}/pesan
  Future<ApiResponse<List<dynamic>>> getMessages(dynamic id) async {
    if (!_isTest && id != null) {
      try {
        final msgs = await SupabaseAdminService.instance.fetchConsultationMessages(id.toString());
        return ApiResponse.success(
          message: 'Berhasil memuat pesan chat dari Supabase.',
          data: msgs,
          statusCode: 200,
        );
      } catch (_) {}
    }

    try {
      final response = await _client.dio.get('/konsultasi/$id/pesan');
      final raw = response.data;
      List<dynamic> list = [];
      if (raw?['data'] is List) {
        list = raw['data'] as List;
      } else if (raw?['data'] is Map && raw['data']['messages'] is List) {
        list = raw['data']['messages'] as List;
      } else if (raw is List) {
        list = raw;
      }
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat pesan chat.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// GET /konsultasi/{id}/pesan (Mengambil detail konsultasi + info dokter + pesan)
  Future<ApiResponse<Map<String, dynamic>>> getConsultationChatDetail(dynamic id) async {
    if (!_isTest && id != null) {
      try {
        final results = await Future.wait([
          SupabaseAdminService.instance.fetchConsultationScheduleInfo(id.toString()),
          SupabaseAdminService.instance.fetchConsultationMessages(id.toString()),
        ]);
        final scheduleInfo = results[0] as Map<String, dynamic>?;
        final msgs = results[1] as List<Map<String, dynamic>>;
        if (scheduleInfo != null || msgs.isNotEmpty) {
          return ApiResponse.success(
            message: 'Berhasil memuat rincian chat dan jadwal konsultasi dari Supabase.',
            data: {
              'konsultasi': ?scheduleInfo,
              'messages': msgs,
            },
            statusCode: 200,
          );
        }
      } catch (_) {}
    }

    try {
      final response = await _client.dio.get('/konsultasi/$id/pesan');
      final raw = response.data;
      Map<String, dynamic> data = {};
      if (raw?['data'] is Map<String, dynamic>) {
        data = raw['data'] as Map<String, dynamic>;
      } else if (raw?['data'] is List) {
        data = {'messages': raw['data']};
      }
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat rincian chat dan dokter.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// GET /konsultasi/{id}/firebase-channel
  Future<ApiResponse<Map<String, dynamic>>> getFirebaseChannel(dynamic id) async {
    try {
      final response = await _client.dio.get('/konsultasi/$id/firebase-channel');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Konfigurasi channel Firebase berhasil dimuat.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/{id}/pesan
  /// Body: {"pesan": "...", "tipe": "text", "attachment": null}
  Future<ApiResponse<Map<String, dynamic>>> sendMessage(
    dynamic id, {
    required String pesan,
    String tipe = 'text',
    dynamic attachment,
  }) async {
    if (!_isTest && id != null) {
      try {
        final saved = await SupabaseAdminService.instance.sendConsultationMessage(
          consultationId: id.toString(),
          pesan: pesan,
          attachmentUrl: attachment is String ? attachment : (attachment is File ? attachment.path : null),
        );
        if (saved != null) {
          return ApiResponse.success(
            message: 'Pesan berhasil dikirim dan disimpan ke Supabase.',
            data: saved,
            statusCode: 201,
          );
        }
      } catch (_) {}
    }

    try {
      dynamic payload;
      if (attachment != null && attachment is File) {
        payload = FormData.fromMap({
          'pesan': pesan,
          'tipe': tipe == 'text' ? 'image' : tipe,
          'attachment': await MultipartFile.fromFile(
            attachment.path,
            filename: attachment.path.split(Platform.pathSeparator).last,
          ),
        });
      } else {
        final Map<String, dynamic> data = {
          'pesan': pesan,
          'tipe': tipe,
        };
        if (attachment != null) {
          data['attachment'] = attachment;
        }
        payload = data;
      }

      final response = await _client.dio.post('/konsultasi/$id/pesan', data: payload);
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Pesan berhasil terkirim.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/{id}/typing
  /// Body: {"is_typing": bool}
  Future<ApiResponse<Map<String, dynamic>>> sendTypingStatus(dynamic id, bool isTyping) async {
    try {
      final response = await _client.dio.post(
        '/konsultasi/$id/typing',
        data: {'is_typing': isTyping},
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Status mengetik berhasil diperbarui.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// GET /konsultasi/{id}/video-call
  Future<ApiResponse<Map<String, dynamic>>> getVideoCall(dynamic id) async {
    try {
      final response = await _client.dio.get('/konsultasi/$id/video-call');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat sesi video call.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/{id}/video-call/start
  /// Body: {"notify_chat": false}
  Future<ApiResponse<Map<String, dynamic>>> startVideoCall(dynamic id, {bool notifyChat = false}) async {
    try {
      final response = await _client.dio.post(
        '/konsultasi/$id/video-call/start',
        data: {'notify_chat': notifyChat},
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Panggilan video call dimulai.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/{id}/video-call/signal
  /// Body: {"signal": "accept" | "reject" | "busy"}
  Future<ApiResponse<Map<String, dynamic>>> respondCallSignal(dynamic id, String signal) async {
    try {
      final response = await _client.dio.post(
        '/konsultasi/$id/video-call/signal',
        data: {'signal': signal},
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Sinyal panggilan terkirim.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/{id}/video-call/end
  /// Body: {"durasi_menit": 15}
  Future<ApiResponse<Map<String, dynamic>>> endVideoCall(dynamic id, {int durasiMenit = 15}) async {
    try {
      final response = await _client.dio.post(
        '/konsultasi/$id/video-call/end',
        data: {'durasi_menit': durasiMenit},
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Sesi video call telah diakhiri.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/{id}/selesai
  Future<ApiResponse<Map<String, dynamic>>> selesaikanKonsultasi(dynamic id) async {
    if (!_isTest && id != null) {
      try {
        final res = await SupabaseAdminService.instance.completeConsultation(id.toString());
        if (res != null) {
          unawaited(
            SatuSehatService.instance.syncKonsultasiToSatuSehat(
              idKonsultasi: id.toString(),
              statusKonsultasi: 'selesai',
            ),
          );
          return ApiResponse.success(
            message: 'Sesi konsultasi telah diselesaikan di Supabase.',
            data: res,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }

    try {
      final response = await _client.dio.post('/konsultasi/$id/selesai');
      if (id != null) {
        unawaited(
          SatuSehatService.instance.syncKonsultasiToSatuSehat(
            idKonsultasi: id.toString(),
            statusKonsultasi: 'selesai',
          ),
        );
      }
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Sesi konsultasi telah diselesaikan.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/{id}/batal
  /// Body: {"alasan": "..."}
  Future<ApiResponse<Map<String, dynamic>>> batalkanKonsultasi(dynamic id, {required String alasan}) async {
    try {
      final response = await _client.dio.post(
        '/konsultasi/$id/batal',
        data: {'alasan': alasan},
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Sesi konsultasi berhasil dibatalkan.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/{id}/rating
  /// Body: {"rating": 5, "ulasan": "..."}
  Future<ApiResponse<Map<String, dynamic>>> beriRating(dynamic id, {required int rating, String? ulasan}) async {
    try {
      final response = await _client.dio.post(
        '/konsultasi/$id/rating',
        data: {
          'rating': rating,
          'ulasan': ulasan ?? '',
        },
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Ulasan dan rating berhasil dikirim.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// POST /konsultasi/dokter/{id}/rating atau POST /dokter/{id}/rating atau POST /ratings
  /// Menyimpan rating dan ulasan ke database Supabase (tabel: ulasan_dokter / konsultasi)
  Future<ApiResponse<Map<String, dynamic>>> beriRatingDokter({
    required dynamic doctorId,
    dynamic konsultasiId,
    required int rating,
    String? ulasan,
    String? namaPasien,
  }) async {
    try {
      final user = await StorageService().getUser();
      final payload = {
        'id_dokter': doctorId,
        'dokter_id': doctorId,
        'id_pasien': user?.id,
        'nama_pasien': namaPasien ?? user?.nama,
        'rating': rating,
        'ulasan': ulasan ?? '',
      };
      if (konsultasiId != null) {
        payload['id_konsultasi'] = konsultasiId;
        payload['konsultasi_id'] = konsultasiId;
      }

      dynamic response;
      if (konsultasiId != null) {
        response = await _client.dio.post('/konsultasi/$konsultasiId/rating', data: payload);
      } else {
        try {
          response = await _client.dio.post('/konsultasi/dokter/$doctorId/rating', data: payload);
        } on DioException catch (dioErr) {
          if (dioErr.response?.statusCode == 404) {
            try {
              response = await _client.dio.post('/dokter/$doctorId/rating', data: payload);
            } on DioException catch (dioErr2) {
              if (dioErr2.response?.statusCode == 404) {
                response = await _client.dio.post('/ratings', data: payload);
              } else {
                rethrow;
              }
            }
          } else {
            rethrow;
          }
        }
      }

      return ApiResponse.success(
        message: response.data?['message'] ?? 'Penilaian dokter berhasil disimpan ke database.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  /// GET /konsultasi/{id}/resep
  Future<ApiResponse<Map<String, dynamic>>> getResepKonsultasi(dynamic id) async {
    try {
      final response = await _client.dio.get('/konsultasi/$id/resep');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat resep hasil konsultasi.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  // =========================================================================
  // 3. RIWAYAT KONSULTASI
  // =========================================================================

  /// GET /pasien/konsultasi/riwayat (fallback GET /konsultasi/riwayat/pasien)
  Future<ApiResponse<List<dynamic>>> getRiwayatPasien() async {
    if (!_isTest) {
      try {
        final sbData = await SupabaseAdminService.instance.fetchPasienConsultations();
        if (sbData.isNotEmpty) {
          return ApiResponse.success(
            message: 'Berhasil memuat riwayat konsultasi pasien dari Supabase.',
            data: sbData,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }

    try {
      dynamic response;
      try {
        response = await _client.dio.get('/pasien/konsultasi/riwayat');
      } on DioException catch (dioErr) {
        if (dioErr.response?.statusCode == 404) {
          response = await _client.dio.get('/konsultasi/riwayat/pasien');
        } else {
          rethrow;
        }
      }
      final raw = response.data;
      List<dynamic> list = [];
      if (raw?['data'] is List) {
        list = raw['data'] as List;
      } else if (raw is List) {
        list = raw;
      }
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat riwayat konsultasi pasien.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }

  bool get _isTest => Platform.environment.containsKey('FLUTTER_TEST');

  /// GET /konsultasi/riwayat/dokter (Terintegrasi langsung dengan Supabase PostgreSQL & REST API)
  Future<ApiResponse<List<dynamic>>> getRiwayatDokter({String? dokterId, String? doctorName}) async {
    if (!_isTest) {
      try {
        final supabaseData = await SupabaseAdminService.instance.fetchDokterConsultations(
          dokterId: dokterId,
          doctorName: doctorName,
        );
        return ApiResponse.success(
          message: 'Berhasil memuat riwayat konsultasi dokter dari Supabase.',
          data: supabaseData,
        );
      } catch (e) {
        // Fallback to REST API if Supabase query fails
      }
    }

    try {
      final response = await _client.dio.get('/konsultasi/riwayat/dokter');
      final raw = response.data;
      List<dynamic> list = [];
      if (raw?['data'] is List) {
        list = raw['data'] as List;
      } else if (raw is List) {
        list = raw;
      }
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat riwayat konsultasi dokter.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(
        message: ApiClient.getErrorMessage(e),
        statusCode: e is DioException ? e.response?.statusCode : null,
      );
    }
  }
}
