// lib/screens/supplierbill/downloadsupplierbill.dart
//
// Flutter port of DownloadBill.php — read-only supplier bill viewer + PDF
// export, grouped per supplier → product type → AM/PM side-by-side tables.
//
// API:
//   SUPPLIERS → redir.request = "get_suppliers_list"
//   BILLS     → redir.request = "download_supplier_bill"
//               vcon: { from_date, to_date, supplier_id, session, milk }
//
// PDF: mirrors the web page — per-supplier breakdown (Regular/Buffalo qty +
// amount), per-page watermark + report ID, and a final Summary page.

import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
// Ensure this path matches your project
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

// ─── Design tokens (same palette as the rest of the module) ────────────────
const Color _kBg = Color(0xFFF5F7FB);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kPrimary = Color(0xFF4F46E5);
const Color _kPrimaryDeep = Color(0xFF4338CA);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kAmHeader = Color(0xFF10B981); // green
const Color _kPmHeader = Color(0xFFF59E0B); // amber
const Color _kRegularHeader = Color(0xFF3B82F6);
const Color _kBuffaloHeader = Color(0xFFF59E0B);

// ─────────────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────────────
double _parseNum(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final s = v.toString().replaceAll(',', '').trim();
  if (s.isEmpty) return 0;
  return double.tryParse(s) ?? 0;
}

String _fmtNum(double v, {int dec = 2}) => v.toStringAsFixed(dec);

String _fmtDateIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _displayDate(DateTime d) {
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
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

String _formatDisplayDate(String dateStr) {
  if (dateStr.trim().isEmpty) return 'N/A';
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(dateStr.trim());
  DateTime? dt;
  if (iso != null) {
    dt = DateTime.tryParse(dateStr.trim());
  } else {
    final parts = dateStr.split('-');
    if (parts.length == 3) {
      dt = DateTime.tryParse('${parts[2]}-${parts[1]}-${parts[0]}');
    }
  }
  if (dt == null) return dateStr;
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
  return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
}

/// Same "SBxxxxxxxxRND" format as the PHP `generateReportId()`.
String _generateReportId() {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final ts =
      DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase();
  final rand = StringBuffer();
  for (int i = 0; i < 4; i++) {
    rand.write(chars[(DateTime.now().microsecond + i * 7) % chars.length]);
  }
  return 'SB$ts$rand';
}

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

  String get display =>
      '$userId - $firstName${lastName.isNotEmpty ? ' $lastName' : ''}';
}

class BillRow {
  final String supplierId;
  final String supplierName;
  final String productName;
  final String date; // yyyy-mm-dd
  final String session; // AM | PM
  final double quantity;
  final double rate;
  final double price;
  final String? fat;
  final String? snf;
  final String? degree;
  final String? wc;
  final String? clr;
  final bool billGenerationComplete;

  const BillRow({
    required this.supplierId,
    required this.supplierName,
    required this.productName,
    required this.date,
    required this.session,
    required this.quantity,
    required this.rate,
    required this.price,
    this.fat,
    this.snf,
    this.degree,
    this.wc,
    this.clr,
    required this.billGenerationComplete,
  });

  factory BillRow.fromJson(Map<String, dynamic> j) => BillRow(
    supplierId: j['supplier_id']?.toString() ?? '',
    supplierName: j['supplier_name']?.toString() ?? '',
    productName: j['product_name']?.toString() ?? 'Unknown',
    date: j['date']?.toString() ?? '',
    session: j['session']?.toString() ?? 'AM',
    quantity: _parseNum(j['quantity']),
    rate: _parseNum(j['rate']),
    price: _parseNum(j['price']),
    fat: j['fat']?.toString(),
    snf: j['snf']?.toString(),
    degree: j['degree']?.toString(),
    wc: j['wc']?.toString(),
    clr: j['clr']?.toString(),
    billGenerationComplete:
        j['bill_generation_complete'] == true ||
        j['bill_generation_complete']?.toString() == '1',
  );
}

/// Aggregated numbers shown in the 6 summary cards at the top.
class SummaryData {
  double regularMilkQuantity = 0;
  double regularMilkPrice = 0;
  double buffaloMilkQuantity = 0;
  double buffaloMilkPrice = 0;
  int supplierCount = 0;
  String periodFrom = '';
  String periodTo = '';
}

// ─────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────
class DownloadBillScreen extends StatefulWidget {
  const DownloadBillScreen({super.key});

  @override
  State<DownloadBillScreen> createState() => _DownloadBillScreenState();
}

