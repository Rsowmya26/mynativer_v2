// lib/screens/expenses/SupplierLedgerScreen.dart
//
// UI restyled to match ExpenseReportScreen (blue theme):
//   • White app bar with gradient icon badge + bold title
//   • From / To date boxes with ‹ › arrows (auto-apply on change)
//   • Supplier search box in the same style
//   • Summary tiles: Total Suppliers / Net Balance / Total Bills / Total Payments
//   • One white card per supplier: avatar (first letter), name, ID (first 5 chars hidden),
//     then Opening / Bills / Payments / Closing values
//   • White background everywhere
//   • Compact spacing, floating supplier dropdown (overlay – no layout shift)
//   • App bar: Excel + PDF download -> Downloads/MyNativer/
//     file name: supplier_ledger_<from>_<to>.xlsx / .pdf
//
// API (unchanged): get_suppliers_list, supplier_ledger
//
// pubspec.yaml needs:
//   excel: ^4.0.6
//   pdf: ^3.11.1
//   path_provider: ^2.1.4
//   permission_handler: ^11.3.1

import 'dart:io';

import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:permission_handler/permission_handler.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

// ─── Design Tokens (same as ExpenseReportScreen) ──────────────────────────
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB);
const Color _kSuccess = Color(0xFF16A34A);
const Color _kDanger = Color(0xFFDC2626);
const Color _kAccentBg = Color(0xFFEFF6FF);
const Color _kLabel = Color(0xFF475467);

const Color _kNeutralTint = Color(0xFFF8FAFC);
const Color _kNeutralLine = Color(0xFFE2E8F0);
const Color _kDebitTint = Color(0xFFFEF2F2);
const Color _kDebitLine = Color(0xFFFECACA);
const Color _kCreditTint = Color(0xFFF0FDF4);
const Color _kCreditLine = Color(0xFFBBF7D0);

// Minimum date: 2025-03-30
final DateTime _kMinDate = DateTime(2025, 3, 30);

// ─────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────
class SupplierOption {
  final String userId;
  final String firstName;
  final String lastName;
  const SupplierOption({
    required this.userId,
    required this.firstName,
    required this.lastName,
  });

  factory SupplierOption.fromJson(Map<String, dynamic> j) => SupplierOption(
    userId: j['user_id']?.toString() ?? '',
    firstName: j['first_name']?.toString() ?? '',
    lastName: j['last_name']?.toString() ?? '',
  );

  /// First 5 characters of the user id are hidden.
  String get shortId => userId.length > 5 ? userId.substring(5) : userId;

  /// Dropdown label: Name (id)
  String get display {
    final name = '$firstName${lastName.isNotEmpty ? ' $lastName' : ''}'.trim();
    if (name.isEmpty) return shortId;
    return shortId.isEmpty ? name : '$name ($shortId)';
  }
}

class SupplierLedgerRow {
  final String supplierId;
  final String supplierName;
  final double periodOpeningBalance;
  final double totalBills;
  final double totalPayments;
  final double closingBalance;

  SupplierLedgerRow({
    required this.supplierId,
    required this.supplierName,
    required this.periodOpeningBalance,
    required this.totalBills,
    required this.totalPayments,
    required this.closingBalance,
  });

  factory SupplierLedgerRow.fromJson(Map<String, dynamic> j) {
    return SupplierLedgerRow(
      supplierId: j['supplier_id']?.toString() ?? '',
      supplierName: j['supplier_name']?.toString() ?? '',
      periodOpeningBalance: _parseNum(j['period_opening_balance']),
      totalBills: _parseNum(j['total_bills']),
      totalPayments: _parseNum(j['total_payments']),
      closingBalance: _parseNum(j['closing_balance']),
    );
  }
}

double _parseNum(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final s = v.toString().replaceAll(',', '').trim();
  return double.tryParse(s) ?? 0;
}

// ─────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────
class SupplierLedgerScreen extends StatefulWidget {
  const SupplierLedgerScreen({super.key});

  @override
  State<SupplierLedgerScreen> createState() => _SupplierLedgerScreenState();
}

