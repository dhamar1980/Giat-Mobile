import 'dart:io';
import 'package:flutter/material.dart';
import '../../../services/storage_service.dart';
import '../../../services/dokter_api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODEL DATA DOKTER (Berdasarkan Desain & Alur Figma GIAT)
// ─────────────────────────────────────────────────────────────────────────────

class DokterPatient {
  final String id;
  final String name;
  final String initials;
  final int age;
  final String gender;
  final String address;
  final double weightKg;
  final double heightM;
  final String condition;
  final String complaint;
  final String complaintDetail;
  final List<DokterPrescriptionItem> currentMedicines;
  final Color? avatarBgColor;
  final Color? avatarTextColor;
  final String? avatarUrl;
  final String? consultationId;
  final String? paymentStatus;

  const DokterPatient({
    required this.id,
    required this.name,
    required this.initials,
    required this.age,
    required this.gender,
    required this.address,
    required this.weightKg,
    required this.heightM,
    required this.condition,
    required this.complaint,
    required this.complaintDetail,
    required this.currentMedicines,
    this.avatarBgColor,
    this.avatarTextColor,
    this.avatarUrl,
    this.consultationId,
    this.paymentStatus,
  });

  DokterPatient copyWith({
    String? id,
    String? name,
    String? initials,
    int? age,
    String? gender,
    String? address,
    double? weightKg,
    double? heightM,
    String? condition,
    String? complaint,
    String? complaintDetail,
    List<DokterPrescriptionItem>? currentMedicines,
    Color? avatarBgColor,
    Color? avatarTextColor,
    String? avatarUrl,
    String? consultationId,
    String? paymentStatus,
  }) {
    return DokterPatient(
      id: id ?? this.id,
      name: name ?? this.name,
      initials: initials ?? this.initials,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      address: address ?? this.address,
      weightKg: weightKg ?? this.weightKg,
      heightM: heightM ?? this.heightM,
      condition: condition ?? this.condition,
      complaint: complaint ?? this.complaint,
      complaintDetail: complaintDetail ?? this.complaintDetail,
      currentMedicines: currentMedicines ?? this.currentMedicines,
      avatarBgColor: avatarBgColor ?? this.avatarBgColor,
      avatarTextColor: avatarTextColor ?? this.avatarTextColor,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      consultationId: consultationId ?? this.consultationId,
      paymentStatus: paymentStatus ?? this.paymentStatus,
    );
  }
}

class DokterPrescriptionItem {
  final String id;
  final String medicineName;
  final String dose;
  final String frequency;
  final String quantity;
  final String duration;
  final String usageTime; // e.g. "Sesudah Makan", "Pagi hari, Sesudah Makan"
  final String? specialNotes;

  const DokterPrescriptionItem({
    required this.id,
    required this.medicineName,
    required this.dose,
    required this.frequency,
    required this.quantity,
    required this.duration,
    required this.usageTime,
    this.specialNotes,
  });

  DokterPrescriptionItem copyWith({
    String? id,
    String? medicineName,
    String? dose,
    String? frequency,
    String? quantity,
    String? duration,
    String? usageTime,
    String? specialNotes,
  }) {
    return DokterPrescriptionItem(
      id: id ?? this.id,
      medicineName: medicineName ?? this.medicineName,
      dose: dose ?? this.dose,
      frequency: frequency ?? this.frequency,
      quantity: quantity ?? this.quantity,
      duration: duration ?? this.duration,
      usageTime: usageTime ?? this.usageTime,
      specialNotes: specialNotes ?? this.specialNotes,
    );
  }
}

enum KonsultasiStatus {
  berlangsung,
  terjadwal,
  selesai,
}

class DokterConsultation {
  final String id;
  final String patientName;
  final String initials;
  final KonsultasiStatus status;
  final String scheduledTimeText; // e.g. "14:00 WIB" / "Hari ini, 15:30 WIB" / "19 - 09 - 2026"
  final int messageCount;
  final String lastMessage;
  final String lastTime;
  final String patientId;
  final String? avatarUrl;
  final DokterPatient? patient;
  final String? scheduledDate;
  final String? scheduledStartTime;
  final String? scheduledEndTime;
  final List<String>? allConsultationIds;

