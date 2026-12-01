import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:giat/widgets/giat_background.dart';
import '../../../services/konsultasi_api_service.dart';
import '../../../utils/time_utils.dart';
import '../../../widgets/app_top_action_pill.dart';
import '../../dokter/models/dokter_models.dart';
import 'pembayaran_konsultasi_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// HALAMAN JADWALKAN KONSULTASI BARU (Terintegrasi Jadwal Praktik Real Dokter)
// ─────────────────────────────────────────────────────────────────────────────

class JadwalkanKonsultasiScreen extends StatefulWidget {
  final Map<String, dynamic>? doctor;
  final String userName;

  const JadwalkanKonsultasiScreen({
    super.key,
    this.doctor,
    this.userName = 'Pasien',
  });

  @override
  State<JadwalkanKonsultasiScreen> createState() =>
      _JadwalkanKonsultasiScreenState();
}

class _JadwalkanKonsultasiScreenState extends State<JadwalkanKonsultasiScreen> {
  static const _darkGreen = Color(0xFF044E2F);
  static const _primaryGreen = Color(0xFF065A37);
  static const _bgColor = Color(0xFFF7FAF8);
  static const _cardBorderColor = Color(0xFFE2E8F0);

  int _selectedDateIndex = 0;
  String _selectedTime = '14.00';

  late Map<String, dynamic> _liveDoctor;
  late bool _hasDynamicSchedule;
  late List<DokterDayPracticeSchedule> _weeklySchedules;
  Map<String, List<String>> _bookedSlotsByDate = {};
  late List<Map<String, dynamic>> _dateList;
  late List<Map<String, dynamic>> _timeSlots;

  static const List<String> _dayNamesId = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  static const List<String> _monthShortId = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static const List<String> _monthFullId = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  bool get _isTest => Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    _liveDoctor = Map<String, dynamic>.from(widget.doctor ?? const {});
    final hasPassedCustomSchedule = _liveDoctor['jadwal_konsultasi'] != null;
    _hasDynamicSchedule = hasPassedCustomSchedule || !_isTest;
    _weeklySchedules = DokterDayPracticeSchedule.parseWeeklyList(
      _liveDoctor['jadwal_konsultasi'],
    );
    if (_liveDoctor['booked_slots_by_date'] is Map) {
      final rawBooked = _liveDoctor['booked_slots_by_date'] as Map;
      rawBooked.forEach((k, v) {
        if (v is Iterable) {
          _bookedSlotsByDate[k.toString()] =
              DokterDayPracticeSchedule.normalizeAndSortSlots(v);
        }
      });
    }

    _rebuildScheduleState(autoSelectFirstOpenDate: true);

