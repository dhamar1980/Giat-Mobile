import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:giat/screens/pasien/obat/daftar_obat_screen.dart';
import 'package:giat/screens/pasien/obat/lacak_obat_screen.dart';
import 'package:giat/screens/pasien/obat/riwayat_obat_screen.dart';
import 'package:giat/screens/pasien/obat/pembayaran_model.dart';

void main() {
  testWidgets('DaftarObatScreen displays Status Pengiriman empty state or active order', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: DaftarObatScreen(userName: 'Pasien Test'),
      ),
    );

    await tester.pump();

    // Verify Status Pengiriman section is present
    expect(find.text('Status Pengiriman'), findsOneWidget);
    expect(find.text('Lihat Riwayat'), findsOneWidget);
    expect(find.text('Belum Ada Pengiriman Aktif'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('DaftarObatScreen navigates to RiwayatObatScreen when clicking Lihat Riwayat', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: DaftarObatScreen(userName: 'Pasien Test'),
      ),
    );

    await tester.pump();

    // Verify Lihat Riwayat button is present
    final riwayatFinder = find.text('Lihat Riwayat');
    expect(riwayatFinder, findsOneWidget);

    await tester.ensureVisible(riwayatFinder);
    await tester.pumpAndSettle();
    await tester.tap(riwayatFinder);
    await tester.pumpAndSettle();

    // Verify RiwayatObatScreen is opened
    expect(find.byType(RiwayatObatScreen), findsOneWidget);
    expect(find.text('Riwayat Pembelian Obat'), findsOneWidget);
    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Dengan Resep'), findsOneWidget);
    expect(find.text('Obat Bebas'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('RiwayatObatScreen displays empty state when no orders found', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RiwayatObatScreen(userName: 'Pasien Test', autoFetch: false),
      ),
    );

    await tester.pump();

    // Verify title and filters
    expect(find.text('Riwayat Pembelian Obat'), findsOneWidget);
    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Dengan Resep'), findsOneWidget);
    expect(find.text('Obat Bebas'), findsOneWidget);

    // Verify empty state is displayed instead of mock dummy orders
    expect(find.text('Tidak Ada Riwayat Pembelian'), findsOneWidget);
    expect(find.text('#G-9021'), findsNothing);
    expect(find.text('#G-8812'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('LacakObatScreen renders tracking timeline and order details correctly', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LacakObatScreen(
          userName: 'Siti Aisyah',
          orderId: 'ORD-LSW9MIAVE5',
          status: 'Menunggu Konfirmasi',
          orderData: const OrderCheckoutData(
            orderNumber: 'ORD-LSW9MIAVE5',
            statusPesanan: 'menunggu_konfirmasi',
            statusPembayaran: 'lunas',
            recipientName: 'Siti Aisyah',
            recipientAddress: 'Jl. Merdeka No. 10 Bandung',
            items: [
              {'nama_obat': 'Ketosteril Tab', 'jumlah': 1, 'harga_satuan': 650000}
            ],
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.text('Pesanan Obat Pasien'), findsOneWidget);
    expect(find.text('ORD-LSW9MIAVE5'), findsNothing);
    expect(find.text('LIVE GPS TRACKING JEMBER'), findsOneWidget);
    expect(find.text('Posisi Paket Obat Saat Ini (Real-Time)'), findsOneWidget);
    expect(find.text('Pantau Live Kurir'), findsOneWidget);
    expect(find.text('Hidupkan GPS Saya'), findsOneWidget);
    expect(find.text('Aktivitas Pengiriman'), findsOneWidget);
    expect(find.text('Alamat Tujuan Pengiriman'), findsOneWidget);
    expect(find.text('Siti Aisyah • 0812-3456-7891'), findsOneWidget);
    expect(find.text('Ketosteril Tab'), findsOneWidget);

    // Tap Pantau Live Kurir to verify live courier movement in Jember
    await tester.ensureVisible(find.text('Pantau Live Kurir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantau Live Kurir'));
    await tester.pumpAndSettle();
    expect(find.text('Dalam Pengiriman'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('LacakObatScreen renders completed Selesai Diterima order with 100% progress and real data', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LacakObatScreen(
          userName: 'Budi Santoso',
          orderId: 'ORD-REAL-999',
          status: 'Selesai Diterima',
          orderData: OrderCheckoutData(
            orderNumber: 'ORD-REAL-999',
            statusPesanan: 'selesai',
            statusPembayaran: 'lunas',
            paymentMethod: 'QRIS',
            recipientName: 'Budi Santoso',
            recipientPhone: '081999888777',
            recipientAddress: 'Jl. Jawa No. 15, Sumbersari, Jember',
            apotekName: 'Apotek Sehat Jember',
            apotekAddress: 'Jl. Ahmad Yani No. 50, Jember',
            apotekLat: -8.1700,
            apotekLng: 113.7000,
            createdAt: '2026-12-01T10:00:00Z',
            updatedAt: '2026-12-01T11:30:00Z',
            items: [
              {
                'nama_obat': 'Amlodipine 10mg',
                'jumlah': 2,
                'satuan_kemasan': 'Strip',
                'bentuk_sediaan': 'Tablet',
                'subtotal': 40000,
              }
            ],
          ),
        ),
      ),
    );

    await tester.pump();

    expect(find.text('Selesai Diterima'), findsOneWidget);
    expect(find.text('Menunggu Konfirmasi'), findsNothing);
    expect(find.text('100% Perjalanan'), findsOneWidget);
    expect(find.text('12% Perjalanan'), findsNothing);
    expect(find.text('PENGIRIMAN SELESAI'), findsOneWidget);
    expect(find.text('Tiba di Tujuan'), findsOneWidget);
    expect(find.text('Pesanan Selesai Diterima'), findsOneWidget);
    expect(find.text('Status Pembayaran: LUNAS (QRIS)'), findsOneWidget);
    expect(find.text('Budi Santoso • 081999888777'), findsOneWidget);
    expect(find.text('Apotek Sehat Jember'), findsNWidgets(2));
    expect(find.text('Amlodipine 10mg'), findsOneWidget);
    expect(find.text('Pantau Live Kurir'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
