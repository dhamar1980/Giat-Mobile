import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:giat/screens/dokter/models/dokter_models.dart';
import 'package:giat/screens/dokter/profile/dokter_edit_informasi_screen.dart';
import 'package:giat/screens/dokter/profile/dokter_informasi_profile_screen.dart';
import 'package:giat/screens/dokter/profile/dokter_jadwal_praktik_screen.dart';
import 'package:giat/screens/pasien/konsultasi/dokter_detail_screen.dart';
import 'package:giat/screens/pasien/konsultasi/jadwalkan_konsultasi_screen.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    DokterProfileState.instance.resetAvatar();
    DokterProfileState.instance.updateWeeklySchedules(
      DokterDayPracticeSchedule.defaultWeeklySchedules(),
    );
    DokterProfileState.instance.syncFromUser(
      name: 'dr. Budi Santoso, Sp.PD',
      spec: 'Dokter Spesialis Penyakit Dalam',
      str: 'STR-99887766',
      sip: 'SIP/JBR/2026/001',
      inst: 'RSD dr. Soebandi Jember',
      address: 'Jl. Dr. Soebandi No. 124, Patrang, Jember',
      fee: 150000,
      experience: '12 tahun',
    );
  });

  testWidgets(
    '1. Tombol Edit dengan icon pensil pada halaman profile dokter membuka modal Ganti Foto Profil (Kamera & Galeri)',
    (tester) async {
      tester.view.physicalSize = const Size(450, 950);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: DokterInformasiProfileScreen(
            doctorName: 'dr. Budi Santoso, Sp.PD',
            specialty: 'Dokter Spesialis Penyakit Dalam',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pastikan tombol Edit dengan icon pensil tersedia di header
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);

      // Ketuk tombol Edit (icon pensil)
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      // Pastikan modal ganti foto profil muncul dengan pilihan Kamera & Galeri
      expect(find.text('Ganti Foto Profil'), findsOneWidget);
      expect(find.text('Ambil Foto dari Kamera'), findsOneWidget);
      expect(find.text('Pilih dari Galeri Foto'), findsOneWidget);
      expect(find.byIcon(Icons.camera_alt_rounded), findsWidgets);
      expect(find.byIcon(Icons.photo_library_rounded), findsOneWidget);
    },
  );

  testWidgets(
    '2. Informasi di dalam profile dokter dapat diubah seperti pada user pasien melalui DokterEditInformasiScreen',
    (tester) async {
      tester.view.physicalSize = const Size(450, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: DokterInformasiProfileScreen(
            doctorName: 'dr. Budi Santoso, Sp.PD',
            specialty: 'Dokter Spesialis Penyakit Dalam',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ketuk tombol Ubah / kartu informasi untuk membuka halaman edit informasi (seperti di user pasien)
      await tester.tap(find.text('Ubah'));
      await tester.pumpAndSettle();

      expect(find.byType(DokterEditInformasiScreen), findsOneWidget);
      expect(find.text('Informasi Profesional & Praktik'), findsOneWidget);

      // Ubah Nama Lengkap, Spesialisasi, No. STR, No. SIP, dan Biaya Konsultasi
      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'dr. Budi Santoso, Sp.PD-KGH');
      await tester.enterText(textFields.at(1), 'Spesialis Ginjal & Hipertensi');
      await tester.enterText(textFields.at(2), 'STR-GINJAL-2026');
      await tester.enterText(textFields.at(3), 'SIP-JEMBER-889');
      await tester.enterText(textFields.at(5), '175000');

      // Simpan perubahan
      await tester.ensureVisible(find.text('Simpan Perubahan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan Perubahan'));
      await tester.pumpAndSettle();

      // Kembali ke DokterInformasiProfileScreen dan pastikan seluruh data baru tampil
      expect(find.byType(DokterInformasiProfileScreen), findsOneWidget);
      expect(find.text('dr. Budi Santoso, Sp.PD-KGH'), findsOneWidget);
      expect(find.text('Spesialis Ginjal & Hipertensi'), findsWidgets);
      expect(find.text('STR-GINJAL-2026'), findsOneWidget);
      expect(find.text('SIP-JEMBER-889'), findsOneWidget);
      expect(find.textContaining('Rp 175.000'), findsOneWidget);
    },
  );

  testWidgets(
    '3. Dokter mengubah Jadwal Praktik & jam terima konsultasi lalu jadwal tersebut tampil di halaman Booking Pasien',
    (tester) async {
      tester.view.physicalSize = const Size(450, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: DokterInformasiProfileScreen(
            doctorName: 'dr. Budi Santoso, Sp.PD',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Buka halaman pengaturan jadwal praktik dari kartu Jadwal Praktik
      await tester.ensureVisible(find.text('Ubah Jadwal Terima Konsultasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ubah Jadwal Terima Konsultasi'));
      await tester.pumpAndSettle();

      expect(find.byType(DokterJadwalPraktikScreen), findsOneWidget);
      expect(find.text('Atur Jadwal Praktik'), findsOneWidget);

      // Pada kartu Senin (pertama), aktifkan slot jam 08.00 dan terapkan ke semua hari
      await tester.tap(find.text('08.00').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Terapkan Semua Hari').first);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Matikan hari kedua pada daftar agar diuji status "(Tutup)" di sisi pasien
      final switches = find.byType(Switch);
      await tester.ensureVisible(switches.at(1));
      await tester.pumpAndSettle();
      await tester.tap(switches.at(1));
      await tester.pumpAndSettle();

      // Simpan jadwal praktik
      await tester.tap(find.text('Simpan Jadwal Praktik'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Ambil jadwal yang telah disimpan oleh dokter
      final savedSchedulesJson = DokterProfileState.instance.weeklySchedules
          .map((d) => d.toJson())
          .toList();

      // Pastikan setidaknya ada 1 hari tutup (Selasa) dan slot 08.00 aktif di hari lainnya
      final selasa =
          savedSchedulesJson.firstWhere((m) => m['hari'] == 'selasa');
      expect(selasa['is_open'], isFalse);
      final senin = savedSchedulesJson.firstWhere((m) => m['hari'] == 'senin');
      expect((senin['slots'] as List).contains('08.00'), isTrue);

      // Sekarang buka halaman Booking Pasien (JadwalkanKonsultasiScreen) dengan data dokter tersebut
      final doctorPayload = {
        'id': 'doc-budi',
        'name': DokterProfileState.instance.doctorName,
        'specialty': DokterProfileState.instance.specialty,
        'hospital': DokterProfileState.instance.institution,
        'price': DokterProfileState.instance.formattedConsultationFee,
        'jadwal_praktik': DokterProfileState.instance.practiceSchedule,
        'jadwal_konsultasi': savedSchedulesJson,
      };

      await tester.pumpWidget(
        MaterialApp(
          home: JadwalkanKonsultasiScreen(
            doctor: doctorPayload,
            userName: 'Siti Aisyah',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pastikan slot 08.00 hasil pengaturan dokter tampil pada pilihan jam pasien!
      expect(find.text('08.00'), findsOneWidget);

      // Pastikan hari Selasa dalam 7 hari ke depan ditandai "(Tutup)" di pemilih tanggal
      expect(
        find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().contains('(Tutup)'),
        ),
        findsOneWidget,
      );

      // Pastikan juga DokterDetailScreen me-render jadwal praktik dinamis tersebut tanpa error
      await tester.pumpWidget(
        MaterialApp(
          home: DokterDetailScreen(
            doctor: doctorPayload,
            userName: 'Siti Aisyah',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jadwal Praktik'), findsOneWidget);
      expect(find.text('08:00 - 16:00'), findsWidgets);
      expect(find.text('Tutup'), findsOneWidget);
    },
  );
}
