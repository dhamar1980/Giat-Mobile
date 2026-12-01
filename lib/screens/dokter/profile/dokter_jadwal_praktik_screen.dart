import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../services/dokter_api_service.dart';
import '../../../widgets/giat_background.dart';
import '../models/dokter_models.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PENGATURAN JADWAL PRAKTIK & JAM TERIMA KONSULTASI DOKTER
// (Langsung tampil pada Pasien saat Booking Tanggal & Memilih Jam Konsultasi)
// ─────────────────────────────────────────────────────────────────────────────

class DokterJadwalPraktikScreen extends StatefulWidget {
  final String? doctorName;

  const DokterJadwalPraktikScreen({
    super.key,
    this.doctorName,
  });

  @override
  State<DokterJadwalPraktikScreen> createState() =>
      _DokterJadwalPraktikScreenState();
}

class _DokterJadwalPraktikScreenState extends State<DokterJadwalPraktikScreen> {
  static const _darkGreen = Color(0xFF065A37);
  static const _buttonDarkGreen = Color(0xFF044E2F);
  static const _bgColor = Color(0xFFF7FAF8);
  static const _border = Color(0xFFE2E8F0);

  static const List<String> _standardSlots = [
    '08.00',
    '09.00',
    '10.00',
    '11.00',
    '12.00',
    '13.00',
    '14.00',
    '15.00',
    '16.00',
    '17.00',
    '19.00',
    '20.00',
  ];

