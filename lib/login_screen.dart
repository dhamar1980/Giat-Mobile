import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'config/api_config.dart';
import 'constants/api_constants.dart';
import 'master_layout.dart';
import 'models/user_model.dart';
import 'models/pasien_profile_state.dart';
import 'register_screen.dart';
import 'screens/dokter/dokter_home_screen.dart';
import 'screens/dokter/models/dokter_models.dart';
import 'screens/apotek/apoteker_home_screen.dart';
import 'screens/apotek/models/apotek_models.dart';
import 'screens/admin/admin_home_screen.dart';
import 'forgot_password_screen.dart';
import 'services/auth_service.dart';
import 'services/storage_service.dart';
import 'widgets/giat_auth_background.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Demo credentials — untuk simulasi login
// ─────────────────────────────────────────────────────────────────────────────
const _demoUsers = [
  // 1. Pasien
  {'email': 'pasien', 'password': 'pasien', 'role': 'pasien', 'name': 'Pasien'},
  {'email': 'pasien@giat.id', 'password': 'pasien', 'role': 'pasien', 'name': 'Pasien'},
  {'email': 'pasien@giat.id', 'password': '123456', 'role': 'pasien', 'name': 'Pasien'},
  {'email': 'siti.aisyah@gmail.com', 'password': 'password123', 'role': 'pasien', 'name': 'Siti Aisyah'},
  {'email': 'siti', 'password': 'pasien', 'role': 'pasien', 'name': 'Siti Aisyah'},
  {'email': 'siti', 'password': 'password123', 'role': 'pasien', 'name': 'Siti Aisyah'},

  // 2. Dokter
  {'email': 'dr.budi.santoso@giat.id', 'password': 'password123', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD', 'specialty': 'Dokter Spesialis Penyakit Dalam', 'institution': 'RS Medika Utama'},
  {'email': 'dokter', 'password': 'dokter', 'role': 'dokter', 'name': 'Dr. Andi Pratama'},
  {'email': 'dokter@giat.id', 'password': 'dokter', 'role': 'dokter', 'name': 'Dr. Andi Pratama'},
  {'email': 'dokter@giat.id', 'password': '123456', 'role': 'dokter', 'name': 'Dr. Andi Pratama'},
  {'email': 'dr.ahmad@gmail.com', 'password': 'password123', 'role': 'dokter', 'name': 'dr. Ahmad Pratama'},
  {'email': 'dr.siti@gmail.com', 'password': 'password123', 'role': 'dokter', 'name': 'dr. Siti Rahmawati, Sp.PD'},
  {'email': 'dr.budi@gmail.com', 'password': 'password123', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'dr.budi@gmail.com', 'password': 'dokter', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'dr.budi@gmail.com', 'password': '123456', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'dr.budi', 'password': 'password123', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'dr.budi', 'password': 'dokter', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'dr.budi', 'password': '123456', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'dr budi', 'password': 'dokter', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'dr budi', 'password': 'password123', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'dr budi', 'password': '123456', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'budi', 'password': 'budi', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'budi', 'password': 'dokter', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},
  {'email': 'budi', 'password': '123456', 'role': 'dokter', 'name': 'dr. Budi Santoso, Sp.PD-KGH', 'specialty': 'Spesialis Penyakit Dalam / Konsultan Ginjal Hipertensi (Sp.PD-KGH)', 'institution': 'RS Medika Utama'},

  // 3. Apoteker
  {'email': 'apotek.kimiafarma.jember@gmail.com', 'password': 'password123', 'role': 'apotek', 'name': 'Apotek Kimia Farma Jember'},
  {'email': 'apotek.k24.jember@gmail.com', 'password': 'password123', 'role': 'apotek', 'name': 'Apotek K-24 Sumbersari Jember'},
  {'email': 'apotek.sentosa@gmail.com', 'password': 'password123', 'role': 'apotek', 'name': 'Apotek Sehat Ginjal Sentosa Jember'},
  {'email': 'apotek.dago@kimiafarma.co.id', 'password': 'password123', 'role': 'apotek', 'name': 'Apotek Kimia Farma Jember'},
  {'email': 'apotek', 'password': 'apotek', 'role': 'apotek', 'name': 'Apotek Kimia Farma Jember'},
  {'email': 'apotek', 'password': 'password123', 'role': 'apotek', 'name': 'Apotek Kimia Farma Jember'},
  {'email': 'apoteker', 'password': 'apoteker', 'role': 'apoteker', 'name': 'Apt. Aminah, S.Farm'},
  {'email': 'apoteker@giat.id', 'password': 'apoteker', 'role': 'apoteker', 'name': 'Apt. Aminah, S.Farm'},
  {'email': 'apoteker@giat.id', 'password': '123456', 'role': 'apoteker', 'name': 'Apt. Aminah, S.Farm'},
  {'email': 'aminah', 'password': 'apoteker', 'role': 'apoteker', 'name': 'Apt. Aminah, S.Farm'},
  {'email': 'aminah', 'password': 'password123', 'role': 'apoteker', 'name': 'Apt. Aminah, S.Farm'},
  {'email': 'kf.dago@gmail.com', 'password': 'password123', 'role': 'apotek', 'name': 'Apotek Kimia Farma Jember'},
  {'email': 'k24.buahbatu@gmail.com', 'password': 'password123', 'role': 'apotek', 'name': 'Apotek K-24 Sumbersari Jember'},
  {'email': 'mandiri.medika@gmail.com', 'password': 'password123', 'role': 'apotek', 'name': 'Apotek Sehat Ginjal Sentosa Jember'},

  // 4. Admin
  {'email': 'admin@gmail.com', 'password': 'password123', 'role': 'admin', 'name': 'Admin GIAT'},
  {'email': 'admin@gmail.com', 'password': 'admin', 'role': 'admin', 'name': 'Admin GIAT'},
  {'email': 'admin@gmail.com', 'password': '123456', 'role': 'admin', 'name': 'Admin GIAT'},
  {'email': 'admin', 'password': 'admin', 'role': 'admin', 'name': 'Admin GIAT'},
  {'email': 'admin', 'password': 'password123', 'role': 'admin', 'name': 'Admin GIAT'},
  {'email': 'admin', 'password': 'Admin@123', 'role': 'admin', 'name': 'Admin GIAT'},
  {'email': 'admin', 'password': '123456', 'role': 'admin', 'name': 'Admin GIAT'},
  {'email': 'admin@giat.id', 'password': 'admin', 'role': 'admin', 'name': 'Admin GIAT'},
  {'email': 'admin@giat.id', 'password': 'Admin@123', 'role': 'admin', 'name': 'Admin GIAT'},
  {'email': 'admin@giat.id', 'password': 'password123', 'role': 'admin', 'name': 'Admin GIAT'},
  {'email': 'admin@giat.id', 'password': '123456', 'role': 'admin', 'name': 'Admin GIAT'},
];

// ─────────────────────────────────────────────────────────────────────────────
// LOGIN SCREEN (Figma Node: 1018:4273)
// ─────────────────────────────────────────────────────────────────────────────

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _obscurePass = true;
  bool _isLoading = false;
  bool _isGoogleLoading = false;

  // Animations
  late final AnimationController _animCtrl;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _bubble1Slide;
  late final Animation<Offset> _bubble2Slide;
  late final Animation<Offset> _cardSlide;

  // Colors based on Figma design
  static const _primaryDarkGreen = Color(0xFF065A37);
  static const _bubbleGreen = Color(0xFF22C55E);
  static const _bubbleDarkGreen = Color(0xFF065A37);
  static const _buttonDarkGreen = Color(0xFF044E2F);
  static const _linkMintGreen = Color(0xFF34D399);

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);

    _bubble1Slide = Tween<Offset>(
      begin: const Offset(0.2, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animCtrl,
      curve: const Interval(0.1, 0.65, curve: Curves.easeOutCubic),
    ));

    _bubble2Slide = Tween<Offset>(
      begin: const Offset(-0.2, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animCtrl,
      curve: const Interval(0.25, 0.8, curve: Curves.easeOutCubic),
    ));

    _cardSlide = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animCtrl,
      curve: const Interval(0.35, 1.0, curve: Curves.easeOutCubic),
    ));

    _animCtrl.forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    // Pastikan ApiConfig langsung sinkron ke URL tunnel terkini dari ApiConstants
    final currentHost = Uri.tryParse(ApiConstants.serverUrl)?.host ?? '';
    final activeHost = Uri.tryParse(ApiConfig.baseUrl)?.host ?? '';
    if (currentHost.isNotEmpty &&
        activeHost != currentHost &&
        (activeHost.contains('trycloudflare.com') ||
         activeHost == '10.0.2.2' ||
         activeHost == '127.0.0.1' ||
         activeHost == 'localhost' ||
         activeHost.isEmpty)) {
      debugPrint('🔄 Mengalihkan Base URL dari $activeHost ke $currentHost');
      ApiConfig.setBaseUrl(ApiConstants.defaultBaseUrl);
      StorageService().saveBaseUrl(ApiConstants.defaultBaseUrl);
    }

    final rawEmail = _emailCtrl.text.trim();
    final rawPass = _passCtrl.text.trim();

    // Pemetaan shortcut alias ke akun resmi database Supabase / Laravel
    String targetEmail = rawEmail.toLowerCase();
    String targetPass = rawPass;

    if (targetEmail == 'pasien' || targetEmail == 'siti') {
      targetEmail = 'siti.aisyah@gmail.com';
      if (targetPass == 'pasien') targetPass = 'password123';
    } else if (targetEmail == 'dokter' ||
        targetEmail == 'dr.budi' ||
        targetEmail == 'dr.budi@gmail.com' ||
        targetEmail == 'budi' ||
        targetEmail == 'dr budi') {
      targetEmail = 'dr.budi.santoso@giat.id';
      if (targetPass == 'dokter') targetPass = 'password123';
    } else if (targetEmail == 'apoteker' ||
        targetEmail == 'apotek' ||
        targetEmail == 'aminah') {
      targetEmail = 'apotek.kimiafarma.jember@gmail.com';
      if (targetPass == 'apoteker' || targetPass == 'apotek') {
        targetPass = 'password123';
      }
    } else if (targetEmail == 'admin') {
      targetEmail = 'admin@gmail.com';
      if (targetPass == 'admin') targetPass = 'password123';
    }

    try {
      // 1. Coba login ke API Backend GIAT (Laravel + Supabase)
      final result = await AuthService().loginWithEmailPassword(
        email: targetEmail,
        password: targetPass,
        role: targetEmail == 'admin@gmail.com' ? 'admin' : null,
      );

      if (!mounted) return;

      if (result.success) {
        setState(() => _isLoading = false);
        _showSnack(result.message);

        final role = (result.role ?? result.user?.role ?? 'pasien').toLowerCase();
        final name = result.user?.nama ?? 'Pengguna';

        if (role == 'dokter') {
          DokterProfileState.instance.syncFromUser(
            name: name,
            spec: result.user?.spesialisasi,
            str: result.user?.noStr,
            sip: result.user?.noSip,
            inst: result.user?.instansi,
            avatar: result.user?.fotoProfile,
          );
        } else if (role == 'apotek' || role == 'apoteker') {
          ApotekProfileState.instance.syncFromUser(
            name: name,
            avatar: result.user?.fotoProfile,
          );
        } else {
          PasienProfileState.instance.syncFromUser(
            name: name,
            avatar: result.user?.fotoProfile,
          );
        }

        Widget targetScreen;
        if (role == 'admin') {
          targetScreen = AdminHomeScreen(
            adminName: name,
            adminEmail: result.user?.email ?? targetEmail,
          );
        } else if (role == 'dokter') {
          targetScreen = DokterHomeScreen(doctorName: name);
        } else if (role == 'apotek' || role == 'apoteker') {
          targetScreen = ApotekerHomeScreen(apotekerName: name);
        } else {
          targetScreen = MasterLayout(userName: name);
        }

        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => targetScreen),
          (route) => false,
        );
        return;
      }

      // 2. Jika gagal atau offline, periksa apakah input cocok dengan demo users
      final demoEmail = rawEmail.toLowerCase();
      final match = _demoUsers.where(
        (u) =>
            (u['email'] == demoEmail || u['email'] == targetEmail) &&
            (u['password'] == rawPass || u['password'] == targetPass),
      );

      setState(() => _isLoading = false);

      if (match.isNotEmpty) {
        final user = match.first;
        final role = user['role']!;
        final name = user['name'] ?? 'Pengguna';

        final demoUser = UserModel(
          id: role == 'dokter' ? 2 : (role == 'pasien' ? 1 : 3),
          nama: name,
          email: targetEmail.contains('@') ? targetEmail : demoEmail,
          role: role,
          spesialisasi: user['specialty'],
          instansi: user['institution'],
        );
        await StorageService().saveUser(demoUser);
        await StorageService().saveRole(role);
        await StorageService().saveToken('demo_${role}_$demoEmail');

        if (role == 'dokter') {
          DokterProfileState.instance.syncFromUser(
            name: name,
            spec: user['specialty'],
            inst: user['institution'],
          );
        } else if (role == 'apotek' || role == 'apoteker') {
          ApotekProfileState.instance.syncFromUser(
            name: name,
            avatar: demoUser.fotoProfile,
          );
        } else {
          PasienProfileState.instance.syncFromUser(
            name: name,
            avatar: demoUser.fotoProfile,
          );
        }

        _showSnack('Server offline / fallback demo: $role');

        Widget targetScreen;
        if (role == 'admin') {
          targetScreen = AdminHomeScreen(
            adminName: name,
            adminEmail: demoUser.email,
          );
        } else if (role == 'dokter') {
          targetScreen = DokterHomeScreen(doctorName: name);
        } else if (role == 'apotek' || role == 'apoteker') {
          targetScreen = ApotekerHomeScreen(apotekerName: name);
        } else {
          targetScreen = MasterLayout(userName: name);
        }

        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => targetScreen),
          (route) => false,
        );
        return;
      }

      _showSnack(result.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnack('Terjadi kesalahan: $e', isError: true);
    }
  }

  Future<void> _handleGoogleLogin() async {
    setState(() => _isGoogleLoading = true);
    try {
      final result = await AuthService().signInWithGoogle(role: 'pasien');
      if (!mounted) return;

      if (result.success) {
        _showSnack(result.message);

        final role = (result.role ?? 'pasien').toLowerCase();
        final name = result.user?.nama ?? 'Pasien';

        if (role == 'dokter') {
          DokterProfileState.instance.syncFromUser(
            name: name,
            spec: result.user?.spesialisasi,
            inst: result.user?.instansi,
            avatar: result.user?.fotoProfile,
          );
        } else if (role == 'apotek' || role == 'apoteker') {
          ApotekProfileState.instance.syncFromUser(
            name: name,
            avatar: result.user?.fotoProfile,
          );
        } else {
          PasienProfileState.instance.syncFromUser(
            name: name,
            avatar: result.user?.fotoProfile,
          );
        }

        Widget targetScreen;
        if (role == 'admin') {
          targetScreen = AdminHomeScreen(
            adminName: name,
            adminEmail: result.user?.email,
          );
        } else if (role == 'dokter') {
          targetScreen = DokterHomeScreen(doctorName: name);
        } else if (role == 'apotek' || role == 'apoteker') {
          targetScreen = ApotekerHomeScreen(apotekerName: name);
        } else {
          targetScreen = MasterLayout(userName: name);
        }

        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => targetScreen),
          (route) => false,
        );
      } else {
        _showSnack(result.message, isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack('Google Sign-In gagal: $e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isGoogleLoading = false);
      }
    }
  }

  void _showServerConfigDialog() {
    final controller = TextEditingController(text: ApiConfig.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.settings_outlined, color: _primaryDarkGreen),
            const SizedBox(width: 8),
            Text(
              'Pengaturan Server Backend',
              style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pilih atau masukkan Base URL API Laravel GIAT:',
              style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: 'Base URL API',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              style: GoogleFonts.inter(fontSize: 13),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.cloud_outlined, size: 16),
                  label: const Text('Reset ke Cloudflare Tunnel'),
                  onPressed: () => controller.text = ApiConfig.tunnelBaseUrl,
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _buttonDarkGreen,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final newUrl = controller.text.trim();
              if (newUrl.isNotEmpty) {
                await StorageService().saveBaseUrl(newUrl);
                if (mounted) {
                  _showSnack('Base URL diatur ke: $newUrl');
                }
              }
              Navigator.of(ctx).pop();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  void _handleForgotPassword() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const ForgotPasswordScreen(),
      ),
    );
  }

  void _handleRegister() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const RegisterScreen(),
      ),
    );
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: isError ? const Color(0xFFEF4444) : _primaryDarkGreen,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      content: Text(
        msg,
        style: GoogleFonts.inter(
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);

    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ));

    return Scaffold(
      backgroundColor: const Color(0xFFF6FAF7),
      body: Stack(
        children: [
          // ── Background Topography + Glow (Tetap Diam Saat Keyboard Terbuka) ──
          Positioned(
            top: 0,
            left: 0,
            width: screenSize.width,
            height: screenSize.height,
            child: GiatAuthBackground(
              screenSize: screenSize,
              showBottomWaves: false,
            ),
          ),

          // ── Scrollable Layout ──
          SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Ensure card fills available vertical space on tall screens,
                // but never squishes below 460px when keyboard appears!
                const topEstimatedHeight = 290.0;
                final cardMinHeight = (constraints.maxHeight - topEstimatedHeight).clamp(460.0, double.infinity);

                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // ── Top Header Section (Logo + Chat Bubbles) ──
                        _buildTopSection(),

                        const SizedBox(height: 18),

                        // ── Bottom Green Form Card ──
                        SlideTransition(
                          position: _cardSlide,
                          child: FadeTransition(
                            opacity: _fadeAnim,
                            child: _buildBottomCard(minHeight: cardMinHeight),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // TOP SECTION: LOGO + CHAT BUBBLES
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildTopSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),

          // Logo GIAT | Ginjal Sehat
          FadeTransition(
            opacity: _fadeAnim,
            child: Center(
              child: GestureDetector(
                onLongPress: _showServerConfigDialog,
                child: Tooltip(
                  message: 'Tekan lama untuk ubah Server URL',
                  child: const _GiatLogoHeader(),
                ),
              ),
            ),
          ),

          const SizedBox(height: 26),

          // Bubble 1 (Right): Greeting message with checkmarks
          FadeTransition(
            opacity: _fadeAnim,
            child: SlideTransition(
              position: _bubble1Slide,
              child: Align(
                alignment: Alignment.centerRight,
                child: _RightChatBubble(
                  color: _bubbleGreen,
                  text:
                      'Selamat datang kembali. Jaga kesehatan\nginjalmu bersama GIAT.✨✨',
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Bubble 2 (Left): "Masuk ke GIAT"
          FadeTransition(
            opacity: _fadeAnim,
            child: SlideTransition(
              position: _bubble2Slide,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _LeftChatBubble(
                  color: _bubbleDarkGreen,
                  text: 'Masuk ke GIAT',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // BOTTOM SECTION: GREEN FORM CARD
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildBottomCard({double minHeight = 0}) {
    final screenSize = MediaQuery.sizeOf(context);

    return ClipRRect(
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(50),
        topRight: Radius.circular(50),
      ),
      child: Container(
        constraints: BoxConstraints(minHeight: minHeight),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF22B062),
              Color(0xFF16964F),
              Color(0xFF09522C),
            ],
          ),
        ),
        child: Stack(
          children: [
            // Subtle topographic wave contours at the bottom of the card only
            Positioned.fill(
              child: CustomPaint(
                painter: GiatCardBottomWavePainter(
                  screenHeight: screenSize.height,
                ),
              ),
            ),

            // Form Content
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 28, 22, 34),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Label Email
                  Text(
                    'Email',
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Email Input
                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      color: const Color(0xFF1E293B),
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: _inputDecoration(hint: 'Masukkan email atau username'),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Email atau username tidak boleh kosong';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 16),

                  // Label Kata Sandi
                  Text(
                    'Kata Sandi',
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Kata Sandi Input
                  TextFormField(
                    controller: _passCtrl,
                    obscureText: _obscurePass,
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      color: const Color(0xFF1E293B),
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: _inputDecoration(
                      hint: 'Masukkan kata sandi',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePass
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: const Color(0xFF4B5563),
                          size: 22,
                        ),
                        splashRadius: 20,
                        onPressed: () {
                          setState(() => _obscurePass = !_obscurePass);
                        },
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) {
                        return 'Kata sandi tidak boleh kosong';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 10),

                  // Lupa kata sandi?
                  Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      onTap: _handleForgotPassword,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          'Lupa kata sandi?',
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Tombol Masuk
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _handleLogin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _buttonDarkGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: EdgeInsets.zero,
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Masuk',
                              style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0.2,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Divider "atau"
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Text(
                          'atau',
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w400,
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Container(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Tombol Masuk dengan Google
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: (_isLoading || _isGoogleLoading) ? null : _handleGoogleLogin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF1F2937),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: _isGoogleLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: _primaryDarkGreen,
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const _GoogleGLogo(size: 20),
                                const SizedBox(width: 10),
                                Text(
                                  'Masuk dengan Google',
                                  style: GoogleFonts.inter(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF1E293B),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Footer: Belum punya akun? Daftar sekarang
                  Center(
                    child: GestureDetector(
                      onTap: _handleRegister,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: RichText(
                          textAlign: TextAlign.center,
                          text: TextSpan(
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              color: Colors.white,
                            ),
                            children: [
                              const TextSpan(
                                text: 'Belum punya akun? ',
                                style: TextStyle(fontWeight: FontWeight.w400),
                              ),
                              TextSpan(
                                text: 'Daftar sekarang',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: _linkMintGreen,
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
            ),
          ),
        ],
      ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(
        fontSize: 14,
        color: const Color(0xFF9CA3AF),
        fontWeight: FontWeight.w400,
      ),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: _buttonDarkGreen,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Color(0xFFFCA5A5),
          width: 1.5,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Color(0xFFEF4444),
          width: 1.5,
        ),
      ),
      errorStyle: GoogleFonts.inter(
        fontSize: 11.5,
        color: const Color(0xFFFFE4E6),
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LOGO COMPONENT
// ─────────────────────────────────────────────────────────────────────────────
class _GiatLogoHeader extends StatelessWidget {
  const _GiatLogoHeader();

  @override
  Widget build(BuildContext context) {
    const brandGreen = Color(0xFF065A37);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'GIAT',
          style: GoogleFonts.outfit(
            fontSize: 38,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
            color: brandGreen,
            height: 1.0,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          width: 2.8,
          height: 32,
          decoration: BoxDecoration(
            color: brandGreen,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Ginjal',
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: brandGreen,
                height: 1.1,
              ),
            ),
            Text(
              'Sehat',
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: brandGreen,
                height: 1.1,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SPEECH BUBBLES
// ─────────────────────────────────────────────────────────────────────────────
class _RightChatBubble extends StatelessWidget {
  final Color color;
  final String text;

  const _RightChatBubble({
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RightBubbleShapePainter(color: color),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 275),
        padding: const EdgeInsets.only(
          left: 14,
          right: 18,
          top: 10,
          bottom: 10,
        ),
        child: Text(
          text,
          style: GoogleFonts.inter(
            fontSize: 13.2,
            fontWeight: FontWeight.w400,
            color: Colors.white,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}

class _LeftChatBubble extends StatelessWidget {
  final Color color;
  final String text;

  const _LeftChatBubble({
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _LeftBubbleShapePainter(color: color),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 220),
        padding: const EdgeInsets.only(
          left: 18,
          right: 16,
          top: 10,
          bottom: 10,
        ),
        child: Text(
          text,
          style: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// BUBBLE SHAPE PAINTERS
// ─────────────────────────────────────────────────────────────────────────────
class _RightBubbleShapePainter extends CustomPainter {
  final Color color;
  const _RightBubbleShapePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const radius = 14.0;
    const tailWidth = 8.0;

    final path = Path()
      ..moveTo(radius, 0)
      ..lineTo(size.width - radius, 0)
      ..arcToPoint(Offset(size.width, radius),
          radius: const Radius.circular(radius))
      ..lineTo(size.width, size.height - 10)
      ..lineTo(size.width + tailWidth, size.height)
      ..lineTo(size.width - 10, size.height)
      ..lineTo(radius, size.height)
      ..arcToPoint(Offset(0, size.height - radius),
          radius: const Radius.circular(radius))
      ..lineTo(0, radius)
      ..arcToPoint(const Offset(radius, 0),
          radius: const Radius.circular(radius))
      ..close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LeftBubbleShapePainter extends CustomPainter {
  final Color color;
  const _LeftBubbleShapePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const radius = 14.0;
    const tailWidth = 8.0;

    final path = Path()
      ..moveTo(radius, 0)
      ..lineTo(size.width - radius, 0)
      ..arcToPoint(Offset(size.width, radius),
          radius: const Radius.circular(radius))
      ..lineTo(size.width, size.height - radius)
      ..arcToPoint(Offset(size.width - radius, size.height),
          radius: const Radius.circular(radius))
      ..lineTo(10, size.height)
      ..lineTo(-tailWidth, size.height)
      ..lineTo(0, size.height - 10)
      ..lineTo(0, radius)
      ..arcToPoint(const Offset(radius, 0),
          radius: const Radius.circular(radius))
      ..close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// GOOGLE 4-COLOR ICON PAINTER
// ─────────────────────────────────────────────────────────────────────────────
class _GoogleGLogo extends StatelessWidget {
  final double size;
  const _GoogleGLogo({this.size = 20});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GoogleLogoPainter(),
      ),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double s = math.min(size.width, size.height);
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    final Rect rect = Rect.fromCircle(center: Offset(cx, cy), radius: s * 0.44);
    final double strokeW = s * 0.22;

    final paintBlue = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.butt;

    final paintGreen = Paint()
      ..color = const Color(0xFF34A853)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.butt;

    final paintYellow = Paint()
      ..color = const Color(0xFFFBBC05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.butt;

    final paintRed = Paint()
      ..color = const Color(0xFFEA4335)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.butt;

    // Google G arcs:
    // Red: Top (~200 deg to 345 deg)
    canvas.drawArc(rect, -math.pi * 0.85, math.pi * 0.75, false, paintRed);
    // Yellow: Left (~135 deg to 220 deg)
    canvas.drawArc(rect, -math.pi * 1.35, math.pi * 0.55, false, paintYellow);
    // Green: Bottom (~45 deg to 140 deg)
    canvas.drawArc(rect, math.pi * 0.15, math.pi * 0.70, false, paintGreen);
    // Blue: Right (~ -25 deg to 50 deg)
    canvas.drawArc(rect, -math.pi * 0.15, math.pi * 0.35, false, paintBlue);

    // Blue horizontal bar
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;

    final barRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - s * 0.04, cy - strokeW / 2, s * 0.48, strokeW),
      Radius.circular(strokeW * 0.2),
    );
    canvas.drawRRect(barRect, barPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
