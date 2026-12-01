import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../config/api_config.dart';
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
// MODEL JADWAL PRAKTIK HARIAN DOKTER (Sinkron ke Booking Konsultasi Pasien)
// ─────────────────────────────────────────────────────────────────────────────

class DokterDayPracticeSchedule {
  final String dayKey; // 'senin' .. 'minggu'
  final String dayName; // 'Senin' .. 'Minggu'
  final String shortDay; // 'S', 'S', 'R', 'K', 'J', 'S', 'M'
  final int weekday; // 1 = Senin .. 7 = Minggu (sesuai DateTime.weekday)
  bool isOpen;
  String openTime; // '09:00'
  String closeTime; // '16:00'
  List<String> slots; // ['09.00', '10.00', '11.00', '13.00', ...]

  DokterDayPracticeSchedule({
    required this.dayKey,
    required this.dayName,
    required this.shortDay,
    required this.weekday,
    required this.isOpen,
    required this.openTime,
    required this.closeTime,
    required List<String> slots,
  }) : slots = normalizeAndSortSlots(slots);

  DokterDayPracticeSchedule copy() {
    return DokterDayPracticeSchedule(
      dayKey: dayKey,
      dayName: dayName,
      shortDay: shortDay,
      weekday: weekday,
      isOpen: isOpen,
      openTime: openTime,
      closeTime: closeTime,
      slots: List<String>.from(slots),
    );
  }

  Map<String, dynamic> toJson() => {
        'hari': dayKey,
        'day_name': dayName,
        'short_day': shortDay,
        'weekday': weekday,
        'is_open': isOpen,
        'jam_buka': normalizeTimeColon(openTime),
        'jam_tutup': normalizeTimeColon(closeTime),
        'slots': normalizeAndSortSlots(slots),
      };

  static const List<Map<String, dynamic>> dayDefinitions = [
    {'key': 'senin', 'name': 'Senin', 'short': 'S', 'weekday': 1},
    {'key': 'selasa', 'name': 'Selasa', 'short': 'S', 'weekday': 2},
    {'key': 'rabu', 'name': 'Rabu', 'short': 'R', 'weekday': 3},
    {'key': 'kamis', 'name': 'Kamis', 'short': 'K', 'weekday': 4},
    {'key': 'jumat', 'name': 'Jumat', 'short': 'J', 'weekday': 5},
    {'key': 'sabtu', 'name': 'Sabtu', 'short': 'S', 'weekday': 6},
    {'key': 'minggu', 'name': 'Minggu', 'short': 'M', 'weekday': 7},
  ];

  static String normalizeTimeColon(String raw, {String fallback = '09:00'}) {
    final m = RegExp(r'(\d{1,2})[:.](\d{1,2})').firstMatch(raw.trim());
    if (m == null) return fallback;
    final h = (int.tryParse(m.group(1)!) ?? 9).clamp(0, 23).toString().padLeft(2, '0');
    final min = (int.tryParse(m.group(2)!) ?? 0).clamp(0, 59).toString().padLeft(2, '0');
    return '$h:$min';
  }

  static String normalizeSlotDot(String raw, {String fallback = '09.00'}) {
    final m = RegExp(r'(\d{1,2})[:.](\d{1,2})').firstMatch(raw.trim());
    if (m == null) return fallback;
    final h = (int.tryParse(m.group(1)!) ?? 9).clamp(0, 23).toString().padLeft(2, '0');
    final min = (int.tryParse(m.group(2)!) ?? 0).clamp(0, 59).toString().padLeft(2, '0');
    return '$h.$min';
  }

  static int _slotMinutes(String slot) {
    final m = RegExp(r'(\d{1,2})[:.](\d{1,2})').firstMatch(slot.trim());
    if (m == null) return 0;
    final h = int.tryParse(m.group(1)!) ?? 0;
    final min = int.tryParse(m.group(2)!) ?? 0;
    return h * 60 + min;
  }

  static List<String> normalizeAndSortSlots(Iterable<dynamic> rawSlots) {
    final set = <String>{};
    for (final s in rawSlots) {
      final str = s?.toString().trim() ?? '';
      if (str.isEmpty) continue;
      if (RegExp(r'^\d{1,2}[:.]\d{1,2}').hasMatch(str)) {
        set.add(normalizeSlotDot(str));
      }
    }
    final list = set.toList();
    list.sort((a, b) => _slotMinutes(a).compareTo(_slotMinutes(b)));
    return list;
  }

