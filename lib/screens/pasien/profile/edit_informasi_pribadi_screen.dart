import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../utils/time_utils.dart';
import '../../../services/jember_location_service.dart';
import '../../../services/pasien_api_service.dart';
import '../../../services/storage_service.dart';
import '../../../widgets/giat_real_map_widget.dart';

// ─────────────────────────────────────────────────────────────────────────────
// EDIT INFORMASI PRIBADI & KESEHATAN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class EditInformasiPribadiScreen extends StatefulWidget {
  final String currentName;
  final String currentNik;
  final String currentBirthDate;
  final String currentGender;
  final String currentAddress;
  final String currentBloodType;

  const EditInformasiPribadiScreen({
    super.key,
    this.currentName = 'Sarah Amelia',
    this.currentNik = '',
    this.currentBirthDate = '12 Mei 1985',
    this.currentGender = 'Perempuan',
    this.currentAddress = 'Jl. Kalimantan No. 37, Sumbersari, Jember',
    this.currentBloodType = 'O Positif (O+)',
  });

  @override
  State<EditInformasiPribadiScreen> createState() =>
      _EditInformasiPribadiScreenState();
}

class _EditInformasiPribadiScreenState
    extends State<EditInformasiPribadiScreen> {
  static const _darkGreen = Color(0xFF065A37);
  static const _primaryGreen = Color(0xFF10B981);

  late final TextEditingController _nameCtrl;
  late final TextEditingController _nikCtrl;
  late final TextEditingController _birthDateCtrl;
  late final TextEditingController _addressCtrl;

  late String _selectedGender;
  late String _selectedBloodType;
  JemberCoordinate? _pickedCoord;

  final List<String> _genderOptions = ['Perempuan', 'Laki-laki'];
  final List<String> _bloodTypeOptions = [
    'O Positif (O+)',
    'O Negatif (O-)',
    'A Positif (A+)',
    'A Negatif (A-)',
    'B Positif (B+)',
    'B Negatif (B-)',
    'AB Positif (AB+)',
    'AB Negatif (AB-)',
  ];

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.currentName);
    _nikCtrl = TextEditingController(text: widget.currentNik);
    final initialBirthStr = TimeUtils.formatBirthDate(widget.currentBirthDate);
    _birthDateCtrl = TextEditingController(
      text: initialBirthStr != '-' ? initialBirthStr : widget.currentBirthDate,
    );
    _addressCtrl = TextEditingController(text: widget.currentAddress.replaceAll('\n', ', '));

    final normalizedGender = (widget.currentGender == 'P')
        ? 'Perempuan'
        : ((widget.currentGender == 'L') ? 'Laki-laki' : widget.currentGender);
    _selectedGender = _genderOptions.contains(normalizedGender)
        ? normalizedGender
        : _genderOptions.first;

    final matchingBlood = _bloodTypeOptions.firstWhere(
      (opt) => opt == widget.currentBloodType || opt.startsWith('${widget.currentBloodType} ') || opt.startsWith(widget.currentBloodType),
      orElse: () => _bloodTypeOptions.first,
    );
    _selectedBloodType = matchingBlood;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nikCtrl.dispose();
    _birthDateCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final parsed = TimeUtils.parseBirthDate(
      _birthDateCtrl.text.isNotEmpty ? _birthDateCtrl.text : widget.currentBirthDate,
    );
    final initialDate = (parsed != null && parsed.isBefore(now))
        ? parsed
        : DateTime(1998, 4, 12);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(1940),
      lastDate: now,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _darkGreen,
              onPrimary: Colors.white,
              onSurface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final formatted = TimeUtils.formatBirthDate(picked);
      setState(() {
        _birthDateCtrl.text = formatted;
      });
    }
  }

  void _handleSave() {
    final name = _nameCtrl.text.trim();
    final nik = _nikCtrl.text.trim();
    final birthDate = _birthDateCtrl.text.trim();
    final address = _addressCtrl.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nama lengkap tidak boleh kosong',
            style: GoogleFonts.inter(fontWeight: FontWeight.w500),
          ),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    Navigator.pop(context, {
      'name': name,
      'nik': nik,
      'birthDate': birthDate,
      'gender': _selectedGender,
      'address': address.replaceAll(', ', '\n'),
      'bloodType': _selectedBloodType,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF8),
      body: Stack(
        children: [
          // Top subtle wavy contour painter
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 180,
            child: CustomPaint(
              painter: _HeaderWavePainter(),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Top Navigation Bar (Kembali on top, Title pill centered below)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Tombol "<- Kembali"
                      GestureDetector(
                        onTap: () => Navigator.maybePop(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: _darkGreen, width: 1.5),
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
                              const Icon(Icons.arrow_back, size: 15, color: Color(0xFF0F172A)),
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

                      // Center Pill Title
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9.5),
                          decoration: BoxDecoration(
                            color: _darkGreen,
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: [
                              BoxShadow(
                                color: _darkGreen.withValues(alpha: 0.35),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Text(
                            'Informasi Pribadi & Kesehatan',
                            style: GoogleFonts.inter(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Scrollable Content
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Data Pribadi (Header label mockup "Email Saat Ini")
                        _buildSectionTitle('Email Saat Ini'),
                        _buildDataPribadiCard(),

                        const SizedBox(height: 22),

                        // 2. Informasi Kesehatan Dasar
                        _buildSectionTitle('Informasi Kesehatan Dasar'),
                        _buildInformasiKesehatanDasarCard(),

                        const SizedBox(height: 28),

                        // Action Button: Simpan Perubahan
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _darkGreen,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: _handleSave,
                            child: Text(
                              'Simpan Perubahan',
                              style: GoogleFonts.inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: GoogleFonts.inter(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF0F172A),
        ),
      ),
    );
  }

  Widget _buildDataPribadiCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF1F5F9)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Nama Lengkap
          Text(
            'Nama Lengkap',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _nameCtrl,
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              suffixIcon: const Icon(Icons.edit_outlined, size: 19, color: Color(0xFF94A3B8)),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _primaryGreen, width: 1.6),
              ),
            ),
          ),

          const SizedBox(height: 14),

          // NIK (16 Digit)
          Text(
            'NIK',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _nikCtrl,
            keyboardType: TextInputType.number,
            maxLength: 16,
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
            decoration: InputDecoration(
              counterText: '',
              hintText: 'Masukkan 16 digit NIK',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              suffixIcon: const Icon(Icons.badge_outlined, size: 19, color: Color(0xFF94A3B8)),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _primaryGreen, width: 1.6),
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Tanggal Lahir
          Text(
            'Tanggal Lahir',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: _pickBirthDate,
            child: AbsorbPointer(
              child: TextField(
                controller: _birthDateCtrl,
                style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  suffixIcon: const Icon(Icons.calendar_today_outlined, size: 19, color: Color(0xFF94A3B8)),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _primaryGreen, width: 1.6),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Jenis Kelamin
          Text(
            'Jenis Kelamin',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: _selectedGender,
            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF94A3B8)),
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _primaryGreen, width: 1.6),
              ),
            ),
            items: _genderOptions
                .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _selectedGender = v);
            },
          ),

          const SizedBox(height: 14),

          // Alamat Domisili
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Alamat Domisili',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF475569),
                ),
              ),
              GestureDetector(
                onTap: () async {
                  final curr = _pickedCoord ??
                      JemberLocationService.instance
                          .resolveAddressToJemberCoordinate(_addressCtrl.text);
                  final picked = await showJemberLocationPickerModal(
                    context,
                    title: 'Tentukan Titik Domisili Pasien (Jember)',
                    initialAddress: _addressCtrl.text,
                    initialLat: curr.latitude,
                    initialLng: curr.longitude,
                    role: 'pasien',
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _pickedCoord = picked;
                      _addressCtrl.text = picked.address;
                    });
                    // Langsung simpan ke StorageService & Supabase agar lokasi otomatis terganti
                    try {
                      final u = await StorageService().getUser();
                      if (u != null) {
                        await StorageService().saveUser(u.copyWith(alamat: picked.address));
                      }
                    } catch (_) {}
                    await PasienApiService().updateProfile({'alamat': picked.address});
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Titik lokasi domisili (${picked.formattedLatLng}) berhasil disimpan & dikunci!',
                          style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        backgroundColor: _darkGreen,
                      ),
                    );
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.edit_location_alt_rounded, size: 14, color: _darkGreen),
                      const SizedBox(width: 4),
                      Text(
                        'Ubah Titik di Peta / GPS',
                        style: GoogleFonts.inter(
                          fontSize: 11,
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
          const SizedBox(height: 6),
          TextField(
            controller: _addressCtrl,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: const Color(0xFF0F172A), height: 1.35),
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _primaryGreen, width: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Builder(
            builder: (ctx) {
              final coord = _pickedCoord ??
                  JemberLocationService.instance
                      .resolveAddressToJemberCoordinate(_addressCtrl.text);
              return GiatRealMapWidget(
                centerLat: coord.latitude,
                centerLng: coord.longitude,
                initialZoom: 15.0,
                height: 200,
                interactive: false,
                showControls: false,
                markers: [
                  GiatMapMarker(
                    id: 'domisili_pasien',
                    title: _nameCtrl.text.isNotEmpty ? _nameCtrl.text : 'Lokasi Pasien',
                    subtitle: coord.address,
                    latitude: coord.latitude,
                    longitude: coord.longitude,
                    type: GiatMapMarkerType.pasien,
                    isSelected: true,
                    isPulsing: true,
                  ),
                ],
                topBadgeText: 'Titik Domisili • Kota Jember',
                bottomBannerTitle: coord.areaName,
                bottomBannerSubtitle: 'Koordinat: ${coord.formattedLatLng}',
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildInformasiKesehatanDasarCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF1F5F9)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Inner Header: Tetesan Air + Informasi Kesehatan Dasar
          Row(
            children: [
              const Icon(
                Icons.water_drop_outlined,
                size: 20,
                color: Color(0xFF059669),
              ),
              const SizedBox(width: 8),
              Text(
                'Informasi Kesehatan Dasar',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Golongan Darah
          Text(
            'Golongan Darah',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: _selectedBloodType,
            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF94A3B8)),
            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _primaryGreen, width: 1.6),
              ),
            ),
            items: _bloodTypeOptions
                .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _selectedBloodType = v);
            },
          ),

          const SizedBox(height: 12),

          // Info Footnote
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFF64748B)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Informasi ini digunakan untuk melengkapi profil kesehatanmu.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;

    final wavePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.round;

    const baseColor = Color(0xFF10B981);
    final opacities = [0.12, 0.16, 0.20, 0.14, 0.09];

    for (int i = 0; i < opacities.length; i++) {
      wavePaint.color = baseColor.withValues(alpha: opacities[i]);
      final y0 = -10.0 + (i * 24.0);

      final path = Path()
        ..moveTo(-30, y0 + 10)
        ..cubicTo(
          w * 0.25,
          y0 + 35,
          w * 0.65,
          y0 - 20,
          w + 30,
          y0 + 20,
        );

      canvas.drawPath(path, wavePaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