  const DokterConsultation({
    required this.id,
    required this.patientName,
    required this.initials,
    required this.status,
    required this.scheduledTimeText,
    required this.messageCount,
    required this.lastMessage,
    required this.lastTime,
    required this.patientId,
    this.avatarUrl,
    this.patient,
    this.scheduledDate,
    this.scheduledStartTime,
    this.scheduledEndTime,
    this.allConsultationIds,
  });

  DokterConsultation copyWith({
    String? id,
    String? patientName,
    String? initials,
    KonsultasiStatus? status,
    String? scheduledTimeText,
    int? messageCount,
    String? lastMessage,
    String? lastTime,
    String? patientId,
    String? avatarUrl,
    DokterPatient? patient,
    String? scheduledDate,
    String? scheduledStartTime,
    String? scheduledEndTime,
    List<String>? allConsultationIds,
  }) {
    return DokterConsultation(
      id: id ?? this.id,
      patientName: patientName ?? this.patientName,
      initials: initials ?? this.initials,
      status: status ?? this.status,
      scheduledTimeText: scheduledTimeText ?? this.scheduledTimeText,
      messageCount: messageCount ?? this.messageCount,
      lastMessage: lastMessage ?? this.lastMessage,
      lastTime: lastTime ?? this.lastTime,
      patientId: patientId ?? this.patientId,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      patient: patient ?? this.patient,
      scheduledDate: scheduledDate ?? this.scheduledDate,
      scheduledStartTime: scheduledStartTime ?? this.scheduledStartTime,
      scheduledEndTime: scheduledEndTime ?? this.scheduledEndTime,
      allConsultationIds: allConsultationIds ?? this.allConsultationIds,
    );
  }
}

class DokterScheduleItem {
  final String id;
  final String time;
  final String patientName;
  final String status; // "Selesai" | "Aktif" | "Mendatang" | "Terjadwal" | "Berlangsung"
  final String serviceType;
  final String patientId;
  final String? date;
  final DokterPatient? patient;
  final String? consultationId;

  const DokterScheduleItem({
    required this.id,
    required this.time,
    required this.patientName,
    required this.status,
    this.serviceType = 'Chat Konsultasi',
    required this.patientId,
    this.date,
    this.patient,
    this.consultationId,
  });
}

class DokterNotificationItem {
  final String id;
  final String title;
  final String senderOrCategory;
  final String timeText;
  final String initials;
  final String type; // "konsultasi" | "jadwal" | "sistem"
  final bool isRead;
  final DateTime? rawDateTime;
  final String? message;
  final Map<String, dynamic>? extraData;
  final DokterPatient? patient;
  final String? consultationId;

  const DokterNotificationItem({
    required this.id,
    required this.title,
    required this.senderOrCategory,
    required this.timeText,
    required this.initials,
    required this.type,
    this.isRead = false,
    this.rawDateTime,
    this.message,
    this.extraData,
    this.patient,
    this.consultationId,
  });

  DokterNotificationItem copyWith({
    String? id,
    String? title,
    String? senderOrCategory,
    String? timeText,
    String? initials,
    String? type,
    bool? isRead,
    DateTime? rawDateTime,
    String? message,
    Map<String, dynamic>? extraData,
    DokterPatient? patient,
    String? consultationId,
  }) {
    return DokterNotificationItem(
      id: id ?? this.id,
      title: title ?? this.title,
      senderOrCategory: senderOrCategory ?? this.senderOrCategory,
      timeText: timeText ?? this.timeText,
      initials: initials ?? this.initials,
      type: type ?? this.type,
      isRead: isRead ?? this.isRead,
      rawDateTime: rawDateTime ?? this.rawDateTime,
      message: message ?? this.message,
      extraData: extraData ?? this.extraData,
      patient: patient ?? this.patient,
      consultationId: consultationId ?? this.consultationId,
    );
  }
}