class _SupplierLedgerScreenState extends State<SupplierLedgerScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Accounts';

  @override
  String getAnalyticsPageName() => 'SupplierLedger';

  final _api = ApiService();

  // Filters
  late DateTime _fromDate;
  late DateTime _toDate;
  String _supplierId = '';
  List<SupplierOption> _suppliers = [];
  bool _suppliersLoading = false;
  final _supplierSearchCtrl = TextEditingController();
  String _supplierSearchQuery = '';
  final _supplierFocus = FocusNode();
  final _supplierLink = LayerLink();
  final _supplierFieldKey = GlobalKey();
  OverlayEntry? _supplierDropdown;
  bool _exporting = false;

  // Data
  List<SupplierLedgerRow> _rows = [];
  bool _loading = true;
  String? _error;
  int _requestId = 0; // guards against out-of-order responses

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _fromDate = DateTime(now.year, now.month, 1);
    _toDate = now;
    _loadSuppliers();
    _loadLedger();
  }

  @override
  void dispose() {
    _removeSupplierDropdownEntry();
    _supplierFocus.dispose();
    _supplierSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSuppliers() async {
    setState(() => _suppliersLoading = true);
    try {
      final data = await _api.callApi(
        requestTag: 'get_suppliers_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      final raw =
          (content['supplier'] as List? ?? [])
              .whereType<Map<String, dynamic>>();
      final list =
          raw.map(SupplierOption.fromJson).toList()..sort((a, b) {
            final na = '${a.firstName} ${a.lastName}'.trim().toLowerCase();
            final nb = '${b.firstName} ${b.lastName}'.trim().toLowerCase();
            return na.compareTo(nb);
          });
      if (!mounted) return;
      setState(() {
        _suppliers = list;
        _suppliersLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _suppliersLoading = false);
      _showAlert('Failed to load suppliers: $e', isError: true);
    }
  }

  Future<void> _loadLedger() async {
    if (_dateOnly(_fromDate).isBefore(_kMinDate) ||
        _dateOnly(_toDate).isBefore(_kMinDate)) {
      _showAlert('Dates cannot be before 30 Mar 2025', isError: true);
      return;
    }
    if (_dateOnly(_fromDate).isAfter(_dateOnly(_toDate))) {
      _showAlert('From date cannot be after to date', isError: true);
      return;
    }

    final reqId = ++_requestId;

    setState(() {
      _loading = true;
      _error = null;
      _rows = [];
    });

    try {
      final vcon = <String, dynamic>{
        'from_date': _formatIso(_fromDate),
        'to_date': _formatIso(_toDate),
      };
      if (_supplierId.isNotEmpty) vcon['supplier_id'] = _supplierId;

      final data = await _api.callApi(
        requestTag: 'supplier_ledger',
        vcon: vcon,
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to load');
      }

      final apiData = content['data'] as Map<String, dynamic>? ?? {};
      final rawList =
          (apiData['supplier_ledgers'] as List? ?? [])
              .whereType<Map<String, dynamic>>();

      final rows =
          rawList
              .map(SupplierLedgerRow.fromJson)
              .where(
                (r) => r.supplierId.isNotEmpty || r.supplierName.isNotEmpty,
              )
              .toList();

      if (!mounted || reqId != _requestId) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────
  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  String _formatIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Display format for the date boxes: 23 Feb 26
  String _fmtDisplay(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final yy = (d.year % 100).toString().padLeft(2, '0');
    return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} $yy';
  }

  /// Indian digit grouping with 2 decimals: 1234567.5 -> 12,34,567.50
  String _num(double v) {
    final neg = v < 0;
    final parts = v.abs().toStringAsFixed(2).split('.');
    final digits = parts[0];
    String grouped;
    if (digits.length <= 3) {
      grouped = digits;
    } else {
      final last3 = digits.substring(digits.length - 3);
      var rest = digits.substring(0, digits.length - 3);
      final buf = <String>[];
      while (rest.length > 2) {
        buf.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) buf.insert(0, rest);
      grouped = '${buf.join(',')},$last3';
    }
    return '${neg ? '-' : ''}$grouped.${parts[1]}';
  }

  void _showAlert(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _kDanger : _kSuccess,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// Step a date by [days] (‹ / › arrows) and keep From ≤ To.
  void _shiftDate({required bool isFrom, required int days}) {
    final today = _dateOnly(DateTime.now());
    final current = _dateOnly(isFrom ? _fromDate : _toDate);
    final next = current.add(Duration(days: days));
    if (next.isAfter(today) || next.isBefore(_kMinDate)) return;
    setState(() {
      if (isFrom) {
        _fromDate = next;
        if (_dateOnly(_toDate).isBefore(next)) _toDate = next;
      } else {
        _toDate = next;
        if (_dateOnly(_fromDate).isAfter(next)) _fromDate = next;
      }
    });
    _loadLedger();
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final today = _dateOnly(DateTime.now());
    final initial = _dateOnly(isFrom ? _fromDate : _toDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(_kMinDate) ? _kMinDate : initial,
      firstDate: _kMinDate,
      lastDate: today,
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _kPrimary,
                onPrimary: Colors.white,
                onSurface: _kInk,
              ),
            ),
            child: child!,
          ),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_dateOnly(_toDate).isBefore(_dateOnly(picked))) _toDate = picked;
      } else {
        _toDate = picked;
        if (_dateOnly(_fromDate).isAfter(_dateOnly(picked))) _fromDate = picked;
      }
    });
    _loadLedger();
  }

  Color _balanceColor(double v) =>
      v > 0 ? _kSuccess : (v < 0 ? _kDanger : _kSubtext);

  /// Hides the first 5 characters of the user id (shown on cards / exports).
  String _shortId(String id) => id.length > 5 ? id.substring(5) : id;

  String get _selectedSupplierLabel =>
      _supplierId.isEmpty
          ? 'All Suppliers'
          : _suppliers
              .firstWhere(
                (s) => s.userId == _supplierId,
                orElse:
                    () => SupplierOption(
                      userId: _supplierId,
                      firstName: '',
                      lastName: '',
                    ),
              )
              .display;

  // ─────────────────────────────────────────────────────────────────────
  // EXPORT (Excel / PDF) -> Downloads/MyNativer/
  // ─────────────────────────────────────────────────────────────────────
  String get _exportBaseName =>
      'supplier_ledger_${_formatIso(_fromDate)}_${_formatIso(_toDate)}';

  Future<void> _export({required bool asPdf}) async {
    if (_exporting) return;
    if (_loading || _rows.isEmpty) {
      _showAlert('No data to export', isError: true);
      return;
    }
    setState(() => _exporting = true);
    try {
      final bytes = asPdf ? await _buildPdf() : _buildExcel();
      final fileName = '$_exportBaseName.${asPdf ? 'pdf' : 'xlsx'}';
      final path = await _saveToDownloads(fileName, bytes);
      _showAlert('Saved: $path');
    } catch (e) {
      _showAlert('Export failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// Writes into <Downloads>/MyNativer (creates the folder if missing).
  Future<String> _saveToDownloads(String fileName, List<int> bytes) async {
    Future<String> write() async {
      Directory base;
      if (Platform.isAndroid) {
        base = Directory('/storage/emulated/0/Download');
      } else {
        try {
          base =
              (await getDownloadsDirectory()) ??
              await getApplicationDocumentsDirectory();
        } catch (_) {
          base = await getApplicationDocumentsDirectory();
        }
      }
      final dir = Directory('${base.path}/MyNativer');
      if (!await dir.exists()) await dir.create(recursive: true);
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    }

    try {
      return await write();
    } on FileSystemException {
      // Older Android versions need the storage permission
      if (Platform.isAndroid) {
        final st = await Permission.storage.request();
        if (st.isGranted) return await write();
        throw Exception('Storage permission denied');
      }
      rethrow;
    }
  }

  List<int> _buildExcel() {
    final excel = xl.Excel.createExcel();
    const sheetName = 'Supplier Ledger';
    excel.rename(excel.getDefaultSheet() ?? 'Sheet1', sheetName);
    final sheet = excel[sheetName];

    final titleStyle = xl.CellStyle(bold: true, fontSize: 14);
    final headStyle = xl.CellStyle(
      bold: true,
      fontColorHex: xl.ExcelColor.white,
      backgroundColorHex: xl.ExcelColor.fromHexString('#2563EB'),
      horizontalAlign: xl.HorizontalAlign.Center,
    );
    final textStyle = xl.CellStyle();
    final numStyle = xl.CellStyle(numberFormat: xl.NumFormat.standard_2);
    final totalTextStyle = xl.CellStyle(bold: true);
    final totalNumStyle = xl.CellStyle(
      bold: true,
      numberFormat: xl.NumFormat.standard_2,
    );

    void put(int col, int row, xl.CellValue v, xl.CellStyle style) {
      final c = sheet.cell(
        xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
      );
      c.value = v;
      c.cellStyle = style;
    }

    put(0, 0, xl.TextCellValue('Supplier Ledger'), titleStyle);
    put(
      0,
      1,
      xl.TextCellValue(
        'Period: ${_fmtDisplay(_fromDate)} to ${_fmtDisplay(_toDate)}',
      ),
      textStyle,
    );
    put(0, 2, xl.TextCellValue('Supplier: $_selectedSupplierLabel'), textStyle);

    const headers = [
      'Supplier ID',
      'Supplier Name',
      'Opening',
      'Bills',
      'Payments',
      'Closing',
    ];
    const headerRow = 4;
    for (var i = 0; i < headers.length; i++) {
      put(i, headerRow, xl.TextCellValue(headers[i]), headStyle);
    }

    double tOpen = 0, tBills = 0, tPay = 0, tClose = 0;
    var row = headerRow + 1;
    for (final r in _rows) {
      put(0, row, xl.TextCellValue(_shortId(r.supplierId)), textStyle);
      put(1, row, xl.TextCellValue(r.supplierName), textStyle);
      put(2, row, xl.DoubleCellValue(r.periodOpeningBalance), numStyle);
      put(3, row, xl.DoubleCellValue(r.totalBills), numStyle);
      put(4, row, xl.DoubleCellValue(r.totalPayments), numStyle);
      put(5, row, xl.DoubleCellValue(r.closingBalance), numStyle);
      tOpen += r.periodOpeningBalance;
      tBills += r.totalBills;
      tPay += r.totalPayments;
      tClose += r.closingBalance;
      row++;
    }
    put(0, row, xl.TextCellValue(''), totalTextStyle);
    put(1, row, xl.TextCellValue('TOTAL'), totalTextStyle);
    put(2, row, xl.DoubleCellValue(tOpen), totalNumStyle);
    put(3, row, xl.DoubleCellValue(tBills), totalNumStyle);
    put(4, row, xl.DoubleCellValue(tPay), totalNumStyle);
    put(5, row, xl.DoubleCellValue(tClose), totalNumStyle);

    sheet.setColumnWidth(0, 18);
    sheet.setColumnWidth(1, 32);
    for (var c = 2; c <= 5; c++) {
      sheet.setColumnWidth(c, 16);
    }

    final out = excel.encode();
    if (out == null) throw Exception('Could not create Excel file');
    return out;
  }

  Future<List<int>> _buildPdf() async {
    final doc = pw.Document();
    final blue = pdf.PdfColor.fromHex('#2563EB');
    final line = pdf.PdfColor.fromHex('#E8ECF2');
    final grey = pdf.PdfColor.fromHex('#7A849A');

    pw.Widget cell(
      String t, {
      bool bold = false,
      bool right = false,
      pdf.PdfColor? color,
    }) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        t,
        textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: 9,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color,
        ),
      ),
    );

    double tOpen = 0, tBills = 0, tPay = 0, tClose = 0;
    final dataRows = <pw.TableRow>[];
    for (final r in _rows) {
      tOpen += r.periodOpeningBalance;
      tBills += r.totalBills;
      tPay += r.totalPayments;
      tClose += r.closingBalance;
      dataRows.add(
        pw.TableRow(
          children: [
            cell(_shortId(r.supplierId)),
            cell(r.supplierName),
            cell(_num(r.periodOpeningBalance), right: true),
            cell(_num(r.totalBills), right: true),
            cell(_num(r.totalPayments), right: true),
            cell(_num(r.closingBalance), right: true),
          ],
        ),
      );
    }

    final headerRow = pw.TableRow(
      repeat: true,
      decoration: pw.BoxDecoration(color: blue),
      children: [
        for (final h in const [
          'Supplier ID',
          'Supplier Name',
          'Opening',
          'Bills',
          'Payments',
          'Closing',
        ])
          cell(
            h,
            bold: true,
            color: pdf.PdfColors.white,
            right: h != 'Supplier ID' && h != 'Supplier Name',
          ),
      ],
    );

    final totalRow = pw.TableRow(
      decoration: pw.BoxDecoration(color: pdf.PdfColor.fromHex('#F8FAFC')),
      children: [
        cell(''),
        cell('TOTAL', bold: true),
        cell(_num(tOpen), bold: true, right: true),
        cell(_num(tBills), bold: true, right: true),
        cell(_num(tPay), bold: true, right: true),
        cell(_num(tClose), bold: true, right: true),
      ],
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: pdf.PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer:
            (ctx) => pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: pw.TextStyle(fontSize: 8, color: grey),
              ),
            ),
        build:
            (ctx) => [
              pw.Text(
                'Supplier Ledger',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Period: ${_fmtDisplay(_fromDate)} to ${_fmtDisplay(_toDate)}',
                style: pw.TextStyle(fontSize: 10, color: grey),
              ),
              pw.Text(
                'Supplier: $_selectedSupplierLabel   |   Amounts in INR',
                style: pw.TextStyle(fontSize: 10, color: grey),
              ),
              pw.SizedBox(height: 12),
              pw.Table(
                border: pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: line, width: 0.6),
                  bottom: pw.BorderSide(color: line, width: 0.6),
                ),
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.4),
                  1: pw.FlexColumnWidth(2.6),
                  2: pw.FlexColumnWidth(1.6),
                  3: pw.FlexColumnWidth(1.6),
                  4: pw.FlexColumnWidth(1.6),
                  5: pw.FlexColumnWidth(1.6),
                },
                children: [headerRow, ...dataRows, totalRow],
              ),
            ],
      ),
    );
    return doc.save();
  }

  // ─────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kWhite,
      appBar: _buildAppBar(),
      body: Column(
        children: [_buildFilterBar(), Expanded(child: _buildBody())],
      ),
    );
  }

  AppBar _buildAppBar() => AppBar(
    backgroundColor: _kWhite,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _kBorder,
    surfaceTintColor: Colors.transparent,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
      onPressed: () => Navigator.pop(context),
    ),
    title: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(
            Icons.receipt_long_rounded,
            size: 17,
            color: _kWhite,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'Supplier Ledger',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.3,
          ),
        ),
      ],
    ),
    actions:
        _exporting
            ? const [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _kPrimary,
                    ),
                  ),
                ),
              ),
            ]
            : [
              _exportButton(
                icon: Icons.table_chart_rounded,
                color: _kSuccess,
                tooltip: 'Download Excel',
                asPdf: false,
              ),
              _exportButton(
                icon: Icons.picture_as_pdf_rounded,
                color: _kDanger,
                tooltip: 'Download PDF',
                asPdf: true,
              ),
              const SizedBox(width: 4),
            ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  Widget _exportButton({
    required IconData icon,
    required Color color,
    required String tooltip,
    required bool asPdf,
  }) {
    final enabled = !_loading && _rows.isNotEmpty;
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      icon: Icon(
        icon,
        size: 22,
        color: enabled ? color : _kSubtext.withOpacity(0.4),
      ),
      onPressed: enabled ? () => _export(asPdf: asPdf) : null,
    );
  }

  // ── Filter bar (From / To date + Supplier) ──────────────────────────
  Widget _buildFilterBar() {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildDateField(true)),
              const SizedBox(width: 8),
              Expanded(child: _buildDateField(false)),
            ],
          ),
          const SizedBox(height: 8),
          _buildSupplierField(),
        ],
      ),
    );
  }

  Widget _buildDateField(bool isFrom) {
    final date = isFrom ? _fromDate : _toDate;
    final today = _dateOnly(DateTime.now());
    final canPrev = _dateOnly(date).isAfter(_kMinDate);
    final canNext = _dateOnly(date).isBefore(today);

    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: _kWhite,
        border: Border.all(color: _kBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          _dateArrow(
            icon: Icons.chevron_left_rounded,
            enabled: canPrev,
            onTap: () => _shiftDate(isFrom: isFrom, days: -1),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _pickDate(isFrom: isFrom),
              child: Center(
                child: Text(
                  _fmtDisplay(date),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _kInk,
                  ),
                ),
              ),
            ),
          ),
          _dateArrow(
            icon: Icons.chevron_right_rounded,
            enabled: canNext,
            onTap: () => _shiftDate(isFrom: isFrom, days: 1),
          ),
        ],
      ),
    );
  }

  Widget _dateArrow({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: SizedBox(
        width: 30,
        height: 40,
        child: Icon(
          icon,
          size: 24,
          color: enabled ? _kPrimary : _kSubtext.withOpacity(0.5),
        ),
      ),
    );
  }

  // ── Supplier field + floating dropdown ──────────────────────────────────
  // The list is shown in an Overlay, so it floats ABOVE the content below
  // and never pushes the summary tiles / cards down.
  Widget _buildSupplierField() {
    return CompositedTransformTarget(
      link: _supplierLink,
      child: Container(
        key: _supplierFieldKey,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _kWhite,
          border: Border.all(color: _kBorder),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            _suppliersLoading
                ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: _kPrimary,
                  ),
                )
                : const Icon(
                  Icons.person_search_rounded,
                  size: 18,
                  color: _kPrimary,
                ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _supplierSearchCtrl,
                focusNode: _supplierFocus,
                onTap: _openSupplierDropdown,
                onTapOutside:
                    (_) {}, // closing is handled by the overlay barrier
                onChanged: (v) {
                  _supplierSearchQuery = v;
                  _openSupplierDropdown();
                },
                style: const TextStyle(fontSize: 13, color: _kInk),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: _selectedSupplierLabel,
                  hintStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _kInk,
                  ),
                ),
              ),
            ),
            if (_supplierId.isNotEmpty)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() => _supplierId = '');
                  _closeSupplierDropdown();
                  _loadLedger();
                },
                child: const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(Icons.close_rounded, size: 18, color: _kSubtext),
                ),
              )
            else
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_supplierDropdown != null) {
                    _closeSupplierDropdown();
                  } else {
                    _supplierFocus.requestFocus();
                    _openSupplierDropdown();
                  }
                },
                child: const Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 22,
                  color: _kSubtext,
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _openSupplierDropdown() {
    if (_supplierDropdown != null) {
      _supplierDropdown!.markNeedsBuild();
      return;
    }
    _supplierDropdown = OverlayEntry(builder: _buildSupplierDropdown);
    Overlay.of(context).insert(_supplierDropdown!);
  }

  /// Removes the overlay only (safe to call from dispose).
  void _removeSupplierDropdownEntry() {
    _supplierDropdown?.remove();
    _supplierDropdown?.dispose();
    _supplierDropdown = null;
  }

  void _closeSupplierDropdown() {
    _removeSupplierDropdownEntry();
    _supplierSearchQuery = '';
    _supplierSearchCtrl.clear();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  Widget _buildSupplierDropdown(BuildContext ctx) {
    final box =
        _supplierFieldKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return const SizedBox.shrink();

    final size = box.size;
    final fieldBottom = box.localToGlobal(Offset.zero).dy + size.height;
    final mq = MediaQuery.of(ctx);
    final available = mq.size.height - mq.viewInsets.bottom - fieldBottom - 12;
    final maxH = available.clamp(120.0, 300.0).toDouble();

    final q = _supplierSearchQuery.trim().toLowerCase();
    final filtered =
        q.isEmpty
            ? _suppliers
            : _suppliers
                .where(
                  (s) =>
                      s.display.toLowerCase().contains(q) ||
                      s.userId.toLowerCase().contains(q),
                )
                .toList();

    return Stack(
      children: [
        // Tap anywhere outside the list to close it
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _closeSupplierDropdown,
          ),
        ),
        CompositedTransformFollower(
          link: _supplierLink,
          showWhenUnlinked: false,
          offset: Offset(0, size.height + 4),
          child: SizedBox(
            width: size.width,
            child: Material(
              color: _kWhite,
              elevation: 6,
              shadowColor: Colors.black26,
              surfaceTintColor: Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxH),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    _supplierTile('', 'All Suppliers'),
                    if (filtered.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(14),
                        child: Text(
                          'No suppliers found',
                          style: TextStyle(fontSize: 12, color: _kSubtext),
                        ),
                      )
                    else
                      ...filtered.map(
                        (s) => _supplierTile(s.userId, s.display),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _supplierTile(String id, String label) {
    final selected = id == _supplierId;
    return InkWell(
      onTap: () {
        setState(() => _supplierId = id);
        _closeSupplierDropdown();
        _loadLedger();
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        color: selected ? _kAccentBg : _kWhite,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? _kPrimary : _kInk,
          ),
        ),
      ),
    );
  }

  // ── Body ────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: _kSubtext.withOpacity(0.6),
              ),
              const SizedBox(height: 16),
              const Text(
                'Something went wrong',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _kInk,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: _kSubtext),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: _loadLedger,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _kPrimary,
                  side: const BorderSide(color: _kPrimary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: _kPrimary,
      onRefresh: _loadLedger,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        children: [
          if (_rows.isNotEmpty) _buildSummaryTiles(),
          _buildSuppliersHeader(),
          if (_rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'No ledger data found for the selected criteria',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: _kSubtext),
              ),
            )
          else
            for (var i = 0; i < _rows.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _buildSupplierCard(_rows[i]),
            ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildSuppliersHeader() => Padding(
    padding: EdgeInsets.fromLTRB(2, _rows.isNotEmpty ? 12 : 2, 2, 6),
    child: Row(
      children: [
        const Expanded(
          child: Text(
            'SUPPLIERS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: _kLabel,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: _kAccentBg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '${_rows.length} ${_rows.length == 1 ? 'supplier' : 'suppliers'}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _kPrimary,
            ),
          ),
        ),
      ],
    ),
  );

  // ── Summary tiles ───────────────────────────────────────────────────────
  Widget _buildSummaryTiles() {
    double totalBills = 0;
    double totalPayments = 0;
    double netBalance = 0;
    for (final r in _rows) {
      totalBills += r.totalBills;
      totalPayments += r.totalPayments;
      netBalance += r.closingBalance;
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildTile(
                label: 'Total Suppliers',
                value: '${_rows.length}',
                bg: _kNeutralTint,
                border: _kNeutralLine,
                labelColor: _kLabel,
                valueColor: _kInk,
                isCount: true,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildTile(
                label: 'Net Balance',
                value: _num(netBalance),
                bg: _kPrimary,
                border: _kPrimary,
                labelColor: const Color(0xFFDCE8FF),
                valueColor: _kWhite,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildTile(
                label: 'Total Bills',
                value: _num(totalBills),
                bg: _kDebitTint,
                border: _kDebitLine,
                labelColor: _kLabel,
                valueColor: _kDanger,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildTile(
                label: 'Total Payments',
                value: _num(totalPayments),
                bg: _kCreditTint,
                border: _kCreditLine,
                labelColor: _kLabel,
                valueColor: _kSuccess,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTile({
    required String label,
    required String value,
    required Color bg,
    required Color border,
    required Color labelColor,
    required Color valueColor,
    bool isCount = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: labelColor,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child:
                isCount
                    ? Text(
                      value,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: valueColor,
                      ),
                    )
                    : _rupeeText(value, size: 18, color: valueColor),
          ),
        ],
      ),
    );
  }

  /// Small ₹ symbol, a gap, then the value (all on one line).
  Widget _rupeeText(String text, {required double size, required Color color}) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '₹',
            style: TextStyle(
              fontSize: size * 0.6,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const WidgetSpan(child: SizedBox(width: 5)),
          TextSpan(
            text: text,
            style: TextStyle(
              fontSize: size,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
      maxLines: 1,
    );
  }

  // ── One white card per supplier ────────────────────────────────────────
  // Avatar (first letter) + name + ID, then Opening / Bills / Payments / Closing
  Widget _buildSupplierCard(SupplierLedgerRow r) {
    final name = r.supplierName.trim().isEmpty ? 'N/A' : r.supplierName.trim();
    final id = _shortId(r.supplierId); // first 5 chars hidden
    final letter = name == 'N/A' ? '?' : name.substring(0, 1).toUpperCase();

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: _kAccentBg,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  letter,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _kPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _kInk,
                      ),
                    ),
                    if (id.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        id,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _kSubtext,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(height: 1, color: _kBorder),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _stat('Opening', r.periodOpeningBalance, _kInk)),
              Expanded(child: _stat('Bills', r.totalBills, _kDanger)),
              Expanded(child: _stat('Payments', r.totalPayments, _kSuccess)),
              Expanded(
                child: _stat(
                  'Closing',
                  r.closingBalance.abs(),
                  _balanceColor(r.closingBalance),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, double value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: _kSubtext,
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: _rupeeText(_num(value), size: 13, color: color),
        ),
      ],
    );
  }
}