  /// Menghasilkan daftar slot jam konsultasi dari rentang jam buka s/d jam tutup
  static List<String> generateSlotsBetween(
    String openTime,
    String closeTime, {
    int intervalMinutes = 60,
    bool skipLunchHour = true,
  }) {
    final startMin = _slotMinutes(openTime);
    final endMin = _slotMinutes(closeTime);
    if (endMin < startMin) return [normalizeSlotDot(openTime)];

    final List<String> result = [];
    int cursor = startMin;
    while (cursor <= endMin) {
      final h = cursor ~/ 60;
      final m = cursor % 60;
      if (!(skipLunchHour && h == 12 && m == 0)) {
        result.add(
          '${h.toString().padLeft(2, '0')}.${m.toString().padLeft(2, '0')}',
        );
      }
      cursor += intervalMinutes;
    }
    return result;
  }

  static List<DokterDayPracticeSchedule> defaultWeeklySchedules() {
    return dayDefinitions.map((def) {
      final key = def['key'] as String;
      final weekday = def['weekday'] as int;
      if (weekday <= 5) {
        return DokterDayPracticeSchedule(
          dayKey: key,
          dayName: def['name'] as String,
          shortDay: def['short'] as String,
          weekday: weekday,
          isOpen: true,
          openTime: '09:00',
          closeTime: '16:00',
          slots: const [
            '09.00',
            '10.00',
            '11.00',
            '13.00',
            '14.00',
            '15.00',
            '16.00',
          ],
        );
      } else if (weekday == 6) {
        return DokterDayPracticeSchedule(
          dayKey: key,
          dayName: def['name'] as String,
          shortDay: def['short'] as String,
          weekday: weekday,
          isOpen: true,
          openTime: '09:00',
          closeTime: '13:00',
          slots: const ['09.00', '10.00', '11.00', '13.00'],
        );
      } else {
        return DokterDayPracticeSchedule(
          dayKey: key,
          dayName: def['name'] as String,
          shortDay: def['short'] as String,
          weekday: weekday,
          isOpen: false,
          openTime: '09:00',
          closeTime: '13:00',
          slots: const [],
        );
      }
    }).toList();
  }

  static List<DokterDayPracticeSchedule> parseWeeklyList(dynamic raw) {
    final defaults = defaultWeeklySchedules();
    if (raw == null) return defaults;

    List<dynamic>? rawList;
    if (raw is List) {
      rawList = raw;
    } else if (raw is String && raw.trim().startsWith('[')) {
      try {
        final decoded = jsonDecode(raw.trim());
        if (decoded is List) rawList = decoded;
      } catch (_) {}
    }
    if (rawList == null || rawList.isEmpty) return defaults;

    final Map<String, Map<String, dynamic>> byKey = {};
    for (final item in rawList) {
      if (item is Map) {
        final m = Map<String, dynamic>.from(item);
        final key = (m['hari'] ?? m['day_key'] ?? m['day_name'] ?? m['dayName'] ?? '')
            .toString()
            .toLowerCase()
            .trim();
        if (key.isNotEmpty) {
          byKey[key] = m;
        }
      }
    }
    if (byKey.isEmpty) return defaults;

    return dayDefinitions.map((def) {
      final key = def['key'] as String;
      final fallbackDay = defaults.firstWhere((d) => d.dayKey == key);
      final found = byKey[key];
      if (found == null) return fallbackDay;

      final isOpen = found['is_open'] == true || found['isOpen'] == true;
      final openColon = normalizeTimeColon(
        (found['jam_buka'] ?? found['openTime'] ?? fallbackDay.openTime).toString(),
        fallback: fallbackDay.openTime,
      );
      final closeColon = normalizeTimeColon(
        (found['jam_tutup'] ?? found['closeTime'] ?? fallbackDay.closeTime).toString(),
        fallback: fallbackDay.closeTime,
      );

      List<String> parsedSlots;
      if (found['slots'] is Iterable) {
        parsedSlots = normalizeAndSortSlots(found['slots'] as Iterable);
      } else if (isOpen) {
        parsedSlots = generateSlotsBetween(openColon, closeColon);
      } else {
        parsedSlots = [];
      }

      return DokterDayPracticeSchedule(
        dayKey: key,
        dayName: def['name'] as String,
        shortDay: def['short'] as String,
        weekday: def['weekday'] as int,
        isOpen: isOpen,
        openTime: openColon,
        closeTime: closeColon,
        slots: parsedSlots,
      );
    }).toList();
  }

