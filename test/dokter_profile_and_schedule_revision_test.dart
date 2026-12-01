import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:giat/screens/dokter/models/dokter_models.dart';
import 'package:giat/screens/dokter/profile/dokter_edit_informasi_screen.dart';
import 'package:giat/screens/dokter/profile/dokter_informasi_profile_screen.dart';
import 'package:giat/screens/dokter/profile/dokter_jadwal_praktik_screen.dart';
import 'package:giat/screens/dokter/profile/dokter_profile_screen.dart';
import 'package:giat/screens/pasien/konsultasi/dokter_detail_screen.dart';
import 'package:giat/screens/pasien/konsultasi/jadwalkan_konsultasi_screen.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DokterProfileState.instance.resetForLogout();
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
    '1. Tombol Edit (ikon pensil) dan Jadwal Praktik duplikat sudah dihapus dari halaman Profile Dokter, ganti foto lewat avatar',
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

      // Pastikan tombol Edit dengan icon pensil sudah dihapus (tidak ada duplikasi)
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.text('Edit'), findsNothing);

      // Pastikan section Jadwal Praktik duplikat sudah dihapus dari halaman info profile
      expect(find.text('Jadwal Praktik'), findsNothing);
      expect(find.text('Ubah Jadwal Terima Konsultasi'), findsNothing);

      // Ketuk avatar foto profil (ikon kamera) untuk mengganti foto profil
      await tester.tap(find.byIcon(Icons.camera_alt_rounded).first);
      await tester.pumpAndSettle();

      // Pastikan modal ganti foto profil muncul dengan pilihan Kamera & Galeri
      expect(find.text('Ganti Foto Profil'), findsOneWidget);
      expect(find.text('Ambil Foto dari Kamera'), findsOneWidget);
      expect(find.text('Pilih dari Galeri Foto'), findsOneWidget);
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

      // Simulasikan keluar dan masuk kembali ke DokterInformasiProfileScreen:
      // biaya konsultasi harus tetap Rp 175.000 (tidak kembali ke Rp 150.000)
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        const MaterialApp(
          home: DokterInformasiProfileScreen(
            doctorName: 'dr. Budi Santoso, Sp.PD-KGH',
            specialty: 'Spesialis Ginjal & Hipertensi',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Rp 175.000'), findsOneWidget);
    },
  );

  testWidgets(
    '3. Dokter mengubah Jadwal Praktik melalui menu Atur Jadwal Praktik di DokterProfileScreen lalu sinkron ke Booking Pasien',
    (tester) async {
      tester.view.physicalSize = const Size(450, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: DokterProfileScreen(
            doctorName: 'dr. Budi Santoso, Sp.PD',
            specialty: 'Dokter Spesialis Penyakit Dalam',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Buka halaman pengaturan jadwal praktik dari menu Atur Jadwal Praktik pada DokterProfileScreen
      await tester.ensureVisible(find.text('Atur Jadwal Praktik'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Atur Jadwal Praktik'));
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

  test(
    '4. Parsing tarif_konsultasi Postgres numeric ("150000.00") akurat dan tidak berlipat 100x',
    () async {
      expect(DokterProfileState.parseTarifKonsultasi('150000.00'), 150000);
      expect(DokterProfileState.parseTarifKonsultasi('225000.5'), 225001);
      expect(DokterProfileState.parseTarifKonsultasi('Rp 175.000'), 175000);
      expect(DokterProfileState.parseTarifKonsultasi('Rp 200.000,00'), 200000);
      expect(DokterProfileState.parseTarifKonsultasi(185000), 185000);
      expect(DokterProfileState.formatTarifRupiah(225000), 'Rp 225.000');

      DokterProfileState.instance.applyProfileMap({
        'nama': 'dr. Andi Wijaya, Sp.PD-KGH',
        'tarif_konsultasi': '225000.00',
      });
      expect(DokterProfileState.instance.consultationFee, 225000);
      expect(DokterProfileState.instance.formattedConsultationFee, 'Rp 225.000');

      await DokterProfileState.instance.resetForLogout();
      expect(DokterProfileState.instance.consultationFee, 150000);
    },
  );
}
