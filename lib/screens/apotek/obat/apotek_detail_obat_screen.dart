import 'dart:io';
import 'package:giat/widgets/giat_background.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../services/apotek_api_service.dart';
import '../models/apotek_models.dart';
import '../../../widgets/app_top_action_pill.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DETAIL OBAT & TAMBAH STOK APOTEK (Revisi Sesuai Screenshot 1 & 2)
// ─────────────────────────────────────────────────────────────────────────────

class ApotekDetailObatScreen extends StatefulWidget {
  final ApotekMedicine medicine;
  final VoidCallback? onStockUpdated;
  final VoidCallback? onOpenProfile;

  const ApotekDetailObatScreen({
    super.key,
    required this.medicine,
    this.onStockUpdated,
    this.onOpenProfile,
  });

  @override
  State<ApotekDetailObatScreen> createState() => _ApotekDetailObatScreenState();
}

class _ApotekDetailObatScreenState extends State<ApotekDetailObatScreen> {
  static const _darkGreen = Color(0xFF065A37);
  static const _buttonDarkGreen = Color(0xFF044E2F);
  static const _bgColor = Color(0xFFF8FAF9);
  static const _border = Color(0xFFE2E8F0);

  final _priceFormKey = GlobalKey<FormState>();
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _qtyCtrl = TextEditingController(text: '50');
  final TextEditingController _buyPriceCtrl = TextEditingController();
  final TextEditingController _sellPriceCtrl = TextEditingController();
  final TextEditingController _batchCtrl = TextEditingController();
  final TextEditingController _expCtrl = TextEditingController(text: '14 Okt 2026');
  late String _selectedUnit;
  bool _isSavingPrice = false;
  bool _isSavingStock = false;

  @override
  void initState() {
    super.initState();
    _selectedUnit = widget.medicine.stockUnit;
    _buyPriceCtrl.text = _formatRupiah(widget.medicine.buyPrice);
    _sellPriceCtrl.text = _formatRupiah(widget.medicine.sellPrice);
    _batchCtrl.text = _generateBatchNo();
  }

  String _generateBatchNo() {
    final year = DateTime.now().year;
    int maxSeq = widget.medicine.batches.length;
    for (final b in widget.medicine.batches) {
      final match = RegExp(r'BATCH-\d{4}-N(\d+)').firstMatch(b.batchNo);
      if (match != null) {
        final seq = int.tryParse(match.group(1) ?? '0') ?? 0;
        if (seq > maxSeq) {
          maxSeq = seq;
        }
      }
    }
    final nextSeq = (maxSeq + 1).toString().padLeft(2, '0');
    return 'BATCH-$year-N$nextSeq';
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _buyPriceCtrl.dispose();
    _sellPriceCtrl.dispose();
    _batchCtrl.dispose();
    _expCtrl.dispose();
    super.dispose();
  }

