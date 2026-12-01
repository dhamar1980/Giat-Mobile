import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../services/dokter_api_service.dart';
import '../../../services/jember_location_service.dart';
import '../../../services/storage_service.dart';
import '../../../widgets/giat_real_map_widget.dart';
import '../models/dokter_models.dart';

// ─────────────────────────────────────────────────────────────────────────────
// EDIT INFORMASI PROFESIONAL & PRAKTIK DOKTER (Seragam dengan Edit Profil Pasien)
// ─────────────────────────────────────────────────────────────────────────────

class DokterEditInformasiScreen extends StatefulWidget {
  final String? initialDoctorName;

  const DokterEditInformasiScreen({
    super.key,
    this.initialDoctorName,
  });

  @override
  State<DokterEditInformasiScreen> createState() =>
      _DokterEditInformasiScreenState();
}

class _DokterEditInformasiScreenState extends State<DokterEditInformasiScreen> {
  static const _darkGreen = Color(0xFF065A37);
  static const _primaryGreen = Color(0xFF10B981);

  late final TextEditingController _nameCtrl;
  late final TextEditingController _specCtrl;
  late final TextEditingController _strCtrl;
  late final TextEditingController _sipCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _expCtrl;
  late final TextEditingController _feeCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _instCtrl;
  late final TextEditingController _addressCtrl;

  double? _pickedLat;
  double? _pickedLng;
  bool _isSaving = false;

  static const List<String> _specialtyPresets = [
    'Spesialis Ginjal & Hipertensi',
    'Dokter Spesialis Penyakit Dalam',
    'Dokter Umum',
  ];

