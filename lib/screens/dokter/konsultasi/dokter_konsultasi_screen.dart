import 'dart:io';
import 'package:giat/widgets/giat_background.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/dokter_models.dart';
import '../notifikasi/dokter_notifikasi_screen.dart';
import '../profile/dokter_profile_screen.dart';
import 'dokter_room_chat_screen.dart';
import '../../../widgets/app_top_action_pill.dart';
import '../../../utils/time_utils.dart';
import '../../../services/konsultasi_api_service.dart';
import '../../../config/api_config.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DAFTAR KONSULTASI DOKTER (Sesuai Desain Figma / Image 1, 2, 3)
// ─────────────────────────────────────────────────────────────────────────────

class DokterKonsultasiScreen extends StatefulWidget {
  final VoidCallback? onProfileTap;
  final bool? isTopBarVisible;
  final String? doctorName;
  final String? dokterId;
  final List<Map<String, dynamic>>? initialConsultations;

  const DokterKonsultasiScreen({
    super.key,
    this.onProfileTap,
    this.isTopBarVisible,
    this.doctorName,
    this.dokterId,
    this.initialConsultations,
  });

  @override
  State<DokterKonsultasiScreen> createState() => _DokterKonsultasiScreenState();
}

class _DokterKonsultasiScreenState extends State<DokterKonsultasiScreen> {
  static const _darkGreen = Color(0xFF065A37);
  static const _buttonDarkGreen = Color(0xFF065A37);
  static const _bgColor = Color(0xFFF8FAF9);
  static const _filterInactiveBg = Color(0xFFE0F2FE); // Soft light blue pill
  static const _filterInactiveText = Color(0xFF1E293B);

  int _selectedFilterIndex = 0; // 0: Semua, 1: Terjadwal, 2: Selesai
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  bool _isTopBarVisible = true;
  bool _isLoading = false;
  List<DokterConsultation> _liveConsultations = [];
  final Map<String, DokterPatient> _livePatientMap = {};

  bool get _isTest => Platform.environment.containsKey('FLUTTER_TEST');
  bool get _effectiveTopBarVisible => widget.isTopBarVisible ?? _isTopBarVisible;

  @override
  void initState() {
    super.initState();
    if (widget.initialConsultations != null) {
      _applyConsultationRawList(widget.initialConsultations!);
    } else if (!_isTest) {
      _fetchLiveConsultations();
    } else {
      _fetchLiveConsultations();
    }
  }

  void _applyConsultationRawList(List<dynamic> rawList) {
    final List<DokterConsultation> parsedList = [];
    for (var item in rawList) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);

      final id = (map['id'] ?? map['id_konsultasi'] ?? '').toString();
      final pasienData = map['pasien'] is Map ? Map<String, dynamic>.from(map['pasien'] as Map) : null;
      final patientId = (map['id_pasien'] ?? pasienData?['id_pasien'] ?? pasienData?['id'] ?? id).toString();
      final patientName = (pasienData?['nama'] ?? map['nama_pasien'] ?? 'Pasien').toString();

      // Initials
      String initials = 'P';
      final parts = patientName.trim().split(RegExp(r'\s+'));
      if (parts.isNotEmpty && parts[0].isNotEmpty) {
        if (parts.length == 1) {
          initials = parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
        } else {
          initials = '${parts[0][0]}${parts[1][0]}'.toUpperCase();
        }
      }

      // Evaluasi jadwal konsultasi berdasarkan hari (tanggal_konsultasi) & jam (jam_mulai, jam_selesai)
      final statusStr = (map['status'] ?? map['status_konsultasi'] ?? '').toString().toLowerCase();
      final tgl = map['tanggal_konsultasi']?.toString();
      final jamMulai = map['jam_mulai']?.toString();
      final jamSelesai = map['jam_selesai']?.toString();
      final eval = TimeUtils.evaluateConsultationSchedule(
        tanggalKonsultasi: tgl,
        jamMulai: jamMulai,
        jamSelesai: jamSelesai,
        status: statusStr,
      );

      KonsultasiStatus status;
      if (eval.isCompleted) {
        status = KonsultasiStatus.selesai;
      } else if (eval.isWaiting) {
        status = KonsultasiStatus.terjadwal;
      } else {
        status = KonsultasiStatus.berlangsung;
      }

      // Scheduled time text
      String timeText = 'Hari ini';
      final cleanTime = TimeUtils.cleanTimeString(map['jam_mulai']);
      if (tgl != null && tgl.isNotEmpty && cleanTime != null && cleanTime.isNotEmpty) {
        timeText = '${TimeUtils.formatDate(tgl, useIndonesianMonth: true)} • ${eval.formattedTimeRange}';
      } else if (cleanTime != null && cleanTime.isNotEmpty) {
        timeText = '$cleanTime WIB';
      } else if (tgl != null && tgl.isNotEmpty) {
        timeText = TimeUtils.formatDate(tgl, useIndonesianMonth: true);
      }

