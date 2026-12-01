import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:giat/widgets/giat_background.dart';
import '../../../services/dokter_api_service.dart';
import '../../../services/jember_location_service.dart';
import '../../../services/storage_service.dart';
import '../../../widgets/giat_real_map_widget.dart';
import '../models/dokter_models.dart';
import 'dokter_edit_informasi_screen.dart';
import 'dokter_jadwal_praktik_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// INFORMASI PROFILE DOKTER
// - Tombol "Edit" (ikon pensil) di header -> Ganti Foto Profil (Kamera / Galeri)
// - Kartu Informasi Profesional & Praktik -> Edit Informasi Dokter (seperti Pasien)
// - Kartu Jadwal Praktik -> Ubah Jadwal Terima Konsultasi (tampil saat Pasien booking)
// ─────────────────────────────────────────────────────────────────────────────

class DokterInformasiProfileScreen extends StatefulWidget {
  final String? doctorName;
  final String? specialty;

  const DokterInformasiProfileScreen({
    super.key,
    this.doctorName,
    this.specialty,
  });

  @override
  State<DokterInformasiProfileScreen> createState() =>
      _DokterInformasiProfileScreenState();
}

class _DokterInformasiProfileScreenState
    extends State<DokterInformasiProfileScreen> {
  static const _darkGreen = Color(0xFF065A37);
  static const _border = Color(0xFFE2E8F0);

  bool _isUploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    if (widget.doctorName != null && widget.doctorName!.isNotEmpty) {
      DokterProfileState.instance.syncFromUser(
        name: widget.doctorName,
        spec: widget.specialty,
      );
    }
    DokterProfileState.instance.loadProfile(fallbackName: widget.doctorName);
  }

  Future<void> _navigateToEditInformasi() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DokterEditInformasiScreen(
          initialDoctorName: DokterProfileState.instance.doctorName,
        ),
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Informasi profil dokter berhasil diperbarui!',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
          backgroundColor: _darkGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  Future<void> _navigateToJadwalPraktik() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DokterJadwalPraktikScreen(
          doctorName: DokterProfileState.instance.doctorName,
        ),
      ),
    );
  }

  Future<void> _pickImage(
    BuildContext context,
    ImageSource source,
    DokterProfileState profileState,
  ) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 80,
      );
      if (picked == null) return;

      final file = File(picked.path);
      if (mounted) setState(() => _isUploadingPhoto = true);

      profileState.updateAvatar(type: 'file', path: file.path);
      await profileState.saveLocalProfileCache();

      // Simpan langsung di cache lokal user
      final user = await StorageService().getUser();
      if (user != null) {
        await StorageService().saveUser(user.copyWith(fotoProfile: file.path));
      }

      // Unggah & sinkronkan ke database Supabase / Backend
      final res = await DokterApiService().updateFotoProfil(
        file,
        doctorName: profileState.doctorName,
      );
      final newUrl = res.data?['foto_profile'] ??
          res.data?['foto_profil'] ??
          res.data?['foto_url'] ??
          res.data?['foto'] ??
          res.data?['url'];
      if (newUrl != null && newUrl.toString().isNotEmpty) {
        profileState.syncFromUser(avatar: newUrl.toString());
        await profileState.saveLocalProfileCache();
        final latestUser = await StorageService().getUser();
        if (latestUser != null) {
          await StorageService().saveUser(
            latestUser.copyWith(fotoProfile: profileState.avatarPath),
          );
        }
      }

      if (mounted) setState(() => _isUploadingPhoto = false);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Foto profil dokter berhasil diperbarui!',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
            backgroundColor: _darkGreen,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _isUploadingPhoto = false);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal memilih atau mengunggah foto: $e'),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _showChangeProfilePhotoModal(BuildContext context) {
    final profileState = DokterProfileState.instance;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Ganti Foto Profil',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Pilih sumber foto dari kamera atau galeri handphone Anda.',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 20),

              // Action: Kamera
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.camera_alt_rounded,
                    color: _darkGreen,
                    size: 22,
                  ),
                ),
                title: Text(
                  'Ambil Foto dari Kamera',
                  style: GoogleFonts.inter(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF94A3B8),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(context, ImageSource.camera, profileState);
                },
              ),

              const Divider(height: 1, color: Color(0xFFF1F5F9)),

              // Action: Galeri
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0E7FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.photo_library_rounded,
                    color: Color(0xFF4338CA),
                    size: 22,
                  ),
                ),
                title: Text(
                  'Pilih dari Galeri Foto',
                  style: GoogleFonts.inter(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF94A3B8),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(context, ImageSource.gallery, profileState);
                },
              ),

              const Divider(height: 1, color: Color(0xFFF1F5F9)),

              // Action: Avatar Preset
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 10, left: 8),
                child: Text(
                  'Pilihan Avatar Dokter',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF475569),
                  ),
                ),
              ),
              SizedBox(
                height: 72,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemCount: profileState.presetAvatars.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (context, idx) {
                    final item = profileState.presetAvatars[idx];
                    final isSelected = profileState.avatarPath == item['path'];

                    return GestureDetector(
                      onTap: () async {
                        Navigator.pop(ctx);
                        profileState.updateAvatar(
                          type: item['type']!,
                          path: item['path']!,
                        );
                        await profileState.saveLocalProfileCache();
                        final u = await StorageService().getUser();
                        if (u != null) {
                          await StorageService().saveUser(
                            u.copyWith(fotoProfile: item['path']!),
                          );
                        }
                        await DokterApiService().updateFotoProfil(
                          item['path']!,
                          doctorName: profileState.doctorName,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Avatar ${item['name']} berhasil diterapkan!',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              backgroundColor: _darkGreen,
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          );
                        }
                      },
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected
                                ? _darkGreen
                                : const Color(0xFFE2E8F0),
                            width: isSelected ? 3 : 1.5,
                          ),
                        ),
                        child: ClipOval(
                          child: item['type'] == 'asset'
                              ? Image.asset(item['path']!, fit: BoxFit.cover)
                              : Image.network(
                                  item['path']!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (c, e, s) => Container(
                                    color: const Color(0xFFDCFCE7),
                                    child: const Icon(
                                      Icons.person,
                                      color: _darkGreen,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),

              // Action: Hapus Foto Profil
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFDC2626),
                    size: 22,
                  ),
                ),
                title: Text(
                  'Hapus Foto Profil',
                  style: GoogleFonts.inter(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFDC2626),
                  ),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  profileState.resetAvatar();
                  await profileState.saveLocalProfileCache();
                  final u = await StorageService().getUser();
                  if (u != null) {
                    await StorageService().saveUser(u.copyWith(fotoProfile: ''));
                  }
                  await DokterApiService().updateFotoProfil(
                    '',
                    doctorName: profileState.doctorName,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Foto profil berhasil dihapus (avatar bawaan)',
                          style: GoogleFonts.inter(fontWeight: FontWeight.w600),
                        ),
                        backgroundColor: const Color(0xFFDC2626),
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileState = DokterProfileState.instance;

    return ListenableBuilder(
      listenable: profileState,
      builder: (context, _) {
        final currentName = profileState.doctorName;
        final currentSpecialty = profileState.specialty;

        return Scaffold(
          backgroundColor: const Color(0xFFF7FAF8),
          body: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _ProfileTopographyPainter(),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(
                    context,
                    currentName,
                    currentSpecialty,
                    profileState,
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: const EdgeInsets.only(bottom: 50),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 20),

                          // Section 1: Informasi Profesional (Ketuk untuk Ubah seperti Pasien)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Informasi Profesional',
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: _navigateToEditInformasi,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFECFDF5),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: const Color(0xFF86EFAC),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.edit_note_rounded,
                                          size: 15,
                                          color: _darkGreen,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Ubah',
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
                          ),

                          const SizedBox(height: 12),

                          // Spesialisasi
                          _buildFieldBlock(
                            label: 'Spesialisasi',
                            onTap: _navigateToEditInformasi,
                            content: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    currentSpecialty,
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: Color(0xFF94A3B8),
                                ),
                              ],
                            ),
                          ),

                          // No. STR
                          _buildFieldBlock(
                            label: 'No. STR',
                            onTap: _navigateToEditInformasi,
                            content: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    profileState.strNumber,
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: Color(0xFF94A3B8),
                                ),
                              ],
                            ),
                          ),

                          // No. SIP
                          _buildFieldBlock(
                            label: 'No. SIP',
                            onTap: _navigateToEditInformasi,
                            content: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    profileState.sipNumber,
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: Color(0xFF94A3B8),
                                ),
                              ],
                            ),
                          ),

                          // Institusi
                          _buildFieldBlock(
                            label: 'Institusi',
                            onTap: _navigateToEditInformasi,
                            content: Row(
                              children: [
                                const Icon(
                                  Icons.add_box_outlined,
                                  size: 19,
                                  color: Color(0xFF0F172A),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    profileState.institution,
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: Color(0xFF94A3B8),
                                ),
                              ],
                            ),
                          ),

                          // Biaya Konsultasi & Pengalaman
                          _buildFieldBlock(
                            label: 'Biaya & Pengalaman',
                            onTap: _navigateToEditInformasi,
                            content: Row(
                              children: [
                                const Icon(
                                  Icons.payments_outlined,
                                  size: 19,
                                  color: Color(0xFF0F172A),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${profileState.formattedConsultationFee} / sesi • ${profileState.experience}',
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: _darkGreen,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: Color(0xFF94A3B8),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Section 2: Praktik
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Text(
                              'Praktik',
                              style: GoogleFonts.inter(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Alamat Praktik
                          _buildFieldBlock(
                            label: 'Alamat Praktik',
                            onTap: _navigateToEditInformasi,
                            content: Row(
                              children: [
                                const Icon(
                                  Icons.location_on_outlined,
                                  size: 19,
                                  color: Color(0xFF0F172A),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    profileState.practiceAddress,
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: Color(0xFF94A3B8),
                                ),
                              ],
                            ),
                          ),

                          // Map Preview Card Real Rumah Sakit Kota Jember
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 4,
                            ),
                            child: Builder(
                              builder: (ctx) {
                                final hospital = JemberLocationService.instance
                                    .resolveDoctorHospitalInJember(
                                  institution: profileState.institution,
                                  address: profileState.practiceAddress,
                                  doctorName: profileState.doctorName,
                                );
                                final displayLat =
                                    profileState.hasCustomCoordinates
                                        ? profileState.latitude
                                        : hospital.latitude;
                                final displayLng =
                                    profileState.hasCustomCoordinates
                                        ? profileState.longitude
                                        : hospital.longitude;

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    GiatRealMapWidget(
                                      centerLat: displayLat,
                                      centerLng: displayLng,
                                      initialZoom: 14.8,
                                      height: 205,
                                      interactive: false,
                                      showControls: false,
                                      markers: [
                                        GiatMapMarker(
                                          id: 'rs_dokter_jember',
                                          title: profileState.institution,
                                          subtitle:
                                              profileState.practiceAddress,
                                          latitude: displayLat,
                                          longitude: displayLng,
                                          type: GiatMapMarkerType.dokter,
                                          isSelected: true,
                                          isPulsing: true,
                                        ),
                                      ],
                                      topBadgeText:
                                          'Lokasi Praktik RS • Kota Jember',
                                      bottomBannerTitle:
                                          profileState.institution,
                                      bottomBannerSubtitle:
                                          '${profileState.practiceAddress} (${displayLat.toStringAsFixed(4)}, ${displayLng.toStringAsFixed(4)})',
                                    ),
                                    const SizedBox(height: 8),
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        onPressed: () async {
                                          final picked =
                                              await showJemberLocationPickerModal(
                                            context,
                                            title:
                                                'Tentukan Lokasi Praktik RS di Kota Jember',
                                            initialAddress:
                                                profileState.practiceAddress,
                                            initialLat: displayLat,
                                            initialLng: displayLng,
                                            role: 'dokter',
                                          );
                                          if (picked != null && mounted) {
                                            profileState
                                                .updatePracticeCoordinates(
                                              lat: picked.latitude,
                                              lng: picked.longitude,
                                              address: picked.address,
                                            );
                                            await profileState
                                                .saveLocalProfileCache();
                                            await DokterApiService()
                                                .updateProfile(
                                              {
                                                'nama': profileState.doctorName,
                                                'spesialisasi':
                                                    profileState.specialty,
                                                'no_str':
                                                    profileState.strNumber,
                                                'no_sip':
                                                    profileState.sipNumber,
                                                'institusi':
                                                    profileState.institution,
                                                'alamat_praktik':
                                                    picked.address,
                                                'jadwal_praktik': profileState
                                                    .practiceSchedule,
                                                'jadwal_konsultasi':
                                                    profileState.weeklySchedules
                                                        .map((d) => d.toJson())
                                                        .toList(),
                                                'latitude': picked.latitude,
                                                'longitude': picked.longitude,
                                              },
                                              doctorName:
                                                  profileState.doctorName,
                                            );
                                            if (!context.mounted) return;
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  'Lokasi praktik dokter (${picked.formattedLatLng}) berhasil disimpan & dikunci!',
                                                  style: GoogleFonts.inter(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                backgroundColor: _darkGreen,
                                                behavior:
                                                    SnackBarBehavior.floating,
                                              ),
                                            );
                                          }
                                        },
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: _darkGreen,
                                          side: const BorderSide(
                                            color: _darkGreen,
                                            width: 1.2,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.edit_location_alt_rounded,
                                          size: 16,
                                        ),
                                        label: Text(
                                          'Atur Lokasi Praktik RS di Jember (GPS / Peta)',
                                          style: GoogleFonts.inter(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Jadwal Praktik (Dapat Diubah & Sinkron ke Booking Pasien)
                          _buildJadwalPraktikBlock(profileState),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildJadwalPraktikBlock(DokterProfileState profileState) {
    final schedules = profileState.weeklySchedules;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Jadwal Praktik',
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _navigateToJadwalPraktik,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 19,
                            color: _darkGreen,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              profileState.practiceSchedule,
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: Color(0xFF94A3B8),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1, color: Color(0xFFF1F5F9)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: schedules.map((d) {
                          final active = d.isOpen && d.slots.isNotEmpty;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? const Color(0xFFECFDF5)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: active
                                    ? const Color(0xFF86EFAC)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Text(
                              active
                                  ? '${d.dayName}: ${d.openTime}–${d.closeTime}'
                                  : '${d.dayName}: Tutup',
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                fontWeight:
                                    active ? FontWeight.w700 : FontWeight.w500,
                                color: active
                                    ? _darkGreen
                                    : const Color(0xFF94A3B8),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _navigateToJadwalPraktik,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _darkGreen,
                            side: const BorderSide(
                              color: _darkGreen,
                              width: 1.2,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(
                            Icons.edit_calendar_rounded,
                            size: 16,
                          ),
                          label: Text(
                            'Ubah Jadwal Terima Konsultasi',
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldBlock({
    required String label,
    required Widget content,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: content,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    String name,
    String specialty,
    DokterProfileState profileState,
  ) {
    return ClipPath(
      clipper: _ProfileHeaderOrganicClipper(),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF22C55E),
              Color(0xFF10B981),
              Color(0xFF0F7644),
              Color(0xFF065A37),
            ],
            stops: [0.0, 0.35, 0.70, 1.0],
          ),
        ),
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _HeaderWaveOverlayPainter(),
              ),
            ),
            SafeArea(
              bottom: false,
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 48),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Top Navigation Row: "Kembali" & Tombol "Edit" (ikon pensil -> Ganti Foto Profil)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.of(context).pop(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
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
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Tombol Edit dengan ikon pensil untuk mengganti foto profil dokter (Kamera / Galeri)
                          GestureDetector(
                            onTap: () => _showChangeProfilePhotoModal(context),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.edit_outlined,
                                    size: 15,
                                    color: Color(0xFF065A37),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Edit',
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF065A37),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Avatar Circle with White Border & Camera Badge
                      Center(
                        child: GestureDetector(
                          onTap: () => _showChangeProfilePhotoModal(context),
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 104,
                                height: 104,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 3.5,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.18,
                                      ),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: ClipOval(
                                  child: _isUploadingPhoto
                                      ? Container(
                                          color: const Color(0xFFDCFCE7),
                                          child: const Center(
                                            child: SizedBox(
                                              width: 26,
                                              height: 26,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.5,
                                                color: _darkGreen,
                                              ),
                                            ),
                                          ),
                                        )
                                      : profileState.buildAvatarWidget(
                                          size: 104,
                                          iconSize: 52,
                                        ),
                                ),
                              ),
                              Positioned(
                                bottom: 2,
                                right: 2,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFBBF24),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.2,
                                        ),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt_rounded,
                                    size: 15,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Doctor Name
                      SizedBox(
                        width: double.infinity,
                        child: Text(
                          name,
                          style: GoogleFonts.inter(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: -0.2,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),

                      const SizedBox(height: 4),

                      // Doctor Specialty
                      SizedBox(
                        width: double.infinity,
                        child: Text(
                          specialty,
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            color: Colors.white.withValues(alpha: 0.92),
                            fontWeight: FontWeight.w500,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CUSTOM CLIPPERS & PAINTERS
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileHeaderOrganicClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.lineTo(0, size.height - 38);

    path.cubicTo(
      size.width * 0.28,
      size.height + 16,
      size.width * 0.72,
      size.height + 12,
      size.width,
      size.height - 30,
    );

    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _HeaderWaveOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.fill;

    final path = Path();
    path.moveTo(0, size.height * 0.45);
    path.cubicTo(
      size.width * 0.35,
      size.height * 0.55,
      size.width * 0.20,
      size.height * 0.85,
      0,
      size.height - 30,
    );
    path.close();
    canvas.drawPath(path, paint);

    final paint2 = Paint()
      ..color = const Color(0xFF34D399).withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;

    final path2 = Path();
    path2.moveTo(0, size.height * 0.65);
    path2.cubicTo(
      size.width * 0.40,
      size.height * 0.75,
      size.width * 0.15,
      size.height * 0.95,
      0,
      size.height,
    );
    path2.close();
    canvas.drawPath(path2, paint2);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ProfileTopographyPainter extends CustomPainter {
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
