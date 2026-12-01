import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/call_signal_model.dart';
import 'firebase_realtime_service.dart';

enum WebRtcConnectionPhase {
  idle,
  initializing,
  ringing,
  connecting,
  connected,
  reconnecting,
  ended,
  failed,
}

/// Layanan Video Call In-App Murni berbasis WebRTC + Firebase Realtime Database
/// Tanpa Jitsi, tanpa WebView, dan tanpa redirect ke browser eksternal.
class WebRtcVideoService {
  final FirebaseRealtimeService _firebaseService;

  WebRtcVideoService({FirebaseRealtimeService? firebaseService})
      : _firebaseService = firebaseService ?? FirebaseRealtimeService();

  bool get _isTestEnv => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  StreamSubscription? _offerSub;
  StreamSubscription? _answerSub;
  StreamSubscription? _remoteCandSub;
  StreamSubscription? _callSignalSub;
  StreamSubscription? _peerMediaSub;

  final List<RTCIceCandidate> _pendingRemoteCandidates = [];

  static Future<void> _mediaLifecycleLock = Future<void>.value();

  static Future<T> _withLifecycleLock<T>(Future<T> Function() fn) {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return fn();
    }
    final prev = _mediaLifecycleLock;
    final completer = Completer<void>();
    _mediaLifecycleLock = completer.future;
    return prev
        .catchError((_) {})
        .timeout(const Duration(seconds: 4), onTimeout: () {})
        .then((_) async {
      try {
        return await fn();
      } finally {
        if (!completer.isCompleted) {
          completer.complete();
        }
      }
    });
  }

  Future<void>? _callerPrepFuture;
  Future<void>? _closeFuture;
  int _sessionStartedAtMs = 0;

  bool _renderersInitialized = false;
  bool _remoteDescriptionSet = false;
  bool _hasRemoteVideoTrack = false;
  bool _isFrontCamera = true;
  bool _isMuted = false;
  bool _isVideoOff = false;
  bool _isSpeakerOn = true;
  bool _isRemoteVideoEnabled = true;
  bool _isRemoteAudioEnabled = true;
  bool _localHangupTriggered = false;
  bool _disposed = false;

  String _consultationId = '';
  String _sessionId = '';
  String _myRole = 'pasien';
  String? _partnerId;
  List<String>? _allConsultationIds;
  String? _lastRemoteOfferSdp;
  String? _lastRemoteAnswerSdp;
  bool _isCaller = true;
  int _currentWebCameraIndex = 0;

  WebRtcConnectionPhase _phase = WebRtcConnectionPhase.idle;
  String? _errorMessage;

  VoidCallback? onStateChanged;
  void Function(String reason)? onRemoteCallEnded;

  // Getters for UI
  bool get isRenderersInitialized => _renderersInitialized;
  bool get isLocalVideoReady => _renderersInitialized && _localStream != null && _localStream!.getVideoTracks().isNotEmpty;
  bool get isRemoteVideoReady =>
      _renderersInitialized && _remoteStream != null && _hasRemoteVideoTrack;
  bool get isFrontCamera => _isFrontCamera;
  bool get isMuted => _isMuted;
  bool get isVideoOff => _isVideoOff;
  bool get isSpeakerOn => _isSpeakerOn;
  bool get isRemoteVideoEnabled => _isRemoteVideoEnabled;
  bool get isRemoteAudioEnabled => _isRemoteAudioEnabled;
  WebRtcConnectionPhase get phase => _phase;
  String? get errorMessage => _errorMessage;

  String get statusLabel {
    switch (_phase) {
      case WebRtcConnectionPhase.initializing:
        return 'Menyiapkan Kamera...';
      case WebRtcConnectionPhase.ringing:
        return 'Memanggil...';
      case WebRtcConnectionPhase.connecting:
        return 'Menghubungkan...';
      case WebRtcConnectionPhase.connected:
        return 'Terhubung • Live';
      case WebRtcConnectionPhase.reconnecting:
        return 'Menyambung Ulang...';
      case WebRtcConnectionPhase.failed:
        return 'Gagal Terhubung';
      case WebRtcConnectionPhase.ended:
        return 'Panggilan Selesai';
      case WebRtcConnectionPhase.idle:
        return 'HD 1080p';
    }
  }

  static const Map<String, dynamic> _rtcConfiguration = {
    'iceServers': [
      {
        'urls': [
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
          'stun:stun2.l.google.com:19302',
          'stun:stun.cloudflare.com:3478',
          'stun:relay.metered.ca:80',
        ],
      },
      {
        'urls': 'turn:global.relay.metered.ca:80',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:global.relay.metered.ca:80?transport=tcp',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:global.relay.metered.ca:443',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:global.relay.metered.ca:443?transport=tcp',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
    ],
    'sdpSemantics': 'unified-plan',
    'iceCandidatePoolSize': 4,
  };

  /// Meminta izin kamera & mikrofon pada perangkat mobile
  Future<bool> requestPermissions() async {
    if (_isTestEnv || kIsWeb) return true;
    if (!Platform.isAndroid && !Platform.isIOS) return true;

    try {
      final statuses = await [
        Permission.camera,
        Permission.microphone,
      ].request();
      final camGranted = statuses[Permission.camera]?.isGranted ?? false;
      final micGranted = statuses[Permission.microphone]?.isGranted ?? false;
      return camGranted || micGranted;
    } catch (e) {
      debugPrint('⚠️ WebRTC permission request notice: $e');
      return true;
    }
  }

  /// Memulai sesi panggilan video WebRTC In-App
  Future<void> startSession({
    required String consultationId,
    required bool isCaller,
    required String myRole, // 'pasien' | 'dokter'
    String? sessionId,
    CallSignalModel? callerSignal,
    List<String>? allConsultationIds,
    String? partnerId,
    VoidCallback? onStateChanged,
    void Function(String reason)? onRemoteCallEnded,
  }) async {
    this.onStateChanged = onStateChanged;
    this.onRemoteCallEnded = onRemoteCallEnded;

    _consultationId = consultationId.trim();
    _isCaller = isCaller;
    _myRole = myRole.toLowerCase().trim();
    _allConsultationIds = allConsultationIds;
    _partnerId = partnerId;
    _sessionStartedAtMs = DateTime.now().millisecondsSinceEpoch;
    _sessionId = (sessionId != null && sessionId.trim().isNotEmpty)
        ? sessionId.trim()
        : (callerSignal != null && callerSignal.roomId.trim().isNotEmpty)
            ? callerSignal.roomId.trim()
            : 'giat-webrtc-$_consultationId-${DateTime.now().millisecondsSinceEpoch}';

    if (_isTestEnv || _consultationId.isEmpty) {
      return;
    }

    _phase = WebRtcConnectionPhase.initializing;
    _notify();

    try {
      // Jalankan persiapan sinyal caller (hapus room negosiasi lama + kirim status 'ringing')
      // paralel dengan inisialisasi kamera/audio agar UI terbuka tanpa delay.
      if (_isCaller && callerSignal != null) {
        _callerPrepFuture = () async {
          await _firebaseService.clearWebRtcRoom(
            _consultationId,
            allConsultationIds: _allConsultationIds,
            partnerId: _partnerId,
            myRole: _myRole,
          );
          if (_disposed || _localHangupTriggered) return;
          await _firebaseService.updateCallSignal(
            _consultationId,
            callerSignal,
            allConsultationIds: _allConsultationIds,
            partnerId: _partnerId,
          );
        }();
      } else {
        _callerPrepFuture = null;
      }

      // Pastikan hardware kamera & audio dari sesi sebelumnya sudah benar-benar dilepas
      await _withLifecycleLock(() async {
        if (_disposed || _localHangupTriggered) return;
        await localRenderer.initialize();
        await remoteRenderer.initialize();
        _renderersInitialized = true;
        _notify();

        await requestPermissions();
        await _configurePlatformAudio();
        await _openLocalMedia();
        await setSpeakerphoneOn(true);
      });

      if (_callerPrepFuture != null) {
        await _callerPrepFuture;
      }
      if (_disposed || _localHangupTriggered) return;

      // Sinkronkan status media awal ke lawan bicara
      final hasVideo = _localStream != null && _localStream!.getVideoTracks().isNotEmpty;
      _isVideoOff = !hasVideo;
      unawaited(
        _firebaseService.updatePeerMediaState(
          _consultationId,
          role: _myRole,
          audioEnabled: !_isMuted,
          videoEnabled: !_isVideoOff,
          allConsultationIds: _allConsultationIds,
          partnerId: _partnerId,
        ),
      );

      // Dengarkan status media lawan bicara & sinyal hangup/reject
      _setupAuxiliaryListeners();

      // Buat RTCPeerConnection
      await _createAndConfigurePeerConnection();

      if (_disposed || _localHangupTriggered) return;

      if (_isCaller) {
        _phase = WebRtcConnectionPhase.ringing;
        _notify();
        await _runCallerFlow();
      } else {
        _phase = WebRtcConnectionPhase.connecting;
        _notify();
        await _runCalleeFlow();
      }
    } catch (e) {
      debugPrint('⚠️ WebRtcVideoService startSession error: $e');
      _errorMessage = e.toString();
      _phase = WebRtcConnectionPhase.failed;
      _notify();
    }
  }

  Future<void> _configurePlatformAudio() async {
    if (_isTestEnv || kIsWeb) return;
    try {
      if (Platform.isAndroid) {
        await Helper.setAndroidAudioConfiguration(
          AndroidAudioConfiguration.communication,
        );
      } else if (Platform.isIOS) {
        await Helper.setAppleAudioIOMode(
          AppleAudioIOMode.localAndRemote,
          preferSpeakerOutput: true,
        );
      }
    } catch (e) {
      debugPrint('⚠️ _configurePlatformAudio notice: $e');
    }
  }

  Future<void> _openLocalMedia() async {
    final primaryConstraints = <String, dynamic>{
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': {
        'facingMode': 'user',
        'width': {'ideal': 1280, 'min': 640},
        'height': {'ideal': 720, 'min': 480},
        'frameRate': {'ideal': 30, 'max': 30},
      },
    };

    try {
      _localStream = await Helper.openCamera(primaryConstraints);
    } catch (e) {
      debugPrint('⚠️ HD camera open fallback: $e');
      try {
        _localStream = await Helper.openCamera({
          'audio': true,
          'video': {'facingMode': 'user'},
        });
      } catch (e2) {
        debugPrint('⚠️ Audio-only fallback (camera unavailable): $e2');
        try {
          _localStream = await Helper.openCamera({
            'audio': true,
            'video': false,
          });
        } catch (e3) {
          debugPrint('⚠️ No local media device available: $e3');
          _localStream = null;
        }
      }
    }

    if (_localStream != null && !_disposed) {
      localRenderer.srcObject = _localStream;
      _notify();
    }
  }

  Future<void> _createAndConfigurePeerConnection() async {
    final pc = await createPeerConnection(_rtcConfiguration);
    _peerConnection = pc;

    if (_localStream != null) {
      for (final track in _localStream!.getTracks()) {
        await pc.addTrack(track, _localStream!);
      }
    } else {
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
    }

    // Kirim ICE candidate lokal ke Supabase PG & Firebase RTDB
    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (_disposed || candidate.candidate == null || candidate.candidate!.isEmpty) {
        return;
      }
      _firebaseService.addWebRtcCandidate(
        _consultationId,
        isCaller: _isCaller,
        allConsultationIds: _allConsultationIds,
        partnerId: _partnerId,
        myRole: _myRole,
        candidateData: {
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
          'session_id': _sessionId,
          'sender_role': _myRole,
        },
      );
    };

    // Terima track audio/video dari lawan bicara (Unified Plan)
    pc.onTrack = (RTCTrackEvent event) async {
      if (_disposed) return;
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
        remoteRenderer.srcObject = _remoteStream;
      } else {
        _remoteStream ??= await createLocalMediaStream('remote_$_sessionId');
        await _remoteStream!.addTrack(event.track);
        remoteRenderer.srcObject = _remoteStream;
      }
      if (event.track.kind == 'video') {
        _hasRemoteVideoTrack = true;
      }
      _phase = WebRtcConnectionPhase.connected;
      _notify();
    };

    // Fallback untuk implementasi stream lama
    pc.onAddStream = (MediaStream stream) {
      if (_disposed) return;
      _remoteStream = stream;
      remoteRenderer.srcObject = stream;
      if (stream.getVideoTracks().isNotEmpty) {
        _hasRemoteVideoTrack = true;
      }
      _phase = WebRtcConnectionPhase.connected;
      _notify();
    };

    pc.onConnectionState = (RTCPeerConnectionState state) {
      if (_disposed) return;
      debugPrint('📹 WebRTC PeerConnection state: $state');
      switch (state) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnecting:
          if (_phase != WebRtcConnectionPhase.connected) {
            _phase = WebRtcConnectionPhase.connecting;
            _notify();
          }
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          _phase = WebRtcConnectionPhase.connected;
          _notify();
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          _phase = WebRtcConnectionPhase.reconnecting;
          _notify();
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          _phase = WebRtcConnectionPhase.reconnecting;
          _notify();
          _attemptIceRestart();
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
          _phase = WebRtcConnectionPhase.ended;
          _notify();
          break;
        default:
          break;
      }
    };
  }

  Future<void> _runCallerFlow() async {
    final pc = _peerConnection;
    if (pc == null || _disposed) return;

    // 1. Pasang listener ICE candidate dari Callee sejak awal (antrikan jika SDP Answer belum tiba)
    _remoteCandSub?.cancel();
    _remoteCandSub = _firebaseService
        .listenWebRtcCandidates(
          _consultationId,
          listenCallerCandidates: false,
          allConsultationIds: _allConsultationIds,
          partnerId: _partnerId,
          myRole: _myRole,
          sessionId: _sessionId,
        )
        .listen(_handleIncomingRemoteCandidate);

    // 2. Buat & publikasikan SDP Offer
    final offer = await pc.createOffer({
      'offerToReceiveAudio': 1,
      'offerToReceiveVideo': 1,
    });
    await pc.setLocalDescription(offer);

    await _firebaseService.publishWebRtcOffer(
      _consultationId,
      {
        'sdp': offer.sdp,
        'type': offer.type ?? 'offer',
        'session_id': _sessionId,
        'sender_role': _myRole,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      },
      allConsultationIds: _allConsultationIds,
      partnerId: _partnerId,
      myRole: _myRole,
    );

    // 3. Dengarkan SDP Answer dari Callee
    _answerSub?.cancel();
    _answerSub = _firebaseService
        .listenWebRtcAnswer(
          _consultationId,
          allConsultationIds: _allConsultationIds,
          partnerId: _partnerId,
          myRole: _myRole,
        )
        .listen((data) async {
      if (_disposed || _peerConnection == null) return;
      final incomingSession = (data['session_id'] ?? '').toString();
      if (_sessionId.isNotEmpty &&
          incomingSession.isNotEmpty &&
          incomingSession != _sessionId) {
        return;
      }

      final sdp = (data['sdp'] ?? '').toString();
      final type = (data['type'] ?? 'answer').toString();
      if (sdp.isEmpty || sdp == _lastRemoteAnswerSdp) return;

      try {
        if (!_remoteDescriptionSet ||
            _peerConnection!.signalingState == RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
          _lastRemoteAnswerSdp = sdp;
          _phase = WebRtcConnectionPhase.connecting;
          _notify();
          await _peerConnection!.setRemoteDescription(RTCSessionDescription(sdp, type));
          _remoteDescriptionSet = true;
          await _flushPendingCandidates();
        }
      } catch (e) {
        debugPrint('⚠️ Caller setRemoteDescription notice: $e');
      }
    });
  }

  Future<void> _runCalleeFlow() async {
    final pc = _peerConnection;
    if (pc == null || _disposed) return;

    // 1. Pasang listener ICE candidate dari Caller sejak awal
    _remoteCandSub?.cancel();
    _remoteCandSub = _firebaseService
        .listenWebRtcCandidates(
          _consultationId,
          listenCallerCandidates: true,
          allConsultationIds: _allConsultationIds,
          partnerId: _partnerId,
          myRole: _myRole,
          sessionId: _sessionId,
        )
        .listen(_handleIncomingRemoteCandidate);

    // 2. Dengarkan SDP Offer dari Caller lalu balas dengan SDP Answer
    _offerSub?.cancel();
    _offerSub = _firebaseService
        .listenWebRtcOffer(
          _consultationId,
          allConsultationIds: _allConsultationIds,
          partnerId: _partnerId,
          myRole: _myRole,
        )
        .listen((data) async {
      if (_disposed || _peerConnection == null) return;
      final incomingSession = (data['session_id'] ?? '').toString();
      if (_sessionId.isNotEmpty &&
          incomingSession.isNotEmpty &&
          incomingSession != _sessionId &&
          _remoteDescriptionSet) {
        return;
      }
      if (incomingSession.isNotEmpty && !_remoteDescriptionSet) {
        _sessionId = incomingSession;
      }

      final sdp = (data['sdp'] ?? '').toString();
      final type = (data['type'] ?? 'offer').toString();
      if (sdp.isEmpty || sdp == _lastRemoteOfferSdp) return;

      try {
        if (!_remoteDescriptionSet ||
            _peerConnection!.signalingState == RTCSignalingState.RTCSignalingStateStable) {
          _lastRemoteOfferSdp = sdp;
          await _peerConnection!.setRemoteDescription(RTCSessionDescription(sdp, type));
          _remoteDescriptionSet = true;

          final answer = await _peerConnection!.createAnswer({
            'offerToReceiveAudio': 1,
            'offerToReceiveVideo': 1,
          });
          await _peerConnection!.setLocalDescription(answer);

          await _firebaseService.publishWebRtcAnswer(
            _consultationId,
            {
              'sdp': answer.sdp,
              'type': answer.type ?? 'answer',
              'session_id': _sessionId,
              'sender_role': _myRole,
              'timestamp': DateTime.now().millisecondsSinceEpoch,
            },
            allConsultationIds: _allConsultationIds,
            partnerId: _partnerId,
            myRole: _myRole,
          );

          await _flushPendingCandidates();
        }
      } catch (e) {
        debugPrint('⚠️ Callee answer negotiation notice: $e');
      }
    });
  }

  void _handleIncomingRemoteCandidate(Map<String, dynamic> data) {
    if (_disposed || _peerConnection == null) return;
    final incomingSession = (data['session_id'] ?? '').toString();
    if (_sessionId.isNotEmpty &&
        incomingSession.isNotEmpty &&
        incomingSession != _sessionId) {
      return;
    }

    final candStr = (data['candidate'] ?? '').toString();
    if (candStr.isEmpty) return;
    final sdpMid = data['sdpMid']?.toString();
    final rawIdx = data['sdpMLineIndex'];
    final int? sdpMLineIndex = rawIdx is int
        ? rawIdx
        : int.tryParse(rawIdx?.toString() ?? '');

    final iceCandidate = RTCIceCandidate(candStr, sdpMid, sdpMLineIndex);
    if (_remoteDescriptionSet) {
      _peerConnection!.addCandidate(iceCandidate).catchError((e) {
        debugPrint('⚠️ addCandidate notice: $e');
      });
    } else {
      _pendingRemoteCandidates.add(iceCandidate);
    }
  }

  Future<void> _flushPendingCandidates() async {
    if (_peerConnection == null || _pendingRemoteCandidates.isEmpty) return;
    final queued = List<RTCIceCandidate>.from(_pendingRemoteCandidates);
    _pendingRemoteCandidates.clear();
    for (final cand in queued) {
      if (_disposed || _peerConnection == null) break;
      try {
        await _peerConnection!.addCandidate(cand);
      } catch (e) {
        debugPrint('⚠️ flush candidate notice: $e');
      }
    }
  }

  Future<void> _attemptIceRestart() async {
    if (!_isCaller || _disposed || _peerConnection == null) return;
    try {
      final offer = await _peerConnection!.createOffer({
        'iceRestart': true,
        'offerToReceiveAudio': 1,
        'offerToReceiveVideo': 1,
      });
      await _peerConnection!.setLocalDescription(offer);
      await _firebaseService.publishWebRtcOffer(
        _consultationId,
        {
          'sdp': offer.sdp,
          'type': offer.type ?? 'offer',
          'session_id': _sessionId,
          'sender_role': _myRole,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        },
        allConsultationIds: _allConsultationIds,
        partnerId: _partnerId,
        myRole: _myRole,
      );
    } catch (e) {
      debugPrint('⚠️ ICE restart notice: $e');
    }
  }

  void _setupAuxiliaryListeners() {
    final partnerRole = _myRole == 'dokter' ? 'pasien' : 'dokter';

    _peerMediaSub?.cancel();
    _peerMediaSub = _firebaseService
        .listenPeerMediaState(
          _consultationId,
          partnerRole: partnerRole,
          allConsultationIds: _allConsultationIds,
          partnerId: _partnerId,
          myRole: _myRole,
        )
        .listen((state) {
      if (_disposed) return;
      _isRemoteAudioEnabled = state['audio_enabled'] != false;
      _isRemoteVideoEnabled = state['video_enabled'] != false;
      _notify();
    });

    _callSignalSub?.cancel();
    _callSignalSub = _firebaseService
        .listenCallSignaling(
          _consultationId,
          allConsultationIds: _allConsultationIds,
          partnerId: _partnerId,
          myRole: _myRole,
        )
        .listen((signal) {
      if (_disposed || signal == null || _localHangupTriggered) return;
      final st = signal.status.toLowerCase();
      if (st == 'accepted' && _phase == WebRtcConnectionPhase.ringing) {
        _phase = WebRtcConnectionPhase.connecting;
        _notify();
      } else if (st == 'rejected' || st == 'ended') {
        if (signal.roomId.isNotEmpty &&
            _sessionId.isNotEmpty &&
            signal.roomId != _sessionId) {
          return;
        }
        final sigTs = signal.timestamp ?? 0;
        if (signal.roomId.isEmpty &&
            sigTs > 0 &&
            sigTs < _sessionStartedAtMs - 3000) {
          return;
        }
        _phase = WebRtcConnectionPhase.ended;
        _notify();
        if (onRemoteCallEnded != null) {
          onRemoteCallEnded!(st);
        }
      }
    });
  }

  // =========================================================================
  // HARDWARE CONTROLS (Mic, Video, Flip Camera, Speaker, Hang Up)
  // =========================================================================

  Future<void> setMicrophoneMuted(bool muted) async {
    _isMuted = muted;
    if (_localStream != null) {
      for (final track in _localStream!.getAudioTracks()) {
        track.enabled = !muted;
        if (!_isTestEnv && !kIsWeb) {
          try {
            await Helper.setMicrophoneMute(muted, track);
          } catch (_) {}
        }
      }
    }
    if (!_isTestEnv && _consultationId.isNotEmpty) {
      unawaited(
        _firebaseService.updatePeerMediaState(
          _consultationId,
          role: _myRole,
          audioEnabled: !_isMuted,
          videoEnabled: !_isVideoOff,
          allConsultationIds: _allConsultationIds,
          partnerId: _partnerId,
        ),
      );
    }
    _notify();
  }

  Future<void> setVideoEnabled(bool enabled) async {
    _isVideoOff = !enabled;
    if (_localStream != null) {
      for (final track in _localStream!.getVideoTracks()) {
        track.enabled = enabled;
      }
    }
    if (!_isTestEnv && _consultationId.isNotEmpty) {
      unawaited(
        _firebaseService.updatePeerMediaState(
          _consultationId,
          role: _myRole,
          audioEnabled: !_isMuted,
          videoEnabled: !_isVideoOff,
          allConsultationIds: _allConsultationIds,
          partnerId: _partnerId,
        ),
      );
    }
    _notify();
  }

  Future<bool> switchCamera() async {
    _isFrontCamera = !_isFrontCamera;
    if (_isTestEnv || _localStream == null) {
      _notify();
      return _isFrontCamera;
    }

    final videoTracks = _localStream!.getVideoTracks();
    if (videoTracks.isEmpty) {
      _notify();
      return _isFrontCamera;
    }

    try {
      if (kIsWeb) {
        final cams = await Helper.cameras;
        if (cams.length > 1) {
          _currentWebCameraIndex = (_currentWebCameraIndex + 1) % cams.length;
          final targetId = cams[_currentWebCameraIndex].deviceId;
          await Helper.switchCamera(videoTracks.first, targetId, _localStream);
          final updatedTrack = _localStream!.getVideoTracks().firstOrNull;
          if (updatedTrack != null && _peerConnection != null) {
            final senders = await _peerConnection!.getSenders();
            for (final sender in senders) {
              if (sender.track?.kind == 'video') {
                await sender.replaceTrack(updatedTrack);
              }
            }
          }
        }
      } else {
        await Helper.switchCamera(videoTracks.first);
      }
    } catch (e) {
      debugPrint('⚠️ switchCamera notice: $e');
    }

    _notify();
    return _isFrontCamera;
  }

  Future<void> setSpeakerphoneOn(bool enable) async {
    _isSpeakerOn = enable;
    if (!_isTestEnv && !kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      try {
        await Helper.setSpeakerphoneOn(enable);
      } catch (e) {
        debugPrint('⚠️ setSpeakerphoneOn notice: $e');
      }
    }
    _notify();
  }

  /// Mengakhiri panggilan secara lokal dan memberi tahu lawan bicara via Firebase
  Future<void> hangUp({bool notifyRemote = true}) async {
    if (_localHangupTriggered) {
      await _closeFuture;
      return;
    }
    _localHangupTriggered = true;
    _phase = WebRtcConnectionPhase.ended;

    await _cancelSubscriptions();

    if (_callerPrepFuture != null) {
      try {
        await _callerPrepFuture!.timeout(const Duration(milliseconds: 1200));
      } catch (_) {}
    }

    final Future<void>? remoteNotifyFuture =
        (!_isTestEnv && notifyRemote && _consultationId.isNotEmpty)
            ? Future.wait([
                _firebaseService.clearCallSignal(
                  _consultationId,
                  roomId: _sessionId,
                  myRole: _myRole,
                  allConsultationIds: _allConsultationIds,
                  partnerId: _partnerId,
                ),
                _firebaseService.clearWebRtcRoom(
                  _consultationId,
                  allConsultationIds: _allConsultationIds,
                  partnerId: _partnerId,
                  myRole: _myRole,
                  sessionId: _sessionId,
                ),
              ]).timeout(const Duration(milliseconds: 1800)).catchError((_) => <void>[])
            : null;

    await Future.wait([
      _ensureClosed(),
      ?remoteNotifyFuture,
    ]);
  }

  Future<void> _ensureClosed() {
    _closeFuture ??= _withLifecycleLock(() => _closeMediaAndPeer());
    return _closeFuture!;
  }

  Future<void> _cancelSubscriptions() async {
    await _offerSub?.cancel();
    await _answerSub?.cancel();
    await _remoteCandSub?.cancel();
    await _callSignalSub?.cancel();
    await _peerMediaSub?.cancel();
    _offerSub = null;
    _answerSub = null;
    _remoteCandSub = null;
    _callSignalSub = null;
    _peerMediaSub = null;
  }

  Future<void> _closeMediaAndPeer() async {
    try {
      if (_renderersInitialized) {
        localRenderer.srcObject = null;
        remoteRenderer.srcObject = null;
      }
    } catch (_) {}

    try {
      if (_localStream != null) {
        for (final track in _localStream!.getTracks()) {
          await track.stop();
        }
        await _localStream!.dispose();
        _localStream = null;
      }
    } catch (_) {}

    try {
      if (_remoteStream != null) {
        await _remoteStream!.dispose();
        _remoteStream = null;
      }
    } catch (_) {}

    try {
      await _peerConnection?.close();
      await _peerConnection?.dispose();
      _peerConnection = null;
    } catch (_) {}

    if (!_isTestEnv && !kIsWeb && Platform.isAndroid) {
      try {
        await Helper.clearAndroidCommunicationDevice();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    if (_disposed) {
      await _closeFuture;
      return;
    }
    _disposed = true;
    onStateChanged = null;
    onRemoteCallEnded = null;

    await _cancelSubscriptions();
    await _ensureClosed();

    if (_renderersInitialized) {
      _renderersInitialized = false;
      try {
        await localRenderer.dispose();
      } catch (_) {}
      try {
        await remoteRenderer.dispose();
      } catch (_) {}
    }
  }

  void _notify() {
    if (!_disposed && onStateChanged != null) {
      onStateChanged!();
    }
  }
}
