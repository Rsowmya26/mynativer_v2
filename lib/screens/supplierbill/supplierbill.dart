// lib/screens/SupplierBill/SupplierBillScreen.dart
//
// Flutter port of the web page SupplierBill.php.
// Mirrors the web UI: filter bar (week / date range / session / bill type /
// supplier + Go), 7 enhanced summary cards, per-supplier + per-product bill
// tables with inline CRate / Type / Reason editing, per-supplier bulk save.
//
// API mapping (same as the PHP page):
//   LIST    → redir.request = "get_supplier_bill"
//             vcon: { from_date, to_date, milk, supplier_id?, session? }
//   SUPPLIERS → redir.request = "get_suppliers_list"
//   WEEKS   → redir.request = "get_week_list"
//   UPDATE  → redir.request = "update_supplier_bill"
//             vcon: { bills: [ { bill_id, bill_type, CRate,
//                               updated_staff_id, reason } ] }

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

// ─── Design tokens (same palette as DeliveryApprovalScreen) ────────────────
const Color _kBg = Color(0xFFF5F7FB);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kSubtextLighter = Color(0xFFB0B8C8);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kPrimary = Color(0xFF3B6FFF);
const Color _kPrimaryDeep = Color(0xFF6C4EFF);
const Color _kPrimarySoft = Color(0xFFEAEEFF);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kInfo = Color(0xFF6366F1);

// Quality highlight (pink) — matches .quality-low in the PHP CSS.
const Color _kQualityLowBg = Color(0xFFFCE7F3);
const Color _kQualityLowInk = Color(0xFFBE185D);
const Color _kQualityLowBorder = Color(0xFFF9A8D4);

// Highlight for a CRate cell unlocked by a type change (PHP .crate-highlight).
const Color _kCrateHighlightBg = Color(0xFFFFF3CD);
const Color _kCrateHighlightBorder = Color(0xFFFFC107);

// ─────────────────────────────────────────────────────────────────────────
// INDIAN-COMMA CURRENCY HELPERS (identical to DeliveryApprovalScreen)
// ─────────────────────────────────────────────────────────────────────────
String _formatIndianCurrency(double amount) {
  final formatted = amount.toStringAsFixed(2);
  final parts = formatted.split('.');
  final integerPart = parts[0];
  final decimalPart = parts.length > 1 ? '.${parts[1]}' : '';
  final length = integerPart.length;
  if (length <= 3) return '₹ $integerPart$decimalPart';
  final lastThree = integerPart.substring(length - 3);
  final remaining = integerPart.substring(0, length - 3);
  final remainingWithCommas = remaining.replaceAllMapped(
    RegExp(r'(\d{1,2})(?=(\d{2})+(?!\d))'),
    (match) => '${match[1]},',
  );
  return '₹ $remainingWithCommas,$lastThree$decimalPart';
}

Widget _currencyText(
  String formatted,
  TextStyle valueStyle, {
  TextAlign? textAlign,
  TextOverflow? overflow,
}) {
  final spaceIdx = formatted.indexOf(' ');
  final symbol = spaceIdx == -1 ? '' : formatted.substring(0, spaceIdx);
  final value = spaceIdx == -1 ? formatted : formatted.substring(spaceIdx + 1);
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$symbol ',
          style: valueStyle.copyWith(color: _kSubtextLighter),
        ),
        TextSpan(text: value, style: valueStyle),
      ],
    ),
    textAlign: textAlign,
    overflow: overflow,
  );
}

