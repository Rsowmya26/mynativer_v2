// lib/screens/supplierbill/allsupplierbill.dart
//
// Flutter port of AllSupplierBill.php — weekly "all suppliers" bill view
// with Generate Bills + Download PDF flow.
//
// API:
//   WEEKS     → redir.request = "get_week_list"
//   BILLS     → redir.request = "get_all_supplier_bill"
//               vcon: { from_date, to_date, bill_type }
//   GENERATE  → redir.request = "bill_generation_complete"
//               vcon: { from_date, to_date, bill_generation_complete: "true" }

import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
// Ensure these imports match your project structure
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

// ─── Design tokens ─────────────────────────────────────────────────────────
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
const Color _kAmHeader = Color(0xFF10B981);
const Color _kPmHeader = Color(0xFFF59E0B);
const Color _kRegularHeader = Color(0xFF3B82F6);
const Color _kBuffaloHeader = Color(0xFFF59E0B);
const Color _kDownloadBtn = Color(0xFF3B82F6);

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

String _ddmmyyyyToIso(String s) {
  final parts = s.trim().split('-');
  if (parts.length != 3) return s;
  return '${parts[2]}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}';
}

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

String _generateReportId() {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final buf = StringBuffer();
  final seed = DateTime.now().microsecondsSinceEpoch;
  for (int i = 0; i < 8; i++) {
    buf.write(chars[(seed >> (i * 4)) % chars.length]);
  }
  final ts = DateTime.now().millisecondsSinceEpoch.toString();
  return '$buf${ts.substring(ts.length - 4)}';
}

// ─────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────
class WeekOption {
  final String weekName;
  final String startDate; // dd-mm-yyyy
  final String endDate;
  const WeekOption({
    required this.weekName,
    required this.startDate,
    required this.endDate,
  });

  factory WeekOption.fromJson(Map<String, dynamic> j) => WeekOption(
    weekName: j['week_name']?.toString() ?? '',
    startDate: j['start_date']?.toString() ?? '',
    endDate: j['end_date']?.toString() ?? '',
  );
}

class SupplierDetails {
  final String supplierId;
  final String supplierName;
  const SupplierDetails({required this.supplierId, required this.supplierName});
}

class AllBillRow {
  final String supplierId;
  final String supplierName;
  final String productName;
  final String date;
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

  const AllBillRow({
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

  factory AllBillRow.fromJson(Map<String, dynamic> j) => AllBillRow(
    supplierId: j['supplier_id']?.toString() ?? '',
    supplierName: j['supplier_name']?.toString() ?? '',
    productName: j['product_name']?.toString() ?? 'Unknown Product',
    date: j['date']?.toString() ?? '',
    session: (j['session'] ?? 'AM').toString(),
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
        j['bill_generation_complete']?.toString() == 'true',
  );
}

class SupplierGroup {
  final SupplierDetails details;
  final List<AllBillRow> bills;
  const SupplierGroup({required this.details, required this.bills});
}

class AllSummary {
  double regularQty = 0;
  double regularPrice = 0;
  double buffaloQty = 0;
  double buffaloPrice = 0;
  int supplierCount = 0;
  String periodFrom = '';
  String periodTo = '';
}

// ─────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────
class AllSupplierBillScreen extends StatefulWidget {
  const AllSupplierBillScreen({super.key});

  @override
  State<AllSupplierBillScreen> createState() => _AllSupplierBillScreenState();
}

class _AllSupplierBillScreenState extends State<AllSupplierBillScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Accounts';

  @override
  String getAnalyticsPageName() => 'AllSupplierBill';

  final _api = ApiService();

  // Session
  String _employeeId = '';
  String _employeeName = '';

  // Filters
  List<WeekOption> _weeks = [];
  WeekOption? _selectedWeek;
  String _sessionFilter = ''; // '' | 'AM' | 'PM'
  String _productType = 'milk'; // 'milk' | 'non-milk'

  // Data
  List<SupplierGroup> _allGroups = [];
  AllSummary _fullSummary = AllSummary();

  List<SupplierGroup> _groups = [];
  AllSummary _summary = AllSummary();

  // UI
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  bool _downloadingPdf = false;
  bool _generatingBills = false;
  String? _reportId;

  // Toast
  OverlayEntry? _toastEntry;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    _loadEmployee();
    _loadWeeks();
  }