  @override
  void initState() {
    super.initState();
    final state = DokterProfileState.instance;
    _nameCtrl = TextEditingController(
      text: (widget.initialDoctorName != null &&
              widget.initialDoctorName!.trim().isNotEmpty)
          ? widget.initialDoctorName!.trim()
          : state.doctorName,
    );
    _specCtrl = TextEditingController(text: state.specialty);
    _strCtrl = TextEditingController(
      text: state.strNumber == '-' ? '' : state.strNumber,
    );
    _sipCtrl = TextEditingController(
      text: state.sipNumber == '-' ? '' : state.sipNumber,
    );
    _phoneCtrl = TextEditingController(text: state.phone);
    _expCtrl = TextEditingController(text: state.experience);
    _feeCtrl = TextEditingController(text: state.consultationFee.toString());
    _bioCtrl = TextEditingController(text: state.bioText);
    _instCtrl = TextEditingController(text: state.institution);
    _addressCtrl = TextEditingController(text: state.practiceAddress);

    if (state.hasCustomCoordinates) {
      _pickedLat = state.latitude;
      _pickedLng = state.longitude;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _specCtrl.dispose();
    _strCtrl.dispose();
    _sipCtrl.dispose();
    _phoneCtrl.dispose();
    _expCtrl.dispose();
    _feeCtrl.dispose();
    _bioCtrl.dispose();
    _instCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;

    final name = _nameCtrl.text.trim();
    final spec = _specCtrl.text.trim();
    final str = _strCtrl.text.trim();
    final sip = _sipCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final exp = _expCtrl.text.trim();
    final rawFee = _feeCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    final fee = int.tryParse(rawFee);
    final bio = _bioCtrl.text.trim();
    final inst = _instCtrl.text.trim();
    final address = _addressCtrl.text.trim();

    if (fee == null || fee <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Biaya konsultasi harus berupa angka lebih dari Rp 0',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nama lengkap dokter tidak boleh kosong',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    if (spec.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Spesialisasi dokter tidak boleh kosong',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final profileState = DokterProfileState.instance;
      final apiService = DokterApiService();

      final payload = <String, dynamic>{
        'nama': name,
        'spesialisasi': spec,
        'no_str': str.isNotEmpty ? str : '-',
        'no_sip': sip.isNotEmpty ? sip : '-',
        'institusi': inst.isNotEmpty ? inst : profileState.institution,
        'alamat_praktik': address.isNotEmpty ? address : profileState.practiceAddress,
        'no_hp': phone,
        'tarif_konsultasi': fee,
        'pengalaman': exp.isNotEmpty ? exp : profileState.experience,
        'bio_text': bio.isNotEmpty ? bio : profileState.bioText,
        'jadwal_praktik': profileState.practiceSchedule,
        'jadwal_konsultasi':
            profileState.weeklySchedules.map((d) => d.toJson()).toList(),
        if (_pickedLat != null) 'latitude': _pickedLat,
        if (_pickedLng != null) 'longitude': _pickedLng,
      };

      final res = await apiService.updateProfile(
        payload,
        doctorName: widget.initialDoctorName ?? name,
      );

      if (!apiService.isTestMode && !res.success) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.message.isNotEmpty
                  ? res.message
                  : 'Gagal menyimpan perubahan profil ke Supabase.',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
        return;
      }

      if (_pickedLat != null && _pickedLng != null) {
        profileState.updatePracticeCoordinates(
          lat: _pickedLat!,
          lng: _pickedLng!,
          address: address.isNotEmpty ? address : null,
          institutionName: inst.isNotEmpty ? inst : null,
        );
      }

      if (res.success && res.data != null) {
        profileState.applyProfileMap(
          res.data!,
          fallbackName: name,
          forceRefreshCoordinates: true,
        );
      } else {
        profileState.syncFromUser(
          name: name,
          spec: spec,
          str: str.isNotEmpty ? str : '-',
          sip: sip.isNotEmpty ? sip : '-',
          inst: inst.isNotEmpty ? inst : profileState.institution,
          address: address.isNotEmpty ? address : profileState.practiceAddress,
          phone: phone,
          fee: fee,
          experience: exp.isNotEmpty ? exp : profileState.experience,
          bioText: bio.isNotEmpty ? bio : profileState.bioText,
        );
      }
      await profileState.saveLocalProfileCache();

      // Simpan ke local user cache
      try {
        final currentUser = await StorageService().getUser();
        if (currentUser != null) {
          await StorageService().saveUser(
            currentUser.copyWith(
              nama: profileState.doctorName,
              noHp: profileState.phone.isNotEmpty ? profileState.phone : currentUser.noHp,
              spesialisasi: profileState.specialty,
              instansi: profileState.institution,
              noStr: profileState.strNumber,
              noSip: profileState.sipNumber,
              alamat: profileState.practiceAddress,
            ),
          );
        }
      } catch (_) {}

      if (!mounted) return;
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
      backgroundColor: const Color(0xFFF7FAF8),
      body: Stack(
        children: [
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
                // Top Navigation Bar (seragam dengan EditInformasiPribadiScreen Pasien)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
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
                            horizontal: 22,
                            vertical: 9.5,
                          ),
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
                            'Informasi Profesional & Praktik',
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

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionTitle('Data Profesional Dokter'),
                        _buildProfesionalCard(),
                        const SizedBox(height: 22),
                        _buildSectionTitle('Informasi Layanan & Bio'),
                        _buildLayananCard(),
                        const SizedBox(height: 22),
                        _buildSectionTitle('Rumah Sakit & Lokasi Praktik'),
                        _buildLokasiPraktikCard(),
                        const SizedBox(height: 28),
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
                            onPressed: _isSaving ? null : _handleSave,
                            child: _isSaving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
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

  InputDecoration _inputDecoration({
    String? hint,
    String? prefixText,
    IconData suffixIcon = Icons.edit_outlined,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(
        fontSize: 13,
        color: const Color(0xFF94A3B8),
      ),
      prefixText: prefixText,
      prefixStyle: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: _darkGreen,
      ),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      suffixIcon: Icon(suffixIcon, size: 19, color: const Color(0xFF94A3B8)),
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
    );
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF475569),
        ),
      ),
    );
  }

  Widget _buildProfesionalCard() {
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
          _buildFieldLabel('Nama Lengkap & Gelar'),
          TextField(
            controller: _nameCtrl,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
            decoration: _inputDecoration(hint: 'Contoh: dr. Budi Santoso, Sp.PD'),
          ),
          const SizedBox(height: 14),
          _buildFieldLabel('Spesialisasi'),
          TextField(
            controller: _specCtrl,
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
            decoration: _inputDecoration(
              hint: 'Contoh: Spesialis Ginjal & Hipertensi',
              suffixIcon: Icons.medical_services_outlined,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _specialtyPresets.map((preset) {
              final isSelected =
                  _specCtrl.text.trim().toLowerCase() == preset.toLowerCase();
              return GestureDetector(
                onTap: () => setState(() => _specCtrl.text = preset),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFFDCFCE7)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected
                          ? _darkGreen
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Text(
                    preset,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? _darkGreen : const Color(0xFF475569),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          _buildFieldLabel('No. STR'),
          TextField(
            controller: _strCtrl,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
            decoration: _inputDecoration(
              hint: 'Masukkan Nomor STR aktif',
              suffixIcon: Icons.badge_outlined,
            ),
          ),
          const SizedBox(height: 14),
          _buildFieldLabel('No. SIP'),
          TextField(
            controller: _sipCtrl,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
            decoration: _inputDecoration(
              hint: 'Masukkan Nomor SIP aktif',
              suffixIcon: Icons.verified_outlined,
            ),
          ),
          const SizedBox(height: 14),
          _buildFieldLabel('Nomor Telepon / WhatsApp'),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
            decoration: _inputDecoration(
              hint: 'Contoh: 081234567890',
              suffixIcon: Icons.phone_outlined,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLayananCard() {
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
          _buildFieldLabel('Biaya Konsultasi (per sesi 30 menit)'),
          TextField(
            controller: _feeCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F172A),
            ),
            decoration: _inputDecoration(
              prefixText: 'Rp ',
              hint: '150000',
              suffixIcon: Icons.payments_outlined,
            ),
          ),
          const SizedBox(height: 14),
          _buildFieldLabel('Pengalaman Praktik'),
          TextField(
            controller: _expCtrl,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
            decoration: _inputDecoration(
              hint: 'Contoh: 10 tahun',
              suffixIcon: Icons.work_history_outlined,
            ),
          ),
          const SizedBox(height: 14),
          _buildFieldLabel('Tentang Dokter'),
          TextField(
            controller: _bioCtrl,
            maxLines: 3,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF0F172A),
              height: 1.4,
            ),
            decoration: InputDecoration(
              hintText: 'Tuliskan deskripsi singkat profil & keahlian Anda...',
              hintStyle: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF94A3B8),
              ),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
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
        ],
      ),
    );
  }

  Widget _buildLokasiPraktikCard() {
    final hospital = JemberLocationService.instance.resolveDoctorHospitalInJember(
      institution: _instCtrl.text,
      address: _addressCtrl.text,
      doctorName: _nameCtrl.text,
    );
    final displayLat = _pickedLat ?? hospital.latitude;
    final displayLng = _pickedLng ?? hospital.longitude;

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
          _buildFieldLabel('Institusi / Rumah Sakit'),
          TextField(
            controller: _instCtrl,
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
            decoration: _inputDecoration(
              hint: 'Contoh: RSD dr. Soebandi Jember',
              suffixIcon: Icons.local_hospital_outlined,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Alamat Praktik',
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF475569),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () async {
                  final picked = await showJemberLocationPickerModal(
                    context,
                    title: 'Tentukan Lokasi Praktik RS di Kota Jember',
                    initialAddress: _addressCtrl.text,
                    initialLat: displayLat,
                    initialLng: displayLng,
                    role: 'dokter',
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _pickedLat = picked.latitude;
                      _pickedLng = picked.longitude;
                      _addressCtrl.text = picked.address;
                    });
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.edit_location_alt_rounded,
                        size: 14,
                        color: _darkGreen,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Peta / GPS',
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
            maxLines: 2,
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF0F172A),
              height: 1.35,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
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
          GiatRealMapWidget(
            centerLat: displayLat,
            centerLng: displayLng,
            initialZoom: 14.8,
            height: 190,
            interactive: false,
            showControls: false,
            markers: [
              GiatMapMarker(
                id: 'edit_rs_dokter_jember',
                title: _instCtrl.text.isNotEmpty
                    ? _instCtrl.text
                    : 'Lokasi Praktik Dokter',
                subtitle: _addressCtrl.text,
                latitude: displayLat,
                longitude: displayLng,
                type: GiatMapMarkerType.dokter,
                isSelected: true,
                isPulsing: true,
              ),
            ],
            topBadgeText: 'Lokasi Praktik RS • Kota Jember',
            bottomBannerTitle: _instCtrl.text.isNotEmpty
                ? _instCtrl.text
                : hospital.namaRs,
            bottomBannerSubtitle:
                'Koordinat: ${displayLat.toStringAsFixed(4)}, ${displayLng.toStringAsFixed(4)}',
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
