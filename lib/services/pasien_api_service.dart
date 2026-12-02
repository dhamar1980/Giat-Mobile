import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import '../models/pragi_model.dart';
import 'api_client.dart';
import 'api_response.dart';
import 'reminder_notification_service.dart';
import 'satusehat_service.dart';
import 'storage_service.dart';
import 'supabase_admin_service.dart';

/// Service for all Pasien, Pantau, PRAGI, Obat, Reminder, Edukasi, and Notifikasi endpoints
class PasienApiService {
  static final PasienApiService _instance = PasienApiService._internal();
  factory PasienApiService() => _instance;
  PasienApiService._internal();

  final ApiClient _client = ApiClient();

  bool get _isTest => Platform.environment.containsKey('FLUTTER_TEST');

  // =========================================================================
  // 1. HOME & EDUKASI KESEHATAN
  // =========================================================================

  /// GET /pasien/home (terintegrasi langsung dengan Supabase PostgreSQL & API)
  Future<ApiResponse<Map<String, dynamic>>> getHome() async {
    if (!_isTest) {
      try {
        final results = await Future.wait([
          SupabaseAdminService.instance.fetchPasienReminders(onlyToday: true),
          SupabaseAdminService.instance.fetchEdukasi(),
        ]);
        final reminders = results[0];
        final edukasi = results[1];
        return ApiResponse.success(
          message: 'Berhasil memuat data home pasien dari Supabase.',
          data: {
            'reminders': reminders,
            'reminder_hari_ini': reminders,
            'edukasi_kesehatan': edukasi,
          },
        );
      } catch (_) {}
    }

    try {
      final response = await _client.dio.get('/pasien/home');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat data home pasien.',
        data: response.data?['data'] is Map<String, dynamic>
            ? response.data['data'] as Map<String, dynamic>
            : null,
        statusCode: response.statusCode,
        rawData: response.data is Map<String, dynamic> ? response.data : null,
      );
    } catch (e) {
      final cachedRem = StorageService().getRemindersCache();
      if (cachedRem.isNotEmpty) {
        return ApiResponse.success(
          message: 'Memuat data home dari penyimpanan lokal.',
          data: {
            'reminders': cachedRem,
            'reminder_hari_ini': cachedRem,
          },
        );
      }
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /edukasi (fallback GET /pasien/edukasi)
  Future<ApiResponse<List<dynamic>>> getEdukasiList({String? kategori, String? search}) async {
    try {
      final Map<String, dynamic> queryParams = {};
      if (kategori != null && kategori.isNotEmpty && kategori != 'Semua') {
        queryParams['kategori'] = kategori;
      }
      if (search != null && search.isNotEmpty) {
        queryParams['search'] = search;
      }

      dynamic response;
      try {
        response = await _client.dio.get('/edukasi', queryParameters: queryParams);
      } on DioException catch (dioErr) {
        if (dioErr.response?.statusCode == 404) {
          response = await _client.dio.get('/pasien/edukasi', queryParameters: queryParams);
        } else {
          rethrow;
        }
      }

      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat artikel edukasi.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /edukasi/kategori
  Future<ApiResponse<List<dynamic>>> getEdukasiKategori() async {
    try {
      final response = await _client.dio.get('/edukasi/kategori');
      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat kategori edukasi.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /edukasi/{id} (fallback GET /pasien/edukasi/{id})
  Future<ApiResponse<Map<String, dynamic>>> getEdukasiDetail(dynamic id) async {
    try {
      dynamic response;
      try {
        response = await _client.dio.get('/edukasi/$id');
      } on DioException catch (dioErr) {
        if (dioErr.response?.statusCode == 404) {
          response = await _client.dio.get('/pasien/edukasi/$id');
        } else {
          rethrow;
        }
      }
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat detail artikel.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  // =========================================================================
  // 2. REMINDER PENGINGAT MINUM OBAT & KONSULTASI (REAL SUPABASE + CACHE)
  // =========================================================================

  /// GET /pasien/reminder
  Future<ApiResponse<List<dynamic>>> getReminders() async {
    if (!_isTest) {
      try {
        final pgList = await SupabaseAdminService.instance.fetchPasienReminders();
        await StorageService().saveRemindersCache(pgList);
        return ApiResponse.success(
          message: 'Berhasil memuat jadwal pengingat.',
          data: pgList,
          statusCode: 200,
        );
      } catch (_) {}
    }

    try {
      final response = await _client.dio.get('/pasien/reminder');
      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);
      if (list.isNotEmpty) {
        final mapped = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        await StorageService().saveRemindersCache(mapped);
        return ApiResponse.success(
          message: raw?['message'] ?? 'Berhasil memuat jadwal pengingat.',
          data: list,
          statusCode: response.statusCode,
        );
      }
      final cached = StorageService().getRemindersCache();
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat jadwal pengingat.',
        data: cached.isNotEmpty ? cached : list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      final cached = StorageService().getRemindersCache();
      if (cached.isNotEmpty) {
        return ApiResponse.success(
          message: 'Memuat jadwal pengingat dari perangkat.',
          data: cached,
        );
      }
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/reminder/hari-ini
  Future<ApiResponse<List<dynamic>>> getRemindersHariIni() async {
    if (!_isTest) {
      try {
        final pgList = await SupabaseAdminService.instance.fetchPasienReminders(onlyToday: true);
        return ApiResponse.success(
          message: 'Berhasil memuat pengingat hari ini.',
          data: pgList,
          statusCode: 200,
        );
      } catch (_) {}
    }

    try {
      final response = await _client.dio.get('/pasien/reminder/hari-ini');
      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat pengingat hari ini.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      final cached = StorageService()
          .getRemindersCache()
          .where((m) => m['is_active'] == true || m['isActive'] == true)
          .toList();
      if (cached.isNotEmpty) {
        return ApiResponse.success(
          message: 'Memuat pengingat hari ini dari perangkat.',
          data: cached,
        );
      }
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/reminder/{id}
  Future<ApiResponse<Map<String, dynamic>>> getReminderDetail(dynamic id) async {
    if (!_isTest) {
      try {
        final pgList = await SupabaseAdminService.instance.fetchPasienReminders();
        final match = pgList.where((m) => m['id']?.toString() == id.toString());
        if (match.isNotEmpty) {
          return ApiResponse.success(
            message: 'Berhasil memuat detail pengingat.',
            data: match.first,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }

    try {
      final response = await _client.dio.get('/pasien/reminder/$id');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat detail pengingat.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// POST /pasien/reminder
  Future<ApiResponse<Map<String, dynamic>>> createReminder(Map<String, dynamic> data) async {
    if (!_isTest) {
      try {
        final pgCreated = await SupabaseAdminService.instance.createPasienReminder(data);
        if (pgCreated != null) {
          await StorageService().upsertReminderInCache(pgCreated);
          ReminderNotificationService.instance.onRemindersChanged();
          return ApiResponse.success(
            message: 'Pengingat berhasil disimpan.',
            data: pgCreated,
            statusCode: 201,
          );
        }
      } catch (_) {}
    }

    try {
      final response = await _client.dio.post('/pasien/reminder', data: data);
      final resData = response.data?['data'] is Map
          ? Map<String, dynamic>.from(response.data['data'] as Map)
          : data;
      await StorageService().upsertReminderInCache(resData);
      ReminderNotificationService.instance.onRemindersChanged();
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Pengingat berhasil disimpan.',
        data: resData,
        statusCode: response.statusCode,
      );
    } catch (e) {
      await StorageService().upsertReminderInCache(data);
      ReminderNotificationService.instance.onRemindersChanged();
      return ApiResponse.success(
        message: 'Pengingat berhasil disimpan di perangkat.',
        data: data,
      );
    }
  }

  /// PUT /pasien/reminder/{id}
  Future<ApiResponse<Map<String, dynamic>>> updateReminder(dynamic id, Map<String, dynamic> data) async {
    if (!_isTest) {
      try {
        final pgUpdated = await SupabaseAdminService.instance.updatePasienReminder(
          id.toString(),
          data,
        );
        if (pgUpdated != null) {
          await StorageService().upsertReminderInCache(pgUpdated);
          ReminderNotificationService.instance.onRemindersChanged();
          return ApiResponse.success(
            message: 'Pengingat berhasil diperbarui.',
            data: pgUpdated,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }

    try {
      final response = await _client.dio.put('/pasien/reminder/$id', data: data);
      final resData = response.data?['data'] is Map
          ? Map<String, dynamic>.from(response.data['data'] as Map)
          : {...data, 'id': id.toString()};
      await StorageService().upsertReminderInCache(resData);
      ReminderNotificationService.instance.onRemindersChanged();
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Pengingat berhasil diperbarui.',
        data: resData,
        statusCode: response.statusCode,
      );
    } catch (e) {
      final updatedLocal = {...data, 'id': id.toString()};
      await StorageService().upsertReminderInCache(updatedLocal);
      ReminderNotificationService.instance.onRemindersChanged();
      return ApiResponse.success(
        message: 'Pengingat diperbarui di perangkat.',
        data: updatedLocal,
      );
    }
  }

  /// PATCH /pasien/reminder/{id}/toggle
  Future<ApiResponse<Map<String, dynamic>>> toggleReminder(
    dynamic id, {
    bool? isActive,
  }) async {
    if (!_isTest) {
      try {
        final pgToggled = await SupabaseAdminService.instance.togglePasienReminder(
          id.toString(),
          forceValue: isActive,
        );
        if (pgToggled != null) {
          await StorageService().upsertReminderInCache(pgToggled);
          ReminderNotificationService.instance.onRemindersChanged();
          return ApiResponse.success(
            message: 'Status pengingat berhasil diubah.',
            data: pgToggled,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }

    try {
      final response = await _client.dio.patch('/pasien/reminder/$id/toggle');
      final resData = response.data?['data'] is Map
          ? Map<String, dynamic>.from(response.data['data'] as Map)
          : <String, dynamic>{'id': id.toString(), if (isActive != null) 'is_active': isActive};
      await StorageService().upsertReminderInCache(resData);
      ReminderNotificationService.instance.onRemindersChanged();
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Status pengingat berhasil diubah.',
        data: resData,
        statusCode: response.statusCode,
      );
    } catch (e) {
      if (isActive != null) {
        await StorageService().upsertReminderInCache({
          'id': id.toString(),
          'is_active': isActive,
          'isActive': isActive,
          'status': isActive ? 'aktif' : 'nonaktif',
        });
      }
      ReminderNotificationService.instance.onRemindersChanged();
      return ApiResponse.success(
        message: 'Status pengingat diubah di perangkat.',
        data: {'id': id.toString(), 'is_active': isActive},
      );
    }
  }

  /// DELETE /pasien/reminder/{id}
  Future<ApiResponse<void>> deleteReminder(dynamic id) async {
    await StorageService().deleteReminderFromCache(id);
    if (!_isTest) {
      try {
        await SupabaseAdminService.instance.deletePasienReminder(id.toString());
        ReminderNotificationService.instance.onRemindersChanged();
        return ApiResponse.success(
          message: 'Pengingat berhasil dihapus.',
          statusCode: 200,
        );
      } catch (_) {}
    }

    try {
      final response = await _client.dio.delete('/pasien/reminder/$id');
      ReminderNotificationService.instance.onRemindersChanged();
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Pengingat berhasil dihapus.',
        statusCode: response.statusCode,
      );
    } catch (e) {
      ReminderNotificationService.instance.onRemindersChanged();
      return ApiResponse.success(
        message: 'Pengingat dihapus dari perangkat.',
      );
    }
  }

  // =========================================================================
  // 3. PROFILE, KONTAK, PASSWORD & FOTO PROFIL
  // =========================================================================

  /// GET /pasien/profile
  Future<ApiResponse<Map<String, dynamic>>> getProfile() async {
    if (!_isTest) {
      try {
        final pgProfile = await SupabaseAdminService.instance.fetchPasienProfile();
        if (pgProfile != null) {
          unawaited(
            SatuSehatService.instance.syncPasienToSatuSehat(
              idPasien: pgProfile['id_pasien']?.toString(),
              nama: pgProfile['nama']?.toString(),
              nik: pgProfile['nik']?.toString(),
              alamat: pgProfile['alamat']?.toString(),
              noHp: pgProfile['no_hp']?.toString(),
              email: pgProfile['email']?.toString(),
              jenisKelamin: pgProfile['jenis_kelamin']?.toString(),
              tanggalLahir: pgProfile['tanggal_lahir']?.toString(),
              golonganDarah: pgProfile['golongan_darah']?.toString(),
              existingIhsNumber: pgProfile['satusehat_ihs_number']?.toString(),
            ),
          );
          return ApiResponse.success(
            message: 'Berhasil memuat profil pasien dari Supabase.',
            data: pgProfile,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }
    try {
      final response = await _client.dio.get('/pasien/profile');
      final resData = response.data?['data'] as Map<String, dynamic>?;
      if (resData != null) {
        unawaited(
          SatuSehatService.instance.syncPasienToSatuSehat(
            idPasien: (resData['id_pasien'] ?? resData['id'])?.toString(),
            nama: resData['nama']?.toString(),
            nik: (resData['nik'] ?? resData['NIK'])?.toString(),
            alamat: resData['alamat']?.toString(),
            noHp: resData['no_hp']?.toString(),
            email: resData['email']?.toString(),
            jenisKelamin: resData['jenis_kelamin']?.toString(),
            tanggalLahir: resData['tanggal_lahir']?.toString(),
            golonganDarah: resData['golongan_darah']?.toString(),
          ),
        );
      }
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat profil pasien.',
        data: resData,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// PUT /pasien/profile
  Future<ApiResponse<Map<String, dynamic>>> updateProfile(Map<String, dynamic> data) async {
    if (!_isTest) {
      try {
        final pgUpdated = await SupabaseAdminService.instance.updatePasienProfile(data);
        if (pgUpdated != null) {
          unawaited(
            SatuSehatService.instance.syncPasienToSatuSehat(
              idPasien: pgUpdated['id_pasien']?.toString(),
              nama: pgUpdated['nama']?.toString(),
              nik: pgUpdated['nik']?.toString(),
              alamat: pgUpdated['alamat']?.toString(),
              noHp: pgUpdated['no_hp']?.toString(),
              email: pgUpdated['email']?.toString(),
              jenisKelamin: pgUpdated['jenis_kelamin']?.toString(),
              tanggalLahir: pgUpdated['tanggal_lahir']?.toString(),
              golonganDarah: pgUpdated['golongan_darah']?.toString(),
              existingIhsNumber: pgUpdated['satusehat_ihs_number']?.toString(),
              forcePushUpdate: true,
            ),
          );
          return ApiResponse.success(
            message: 'Profil & lokasi berhasil diperbarui di database Supabase.',
            data: pgUpdated,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }
    try {
      final response = await _client.dio.put('/pasien/profile', data: data);
      final resData = response.data?['data'] as Map<String, dynamic>?;
      unawaited(
        SatuSehatService.instance.syncPasienToSatuSehat(
          idPasien: (resData?['id_pasien'] ?? resData?['id'])?.toString(),
          nama: (resData?['nama'] ?? data['nama'])?.toString(),
          nik: (resData?['nik'] ?? data['nik'] ?? data['NIK'])?.toString(),
          alamat: (resData?['alamat'] ?? data['alamat'])?.toString(),
          noHp: (resData?['no_hp'] ?? data['no_hp'])?.toString(),
          email: (resData?['email'] ?? data['email'])?.toString(),
          jenisKelamin: (resData?['jenis_kelamin'] ?? data['jenis_kelamin'])?.toString(),
          tanggalLahir: (resData?['tanggal_lahir'] ?? data['tanggal_lahir'])?.toString(),
          golonganDarah: (resData?['golongan_darah'] ?? data['golongan_darah'])?.toString(),
          forcePushUpdate: true,
        ),
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Profil berhasil diperbarui.',
        data: resData,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// Mengambil daftar seluruh Apotek Mitra GIAT di Kota Jember beserta titik koordinat GPS
  Future<ApiResponse<List<Map<String, dynamic>>>> getApotekJemberList() async {
    try {
      final list = await SupabaseAdminService.instance.fetchAllApotekJemberList();
      return ApiResponse.success(
        message: 'Berhasil memuat daftar Apotek Mitra GIAT Kota Jember.',
        data: list,
        statusCode: 200,
      );
    } catch (e) {
      return ApiResponse.error(message: e.toString());
    }
  }

  /// PUT /pasien/profile/nohp
  Future<ApiResponse<Map<String, dynamic>>> updateNoHp(String noHp) async {
    try {
      final response = await _client.dio.put(
        '/pasien/profile/nohp',
        data: {'no_hp': noHp.trim()},
      );
      unawaited(
        SatuSehatService.instance.syncPasienToSatuSehat(
          noHp: noHp.trim(),
          forcePushUpdate: true,
        ),
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Nomor HP berhasil diperbarui.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// PUT /pasien/profile/email
  Future<ApiResponse<Map<String, dynamic>>> updateEmail(String email) async {
    try {
      final response = await _client.dio.put(
        '/pasien/profile/email',
        data: {'email': email.trim().toLowerCase()},
      );
      unawaited(
        SatuSehatService.instance.syncPasienToSatuSehat(
          email: email.trim().toLowerCase(),
          forcePushUpdate: true,
        ),
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Email berhasil diperbarui.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// PUT /pasien/profile/password
  Future<ApiResponse<Map<String, dynamic>>> updatePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    try {
      final response = await _client.dio.put(
        '/pasien/profile/password',
        data: {
          'current_password': currentPassword,
          'password': newPassword,
          'password_confirmation': confirmPassword,
        },
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Kata sandi berhasil diperbarui.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// POST /pasien/profile/foto (Key: 'image')
  Future<ApiResponse<Map<String, dynamic>>> updateFotoProfile(dynamic fileOrPath) async {
    try {
      dynamic uploadData;
      if (fileOrPath is File) {
        final fileName = fileOrPath.path.split(Platform.pathSeparator).last;
        uploadData = FormData.fromMap({
          'image': await MultipartFile.fromFile(
            fileOrPath.path,
            filename: fileName,
          ),
        });
      } else if (fileOrPath is String && fileOrPath.isNotEmpty) {
        if (File(fileOrPath).existsSync()) {
          final fileName = fileOrPath.split(Platform.pathSeparator).last;
          uploadData = FormData.fromMap({
            'image': await MultipartFile.fromFile(fileOrPath, filename: fileName),
          });
        } else {
          uploadData = {
            'foto_profile': fileOrPath,
            'foto_profil': fileOrPath,
            'foto_url': fileOrPath,
            'image_url': fileOrPath,
          };
        }
      }

      final response = await _client.dio.post('/pasien/profile/foto', data: uploadData);
      final raw = response.data;
      Map<String, dynamic>? resData;
      if (raw is Map && raw['data'] is Map) {
        resData = Map<String, dynamic>.from(raw['data'] as Map);
      } else if (raw is Map) {
        resData = Map<String, dynamic>.from(raw);
      }

      return ApiResponse.success(
        message: raw?['message'] ?? 'Foto profil berhasil diperbarui.',
        data: resData,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  // =========================================================================
  // 4. PANTAU (KONDISI HARIAN GINJAL & BERAT BADAN/IMT)
  // =========================================================================

  /// GET /pasien/pantau
  Future<ApiResponse<List<dynamic>>> getPantauHistory() async {
    try {
      final response = await _client.dio.get('/pasien/pantau');
      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);

      // Simpan ke local cache
      if (list.isNotEmpty) {
        final cacheList = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        await StorageService().savePantauHistoryCache(cacheList);
      }

      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat riwayat pemantauan.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      // Fallback ke cache lokal jika server offline / timeout
      final cached = StorageService().getPantauHistoryCache();
      if (cached.isNotEmpty) {
        return ApiResponse.success(
          message: 'Memuat riwayat pemantauan dari penyimpanan lokal.',
          data: cached,
        );
      }
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/pantau/{id}
  Future<ApiResponse<Map<String, dynamic>>> getPantauDetail(dynamic id) async {
    try {
      final response = await _client.dio.get('/pasien/pantau/$id');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat detail pemantauan.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// POST /pasien/pantau
  Future<ApiResponse<Map<String, dynamic>>> storePantau(Map<String, dynamic> data) async {
    final parsedBb = double.tryParse((data['bb'] ?? data['berat_badan'] ?? '0').toString()) ?? 0.0;
    final parsedTb = double.tryParse((data['tb'] ?? data['tinggi_badan'] ?? '0').toString()) ?? 0.0;
    try {
      final response = await _client.dio.post('/pasien/pantau', data: data);
      final resData = response.data?['data'] as Map<String, dynamic>?;
      if (resData != null) {
        await StorageService().addPantauRecordToCache(resData);
      }
      unawaited(
        SatuSehatService.instance.syncPantauToSatuSehat(
          idPantau: resData?['id']?.toString(),
          beratBadan: parsedBb,
          tinggiBadan: parsedTb,
          imt: double.tryParse((resData?['imt'] ?? resData?['bmi'] ?? '0').toString()),
          kondisi: (data['kondisi'] ?? data['kondisi_tubuh'])?.toString(),
          keluhan: data['keluhan']?.toString(),
          detailKeluhan: data['detail_keluhan']?.toString(),
        ),
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Catatan kondisi berhasil disimpan ke server.',
        data: resData,
        statusCode: response.statusCode,
      );
    } catch (e) {
      // Fallback: simpan ke cache lokal agar data pasien tidak hilang saat restart / offline
      final now = DateTime.now();
      final bb = parsedBb;
      final tb = parsedTb;
      final tbMeter = tb > 0 ? tb / 100.0 : 1.7;
      final imt = tbMeter > 0 ? double.parse((bb / (tbMeter * tbMeter)).toStringAsFixed(1)) : 22.5;

      final localRecord = <String, dynamic>{
        'id': 'local_${now.millisecondsSinceEpoch}',
        'bb': bb,
        'tb': tb,
        'berat_badan': bb,
        'tinggi_badan': tb,
        'imt': imt,
        'bmi': imt,
        'kondisi': (data['kondisi'] ?? data['kondisi_tubuh'] ?? 'Baik').toString(),
        'kondisi_tubuh': (data['kondisi'] ?? data['kondisi_tubuh'] ?? 'Baik').toString(),
        'keluhan': (data['keluhan'] ?? 'Tidak Ada').toString(),
        'detail_keluhan': data['detail_keluhan']?.toString() ?? '',
        'catatan': data['catatan']?.toString() ?? '',
        'created_at': now.toIso8601String(),
        'tanggal_pantau': now.toIso8601String(),
        'tanggal': '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}',
      };

      await StorageService().addPantauRecordToCache(localRecord);
      unawaited(
        SatuSehatService.instance.syncPantauToSatuSehat(
          idPantau: localRecord['id']?.toString(),
          beratBadan: bb,
          tinggiBadan: tb,
          imt: imt,
          kondisi: localRecord['kondisi']?.toString(),
          keluhan: localRecord['keluhan']?.toString(),
          detailKeluhan: localRecord['detail_keluhan']?.toString(),
        ),
      );

      return ApiResponse.success(
        message: 'Catatan kondisi berhasil disimpan di perangkat.',
        data: localRecord,
      );
    }
  }

  /// PUT /pasien/pantau/{id}
  Future<ApiResponse<Map<String, dynamic>>> updatePantau(dynamic id, Map<String, dynamic> data) async {
    try {
      final response = await _client.dio.put('/pasien/pantau/$id', data: data);
      unawaited(
        SatuSehatService.instance.syncPantauToSatuSehat(
          idPantau: id?.toString(),
          beratBadan: double.tryParse((data['bb'] ?? data['berat_badan'] ?? '0').toString()) ?? 0.0,
          tinggiBadan: double.tryParse((data['tb'] ?? data['tinggi_badan'] ?? '0').toString()) ?? 0.0,
          kondisi: (data['kondisi'] ?? data['kondisi_tubuh'])?.toString(),
          keluhan: data['keluhan']?.toString(),
          detailKeluhan: data['detail_keluhan']?.toString(),
        ),
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Catatan kondisi berhasil diperbarui.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// DELETE /pasien/pantau/{id}
  Future<ApiResponse<void>> deletePantau(dynamic id) async {
    await StorageService().deletePantauRecordFromCache(id);
    try {
      final response = await _client.dio.delete('/pasien/pantau/$id');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Catatan pemantauan berhasil dihapus.',
        statusCode: response.statusCode,
      );
    } catch (e) {
      // Hapus lokal sudah berhasil
      return ApiResponse.success(
        message: 'Catatan pemantauan dihapus dari perangkat.',
      );
    }
  }

  /// GET /pasien/pantau/summary
  Future<ApiResponse<Map<String, dynamic>>> getPantauSummary() async {
    try {
      final response = await _client.dio.get('/pasien/pantau/summary');
      final summaryData = response.data?['data'] as Map<String, dynamic>?;
      if (summaryData != null) {
        await StorageService().savePantauSummaryCache(summaryData);
      }
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat ringkasan pantau.',
        data: summaryData,
        statusCode: response.statusCode,
      );
    } catch (e) {
      final cachedSummary = StorageService().getPantauSummaryCache();
      if (cachedSummary != null) {
        return ApiResponse.success(
          message: 'Memuat ringkasan pantau dari penyimpanan lokal.',
          data: cachedSummary,
        );
      }
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/pantau/chart?limit=14
  Future<ApiResponse<Map<String, dynamic>>> getPantauChart({int limit = 14}) async {
    try {
      final response = await _client.dio.get('/pasien/pantau/chart', queryParameters: {'limit': limit});
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat grafik pantau.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  // =========================================================================
  // 5. PRAGI (SKRINING RISIKO CKD & CHATBOT AI PRAGI)
  // =========================================================================

  /// GET /api/pasien/pragi/pertanyaan (prioritas Supabase `pragi_pertanyaan`, fallback REST API & default16Pertanyaan)
  Future<ApiResponse<List<PragiPertanyaan>>> getPragiQuestions() async {
    if (!_isTest) {
      try {
        final sbQuestions = await SupabaseAdminService.instance.fetchPragiQuestions();
        if (sbQuestions.isNotEmpty) {
          return ApiResponse.success(
            message: 'Berhasil memuat ${sbQuestions.length} pertanyaan skrining PRAGI dari Supabase.',
            data: sbQuestions,
            statusCode: 200,
          );
        }
      } catch (e) {
        debugPrint('Supabase fetchPragiQuestions fallback: $e');
      }
    }

    try {
      dynamic response;
      try {
        response = await _client.dio.get('/pasien/pragi/pertanyaan');
      } on DioException catch (dioErr) {
        if (dioErr.response?.statusCode == 404) {
          response = await _client.dio.get('/pragi/pertanyaan');
        } else {
          rethrow;
        }
      }
      final raw = response.data;
      List<dynamic> list = [];
      if (raw is Map && raw['data'] is Map && raw['data']['pertanyaan'] is List) {
        list = raw['data']['pertanyaan'] as List;
      } else if (raw is Map && raw['data'] is List) {
        list = raw['data'] as List;
      } else if (raw is Map && raw['pertanyaan'] is List) {
        list = raw['pertanyaan'] as List;
      } else if (raw is List) {
        list = raw;
      }

      final questions = list
          .map((item) => PragiPertanyaan.fromJson(
              item is Map<String, dynamic> ? item : Map<String, dynamic>.from(item as Map)))
          .toList();

      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat pertanyaan skrining PRAGI.',
        data: questions.isNotEmpty ? questions : PragiPertanyaan.default16Pertanyaan,
        statusCode: response.statusCode,
      );
    } catch (e) {
      // Graceful fallback to default 16 standard questions
      return ApiResponse.success(
        message: 'Menggunakan format pertanyaan standar PRAGI (${ApiClient.getErrorMessage(e)})',
        data: PragiPertanyaan.default16Pertanyaan,
      );
    }
  }

  PragiHasilSkrining _buildLocalPragiFallback(Map<String, dynamic> payloadJawaban) {
    int fallbackScore = 0;
    final List<String> faktor = [];
    if (payloadJawaban['HeartDisease']?.toString().toLowerCase() == 'yes' ||
        payloadJawaban['HeartDisease']?.toString().toLowerCase() == 'ya') {
      fallbackScore += 2;
      faktor.add('Riwayat Penyakit Jantung Koroner');
    }
    if (payloadJawaban['Stroke']?.toString().toLowerCase() == 'yes' ||
        payloadJawaban['Stroke']?.toString().toLowerCase() == 'ya') {
      fallbackScore += 2;
      faktor.add('Riwayat Stroke');
    }
    final diabeticVal = (payloadJawaban['Diabetic'] ?? '').toString().toLowerCase();
    if (diabeticVal == 'yes' || diabeticVal.contains('borderline') || diabeticVal == 'ya') {
      fallbackScore += 2;
      faktor.add('Riwayat Gula Darah Tinggi / Diabetes');
    }
    final double bmiVal = double.tryParse(payloadJawaban['BMI']?.toString() ?? '23.0') ?? 23.0;
    if (bmiVal >= 28.0) {
      fallbackScore += 1;
      faktor.add('Indeks Massa Tubuh (BMI) Berlebih / Obesitas');
    }
    if (payloadJawaban['Smoking']?.toString().toLowerCase() == 'yes' ||
        payloadJawaban['Smoking']?.toString().toLowerCase() == 'ya') {
      fallbackScore += 1;
      faktor.add('Kebiasaan Merokok Aktif');
    }
    if (payloadJawaban['PhysicalActivity']?.toString().toLowerCase() == 'no' ||
        payloadJawaban['PhysicalActivity']?.toString().toLowerCase() == 'tidak') {
      fallbackScore += 1;
      faktor.add('Kurang Aktivitas Fisik Rutin');
    }

    final String kat = fallbackScore >= 5
        ? 'tinggi'
        : (fallbackScore >= 2 ? 'sedang' : 'rendah');

    return PragiHasilSkrining(
      idPragi: 'pragi-${DateTime.now().millisecondsSinceEpoch}',
      skor: fallbackScore,
      kategoriRisiko: kat,
      hasilPrediksi: 'Risiko ${kat.toUpperCase()} CKD',
      rekomendasi: kat == 'tinggi'
          ? 'Terdeteksi beberapa faktor risiko signifikan untuk gangguan fungsi ginjal. Disarankan segera jadwalkan konsultasi dokter spesialis ginjal/penyakit dalam.'
          : (kat == 'sedang'
              ? 'Terdapat indikasi risiko sedang. Pertahankan hidrasi optimal, kurangi asupan garam harian, dan pertimbangkan konsultasi dokter.'
              : 'Kondisi profil risiko ginjal Anda terpantau baik. Pertahankan pola hidup sehat dan rutin minum air putih secukupnya.'),
      faktorRisiko: faktor,
      sumberPrediksi: 'klinis_rule_supabase',
      isFallback: true,
      tanggalScreening: DateTime.now().toIso8601String(),
    );
  }

  /// POST /api/pasien/pragi/predict (fallback /api/pasien/pragi/skrining) + Persist Real ke Supabase
  /// Body: 16 biomarker features JSON directly (or wrapped in 'jawaban')
  Future<ApiResponse<PragiHasilSkrining>> submitPragiSkrining(Map<String, dynamic> answers) async {
    final Map<String, dynamic> directPayload = answers.containsKey('jawaban') && answers['jawaban'] is Map
        ? Map<String, dynamic>.from(answers['jawaban'])
        : Map<String, dynamic>.from(answers);

    late PragiHasilSkrining hasil;
    String successMsg = 'Skrining AI PRAGI berhasil diproses dan disimpan.';
    int? statusCode;

    try {
      dynamic response;

      // 1. Try POST /pasien/pragi/predict with direct 16 features
      try {
        response = await _client.dio.post('/pasien/pragi/predict', data: directPayload);
      } on DioException {
        // 2. Try POST /pasien/pragi/skrining with direct features
        try {
          response = await _client.dio.post('/pasien/pragi/skrining', data: directPayload);
        } on DioException {
          // 3. Try with wrapped {"jawaban": ...} on /pasien/pragi/skrining if 422 or 400
          try {
            response = await _client.dio.post(
              '/pasien/pragi/skrining',
              data: {'jawaban': directPayload},
            );
          } on DioException {
            // 4. Try public fallback /pragi/predict
            try {
              response = await _client.dio.post('/pragi/predict', data: directPayload);
            } on DioException {
              // 5. Try public fallback /pragi/skrining
              try {
                response = await _client.dio.post('/pragi/skrining', data: directPayload);
              } on DioException {
                rethrow;
              }
            }
          }
        }
      }

      final raw = response.data;
      final Map<String, dynamic> dataMap = (raw is Map && raw['data'] is Map)
          ? Map<String, dynamic>.from(raw['data'])
          : (raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{});

      hasil = PragiHasilSkrining.fromJson(dataMap);
      successMsg = raw?['message']?.toString() ?? successMsg;
      statusCode = response.statusCode;
    } catch (e) {
      debugPrint('PRAGI REST API fallback to local + Supabase: $e');
      hasil = _buildLocalPragiFallback(directPayload);
    }

    // Pastikan hasil skrining (`pragi_skrining`) & ke-16 detail jawaban (`pragi_jawaban_detail`)
    // selalu tersimpan real di Supabase PostgreSQL!
    if (!_isTest) {
      try {
        final savedId = await SupabaseAdminService.instance.savePragiSkriningAndDetails(
          existingIdPragi: hasil.idPragi,
          jawaban: directPayload,
          totalSkor: hasil.skor,
          kategoriRisiko: hasil.kategoriRisiko,
          rekomendasi: hasil.rekomendasi,
          hasilPrediksi: hasil.hasilPrediksi,
          probabilitas: hasil.probabilitas ?? hasil.probabilityCkd,
          confidencePercent: hasil.confidencePercent,
          sumberPrediksi: hasil.sumberPrediksi,
        );
        if (savedId != null && savedId.isNotEmpty && savedId != hasil.idPragi) {
          hasil = PragiHasilSkrining(
            idPragi: savedId,
            label: hasil.label,
            prediction: hasil.prediction,
            confidencePercent: hasil.confidencePercent,
            probabilityCkd: hasil.probabilityCkd,
            probabilityNoCkd: hasil.probabilityNoCkd,
            kategoriRisiko: hasil.kategoriRisiko,
            hasilPrediksi: hasil.hasilPrediksi,
            skor: hasil.skor,
            probabilitas: hasil.probabilitas,
            rekomendasi: hasil.rekomendasi,
            faktorRisiko: hasil.faktorRisiko,
            sumberPrediksi: hasil.sumberPrediksi,
            isFallback: hasil.isFallback,
            tanggalScreening: hasil.tanggalScreening,
          );
        }
      } catch (e) {
        debugPrint('⚠️ Supabase savePragiSkriningAndDetails notice: $e');
      }
    }

    unawaited(
      SatuSehatService.instance.syncPragiSkriningToSatuSehat(
        idPragi: hasil.idPragi,
        kategoriRisiko: hasil.kategoriRisiko,
        probabilitasPersen: hasil.displayCkdPercentage,
        skor: hasil.skor,
        rekomendasi: hasil.rekomendasi,
      ),
    );

    return ApiResponse.success(
      message: successMsg,
      data: hasil,
      statusCode: statusCode ?? 200,
    );
  }

  /// Legacy submitPragi compatibility
  Future<ApiResponse<Map<String, dynamic>>> submitPragi(Map<String, dynamic> answers) async {
    try {
      final Map<String, dynamic> payload = answers.containsKey('jawaban')
          ? answers
          : {'jawaban': answers};

      dynamic response;
      try {
        response = await _client.dio.post('/pasien/pragi/skrining', data: payload);
      } on DioException catch (dioErr) {
        if (dioErr.response?.statusCode == 404) {
          response = await _client.dio.post('/pasien/skrining', data: payload);
        } else {
          rethrow;
        }
      }
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Hasil skrining berhasil diproses.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/pragi/riwayat (Terintegrasi langsung dengan Supabase `pragi_skrining` + `pragi_jawaban_detail`)
  Future<ApiResponse<List<dynamic>>> getPragiHistory() async {
    if (!_isTest) {
      try {
        final sbList = await SupabaseAdminService.instance.fetchPragiHistoryForPasien();
        return ApiResponse.success(
          message: 'Berhasil memuat ${sbList.length} riwayat skrining PRAGI dari Supabase.',
          data: sbList,
          statusCode: 200,
        );
      } catch (e) {
        debugPrint('Supabase fetchPragiHistoryForPasien fallback: $e');
      }
    }

    try {
      final response = await _client.dio.get('/pasien/pragi/riwayat');
      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat riwayat skrining PRAGI.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/pragi/riwayat/{id}
  Future<ApiResponse<Map<String, dynamic>>> getPragiDetail(dynamic id) async {
    if (!_isTest) {
      try {
        final sbDetail = await SupabaseAdminService.instance.fetchPragiDetailById(id.toString());
        if (sbDetail != null) {
          return ApiResponse.success(
            message: 'Berhasil memuat detail skrining PRAGI dari Supabase.',
            data: sbDetail,
            statusCode: 200,
          );
        }
      } catch (e) {
        debugPrint('Supabase fetchPragiDetailById fallback: $e');
      }
    }

    try {
      final response = await _client.dio.get('/pasien/pragi/riwayat/$id');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat detail riwayat skrining.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/pragi/chat/history (Terintegrasi dengan Supabase `pragi_c*` & REST API)
  Future<ApiResponse<List<dynamic>>> getPragiChatHistory() async {
    if (!_isTest) {
      try {
        final sbChats = await SupabaseAdminService.instance.fetchPragiChatHistory();
        if (sbChats.isNotEmpty) {
          return ApiResponse.success(
            message: 'Berhasil memuat riwayat obrolan PRAGI dari Supabase.',
            data: sbChats,
            statusCode: 200,
          );
        }
      } catch (e) {
        debugPrint('Supabase fetchPragiChatHistory fallback: $e');
      }
    }

    try {
      final response = await _client.dio.get('/pasien/pragi/chat/history');
      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat riwayat obrolan PRAGI.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// POST /pasien/pragi/chat
  /// Body: {"pesan": "..."}
  Future<ApiResponse<Map<String, dynamic>>> chatPragi(String message) async {
    try {
      final Map<String, dynamic> payload = {
        'pesan': message,
        'message': message,
      };
      final response = await _client.dio.post('/pasien/pragi/chat', data: payload);
      final dataMap = response.data?['data'] is Map<String, dynamic>
          ? response.data['data'] as Map<String, dynamic>
          : (response.data is Map<String, dynamic> ? response.data as Map<String, dynamic> : null);

      if (!_isTest && dataMap != null) {
        final replyText = dataMap['reply']?.toString() ??
            dataMap['response']?.toString() ??
            dataMap['pesan']?.toString() ??
            dataMap['message']?.toString() ??
            '';
        if (replyText.isNotEmpty) {
          unawaited(
            SupabaseAdminService.instance.savePragiChatExchange(
              userMessage: message,
              aiReply: replyText,
              saranTindakan: dataMap['saran_tindakan']?.toString() ??
                  dataMap['saran']?.toString() ??
                  dataMap['rekomendasi']?.toString(),
            ),
          );
        }
      }

      return ApiResponse.success(
        message: response.data?['message'] ?? 'Respon PRAGI berhasil diterima.',
        data: dataMap,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// DELETE /pasien/pragi/chat/history
  Future<ApiResponse<void>> deletePragiChatHistory() async {
    if (!_isTest) {
      try {
        await SupabaseAdminService.instance.deletePragiChatHistory();
      } catch (e) {
        debugPrint('Supabase deletePragiChatHistory notice: $e');
      }
    }
    try {
      final response = await _client.dio.delete('/pasien/pragi/chat/history');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Riwayat percakapan berhasil direset.',
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.success(
        message: 'Riwayat percakapan berhasil direset.',
      );
    }
  }

  // =========================================================================
  // 6. OBAT (KATALOG, BELI UMUM, RESEP, RIWAYAT & LACAK)
  // =========================================================================

  /// GET /pasien/obat/katalog
  Future<ApiResponse<List<dynamic>>> getObatList({String? query, String? kategori, String? search}) async {
    if (!_isTest) {
      try {
        final dbList = await SupabaseAdminService.instance.fetchKatalogObat(
          search: search ?? query,
          kategori: kategori,
        );
        if (dbList.isNotEmpty) {
          return ApiResponse.success(
            message: 'Berhasil memuat ${dbList.length} obat dari database.',
            data: dbList,
            statusCode: 200,
          );
        }
      } catch (e) {
        debugPrint('Supabase fetchKatalogObat fallback: $e');
      }
    }

    try {
      final Map<String, dynamic> qParams = {};
      final q = search ?? query;
      if (q != null && q.isNotEmpty) {
        qParams['search'] = q;
        qParams['q'] = q;
      }
      if (kategori != null && kategori.isNotEmpty && kategori != 'Semua') {
        qParams['kategori'] = kategori;
      }
      final response = await _client.dio.get('/pasien/obat/katalog', queryParameters: qParams);
      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat katalog obat.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/obat/katalog/{id}
  Future<ApiResponse<Map<String, dynamic>>> getObatDetail(dynamic id) async {
    try {
      final response = await _client.dio.get('/pasien/obat/katalog/$id');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat rincian obat.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// POST /pasien/obat/beli-umum
  /// Body: {"id_obat": "...", "id_apotek": "...", "jumlah": 2, "alamat_pengiriman": "...", "metode_pembayaran": "midtrans_snap", "mode": "snap"}
  Future<ApiResponse<Map<String, dynamic>>> beliObatUmum(Map<String, dynamic> payload) async {
    try {
      final response = await _client.dio.post('/pasien/obat/beli-umum', data: payload);
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Pesanan obat berhasil dibuat.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// POST /pasien/obat/checkout
  /// Body: {"id_apotek": "...", "alamat_pengiriman": "...", "metode_pembayaran": "midtrans_snap", "mode": "snap", "items": [{"id_obat": "...", "jumlah": 2}]}
  Future<ApiResponse<Map<String, dynamic>>> checkoutObat(Map<String, dynamic> payload) async {
    try {
      final response = await _client.dio.post('/pasien/obat/checkout', data: payload);
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Checkout obat berhasil diproses.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/obat/resep-saya (terintegrasi langsung dengan Supabase PostgreSQL)
  Future<ApiResponse<List<dynamic>>> getResepPasien({String? pasienId}) async {
    if (!_isTest) {
      try {
        final realList = await SupabaseAdminService.instance.fetchResepForPasien(pasienId: pasienId);
        if (realList.isNotEmpty) {
          return ApiResponse.success(
            message: 'Berhasil memuat ${realList.length} resep dokter dari database.',
            data: realList,
            statusCode: 200,
          );
        }
      } catch (e) {
        // Fallback ke REST API jika koneksi direct error
      }
    }

    try {
      final response = await _client.dio.get('/pasien/obat/resep-saya');
      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat resep dokter Anda.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// POST /pasien/obat/beli-resep
  /// Body: {"id_resep": "...", "id_apotek": "...", "alamat_pengiriman": "...", "metode_pembayaran": "midtrans_snap", "mode": "snap"}
  Future<ApiResponse<Map<String, dynamic>>> beliObatResep(Map<String, dynamic> payload) async {
    try {
      final response = await _client.dio.post('/pasien/obat/beli-resep', data: payload);
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Penebusan resep berhasil diajukan.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// POST /pasien/obat/pesanan/{id_pesanan}/snap-token (fallback POST /pasien/obat/pesanan/{id_pesanan}/bayar)
  /// Body: {"mode": "snap", "force_new": false}
  Future<ApiResponse<Map<String, dynamic>>> getSnapTokenObat(
    dynamic idPesanan, {
    bool forceNew = false,
  }) async {
    try {
      dynamic response;
      try {
        response = await _client.dio.post(
          '/pasien/obat/pesanan/$idPesanan/snap-token',
          data: {
            'mode': 'snap',
            'force_new': forceNew,
          },
        );
      } on DioException catch (dioErr) {
        if (dioErr.response?.statusCode == 404 || dioErr.response?.statusCode == 405) {
          response = await _client.dio.post(
            '/pasien/obat/pesanan/$idPesanan/bayar',
            data: {
              'metode_pembayaran': 'midtrans_snap',
              'mode': 'snap',
              'force_new': forceNew,
            },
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
        message: raw?['message'] ?? 'Berhasil memuat Snap Token pesanan obat.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// POST /pasien/obat/pesanan/{id_pesanan}/bayar
  Future<ApiResponse<Map<String, dynamic>>> bayarPesananObat(
    dynamic idPesanan, {
    String metodePembayaran = 'midtrans_snap',
    String mode = 'snap',
    bool forceNew = false,
  }) async {
    try {
      final response = await _client.dio.post(
        '/pasien/obat/pesanan/$idPesanan/bayar',
        data: {
          'metode_pembayaran': metodePembayaran,
          'mode': mode,
          'force_new': forceNew,
        },
      );
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Instruksi pembayaran pesanan berhasil diproses.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/obat/pesanan/{id_pesanan}/status-bayar (Auto-Sync Live ke Midtrans API v2)
  Future<ApiResponse<Map<String, dynamic>>> cekStatusPembayaranObat(dynamic idPesanan) async {
    try {
      final response = await _client.dio.get('/pasien/obat/pesanan/$idPesanan/status-bayar');
      final raw = response.data;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : null);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memeriksa status pembayaran pesanan obat.',
        data: data,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/obat/riwayat-pembelian
  Future<ApiResponse<List<dynamic>>> getRiwayatPembelian() async {
    if (!_isTest) {
      try {
        final pgList = await SupabaseAdminService.instance.fetchPesananForPasien();
        if (pgList.isNotEmpty) {
          return ApiResponse.success(
            message: 'Berhasil memuat ${pgList.length} riwayat pesanan obat dari database.',
            data: pgList,
            statusCode: 200,
          );
        }
      } catch (e) {
        debugPrint('Supabase fetchPesananForPasien fallback: $e');
      }
    }

    try {
      final response = await _client.dio.get('/pasien/obat/riwayat-pembelian');
      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat riwayat pembelian obat.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/obat/pesanan/{id}
  Future<ApiResponse<Map<String, dynamic>>> getDetailPesanan(dynamic id) async {
    if (!_isTest) {
      try {
        final pgDetail = await SupabaseAdminService.instance.fetchDetailPesanan(id);
        if (pgDetail != null) {
          return ApiResponse.success(
            message: 'Berhasil memuat detail pesanan obat.',
            data: pgDetail,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }

    try {
      final response = await _client.dio.get('/pasien/obat/pesanan/$id');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil memuat detail pesanan obat.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /pasien/obat/lacak/{id}
  Future<ApiResponse<Map<String, dynamic>>> lacakPesanan(dynamic id) async {
    if (!_isTest) {
      try {
        final pgDetail = await SupabaseAdminService.instance.fetchDetailPesanan(id);
        if (pgDetail != null) {
          return ApiResponse.success(
            message: 'Berhasil melacak status pesanan obat.',
            data: pgDetail,
            statusCode: 200,
          );
        }
      } catch (_) {}
    }

    try {
      final response = await _client.dio.get('/pasien/obat/lacak/$id');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Berhasil melacak status pesanan obat.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// Tandai resep sebagai sudah ditebus setelah pembayaran berhasil
  Future<ApiResponse<bool>> markResepDitebus(String rxIdOrNo) async {
    if (!_isTest) {
      try {
        final ok = await SupabaseAdminService.instance.markResepSudahDitebus(
          idResep: rxIdOrNo,
          noResep: rxIdOrNo,
        );
        if (ok) {
          return ApiResponse.success(message: 'Resep berhasil ditebus.', data: true);
        }
      } catch (_) {}
    }
    return ApiResponse.success(message: 'Resep berhasil ditebus.', data: true);
  }

  /// POST /pasien/obat/pesanan/{id}/batal
  Future<ApiResponse<Map<String, dynamic>>> batalkanPesanan(dynamic id, {required String alasan}) async {
    try {
      final response = await _client.dio.post(
        '/pasien/obat/pesanan/$id/batal',
        data: {'alasan': alasan},
      );
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Pesanan berhasil dibatalkan.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// POST /pasien/obat/pesanan/{id}/selesai
  Future<ApiResponse<Map<String, dynamic>>> konfirmasiTerimaPesanan(dynamic id) async {
    if (id != null) {
      unawaited(
        SatuSehatService.instance.syncPesananDispenseToSatuSehat(
          idPesananOrNo: id.toString(),
        ),
      );
    }
    try {
      final response = await _client.dio.post('/pasien/obat/pesanan/$id/selesai');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Penerimaan obat berhasil dikonfirmasi.',
        data: response.data?['data'] as Map<String, dynamic>?,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  // =========================================================================
  // 7. NOTIFIKASI (REAL SUPABASE + CACHE)
  // =========================================================================

  /// GET /notifikasi (fallback GET /pasien/notifikasi)
  Future<ApiResponse<List<dynamic>>> getNotifikasi() async {
    if (!_isTest) {
      // Pastikan pengingat yang sudah jatuh tempo telah tercatat sebagai notifikasi
      await ReminderNotificationService.instance.checkDueReminders();
      try {
        final pgList = await SupabaseAdminService.instance.fetchPasienNotifications();
        await StorageService().saveNotificationsCache(pgList);
        final unread = pgList.where((n) => n['is_read'] != true && n['is_read'] != 1).length;
        await StorageService().saveUnreadNotificationCount(unread);
        ReminderNotificationService.instance.unreadCountNotifier.value = unread;
        return ApiResponse.success(
          message: 'Berhasil memuat notifikasi.',
          data: pgList,
          statusCode: 200,
        );
      } catch (_) {}
    }

    try {
      dynamic response;
      try {
        response = await _client.dio.get('/notifikasi');
      } on DioException catch (dioErr) {
        if (dioErr.response?.statusCode == 404) {
          response = await _client.dio.get('/pasien/notifikasi');
        } else {
          rethrow;
        }
      }
      final raw = response.data;
      final List<dynamic> list = ApiClient.extractList(raw);
      if (list.isNotEmpty) {
        final mapped = list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        await StorageService().saveNotificationsCache(mapped);
        return ApiResponse.success(
          message: raw?['message'] ?? 'Berhasil memuat notifikasi.',
          data: list,
          statusCode: response.statusCode,
        );
      }
      final cached = StorageService().getNotificationsCache();
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat notifikasi.',
        data: cached.isNotEmpty ? cached : list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      final cached = StorageService().getNotificationsCache();
      if (cached.isNotEmpty) {
        return ApiResponse.success(
          message: 'Memuat notifikasi dari penyimpanan perangkat.',
          data: cached,
        );
      }
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  /// GET /notifikasi/unread-count
  Future<ApiResponse<int>> getNotifikasiUnreadCount() async {
    if (!_isTest) {
      await ReminderNotificationService.instance.checkDueReminders();
      try {
        final count = await SupabaseAdminService.instance.fetchPasienUnreadNotificationCount();
        await StorageService().saveUnreadNotificationCount(count);
        ReminderNotificationService.instance.unreadCountNotifier.value = count;
        return ApiResponse.success(
          data: count,
          message: 'Berhasil memuat counter notifikasi.',
          statusCode: 200,
        );
      } catch (_) {}
    }

    try {
      final response = await _client.dio.get('/notifikasi/unread-count');
      int count = 0;
      final d = response.data?['data'];
      if (d is Map) {
        count = int.tryParse(d['unread_count']?.toString() ?? '0') ?? 0;
      } else if (d is int) {
        count = d;
      } else if (response.data?['unread_count'] != null) {
        count = int.tryParse(response.data['unread_count'].toString()) ?? 0;
      }
      return ApiResponse.success(
        data: count,
        message: response.data?['message'] ?? 'Berhasil memuat counter notifikasi.',
        statusCode: response.statusCode,
      );
    } catch (e) {
      final cachedCount = StorageService().getUnreadNotificationCount();
      return ApiResponse.success(
        data: cachedCount,
        message: 'Counter notifikasi dari perangkat.',
      );
    }
  }

  /// PATCH /notifikasi/{id}/read
  Future<ApiResponse<void>> markNotificationRead(dynamic id) async {
    await StorageService().markNotificationReadInCache(id);
    if (!_isTest) {
      try {
        await SupabaseAdminService.instance.markNotificationRead(id.toString());
        await ReminderNotificationService.instance.onNotificationsChanged();
        return ApiResponse.success(
          message: 'Notifikasi ditandai dibaca.',
          statusCode: 200,
        );
      } catch (_) {}
    }

    try {
      final response = await _client.dio.patch('/notifikasi/$id/read');
      await ReminderNotificationService.instance.onNotificationsChanged();
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Notifikasi ditandai dibaca.',
        statusCode: response.statusCode,
      );
    } catch (e) {
      await ReminderNotificationService.instance.onNotificationsChanged();
      return ApiResponse.success(message: 'Notifikasi ditandai dibaca.');
    }
  }

  /// POST /notifikasi/read-all
  Future<ApiResponse<void>> markAllNotificationsRead() async {
    await StorageService().markAllNotificationsReadInCache();
    if (!_isTest) {
      try {
        await SupabaseAdminService.instance.markPasienNotificationsAllRead();
        await ReminderNotificationService.instance.onNotificationsChanged();
        return ApiResponse.success(
          message: 'Semua notifikasi telah ditandai dibaca.',
          statusCode: 200,
        );
      } catch (_) {}
    }

    try {
      final response = await _client.dio.post('/notifikasi/read-all');
      await ReminderNotificationService.instance.onNotificationsChanged();
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Semua notifikasi telah ditandai dibaca.',
        statusCode: response.statusCode,
      );
    } catch (e) {
      await ReminderNotificationService.instance.onNotificationsChanged();
      return ApiResponse.success(message: 'Semua notifikasi telah ditandai dibaca.');
    }
  }

  /// DELETE /notifikasi/{id}
  Future<ApiResponse<void>> deleteNotification(dynamic id) async {
    await StorageService().deleteNotificationFromCache(id);
    if (!_isTest) {
      try {
        await SupabaseAdminService.instance.deleteNotification(id.toString());
        await ReminderNotificationService.instance.onNotificationsChanged();
        return ApiResponse.success(
          message: 'Notifikasi berhasil dihapus.',
          statusCode: 200,
        );
      } catch (_) {}
    }

    try {
      final response = await _client.dio.delete('/notifikasi/$id');
      await ReminderNotificationService.instance.onNotificationsChanged();
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Notifikasi berhasil dihapus.',
        statusCode: response.statusCode,
      );
    } catch (e) {
      await ReminderNotificationService.instance.onNotificationsChanged();
      return ApiResponse.success(message: 'Notifikasi dihapus.');
    }
  }

  /// DELETE /notifikasi (Bersihkan semua notifikasi terbaca)
  Future<ApiResponse<void>> clearReadNotifications() async {
    if (!_isTest) {
      try {
        await SupabaseAdminService.instance.clearPasienReadNotifications();
        await ReminderNotificationService.instance.onNotificationsChanged();
        return ApiResponse.success(
          message: 'Notifikasi terbaca berhasil dibersihkan.',
          statusCode: 200,
        );
      } catch (_) {}
    }

    try {
      final response = await _client.dio.delete('/notifikasi');
      return ApiResponse.success(
        message: response.data?['message'] ?? 'Notifikasi terbaca berhasil dibersihkan.',
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }

  // =========================================================================
  // 8. RIWAYAT KONSULTASI PASIEN
  // =========================================================================

  /// GET /pasien/konsultasi/riwayat (fallback GET /konsultasi/riwayat/pasien)
  Future<ApiResponse<List<dynamic>>> getRiwayatKonsultasi() async {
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
      final List<dynamic> list = ApiClient.extractList(raw);
      return ApiResponse.success(
        message: raw?['message'] ?? 'Berhasil memuat riwayat konsultasi pasien.',
        data: list,
        statusCode: response.statusCode,
      );
    } catch (e) {
      return ApiResponse.error(message: ApiClient.getErrorMessage(e));
    }
  }
}