  late List<DokterDayPracticeSchedule> _schedules;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _schedules = DokterProfileState.instance.weeklySchedules;
  }

  TimeOfDay _parseTimeOfDay(String raw) {
    final m = RegExp(r'(\d{1,2})[:.](\d{1,2})').firstMatch(raw.trim());
    if (m == null) return const TimeOfDay(hour: 9, minute: 0);
    return TimeOfDay(
      hour: (int.tryParse(m.group(1)!) ?? 9).clamp(0, 23),
      minute: (int.tryParse(m.group(2)!) ?? 0).clamp(0, 59),
    );
  }

  Future<void> _pickBoundTime(
    DokterDayPracticeSchedule day, {
    required bool isOpenTime,
  }) async {
    final initial = _parseTimeOfDay(isOpenTime ? day.openTime : day.closeTime);
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: Theme(
            data: Theme.of(context).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _darkGreen,
                onPrimary: Colors.white,
                onSurface: Color(0xFF0F172A),
              ),
            ),
            child: child!,
          ),
        );
      },
    );
    if (picked != null && mounted) {
      final formattedColon =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        if (isOpenTime) {
          day.openTime = formattedColon;
        } else {
          day.closeTime = formattedColon;
        }
        day.slots = DokterDayPracticeSchedule.generateSlotsBetween(
          day.openTime,
          day.closeTime,
        );
      });
    }
  }

  Future<void> _addCustomSlot(DokterDayPracticeSchedule day) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 30),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: Theme(
            data: Theme.of(context).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _darkGreen,
                onPrimary: Colors.white,
                onSurface: Color(0xFF0F172A),
              ),
            ),
            child: child!,
          ),
        );
      },
    );
    if (picked != null && mounted) {
      final slotStr =
          '${picked.hour.toString().padLeft(2, '0')}.${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        final next = List<String>.from(day.slots);
        if (!next.contains(slotStr)) {
          next.add(slotStr);
        }
        day.slots = DokterDayPracticeSchedule.normalizeAndSortSlots(next);
        if (day.slots.isNotEmpty) {
          day.openTime =
              DokterDayPracticeSchedule.normalizeTimeColon(day.slots.first);
          day.closeTime =
              DokterDayPracticeSchedule.normalizeTimeColon(day.slots.last);
        }
      });
    }
  }

  void _toggleSlot(DokterDayPracticeSchedule day, String slot) {
    setState(() {
      final next = List<String>.from(day.slots);
      if (next.contains(slot)) {
        next.remove(slot);
      } else {
        next.add(slot);
      }
      day.slots = DokterDayPracticeSchedule.normalizeAndSortSlots(next);
      if (day.slots.isNotEmpty) {
        day.openTime =
            DokterDayPracticeSchedule.normalizeTimeColon(day.slots.first);
        day.closeTime =
            DokterDayPracticeSchedule.normalizeTimeColon(day.slots.last);
      }
    });
  }

  void _applyTemplate(
    DokterDayPracticeSchedule template, {
    required bool onlyWeekdays,
  }) {
    setState(() {
      for (final d in _schedules) {
        if (onlyWeekdays && d.weekday > 5) continue;
        d.isOpen = template.isOpen;
        d.openTime = template.openTime;
        d.closeTime = template.closeTime;
        d.slots = List<String>.from(template.slots);
      }
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 86),
          content: Text(
            onlyWeekdays
                ? 'Jadwal ${template.dayName} berhasil diterapkan ke Senin - Jumat.'
                : 'Jadwal ${template.dayName} berhasil diterapkan ke seluruh hari.',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
          backgroundColor: _darkGreen,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
  }

  Future<void> _saveSchedules() async {
    if (_isSaving) return;

    // Pastikan hari yang buka minimal memiliki 1 slot jam (jika kosong dianggap tutup)
    for (final d in _schedules) {
      if (d.isOpen && d.slots.isEmpty) {
        d.isOpen = false;
      }
    }

    setState(() => _isSaving = true);
    try {
      final profileState = DokterProfileState.instance;
      final apiService = DokterApiService();
      final summary = DokterDayPracticeSchedule.buildSummaryText(_schedules);
      final serialized = _schedules.map((d) => d.toJson()).toList();

      final res = await apiService.updateProfile(
        {
          'nama': profileState.doctorName,
          'spesialisasi': profileState.specialty,
          'no_str': profileState.strNumber,
          'no_sip': profileState.sipNumber,
          'institusi': profileState.institution,
          'alamat_praktik': profileState.practiceAddress,
          'jadwal_praktik': summary,
          'jadwal_konsultasi': serialized,
        },
        doctorName: widget.doctorName ?? profileState.doctorName,
      );

      if (!apiService.isTestMode && !res.success) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.message.isNotEmpty
                  ? res.message
                  : 'Gagal menyimpan jadwal praktik ke Supabase.',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
        return;
      }

      if (res.success && res.data != null) {
        profileState.applyProfileMap(
          res.data!,
          fallbackName: widget.doctorName ?? profileState.doctorName,
          forceRefreshCoordinates: true,
        );
      } else {
        profileState.updateWeeklySchedules(_schedules);
      }
      await profileState.saveLocalProfileCache();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Jadwal praktik & jam konsultasi berhasil diperbarui!',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
          backgroundColor: _darkGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      Navigator.pop(context, true);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _JadwalPraktikTopographyPainter(),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                // Top Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.maybePop(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: _darkGreen, width: 1.4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.06),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.arrow_back,
                                size: 15,
                                color: Color(0xFF0F172A),
                              ),
                              const SizedBox(width: 5),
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
                      const SizedBox(height: 12),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 8.5,
                          ),
                          decoration: BoxDecoration(
                            color: _buttonDarkGreen,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: _buttonDarkGreen.withValues(alpha: 0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Text(
                            'Atur Jadwal Praktik',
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
                ),

                Expanded(
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFF86EFAC)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.info_outline_rounded,
                                color: _darkGreen,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Atur hari aktif dan jam penerimaan konsultasi Anda. Tanggal serta pilihan jam ini otomatis tampil pada aplikasi Pasien saat melakukan booking konsultasi.',
                                  style: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: const Color(0xFF064E3B),
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        ..._schedules.map(_buildDayCard),
                      ],
                    ),
                  ),
                ),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: _border)),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _buttonDarkGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _isSaving ? null : _saveSchedules,
                      child: _isSaving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Simpan Jadwal Praktik',
                              style: GoogleFonts.inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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

  Widget _buildDayCard(DokterDayPracticeSchedule day) {
    final allAvailableChips = DokterDayPracticeSchedule.normalizeAndSortSlots({
      ..._standardSlots,
      ...day.slots,
    });

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: day.isOpen ? const Color(0xFFBBF7D0) : _border,
          width: day.isOpen ? 1.3 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color:
                            day.isOpen ? _darkGreen : const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Center(
                        child: Text(
                          day.shortDay,
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: day.isOpen
                                ? Colors.white
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            day.dayName,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            day.isOpen
                                ? '${day.slots.length} sesi tersedia'
                                : 'Tutup konsultasi',
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: day.isOpen
                                  ? const Color(0xFF059669)
                                  : const Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    day.isOpen ? 'Buka' : 'Tutup',
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: day.isOpen
                          ? const Color(0xFF16A34A)
                          : const Color(0xFFDC2626),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Switch.adaptive(
                    value: day.isOpen,
                    activeThumbColor: Colors.white,
                    activeTrackColor: _darkGreen,
                    onChanged: (val) {
                      setState(() {
                        day.isOpen = val;
                        if (val && day.slots.isEmpty) {
                          day.slots =
                              DokterDayPracticeSchedule.generateSlotsBetween(
                            day.openTime,
                            day.closeTime,
                          );
                        }
                      });
                    },
                  ),
                ],
              ),
            ],
          ),
          if (day.isOpen) ...[
            const Divider(height: 20),
            // Rentang Jam Buka - Tutup
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => _pickBoundTime(day, isOpenTime: true),
                    child: _buildTimeBox(
                      label: 'Jam Mulai',
                      value: '${day.openTime} WIB',
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(left: 10, right: 10, top: 16),
                  child: Text(
                    '–',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => _pickBoundTime(day, isOpenTime: false),
                    child: _buildTimeBox(
                      label: 'Jam Selesai',
                      value: '${day.closeTime} WIB',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Pilihan Jam Konsultasi',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => _addCustomSlot(day),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.add_circle_outline_rounded,
                          size: 15,
                          color: _darkGreen,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Tambah Jam',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _darkGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: allAvailableChips.map((slot) {
                final selected = day.slots.contains(slot);
                return GestureDetector(
                  onTap: () => _toggleSlot(day, slot),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? _darkGreen : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected ? _darkGreen : _border,
                        width: 1.1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (selected) ...[
                          const Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          slot,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w600,
                            color: selected
                                ? Colors.white
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 14,
                runSpacing: 6,
                children: [
                  GestureDetector(
                    onTap: () => _applyTemplate(day, onlyWeekdays: true),
                    child: Text(
                      'Ke Senin-Jumat',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF047857),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _applyTemplate(day, onlyWeekdays: false),
                    child: Text(
                      'Terapkan Semua Hari',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _darkGreen,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimeBox({required String label, required String value}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 11.5,
            color: const Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.access_time_rounded,
                size: 16,
                color: _darkGreen,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _JadwalPraktikTopographyPainter extends CustomPainter {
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