// Same dd-MM-yyyy → display formatting as the web page (e.g. 05 Nov 2026).
String _formatDisplayDate(String dateStr) {
  if (dateStr.trim().isEmpty) return 'N/A';
  // Accept yyyy-mm-dd (API) or dd-mm-yyyy (week payload).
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

// Safe number parser (handles comma-grouped strings from the API).
double _parseNum(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final s = v.toString().replaceAll(',', '').trim();
  if (s.isEmpty) return 0;
  return double.tryParse(s) ?? 0;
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

// ─────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────

class WeekOption {
  final String weekName;
  final String startDate; // dd-mm-yyyy (as the PHP receives it)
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

/// A single purchase row (one bill line) inside a product group.
class BillLine {
  final String billId;
  final String date;
  final String session;
  final double quantity;
  final String unitName;
  final double rate;
  final double price;
  final double? degree;
  final double? fat;
  final double? snf;
  final double? wc;
  final double? clr;
  final bool isMilk;
  final String productName;
  final String billType;
  final String reason;
  final double? modifiedRate;
  final double? calculatedPrice;
  final double? rateDifference;
  final double? billDifference;
  final bool billGenerationComplete;

  const BillLine({
    required this.billId,
    required this.date,
    required this.session,
    required this.quantity,
    required this.unitName,
    required this.rate,
    required this.price,
    this.degree,
    this.fat,
    this.snf,
    this.wc,
    this.clr,
    required this.isMilk,
    required this.productName,
    required this.billType,
    required this.reason,
    this.modifiedRate,
    this.calculatedPrice,
    this.rateDifference,
    this.billDifference,
    required this.billGenerationComplete,
  });

  factory BillLine.fromJson(Map<String, dynamic> j) {
    // API field names taken from the PHP page's purchase objects.
    return BillLine(
      billId: (j['bill_id'] ?? j['id'])?.toString() ?? '',
      date: (j['date'] ?? j['bill_date'])?.toString() ?? '',
      session: (j['session'] ?? j['bill_noon'])?.toString() ?? 'AM',
      quantity: _parseNum(j['quantity']),
      unitName: j['unit_name']?.toString() ?? 'Ltr',
      rate: _parseNum(j['rate']),
      price: _parseNum(j['price']),
      degree: j['degree'] != null ? _parseNum(j['degree']) : null,
      fat: j['fat'] != null ? _parseNum(j['fat']) : null,
      snf: j['snf'] != null ? _parseNum(j['snf']) : null,
      wc: j['wc'] != null ? _parseNum(j['wc']) : null,
      clr: j['clr'] != null ? _parseNum(j['clr']) : null,
      isMilk: j['is_milk'] == true || j['is_milk']?.toString() == '1',
      productName: j['product_name']?.toString() ?? 'Other',
      billType: j['bill_type']?.toString() ?? 'native_price',
      reason: j['reason']?.toString() ?? '',
      modifiedRate:
          j['modified_rate'] != null ? _parseNum(j['modified_rate']) : null,
      calculatedPrice:
          j['calculated_price'] != null
              ? _parseNum(j['calculated_price'])
              : null,
      rateDifference:
          j['rate_difference'] != null ? _parseNum(j['rate_difference']) : null,
      billDifference:
          j['bill_difference'] != null ? _parseNum(j['bill_difference']) : null,
      billGenerationComplete:
          j['bill_generation_complete'] == true ||
          j['bill_generation_complete']?.toString() == '1',
    );
  }

  /// Recomputes the "CPrice" cell — same rule as the PHP:
  /// calculated_price, or qty × (modified_rate || rate).
  double get cPrice => calculatedPrice ?? (quantity * (modifiedRate ?? rate));

  /// Recomputes the "Bill Diff" cell.
  double get billDiff =>
      calculatedPrice != null
          ? (calculatedPrice! - price)
          : (billDifference ?? 0);

  /// CRate value that should appear in the (editable) input.
  double get crateValue => modifiedRate ?? rate;

  /// Low quality per PHP getQualityClass().
  bool get isLowQuality {
    final f = fat;
    final s = snf;
    if (f == null || s == null) return false;
    final name = productName.toLowerCase();
    if (name.contains('regular') || name.contains('cow')) {
      return f <= 3 && s <= 7.2;
    }
    if (name.contains('buffalo')) {
      return f <= 5.5 && s <= 7.2;
    }
    return false;
  }

  bool get isBuffalo => productName.toLowerCase().contains('buffalo');
}

class ProductGroup {
  final String productName;
  final List<BillLine> lines;
  const ProductGroup({required this.productName, required this.lines});

  factory ProductGroup.fromJson(Map<String, dynamic> j) {
    final raw =
        (j['purchases'] as List? ?? []).whereType<Map<String, dynamic>>();
    return ProductGroup(
      productName: j['product_name']?.toString() ?? 'Other',
      lines: raw.map(BillLine.fromJson).toList(),
    );
  }
}

class SupplierBill {
  final String supplierId;
  final String supplierName;
  final List<ProductGroup> productGroups;
  const SupplierBill({
    required this.supplierId,
    required this.supplierName,
    required this.productGroups,
  });

  factory SupplierBill.fromJson(Map<String, dynamic> j) {
    final raw =
        (j['product_groups'] as List? ?? []).whereType<Map<String, dynamic>>();
    return SupplierBill(
      supplierId: j['supplier_id']?.toString() ?? '',
      supplierName: j['supplier_name']?.toString() ?? '',
      productGroups: raw.map(ProductGroup.fromJson).toList(),
    );
  }
}

/// Aggregated numbers for the 7 summary cards.
class SummaryTotals {
  double regularMilkPriceOriginal = 0;
  double regularMilkPriceUpdated = 0;
  double regularMilkQuantity = 0;
  double buffaloMilkPriceOriginal = 0;
  double buffaloMilkPriceUpdated = 0;
  double buffaloMilkQuantity = 0;
  double totalAmount = 0;
  double totalPrice = 0;
  double totalBillDifference = 0;
}

// ─────────────────────────────────────────────────────────────────────────
// EDITABLE ROW STATE — one per bill line, held by the screen so edits survive
// re-layout but are discarded when a new report is loaded.
// ─────────────────────────────────────────────────────────────────────────

class _EditableLine {
  final BillLine line;

  // Controllers keep the user's edits, but we also store numeric values so the
  // summary can update live without parsing text.
  final TextEditingController crateCtrl;
  final TextEditingController reasonCtrl;
  String
  billType; // 'Native Price' / 'Fixed Price' / 'Modified Price' / 'New Calf Rate'
  bool modified;
  bool crateHighlighted;

  _EditableLine({
    required this.line,
    required String initialType,
    required double initialCrate,
    required String initialReason,
  }) : crateCtrl = TextEditingController(text: initialCrate.toStringAsFixed(2)),
       reasonCtrl = TextEditingController(text: initialReason),
       billType = initialType,
       modified = false,
       crateHighlighted = false;

  double get crateNum => _parseNum(crateCtrl.text);
  bool get isGenerated => line.billGenerationComplete;

  // Reason textarea is unlocked only after the user changes the type —
  // this mirrors the web page, where CRate starts disabled.
  bool get canEdit => !isGenerated && modified;

  void dispose() {
    crateCtrl.dispose();
    reasonCtrl.dispose();
  }
}

class _ProductGroupEditable {
  final String productName;
  final List<_EditableLine> lines;
  _ProductGroupEditable({required this.productName, required this.lines});
}

class _SupplierEditable {
  final String supplierId;
  final String supplierName;
  final List<_ProductGroupEditable> groups;
  _SupplierEditable({
    required this.supplierId,
    required this.supplierName,
    required this.groups,
  });
}

// ─────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────

class SupplierBillScreen extends StatefulWidget {
  const SupplierBillScreen({super.key});

  @override
  State<SupplierBillScreen> createState() => _SupplierBillScreenState();
}

class _SupplierBillScreenState extends State<SupplierBillScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Accounts';

  @override
  String getAnalyticsPageName() => 'SupplierBill';

  final _api = ApiService();

  // Session
  String _employeeId = '';
  String _employeeName = '';

  // Filters
  List<WeekOption> _weeks = [];
  WeekOption? _selectedWeek;
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  String _sessionFilter = ''; // '' | 'AM' | 'PM'
  String _supplierId = ''; // '' = All
  List<SupplierOption> _suppliers = [];
  bool _suppliersLoading = false;
  final _supplierSearchCtrl = TextEditingController();
  String _supplierSearchQuery = '';

  // Data
  List<_SupplierEditable> _suppliersData = [];
  SummaryTotals _summary = SummaryTotals();

  // UI state
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  String _reportDateRange = '';
  String? _savingSupplierId; // spinner on that supplier's save button

  // Toast (root overlay)
  OverlayEntry? _toastEntry;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    _loadEmployee();
    _loadWeeks();
    _loadSuppliers();
  }

  @override
  void dispose() {
    for (final s in _suppliersData) {
      for (final g in s.groups) {
        for (final l in g.lines) {
          l.dispose();
        }
      }
    }
    _supplierSearchCtrl.dispose();
    _removeToast();
    super.dispose();
  }

  // ── Session ────────────────────────────────────────────────────────────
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
          // Auto-pick the most recent week (same as the PHP dropdown).
          _selectedWeek = weeks.first;
          final start = _parseDdMmYyyy(weeks.first.startDate);
          final end = _parseDdMmYyyy(weeks.first.endDate);
          if (start != null) _fromDate = start;
          if (end != null) _toDate = end;
        }
      });
    } catch (_) {
      // Silent — same as PHP (console error only).
    }
  }

  DateTime? _parseDdMmYyyy(String s) {
    final parts = s.trim().split('-');
    if (parts.length != 3) return null;
    return DateTime.tryParse('${parts[2]}-${parts[1]}-${parts[0]}');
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
      final suppliers =
          raw.map(SupplierOption.fromJson).toList()..sort((a, b) {
            final na = '${a.firstName} ${a.lastName}'.trim().toLowerCase();
            final nb = '${b.firstName} ${b.lastName}'.trim().toLowerCase();
            return na.compareTo(nb);
          });
      if (!mounted) return;
      setState(() {
        _suppliers = suppliers;
        _suppliersLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _suppliersLoading = false);
      _showToast('Failed to load suppliers: $e', _kDanger);
    }
  }

  // ── API: supplier bills (LIST) ─────────────────────────────────────────
  Future<void> _loadReport() async {
    if (_fromDate.isAfter(_toDate)) {
      _showToast('From date cannot be greater than to date', _kDanger);
      return;
    }

    // Dispose old editors before replacing the data.
    for (final s in _suppliersData) {
      for (final g in s.groups) {
        for (final l in g.lines) {
          l.dispose();
        }
      }
    }

    setState(() {
      _loading = true;
      _error = null;
      _loaded = false;
      _suppliersData = [];
      _summary = SummaryTotals();
    });

    try {
      final vcon = <String, dynamic>{
        'from_date': _fmtDateIso(_fromDate),
        'to_date': _fmtDateIso(_toDate),
        'milk': true, // page only supports Milk Bills (per PHP)
      };
      if (_supplierId.isNotEmpty) vcon['supplier_id'] = _supplierId;
      if (_sessionFilter.isNotEmpty) vcon['session'] = _sessionFilter;

      final data = await _api.callApi(
        requestTag: 'get_supplier_bill',
        vcon: vcon,
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to load');
      }

      final apiData = content['data'] as Map<String, dynamic>? ?? {};
      final suppliers = _processApiData(apiData);

      final editable =
          suppliers.map((s) {
            return _SupplierEditable(
              supplierId: s.supplierId,
              supplierName: s.supplierName,
              groups:
                  s.productGroups.map((g) {
                    return _ProductGroupEditable(
                      productName: g.productName,
                      lines:
                          g.lines.map((l) {
                            return _EditableLine(
                              line: l,
                              initialType: _displayBillType(l.billType),
                              initialCrate: l.crateValue,
                              initialReason: l.reason,
                            );
                          }).toList(),
                    );
                  }).toList(),
            );
          }).toList();

      if (!mounted) return;
      setState(() {
        _suppliersData = editable;
        _summary = _calculateSummary(apiData);
        _reportDateRange =
            '${_formatDisplayDate(_fmtDateIso(_fromDate))} - ${_formatDisplayDate(_fmtDateIso(_toDate))}';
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
          _error = null;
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

  // Port of processApiData() from PHP — groups purchases per product.
  List<SupplierBill> _processApiData(Map<String, dynamic> apiData) {
    final suppliers =
        (apiData['suppliers'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .toList();

    final out = <SupplierBill>[];
    for (final s in suppliers) {
      final supplierId = s['supplier_id']?.toString() ?? '';
      final supplierName = s['supplier_name']?.toString() ?? '';
      final purchases =
          (s['purchases'] ?? s['bills'] as List? ?? [])
              .whereType<Map<String, dynamic>>()
              .toList();

      // Group purchases by product name (milk only on this page).
      final byProduct = <String, List<BillLine>>{};
      for (final p in purchases) {
        final isMilk =
            p['product_category_id']?.toString() == 'PCID_00001' ||
            p['is_milk'] == true ||
            p['is_milk']?.toString() == '1';
        if (!isMilk) continue; // PHP: page only shows milk bills
        final name = p['product_name']?.toString() ?? 'Other';
        byProduct.putIfAbsent(name, () => []).add(BillLine.fromJson(p));
      }

      if (byProduct.isEmpty) continue;

      out.add(
        SupplierBill(
          supplierId: supplierId,
          supplierName: supplierName,
          productGroups:
              byProduct.entries
                  .map((e) => ProductGroup(productName: e.key, lines: e.value))
                  .toList(),
        ),
      );
    }
    return out;
  }

  // ── Summary calculation (port of calculateEnhancedSummaryFromApi) ──────
  SummaryTotals _calculateSummary(Map<String, dynamic> apiData) {
    final t = SummaryTotals();
    final ps = apiData['product_summary'] as Map<String, dynamic>?;

    if (ps != null) {
      final reg = ps['regular_milk'] as Map<String, dynamic>?;
      final buf = ps['buffalo_milk'] as Map<String, dynamic>?;
      if (reg != null) {
        t.regularMilkQuantity = _parseNum(reg['total_quantity']);
        t.regularMilkPriceUpdated = _parseNum(reg['total_amount']);
        t.regularMilkPriceOriginal = _parseNum(reg['total_original_amount']);
      }
      if (buf != null) {
        t.buffaloMilkQuantity = _parseNum(buf['total_quantity']);
        t.buffaloMilkPriceUpdated = _parseNum(buf['total_amount']);
        t.buffaloMilkPriceOriginal = _parseNum(buf['total_original_amount']);
      }
      t.totalAmount = t.regularMilkPriceOriginal + t.buffaloMilkPriceOriginal;
      t.totalPrice = t.regularMilkPriceUpdated + t.buffaloMilkPriceUpdated;
      t.totalBillDifference = t.totalPrice - t.totalAmount;
    } else {
      // Fallback to overall_summary (same as PHP).
      final ov = apiData['overall_summary'] as Map<String, dynamic>?;
      if (ov != null) {
        t.totalAmount = _parseNum(ov['total_original_amount']);
        t.totalPrice = _parseNum(ov['total_amount']);
        t.totalBillDifference = t.totalPrice - t.totalAmount;
      }
    }
    return t;
  }

  // Recompute summary locally after CRate edits — mirrors
  // updateSummaryCardsWithModifiedRates() in PHP.
  void _recomputeSummaryFromEdits() {
    double regPrice = 0, bufPrice = 0, regQty = 0, bufQty = 0;
    bool anyModified = false;

    for (final s in _suppliersData) {
      for (final g in s.groups) {
        for (final l in g.lines) {
          if (!l.modified) continue;
          anyModified = true;
          final crate = l.crateNum;
          final qty = l.line.quantity;
          final total = crate * qty;
          if (l.line.isBuffalo) {
            bufPrice += total;
            bufQty += qty;
          } else {
            regPrice += total;
            regQty += qty;
          }
        }
      }
    }

    if (!anyModified) return; // keep server-computed summary

    setState(() {
      if (regPrice > 0) {
        _summary.regularMilkPriceUpdated = regPrice;
        _summary.regularMilkQuantity = regQty;
      }
      if (bufPrice > 0) {
        _summary.buffaloMilkPriceUpdated = bufPrice;
        _summary.buffaloMilkQuantity = bufQty;
      }
      // Recomputed total = original + deltas.
      final totalUpdated =
          _summary.totalAmount +
          (regPrice - _summary.regularMilkPriceOriginal) +
          (bufPrice - _summary.buffaloMilkPriceOriginal);
      _summary.totalPrice = totalUpdated;
      _summary.totalBillDifference = totalUpdated - _summary.totalAmount;
    });
  }

  // ── Bill type <-> display mapping (same value list as PHP) ─────────────
  static const List<String> _billTypeOptions = [
    'Native Price',
    'Fixed Price',
    'Modified Price',
    'New Calf Rate',
  ];

  String _displayBillType(String raw) {
    switch (raw.toLowerCase()) {
      case 'native_price':
        return 'Native Price';
      case 'fixed_price':
        return 'Fixed Price';
      case 'modified_price':
        return 'Modified Price';
      case 'new_calf_rate':
        return 'New Calf Rate';
    }
    // If it's already a display value, pass through.
    if (_billTypeOptions.contains(raw)) return raw;
    return 'Native Price';
  }

  // ── Bill type change handler (PHP: on change of .bill-type-select) ─────
  void _onTypeChanged(_EditableLine e, String newType) {
    if (e.isGenerated) return;

    setState(() {
      e.billType = newType;
      e.modified = true;
      e.crateHighlighted = true;
      // Auto-fill reason: "[type]-[crate_value]" (same as PHP).
      e.reasonCtrl.text = '$newType-${e.crateCtrl.text}';
    });

    // Remove the highlight after 5 s, exactly like the PHP setTimeout.
    Future.delayed(const Duration(seconds: 5), () {
      if (!mounted) return;
      if (e.crateHighlighted && e.modified) {
        setState(() => e.crateHighlighted = false);
      }
    });

    _recomputeSummaryFromEdits();
  }

  // ── CRate change handler (PHP: input on .crate-field input) ────────────
  void _onCrateChanged(_EditableLine e, String v) {
    // PHP applies a hard ceiling (Regular ≤ 40, Buffalo ≤ 65) — replicate.
    double num = _parseNum(v);
    if (e.line.isBuffalo) {
      if (num > 65) {
        num = 65;
        e.crateCtrl.text = '65.00';
        _showToast('Buffalo milk price cannot exceed 65', _kDanger);
      }
    } else {
      if (num > 40) {
        num = 40;
        e.crateCtrl.text = '40.00';
        _showToast('Regular milk price cannot exceed 40', _kDanger);
      }
    }
    // Auto-update reason to keep the PHP rule "[type]-[crate]".
    e.reasonCtrl.text = '${e.billType}-${e.crateCtrl.text}';
    e.modified = true;
    _recomputeSummaryFromEdits();
  }

  // ── Per-supplier bulk save (PHP: .bulk-save-btn click) ─────────────────
  Future<void> _saveSupplier(_SupplierEditable s) async {
    final modifiedLines = <_EditableLine>[];
    for (final g in s.groups) {
      for (final l in g.lines) {
        if (l.modified) modifiedLines.add(l);
      }
    }
    if (modifiedLines.isEmpty) {
      _showToast('No changes found to save for ${s.supplierName}', _kWarning);
      return;
    }

    // Validate every modified line (PHP parity).
    for (final l in modifiedLines) {
      if (l.crateCtrl.text.trim().isEmpty || _parseNum(l.crateCtrl.text) < 0) {
        _showToast(
          'Please enter a valid CRate for all modified bills',
          _kDanger,
        );
        return;
      }
      if (l.reasonCtrl.text.trim().isEmpty) {
        _showToast('Please enter a reason for all modified bills', _kDanger);
        return;
      }
    }

    setState(() => _savingSupplierId = s.supplierId);

    final bills =
        modifiedLines.map((l) {
          return {
            'bill_id': l.line.billId,
            'bill_type': l.billType,
            'CRate': l.crateNum,
            'updated_staff_id': _employeeId,
            'reason': l.reasonCtrl.text.trim(),
          };
        }).toList();

    try {
      final data = await _api.callApi(
        requestTag: 'update_supplier_bill',
        vcon: {'bills': bills},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Update failed');
      }

      final inner = content['data'] as Map<String, dynamic>? ?? {};
      final okCount =
          int.tryParse(inner['successful_count']?.toString() ?? '0') ?? 0;
      final failCount =
          int.tryParse(inner['failed_count']?.toString() ?? '0') ?? 0;

      String msg =
          'Successfully updated $okCount bill(s) for ${s.supplierName}';
      if (failCount > 0) msg += ', $failCount failed';
      _showToast(msg, okCount > 0 ? _kSuccess : _kDanger);

      // Refresh the report to reflect the new server state (PHP parity).
      await _loadReport();
    } catch (e) {
      _showToast(
        'Failed to update bills for ${s.supplierName}: ${e.toString().replaceFirst('Exception: ', '')}',
        _kDanger,
      );
    } finally {
      if (mounted) setState(() => _savingSupplierId = null);
    }
  }

  // ── Toast (root overlay pill — matches reference file) ─────────────────
  void _showToast(String msg, Color color) {
    if (!mounted) return;
    _removeToast();
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder: (ctx) => _TopToast(message: msg, color: color),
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
                  if (_loaded && _error == null) _buildSummaryCards(),
                  _buildBillsSection(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── App bar (blue gradient tile, matching the reference design) ────────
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
              Icons.receipt_long_rounded,
              size: 18,
              color: _kWhite,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Supplier Bills',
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
          if (_reportDateRange.isNotEmpty)
            Flexible(
              child: Text(
                _reportDateRange,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _kSubtext,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  // ── Filter card (week / from / to / session / bill type / supplier + Go) ─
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

          // Week selector
          _fieldLabel('Select Week'),
          const SizedBox(height: 4),
          _weekDropdown(),

          const SizedBox(height: 10),

          // From / To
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

          // Session + Bill type (Bill type locked to Milk, same as PHP)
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
                    _billTypeDropdown(),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Supplier search + Go
          _fieldLabel('Supplier'),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: _supplierSearchField()),
              const SizedBox(width: 8),
              SizedBox(
                height: 42,
                child: ElevatedButton.icon(
                  onPressed: _loading ? null : _loadReport,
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
          onChanged: (w) {
            if (w == null) return;
            setState(() {
              _selectedWeek = w;
              final start = _parseDdMmYyyy(w.startDate);
              final end = _parseDdMmYyyy(w.endDate);
              if (start != null) _fromDate = start;
              if (end != null) _toDate = end;
            });
          },
        ),
      ),
    );
  }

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

  Widget _billTypeDropdown() {
    // PHP dropdown only has "Milk Bills" — replicate.
    return Container(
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
            'Milk Bills',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
        ],
      ),
    );
  }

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
        const SizedBox(height: 4),
        // Quick-pick list of suppliers (a lightweight stand-in for the PHP
        // searchable dropdown; the search TextField above filters this list).
        if (_supplierSearchQuery.isNotEmpty)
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
                _supplierOptionTile('', 'All Suppliers'),
                ...filtered.map(
                  (s) => _supplierOptionTile(s.userId, s.display),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _supplierOptionTile(String id, String label) {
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
        color: selected ? _kPrimarySoft : _kWhite,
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

  // ── Summary cards (7 metrics, gradient tiles) ─────────────────────────
  Widget _buildSummaryCards() {
    final s = _summary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          _summaryCard(
            title: 'Regular Milk Price',
            icon: Icons.water_drop_rounded,
            gradient: const [Color(0xFF10B981), Color(0xFF059669)],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _metricRow(
                  'Original',
                  _formatIndianCurrency(s.regularMilkPriceOriginal),
                ),
                const SizedBox(height: 2),
                _metricRow(
                  'Updated',
                  _formatIndianCurrency(s.regularMilkPriceUpdated),
                ),
              ],
            ),
          ),
          _summaryCard(
            title: 'Regular Milk Qty',
            icon: Icons.scale_rounded,
            gradient: const [Color(0xFF10B981), Color(0xFF059669)],
            child: Text(
              '${s.regularMilkQuantity.toStringAsFixed(2)} Ltrs',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: _kWhite,
              ),
            ),
          ),
          _summaryCard(
            title: 'Buffalo Milk Price',
            icon: Icons.pets_rounded,
            gradient: const [Color(0xFFF59E0B), Color(0xFFD97706)],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _metricRow(
                  'Original',
                  _formatIndianCurrency(s.buffaloMilkPriceOriginal),
                ),
                const SizedBox(height: 2),
                _metricRow(
                  'Updated',
                  _formatIndianCurrency(s.buffaloMilkPriceUpdated),
                ),
              ],
            ),
          ),
          _summaryCard(
            title: 'Buffalo Milk Qty',
            icon: Icons.scale_rounded,
            gradient: const [Color(0xFFF59E0B), Color(0xFFD97706)],
            child: Text(
              '${s.buffaloMilkQuantity.toStringAsFixed(2)} Ltrs',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: _kWhite,
              ),
            ),
          ),
          _summaryCard(
            title: 'Total Original Amount',
            icon: Icons.calculate_rounded,
            gradient: const [Color(0xFF3B6FFF), Color(0xFF1D4ED8)],
            child: _currencyText(
              _formatIndianCurrency(s.totalAmount),
              const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: _kWhite,
              ),
            ),
          ),
          _summaryCard(
            title: 'Total Updated Amount',
            icon: Icons.currency_rupee_rounded,
            gradient: const [Color(0xFF3B6FFF), Color(0xFF1D4ED8)],
            child: _currencyText(
              _formatIndianCurrency(s.totalPrice),
              const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: _kWhite,
              ),
            ),
          ),
          _summaryCard(
            title: 'Total Bill Difference',
            icon: Icons.trending_up_rounded,
            gradient: const [Color(0xFFEF4444), Color(0xFFDC2626)],
            child: _currencyText(
              _formatIndianCurrency(s.totalBillDifference),
              const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: _kWhite,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricRow(String label, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        '$label: ',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: _kWhite,
        ),
      ),
      Flexible(
        child: _currencyText(
          value,
          const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: _kWhite,
          ),
        ),
      ),
    ],
  );

  Widget _summaryCard({
    required String title,
    required IconData icon,
    required List<Color> gradient,
    required Widget child,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 2-column layout on phone, 4-column on wider devices.
        final cardW =
            constraints.maxWidth > 700
                ? (constraints.maxWidth - 30) / 4
                : (constraints.maxWidth - 10) / 2;
        return SizedBox(
          width: cardW,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: gradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: gradient.first.withOpacity(0.25),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  top: -4,
                  right: -4,
                  child: Icon(
                    icon,
                    size: 44,
                    color: Colors.white.withOpacity(0.15),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _kWhite,
                      ),
                    ),
                    const SizedBox(height: 8),
                    child,
                  ],
                ),
              ],
            ),
          ),
        );
      },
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
    if (_loaded && _suppliersData.isEmpty) {
      return _emptyState();
    }
    if (!_loaded) return const SizedBox.shrink();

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
          const SizedBox(height: 4),
          const Text(
            'Change Type → CRate unlocks → adjust Reason → Save All Changes',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: _kSubtext,
            ),
          ),
          const SizedBox(height: 12),
          ..._suppliersData.map((s) => _supplierSection(s)),
        ],
      ),
    );
  }

  Widget _emptyState() => Padding(
    padding: const EdgeInsets.all(40),
    child: Column(
      children: const [
        Icon(Icons.receipt_long_outlined, size: 48, color: _kSubtext),
        SizedBox(height: 12),
        Text(
          'No bills found for the selected criteria',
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
          onPressed: _loadReport,
          style: ElevatedButton.styleFrom(
            backgroundColor: _kPrimary,
            foregroundColor: _kWhite,
          ),
          child: const Text('Retry'),
        ),
      ],
    ),
  );

  // ── One supplier card (header, product groups, bulk save) ────────────
  Widget _supplierSection(_SupplierEditable s) {
    // Aggregate totals for the supplier header (same as PHP).
    int billCount = 0;
    double totalQty = 0, regQty = 0, regPrice = 0, bufQty = 0, bufPrice = 0;
    double totalUpdated = 0;

    for (final g in s.groups) {
      for (final l in g.lines) {
        billCount++;
        totalQty += l.line.quantity;
        final updated =
            l.modified ? (l.crateNum * l.line.quantity) : l.line.price;
        totalUpdated += updated;
        if (l.line.isBuffalo) {
          bufQty += l.line.quantity;
          bufPrice += updated;
        } else {
          regQty += l.line.quantity;
          regPrice += updated;
        }
      }
    }

    final saving = _savingSupplierId == s.supplierId;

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
          // Header
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [_kPrimary, _kPrimaryDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.3),
                        ),
                      ),
                      child: Text(
                        s.supplierId.isEmpty ? 'N/A' : s.supplierId,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _kWhite,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        s.supplierName.isEmpty ? 'N/A' : s.supplierName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _kWhite,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _statPill(Icons.receipt_rounded, '$billCount Bills'),
                    _statPill(
                      Icons.scale_rounded,
                      '${totalQty.toStringAsFixed(2)} Qty',
                    ),
                    _statPill(
                      Icons.water_drop_rounded,
                      'Regular: ${regQty.toStringAsFixed(2)} L (${_formatIndianCurrency(regPrice)})',
                    ),
                    _statPill(
                      Icons.pets_rounded,
                      'Buffalo: ${bufQty.toStringAsFixed(2)} L (${_formatIndianCurrency(bufPrice)})',
                    ),
                    _statPill(
                      Icons.currency_rupee_rounded,
                      '${_formatIndianCurrency(totalUpdated)} Total',
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Product groups
          ...s.groups.map((g) => _productGroupTable(g)),

          // Save button
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: saving ? null : () => _saveSupplier(s),
                icon:
                    saving
                        ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _kWhite,
                          ),
                        )
                        : const Icon(Icons.save_rounded, size: 18),
                label: Text(
                  saving ? 'Saving...' : 'Save All Changes',
                  style: const TextStyle(
                    fontSize: 13.5,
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
          ),
        ],
      ),
    );
  }

  Widget _statPill(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withOpacity(0.1),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withOpacity(0.2)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: _kWhite.withOpacity(0.9)),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: _kWhite,
          ),
        ),
      ],
    ),
  );

  // ── Per-product table (horizontal scroll, same columns as PHP) ────────
  Widget _productGroupTable(_ProductGroupEditable g) {
    final isBuffalo = g.productName.toLowerCase().contains('buffalo');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
          color: isBuffalo ? const Color(0xFFFFF7ED) : const Color(0xFFECFDF5),
          child: Text(
            g.productName,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color:
                  isBuffalo ? const Color(0xFF9A3412) : const Color(0xFF065F46),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(_kBg),
            headingTextStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: _kSubtext,
            ),
            dataTextStyle: const TextStyle(fontSize: 12, color: _kInk),
            columnSpacing: 14,
            horizontalMargin: 12,
            columns: const [
              DataColumn(label: Text('Date')),
              DataColumn(label: Text('Ses')),
              DataColumn(label: Text('Qty')),
              DataColumn(label: Text('Deg')),
              DataColumn(label: Text('Fat')),
              DataColumn(label: Text('SNF')),
              DataColumn(label: Text('WC')),
              DataColumn(label: Text('CLR')),
              DataColumn(label: Text('Rate')),
              DataColumn(label: Text('Price')),
              DataColumn(label: Text('CRate')),
              DataColumn(label: Text('CPrice')),
              DataColumn(label: Text('Rate Δ')),
              DataColumn(label: Text('Bill Δ')),
              DataColumn(label: Text('Type')),
              DataColumn(label: Text('Reason')),
            ],
            rows: g.lines.map(_billRow).toList(),
          ),
        ),
      ],
    );
  }

  DataRow _billRow(_EditableLine e) {
    final l = e.line;
    final qCellStyle =
        l.isLowQuality
            ? const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: _kQualityLowInk,
            )
            : const TextStyle(fontSize: 12, color: _kInk);
    final qCellBg = l.isLowQuality ? _kQualityLowBg : Colors.transparent;

    Widget qCell(String? v) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      color: qCellBg,
      child: Text(
        v == null ? 'N/A' : v,
        style: qCellStyle,
        textAlign: TextAlign.center,
      ),
    );

    return DataRow(
      color: WidgetStateProperty.all(
        l.billGenerationComplete ? const Color(0xFFF0F9FF) : _kWhite,
      ),
      cells: [
        DataCell(Text(_formatDisplayDate(l.date))),
        DataCell(Text(l.session)),
        DataCell(Text('${l.quantity.toStringAsFixed(2)} ${l.unitName}')),
        DataCell(qCell(l.degree?.toStringAsFixed(2))),
        DataCell(qCell(l.fat?.toStringAsFixed(2))),
        DataCell(qCell(l.snf?.toStringAsFixed(2))),
        DataCell(qCell(l.wc?.toStringAsFixed(0))),
        DataCell(qCell(l.clr?.toStringAsFixed(2))),
        DataCell(
          _currencyText(
            _formatIndianCurrency(l.rate),
            const TextStyle(fontSize: 12, color: _kInk),
          ),
        ),
        DataCell(
          _currencyText(
            _formatIndianCurrency(l.price),
            const TextStyle(fontSize: 12, color: _kInk),
          ),
        ),
        // CRate — editable (disabled until Type changes, or locked if generated)
        DataCell(
          SizedBox(
            width: 70,
            child: TextField(
              controller: e.crateCtrl,
              enabled: !e.isGenerated && e.modified,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: TextStyle(
                fontSize: 12,
                color: e.crateHighlighted ? _kCrateHighlightBorder : _kInk,
                fontWeight: FontWeight.w700,
              ),
              decoration: InputDecoration(
                isCollapsed: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 6,
                ),
                filled: true,
                fillColor:
                    e.crateHighlighted
                        ? _kCrateHighlightBg
                        : Colors.transparent,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(
                    color:
                        e.crateHighlighted ? _kCrateHighlightBorder : _kBorder,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(
                    color:
                        e.crateHighlighted ? _kCrateHighlightBorder : _kBorder,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: const BorderSide(color: _kPrimary),
                ),
              ),
              onChanged: (v) => _onCrateChanged(e, v),
            ),
          ),
        ),
        DataCell(
          _currencyText(
            _formatIndianCurrency(
              e.modified ? (e.crateNum * l.quantity) : l.cPrice,
            ),
            const TextStyle(fontSize: 12, color: _kInk),
          ),
        ),
        DataCell(Text((l.rateDifference ?? 0).toStringAsFixed(2))),
        DataCell(
          Text(
            (e.modified ? ((e.crateNum * l.quantity) - l.price) : l.billDiff)
                .toStringAsFixed(2),
          ),
        ),
        // Type dropdown
        DataCell(
          SizedBox(
            width: 130,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: e.billType,
                style: const TextStyle(fontSize: 12, color: _kInk),
                onChanged:
                    e.isGenerated
                        ? null
                        : (v) {
                          if (v == null) return;
                          _onTypeChanged(e, v);
                        },
                items:
                    _billTypeOptions
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
              ),
            ),
          ),
        ),
        // Reason textarea
        DataCell(
          SizedBox(
            width: 160,
            child: TextField(
              controller: e.reasonCtrl,
              enabled: !e.isGenerated && e.modified,
              maxLines: 2,
              minLines: 1,
              style: const TextStyle(fontSize: 12, color: _kInk),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 6,
                ),
                filled: true,
                fillColor: Colors.transparent,
                hintText: 'Enter reason...',
                hintStyle: const TextStyle(
                  fontSize: 11,
                  color: _kSubtextLighter,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: const BorderSide(color: _kPrimary),
                ),
              ),
              onChanged: (_) {
                e.modified = true;
              },
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Centered toast (matches DeliveryApprovalScreen._TopToast exactly)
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
