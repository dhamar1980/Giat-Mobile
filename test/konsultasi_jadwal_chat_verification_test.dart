import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:giat/screens/dokter/konsultasi/dokter_konsultasi_screen.dart';
import 'package:giat/screens/dokter/konsultasi/dokter_room_chat_screen.dart';
import 'package:giat/screens/dokter/models/dokter_models.dart';
import 'package:giat/screens/pasien/konsultasi/dokter_list_screen.dart';
import 'package:giat/screens/pasien/konsultasi/konsultasi_chat_screen.dart';
import 'package:giat/utils/time_utils.dart';

void main() {
  group('1. Evaluasi Jadwal Konsultasi (Hari & Jam)', () {
    test('Belum masuk jadwal -> Menunggu Jadwal & Chat Terkunci', () {
      final refNow = DateTime(2026, 11, 29, 10, 0);
      final eval = TimeUtils.evaluateConsultationSchedule(
        tanggalKonsultasi: '2026-11-29',
        jamMulai: '14:00',
        jamSelesai: '14:30',
        status: 'terjadwal',
        referenceNow: refNow,
      );

      expect(eval.phase, ConsultationSchedulePhase.waiting);
      expect(eval.isWaiting, isTrue);
      expect(eval.isChatLocked, isTrue);
      expect(eval.pasienButtonLabel, 'Menunggu Jadwal');
      expect(eval.dokterButtonLabel, 'Menunggu Jadwal');
    });

    test('Sesuai hari & jam jadwal -> Masuk Konsultasi / Mulai Chat & Chat Terbuka', () {
      final refNow = DateTime(2026, 11, 29, 14, 15);
      final eval = TimeUtils.evaluateConsultationSchedule(
        tanggalKonsultasi: '2026-11-29',
        jamMulai: '14:00',
        jamSelesai: '14:30',
        status: 'terjadwal',
        referenceNow: refNow,
      );

      expect(eval.phase, ConsultationSchedulePhase.active);
      expect(eval.isActive, isTrue);
      expect(eval.isChatLocked, isFalse);
      expect(eval.pasienButtonLabel, 'Masuk Konsultasi');
      expect(eval.dokterButtonLabel, 'Mulai Chat');
    });

    test('Sudah lewat jam jadwal -> Lihat Riwayat & Chat Terkunci', () {
      final refNow = DateTime(2026, 11, 29, 15, 0);
      final eval = TimeUtils.evaluateConsultationSchedule(
        tanggalKonsultasi: '2026-11-29',
        jamMulai: '14:00',
        jamSelesai: '14:30',
        status: 'berlangsung',
        referenceNow: refNow,
      );

      expect(eval.phase, ConsultationSchedulePhase.completed);
      expect(eval.isCompleted, isTrue);
      expect(eval.isChatLocked, isTrue);
      expect(eval.pasienButtonLabel, 'Lihat Riwayat');
      expect(eval.dokterButtonLabel, 'Lihat Riwayat');
    });

    test('Durasi default sesi konsultasi adalah 60 menit (1 jam) termasuk tengah malam', () {
      expect(TimeUtils.formatScheduleRange('00.00'), '00.00 – 01.00 WIB (60 Menit)');
      expect(TimeUtils.formatScheduleRange('23.00'), '23.00 – 00.00 WIB (60 Menit)');

      final evalMidnight = TimeUtils.evaluateConsultationSchedule(
        tanggalKonsultasi: '2026-12-02',
        jamMulai: '00:00',
        status: 'berlangsung',
        referenceNow: DateTime(2026, 12, 2, 0, 45),
      );
      expect(evalMidnight.phase, ConsultationSchedulePhase.active);
      expect(evalMidnight.isChatLocked, isFalse);
      expect(evalMidnight.formattedTimeRange, '00:00 – 01:00 WIB');
    });
  });

  group('2. Pasien: 1 Card per Dokter & Tombol Sesuai Jadwal', () {
    testWidgets(
      'Pasien yang konsultasi berkali-kali dengan dokter yang sama hanya menampilkan 1 card dokter & tombol sesuai jadwal',
      (tester) async {
        tester.view.physicalSize = const Size(450, 1100);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final now = DateTime.now();
        final todayIso =
            '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        final tomorrow = now.add(const Duration(days: 1));
        final tomorrowIso =
            '${tomorrow.year.toString().padLeft(4, '0')}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';
        final yesterday = now.subtract(const Duration(days: 1));
        final yesterdayIso =
            '${yesterday.year.toString().padLeft(4, '0')}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';

        final activeStart = now.subtract(const Duration(minutes: 5));
        final activeEnd = now.add(const Duration(minutes: 25));
        final activeStartStr =
            '${activeStart.hour.toString().padLeft(2, '0')}:${activeStart.minute.toString().padLeft(2, '0')}';
        final activeEndStr =
            '${activeEnd.hour.toString().padLeft(2, '0')}:${activeEnd.minute.toString().padLeft(2, '0')}';

        final mockConsultations = <Map<String, dynamic>>[
          // Konsultasi ke-1 dengan dr. Budi Santoso (sudah selesai kemarin)
          {
            'id': 'kons-budi-1',
            'id_dokter': 'doc-budi',
            'nama_dokter': 'dr. Budi Santoso, Sp.PD',
            'spesialisasi': 'Dokter Spesialis Penyakit Dalam',
            'tanggal_konsultasi': yesterdayIso,
            'jam_mulai': '10:00',
            'jam_selesai': '10:30',
            'status': 'selesai',
            'status_bayar': 'lunas',
            'created_at': yesterday.toIso8601String(),
          },
          // Konsultasi ke-2 dengan dr. Budi Santoso (sudah selesai 2 hari lalu)
          {
            'id': 'kons-budi-2',
            'id_dokter': 'doc-budi',
            'nama_dokter': 'dr. Budi Santoso, Sp.PD',
            'spesialisasi': 'Dokter Spesialis Penyakit Dalam',
            'tanggal_konsultasi': yesterdayIso,
            'jam_mulai': '09:00',
            'jam_selesai': '09:30',
            'status': 'selesai',
            'status_bayar': 'lunas',
            'created_at': yesterday.subtract(const Duration(days: 1)).toIso8601String(),
          },
          // Konsultasi ke-3 dengan dr. Budi Santoso (dijadwalkan besok -> Menunggu Jadwal)
          {
            'id': 'kons-budi-3',
            'id_dokter': 'doc-budi',
            'nama_dokter': 'dr. Budi Santoso, Sp.PD',
            'spesialisasi': 'Dokter Spesialis Penyakit Dalam',
            'tanggal_konsultasi': tomorrowIso,
            'jam_mulai': '14:00',
            'jam_selesai': '14:30',
            'status': 'terjadwal',
            'status_bayar': 'lunas',
            'created_at': now.toIso8601String(),
          },
          // Konsultasi dengan dr. Andi Wijaya (sedang sesuai hari & jam saat ini -> Masuk Konsultasi)
          {
            'id': 'kons-andi-1',
            'id_dokter': 'doc-andi',
            'nama_dokter': 'dr. Andi Wijaya, Sp.PD-KGH',
            'spesialisasi': 'Dokter Ginjal',
            'tanggal_konsultasi': todayIso,
            'jam_mulai': activeStartStr,
            'jam_selesai': activeEndStr,
            'status': 'berlangsung',
            'status_bayar': 'lunas',
            'created_at': now.toIso8601String(),
          },
          // Konsultasi dengan dr. Citra Dewi (sudah selesai kemarin -> Lihat Riwayat)
          {
            'id': 'kons-citra-1',
            'id_dokter': 'doc-citra',
            'nama_dokter': 'dr. Citra Dewi, Sp.PD',
            'spesialisasi': 'Dokter Umum',
            'tanggal_konsultasi': yesterdayIso,
            'jam_mulai': '13:00',
            'jam_selesai': '13:30',
            'status': 'selesai',
            'status_bayar': 'lunas',
            'created_at': yesterday.toIso8601String(),
          },
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: DokterListScreen(
              initialConsultations: mockConsultations,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pastikan dr. Budi Santoso, Sp.PD HANYA tampil 1 card meskipun sudah konsultasi 3 kali
        expect(find.text('dr. Budi Santoso, Sp.PD'), findsOneWidget);
        expect(find.text('dr. Andi Wijaya, Sp.PD-KGH'), findsOneWidget);
        expect(find.text('dr. Citra Dewi, Sp.PD'), findsOneWidget);

        // Pastikan ke-3 tombol status jadwal tampil tepat sesuai waktunya
        expect(find.widgetWithText(ElevatedButton, 'Menunggu Jadwal'), findsOneWidget);
        expect(find.widgetWithText(ElevatedButton, 'Masuk Konsultasi'), findsOneWidget);
        expect(find.widgetWithText(ElevatedButton, 'Lihat Riwayat'), findsOneWidget);

        // Klik tombol "Menunggu Jadwal" -> membuka room chat dalam keadaan TERKUNCI
        await tester.tap(find.widgetWithText(ElevatedButton, 'Menunggu Jadwal'));
        await tester.pumpAndSettle();

        expect(find.byType(KonsultasiChatScreen), findsOneWidget);
        expect(find.text('Chat Terkunci • Menunggu Jadwal Konsultasi'), findsWidgets);
        // Kolom input chat tidak boleh muncul saat terkunci
        expect(find.text('Ketik pesan...'), findsNothing);
      },
    );
  });

  group('3. Room Chat Pasien: Tanpa Tombol + & VN, Kunci Jadwal, dan Chat Terbaru Langsung Tampil', () {
    testWidgets(
      'Room chat pasien saat aktif hanya menampilkan input chat + tombol kirim (tanpa tombol + dan tanpa VN) serta ListView reverse: true',
      (tester) async {
        tester.view.physicalSize = const Size(450, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final now = DateTime.now();
        final todayIso =
            '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        final start = now.subtract(const Duration(minutes: 5));
        final end = now.add(const Duration(minutes: 25));
        final startStr =
            '${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}';
        final endStr =
            '${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}';

        await tester.pumpWidget(
          MaterialApp(
            home: KonsultasiChatScreen(
              consultationId: 'kons-active-test',
              doctorName: 'dr. Budi Santoso, Sp.PD',
              specialty: 'Spesialis Penyakit Dalam',
              scheduledDate: todayIso,
              scheduledTime: startStr,
              scheduledEndTime: endStr,
              consultationStatus: 'berlangsung',
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Kolom input chat dan tombol kirim tersedia
        expect(find.text('Ketik pesan...'), findsOneWidget);
        expect(find.byIcon(Icons.send_rounded), findsOneWidget);

        // Tombol + dan tombol VN (mic) sudah dihapus dari room chat pasien
        expect(find.byIcon(Icons.add_rounded), findsNothing);
        expect(find.byIcon(Icons.mic_none_rounded), findsNothing);

        // ListView menggunakan reverse: true agar langsung menampilkan chat terbaru tanpa scroll dari awal
        final listView = tester.widget<ListView>(find.byType(ListView));
        expect(listView.reverse, isTrue);
      },
    );

    testWidgets(
      'Room chat pasien saat jadwal sudah selesai menampilkan pesan terkunci (Lihat Riwayat)',
      (tester) async {
        tester.view.physicalSize = const Size(450, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const MaterialApp(
            home: KonsultasiChatScreen(
              consultationId: 'kons-finished-test',
              doctorName: 'dr. Citra Dewi, Sp.PD',
              specialty: 'Dokter Umum',
              scheduledDate: '2025-01-10',
              scheduledTime: '09:00',
              scheduledEndTime: '09:30',
              consultationStatus: 'selesai',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Chat Terkunci • Sesi Konsultasi Telah Selesai'), findsWidgets);
        expect(find.text('Ketik pesan...'), findsNothing);
      },
    );
  });

  group('4. Dokter: 1 Card per Pasien, Tombol Jadwal, Kunci Chat, & Chat Terbaru Langsung Tampil', () {
    testWidgets(
      'DokterKonsultasiScreen menampilkan 1 card per pasien dengan tombol Menunggu Jadwal, Mulai Chat, dan Lihat Riwayat',
      (tester) async {
        tester.view.physicalSize = const Size(450, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final now = DateTime.now();
        final todayIso =
            '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        final tomorrow = now.add(const Duration(days: 1));
        final tomorrowIso =
            '${tomorrow.year.toString().padLeft(4, '0')}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';
        final yesterday = now.subtract(const Duration(days: 1));
        final yesterdayIso =
            '${yesterday.year.toString().padLeft(4, '0')}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';

        final activeStart = now.subtract(const Duration(minutes: 5));
        final activeEnd = now.add(const Duration(minutes: 25));
        final activeStartStr =
            '${activeStart.hour.toString().padLeft(2, '0')}:${activeStart.minute.toString().padLeft(2, '0')}';
        final activeEndStr =
            '${activeEnd.hour.toString().padLeft(2, '0')}:${activeEnd.minute.toString().padLeft(2, '0')}';

        final rawDokterConsultations = <Map<String, dynamic>>[
          // Pasien Siti Aisyah booking ke-1 (selesai kemarin)
          {
            'id': 'c-siti-1',
            'id_pasien': 'p-siti',
            'nama_pasien': 'Siti Aisyah',
            'tanggal_konsultasi': yesterdayIso,
            'jam_mulai': '10:00',
            'jam_selesai': '10:30',
            'status': 'selesai',
          },
          // Pasien Siti Aisyah booking ke-2 (besok -> Menunggu Jadwal)
          {
            'id': 'c-siti-2',
            'id_pasien': 'p-siti',
            'nama_pasien': 'Siti Aisyah',
            'tanggal_konsultasi': tomorrowIso,
            'jam_mulai': '14:00',
            'jam_selesai': '14:30',
            'status': 'terjadwal',
          },
          // Pasien Budi Santoso (sedang berlangsung sekarang -> Mulai Chat)
          {
            'id': 'c-budi-now',
            'id_pasien': 'p-budi',
            'nama_pasien': 'Budi Santoso',
            'tanggal_konsultasi': todayIso,
            'jam_mulai': activeStartStr,
            'jam_selesai': activeEndStr,
            'status': 'berlangsung',
          },
          // Pasien Hendra Kurniawan (sudah selesai kemarin -> Lihat Riwayat)
          {
            'id': 'c-hendra-done',
            'id_pasien': 'p-hendra',
            'nama_pasien': 'Hendra Kurniawan',
            'tanggal_konsultasi': yesterdayIso,
            'jam_mulai': '08:00',
            'jam_selesai': '08:30',
            'status': 'selesai',
          },
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: DokterKonsultasiScreen(
              initialConsultations: rawDokterConsultations,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Siti Aisyah hanya muncul 1 card meskipun punya 2 riwayat booking
        expect(find.text('Siti Aisyah'), findsOneWidget);
        expect(find.text('Budi Santoso'), findsOneWidget);
        expect(find.text('Hendra Kurniawan'), findsOneWidget);

        // Tombol pada kartu masing-masing sesuai jadwal
        expect(find.widgetWithText(ElevatedButton, 'Menunggu Jadwal'), findsOneWidget);
        expect(find.widgetWithText(ElevatedButton, 'Mulai Chat'), findsOneWidget);
        expect(find.widgetWithText(ElevatedButton, 'Lihat Riwayat'), findsOneWidget);

        // Tap "Menunggu Jadwal" pada Siti Aisyah -> Room chat dokter terkunci
        await tester.tap(find.widgetWithText(ElevatedButton, 'Menunggu Jadwal'));
        await tester.pumpAndSettle();

        expect(find.byType(DokterRoomChatScreen), findsOneWidget);
        expect(find.text('Chat Terkunci • Menunggu Jadwal Konsultasi'), findsOneWidget);
        expect(find.text('Ketik pesan...'), findsNothing);

        // Pastikan ListView di DokterRoomChatScreen juga menggunakan reverse: true
        final doctorListView = tester.widget<ListView>(find.byType(ListView));
        expect(doctorListView.reverse, isTrue);
      },
    );
  });
}