  String _formatRupiah(int amount) {
    final str = amount.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]}.',
    );
    return 'Rp. $str';
  }

  int _parsePrice(String input, int fallback) {
    final beforeComma = input.split(',').first;
    final cleaned = beforeComma.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleaned.isEmpty) return fallback;
    return int.tryParse(cleaned) ?? fallback;
  }

  String? _validatePrice(String? value) {
    if (value == null || value.trim().isEmpty) return 'Wajib diisi';
    if (_parsePrice(value, 0) <= 0) return 'Harga harus lebih dari 0';
    return null;
  }

  Future<void> _pickExpDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 365)),
      firstDate: now,
      lastDate: DateTime(now.year + 10),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _darkGreen,
              onPrimary: Colors.white,
              onSurface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
        'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
      ];
      final formatted = '${picked.day} ${months[picked.month - 1]} ${picked.year}';
      setState(() {
        _expCtrl.text = formatted;
      });
    }
  }

  Future<void> _savePriceOnly() async {
    if (_isSavingPrice || _isSavingStock) return;
    if (!(_priceFormKey.currentState?.validate() ?? false)) return;

    final buy = _parsePrice(_buyPriceCtrl.text, 0);
    final sell = _parsePrice(_sellPriceCtrl.text, 0);
    if (buy <= 0 || sell <= 0) return;

    setState(() => _isSavingPrice = true);
    try {
      final isTest = Platform.environment.containsKey('FLUTTER_TEST');
      if (isTest) {
        ApotekMockData.updateMedicinePrice(
          medicineId: widget.medicine.id,
          buyPrice: buy,
          sellPrice: sell,
        );
      } else {
        final res = await ApotekApiService().updateHargaObat({
          'id_obat': widget.medicine.dbId ?? widget.medicine.id,
          'obat_id': widget.medicine.dbId ?? widget.medicine.id,
          'nama_obat': widget.medicine.name,
          'harga_beli': buy,
          'harga_jual': sell,
        });
        if (!mounted) return;
        if (!res.success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res.message.isNotEmpty ? res.message : 'Gagal memperbarui harga obat.'),
              backgroundColor: const Color(0xFFDC2626),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
      }

      if (!mounted) return;
      widget.medicine.buyPrice = buy;
      widget.medicine.sellPrice = sell;
      widget.onStockUpdated?.call();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Harga ${widget.medicine.name} berhasil diperbarui.'),
          backgroundColor: _darkGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );

      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {});
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingPrice = false);
      }
    }
  }

  Future<void> _saveStockIncrement() async {
    if (_isSavingPrice || _isSavingStock) return;
    final priceOk = _priceFormKey.currentState?.validate() ?? true;
    final stockOk = _formKey.currentState?.validate() ?? false;
    if (!priceOk || !stockOk) return;

    final qty = int.tryParse(_qtyCtrl.text.replaceAll(RegExp(r'[^0-9]'), '').trim()) ?? 0;
    final buy = _parsePrice(_buyPriceCtrl.text, widget.medicine.buyPrice);
    final sell = _parsePrice(_sellPriceCtrl.text, widget.medicine.sellPrice);
    final batchNo = _batchCtrl.text.trim().isEmpty
        ? _generateBatchNo()
        : _batchCtrl.text.trim();
    final expDate = _expCtrl.text.trim().isEmpty ? '14 Okt 2026' : _expCtrl.text.trim();

    setState(() => _isSavingStock = true);
    try {
      final isTest = Platform.environment.containsKey('FLUTTER_TEST');
      if (isTest) {
        ApotekMockData.addStockBatch(
          medicineId: widget.medicine.id,
          batchNo: batchNo,
          expDate: expDate,
          quantity: qty,
          buyPrice: buy,
          sellPrice: sell,
        );
      } else {
        // Sinkronisasi ke Supabase & Backend Apotek
        final res = await ApotekApiService().updateStock({
          'id_obat': widget.medicine.dbId ?? widget.medicine.id,
          'obat_id': widget.medicine.dbId ?? widget.medicine.id,
          'nama_obat': widget.medicine.name,
          'no_batch': batchNo,
          'nomor_batch': batchNo,
          'jumlah': qty,
          'tanggal_kadaluwarsa': expDate,
          'harga_beli': buy,
          'harga_jual': sell,
        });

        if (!mounted) return;
        if (!res.success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res.message.isNotEmpty ? res.message : 'Gagal menyimpan perubahan stok & harga.'),
              backgroundColor: const Color(0xFFDC2626),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        if (qty > 0) {
          widget.medicine.stock += qty;
          widget.medicine.batches.insert(
            0,
            ApotekMedicineBatch(
              batchNo: batchNo,
              qtyText: '$qty ${widget.medicine.stockUnit}',
              expDate: expDate,
              status: 'Tersedia',
            ),
          );
        }
      }

      if (!mounted) return;
      widget.medicine.buyPrice = buy;
      widget.medicine.sellPrice = sell;
      _batchCtrl.text = _generateBatchNo();

      widget.onStockUpdated?.call();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Berhasil menyimpan stok $qty $_selectedUnit & harga ${widget.medicine.name}.'),
          backgroundColor: _darkGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );

      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {});
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingStock = false);
      }
    }
  }

  Widget _buildMedicineImage(String? path) {
    if (path == null || path.isEmpty) {
      return _buildFallbackImage();
    }
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          path,
          width: 58,
          height: 58,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackImage(),
        ),
      );
    }
    final file = File(path);
    if (file.existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(
          file,
          width: 58,
          height: 58,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallbackImage(),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Image.asset(
        path,
        width: 58,
        height: 58,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildFallbackImage(),
      ),
    );
  }

  Widget _buildFallbackImage() {
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        color: const Color(0xFFDCFCE7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF86EFAC)),
      ),
      child: const Center(
        child: Icon(Icons.medication_rounded, size: 30, color: _darkGreen),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final med = widget.medicine;

    return Scaffold(
      backgroundColor: _bgColor,
      body: Stack(
        children: [
          // Background Topography Curves (Screenshot 1 & 2)
          Positioned.fill(
            child: CustomPaint(
              painter: _DetailObatTopographyPainter(),
            ),
          ),

          SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── 1. Top Navigation Bar (Kembali & Notif/Profile Pill) ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Back Pill Button (< Kembali)
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: const Color(0xFF0F172A), width: 1.2),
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
                              const Icon(Icons.arrow_back, size: 16, color: Color(0xFF0F172A)),
                              const SizedBox(width: 6),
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

                      // Action Pill (Bell & Profile)
                      ApotekTopActionPill(
                        onProfileTap: widget.onOpenProfile != null
                            ? () {
                                Navigator.of(context).pop();
                                widget.onOpenProfile!();
                              }
                            : null,
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // ── 2. Screen Title Pill: "Detail Obat" (Screenshot 1) ──
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 8),
                      decoration: BoxDecoration(
                        color: _darkGreen,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: _darkGreen.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Text(
                        'Detail Obat',
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── 3. Medicine Header Card (Screenshot 1) ──
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _buildMedicineImage(med.imagePath),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                med.name,
                                style: GoogleFonts.inter(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Stok: ${med.stock} ${med.stockUnit}',
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF065A37),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Jual: ${_formatRupiah(med.sellPrice)} • Beli: ${_formatRupiah(med.buyPrice)}',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: _darkGreen,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            med.form,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ── 4. Section: Edit Harga Obat ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Edit Harga Obat',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Harga',
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Form(
                      key: _priceFormKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildFieldLabel('Harga Beli Satuan'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _buyPriceCtrl,
                            keyboardType: TextInputType.number,
                            style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF0F172A)),
                            decoration: _buildInputDecoration(hint: 'Rp. 3.500'),
                            validator: _validatePrice,
                          ),
                          const SizedBox(height: 14),
                          _buildFieldLabel('Harga Jual Satuan'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _sellPriceCtrl,
                            keyboardType: TextInputType.number,
                            style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF0F172A)),
                            decoration: _buildInputDecoration(hint: 'Rp. 5.000'),
                            validator: _validatePrice,
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _darkGreen,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _isSavingPrice || _isSavingStock ? null : _savePriceOnly,
                              child: _isSavingPrice
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                                    )
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.edit_outlined, size: 19, color: Colors.white),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            'Simpan Perubahan Harga',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ── 5. Section: Rincian Tambah Stok (Screenshot 1) ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Rincian Tambah Stok',
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: _darkGreen,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Batch Masuk',
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. Nomor Batch Baru (Paling Atas - Otomatis Terisi & Terkunci by Sistem)
                          _buildFieldLabel('Nomor Batch Baru'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _batchCtrl,
                            readOnly: true,
                            enableInteractiveSelection: false,
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF334155),
                            ),
                            decoration: _buildInputDecoration(
                              hint: 'BATCH-2026-N01',
                              prefixIcon: const Icon(Icons.tag_rounded, size: 20, color: Color(0xFF64748B)),
                              suffixIcon: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.lock_rounded, size: 14, color: Color(0xFF64748B)),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Sistem',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF64748B),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                ],
                              ),
                              readOnly: true,
                            ),
                          ),

                          const SizedBox(height: 14),

                          // 2. Jumlah Tambahan*
                          _buildFieldLabel('Jumlah Tambahan'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _qtyCtrl,
                            keyboardType: TextInputType.number,
                            style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF0F172A)),
                            decoration: _buildInputDecoration(hint: '50'),
                            validator: (v) => (v == null || v.isEmpty) ? 'Wajib diisi' : null,
                          ),

                          const SizedBox(height: 14),

                          // 3. Satuan*
                          _buildFieldLabel('Satuan'),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            value: _selectedUnit,
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748B)),
                            decoration: _buildInputDecoration(hint: 'Pilih Satuan'),
                            style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF0F172A)),
                            items: {
                              'Tablet',
                              'Strip',
                              'Box',
                              'Botol',
                              'Kapsul',
                              'Kaplet',
                              'Vial',
                              'Ampul',
                              'Tube',
                              'Sachet',
                              _selectedUnit,
                            }.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                            onChanged: (val) {
                              if (val != null) setState(() => _selectedUnit = val);
                            },
                          ),

                          const SizedBox(height: 14),

                          // 4. Tanggal Kadaluwarsa Batch Baru*
                          _buildFieldLabel('Tanggal Kadaluwarsa Batch Baru'),
                          const SizedBox(height: 6),
                          GestureDetector(
                            onTap: _pickExpDate,
                            child: AbsorbPointer(
                              child: TextFormField(
                                controller: _expCtrl,
                                style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF0F172A)),
                                decoration: _buildInputDecoration(
                                  hint: 'Pilih Tanggal',
                                  prefixIcon: const Icon(Icons.calendar_today_outlined, size: 18, color: Color(0xFF0F172A)),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 20),

                          // Tombol Simpan Tambahan Stok (Screenshot 1)
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _buttonDarkGreen,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _isSavingPrice || _isSavingStock ? null : _saveStockIncrement,
                              child: _isSavingStock
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                                    )
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.save_outlined, size: 20, color: Colors.white),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            'Simpan Tambahan Stok',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.inter(fontSize: 14.5, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ── 5. Section: Riwayat Batch Terakhir (Screenshot 2) ──
                  Text(
                    'Riwayat Batch Terakhir',
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 10),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: med.batches.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'Belum ada riwayat batch untuk obat ini.',
                                style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF64748B)),
                              ),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (int i = 0; i < med.batches.length; i++) ...[
                                if (i > 0) const SizedBox(height: 18),
                                _buildBatchRow(med.batches[i]),
                              ],
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return RichText(
      text: TextSpan(
        text: label,
        style: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF0F172A),
        ),
        children: const [
          TextSpan(
            text: '*',
            style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  InputDecoration _buildInputDecoration({
    required String hint,
    Widget? prefixIcon,
    Widget? suffixIcon,
    bool readOnly = false,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(fontSize: 13.5, color: const Color(0xFF94A3B8)),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: readOnly ? const Color(0xFFF1F5F9) : const Color(0xFFF8FAF9),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: readOnly ? const Color(0xFFE2E8F0) : _darkGreen,
          width: 1.3,
        ),
      ),
    );
  }

  Widget _buildBatchRow(ApotekMedicineBatch batch) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                batch.batchNo,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: _darkGreen,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                batch.status,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          batch.qtyText,
          style: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Exp: ${batch.expDate}',
          style: GoogleFonts.inter(
            fontSize: 12.5,
            color: const Color(0xFF64748B),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// COMPOSITE PRESCRIPTION SQUARE ICON (Clipboard + Pill + Pen in Screenshot 1)
// ─────────────────────────────────────────────────────────────────────────────

class _DetailPrescriptionSquareIcon extends StatelessWidget {
  final double size;
  final Color color;

  const _DetailPrescriptionSquareIcon({
    this.size = 32,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Clipboard outline
          Positioned(
            left: 1,
            top: 1,
            child: Icon(
              Icons.assignment_outlined,
              size: size * 0.92,
              color: color,
            ),
          ),
          // Pill symbol in center
          Positioned(
            left: size * 0.22,
            top: size * 0.32,
            child: Transform.rotate(
              angle: -0.7,
              child: Icon(
                Icons.medication_rounded,
                size: size * 0.38,
                color: color,
              ),
            ),
          ),
          // Small pen symbol at bottom right
          Positioned(
            right: 0,
            bottom: 0,
            child: Icon(
              Icons.edit,
              size: size * 0.36,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TOPOGRAPHY CURVE PAINTER FOR OBAT DETAIL
// ─────────────────────────────────────────────────────────────────────────────

class _DetailObatTopographyPainter extends CustomPainter {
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