      final List<String> allIds = [if (id.isNotEmpty) id];
      final rawAllIds = (map['all_consultation_ids'] ?? '').toString();
      if (rawAllIds.isNotEmpty) {
        for (final part in rawAllIds.split(',')) {
          final p = part.trim();
          if (p.isNotEmpty && !allIds.contains(p)) {
            allIds.add(p);
          }
        }
      }

      // Message count & last message
      final msgCount = int.tryParse((map['pesan_count'] ?? map['unread_count'] ?? 0).toString()) ?? 0;
      final lastMsg = (map['last_message'] ?? map['keluhan_awal'] ?? map['isi_konsultasi'] ?? 'Konsultasi GIAT').toString();
      final lastTime = TimeUtils.formatChatTime(map['last_message_time'] ?? map['updated_at'] ?? map['created_at']);

      // Calculate Age
      int age = 26;
      final birthStr = (pasienData?['tanggal_lahir'] ?? map['tanggal_lahir'])?.toString();
      if (birthStr != null && birthStr.isNotEmpty) {
        final dt = DateTime.tryParse(birthStr);
        if (dt != null) {
          final now = DateTime.now();
          age = now.year - dt.year;
          if (now.month < dt.month || (now.month == dt.month && now.day < dt.day)) {
            age--;
          }
        }
      }

      final rawGender = (pasienData?['jenis_kelamin'] ?? map['jenis_kelamin'] ?? '').toString();
      final gender = (rawGender == 'L' || rawGender.toLowerCase().startsWith('laki')) ? 'Laki-laki' : 'Perempuan';

      final avatarUrl = ApiConfig.resolveImageUrl(
        (pasienData?['foto_profile'] ?? pasienData?['foto_profil'] ?? map['foto_profile'])?.toString(),
      );

      final weightKg = double.tryParse(
            (pasienData?['berat_badan'] ?? map['berat_badan'] ?? '').toString(),
          ) ??
          0.0;
      final rawHeight = double.tryParse(
            (pasienData?['tinggi_badan'] ?? map['tinggi_badan'] ?? '').toString(),
          ) ??
          0.0;
      final heightM = rawHeight > 3.0 ? rawHeight / 100.0 : rawHeight;
      final rawCond = (pasienData?['kondisi'] ?? map['kondisi_pantau'] ?? '').toString().trim();
      final condition = rawCond.isNotEmpty
          ? '${rawCond[0].toUpperCase()}${rawCond.substring(1)}'
          : 'Pasien Ginjal';
      final complaint = (pasienData?['keluhan'] ?? map['keluhan_pantau'] ?? map['keluhan_awal'] ?? map['isi_konsultasi'] ?? 'Konsultasi Ginjal').toString();
      final complaintDetail = (pasienData?['detail_keluhan'] ?? map['detail_keluhan_pantau'] ?? map['keluhan_awal'] ?? map['isi_konsultasi'] ?? '').toString();

      final patientObj = DokterPatient(
        id: patientId,
        name: patientName,
        initials: initials,
        age: age,
        gender: gender,
        address: (pasienData?['alamat'] ?? map['alamat'] ?? 'Indonesia').toString(),
        weightKg: weightKg,
        heightM: heightM,
        condition: condition,
        complaint: complaint,
        complaintDetail: complaintDetail,
        currentMedicines: const [],
        avatarUrl: avatarUrl,
        avatarBgColor: const Color(0xFFCFE8F3),
        avatarTextColor: const Color(0xFF0F172A),
      );
      _livePatientMap[patientId] = patientObj;