class _DownloadBillScreenState extends State<DownloadBillScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Accounts';

  @override
  String getAnalyticsPageName() => 'SupplierBillDownload';

  final _api = ApiService();

  // Session
  String _employeeId = '';
  String _employeeName = '';

  // Filters
  DateTime _fromDate = DateTime.now().subtract(const Duration(days: 7));
  DateTime _toDate = DateTime.now();
  String _supplierId = '';
  List<SupplierOption> _suppliers = [];
  final _supplierSearchCtrl = TextEditingController();
  String _supplierSearchQuery = '';
  bool _suppliersLoading = false;
  String _sessionFilter = ''; // '' | 'AM' | 'PM'

  // Data
  List<BillRow> _bills = [];
  SummaryData _summary = SummaryData();

  // UI
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  bool _downloadingPdf = false;
  String? _reportId;

  // Toast
  OverlayEntry? _toastEntry;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    _loadEmployee();
    _loadSuppliers();
  }

  @override
  void dispose() {
    _supplierSearchCtrl.dispose();
    _removeToast();
    super.dispose();
  }

  Future<void> _loadEmployee() async {
    final ctx = await _api.getAuthContext();
    if (!mounted) return;
    setState(() {
      _employeeId = ctx['employee_id'] ?? '';
      _employeeName = ctx['employee_name'] ?? '';
    });
  }

  // ── API: suppliers ─────────────────────────────────────────────────────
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
      _showToast('Failed to load suppliers: $e', _kDanger);
    }
  }

  // ── API: bills (LIST) ──────────────────────────────────────────────────
  Future<void> _loadBills() async {
    if (_fromDate.isAfter(_toDate)) {
      _showToast('From date cannot be greater than to date', _kDanger);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _loaded = false;
      _bills = [];
      _summary = SummaryData();
    });
    try {
      final data = await _api.callApi(
        requestTag: 'download_supplier_bill',
        vcon: {
          'from_date': _fmtDateIso(_fromDate),
          'to_date': _fmtDateIso(_toDate),
          'supplier_id': _supplierId,
          'session': _sessionFilter,
          'milk': true, // page only supports milk
        },
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to load');
      }
      final apiData = content['data'] as Map<String, dynamic>? ?? {};
      final rawBills =
          (apiData['bills'] as List? ?? []).whereType<Map<String, dynamic>>();
      final bills = rawBills.map(BillRow.fromJson).toList();

      // Apply session filter client-side (same as the PHP page).
      final filtered =
          _sessionFilter.isEmpty
              ? bills
              : bills.where((b) => b.session == _sessionFilter).toList();

      final summary = _calculateSummary(apiData, filtered);
      if (!mounted) return;
      setState(() {
        _bills = filtered;
        _summary = summary;
        _loading = false;
        _loaded = true;
      });
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '').toLowerCase();
      if (msg.contains('no record') ||
          msg.contains('not found') ||
          msg.contains('no data')) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _loaded = true;
          _bills = [];
        });
      } else {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _loaded = true;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  SummaryData _calculateSummary(
    Map<String, dynamic> apiData,
    List<BillRow> bills,
  ) {
    final s = SummaryData();
    final ps = apiData['product_summary'] as Map<String, dynamic>?;
    if (ps != null) {
      final reg = ps['regular_milk'] as Map<String, dynamic>?;
      final buf = ps['buffalo_milk'] as Map<String, dynamic>?;
      if (reg != null) {
        s.regularMilkQuantity = _parseNum(reg['total_quantity']);
        s.regularMilkPrice = _parseNum(reg['total_amount']);
      }
      if (buf != null) {
        s.buffaloMilkQuantity = _parseNum(buf['total_quantity']);
        s.buffaloMilkPrice = _parseNum(buf['total_amount']);
      }
    }
    final ov = apiData['overall_summary'] as Map<String, dynamic>?;
    if (ov != null) {
      s.supplierCount =
          int.tryParse(ov['total_suppliers']?.toString() ?? '0') ?? 0;
    } else {
      s.supplierCount = bills.map((b) => b.supplierId).toSet().length;
    }
    final period = apiData['period'] as Map<String, dynamic>?;
    if (period != null) {
      s.periodFrom = period['from_date']?.toString() ?? '';
      s.periodTo = period['to_date']?.toString() ?? '';
    }
    return s;
  }

  // ── Toast ──────────────────────────────────────────────────────────────
  void _showToast(String msg, Color color) {
    if (!mounted) return;
    _removeToast();
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder: (_) => _TopToast(message: msg, color: color),
    );
    _toastEntry = entry;
    overlay.insert(entry);
    _toastTimer = Timer(const Duration(seconds: 2), _removeToast);
  }

  void _removeToast() {
    _toastTimer?.cancel();
    _toastTimer = null;
    _toastEntry?.remove();
    _toastEntry = null;
  }

  // ─────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  _buildFilterCard(),
                  if (_loaded && _error == null && _bills.isNotEmpty) ...[
                    _buildSummaryCards(),
                    _buildDownloadSection(),
                  ],
                  _buildBillsSection(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── App bar ────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _kWhite,
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _kInk, size: 24),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_kPrimary, _kPrimaryDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.download_rounded, size: 18, color: _kWhite),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Supplier Bill Download',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _kInk,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Filter card ────────────────────────────────────────────────────────
  Widget _buildFilterCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.filter_alt_rounded, size: 16, color: _kPrimary),
              SizedBox(width: 6),
              Text(
                'Filter Options',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _dateField('From Date', _fromDate, (d) {
                  setState(() => _fromDate = d);
                }),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _dateField('To Date', _toDate, (d) {
                  setState(() => _toDate = d);
                }),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _fieldLabel('Supplier (Optional)'),
          const SizedBox(height: 4),
          _supplierSearchField(),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('Session'),
                    const SizedBox(height: 4),
                    _sessionDropdown(),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('Bill Type'),
                    const SizedBox(height: 4),
                    _billTypeLocked(),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 42,
                child: ElevatedButton.icon(
                  onPressed: _loading ? null : _loadBills,
                  icon:
                      _loading
                          ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _kWhite,
                            ),
                          )
                          : const Icon(Icons.sync_rounded, size: 16),
                  label: const Text(
                    'Go',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimary,
                    foregroundColor: _kWhite,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fieldLabel(String s) => Text(
    s,
    style: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: _kSubtext,
    ),
  );

  Widget _dateField(
    String label,
    DateTime value,
    ValueChanged<DateTime> onPick,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        const SizedBox(height: 4),
        InkWell(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: value,
              firstDate: DateTime(2020),
              lastDate: DateTime.now(),
            );
            if (picked != null) onPick(picked);
          },
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: _kBg,
              border: Border.all(color: _kBorder),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 14,
                  color: _kPrimary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _displayDate(value),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _sessionDropdown() {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _kBg,
        border: Border.all(color: _kBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: _sessionFilter,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _kInk,
          ),
          items: const [
            DropdownMenuItem(value: '', child: Text('All Sessions')),
            DropdownMenuItem(value: 'AM', child: Text('AM')),
            DropdownMenuItem(value: 'PM', child: Text('PM')),
          ],
          onChanged: (v) => setState(() => _sessionFilter = v ?? ''),
        ),
      ),
    );
  }

  Widget _billTypeLocked() => Container(
    height: 42,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: _kBg,
      border: Border.all(color: _kBorder),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: const [
        Icon(Icons.local_drink_rounded, size: 14, color: _kSuccess),
        SizedBox(width: 6),
        Text(
          'Milk Products',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _kInk,
          ),
        ),
      ],
    ),
  );

  Widget _supplierSearchField() {
    final filtered =
        _supplierSearchQuery.isEmpty
            ? _suppliers
            : _suppliers
                .where(
                  (s) => s.display.toLowerCase().contains(
                    _supplierSearchQuery.toLowerCase(),
                  ),
                )
                .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _kBg,
            border: Border.all(color: _kBorder),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              _suppliersLoading
                  ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: _kPrimary,
                    ),
                  )
                  : const Icon(
                    Icons.person_search_rounded,
                    size: 16,
                    color: _kPrimary,
                  ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _supplierSearchCtrl,
                  onChanged: (v) => setState(() => _supplierSearchQuery = v),
                  style: const TextStyle(fontSize: 12.5, color: _kInk),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText:
                        _supplierId.isEmpty
                            ? 'All Suppliers'
                            : _suppliers
                                .firstWhere(
                                  (s) => s.userId == _supplierId,
                                  orElse:
                                      () => const SupplierOption(
                                        userId: '',
                                        firstName: 'All',
                                        lastName: 'Suppliers',
                                      ),
                                )
                                .display,
                    hintStyle: const TextStyle(
                      fontSize: 12.5,
                      color: _kInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (_supplierId.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _supplierId = '';
                      _supplierSearchCtrl.clear();
                      _supplierSearchQuery = '';
                    });
                  },
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: _kSubtext,
                  ),
                )
              else
                const Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 20,
                  color: _kSubtext,
                ),
            ],
          ),
        ),
        if (_supplierSearchQuery.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            constraints: const BoxConstraints(maxHeight: 180),
            decoration: BoxDecoration(
              color: _kWhite,
              border: Border.all(color: _kBorder),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                _supplierTile('', 'All Suppliers'),
                ...filtered.map((s) => _supplierTile(s.userId, s.display)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _supplierTile(String id, String label) {
    final selected = id == _supplierId;
    return InkWell(
      onTap: () {
        setState(() {
          _supplierId = id;
          _supplierSearchCtrl.text = id.isEmpty ? '' : label;
          _supplierSearchQuery = '';
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        color: selected ? const Color(0xFFEAEEFF) : _kWhite,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? _kPrimary : _kInk,
          ),
        ),
      ),
    );
  }

  // ── Summary cards (6 metrics) ─────────────────────────────────────────
  Widget _buildSummaryCards() {
    final s = _summary;
    final periodLabel =
        s.periodFrom.isNotEmpty && s.periodTo.isNotEmpty
            ? '${_formatDisplayDate(s.periodFrom)} - ${_formatDisplayDate(s.periodTo)}'
            : '${_displayDate(_fromDate)} - ${_displayDate(_toDate)}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: LayoutBuilder(
        builder: (context, c) {
          final cardW = (c.maxWidth - 20) / 3;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _summaryTile(
                width: cardW,
                title: 'Regular Milk Qty',
                value: '${_fmtNum(s.regularMilkQuantity)} L',
                color: _kRegularHeader,
              ),
              _summaryTile(
                width: cardW,
                title: 'Regular Milk Price',
                value: '₹ ${_fmtNum(s.regularMilkPrice)}',
                color: _kRegularHeader,
              ),
              _summaryTile(
                width: cardW,
                title: 'Buffalo Milk Qty',
                value: '${_fmtNum(s.buffaloMilkQuantity)} L',
                color: _kBuffaloHeader,
              ),
              _summaryTile(
                width: cardW,
                title: 'Buffalo Milk Price',
                value: '₹ ${_fmtNum(s.buffaloMilkPrice)}',
                color: _kBuffaloHeader,
              ),
              _summaryTile(
                width: cardW,
                title: 'Total Suppliers',
                value: '${s.supplierCount}',
                color: _kPrimary,
              ),
              _summaryTile(
                width: cardW,
                title: 'Period',
                value: periodLabel,
                color: _kPrimary,
                valueFontSize: 11.5,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _summaryTile({
    required double width,
    required String title,
    required String value,
    required Color color,
    double valueFontSize = 15,
  }) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _kWhite,
          border: Border(left: BorderSide(color: color, width: 4)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _kSubtext,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: valueFontSize,
                fontWeight: FontWeight.w900,
                color: _kInk,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Download section ──────────────────────────────────────────────────
  Widget _buildDownloadSection() {
    final allComplete =
        _bills.isNotEmpty && _bills.every((b) => b.billGenerationComplete);
    final completed = _bills.where((b) => b.billGenerationComplete).length;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.download_rounded, size: 16, color: _kPrimary),
              SizedBox(width: 6),
              Text(
                'Download Options',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            allComplete
                ? 'Ready ($completed/${_bills.length})'
                : 'Pending ($completed/${_bills.length})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: allComplete ? _kSuccess : _kWarning,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed:
                  allComplete && !_downloadingPdf ? _onDownloadPdf : null,
              icon:
                  _downloadingPdf
                      ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _kWhite,
                        ),
                      )
                      : const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: Text(
                _downloadingPdf ? 'Generating PDF...' : 'Download PDF Report',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kSuccess,
                disabledBackgroundColor: _kSubtext,
                foregroundColor: _kWhite,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Bills section ─────────────────────────────────────────────────────
  Widget _buildBillsSection() {
    if (!_loaded && _loading) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator(color: _kPrimary)),
      );
    }
    if (_error != null && _loaded) {
      return _errorState();
    }
    if (_loaded && _bills.isEmpty) {
      return _emptyState();
    }
    if (!_loaded) return const SizedBox.shrink();

    // Group by supplier, then by product, then by date (AM/PM aligned).
    final bySupplier = <String, List<BillRow>>{};
    for (final b in _bills) {
      bySupplier.putIfAbsent(b.supplierId, () => []).add(b);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Supplier Bills',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 12),
          ...bySupplier.entries.map((e) => _supplierCard(e.key, e.value)),
        ],
      ),
    );
  }

  Widget _emptyState() => Padding(
    padding: const EdgeInsets.all(40),
    child: Column(
      children: const [
        Icon(Icons.search_off_rounded, size: 48, color: _kSubtext),
        SizedBox(height: 12),
        Text(
          'No supplier bills found for the selected criteria',
          style: TextStyle(
            fontSize: 13,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );

  Widget _errorState() => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        const Icon(Icons.error_outline_rounded, size: 44, color: _kDanger),
        const SizedBox(height: 12),
        Text(
          _error ?? 'Something went wrong',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: _kSubtext),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _loadBills,
          style: ElevatedButton.styleFrom(
            backgroundColor: _kPrimary,
            foregroundColor: _kWhite,
          ),
          child: const Text('Retry'),
        ),
      ],
    ),
  );

  // ── One supplier card ─────────────────────────────────────────────────
  Widget _supplierCard(String supplierId, List<BillRow> supplierBills) {
    final supplierName = supplierBills.first.supplierName;

    // Group by product
    final byProduct = <String, List<BillRow>>{};
    for (final b in supplierBills) {
      byProduct.putIfAbsent(b.productName, () => []).add(b);
    }

    double supplierQty = 0;
    double supplierAmount = 0;

    final productWidgets = <Widget>[];
    for (final entry in byProduct.entries) {
      final productName = entry.key;
      final productBills = entry.value;

      // Group by date for AM/PM alignment.
      final byDate = <String, Map<String, List<BillRow>>>{};
      for (final b in productBills) {
        byDate.putIfAbsent(b.date, () => {'AM': [], 'PM': []});
        if (b.session == 'AM') {
          byDate[b.date]!['AM']!.add(b);
        } else if (b.session == 'PM') {
          byDate[b.date]!['PM']!.add(b);
        }
      }

      final sortedDates = byDate.keys.toList()..sort();
      final amRows = <_AmPmPair>[];
      final pmRows = <_AmPmPair>[];
      double amTotalQty = 0, amTotalPrice = 0;
      double pmTotalQty = 0, pmTotalPrice = 0, pmTotalNetPrice = 0;

      for (final date in sortedDates) {
        final am = byDate[date]!['AM']!;
        final pm = byDate[date]!['PM']!;
        final dayNetPrice = [
          ...am,
          ...pm,
        ].fold<double>(0, (sum, b) => sum + b.price);

        final maxRows = [
          am.length,
          pm.length,
          1,
        ].reduce((a, b) => a > b ? a : b);
        for (int i = 0; i < maxRows; i++) {
          final amBill = i < am.length ? am[i] : null;
          final pmBill = i < pm.length ? pm[i] : null;

          if (amBill != null) {
            amTotalQty += amBill.quantity;
            amTotalPrice += amBill.price;
          }
          if (pmBill != null) {
            pmTotalQty += pmBill.quantity;
            pmTotalPrice += pmBill.price;
          }

          // Net Price only on the LAST row of the day (after both AM & PM).
          final isLastOfDay = i == maxRows - 1;
          if (isLastOfDay) pmTotalNetPrice += dayNetPrice;
          supplierQty += (amBill?.quantity ?? 0) + (pmBill?.quantity ?? 0);
          if (isLastOfDay) supplierAmount += dayNetPrice;

          amRows.add(_AmPmPair(date: date, am: amBill, netPrice: 0));
          pmRows.add(
            _AmPmPair(
              date: date,
              pm: pmBill,
              netPrice: isLastOfDay ? dayNetPrice : null,
            ),
          );
        }
      }

      productWidgets.add(
        _productSection(
          productName: productName,
          amRows: amRows,
          pmRows: pmRows,
          amTotalQty: amTotalQty,
          amTotalPrice: amTotalPrice,
          pmTotalQty: pmTotalQty,
          pmTotalPrice: pmTotalPrice,
          pmTotalNetPrice: pmTotalNetPrice,
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Supplier header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            color: const Color(0xFFF0F0F0),
            child: Column(
              children: [
                Text(
                  supplierName.isEmpty ? 'Unknown Supplier' : supplierName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _kInk,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  'ID: ${supplierId.isEmpty ? 'N/A' : supplierId}',
                  style: const TextStyle(fontSize: 11, color: _kSubtext),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: productWidgets),
          ),
          // Supplier total
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            color: _kBg,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Total Quantity: ${_fmtNum(supplierQty)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                  ),
                ),
                Text(
                  'Total Amount: ₹ ${_fmtNum(supplierAmount)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: _kPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Per-product section with AM / PM side-by-side tables ──────────────
  Widget _productSection({
    required String productName,
    required List<_AmPmPair> amRows,
    required List<_AmPmPair> pmRows,
    required double amTotalQty,
    required double amTotalPrice,
    required double pmTotalQty,
    required double pmTotalPrice,
    required double pmTotalNetPrice,
  }) {
    final isBuffalo = productName.toLowerCase().contains('buffalo');
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            color: isBuffalo ? _kBuffaloHeader : _kRegularHeader,
            child: Text(
              productName,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _kWhite,
              ),
            ),
          ),
          // Side-by-side AM / PM on wide screens; stacked on phones.
          LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth > 700;
              final amTable = _sessionTable(
                title: 'Morning Session (AM)',
                color: _kAmHeader,
                pairs: amRows,
                isAm: true,
                totalQty: amTotalQty,
                totalPrice: amTotalPrice,
                totalNetPrice: null, // AM has no Net Price column
              );
              final pmTable = _sessionTable(
                title: 'Evening Session (PM)',
                color: _kPmHeader,
                pairs: pmRows,
                isAm: false,
                totalQty: pmTotalQty,
                totalPrice: pmTotalPrice,
                totalNetPrice: pmTotalNetPrice,
              );
              if (wide) {
                return Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: amTable),
                      const SizedBox(width: 10),
                      Expanded(child: pmTable),
                    ],
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [amTable, const SizedBox(height: 10), pmTable],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ─── FIXED: DataCell and DataColumn helpers ─────────────────────────────
  Widget _sessionTable({
    required String title,
    required Color color,
    required List<_AmPmPair> pairs,
    required bool isAm,
    required double totalQty,
    required double totalPrice,
    required double? totalNetPrice,
  }) {
    final showNet = totalNetPrice != null;

    // FIXED: Returns a DataColumn
    DataColumn headerColumn(String text) => DataColumn(
      label: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: _kSubtext,
          ),
        ),
      ),
    );

    // FIXED: Returns a DataCell
    DataCell bodyCell(
      String text, {
      TextAlign align = TextAlign.center,
      bool bold = false,
    }) => DataCell(
      Container(
        alignment:
            align == TextAlign.center
                ? Alignment.center
                : align == TextAlign.right
                ? Alignment.centerRight
                : Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Text(
          text,
          textAlign: align,
          style: TextStyle(
            fontSize: 11,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
            color: _kInk,
          ),
        ),
      ),
    );

    final columns = <String>[
      'Date',
      'Qty',
      'Fat',
      'SNF',
      'Degree',
      'WC',
      'CLR',
      'Rate',
      'Price',
      if (showNet) 'Net Price',
    ];

    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        border: Border.all(color: _kBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: color,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: _kWhite,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 28,
              dataRowMaxHeight: 40,
              horizontalMargin: 6,
              columnSpacing: 12,
              headingRowColor: WidgetStateProperty.all(_kBg),
              columns: columns.map((c) => headerColumn(c)).toList(),
              rows: [
                ...pairs.map((p) {
                  final bill = isAm ? p.am : p.pm;
                  if (bill == null) {
                    return DataRow(
                      cells: [
                        bodyCell(_formatDisplayDate(p.date)),
                        ...List.generate(
                          columns.length - 2,
                          (_) => bodyCell('-'),
                        ),
                        bodyCell(
                          !isAm && p.netPrice != null
                              ? '₹ ${_fmtNum(p.netPrice!)}'
                              : '-',
                          bold: !isAm && p.netPrice != null,
                        ),
                      ],
                    );
                  }
                  return DataRow(
                    cells: [
                      bodyCell(_formatDisplayDate(bill.date)),
                      bodyCell(_fmtNum(bill.quantity)),
                      bodyCell(bill.fat ?? '-'),
                      bodyCell(bill.snf ?? '-'),
                      bodyCell(bill.degree ?? '-'),
                      bodyCell(bill.wc ?? '-'),
                      bodyCell(bill.clr ?? '-'),
                      bodyCell('₹ ${_fmtNum(bill.rate)}'),
                      bodyCell('₹ ${_fmtNum(bill.price)}'),
                      if (showNet)
                        bodyCell(
                          p.netPrice != null
                              ? '₹ ${_fmtNum(p.netPrice!)}'
                              : '-',
                          bold: p.netPrice != null,
                        ),
                    ],
                  );
                }),
                // Total row
                DataRow(
                  color: WidgetStateProperty.all(_kBg),
                  cells: [
                    bodyCell('Total', bold: true),
                    bodyCell(_fmtNum(totalQty), bold: true),
                    ...List.generate(5, (_) => bodyCell('-')),
                    bodyCell('', bold: true),
                    bodyCell('₹ ${_fmtNum(totalPrice)}', bold: true),
                    if (showNet)
                      bodyCell('₹ ${_fmtNum(totalNetPrice ?? 0)}', bold: true),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // PDF EXPORT (mirrors the PHP downloadPDF function)
  // ─────────────────────────────────────────────────────────────────────
  Future<void> _onDownloadPdf() async {
    if (_bills.isEmpty) {
      _showToast('No data available to download', _kWarning);
      return;
    }
    setState(() => _downloadingPdf = true);
    try {
      final bytes = await _buildPdf();
      final reportId = _reportId ?? 'SBREPORT';

      // Filename: [Supplier|AllSuppliers]_Bills_yyyyMMdd_to_yyyyMMdd_[id].pdf
      final fromStr = _fmtDateIso(_fromDate).replaceAll('-', '');
      final toStr = _fmtDateIso(_toDate).replaceAll('-', '');
      final supplierPart =
          _supplierId.isNotEmpty
              ? (_suppliers
                  .firstWhere(
                    (s) => s.userId == _supplierId,
                    orElse:
                        () => const SupplierOption(
                          userId: '',
                          firstName: 'SingleSupplier',
                          lastName: '',
                        ),
                  )
                  .firstName
                  .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_'))
              : 'AllSuppliers';
      final filename =
          '${supplierPart}_Bills_${fromStr}_to_${toStr}_$reportId.pdf';

      await Printing.sharePdf(bytes: bytes, filename: filename);
      _showToast('PDF downloaded successfully with ID: $reportId', _kSuccess);
    } catch (e) {
      _showToast('Failed to generate PDF: $e', _kDanger);
    } finally {
      if (mounted) setState(() => _downloadingPdf = false);
    }
  }

  Future<Uint8List> _buildPdf() async {
    final doc = pw.Document();
    final reportId = _generateReportId();
    _reportId = reportId;

    // Aggregate overall totals (same as the PHP, computed in one pass).
    double overallRegularQty = 0, overallRegularAmt = 0;
    double overallBuffaloQty = 0, overallBuffaloAmt = 0;
    double overallTotalQty = 0, overallTotalAmount = 0;

    // Group bills by supplier → product → date → session
    final bySupplier = <String, Map<String, dynamic>>{};
    for (final b in _bills) {
      bySupplier.putIfAbsent(
        b.supplierId,
        () => {
          'supplier_name': b.supplierName,
          'products': <String, List<BillRow>>{},
        },
      );
      final products =
          bySupplier[b.supplierId]!['products'] as Map<String, List<BillRow>>;
      products.putIfAbsent(b.productName, () => []).add(b);
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        header: (pw.Context ctx) => _pdfWatermarkHeader(ctx, reportId),
        footer: (pw.Context ctx) => _pdfPageNumberFooter(ctx),
        build: (pw.Context ctx) {
          final widgets = <pw.Widget>[
            pw.Text(
              'Supplier Bill Report',
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
              textAlign: pw.TextAlign.center,
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Report ID: $reportId',
              style: const pw.TextStyle(fontSize: 9),
              textAlign: pw.TextAlign.center,
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Period: ${_formatDisplayDate(_fmtDateIso(_fromDate))} to ${_formatDisplayDate(_fmtDateIso(_toDate))}',
              style: const pw.TextStyle(fontSize: 9),
            ),
            pw.SizedBox(height: 12),
          ];

          for (final entry in bySupplier.entries) {
            final supplierName = entry.value['supplier_name'] as String;
            final products =
                entry.value['products'] as Map<String, List<BillRow>>;

            widgets.add(
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  vertical: 6,
                  horizontal: 8,
                ),
                color: PdfColor.fromInt(0xFFE0E0E0),
                child: pw.Text(
                  'Supplier: $supplierName',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            );
            widgets.add(pw.SizedBox(height: 6));

            double supplierQty = 0, supplierAmt = 0;
            double supRegularQty = 0, supRegularAmt = 0;
            double supBuffaloQty = 0, supBuffaloAmt = 0;

            for (final prodEntry in products.entries) {
              final productName = prodEntry.key;
              final productBills = prodEntry.value;
              final isBuffalo = productName.toLowerCase().contains('buffalo');

              widgets.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 6, bottom: 4),
                  child: pw.Text(
                    productName,
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              );

              // Group by date → AM/PM
              final byDate = <String, Map<String, List<BillRow>>>{};
              for (final b in productBills) {
                byDate.putIfAbsent(b.date, () => {'AM': [], 'PM': []});
                if (b.session == 'AM') {
                  byDate[b.date]!['AM']!.add(b);
                } else {
                  byDate[b.date]!['PM']!.add(b);
                }
              }

              final dateRows = <List<String>>[];
              for (final d in (byDate.keys.toList()..sort())) {
                final am = byDate[d]!['AM']!;
                final pm = byDate[d]!['PM']!;
                final maxRows = [
                  am.length,
                  pm.length,
                  1,
                ].reduce((a, b) => a > b ? a : b);
                final dayNet = [
                  ...am,
                  ...pm,
                ].fold<double>(0, (s, b) => s + b.price);

                for (int i = 0; i < maxRows; i++) {
                  final amBill = i < am.length ? am[i] : null;
                  final pmBill = i < pm.length ? pm[i] : null;

                  if (amBill != null) {
                    supplierQty += amBill.quantity;
                    overallTotalQty += amBill.quantity;
                    supplierAmt +=
                        amBill
                            .price; // AM price doesn't accumulate to Amt (Amt uses dayNet)
                    if (isBuffalo) {
                      supBuffaloQty += amBill.quantity;
                      overallBuffaloQty += amBill.quantity;
                      overallBuffaloAmt += amBill.price;
                    } else {
                      supRegularQty += amBill.quantity;
                      overallRegularQty += amBill.quantity;
                      overallRegularAmt += amBill.price;
                    }
                  }
                  if (pmBill != null) {
                    supplierQty += pmBill.quantity;
                    overallTotalQty += pmBill.quantity;
                    if (isBuffalo) {
                      supBuffaloQty += pmBill.quantity;
                      overallBuffaloQty += pmBill.quantity;
                      overallBuffaloAmt += pmBill.price;
                    } else {
                      supRegularQty += pmBill.quantity;
                      overallRegularQty += pmBill.quantity;
                      overallRegularAmt += pmBill.price;
                    }
                  }

                  final isLast = i == maxRows - 1;
                  if (isLast) {
                    supplierAmt += dayNet;
                    overallTotalAmount += dayNet;
                  }

                  dateRows.add([
                    _formatDisplayDate(d),
                    amBill != null ? _fmtNum(amBill.quantity) : '-',
                    amBill?.fat ?? '-',
                    amBill?.snf ?? '-',
                    amBill?.wc ?? '-',
                    amBill != null ? _fmtNum(amBill.rate) : '-',
                    amBill != null ? _fmtNum(amBill.price) : '-',
                    pmBill != null ? _fmtNum(pmBill.quantity) : '-',
                    pmBill?.fat ?? '-',
                    pmBill?.snf ?? '-',
                    pmBill?.wc ?? '-',
                    pmBill != null ? _fmtNum(pmBill.rate) : '-',
                    pmBill != null ? _fmtNum(pmBill.price) : '-',
                    isLast ? _fmtNum(dayNet) : '-',
                  ]);
                }
              }

              // Small "AM | PM | Net" table
              widgets.add(
                pw.TableHelper.fromTextArray(
                  headers: const [
                    'AM Date',
                    'AM Qty',
                    'AM Fat',
                    'AM SNF',
                    'AM WC',
                    'AM Rate',
                    'AM Price',
                    'PM Qty',
                    'PM Fat',
                    'PM SNF',
                    'PM WC',
                    'PM Rate',
                    'PM Price',
                    'Net Price',
                  ],
                  data: dateRows,
                  headerStyle: pw.TextStyle(
                    fontSize: 7,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  cellStyle: const pw.TextStyle(fontSize: 7),
                  cellAlignment: pw.Alignment.center,
                  headerDecoration: const pw.BoxDecoration(
                    color: PdfColors.grey300,
                  ),
                ),
              );
              widgets.add(pw.SizedBox(height: 8));
            }

            // Per-supplier breakdown
            widgets.add(pw.Divider());
            widgets.add(
              pw.Text(
                '${supplierName} — Milk Breakdown',
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            );
            if (supRegularQty > 0) {
              widgets.add(
                pw.Text(
                  '• Regular Milk: ${_fmtNum(supRegularQty)} Ltrs  |  Amt: ₹ ${_fmtNum(supRegularAmt)}',
                  style: const pw.TextStyle(fontSize: 8),
                ),
              );
            }
            if (supBuffaloQty > 0) {
              widgets.add(
                pw.Text(
                  '• Buffalo Milk: ${_fmtNum(supBuffaloQty)} Ltrs  |  Amt: ₹ ${_fmtNum(supBuffaloAmt)}',
                  style: const pw.TextStyle(fontSize: 8),
                ),
              );
            }
            widgets.add(pw.SizedBox(height: 4));
            widgets.add(
              pw.Text(
                '${supplierName} — Total Quantity: ${_fmtNum(supplierQty)} Ltrs | Total Amount: ₹ ${_fmtNum(supplierAmt)}',
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            );
            widgets.add(pw.SizedBox(height: 14));
          }

          // Final summary section (mirrors the PHP's report summary page)
          widgets.add(pw.Divider(thickness: 2));
          widgets.add(pw.SizedBox(height: 8));
          widgets.add(
            pw.Text(
              'REPORT SUMMARY',
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
              textAlign: pw.TextAlign.center,
            ),
          );
          widgets.add(pw.SizedBox(height: 10));
          widgets.add(
            _pdfSummaryRow(
              'Regular Milk Qty',
              '${_fmtNum(overallRegularQty)} Ltrs',
            ),
          );
          widgets.add(
            _pdfSummaryRow(
              'Regular Milk Amount',
              '₹ ${_fmtNum(overallRegularAmt)}',
            ),
          );
          widgets.add(
            _pdfSummaryRow(
              'Buffalo Milk Qty',
              '${_fmtNum(overallBuffaloQty)} Ltrs',
            ),
          );
          widgets.add(
            _pdfSummaryRow(
              'Buffalo Milk Amount',
              '₹ ${_fmtNum(overallBuffaloAmt)}',
            ),
          );
          widgets.add(
            _pdfSummaryRow(
              'Grand Total Qty',
              '${_fmtNum(overallTotalQty)} Ltrs',
            ),
          );
          widgets.add(
            _pdfSummaryRow(
              'Grand Total Amount',
              '₹ ${_fmtNum(overallTotalAmount)}',
              bold: true,
            ),
          );

          return widgets;
        },
      ),
    );

    return doc.save();
  }

  pw.Widget _pdfSummaryRow(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 20),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Text(
              '$label:',
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _pdfWatermarkHeader(pw.Context ctx, String reportId) {
    return pw.Stack(
      children: [
        pw.Positioned(
          top: 150,
          left: 100,
          child: pw.Transform.rotate(
            angle: 0.785, // 45 deg
            child: pw.Opacity(
              opacity: 0.08,
              child: pw.Text(
                reportId,
                style: pw.TextStyle(
                  fontSize: 60,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey,
                ),
              ),
            ),
          ),
        ),
        pw.SizedBox(height: 4),
      ],
    );
  }

  pw.Widget _pdfPageNumberFooter(pw.Context ctx) {
    return pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text(
        'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
        style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Small helpers
// ─────────────────────────────────────────────────────────────────────────

/// One row's pair (AM bill + PM bill + net price for the day).
/// `netPrice == null` on non-last rows.
class _AmPmPair {
  final String date;
  final BillRow? am;
  final BillRow? pm;
  final double? netPrice;
  const _AmPmPair({required this.date, this.am, this.pm, this.netPrice});
}

// ─────────────────────────────────────────────────────────────────────────
// Centered toast (matches the rest of the module)
// ─────────────────────────────────────────────────────────────────────────
class _TopToast extends StatefulWidget {
  final String message;
  final Color color;
  const _TopToast({required this.message, required this.color});

  @override
  State<_TopToast> createState() => _TopToastState();
}

class _TopToastState extends State<_TopToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();

  Timer? _fadeTimer;

  @override
  void initState() {
    super.initState();
    _fadeTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) _ctrl.reverse();
    });
  }

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Center(
          child: FadeTransition(
            opacity: _ctrl,
            child: Material(
              color: widget.color,
              elevation: 3,
              borderRadius: BorderRadius.circular(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width - 48,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  child: Text(
                    widget.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _kWhite,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