class DokterDeviceSession {
  final String id;
  final String deviceName;
  final String lastActive;
  final String location;
  final bool isCurrent;

  const DokterDeviceSession({
    required this.id,
    required this.deviceName,
    required this.lastActive,
    required this.location,
    required this.isCurrent,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// DATA AWAL (SESUAI DOKUMEN FIGMA)
// ─────────────────────────────────────────────────────────────────────────────

class DokterMockData {
  static final List<DokterPrescriptionItem> initialPrescriptions = [
    const DokterPrescriptionItem(
      id: 'rx-1',
      medicineName: 'Candesartan 8mg',
      dose: '8mg',
      frequency: '1 x 1 hari',
      quantity: '10 Tablet',
      duration: '10 hari',
      usageTime: 'Sesudah Makan',
      specialNotes: 'Minum teratur di waktu yang sama setiap hari.',
    ),
    const DokterPrescriptionItem(
      id: 'rx-2',
      medicineName: 'Furosemide 40mg',
      dose: '40mg',
      frequency: '1 x 1 hari',
      quantity: '5 Tablet',
      duration: '5 hari',
      usageTime: 'Pagi hari, Sesudah Makan',
      specialNotes: 'Dianjurkan diminum di pagi hari.',
    ),
  ];

  static final List<DokterPatient> patients = [
    DokterPatient(
      id: 'p-2',
      name: 'Siti Wijaya',
      initials: 'SW',
      age: 42,
      gender: 'Perempuan',
      address: 'Jalan Merpati 45 Madiun',
      weightKg: 48,
      heightM: 1.60,
      condition: 'Kurang Baik',
      complaint: 'Mudah Lelah',
      complaintDetail: 'Keluhan Pasien kepada dokter....',
      avatarBgColor: const Color(0xFF065A37),
      avatarTextColor: Colors.white,
      currentMedicines: [
        const DokterPrescriptionItem(
          id: 'rx-sw-1',
          medicineName: 'Candesartan 8mg',
          dose: '8mg',
          frequency: '1x1',
          quantity: '10 Tablet',
          duration: '10 hari',
          usageTime: 'Sesudah Makan',
        ),
        const DokterPrescriptionItem(
          id: 'rx-sw-2',
          medicineName: 'Furosemide 40mg',
          dose: '40mg',
          frequency: '1x1',
          quantity: '5 Tablet',
          duration: '5 hari',
          usageTime: 'Pagi hari, Sesudah Makan',
        ),
      ],
    ),
    const DokterPatient(
      id: 'p-3',
      name: 'Lina Norvita',
      initials: 'LN',
      age: 38,
      gender: 'Perempuan',
      address: 'Jl. Ahmad Yani No. 18 Jember',
      weightKg: 52,
      heightM: 1.58,
      condition: 'Stabil',
      complaint: 'Kontrol Rutin',
      complaintDetail: 'Pemeriksaan rutin tekanan darah dan fungsi ginjal bulanan.',
      avatarBgColor: Color(0xFFD0E6ED),
      avatarTextColor: Color(0xFF1E293B),
      currentMedicines: [],
    ),
    DokterPatient(
      id: 'p-1',
      name: 'Budi Santoso',
      initials: 'BS',
      age: 42,
      gender: 'Laki-laki',
      address: 'Jalan Merpati 45 Madiun',
      weightKg: 65,
      heightM: 1.70,
      condition: 'Perlu Pengawasan',
      complaint: 'Follow-up CKD Stage 3',
      complaintDetail: 'Pasien mengeluhkan mudah lelah dan ingin konsultasi mengenai hasil pemeriksaan lab ginjal terbaru.',
      currentMedicines: initialPrescriptions,
    ),
    const DokterPatient(
      id: 'p-4',
      name: 'Lestari Putri',
      initials: 'LP',
      age: 35,
      gender: 'Perempuan',
      address: 'Jl. Mastrip Timur No. 12',
      weightKg: 55,
      heightM: 1.62,
      condition: 'Stabil',
      complaint: 'Evaluasi Terapi Obat',
      complaintDetail: 'Mengevaluasi efek samping obat antihipertensi yang dikonsumsi.',
      currentMedicines: [],
    ),
    const DokterPatient(
      id: 'p-5',
      name: 'Hendra Kurniawan',
      initials: 'HK',
      age: 45,
      gender: 'Laki-laki',
      address: 'Jl. Hayam Wuruk No. 88',
      weightKg: 70,
      heightM: 1.72,
      condition: 'Membaik',
      complaint: 'Pasca Rawat Inap',
      complaintDetail: 'Kondisi ureum dan kreatinin menunjukkan tren perbaikan signifikan.',
      currentMedicines: [],
    ),
    const DokterPatient(
      id: 'p-6',
      name: 'Siti Rahmawati',
      initials: 'SR',
      age: 36,
      gender: 'Perempuan',
      address: 'Jl. Kaliurang KM 5 No. 14 Sleman',
      weightKg: 54,
      heightM: 1.59,
      condition: 'Dalam Pengobatan',
      complaint: 'Kontrol Hipertensi & Ginjal',
      complaintDetail: 'Pasien mengeluhkan pusing ringan di pagi hari dan ingin mengevaluasi keteraturan konsumsi obat hipertensi.',
      avatarBgColor: Color(0xFF065A37),
      avatarTextColor: Colors.white,
      currentMedicines: [
        DokterPrescriptionItem(
          id: 'rx-sr-1',
          medicineName: 'Amlodipine 5mg',
          dose: '5mg',
          frequency: '1x1',
          quantity: '10 Tablet',
          duration: '10 hari',
          usageTime: 'Malam hari, Sesudah Makan',
        ),
      ],
    ),
    const DokterPatient(
      id: 'p-7',
      name: 'Andi Wijaya',
      initials: 'AW',
      age: 40,
      gender: 'Laki-laki',
      address: 'Jl. Sudirman No. 42 Jember',
      weightKg: 68,
      heightM: 1.71,
      condition: 'Stabil',
      complaint: 'Konsultasi Hasil Lab',
      complaintDetail: 'Pasien ingin berkonsultasi mengenai hasil uji kreatinin darah dan estimasi LFG yang baru keluar.',
      avatarBgColor: Color(0xFFD0E6ED),
      avatarTextColor: Color(0xFF1E293B),
      currentMedicines: [],
    ),
  ];

  static final List<DokterConsultation> consultations = [
    const DokterConsultation(
      id: 'c-1',
      patientName: 'Budi Santoso',
      initials: 'BS',
      status: KonsultasiStatus.berlangsung,
      scheduledTimeText: '14:00 WIB',
      messageCount: 2,
      lastMessage: '“Dok, saya sudah mengirim hasil lab”',
      lastTime: '2 menit',
      patientId: 'p-1',
    ),
    const DokterConsultation(
      id: 'c-2',
      patientName: 'Lestari Putri',
      initials: 'LP',
      status: KonsultasiStatus.terjadwal,
      scheduledTimeText: 'Hari ini, 15:30 WIB',
      messageCount: 0,
      lastMessage: 'Konsultasi Terjadwal',
      lastTime: '15:30',
      patientId: 'p-4',
    ),
    const DokterConsultation(
      id: 'c-3',
      patientName: 'Lesti Purnama',
      initials: 'LP',
      status: KonsultasiStatus.terjadwal,
      scheduledTimeText: 'Hari ini, 17:30 WIB',
      messageCount: 0,
      lastMessage: 'Konsultasi Terjadwal',
      lastTime: '17:30',
      patientId: 'p-4',
    ),
    const DokterConsultation(
      id: 'c-4',
      patientName: 'Hendra Kurniawan',
      initials: 'HK',
      status: KonsultasiStatus.selesai,
      scheduledTimeText: '19 - 09 - 2026',
      messageCount: 14,
      lastMessage: 'Terima kasih atas sarannya, Dok.',
      lastTime: 'Selesai',
      patientId: 'p-5',
    ),
  ];

  static final List<DokterScheduleItem> schedules = [
    const DokterScheduleItem(
      id: 'sch-1',
      time: '09:00',
      patientName: 'Siti Wijaya',
      status: 'Selesai',
      patientId: 'p-2',
    ),
    const DokterScheduleItem(
      id: 'sch-2',
      time: '10:00',
      patientName: 'Siti Rahmawati',
      status: 'Aktif',
      patientId: 'p-6',
    ),
    const DokterScheduleItem(
      id: 'sch-3',
      time: '11:00',
      patientName: 'Andi Wijaya',
      status: 'Mendatang',
      patientId: 'p-7',
    ),
  ];

  static final List<DokterNotificationItem> notifications = [
    const DokterNotificationItem(
      id: 'notif-1',
      title: 'Konsultasi Baru',
      senderOrCategory: 'Hermanto Kurniawan',
      timeText: 'Waktu Konsultasi: 19 - 09 - 2026',
      initials: 'HK',
      type: 'konsultasi',
    ),
    const DokterNotificationItem(
      id: 'notif-2',
      title: 'Jadwal konsultasi',
      senderOrCategory: 'Hermanto Kurniawan',
      timeText: '15 menit yang akan datang',
      initials: 'HK',
      type: 'jadwal',
    ),
    const DokterNotificationItem(
      id: 'notif-3',
      title: 'Update Sistem',
      senderOrCategory: 'Perbaikan bug pada bagian profile',
      timeText: '30 menit lalu',
      initials: 'US',
      type: 'sistem',
    ),
  ];

  static final List<DokterDeviceSession> devices = [
    const DokterDeviceSession(
      id: 'dev-1',
      deviceName: 'Smartphoone Android',
      lastActive: 'Terakhir aktif hari ini, 18:42 WIB',
      location: 'Lokasi: Indonesia',
      isCurrent: true,
    ),
    const DokterDeviceSession(
      id: 'dev-2',
      deviceName: 'Iphone 18',
      lastActive: 'Terakhir aktif hari ini, 13:42 WIB',
      location: 'Lokasi: Malaysia',
      isCurrent: false,
    ),
  ];
}

// ─────────────────────────────────────────────────────────────────────────────
// STATE PROFIL DOKTER (Reaktif untuk Foto Profil & Informasi Dokter)
// ─────────────────────────────────────────────────────────────────────────────

class DokterProfileState extends ChangeNotifier {
  static final DokterProfileState instance = DokterProfileState._internal();
  factory DokterProfileState() => instance;
  DokterProfileState._internal();

  String _doctorName = '';
  String _specialty = '';
  String _strNumber = '1234567890123456';
  String _sipNumber = 'SIP/123/456/2023';
  String _institution = 'RSD dr. Soebandi Jember';
  String _practiceAddress = 'Jl. Dr. Soebandi No. 124, Patrang, Jember';
  String _practiceSchedule = 'Senin - Jumat, 09:00 - 17:00';
  double _latitude = -8.1518;
  double _longitude = 113.7153;
  bool _hasCustomCoordinates = false;

  double get latitude => _latitude;
  double get longitude => _longitude;
  bool get hasCustomCoordinates => _hasCustomCoordinates;

  void updatePracticeCoordinates({
    required double lat,
    required double lng,
    String? address,
    String? institutionName,
  }) {
    _latitude = lat;
    _longitude = lng;
    _hasCustomCoordinates = true;
    if (address != null && address.trim().isNotEmpty) {
      _practiceAddress = address.trim();
    }
    if (institutionName != null && institutionName.trim().isNotEmpty) {
      _institution = institutionName.trim();
    }
    notifyListeners();
  }

  String avatarType = 'default'; // 'asset', 'network', 'default'
  String avatarPath = '';
  String get avatarUrl => avatarPath;

  String get doctorName => _doctorName.isNotEmpty ? _doctorName : 'Dr. Andi Pratama';
  set doctorName(String val) {
    if (_doctorName != val) {
      _doctorName = val;
      notifyListeners();
    }
  }

  String get specialty => _specialty.isNotEmpty ? _specialty : 'Spesialis Penyakit Dalam / Ginjal';
  set specialty(String val) {
    if (_specialty != val) {
      _specialty = val;
      notifyListeners();
    }
  }

  String get strNumber => _strNumber;
  set strNumber(String val) {
    if (_strNumber != val) {
      _strNumber = val;
      notifyListeners();
    }
  }

  String get sipNumber => _sipNumber;
  set sipNumber(String val) {
    if (_sipNumber != val) {
      _sipNumber = val;
      notifyListeners();
    }
  }

  String get institution => _institution;
  set institution(String val) {
    if (_institution != val) {
      _institution = val;
      notifyListeners();
    }
  }

  String get practiceAddress => _practiceAddress;
  set practiceAddress(String val) {
    if (_practiceAddress != val) {
      _practiceAddress = val;
      notifyListeners();
    }
  }

  String get practiceSchedule => _practiceSchedule;
  set practiceSchedule(String val) {
    if (_practiceSchedule != val) {
      _practiceSchedule = val;
      notifyListeners();
    }
  }

  void syncFromUser({
    String? name,
    String? spec,
    String? str,
    String? sip,
    String? inst,
    String? address,
    String? schedule,
    String? avatar,
  }) {
    bool changed = false;
    if (name != null && name.trim().isNotEmpty && _doctorName != name.trim()) {
      _doctorName = name.trim();
      changed = true;
    }
    if (spec != null && spec.trim().isNotEmpty && _specialty != spec.trim()) {
      _specialty = spec.trim();
      changed = true;
    }
    if (str != null && str.trim().isNotEmpty && _strNumber != str.trim()) {
      _strNumber = str.trim();
      changed = true;
    }
    if (sip != null && sip.trim().isNotEmpty && _sipNumber != sip.trim()) {
      _sipNumber = sip.trim();
      changed = true;
    }
    if (inst != null && inst.trim().isNotEmpty && _institution != inst.trim()) {
      _institution = inst.trim();
      changed = true;
    }
    if (address != null && address.trim().isNotEmpty && _practiceAddress != address.trim()) {
      _practiceAddress = address.trim();
      changed = true;
    }
    if (schedule != null && schedule.trim().isNotEmpty && _practiceSchedule != schedule.trim()) {
      _practiceSchedule = schedule.trim();
      changed = true;
    }
    if (avatar != null && avatar.trim().isNotEmpty) {
      if (avatar.startsWith('http')) {
        avatarType = 'network';
        avatarPath = avatar.trim();
      } else {
        avatarType = 'asset';
        avatarPath = avatar.trim();
      }
      changed = true;
    }
    if (changed) {
      notifyListeners();
    }
  }

  /// Sinkronkan profil dokter dari StorageService dan API Backend
  Future<void> loadProfile({String? fallbackName}) async {
    try {
      final savedUser = await StorageService().getUser();
      if (savedUser != null && savedUser.nama.isNotEmpty) {
        syncFromUser(
          name: savedUser.nama,
          spec: savedUser.spesialisasi,
          str: savedUser.noStr,
          sip: savedUser.noSip,
          inst: savedUser.instansi,
          avatar: savedUser.fotoProfile,
        );
      } else if (fallbackName != null && fallbackName.isNotEmpty) {
        syncFromUser(name: fallbackName);
      }
    } catch (_) {}

    try {
      final res = await DokterApiService().getProfile(doctorName: fallbackName);
      if (res.success && res.data != null) {
        final data = res.data!;
        final userObj = data['user'] as Map<String, dynamic>?;
        final docObj = data['dokter'] as Map<String, dynamic>? ?? data;

        final fetchedName = userObj?['nama'] ?? docObj['nama'] ?? docObj['name'] ?? fallbackName;
        final fetchedSpec = docObj['spesialisasi'] ?? docObj['specialty'];
        final fetchedStr = docObj['no_str'] ?? docObj['str'];
        final fetchedSip = docObj['no_sip'] ?? docObj['sip'];
        final fetchedInst = docObj['institusi'] ?? docObj['instansi'] ?? docObj['institution'];
        final fetchedAlamat = docObj['alamat_praktik'] ?? docObj['alamat'] ?? fetchedInst;
        final fetchedJadwal = docObj['jadwal_praktik'] ?? docObj['jam_operasional'];
        final fetchedAvatar = userObj?['foto_profile'] ?? userObj?['foto_profil'] ?? docObj['foto_profile'] ?? docObj['foto_profil'];
        final fetchedLat = double.tryParse((docObj['latitude'] ?? '').toString());
        final fetchedLng = double.tryParse((docObj['longitude'] ?? '').toString());

        if (!_hasCustomCoordinates && fetchedLat != null && fetchedLng != null) {
          _latitude = fetchedLat;
          _longitude = fetchedLng;
        }

        syncFromUser(
          name: fetchedName?.toString(),
          spec: fetchedSpec?.toString(),
          str: fetchedStr?.toString(),
          sip: fetchedSip?.toString(),
          inst: fetchedInst?.toString(),
          address: _hasCustomCoordinates ? _practiceAddress : fetchedAlamat?.toString(),
          schedule: fetchedJadwal?.toString(),
          avatar: fetchedAvatar?.toString(),
        );
      }
    } catch (_) {}
  }

  final List<Map<String, String>> presetAvatars = [
    {
      'name': 'Dr. Andi (Klinik)',
      'path': 'assets/images/dokter_apoteker.jpg',
      'type': 'asset',
    },
    {
      'name': 'Dr. Andi (Medis)',
      'path': 'https://images.unsplash.com/photo-1622253692010-333f2da6031d?auto=format&fit=crop&q=80&w=300',
      'type': 'network',
    },
    {
      'name': 'Dr. Siti',
      'path': 'https://images.unsplash.com/photo-1594824813629-87a70197d19a?auto=format&fit=crop&q=80&w=300',
      'type': 'network',
    },
    {
      'name': 'Dr. Budi',
      'path': 'https://images.unsplash.com/photo-1537368910025-700350fe46c7?auto=format&fit=crop&q=80&w=300',
      'type': 'network',
    },
    {
      'name': 'Dr. Anisa',
      'path': 'https://images.unsplash.com/photo-1559839734-2b71ea197ec2?auto=format&fit=crop&q=80&w=300',
      'type': 'network',
    },
  ];

  void updateAvatar({required String type, required String path}) {
    avatarType = type;
    avatarPath = path;
    notifyListeners();
  }

  void resetAvatar() {
    avatarType = 'default';
    avatarPath = '';
    notifyListeners();
  }

  Widget buildAvatarWidget({double size = 96, double iconSize = 48}) {
    if (avatarType == 'default' || avatarPath.isEmpty) {
      return Container(
        width: size,
        height: size,
        color: const Color(0xFFDCFCE7),
        child: Icon(Icons.person_rounded, size: iconSize, color: const Color(0xFF065A37)),
      );
    } else if (avatarType == 'file' || File(avatarPath).existsSync()) {
      return Image.file(
        File(avatarPath),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (c, e, s) => Container(
          width: size,
          height: size,
          color: const Color(0xFFDCFCE7),
          child: Icon(Icons.person_rounded, size: iconSize, color: const Color(0xFF065A37)),
        ),
      );
    } else if (avatarType == 'network' || avatarPath.startsWith('http')) {
      return Image.network(
        avatarPath,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (c, e, s) => Container(
          width: size,
          height: size,
          color: const Color(0xFFDCFCE7),
          child: Icon(Icons.person_rounded, size: iconSize, color: const Color(0xFF065A37)),
        ),
      );
    } else {
      return Image.asset(
        avatarPath,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (c, e, s) => Container(
          width: size,
          height: size,
          color: const Color(0xFFDCFCE7),
          child: Icon(Icons.person_rounded, size: iconSize, color: const Color(0xFF065A37)),
        ),
      );
    }
  }
}