  /// Membuat ringkasan jadwal praktik seperti "Senin - Jumat, 09:00 - 16:00 • Sabtu, 09:00 - 13:00"
  static String buildSummaryText(List<DokterDayPracticeSchedule> schedules) {
    final openDays = schedules.where((d) => d.isOpen && d.slots.isNotEmpty).toList();
    if (openDays.isEmpty) {
      return 'Tidak menerima konsultasi sementara';
    }

    final List<String> segments = [];
    int i = 0;
    while (i < schedules.length) {
      final cur = schedules[i];
      if (!cur.isOpen || cur.slots.isEmpty) {
        i++;
        continue;
      }
      final sig = '${cur.openTime}-${cur.closeTime}';
      int j = i;
      while (j + 1 < schedules.length &&
          schedules[j + 1].isOpen &&
          schedules[j + 1].slots.isNotEmpty &&
          '${schedules[j + 1].openTime}-${schedules[j + 1].closeTime}' == sig) {
        j++;
      }
      final dayPart = (i == j)
          ? cur.dayName
          : '${schedules[i].dayName} - ${schedules[j].dayName}';
      segments.add('$dayPart, ${cur.openTime} - ${cur.closeTime}');
      i = j + 1;
    }

    return segments.join(' • ');
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STATE PROFIL DOKTER (Reaktif untuk Foto Profil, Informasi & Jadwal Dokter)
// ─────────────────────────────────────────────────────────────────────────────

class DokterProfileState extends ChangeNotifier {
  static final DokterProfileState instance = DokterProfileState._internal();
  factory DokterProfileState() => instance;
  DokterProfileState._internal();

  static const String _extraCacheKey = 'giat_dokter_profile_extra_v1';

  String _doctorName = '';
  String _specialty = '';
  String _strNumber = '1234567890123456';
  String _sipNumber = 'SIP/123/456/2023';
  String _institution = 'RSD dr. Soebandi Jember';
  String _practiceAddress = 'Jl. Dr. Soebandi No. 124, Patrang, Jember';
  String _practiceSchedule = 'Senin - Jumat, 09:00 - 17:00';
  String _phone = '081234567890';
  String _email = '';
  int _consultationFee = 150000;
  String _experience = '10 tahun';
  String _bioText =
      'Dokter yang memberikan layanan konsultasi kesehatan secara daring melalui GIAT. Berkomitmen untuk memberikan penanganan medis yang akurat dan empati bagi pasien dengan gangguan ginjal dan tekanan darah tinggi.';
  List<DokterDayPracticeSchedule> _weeklySchedules =
      DokterDayPracticeSchedule.defaultWeeklySchedules();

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

  String avatarType = 'default'; // 'asset', 'network', 'file', 'memory', 'default'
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

  String get phone => _phone;
  set phone(String val) {
    if (_phone != val) {
      _phone = val;
      notifyListeners();
    }
  }

  String get email => _email;
  set email(String val) {
    if (_email != val) {
      _email = val;
      notifyListeners();
    }
  }

  static int? parseTarifKonsultasi(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    var s = raw.toString().trim();
    if (s.isEmpty) return null;
    // Strip trailing Indonesian decimal comma e.g. ",00"
    s = s.replaceAll(RegExp(r',\d{1,2}$'), '');
    final cleanNum = s.replaceAll(RegExp(r'[^0-9.]'), '');
    if (cleanNum.isEmpty) return null;
    // Postgres numeric string format e.g. "150000.00" or "150000.5"
    if (RegExp(r'^\d+\.\d{1,2}$').hasMatch(cleanNum)) {
      return double.tryParse(cleanNum)?.round();
    }
    // Thousand separator + decimal e.g. "150.000.00"
    if (RegExp(r'^\d+(\.\d{3})+\.\d{1,2}$').hasMatch(cleanNum)) {
      final withoutDec = cleanNum.replaceFirst(RegExp(r'\.\d{1,2}$'), '');
      return int.tryParse(withoutDec.replaceAll('.', ''));
    }
    return int.tryParse(cleanNum.replaceAll('.', ''));
  }

  static String formatTarifRupiah(int amount) {
    final digits = amount.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]}.',
        );
    return 'Rp $digits';
  }

  int get consultationFee => _consultationFee;
  set consultationFee(int val) {
    if (_consultationFee != val && val >= 0) {
      _consultationFee = val;
      notifyListeners();
    }
  }

  String get formattedConsultationFee => formatTarifRupiah(_consultationFee);

  String get experience => _experience;
  set experience(String val) {
    if (_experience != val) {
      _experience = val;
      notifyListeners();
    }
  }

  String get bioText => _bioText;
  set bioText(String val) {
    if (_bioText != val) {
      _bioText = val;
      notifyListeners();
    }
  }

  List<DokterDayPracticeSchedule> get weeklySchedules =>
      _weeklySchedules.map((d) => d.copy()).toList();

  void updateWeeklySchedules(List<DokterDayPracticeSchedule> updated) {
    _weeklySchedules = updated.map((d) => d.copy()).toList();
    _practiceSchedule = DokterDayPracticeSchedule.buildSummaryText(_weeklySchedules);
    notifyListeners();
  }

  static String _detectAvatarType(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'default';
    if (trimmed.startsWith('data:image/')) return 'memory';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return 'network';
    }
    if (!trimmed.startsWith('assets/') && File(trimmed).existsSync()) {
      return 'file';
    }
    if (trimmed.startsWith('assets/')) return 'asset';
    final resolved = ApiConfig.resolveImageUrl(trimmed);
    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      return 'network';
    }
    return 'asset';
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
    String? phone,
    String? email,
    int? fee,
    String? experience,
    String? bioText,
    List<DokterDayPracticeSchedule>? weeklySchedules,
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
    if (phone != null && phone.trim().isNotEmpty && _phone != phone.trim()) {
      _phone = phone.trim();
      changed = true;
    }
    if (email != null && email.trim().isNotEmpty && _email != email.trim()) {
      _email = email.trim();
      changed = true;
    }
    if (fee != null && fee > 0 && _consultationFee != fee) {
      _consultationFee = fee;
      changed = true;
    }
    if (experience != null && experience.trim().isNotEmpty && _experience != experience.trim()) {
      _experience = experience.trim();
      changed = true;
    }
    if (bioText != null && bioText.trim().isNotEmpty && _bioText != bioText.trim()) {
      _bioText = bioText.trim();
      changed = true;
    }
    if (weeklySchedules != null && weeklySchedules.isNotEmpty) {
      _weeklySchedules = weeklySchedules.map((d) => d.copy()).toList();
      _practiceSchedule = DokterDayPracticeSchedule.buildSummaryText(_weeklySchedules);
      changed = true;
    } else if (schedule != null && schedule.trim().isNotEmpty && _practiceSchedule != schedule.trim()) {
      _practiceSchedule = schedule.trim();
      changed = true;
    }
    if (avatar != null && avatar.trim().isNotEmpty) {
      final trimmed = avatar.trim();
      final detectedType = _detectAvatarType(trimmed);
      final resolvedPath = detectedType == 'network'
          ? ApiConfig.resolveImageUrl(trimmed)
          : trimmed;
      if (avatarType != detectedType || avatarPath != resolvedPath) {
        avatarType = detectedType;
        avatarPath = resolvedPath;
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
    }
  }

  Future<void> saveLocalProfileCache({String? userId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUser = userId != null ? null : await StorageService().getUser();
      final effectiveUserId = (userId ?? savedUser?.id.toString() ?? '').trim();
      final payload = {
        if (effectiveUserId.isNotEmpty) 'cached_user_id': effectiveUserId,
        'nama': _doctorName,
        'spesialisasi': _specialty,
        'no_str': _strNumber,
        'no_sip': _sipNumber,
        'institusi': _institution,
        'alamat_praktik': _practiceAddress,
        'jadwal_praktik': _practiceSchedule,
        'no_hp': _phone,
        'email': _email,
        'tarif_konsultasi': _consultationFee,
        'pengalaman': _experience,
        'bio_text': _bioText,
        'latitude': _latitude,
        'longitude': _longitude,
        'has_custom_coords': _hasCustomCoordinates,
        'avatar_type': avatarType,
        'avatar_path': avatarPath,
        'jadwal_konsultasi': _weeklySchedules.map((d) => d.toJson()).toList(),
      };
      await prefs.setString(_extraCacheKey, jsonEncode(payload));
    } catch (_) {}
  }

  Future<void> clearLocalProfileCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_extraCacheKey);
    } catch (_) {}
  }

  Future<void> resetForLogout() async {
    _doctorName = '';
    _specialty = '';
    _strNumber = '1234567890123456';
    _sipNumber = 'SIP/123/456/2023';
    _institution = 'RSD dr. Soebandi Jember';
    _practiceAddress = 'Jl. Dr. Soebandi No. 124, Patrang, Jember';
    _practiceSchedule = 'Senin - Jumat, 09:00 - 17:00';
    _phone = '081234567890';
    _email = '';
    _consultationFee = 150000;
    _experience = '10 tahun';
    _bioText =
        'Dokter yang memberikan layanan konsultasi kesehatan secara daring melalui GIAT. Berkomitmen untuk memberikan penanganan medis yang akurat dan empati bagi pasien dengan gangguan ginjal dan tekanan darah tinggi.';
    _weeklySchedules = DokterDayPracticeSchedule.defaultWeeklySchedules();
    _latitude = -8.1518;
    _longitude = 113.7153;
    _hasCustomCoordinates = false;
    avatarType = 'default';
    avatarPath = '';
    notifyListeners();
    await clearLocalProfileCache();
  }

  /// Terapkan peta profil dokter hasil fetch/update Supabase atau API ke state
  void applyProfileMap(
    Map<String, dynamic> data, {
    String? fallbackName,
    bool forceRefreshCoordinates = false,
  }) {
    final userObj = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : null;
    final docObj = data['dokter'] is Map
        ? Map<String, dynamic>.from(data['dokter'] as Map)
        : data;

    final fetchedName =
        userObj?['nama'] ?? docObj['nama'] ?? docObj['name'] ?? fallbackName;
    final fetchedSpec = docObj['spesialisasi'] ?? docObj['specialty'];
    final fetchedStr = docObj['no_str'] ?? docObj['str'];
    final fetchedSip = docObj['no_sip'] ?? docObj['sip'];
    final fetchedInst =
        docObj['institusi'] ?? docObj['instansi'] ?? docObj['institution'];
    final fetchedAlamat =
        docObj['alamat_praktik'] ?? docObj['alamat'] ?? fetchedInst;
    final fetchedJadwal = docObj['jadwal_praktik'] ?? docObj['jam_operasional'];
    final fetchedAvatar = userObj?['foto_profile'] ??
        userObj?['foto_profil'] ??
        docObj['foto_profile'] ??
        docObj['foto_profil'];
    final fetchedPhone = docObj['no_hp'] ?? userObj?['no_hp'];
    final fetchedEmail = userObj?['email'] ?? docObj['email'];
    final fetchedFee = parseTarifKonsultasi(
      docObj['tarif_konsultasi'] ?? docObj['biaya_konsultasi'],
    );
    final fetchedExp = docObj['pengalaman'] ?? docObj['experience'];
    final fetchedBioText = docObj['bio_text'] ?? docObj['tentang_dokter'];
    final fetchedWeekly = docObj['jadwal_konsultasi'] != null
        ? DokterDayPracticeSchedule.parseWeeklyList(docObj['jadwal_konsultasi'])
        : null;
    final fetchedLat = double.tryParse((docObj['latitude'] ?? '').toString());
    final fetchedLng = double.tryParse((docObj['longitude'] ?? '').toString());

    if ((forceRefreshCoordinates || !_hasCustomCoordinates) &&
        fetchedLat != null &&
        fetchedLng != null) {
      _latitude = fetchedLat;
      _longitude = fetchedLng;
      if (forceRefreshCoordinates) {
        _hasCustomCoordinates = false;
      }
    }

    syncFromUser(
      name: fetchedName?.toString(),
      spec: fetchedSpec?.toString(),
      str: fetchedStr?.toString(),
      sip: fetchedSip?.toString(),
      inst: fetchedInst?.toString(),
      address: (!forceRefreshCoordinates && _hasCustomCoordinates)
          ? _practiceAddress
          : fetchedAlamat?.toString(),
      schedule: fetchedJadwal?.toString(),
      avatar: fetchedAvatar?.toString(),
      phone: fetchedPhone?.toString(),
      email: fetchedEmail?.toString(),
      fee: fetchedFee,
      experience: fetchedExp?.toString(),
      bioText: fetchedBioText?.toString(),
      weeklySchedules: fetchedWeekly,
    );
  }

  /// Sinkronkan profil dokter dari StorageService, cache lokal, dan API Backend / Supabase
  Future<void> loadProfile({String? fallbackName}) async {
    String? currentUserId;
    try {
      final savedUser = await StorageService().getUser();
      if (savedUser != null && savedUser.nama.isNotEmpty) {
        currentUserId = savedUser.id.toString().trim();
        syncFromUser(
          name: savedUser.nama,
          spec: savedUser.spesialisasi,
          str: savedUser.noStr,
          sip: savedUser.noSip,
          inst: savedUser.instansi,
          phone: savedUser.noHp,
          email: savedUser.email,
          avatar: savedUser.fotoProfile,
        );
      } else if (fallbackName != null && fallbackName.isNotEmpty) {
        syncFromUser(name: fallbackName);
      }
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      final rawExtra = prefs.getString(_extraCacheKey);
      if (rawExtra != null && rawExtra.isNotEmpty) {
        final decoded = jsonDecode(rawExtra);
        if (decoded is Map) {
          final m = Map<String, dynamic>.from(decoded);
          final cachedUid = m['cached_user_id']?.toString().trim();
          final sameAccount = cachedUid == null ||
              cachedUid.isEmpty ||
              currentUserId == null ||
              currentUserId.isEmpty ||
              cachedUid == currentUserId;
          if (sameAccount) {
            final cachedSchedules = m['jadwal_konsultasi'] != null
                ? DokterDayPracticeSchedule.parseWeeklyList(m['jadwal_konsultasi'])
                : null;
            syncFromUser(
              address: m['alamat_praktik']?.toString(),
              schedule: m['jadwal_praktik']?.toString(),
              phone: m['no_hp']?.toString(),
              email: m['email']?.toString(),
              fee: parseTarifKonsultasi(m['tarif_konsultasi']),
              experience: m['pengalaman']?.toString(),
              bioText: m['bio_text']?.toString(),
              weeklySchedules: cachedSchedules,
            );
          }
        }
      }
    } catch (_) {}

    try {
      final res = await DokterApiService().getProfile(doctorName: fallbackName);
      if (res.success && res.data != null) {
        applyProfileMap(
          res.data!,
          fallbackName: fallbackName,
          forceRefreshCoordinates: true,
        );
        await saveLocalProfileCache(userId: currentUserId);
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

  /// Helper universal untuk me-render foto profil dokter (Data URI base64, File lokal, Network URL, maupun Asset)
  static Widget buildAnyDoctorAvatar(
    String? rawPath, {
    String? explicitType,
    double width = 96,
    double height = 96,
    double iconSize = 48,
    BoxFit fit = BoxFit.cover,
  }) {
    Widget fallback() => Container(
          width: width,
          height: height,
          color: const Color(0xFFDCFCE7),
          child: Icon(
            Icons.person_rounded,
            size: iconSize,
            color: const Color(0xFF065A37),
          ),
        );

    final trimmed = rawPath?.trim() ?? '';
    final type = explicitType ?? _detectAvatarType(trimmed);
    if (type == 'default' || trimmed.isEmpty) {
      return fallback();
    }

    if (type == 'memory' || trimmed.startsWith('data:image/')) {
      try {
        final commaIdx = trimmed.indexOf(',');
        final b64 = commaIdx != -1 ? trimmed.substring(commaIdx + 1) : trimmed;
        final bytes = base64Decode(b64);
        return Image.memory(
          bytes,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, _, _) => fallback(),
        );
      } catch (_) {
        return fallback();
      }
    }

    if (type == 'file' || (!trimmed.startsWith('http') && !trimmed.startsWith('assets/') && File(trimmed).existsSync())) {
      return Image.file(
        File(trimmed),
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => fallback(),
      );
    }

    if (type == 'network' || trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Image.network(
        ApiConfig.resolveImageUrl(trimmed),
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => fallback(),
      );
    }

    return Image.asset(
      trimmed,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, _, _) => fallback(),
    );
  }

  Widget buildAvatarWidget({double size = 96, double iconSize = 48}) {
    return buildAnyDoctorAvatar(
      avatarPath,
      explicitType: avatarType,
      width: size,
      height: size,
      iconSize: iconSize,
    );
  }
}

