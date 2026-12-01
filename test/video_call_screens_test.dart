import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:giat/models/call_signal_model.dart';
import 'package:giat/screens/pasien/konsultasi/konsultasi_video_call_screen.dart';
import 'package:giat/screens/dokter/konsultasi/dokter_video_call_screen.dart';
import 'package:giat/services/global_call_coordinator.dart';
import 'package:giat/services/navigation_service.dart';
import 'package:giat/services/webrtc_video_service.dart';
import 'package:giat/services/firebase_realtime_service.dart';
import 'package:giat/widgets/incoming_call_dialog.dart';

void main() {
  testWidgets('KonsultasiVideoCallScreen (Pasien) renders full video call controls, PiP, and status', (tester) async {
    tester.view.physicalSize = const Size(450, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(
        home: KonsultasiVideoCallScreen(
          doctorName: 'Dr. Anisa Putri',
          specialty: 'Dokter Umum',
          avatarUrl: '',
        ),
      ),
    );
    await tester.pump();

    // Verify Doctor Info in Top Bar
    expect(find.text('Dr. Anisa Putri'), findsWidgets);
    expect(find.text('Dokter Umum'), findsOneWidget);

    // Verify Video Call Badges
    expect(find.text('HD 1080p'), findsOneWidget);

    // Verify PiP Camera preview exists
    expect(find.text('Anda (Pasien)'), findsOneWidget);

    // Verify Modern Control Bar buttons (Mic, Video, Speaker, End Call) - Pesan is removed
    expect(find.text('Mic'), findsOneWidget);
    expect(find.text('Video'), findsOneWidget);
    expect(find.text('Speaker'), findsOneWidget);
    expect(find.text('Pesan'), findsNothing);
    expect(find.byIcon(Icons.call_end_rounded), findsOneWidget);

    // Toggle Mic
    await tester.tap(find.text('Mic'));
    await tester.pump();
    expect(find.text('Mute'), findsOneWidget);

    // Toggle Video
    await tester.tap(find.text('Video'));
    await tester.pump();
    expect(find.text('Video Off'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('DokterVideoCallScreen (Dokter) renders full video call controls, PiP, and status', (tester) async {
    tester.view.physicalSize = const Size(450, 950);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(
        home: DokterVideoCallScreen(
          patientName: 'Budi Santoso',
          specialty: 'Spesialis Ginjal & Hipertensi',
        ),
      ),
    );
    await tester.pump();

    // Verify Patient Info in Top Bar
    expect(find.text('Budi Santoso'), findsWidgets);
    expect(find.text('Pasien'), findsOneWidget);

    // Verify Video Call Badges
    expect(find.text('HD 1080p'), findsOneWidget);

    // Verify PiP Camera preview exists
    expect(find.text('Anda (Dokter)'), findsOneWidget);

    // Verify Modern Control Bar buttons - Pesan is removed
    expect(find.text('Mic'), findsOneWidget);
    expect(find.text('Video'), findsOneWidget);
    expect(find.text('Speaker'), findsOneWidget);
    expect(find.text('Pesan'), findsNothing);
    expect(find.byIcon(Icons.call_end_rounded), findsOneWidget);

    // Toggle Mic
    await tester.tap(find.text('Mic'));
    await tester.pump();
    expect(find.text('Mute'), findsOneWidget);

    // Toggle Video
    await tester.tap(find.text('Video'));
    await tester.pump();
    expect(find.text('Video Off'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  test('WebRtcVideoService & FirebaseRealtimeService expose in-app WebRTC controls and signaling', () async {
    final webrtc = WebRtcVideoService();
    final firebase = FirebaseRealtimeService();

    expect(webrtc.phase, WebRtcConnectionPhase.idle);
    expect(webrtc.isMuted, isFalse);
    expect(webrtc.isVideoOff, isFalse);
    expect(webrtc.isFrontCamera, isTrue);

    await webrtc.setMicrophoneMuted(true);
    expect(webrtc.isMuted, isTrue);

    await webrtc.setVideoEnabled(false);
    expect(webrtc.isVideoOff, isTrue);

    final nextFront = await webrtc.switchCamera();
    expect(nextFront, isFalse);

    expect(firebase.clearWebRtcRoom, isNotNull);
    expect(firebase.publishWebRtcOffer, isNotNull);
    expect(firebase.publishWebRtcAnswer, isNotNull);
    expect(firebase.listenWebRtcOffer, isNotNull);
    expect(firebase.listenWebRtcAnswer, isNotNull);
    expect(firebase.addWebRtcCandidate, isNotNull);
    expect(firebase.listenWebRtcCandidates, isNotNull);

    await webrtc.dispose();
  });

  test('WebRtcVideoService supports repeated sequential sessions cleanly', () async {
    final call1 = WebRtcVideoService();
    await call1.startSession(
      consultationId: 'cid-1',
      isCaller: true,
      myRole: 'pasien',
      callerSignal: CallSignalModel(
        status: 'ringing',
        callerId: 'u1',
        callerName: 'Siti Aisyah',
        callerRole: 'pasien',
        roomId: 'room-1',
      ),
    );
    await call1.hangUp(notifyRemote: true);
    await call1.dispose();

    final call2 = WebRtcVideoService();
    await call2.startSession(
      consultationId: 'cid-1',
      isCaller: false,
      myRole: 'dokter',
      sessionId: 'room-2',
    );
    await call2.hangUp(notifyRemote: false);
    await call2.dispose();
  });

  testWidgets('GlobalCallCoordinator deduplicates incoming call dialogs and supports back-to-back calls', (tester) async {
    GlobalCallCoordinator.instance.stop();
    GlobalCallCoordinator.instance.setInVideoCall(false);
    addTearDown(() {
      GlobalCallCoordinator.instance.stop();
      GlobalCallCoordinator.instance.setInVideoCall(false);
    });

    BuildContext? rootCtx;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: NavigationService.navigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (ctx) {
              rootCtx = ctx;
              return const Text('Chat Host');
            },
          ),
        ),
      ),
    );

    final coordinator = GlobalCallCoordinator.instance;
    const session1 = 'giat-webrtc-cid-1-1001';
    const session2 = 'giat-webrtc-cid-1-1002';

    // 1. Outgoing call from self should NEVER trigger an incoming dialog
    coordinator.handleRealtimeSignal(
      signal: CallSignalModel(
        status: 'ringing',
        callerId: 'p1',
        callerName: 'Siti Aisyah',
        callerRole: 'pasien',
        roomId: session1,
      ),
      consultationId: 'cid-1',
      myRole: 'pasien',
      fallbackContext: rootCtx,
    );
    await tester.pump();
    expect(find.byType(IncomingCallDialog), findsNothing);

    // 2. Duplicate ringing deliveries for the same session show only ONE dialog
    final dokterCall1 = CallSignalModel(
      status: 'ringing',
      callerId: 'd1',
      callerName: 'dr. Andi Wijaya',
      callerRole: 'dokter',
      roomId: session1,
    );
    coordinator.handleRealtimeSignal(
      signal: dokterCall1,
      consultationId: 'cid-1',
      myRole: 'pasien',
      fallbackContext: rootCtx,
    );
    coordinator.handleRealtimeSignal(
      signal: dokterCall1,
      consultationId: 'cid-1',
      myRole: 'pasien',
      fallbackContext: rootCtx,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(IncomingCallDialog), findsOneWidget);

    // 3. Ending session1 dismisses the dialog and suppresses stale repeats
    coordinator.handleRealtimeSignal(
      signal: CallSignalModel(
        status: 'ended',
        callerId: 'd1',
        callerName: 'dr. Andi Wijaya',
        callerRole: 'dokter',
        roomId: session1,
      ),
      consultationId: 'cid-1',
      myRole: 'pasien',
      fallbackContext: rootCtx,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(IncomingCallDialog), findsNothing);

    coordinator.handleRealtimeSignal(
      signal: dokterCall1,
      consultationId: 'cid-1',
      myRole: 'pasien',
      fallbackContext: rootCtx,
    );
    await tester.pump();
    expect(find.byType(IncomingCallDialog), findsNothing);

    // 4. A brand-new session2 after call #1 opens cleanly as a single dialog
    coordinator.handleRealtimeSignal(
      signal: CallSignalModel(
        status: 'ringing',
        callerId: 'd1',
        callerName: 'dr. Andi Wijaya',
        callerRole: 'dokter',
        roomId: session2,
      ),
      consultationId: 'cid-1',
      myRole: 'pasien',
      fallbackContext: rootCtx,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(IncomingCallDialog), findsOneWidget);
  });
}
