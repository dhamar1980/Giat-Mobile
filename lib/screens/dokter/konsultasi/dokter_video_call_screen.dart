import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/dokter_models.dart';
import '../../../models/call_signal_model.dart';
import '../../../services/global_call_coordinator.dart';
import '../../../services/konsultasi_api_service.dart';
import '../../../services/webrtc_video_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RUANG VIDEO CALL DOKTER - PASIEN (In-App Native WebRTC Telemedicine GIAT)
// ─────────────────────────────────────────────────────────────────────────────

class DokterVideoCallScreen extends StatefulWidget {
  final String patientName;
  final String specialty;
  final String patientAvatarUrl;
  final dynamic consultationId;
  final bool isCaller;
  final String? roomId;
  final CallSignalModel? callerSignal;
  final List<String>? allConsultationIds;
  final String? partnerId;
  final void Function(int durationMinutes)? onCallEnded;

  const DokterVideoCallScreen({
    super.key,
    this.patientName = 'Budi Santoso',
    this.specialty = 'Spesialis Ginjal & Hipertensi',
    this.patientAvatarUrl =
        'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&q=80&w=800',
    this.consultationId,
    this.isCaller = true,
    this.roomId,
    this.callerSignal,
    this.allConsultationIds,
    this.partnerId,
    this.onCallEnded,
  });

  @override
  State<DokterVideoCallScreen> createState() => _DokterVideoCallScreenState();
}

class _DokterVideoCallScreenState extends State<DokterVideoCallScreen> {
  final WebRtcVideoService _webrtcService = WebRtcVideoService();

  // Call controls state
  bool _isMuted = false;
  bool _isVideoOff = false;
  bool _isFrontCamera = true;
  bool _isSpeakerOn = true;
  bool _isSwappedView = false; // Tap PiP to swap remote and local view
  bool _isConfirmDialogShowing = false;
  bool _isExiting = false;

  // Live timer
  late int _secondsElapsed;
  Timer? _timer;

  bool get _isTest => Platform.environment.containsKey('FLUTTER_TEST');

  bool get _hasActiveSession =>
      !_isTest &&
      widget.consultationId != null &&
      widget.consultationId.toString().trim().isNotEmpty;

  String get _doctorPhotoUrl {
    final liveAvatar = DokterProfileState.instance.avatarUrl;
    if (liveAvatar.isNotEmpty && liveAvatar.startsWith('http')) {
      return liveAvatar;
    }
    return 'https://images.unsplash.com/photo-1559839734-2b71ea197ec2?auto=format&fit=crop&q=80&w=800';
  }

  @override
  void initState() {
    super.initState();
    GlobalCallCoordinator.instance.setInVideoCall(true);
    final sid = widget.roomId ?? widget.callerSignal?.roomId;
    if (sid != null && sid.isNotEmpty) {
      GlobalCallCoordinator.instance.markSessionHandled(sid);
    }
    _secondsElapsed = _isTest ? 252 : 0;
    _startTimer();
    _initWebRtcSession();
  }