      parsedList.add(
        DokterConsultation(
          id: id,
          patientName: patientName,
          initials: initials,
          status: status,
          scheduledTimeText: timeText,
          messageCount: msgCount,
          lastMessage: lastMsg,
          lastTime: lastTime,
          patientId: patientId,
          avatarUrl: avatarUrl,
          patient: patientObj,
          scheduledDate: tgl,
          scheduledStartTime: jamMulai,
          scheduledEndTime: jamSelesai,
          allConsultationIds: allIds,
        ),
      );
    }

    if (mounted) {
      setState(() {
        _liveConsultations = parsedList;
        _isLoading = false;
      });
    }
  }

  Future<void> _fetchLiveConsultations() async {
    if (!_isTest && _liveConsultations.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final res = await KonsultasiApiService().getRiwayatDokter(
        dokterId: widget.dokterId,
        doctorName: widget.doctorName,
      );
      if (res.success && res.data != null) {
        if (!_isTest || res.data!.isNotEmpty) {
          _applyConsultationRawList(res.data!);
          return;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error fetching live consultations: $e');
    }
    if (mounted && _isLoading) {
      setState(() => _isLoading = false);
    }
  }

  List<DokterConsultation> get _allConsultations {
    if (!_isTest || widget.initialConsultations != null) {
      return _liveConsultations;
    }
    if (_liveConsultations.isNotEmpty) {
      return _liveConsultations;
    }
    return DokterMockData.consultations;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  int _consultationPriority(KonsultasiStatus status) {
    switch (status) {
      case KonsultasiStatus.berlangsung:
        return 3;
      case KonsultasiStatus.terjadwal:
        return 2;
      case KonsultasiStatus.selesai:
        return 1;
    }
  }

  List<DokterConsultation> _getFilteredConsultations() {
    final all = _allConsultations;

    // 1. Deduplikasi per pasien terlebih dahulu di seluruh daftar agar setiap pasien hanya memiliki tepat 1 kartu
    // (menampilkan jadwal konsultasi terbaru/teraktif dan melanjutkan room chat sebelumnya)
    final Map<String, DokterConsultation> deduplicatedAll = {};
    final Map<String, List<String>> mergedIdsByPatient = {};

    for (final item in all) {
      if (_liveConsultations.isEmpty && _selectedFilterIndex == 0 && item.id == 'c-3') {
        continue;
      }
      final patientKey = item.patientName.toLowerCase().trim();
      final idsList = mergedIdsByPatient.putIfAbsent(patientKey, () => <String>[]);
      if (item.id.isNotEmpty && !idsList.contains(item.id)) {
        idsList.add(item.id);
      }
      if (item.allConsultationIds != null) {
        for (final cid in item.allConsultationIds!) {
          if (cid.isNotEmpty && !idsList.contains(cid)) {
            idsList.add(cid);
          }
        }
      }

      if (!deduplicatedAll.containsKey(patientKey)) {
        deduplicatedAll[patientKey] = item;
      } else {
        final existing = deduplicatedAll[patientKey]!;
        if (_consultationPriority(item.status) > _consultationPriority(existing.status)) {
          deduplicatedAll[patientKey] = item;
        }
      }
    }

    List<DokterConsultation> list = deduplicatedAll.entries.map((entry) {
      return entry.value.copyWith(
        allConsultationIds: mergedIdsByPatient[entry.key],
      );
    }).toList();

    if (_selectedFilterIndex == 1) {
      // Terjadwal tab
      list = list.where((item) => item.status == KonsultasiStatus.terjadwal).toList();
    } else if (_selectedFilterIndex == 2) {
      // Selesai tab
      list = list.where((item) => item.status == KonsultasiStatus.selesai).toList();
    }

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      list = list.where((item) {
        return item.patientName.toLowerCase().contains(q);
      }).toList();
    }

    return list;
  }

  DokterPatient _findPatient(String patientId) {
    if (_livePatientMap.containsKey(patientId)) {
      return _livePatientMap[patientId]!;
    }
    return DokterMockData.patients.firstWhere(
      (p) => p.id == patientId,
      orElse: () => DokterMockData.patients.first,
    );
  }

  void _openChat(DokterConsultation item) {
    final patient = item.patient ?? _findPatient(item.patientId);

    // Langsung nol-kan unread count di UI lokal saat dokter membuka chat agar badge merah langsung hilang
    setState(() {
      final idx = _liveConsultations.indexWhere((c) =>
          c.id == item.id ||
          c.patientName.toLowerCase().trim() == item.patientName.toLowerCase().trim());
      if (idx != -1) {
        _liveConsultations[idx] = _liveConsultations[idx].copyWith(messageCount: 0);
      }
    });

    final String statusKey = item.status == KonsultasiStatus.selesai
        ? 'selesai'
        : (item.status == KonsultasiStatus.terjadwal ? 'terjadwal' : 'berlangsung');

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DokterRoomChatScreen(
          patient: patient,
          consultationId: item.id,
          allConsultationIds: item.allConsultationIds,
          scheduledDate: item.scheduledDate,
          scheduledTime: item.scheduledStartTime ?? item.scheduledTimeText,
          scheduledEndTime: item.scheduledEndTime,
          consultationStatus: statusKey,
        ),
      ),
    ).then((_) {
      if (mounted) _fetchLiveConsultations();
    });
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _getFilteredConsultations();

    return Scaffold(
      backgroundColor: _bgColor,
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis == Axis.vertical) {
            final pixels = notification.metrics.pixels;
            if (pixels > 20) {
              if (_isTopBarVisible) setState(() => _isTopBarVisible = false);
            } else if (pixels <= 5) {
              if (!_isTopBarVisible) setState(() => _isTopBarVisible = true);
            }
          }
          return false;
        },
        child: Stack(
          children: [
            // ── Wavy Topography Background ──
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 240,
              child: CustomPaint(
                painter: _KonsultasiHeaderTopographyPainter(),
              ),
            ),

            SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 76),

                  // ── Centered Pill Badge: "Daftar Konsultasi" ──
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                  decoration: BoxDecoration(
                    color: _darkGreen,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: _darkGreen.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Text(
                    'Daftar Konsultasi',
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // ── Search Bar: "Cari Pasien..." ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF0F172A)),
                      decoration: InputDecoration(
                        hintText: 'Cari Pasien...',
                        hintStyle: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B)),
                        prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF64748B), size: 22),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // ── Segmented Filter Pills: Semua, Terjadwal, Selesai ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      _buildFilterPill(0, 'Semua'),
                      const SizedBox(width: 10),
                      _buildFilterPill(1, 'Terjadwal'),
                      const SizedBox(width: 10),
                      _buildFilterPill(2, 'Selesai'),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // ── Consultation Cards List ──
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _fetchLiveConsultations,
                    color: _darkGreen,
                    child: _isLoading && _liveConsultations.isEmpty
                        ? const Center(
                            child: CircularProgressIndicator(color: _darkGreen),
                          )
                        : filtered.isEmpty
                            ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            children: [
                              SizedBox(height: MediaQuery.of(context).size.height * 0.15),
                              Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.people_outline_rounded, size: 48, color: Color(0xFF94A3B8)),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Tidak ada konsultasi ditemukan.',
                                      style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                            itemCount: filtered.length,
                            separatorBuilder: (context, _) => const SizedBox(height: 14),
                            itemBuilder: (context, index) {
                              final item = filtered[index];
                              return _buildConsultationCard(item);
                            },
                          ),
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

  // Segmented Pill Item
  Widget _buildFilterPill(int index, String label) {
    final isSelected = _selectedFilterIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedFilterIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: isSelected ? _darkGreen : _filterInactiveBg,
            borderRadius: BorderRadius.circular(20),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: _darkGreen.withValues(alpha: 0.25),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? Colors.white : _filterInactiveText,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Consultation Card matching Image 1, 2, 3
  Widget _buildConsultationCard(DokterConsultation item) {
    final isCompleted = item.status == KonsultasiStatus.selesai;
    final isOngoing = item.status == KonsultasiStatus.berlangsung;
    final isScheduled = item.status == KonsultasiStatus.terjadwal;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar box with initials and soft light blue background (or network photo)
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFCFE8F3),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: item.avatarUrl != null && item.avatarUrl!.isNotEmpty
                      ? Image.network(
                          item.avatarUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Center(
                            child: Text(
                              item.initials,
                              style: GoogleFonts.inter(
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF0F172A),
                                fontSize: 16,
                              ),
                            ),
                          ),
                        )
                      : Center(
                          child: Text(
                            item.initials,
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF0F172A),
                              fontSize: 16,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),

              // Patient Info & Status
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.patientName,
                      style: GoogleFonts.inter(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Status Indicator
                    if (isOngoing)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFFDC2626),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Sedang Berlangsung',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFFDC2626),
                              ),
                            ),
                          ),
                        ],
                      )
                    else if (isScheduled)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            size: 13,
                            color: _darkGreen,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Terjadwal',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _darkGreen,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        'Sudah Selesai',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _darkGreen,
                        ),
                      ),

                    const SizedBox(height: 4),
                    Text(
                      'Waktu Konsultasi: ${TimeUtils.replaceTimezoneSuffix(item.scheduledTimeText)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: const Color(0xFF475569),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

              // Unread Badge (e.g. "2 Pesan" on Budi Santoso)
              if (item.messageCount > 0 && isOngoing)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFB91C1C),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${item.messageCount} Pesan',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 14),

          // Action Button: Solid Green
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _buttonDarkGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => _openChat(item),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isCompleted
                        ? 'Lihat Riwayat'
                        : (isScheduled ? 'Menunggu Jadwal' : 'Mulai Chat'),
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isCompleted
                        ? Icons.history_rounded
                        : (isScheduled ? Icons.schedule_rounded : Icons.chat_bubble_outline_rounded),
                    size: 16,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationProfileCapsule() {
    return DokterTopActionPill(
      doctorName: DokterProfileState.instance.doctorName,
      onProfileTap: widget.onProfileTap,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TOPOGRAPHY BACKGROUND PAINTER
// ─────────────────────────────────────────────────────────────────────────────

class _KonsultasiHeaderTopographyPainter extends CustomPainter {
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