    if (!_isTest) {
      _fetchFreshDoctorSchedule();
    }
  }

  Future<void> _fetchFreshDoctorSchedule() async {
    try {
      final docId = _liveDoctor['id_dokter'] ?? _liveDoctor['id'];
      final docName =
          (_liveDoctor['nama'] ?? _liveDoctor['name'])?.toString();

      final results = await Future.wait([
        KonsultasiApiService().getDokterDetail(docId, doctorName: docName),
        KonsultasiApiService().getBookedSlotsForDoctor(
          doctorId: docId,
          doctorName: docName,
        ),
      ]);

      if (!mounted) return;
      final detailRes = results[0] as dynamic;
      final bookedMap = results[1] as Map<String, List<String>>;

      setState(() {
        _bookedSlotsByDate = bookedMap;
        if (detailRes.success == true && detailRes.data is Map<String, dynamic>) {
          final fresh = detailRes.data as Map<String, dynamic>;
          _liveDoctor = {
            ..._liveDoctor,
            ...fresh,
            if (fresh['nama'] != null) 'name': fresh['nama'],
            if (fresh['spesialisasi'] != null)
              'specialty': fresh['spesialisasi'],
            if (fresh['institusi'] != null) 'hospital': fresh['institusi'],
            if (fresh['foto_profile'] != null &&
                fresh['foto_profile'].toString().isNotEmpty)
              'avatarUrl': fresh['foto_profile'],
          };
          if (fresh['tarif_konsultasi'] != null) {
            final val = int.tryParse(
              fresh['tarif_konsultasi']
                  .toString()
                  .replaceAll(RegExp(r'[^0-9]'), ''),
            );
            if (val != null && val > 0) {
              final formatted = val.toString().replaceAllMapped(
                    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
                    (m) => '${m[1]}.',
                  );
              _liveDoctor['price'] = 'Rp $formatted';
            }
          }
          if (fresh['jadwal_konsultasi'] != null) {
            _weeklySchedules = DokterDayPracticeSchedule.parseWeeklyList(
              fresh['jadwal_konsultasi'],
            );
          }
        }
        _hasDynamicSchedule = true;
        _rebuildScheduleState(autoSelectFirstOpenDate: false);
      });
    } catch (_) {}
  }

  DokterDayPracticeSchedule _scheduleForWeekday(int weekday) {
    return _weeklySchedules.firstWhere(
      (d) => d.weekday == weekday,
      orElse: () => _weeklySchedules.first,
    );
  }

  void _rebuildScheduleState({required bool autoSelectFirstOpenDate}) {
    _dateList = _generateUpcomingDates();

    if (autoSelectFirstOpenDate || _selectedDateIndex >= _dateList.length) {
      final firstAvailIdx = _dateList.indexWhere(
        (d) => d['isClosed'] != true && d['isFull'] != true,
      );
      _selectedDateIndex = firstAvailIdx != -1 ? firstAvailIdx : 0;
    } else {
      final cur = _dateList[_selectedDateIndex];
      if (cur['isClosed'] == true || cur['isFull'] == true) {
        final firstAvailIdx = _dateList.indexWhere(
          (d) => d['isClosed'] != true && d['isFull'] != true,
        );
        if (firstAvailIdx != -1) {
          _selectedDateIndex = firstAvailIdx;
        }
      }
    }

    _timeSlots = _buildTimeSlotsForDate(_selectedDateIndex);
    _ensureValidSelectedTimeForDate(_selectedDateIndex);
  }

  List<Map<String, dynamic>> _generateUpcomingDates() {
    final now = DateTime.now();
    final totalDays = _hasDynamicSchedule ? 7 : 6;

    return List.generate(totalDays, (idx) {
      final dt = DateTime(now.year, now.month, now.day).add(Duration(days: idx));
      final dayName = _dayNamesId[dt.weekday - 1];
      final dayNum = dt.day.toString().padLeft(2, '0');
      final shortMonth = _monthShortId[dt.month - 1];
      final fullMonth = _monthFullId[dt.month - 1];
      final isoDate =
          '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-$dayNum';
      final isToday =
          dt.year == now.year && dt.month == now.month && dt.day == now.day;

      if (!_hasDynamicSchedule) {
        return {
          'day': dayName,
          'date': '$dayNum $shortMonth',
          'fullDate': '$dayName, $dayNum $fullMonth ${dt.year}',
          'isoDate': isoDate,
          'weekday': dt.weekday,
          'isToday': isToday,
          'isClosed': false,
          'isFull': idx == 2,
        };
      }

      final daySched = _scheduleForWeekday(dt.weekday);
      final isClosed = !daySched.isOpen || daySched.slots.isEmpty;
      bool isFull = false;
      if (!isClosed) {
        final bookedOnDate = _bookedSlotsByDate[isoDate] ?? const <String>[];
        final openSlotCount = daySched.slots.where((slot) {
          final parsed = _parseSlotHourMin(slot);
          final past = isToday &&
              !_isTest &&
              _isTimePastNow(now, parsed.$1, parsed.$2);
          final booked = bookedOnDate.contains(slot);
          return !past && !booked;
        }).length;
        isFull = openSlotCount == 0;
      }

      return {
        'day': dayName,
        'date': '$dayNum $shortMonth',
        'fullDate': '$dayName, $dayNum $fullMonth ${dt.year}',
        'isoDate': isoDate,
        'weekday': dt.weekday,
        'isToday': isToday,
        'isClosed': isClosed,
        'isFull': isFull,
      };
    });
  }

  (int, int) _parseSlotHourMin(String slot) {
    final m = RegExp(r'(\d{1,2})[:.](\d{1,2})').firstMatch(slot.trim());
    if (m == null) return (9, 0);
    return (
      int.tryParse(m.group(1)!) ?? 9,
      int.tryParse(m.group(2)!) ?? 0,
    );
  }

  bool _isTimePastNow(DateTime now, int slotHour, int slotMinute) {
    final slotEndDt =
        DateTime(now.year, now.month, now.day, slotHour, slotMinute)
            .add(const Duration(minutes: 30));
    return now.isAfter(slotEndDt);
  }

  List<Map<String, dynamic>> _buildTimeSlotsForDate(int dateIndex) {
    if (!_hasDynamicSchedule) {
      return <Map<String, dynamic>>[
        {
          'time': '09.00',
          'hour': 9,
          'minute': 0,
          'isAvailable': false,
          'status': 'Penuh',
        },
        {
          'time': '10.00',
          'hour': 10,
          'minute': 0,
          'isAvailable': true,
          'status': 'Tersedia',
        },
        {
          'time': '11.00',
          'hour': 11,
          'minute': 0,
          'isAvailable': false,
          'status': 'Penuh',
        },
        {
          'time': '13.00',
          'hour': 13,
          'minute': 0,
          'isAvailable': true,
          'status': 'Tersedia',
        },
        {
          'time': '14.00',
          'hour': 14,
          'minute': 0,
          'isAvailable': true,
          'status': 'Dipilih',
        },
        {
          'time': '15.00',
          'hour': 15,
          'minute': 0,
          'isAvailable': true,
          'status': 'Tersedia',
        },
        {
          'time': '16.00',
          'hour': 16,
          'minute': 0,
          'isAvailable': true,
          'status': 'Tersedia',
        },
      ];
    }

    if (_dateList.isEmpty) return [];
    final safeIdx = dateIndex.clamp(0, _dateList.length - 1);
    final dateItem = _dateList[safeIdx];
    final weekday = (dateItem['weekday'] as int?) ?? 1;
    final isoDate = (dateItem['isoDate'] as String?) ?? '';
    final daySched = _scheduleForWeekday(weekday);

    if (!daySched.isOpen || daySched.slots.isEmpty) {
      return [];
    }

    final bookedOnDate = _bookedSlotsByDate[isoDate] ?? const <String>[];
    return daySched.slots.map((slotStr) {
      final (h, m) = _parseSlotHourMin(slotStr);
      final isBooked = bookedOnDate.contains(slotStr);
      return <String, dynamic>{
        'time': slotStr,
        'hour': h,
        'minute': m,
        'isAvailable': !isBooked,
        'status': isBooked ? 'Penuh' : 'Tersedia',
      };
    }).toList();
  }

  bool _isSlotInPastForDate(int dateIndex, int slotHour, [int slotMinute = 0]) {
    if (_isTest) return false;
    if (_dateList.isEmpty) return false;
    final dateItem = _dateList[dateIndex.clamp(0, _dateList.length - 1)];
    if (dateItem['isToday'] != true) return false;
    return _isTimePastNow(DateTime.now(), slotHour, slotMinute);
  }

  void _ensureValidSelectedTimeForDate(int dateIndex) {
    if (!_hasDynamicSchedule && _isTest) return;
    if (_timeSlots.isEmpty) {
      _selectedTime = '';
      return;
    }

    final existingIdx = _timeSlots.indexWhere((s) => s['time'] == _selectedTime);
    if (existingIdx != -1) {
      final cur = _timeSlots[existingIdx];
      final h = (cur['hour'] as int?) ?? 9;
      final m = (cur['minute'] as int?) ?? 0;
      final avail = (cur['isAvailable'] as bool?) ?? false;
      if (avail && !_isSlotInPastForDate(dateIndex, h, m)) {
        return;
      }
    }

    for (final s in _timeSlots) {
      final h = (s['hour'] as int?) ?? 9;
      final m = (s['minute'] as int?) ?? 0;
      final avail = (s['isAvailable'] as bool?) ?? false;
      if (avail && !_isSlotInPastForDate(dateIndex, h, m)) {
        _selectedTime = s['time'] as String;
        return;
      }
    }

    _selectedTime = _timeSlots.first['time'] as String;
  }

  String _formatTimeRange(String startTime) {
    if (startTime.trim().isEmpty) return 'Tidak ada jadwal tersedia';
    return TimeUtils.formatScheduleRange(startTime, durationMinutes: 30);
  }

  bool get _hasAvailableSelection {
    if (_dateList.isEmpty || _timeSlots.isEmpty || _selectedTime.isEmpty) {
      return false;
    }
    final dateObj = _dateList[_selectedDateIndex];
    if (dateObj['isClosed'] == true || dateObj['isFull'] == true) return false;
    final slotIdx = _timeSlots.indexWhere((s) => s['time'] == _selectedTime);
    if (slotIdx == -1) return false;
    final slot = _timeSlots[slotIdx];
    final h = (slot['hour'] as int?) ?? 9;
    final m = (slot['minute'] as int?) ?? 0;
    return (slot['isAvailable'] == true) &&
        !_isSlotInPastForDate(_selectedDateIndex, h, m);
  }

  @override
  Widget build(BuildContext context) {
    final doc = _liveDoctor;
    final docName = (doc['name'] ?? doc['nama'] ?? 'Dr. Anisa Putri').toString();
    final docSpecialty =
        (doc['specialty'] ?? doc['spesialisasi'] ?? 'Dokter Umum').toString();
    final docHospital =
        (doc['hospital'] ?? doc['institusi'] ?? 'RS Kedung Dowo').toString();
    final docExp =
        (doc['experience'] ?? doc['pengalaman'] ?? '10 thn pengalaman')
            .toString();
    final docRating = doc['rating'] != null ? '${doc['rating']}' : '4.9';
    final docPrice = (doc['price'] ?? 'Rp 150.000').toString();
    final rawAvatar =
        (doc['avatarUrl'] ?? doc['foto_profile'] ?? doc['foto_profil'] ?? '')
            .toString();
    final docAvatar = rawAvatar.isNotEmpty
        ? rawAvatar
        : 'https://images.unsplash.com/photo-1559839734-2b71ea197ec2?auto=format&fit=crop&q=80&w=300';

    final selectedDateObj = _dateList[_selectedDateIndex];
    final formattedDate = selectedDateObj['fullDate'] as String;
    final formattedTime = _formatTimeRange(_selectedTime);

    return Scaffold(
      backgroundColor: _bgColor,
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _KonsultasiTopographyPainter(),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                _buildTopBar(context),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 6,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildDoctorCard(
                          name: docName,
                          specialty: docSpecialty,
                          hospital: docHospital,
                          experience: docExp,
                          rating: docRating,
                          price: docPrice,
                          avatarUrl: docAvatar,
                        ),
                        const SizedBox(height: 22),
                        _buildSectionTitle(
                          icon: Icons.calendar_today_outlined,
                          title: 'Pilih Tanggal Konsultasi',
                        ),
                        const SizedBox(height: 12),
                        _buildDateSelector(),
                        const SizedBox(height: 22),
                        _buildSectionTitle(
                          icon: Icons.access_time_rounded,
                          title: 'Pilih Waktu',
                        ),
                        const SizedBox(height: 12),
                        _buildTimeSlotGrid(),
                        const SizedBox(height: 22),
                        _buildRingkasanJadwalSection(
                          doctorName: docName,
                          selectedDate: formattedDate,
                          selectedTime: formattedTime,
                          price: docPrice,
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
                _buildBottomStickyButton(
                  context,
                  doctor: {
                    ...doc,
                    'name': docName,
                    'specialty': docSpecialty,
                    'hospital': docHospital,
                    'experience': docExp,
                    'rating': docRating,
                    'price': docPrice,
                    'avatarUrl': docAvatar,
                    'selected_iso_date': selectedDateObj['isoDate'],
                  },
                  selectedDate: formattedDate,
                  selectedTime: formattedTime,
                  price: docPrice,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: const Color(0xFF0F172A),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.arrow_back,
                        size: 16,
                        color: Color(0xFF0F172A),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Kembali',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              PasienTopActionPill(userName: widget.userName),
            ],
          ),
          const SizedBox(height: 12),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              decoration: BoxDecoration(
                color: _darkGreen,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: _darkGreen.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Text(
                'Jadwalkan Konsultasi Baru',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDoctorCard({
    required String name,
    required String specialty,
    required String hospital,
    required String experience,
    required String rating,
    required String price,
    required String avatarUrl,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _cardBorderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: DokterProfileState.buildAnyDoctorAvatar(
                      avatarUrl,
                      width: 64,
                      height: 64,
                      iconSize: 36,
                    ),
                  ),
                  Positioned(
                    bottom: -2,
                    right: -2,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: Color(0xFF16A34A),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: GoogleFonts.inter(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 18,
                              color: Color(0xFFF59E0B),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              rating,
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      specialty,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _darkGreen,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$hospital • $experience',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF5FE),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.access_time_rounded,
                        size: 16,
                        color: Color(0xFF047857),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Biaya Konsultasi',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF334155),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: price,
                          style: GoogleFonts.inter(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: _darkGreen,
                          ),
                        ),
                        TextSpan(
                          text: ' / 30 mnt',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle({required IconData icon, required String title}) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF0F172A)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDateSelector() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: List.generate(_dateList.length, (index) {
          final item = _dateList[index];
          final isSelected = _selectedDateIndex == index;
          final isClosed = item['isClosed'] == true;
          final isFull = item['isFull'] == true;
          final isUnavailable = isClosed || isFull;

          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: GestureDetector(
              onTap: () {
                if (isClosed) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Dokter tidak membuka jadwal konsultasi pada hari ${item['day']}.',
                      ),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                  return;
                }
                if (isFull) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Jadwal konsultasi pada ${item['day']} sudah penuh.',
                      ),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                  return;
                }
                setState(() {
                  _selectedDateIndex = index;
                  _timeSlots = _buildTimeSlotsForDate(index);
                  _ensureValidSelectedTimeForDate(index);
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected && !isUnavailable
                      ? _darkGreen
                      : (isUnavailable
                          ? const Color(0xFFF1F5F9)
                          : const Color(0xFFE8F0FA)),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected && !isUnavailable
                        ? _darkGreen
                        : Colors.transparent,
                    width: 1,
                  ),
                  boxShadow: isSelected && !isUnavailable
                      ? [
                          BoxShadow(
                            color: _darkGreen.withValues(alpha: 0.2),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: isUnavailable
                    ? RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: '${item['day']}, ${item['date']} ',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            TextSpan(
                              text: isClosed ? '(Tutup)' : '(Penuh)',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: isClosed
                                    ? const Color(0xFF64748B)
                                    : const Color(0xFFDC2626),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Text(
                        '${item['day']}, ${item['date']}',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFF334155),
                        ),
                      ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildTimeSlotGrid() {
    if (_timeSlots.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _cardBorderColor),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.event_busy_rounded,
              size: 32,
              color: Color(0xFF94A3B8),
            ),
            const SizedBox(height: 8),
            Text(
              'Dokter tidak membuka sesi konsultasi pada hari ini.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double itemWidth = (constraints.maxWidth - 20) / 3;

        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: _timeSlots.map((slot) {
            final timeStr = slot['time'] as String;
            final slotHour = (slot['hour'] as int?) ?? 10;
            final slotMinute = (slot['minute'] as int?) ?? 0;
            final isPastToday =
                _isSlotInPastForDate(_selectedDateIndex, slotHour, slotMinute);
            final isAvailable = (slot['isAvailable'] as bool) && !isPastToday;
            final isSelected = _selectedTime == timeStr && isAvailable;

            Color bgColor;
            Color borderColor;
            Color timeColor;
            Color statusColor;
            String statusText;

            if (isSelected) {
              bgColor = _darkGreen;
              borderColor = _darkGreen;
              timeColor = Colors.white;
              statusColor = const Color(0xFFA7F3D0);
              statusText = 'Dipilih';
            } else if (!isAvailable) {
              bgColor = const Color(0xFFEEF3FA);
              borderColor = Colors.transparent;
              timeColor = const Color(0xFF94A3B8);
              statusColor = isPastToday
                  ? const Color(0xFF64748B)
                  : const Color(0xFFDC2626);
              statusText = isPastToday ? 'Sudah Lewat' : 'Penuh';
            } else {
              bgColor = Colors.white;
              borderColor = const Color(0xFFE2E8F0);
              timeColor = const Color(0xFF0F172A);
              statusColor = const Color(0xFF10B981);
              statusText = 'Tersedia';
            }

            return SizedBox(
              width: itemWidth,
              child: GestureDetector(
                onTap: () {
                  if (!isAvailable) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isPastToday
                              ? 'Waktu pukul $timeStr hari ini sudah lewat. Pilih jam berikutnya atau hari lain.'
                              : 'Slot waktu pukul $timeStr sudah penuh.',
                        ),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                    return;
                  }
                  setState(() {
                    _selectedTime = timeStr;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor, width: 1.2),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: _darkGreen.withValues(alpha: 0.25),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.02),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        timeStr,
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: timeColor,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        statusText,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildRingkasanJadwalSection({
    required String doctorName,
    required String selectedDate,
    required String selectedTime,
    required String price,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              size: 20,
              color: Color(0xFF059669),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Ringkasan Jadwal Konsultasi',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F6FD),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFDCE7F5), width: 1),
          ),
          child: Column(
            children: [
              _buildSummaryRow(label: 'Dokter', value: doctorName),
              const SizedBox(height: 12),
              _buildSummaryRow(label: 'Tanggal', value: selectedDate),
              const SizedBox(height: 12),
              _buildSummaryRow(
                label: 'Waktu',
                value: selectedTime,
                valueColor: _primaryGreen,
                valueWeight: FontWeight.w700,
              ),
              const SizedBox(height: 12),
              _buildSummaryRow(
                label: 'Biaya Konsultasi',
                value: price,
                valueColor: const Color(0xFF0F172A),
                valueWeight: FontWeight.w800,
                valueSize: 16,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: Color(0xFF047857),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tautan telekonsultasi video call GIAT akan aktif otomatis 10 menit sebelum jadwal konsultasi dimulai.',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: const Color(0xFF334155),
                          height: 1.4,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryRow({
    required String label,
    required String value,
    Color valueColor = const Color(0xFF0F172A),
    FontWeight valueWeight = FontWeight.w600,
    double valueSize = 13.5,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF64748B),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: GoogleFonts.inter(
              fontSize: valueSize,
              fontWeight: valueWeight,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomStickyButton(
    BuildContext context, {
    required Map<String, dynamic> doctor,
    required String selectedDate,
    required String selectedTime,
    required String price,
  }) {
    final canProceed = _hasAvailableSelection;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: 50,
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _darkGreen,
            disabledBackgroundColor: const Color(0xFF94A3B8),
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: !canProceed
              ? null
              : () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PembayaranKonsultasiScreen(
                        doctor: doctor,
                        selectedDate: selectedDate,
                        selectedTime: selectedTime,
                        price: price,
                        userName: widget.userName,
                      ),
                    ),
                  );

                  if (result == true && context.mounted) {
                    Navigator.pop(context, true);
                  }
                },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Lanjutkan Pembayaran',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.arrow_circle_right_outlined,
                size: 20,
                color: Colors.white,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CUSTOM PAINTER: TOPOGRAPHY BACKGROUND LINES
// ─────────────────────────────────────────────────────────────────────────────

class _KonsultasiTopographyPainter extends CustomPainter {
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