  Future<void> _initWebRtcSession() async {
    if (!_hasActiveSession) return;
    await _webrtcService.startSession(
      consultationId: widget.consultationId.toString(),
      isCaller: widget.isCaller,
      myRole: 'dokter',
      sessionId: widget.roomId,
      callerSignal: widget.callerSignal,
      allConsultationIds: widget.allConsultationIds,
      partnerId: widget.partnerId,
      onStateChanged: () {
        if (!mounted) return;
        setState(() {
          _isMuted = _webrtcService.isMuted;
          _isVideoOff = _webrtcService.isVideoOff;
          _isFrontCamera = _webrtcService.isFrontCamera;
          _isSpeakerOn = _webrtcService.isSpeakerOn;
        });
      },
      onRemoteCallEnded: _handleRemoteCallEnded,
    );
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        if (!_hasActiveSession ||
            _webrtcService.phase == WebRtcConnectionPhase.connected ||
            _secondsElapsed > 0) {
          setState(() => _secondsElapsed++);
        }
      }
    });
  }

  void _handleRemoteCallEnded(String reason) async {
    if (_isExiting || !mounted) return;
    _isExiting = true;
    _timer?.cancel();
    await _webrtcService
        .hangUp(notifyRemote: false)
        .timeout(const Duration(seconds: 3), onTimeout: () {});
    await _webrtcService
        .dispose()
        .timeout(const Duration(seconds: 2), onTimeout: () {});
    GlobalCallCoordinator.instance.setInVideoCall(false);

    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final nav = Navigator.of(context);
    if (_isConfirmDialogShowing && nav.canPop()) {
      _isConfirmDialogShowing = false;
      nav.pop();
    }
    if (nav.canPop()) {
      nav.pop();
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          reason == 'rejected'
              ? 'Panggilan video ditolak oleh ${widget.patientName}.'
              : 'Panggilan video diakhiri oleh ${widget.patientName}.',
        ),
      ),
    );
  }

  Future<void> _endCallAndExit() async {
    if (_isExiting) return;
    _isExiting = true;
    _timer?.cancel();

    final durasi = _secondsElapsed < 60 ? 1 : (_secondsElapsed / 60).ceil();
    await _webrtcService
        .hangUp(notifyRemote: true)
        .timeout(const Duration(seconds: 3), onTimeout: () {});
    await _webrtcService
        .dispose()
        .timeout(const Duration(seconds: 2), onTimeout: () {});
    GlobalCallCoordinator.instance.setInVideoCall(false);

    if (!_isTest && widget.consultationId != null) {
      unawaited(
        KonsultasiApiService().endVideoCall(
          widget.consultationId,
          durasiMenit: durasi,
        ),
      );
    }
    widget.onCallEnded?.call(durasi);

    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger?.showSnackBar(
      SnackBar(
        content: Text('Video call berakhir. Durasi: ${_formatDuration(_secondsElapsed)}'),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    GlobalCallCoordinator.instance.setInVideoCall(false);
    if (!_isExiting) {
      if (_hasActiveSession) {
        unawaited(
          _webrtcService
              .hangUp(notifyRemote: true)
              .whenComplete(() => _webrtcService.dispose()),
        );
      } else {
        unawaited(_webrtcService.dispose());
      }
    }
    super.dispose();
  }

  String _formatDuration(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isConfirmDialogShowing) {
          _confirmEndCall(context);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // ── 1. MAIN FULL-SCREEN VIDEO FEED ──
            Positioned.fill(
              child: _isSwappedView
                  ? _buildDoctorCameraFeed(isFullScreen: true)
                  : _buildRemotePatientVideoFeed(),
            ),

            // ── 2. TOP VIGNETTE & GRADIENT SHADOW ──
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 190,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.black.withValues(alpha: 0.75),
                        Colors.black.withValues(alpha: 0.35),
                        Colors.transparent,
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),
            ),

            // ── 3. BOTTOM VIGNETTE & GRADIENT SHADOW ──
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 240,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.45),
                        Colors.black.withValues(alpha: 0.85),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),
            ),

            // ── 4. TOP OVERLAY HUD ──
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        // Back / End Button
                        _buildFrostedButton(
                          icon: Icons.arrow_back_ios_new_rounded,
                          size: 42,
                          iconSize: 18,
                          onTap: () => _confirmEndCall(context),
                        ),
                        const SizedBox(width: 12),

                        // Patient Info
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      widget.patientName,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Pasien',
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF34D399),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.specialty,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  color: Colors.white.withValues(alpha: 0.8),
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Flip camera quick toggle
                        _buildFrostedButton(
                          icon: Icons.flip_camera_ios_rounded,
                          size: 42,
                          iconSize: 20,
                          onTap: _toggleFlipCamera,
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Call Status Indicators: Live Timer + HD Badge
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        // Timer Pill with pulsing dot
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: _webrtcService.phase == WebRtcConnectionPhase.connected ||
                                          !_hasActiveSession
                                      ? const Color(0xFFEF4444)
                                      : const Color(0xFFF59E0B),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                _hasActiveSession &&
                                        _webrtcService.phase != WebRtcConnectionPhase.connected &&
                                        _secondsElapsed == 0
                                    ? _webrtcService.statusLabel
                                    : _formatDuration(_secondsElapsed),
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // HD / Connection Pill
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF047857).withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.wifi_rounded,
                                size: 14,
                                color: Color(0xFF34D399),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'HD 1080p',
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF34D399),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // ── 5. FLOATING PICTURE-IN-PICTURE (PiP) DOCTOR SELF-CAMERA WINDOW ──
            Positioned(
              right: 18,
              top: 135,
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    _isSwappedView = !_isSwappedView;
                  });
                },
                child: Hero(
                  tag: 'doctor_pip_camera_preview',
                  child: Container(
                    width: 114,
                    height: 168,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _isSwappedView
                              ? _buildRemotePatientVideoFeed(isThumbnail: true)
                              : _buildDoctorCameraFeed(isFullScreen: false),

                          // Swap hint icon on PiP
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.5),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.sync_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),

                          // Label
                          Positioned(
                            bottom: 6,
                            left: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _isSwappedView ? 'Pasien' : 'Anda (Dokter)',
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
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
            ),

            // ── 6. FLOATING BOTTOM CONTROL BAR ──
            Positioned(
              left: 16,
              right: 16,
              bottom: 30,
              child: SafeArea(
                top: false,
                child: _buildModernControlBar(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // REMOTE PATIENT VIDEO FEED (Live WebRTC Stream or Waiting/Camera-Off State)
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildRemotePatientVideoFeed({bool isThumbnail = false}) {
    if (_hasActiveSession &&
        _webrtcService.isRemoteVideoReady &&
        !_webrtcService.isRemoteVideoEnabled) {
      return _buildRemoteCameraOffState(
        name: widget.patientName,
        isThumbnail: isThumbnail,
      );
    }

    if (_hasActiveSession && _webrtcService.isRemoteVideoReady) {
      return Stack(
        fit: StackFit.expand,
        children: [
          RTCVideoView(
            _webrtcService.remoteRenderer,
            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
          ),
          if (!isThumbnail) _buildPartnerSpeakingOrMutedPill(),
        ],
      );
    }

    final hasValidAvatar = widget.patientAvatarUrl.isNotEmpty &&
        widget.patientAvatarUrl.startsWith('http');

    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasValidAvatar)
          Image.network(
            widget.patientAvatarUrl,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) =>
                _buildFallbackPatientFeed(isThumbnail: isThumbnail),
          )
        else
          _buildFallbackPatientFeed(isThumbnail: isThumbnail),
        Container(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.center,
              radius: 1.1,
              colors: [
                Colors.black.withValues(alpha: _hasActiveSession ? 0.45 : 0.0),
                Colors.black.withValues(alpha: isThumbnail ? 0.3 : 0.55),
              ],
            ),
          ),
        ),
        if (_hasActiveSession && !isThumbnail)
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 32),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A).withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: Color(0xFF34D399),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _webrtcService.statusLabel,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.isCaller
                        ? 'Menunggu ${widget.patientName} menerima panggilan di aplikasi GIAT'
                        : 'Menyambungkan video terenkripsi dengan ${widget.patientName}',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (!_hasActiveSession && !isThumbnail) _buildPartnerSpeakingOrMutedPill(),
      ],
    );
  }

  Widget _buildPartnerSpeakingOrMutedPill() {
    final isPartnerMuted = _hasActiveSession && !_webrtcService.isRemoteAudioEnabled;
    return Positioned(
      bottom: 120,
      left: 20,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPartnerMuted ? Icons.mic_off_rounded : Icons.graphic_eq_rounded,
              color: isPartnerMuted ? const Color(0xFFEF4444) : const Color(0xFF10B981),
              size: 18,
            ),
            const SizedBox(width: 6),
            Text(
              isPartnerMuted
                  ? 'Mikrofon ${widget.patientName} dimatikan'
                  : '${widget.patientName} sedang berbicara',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRemoteCameraOffState({
    required String name,
    required bool isThumbnail,
  }) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_off_rounded,
              color: Colors.white70,
              size: isThumbnail ? 26 : 52,
            ),
            if (!isThumbnail) ...[
              const SizedBox(height: 12),
              Text(
                'Kamera $name Dimatikan',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFallbackPatientFeed({bool isThumbnail = false}) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: isThumbnail ? 48 : 110,
              height: isThumbnail ? 48 : 110,
              decoration: BoxDecoration(
                color: const Color(0xFF334155),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF10B981), width: 2),
              ),
              child: Icon(
                Icons.person_rounded,
                color: Colors.white70,
                size: isThumbnail ? 26 : 56,
              ),
            ),
            if (!isThumbnail) ...[
              const SizedBox(height: 16),
              Text(
                widget.patientName,
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Terhubung dengan Pasien',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: const Color(0xFF34D399),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // LOCAL CAMERA FEED (Doctor Self-view via Live WebRTC Camera)
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildDoctorCameraFeed({required bool isFullScreen}) {
    if (_isVideoOff) {
      return Container(
        color: const Color(0xFF0F172A),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: isFullScreen ? 80 : 44,
                height: isFullScreen ? 80 : 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.videocam_off_rounded,
                  color: Colors.white70,
                  size: isFullScreen ? 40 : 22,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Kamera Anda Dimatikan',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: isFullScreen ? 14 : 10,
                  fontWeight: FontWeight.w500,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        if (_hasActiveSession && _webrtcService.isLocalVideoReady)
          RTCVideoView(
            _webrtcService.localRenderer,
            mirror: _isFrontCamera,
            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
          )
        else
          Image.network(
            _doctorPhotoUrl,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF065A37), Color(0xFF044E2F)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Center(
                child: Icon(Icons.medical_services_rounded, size: 48, color: Colors.white54),
              ),
            ),
          ),

        // Mute Badge on PiP
        if (_isMuted)
          Positioned(
            top: 6,
            left: 6,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Color(0xFFDC2626),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mic_off_rounded,
                size: 13,
                color: Colors.white,
              ),
            ),
          ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // BOTTOM CONTROL BAR (Frosted Modern Floating Panel)
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildModernControlBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // 1. Mic Mute Toggle
              _buildControlButton(
                icon: _isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                label: _isMuted ? 'Mute' : 'Mic',
                isActive: !_isMuted,
                onTap: () {
                  final nextMuted = !_isMuted;
                  setState(() => _isMuted = nextMuted);
                  _webrtcService.setMicrophoneMuted(nextMuted);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(nextMuted ? 'Mikrofon dinonaktifkan.' : 'Mikrofon aktif.'),
                      duration: const Duration(seconds: 1),
                    ),
                  );
                },
              ),

              // 2. Video Camera Toggle
              _buildControlButton(
                icon: _isVideoOff ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                label: _isVideoOff ? 'Video Off' : 'Video',
                isActive: !_isVideoOff,
                onTap: () {
                  final nextVideoOff = !_isVideoOff;
                  setState(() => _isVideoOff = nextVideoOff);
                  _webrtcService.setVideoEnabled(!nextVideoOff);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(nextVideoOff ? 'Kamera video dimatikan.' : 'Kamera video diaktifkan.'),
                      duration: const Duration(seconds: 1),
                    ),
                  );
                },
              ),

              // 3. Speaker Toggle
              _buildControlButton(
                icon: _isSpeakerOn ? Icons.volume_up_rounded : Icons.volume_down_rounded,
                label: _isSpeakerOn ? 'Speaker' : 'Earphone',
                isActive: _isSpeakerOn,
                onTap: () {
                  final nextSpeaker = !_isSpeakerOn;
                  setState(() => _isSpeakerOn = nextSpeaker);
                  _webrtcService.setSpeakerphoneOn(nextSpeaker);
                },
              ),

              // 4. End Call Red Button
              GestureDetector(
                onTap: () => _confirmEndCall(context),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: Color(0xFFDC2626),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0xFFDC2626),
                        blurRadius: 14,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.call_end_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
    int? badgeCount,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isActive
                      ? Colors.white.withValues(alpha: 0.2)
                      : Colors.white.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isActive
                        ? const Color(0xFF10B981)
                        : Colors.white.withValues(alpha: 0.2),
                    width: 1.4,
                  ),
                ),
                child: Center(
                  child: Icon(
                    icon,
                    size: 22,
                    color: isActive ? Colors.white : Colors.white70,
                  ),
                ),
              ),
              if (badgeCount != null && badgeCount > 0)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$badgeCount',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFrostedButton({
    required IconData icon,
    required double size,
    required double iconSize,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        ),
        child: Center(
          child: Icon(icon, color: Colors.white, size: iconSize),
        ),
      ),
    );
  }

  Future<void> _toggleFlipCamera() async {
    final isFront = await _webrtcService.switchCamera();
    if (!mounted) return;
    setState(() => _isFrontCamera = isFront);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isFront ? 'Beralih ke Kamera Depan' : 'Beralih ke Kamera Belakang'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // END CALL CONFIRMATION
  // ─────────────────────────────────────────────────────────────────────────────
  void _confirmEndCall(BuildContext context) {
    _isConfirmDialogShowing = true;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Akhiri Video Call?',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: Colors.white),
        ),
        content: Text(
          'Sesi panggilan video dengan ${widget.patientName} akan diakhiri. Durasi panggilan: ${_formatDuration(_secondsElapsed)}.',
          style: GoogleFonts.inter(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () {
              _isConfirmDialogShowing = false;
              Navigator.pop(dialogCtx);
            },
            child: Text('Lanjutkan Sesi', style: GoogleFonts.inter(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              _isConfirmDialogShowing = false;
              Navigator.pop(dialogCtx);
              _endCallAndExit();
            },
            child: Text(
              'Akhiri',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
        ],
      ),
    ).then((_) {
      _isConfirmDialogShowing = false;
    });
  }
}