  @override
  void dispose() {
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

  // ── API: weeks ─────────────────────────────────────────────────────────
  Future<void> _loadWeeks() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_week_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      final raw =
          (content['weeks'] as List? ?? []).whereType<Map<String, dynamic>>();
      final weeks = raw.map(WeekOption.fromJson).toList();
      if (!mounted) return;
      setState(() {
        _weeks = weeks;
        if (weeks.isNotEmpty && _selectedWeek == null) {
          _selectedWeek = weeks.first;
        }
      });
    } catch (e) {
      _showToast('Failed to load weeks: $e', _kDanger);
    }
  }

  // ── API: bills (LIST, all suppliers) ───────────────────────────────────
  Future<void> _loadBills() async {
    if (_selectedWeek == null) {
      _resetDisplay();
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _loaded = false;
      _groups = [];
      _allGroups = [];
      _summary = AllSummary();
    });
    try {
      final fromDate = _ddmmyyyyToIso(_selectedWeek!.startDate);
      final toDate = _ddmmyyyyToIso(_selectedWeek!.endDate);

      final data = await _api.callApi(
        requestTag: 'get_all_supplier_bill',
        vcon: {
          'from_date': fromDate,
          'to_date': toDate,
          'bill_type': _productType,
        },
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to load');
      }
      final apiData = content['data'] as Map<String, dynamic>? ?? {};

      final bySupplier = <String, SupplierGroup>{};

      final suppliersSummary =
          (apiData['suppliers_summary'] as List? ?? [])
              .whereType<Map<String, dynamic>>();
      for (final s in suppliersSummary) {
        final id = s['supplier_id']?.toString() ?? '';
        final name = s['supplier_name']?.toString() ?? '';
        bySupplier[id] = SupplierGroup(
          details: SupplierDetails(supplierId: id, supplierName: name),
          bills: [],
        );
      }

      final billsRaw =
          (apiData['bills'] as List? ?? []).whereType<Map<String, dynamic>>();
      final groupsMap = <String, List<AllBillRow>>{};
      for (final b in billsRaw) {
        final row = AllBillRow.fromJson(b);
        groupsMap.putIfAbsent(row.supplierId, () => []).add(row);
      }
      groupsMap.forEach((id, list) {
        bySupplier.putIfAbsent(
          id,
          () => SupplierGroup(
            details: SupplierDetails(
              supplierId: id,
              supplierName: list.first.supplierName,
            ),
            bills: const [],
          ),
        );
        final current = bySupplier[id]!;
        bySupplier[id] = SupplierGroup(details: current.details, bills: list);
      });

      final groups =
          bySupplier.values.where((g) => g.bills.isNotEmpty).toList();

      final overall = apiData['overall_summary'] as Map<String, dynamic>? ?? {};
      final period = apiData['period'] as Map<String, dynamic>? ?? {};

      final fullSummary = AllSummary();
      fullSummary.supplierCount = groups.length;
      fullSummary.periodFrom = period['from_date']?.toString() ?? '';
      fullSummary.periodTo = period['to_date']?.toString() ?? '';
      if (overall['total_suppliers'] != null) {
        fullSummary.supplierCount =
            int.tryParse(overall['total_suppliers'].toString()) ??
            fullSummary.supplierCount;
      }

      if (!mounted) return;
      setState(() {
        _allGroups = groups;
        _fullSummary = fullSummary;
        _loading = false;
        _loaded = true;
      });
      _applyFilters();
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '').toLowerCase();
      if (msg.contains('no record') ||
          msg.contains('not found') ||
          msg.contains('no data')) {
        if (!mounted) return;
        setState(() {
          _allGroups = [];
          _groups = [];
          _summary = AllSummary();
          _loading = false;
          _loaded = true;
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

  // ── Client-side filtering ──────────────────────────────────────────────
  void _applyFilters() {
    final filtered = <SupplierGroup>[];
    for (final g in _allGroups) {
      final bills =
          g.bills.where((b) {
            final name = b.productName.toLowerCase();
            final matchesType =
                _productType == 'milk'
                    ? (name.contains('milk') || name.contains('buffalo'))
                    : (!name.contains('milk') && !name.contains('buffalo'));
            if (!matchesType) return false;
            if (_sessionFilter.isNotEmpty && b.session != _sessionFilter) {
              return false;
            }
            return true;
          }).toList();
      if (bills.isEmpty) continue;
      filtered.add(SupplierGroup(details: g.details, bills: bills));
    }

    final summary = AllSummary();
    summary.supplierCount = filtered.length;
    summary.periodFrom = _fullSummary.periodFrom;
    summary.periodTo = _fullSummary.periodTo;
    for (final g in filtered) {
      for (final b in g.bills) {
        final name = b.productName.toLowerCase();
        if (name.contains('regular') || name.contains('cow')) {
          summary.regularQty += b.quantity;
          summary.regularPrice += b.price;
        } else if (name.contains('buffalo')) {
          summary.buffaloQty += b.quantity;
          summary.buffaloPrice += b.price;
        }
      }
    }

    setState(() {
      _groups = filtered;
      _summary = summary;
    });
  }

  // ── API: generate bills ────────────────────────────────────────────────
  Future<void> _generateBills() async {
    if (_summary.periodFrom.isEmpty || _summary.periodTo.isEmpty) {
      _showToast('No data available to generate bill', _kWarning);
      return;
    }
    setState(() => _generatingBills = true);
    try {
      final data = await _api.callApi(
        requestTag: 'bill_generation_complete',
        vcon: {
          'from_date': _summary.periodFrom,
          'to_date': _summary.periodTo,
          'bill_generation_complete': 'true',
        },
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Generate failed');
      }
      _showToast('Bills generated successfully!', _kSuccess);

      setState(() {
        _allGroups =
            _allGroups.map((g) {
              return SupplierGroup(
                details: g.details,
                bills:
                    g.bills
                        .map(
                          (b) => AllBillRow(
                            supplierId: b.supplierId,
                            supplierName: b.supplierName,
                            productName: b.productName,
                            date: b.date,
                            session: b.session,
                            quantity: b.quantity,
                            rate: b.rate,
                            price: b.price,
                            fat: b.fat,
                            snf: b.snf,
                            degree: b.degree,
                            wc: b.wc,
                            clr: b.clr,
                            billGenerationComplete: true,
                          ),
                        )
                        .toList(),
              );
            }).toList();
      });
      _applyFilters();
    } catch (e) {
      _showToast(
        'Failed to generate bills: ${e.toString().replaceFirst('Exception: ', '')}',
        _kDanger,
      );
    } finally {
      if (mounted) setState(() => _generatingBills = false);
    }
  }

  bool get _allBillsGenerated {
    if (_groups.isEmpty) return false;
    for (final g in _groups) {
      for (final b in g.bills) {
        if (!b.billGenerationComplete) return false;
      }
    }
    return true;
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

  void _resetDisplay() {
    setState(() {
      _allGroups = [];
      _groups = [];
      _summary = AllSummary();
      _loaded = false;
      _error = null;
    });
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
                  if (_loaded && _error == null && _groups.isNotEmpty) ...[
                    _buildSummaryCards(),
                    _buildGenerateSection(),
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
            child: const Icon(
              Icons.assignment_rounded,
              size: 18,
              color: _kWhite,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'All Supplier Bills',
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

          _fieldLabel('Select Week'),
          const SizedBox(height: 4),
          _weekDropdown(),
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
                    _fieldLabel('Product Type'),
                    const SizedBox(height: 4),
                    _productTypeLocked(),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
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
              ),
            ),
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

  Widget _weekDropdown() {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _kBg,
        border: Border.all(color: _kBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<WeekOption>(
          isExpanded: true,
          value: _selectedWeek,
          hint: const Text('-- Select Week --', style: TextStyle(fontSize: 13)),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _kInk,
          ),
          items:
              _weeks
                  .map(
                    (w) => DropdownMenuItem(
                      value: w,
                      child: Text(w.weekName, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
          onChanged: (w) => setState(() => _selectedWeek = w),
        ),
      ),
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
          onChanged: (v) {
            setState(() => _sessionFilter = v ?? '');
            if (_loaded && _allGroups.isNotEmpty) _applyFilters();
          },
        ),
      ),
    );
  }

  Widget _productTypeLocked() => Container(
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

  // ── Summary cards (6) ─────────────────────────────────────────────────
  Widget _buildSummaryCards() {
    final s = _summary;
    final periodLabel =
        s.periodFrom.isNotEmpty && s.periodTo.isNotEmpty
            ? '${_formatDisplayDate(s.periodFrom)} - ${_formatDisplayDate(s.periodTo)}'
            : '${_displayDate(_weekStart())} - ${_displayDate(_weekEnd())}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = (c.maxWidth - 20) / 3;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _summaryTile(
                width: w,
                title: 'Regular Milk Qty',
                value: _fmtNum(s.regularQty),
                color: _kRegularHeader,
              ),
              _summaryTile(
                width: w,
                title: 'Regular Milk Price',
                value: '₹ ${_fmtNum(s.regularPrice)}',
                color: _kRegularHeader,
              ),
              _summaryTile(
                width: w,
                title: 'Buffalo Milk Qty',
                value: _fmtNum(s.buffaloQty),
                color: _kBuffaloHeader,
              ),
              _summaryTile(
                width: w,
                title: 'Buffalo Milk Price',
                value: '₹ ${_fmtNum(s.buffaloPrice)}',
                color: _kBuffaloHeader,
              ),
              _summaryTile(
                width: w,
                title: 'Total Suppliers',
                value: '${s.supplierCount}',
                color: _kPrimary,
              ),
              _summaryTile(
                width: w,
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

  DateTime _weekStart() =>
      _parseWeekDate(_selectedWeek?.startDate) ?? DateTime.now();
  DateTime _weekEnd() =>
      _parseWeekDate(_selectedWeek?.endDate) ?? DateTime.now();

  DateTime? _parseWeekDate(String? s) {
    if (s == null || s.isEmpty) return null;
    final parts = s.split('-');
    if (parts.length != 3) return null;
    return DateTime.tryParse('${parts[2]}-${parts[1]}-${parts[0]}');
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

  // ── Generate / Download section ───────────────────────────────────────
  Widget _buildGenerateSection() {
    final allComplete = _allBillsGenerated;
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
              Icon(Icons.build_rounded, size: 16, color: _kPrimary),
              SizedBox(width: 6),
              Text(
                'Bill Generation',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Generate or download bills for all suppliers',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: _kSubtext,
            ),
          ),
          const SizedBox(height: 12),
          if (!allComplete)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _generatingBills ? null : _generateBills,
                icon:
                    _generatingBills
                        ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _kWhite,
                          ),
                        )
                        : const Icon(Icons.receipt_long_rounded, size: 18),
                label: Text(
                  _generatingBills ? 'Generating...' : 'Generate Bills',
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
            )
          else
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _downloadingPdf ? null : _onDownloadPdf,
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
                        : const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  _downloadingPdf ? 'Generating PDF...' : 'Download PDF Report',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kDownloadBtn,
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
    if (_error != null && _loaded) return _errorState();
    if (_loaded && _groups.isEmpty) return _emptyState();
    if (!_loaded) return _initialState();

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
          ..._groups.map(_supplierCard),
        ],
      ),
    );
  }

  Widget _initialState() => Padding(
    padding: const EdgeInsets.all(40),
    child: Column(
      children: const [
        Icon(Icons.business_outlined, size: 48, color: _kSubtext),
        SizedBox(height: 12),
        Text(
          "Select week and click 'Go' to view supplier bills",
          style: TextStyle(
            fontSize: 13,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );

  Widget _emptyState() => Padding(
    padding: const EdgeInsets.all(40),
    child: Column(
      children: const [
        Icon(Icons.business_outlined, size: 48, color: _kSubtext),
        SizedBox(height: 12),
        Text(
          'No supplier bills found for the selected criteria',
          style: TextStyle(
            fontSize: 13,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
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

  // ── Per-supplier card ─────────────────────────────────────────────────
  Widget _supplierCard(SupplierGroup group) {
    final byProduct = <String, List<AllBillRow>>{};
    for (final b in group.bills) {
      byProduct.putIfAbsent(b.productName, () => []).add(b);
    }

    double supplierQty = 0;
    double supplierAmount = 0;

    final productWidgets = <Widget>[];
    for (final entry in byProduct.entries) {
      final productName = entry.key;
      final productBills = entry.value;

      final byDate = <String, Map<String, List<AllBillRow>>>{};
      for (final b in productBills) {
        byDate.putIfAbsent(b.date, () => {'AM': [], 'PM': []});
        if (b.session == 'AM') {
          byDate[b.date]!['AM']!.add(b);
        } else {
          byDate[b.date]!['PM']!.add(b);
        }
      }

      final sortedDates = byDate.keys.toList()..sort();

      final amRows = <_AmPmPair>[];
      final pmRows = <_AmPmPair>[];
      double amQty = 0, amPrice = 0;
      double pmQty = 0, pmPrice = 0, pmNetPrice = 0;

      for (final date in sortedDates) {
        final am = byDate[date]!['AM']!;
        final pm = byDate[date]!['PM']!;
        final dayNet = [...am, ...pm].fold<double>(0, (s, b) => s + b.price);
        final maxRows = [
          am.length,
          pm.length,
          1,
        ].reduce((a, b) => a > b ? a : b);

        for (int i = 0; i < maxRows; i++) {
          final amBill = i < am.length ? am[i] : null;
          final pmBill = i < pm.length ? pm[i] : null;

          if (amBill != null) {
            amQty += amBill.quantity;
            amPrice += amBill.price;
            supplierQty += amBill.quantity;
          }
          if (pmBill != null) {
            pmQty += pmBill.quantity;
            pmPrice += pmBill.price;
            supplierQty += pmBill.quantity;
          }

          final isLastOfDay = i == maxRows - 1;
          if (isLastOfDay) {
            pmNetPrice += dayNet;
            supplierAmount += dayNet;
          }

          amRows.add(_AmPmPair(date: date, am: amBill));
          pmRows.add(
            _AmPmPair(
              date: date,
              pm: pmBill,
              netPrice: isLastOfDay ? dayNet : null,
            ),
          );
        }
      }

      productWidgets.add(
        _productSection(
          productName: productName,
          amRows: amRows,
          pmRows: pmRows,
          amTotalQty: amQty,
          amTotalPrice: amPrice,
          pmTotalQty: pmQty,
          pmTotalPrice: pmPrice,
          pmTotalNetPrice: pmNetPrice,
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
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            color: const Color(0xFFF0F0F0),
            child: Text(
              group.details.supplierName.isEmpty
                  ? 'Unknown Supplier'
                  : group.details.supplierName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _kInk,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: productWidgets),
          ),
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

  // ── Per-product section (AM + PM side-by-side) ────────────────────────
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
                totalNetPrice: null,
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

  // ─── DataCell and DataColumn helpers ─────────────────────────────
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
  // PDF EXPORT
  // ─────────────────────────────────────────────────────────────────────
  Future<void> _onDownloadPdf() async {
    if (_groups.isEmpty) {
      _showToast('No data available to download', _kWarning);
      return;
    }
    setState(() => _downloadingPdf = true);
    try {
      final bytes = await _buildPdf();
      final reportId = _reportId ?? 'ALLREPORT';

      final fromStr = (_summary.periodFrom.isNotEmpty
              ? _summary.periodFrom
              : _fmtDateIso(_weekStart()))
          .replaceAll('-', '');

      final toStr = (_summary.periodTo.isNotEmpty
              ? _summary.periodTo
              : _fmtDateIso(_weekEnd()))
          .replaceAll('-', '');

      final filename =
          'All_Supplier_Bills_${fromStr}_to_${toStr}_$reportId.pdf';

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

    double overallRegularQty = 0, overallRegularAmt = 0;
    double overallBuffaloQty = 0, overallBuffaloAmt = 0;
    double overallTotalQty = 0, overallTotalAmount = 0;

    final supplierBreakdowns = <Map<String, dynamic>>[];
    for (final g in _groups) {
      final byProduct = <String, List<AllBillRow>>{};
      for (final b in g.bills) {
        byProduct.putIfAbsent(b.productName, () => []).add(b);
      }

      double supQty = 0, supAmt = 0;
      double supRegQty = 0, supRegAmt = 0;
      double supBufQty = 0, supBufAmt = 0;

      for (final entry in byProduct.entries) {
        final isBuf = entry.key.toLowerCase().contains('buffalo');
        final byDate = <String, Map<String, List<AllBillRow>>>{};
        for (final b in entry.value) {
          byDate.putIfAbsent(b.date, () => {'AM': [], 'PM': []});
          if (b.session == 'AM') {
            byDate[b.date]!['AM']!.add(b);
          } else {
            byDate[b.date]!['PM']!.add(b);
          }
        }
        for (final d in byDate.keys) {
          final am = byDate[d]!['AM']!;
          final pm = byDate[d]!['PM']!;
          double dayNet = 0;
          for (final b in [...am, ...pm]) {
            supQty += b.quantity;
            overallTotalQty += b.quantity;
            if (isBuf) {
              supBufQty += b.quantity;
              overallBuffaloQty += b.quantity;
              supBufAmt += b.price;
              overallBuffaloAmt += b.price;
            } else {
              supRegQty += b.quantity;
              overallRegularQty += b.quantity;
              supRegAmt += b.price;
              overallRegularAmt += b.price;
            }
            dayNet += b.price;
          }
          supAmt += dayNet;
          overallTotalAmount += dayNet;
        }
      }

      supplierBreakdowns.add({
        'name': g.details.supplierName,
        'qty': supQty,
        'amt': supAmt,
        'regQty': supRegQty,
        'regAmt': supRegAmt,
        'bufQty': supBufQty,
        'bufAmt': supBufAmt,
        'products': byProduct,
      });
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
              'All Supplier Bills Report',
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
              'Period: ${_formatDisplayDate(_summary.periodFrom.isNotEmpty ? _summary.periodFrom : _fmtDateIso(_weekStart()))} to ${_formatDisplayDate(_summary.periodTo.isNotEmpty ? _summary.periodTo : _fmtDateIso(_weekEnd()))}',
              style: const pw.TextStyle(fontSize: 9),
            ),
            pw.SizedBox(height: 12),
          ];

          for (final supplier in supplierBreakdowns) {
            final products =
                supplier['products'] as Map<String, List<AllBillRow>>;

            widgets.add(
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  vertical: 6,
                  horizontal: 8,
                ),
                color: PdfColor.fromInt(0xFFE0E0E0),
                child: pw.Text(
                  'Supplier: ${supplier['name']}',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            );
            widgets.add(pw.SizedBox(height: 6));

            for (final entry in products.entries) {
              final productName = entry.key;
              final productBills = entry.value;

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

              final byDate = <String, Map<String, List<AllBillRow>>>{};
              for (final b in productBills) {
                byDate.putIfAbsent(b.date, () => {'AM': [], 'PM': []});
                if (b.session == 'AM') {
                  byDate[b.date]!['AM']!.add(b);
                } else {
                  byDate[b.date]!['PM']!.add(b);
                }
              }

              final rows = <List<String>>[];
              for (final d in (byDate.keys.toList()..sort())) {
                final am = byDate[d]!['AM']!;
                final pm = byDate[d]!['PM']!;
                final maxRows = [
                  am.length,
                  pm.length,
                  1,
                ].reduce((a, b) => a > b ? a : b);
                double dayNet = 0;
                for (final b in [...am, ...pm]) {
                  dayNet += b.price;
                }
                for (int i = 0; i < maxRows; i++) {
                  final amBill = i < am.length ? am[i] : null;
                  final pmBill = i < pm.length ? pm[i] : null;
                  rows.add([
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
                    i == maxRows - 1 ? _fmtNum(dayNet) : '-',
                  ]);
                }
              }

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
                  data: rows,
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

            widgets.add(pw.Divider());
            widgets.add(
              pw.Text(
                '${supplier['name']} — Total: ${_fmtNum(_parseNum(supplier['qty']))} Ltrs | Amt: ₹ ${_fmtNum(_parseNum(supplier['amt']))}',
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            );
            if (_parseNum(supplier['regQty']) > 0) {
              widgets.add(
                pw.Text(
                  '  • Regular Milk: ${_fmtNum(_parseNum(supplier['regQty']))} Ltrs | Amt: ₹ ${_fmtNum(_parseNum(supplier['regAmt']))}',
                  style: const pw.TextStyle(fontSize: 8),
                ),
              );
            }
            if (_parseNum(supplier['bufQty']) > 0) {
              widgets.add(
                pw.Text(
                  '  • Buffalo Milk: ${_fmtNum(_parseNum(supplier['bufQty']))} Ltrs | Amt: ₹ ${_fmtNum(_parseNum(supplier['bufAmt']))}',
                  style: const pw.TextStyle(fontSize: 8),
                ),
              );
            }
            widgets.add(pw.SizedBox(height: 14));
          }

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
          widgets.add(_pdfSummaryRow('Report ID', reportId));
          widgets.add(
            _pdfSummaryRow(
              'Period',
              '${_formatDisplayDate(_summary.periodFrom.isNotEmpty ? _summary.periodFrom : _fmtDateIso(_weekStart()))} to ${_formatDisplayDate(_summary.periodTo.isNotEmpty ? _summary.periodTo : _fmtDateIso(_weekEnd()))}',
            ),
          );
          widgets.add(pw.SizedBox(height: 4));
          widgets.add(
            _pdfSummaryRow(
              'Regular Milk',
              '${_fmtNum(overallRegularQty)} Ltrs | Amt: ₹ ${_fmtNum(overallRegularAmt)}',
            ),
          );
          widgets.add(
            _pdfSummaryRow(
              'Buffalo Milk',
              '${_fmtNum(overallBuffaloQty)} Ltrs | Amt: ₹ ${_fmtNum(overallBuffaloAmt)}',
            ),
          );
          widgets.add(pw.SizedBox(height: 4));
          widgets.add(
            _pdfSummaryRow(
              'GRAND TOTAL',
              '${_fmtNum(overallTotalQty)} Ltrs',
              bold: true,
            ),
          );
          widgets.add(
            _pdfSummaryRow(
              'TOTAL AMOUNT',
              '₹ ${_fmtNum(overallTotalAmount)}',
              bold: true,
            ),
          );
          widgets.add(pw.SizedBox(height: 10));
          widgets.add(
            pw.Text(
              'Generated on: ${DateTime.now().toLocal()}',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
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
            angle: 0.785,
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

class _AmPmPair {
  final String date;
  final AllBillRow? am;
  final AllBillRow? pm;
  final double? netPrice;
  const _AmPmPair({required this.date, this.am, this.pm, this.netPrice});
}

// ─────────────────────────────────────────────────────────────────────────
// Centered toast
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
