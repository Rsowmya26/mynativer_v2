// lib/screens/StockApproval/stock_approval_screen.dart
//
// Mobile port of ManualVsStockApproval.php (Manual vs Live Stock Approval).
// Module tag : stock_approval_crista
// Department : Admin
//
// API request tags used (same as the web page, sent through ApiService):
//   get_product_category_list      → category filter
//   get_product_category           → product filter (by category)
//   manual_vs_live_stock           → list + per-product detail for the action sheet
//                                    (vcon.business_type: all | hyviun | velon)
//   get_purchase_details           → purchase drill-down
//   get_sales_details              → sales drill-down
//   get_wastage_details            → wastage drill-down + tolerance
//   get_claimed_wastage_details    → claimed drill-down + tolerance
//   product_stock_details          → day-wise stock history ("Details")
//   user_dropdown_list             → "Select User" in the action sheet
//   stock_approval                 → APPROVE
//   update_manual_stock            → SAVE manual closing stock
//   (image) StockImageUpload.php   → closing-stock photo upload (multipart)
//
// Extra packages needed (add to pubspec.yaml if not already present):
//   http: ^1.2.0
//   image_picker: ^1.0.7

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart' show Printing;
import '../../services/api_service.dart';
import '../../services/image_processor.dart';
import '../../mixins/page_analytics_mixin.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CONSTANTS (taken from the PHP page)
// ─────────────────────────────────────────────────────────────────────────────
const String _kImageUploadUrl =
    'https://inferon.in/poc/spotcat/api/StockReport/StockImageUpload.php';
const String _kImageBaseUrl = 'https://inferon.in/poc/crums/';
const int _kPageSize = 50;

/// Yesterday's stock can still be actioned until this hour (24h clock).
/// NOTE: the PHP code says `hour < 15` although its comment says "11:59 AM".
/// Kept at 15 to match what the web page actually does — change here if the
/// intended cut-off is 11:59.
const int _kYesterdayCutoffHour = 15;

/// The PHP page only *warns* when claimed qty crosses its limit and still lets
/// the user approve (only the wastage limit blocks). Set true to block both.
const bool _kBlockOnClaimedLimit = false;

// ─────────────────────────────────────────────────────────────────────────────
// SMALL HELPERS
// ─────────────────────────────────────────────────────────────────────────────
double _num(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString().replaceAll(',', '').trim()) ?? 0;
}

String _s(dynamic v, [String d = '']) {
  if (v == null) return d;
  final t = v.toString();
  return t.isEmpty ? d : t;
}

String _f2(num v) => v.toStringAsFixed(2);

/// 13285.45 → "13,285.45"  ·  132854.5 → "1,32,854.50"  (Indian / INR grouping)
String _inr(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var whole = parts[0];
  if (whole.length > 3) {
    final last3 = whole.substring(whole.length - 3);
    var rest = whole.substring(0, whole.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    whole = '${groups.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$whole.${parts[1]}';
}

/// value ÷ qty, or null when qty is 0.
num? _rateOf(num value, num qty) => qty > 0 ? value / qty : null;

/// Last 8 characters of an id ("TFMU_00002639" → "00002639").
String _last8(dynamic raw) {
  final t = _s(raw);
  if (t.isEmpty) return '';
  return t.length <= 8 ? t : t.substring(t.length - 8);
}

/// "₹ 13,285.45" — the symbol is smaller + lighter, one space before the value.
Widget _rupee(
  num v, {
  double size = 13,
  FontWeight weight = FontWeight.w800,
  Color color = const Color(0xFF111318),
}) => Text.rich(
  TextSpan(
    children: [
      TextSpan(
        text: '₹ ',
        style: TextStyle(
          fontSize: size * 0.72,
          fontWeight: FontWeight.w400,
          color: color.withOpacity(0.55),
        ),
      ),
      TextSpan(
        text: _inr(v),
        style: TextStyle(fontSize: size, fontWeight: weight, color: color),
      ),
    ],
  ),
);

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _list(dynamic v) =>
    v is List
        ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

bool _truthy(dynamic v) {
  if (v == null) return false;
  if (v is bool) return v;
  if (v is num) return v != 0;
  final s = v.toString().toLowerCase().trim();
  return s.isNotEmpty && s != '0' && s != 'false';
}

/// Mirrors JavaScript's `v == false` (null/undefined are NOT == false).
bool _looseFalse(dynamic v) {
  if (v == null) return false;
  if (v is bool) return !v;
  if (v is num) return v == 0;
  if (v is String) return v.trim().isEmpty || v.trim() == '0';
  return false;
}

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const List<String> _mon = [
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

/// "2026-11-03" → "03 Nov 26". Falls back to the raw string.
String _fmtShort(dynamic raw) {
  final s = _s(raw);
  if (s.isEmpty) return 'N/A';
  final d = DateTime.tryParse(s.contains(' ') ? s.replaceFirst(' ', 'T') : s);
  if (d == null) return s;
  return '${d.day.toString().padLeft(2, '0')} ${_mon[d.month - 1]} ${d.year.toString().substring(2)}';
}

String _fmtLong(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_mon[d.month - 1]} ${d.year}';

/// DateTime → "04 Dec 2026 04:15:12 PM"
String _fmtDateTime12(DateTime d) {
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final ampm = d.hour >= 12 ? 'PM' : 'AM';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)} ${_mon[d.month - 1]} ${d.year} '
      '${two(h12)}:${two(d.minute)}:${two(d.second)} $ampm';
}

// ─────────────────────────────────────────────────────────────────────────────
// MODEL — one row of manual_vs_live_stock → data[]
// ─────────────────────────────────────────────────────────────────────────────
enum _MatchStatus { stockOk, stockError, missedCheck, noVerification, noLive }

class StockItem {
  final String productId;
  final String productName;
  final String categoryId;
  final String categoryName;
  final String unit;
  final String qsProductId;
  final String stockId;
  final String nslDate;
  final bool hasLiveData;
  final bool hasManualEntry;
  final bool manualEntryIsFalse; // JS: has_manual_entry == false
  final bool noLast5DaysEntry; //   JS: has_last_5_days_entry == false
  final bool perfectMatch;
  final double opening;
  final double purchase;
  final double sales;
  final double liveClosing;
  final double wastage;
  final double claimed;
  final double variance; // variance.closing_stock  (the "Difference")
  final double actualSalesPrice;
  final double tolerancePct;
  final double? manualClosing;
  final String businessType; // "hyviun" | "velon" | ""

  const StockItem({
    required this.productId,
    required this.productName,
    required this.categoryId,
    required this.categoryName,
    required this.unit,
    required this.qsProductId,
    required this.stockId,
    required this.nslDate,
    required this.hasLiveData,
    required this.hasManualEntry,
    required this.manualEntryIsFalse,
    required this.noLast5DaysEntry,
    required this.perfectMatch,
    required this.opening,
    required this.purchase,
    required this.sales,
    required this.liveClosing,
    required this.wastage,
    required this.claimed,
    required this.variance,
    required this.actualSalesPrice,
    required this.tolerancePct,
    required this.manualClosing,
    this.businessType = '',
  });

  factory StockItem.fromJson(Map<String, dynamic> j) {
    final live = _map(j['live_stock']);
    final manual = _map(j['manual_stock']);
    final varMap = _map(j['variance']);
    final varStatus = _map(j['variance_status']);
    final pricing = _map(j['pricing_info']);
    final shelf = _map(j['shelf_life_info']);

    final productId = _s(j['product_id']);
    final stockId = _s(
      manual['stock_id'] ??
          j['stock_id'] ??
          varMap['stock_id'] ??
          live['stock_id'],
      productId,
    );

    return StockItem(
      productId: productId,
      productName: _s(j['product_name'], 'N/A'),
      categoryId: _s(j['category_id']),
      categoryName: _s(j['category_name']),
      unit: _s(j['unit']),
      qsProductId: _s(j['qs_product_id'], productId),
      stockId: stockId,
      nslDate: _s(shelf['shelf_life_end_date_formatted'], 'N/A'),
      hasLiveData: _truthy(j['has_live_data']),
      hasManualEntry: _truthy(j['has_manual_entry']),
      manualEntryIsFalse: _looseFalse(j['has_manual_entry']),
      noLast5DaysEntry: _looseFalse(j['has_last_5_days_entry']),
      perfectMatch: varStatus['perfect_match'] == true,
      opening: _num(live['opening_stock']),
      purchase: _num(live['today_purchase']),
      sales: _num(live['today_sales']),
      liveClosing: _num(live['closing_stock']),
      wastage: _num(live['today_wastage']),
      claimed: _num(live['today_claimed_wastage']),
      variance: _num(varMap['closing_stock']),
      actualSalesPrice: _num(pricing['actual_sales_price']),
      tolerancePct: _num(j['tolerance_percentage']),
      manualClosing:
          manual['closing_stock'] == null
              ? null
              : _num(manual['closing_stock']),
      businessType: _s(j['business_type']).trim().toLowerCase(),
    );
  }

  /// Same decision tree as the PHP `matchStatus` block.
  _MatchStatus get status {
    if (!hasLiveData) return _MatchStatus.noLive;
    final hasActivity = sales > 0 || purchase > 0;
    if (hasActivity && manualEntryIsFalse) return _MatchStatus.missedCheck;
    if (hasManualEntry) {
      return perfectMatch ? _MatchStatus.stockOk : _MatchStatus.stockError;
    }
    return _MatchStatus.noVerification;
  }
}

class _StatusInfo {
  final String label;
  final Color color;
  final IconData icon;
  const _StatusInfo(this.label, this.color, this.icon);
}

/// Label / colour / icon for a stock row (shared by the list card and the
/// details page).
_StatusInfo _statusOf(StockItem item) {
  switch (item.status) {
    case _MatchStatus.stockOk:
      return const _StatusInfo(
        'STOCK OK',
        Color(0xFF10B981),
        Icons.check_circle_rounded,
      );
    case _MatchStatus.stockError:
      return const _StatusInfo(
        'STOCK ERROR',
        Color(0xFFEF4444),
        Icons.cancel_rounded,
      );
    case _MatchStatus.missedCheck:
      return const _StatusInfo(
        'MISSED CHECK',
        Color(0xFFF59E0B),
        Icons.warning_amber_rounded,
      );
    case _MatchStatus.noVerification:
      return const _StatusInfo(
        'NO VERIFICATION',
        Color(0xFF6B7280),
        Icons.help_outline_rounded,
      );
    case _MatchStatus.noLive:
      return const _StatusInfo(
        'NO LIVE DATA',
        Color(0xFF6B7280),
        Icons.sensors_off_rounded,
      );
  }
}

String _priceText(double v) => '₹${_f2(v)}';
String _tolText(double v) => '${_f2(v)}% TOL';

/// Status badge: light tint of the status colour, coloured border, icon + text.
Widget _statusBadge(_StatusInfo st) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
  decoration: BoxDecoration(
    color: st.color.withOpacity(0.10),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: st.color, width: 1.2),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(st.icon, size: 14, color: st.color),
      const SizedBox(width: 4),
      Text(
        st.label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: st.color,
        ),
      ),
    ],
  ),
);

class _Opt {
  final String id;
  final String label;
  const _Opt(this.id, this.label);
}

// ─── Business Types ────────────────────────────────────────────────────────
// Same set / logos as UniversalProductCreationScreen.
// manual_vs_live_stock accepts vcon.business_type = 'all' | 'hyviun' | 'velon'
// and returns business_type on every row.
class _BusinessTypeOption {
  final String value; // sent to / received from the API
  final String label;
  final String asset; // logo shown in avatars
  final Color color;
  const _BusinessTypeOption({
    required this.value,
    required this.label,
    required this.asset,
    required this.color,
  });
}

const List<_BusinessTypeOption> _kBusinessTypes = [
  _BusinessTypeOption(
    value: 'hyviun',
    label: 'Hyviun',
    asset: 'assets/hyviun.png',
    color: Color(0xFF2563EB),
  ),
  _BusinessTypeOption(
    value: 'velon',
    label: 'Velon',
    asset: 'assets/velon.jpeg',
    color: Color(0xFFD97706), // amber
  ),
];

_BusinessTypeOption? _businessOption(String? value) {
  final v = (value ?? '').trim().toLowerCase();
  for (final o in _kBusinessTypes) {
    if (o.value == v) return o;
  }
  return null;
}

/// Round logo avatar for a business type (hyviun.png / velon.jpeg).
/// Falls back to a store icon when the type is empty or unknown.
class _BusinessAvatar extends StatelessWidget {
  final String? businessType;
  final double size;
  const _BusinessAvatar({required this.businessType, this.size = 38});

  @override
  Widget build(BuildContext context) {
    final opt = _businessOption(businessType);
    final fallback = Container(
      color: _kSurface,
      alignment: Alignment.center,
      child: Icon(
        Icons.storefront_outlined,
        size: size * 0.5,
        color: _kInkLight,
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(
          color: (opt?.color ?? _kBorder).withOpacity(0.35),
          width: 1.2,
        ),
      ),
      child: ClipOval(
        child:
            opt == null
                ? fallback
                : Image.asset(
                  opt.asset,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => fallback,
                ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class StockApprovalScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  const StockApprovalScreen({Key? key, required this.employee})
    : super(key: key);

  @override
  State<StockApprovalScreen> createState() => _StockApprovalScreenState();
}

class _StockApprovalScreenState extends State<StockApprovalScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Admin';

  @override
  String getAnalyticsPageName() => 'StockApproval';

  // palette (same as the other dept screens)
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _success = Color(0xFF10B981);
  static const List<Color> _headerGradient = [
    Color(0xFF5B6CFF),
    Color(0xFF4F46E5),
  ];

  late final ApiService _api;

  // data
  List<StockItem> _items = [];
  int _totalProducts = 0;
  int _page = 1;
  int _totalPages = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String _error = '';

  // filters
  DateTime _date = DateTime.now();
  String _categoryId = '';
  String _categoryName = '';
  String _productId = '';
  String _productName = '';
  String _statusFilter = '';
  String _businessType = ''; // '' = All  |  'hyviun'  |  'velon'
  String _sortBy = ''; // '' = default order
  String _sortDir = 'desc'; // 'asc' (↑ low→high) | 'desc' (↓ high→low)

  // search (product name / category) + summary-card counts
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  String _search = '';
  bool _searchOpen = false;
  int _reqSeq = 0; // drops stale responses when the user types quickly
  int _sumTotal = 0;
  int _sumOk = 0;
  int _sumError = 0;
  int _sumMissed = 0;

  // filter source lists
  List<_Opt> _categories = [];
  List<_Opt> _products = [];
  bool _categoriesLoading = false;
  bool _productsLoading = false;

  static const List<_Opt> _statusOpts = [
    _Opt('', 'All'),
    _Opt('stock_ok', 'Stock OK'),
    _Opt('stock_error', 'Stock Error'),
    _Opt('missed_check', 'Missed Check'),
    _Opt('no_verification', 'No Verification'),
  ];

  /// Sort keys match the `sort_by` values accepted by ManualVsLiveStock.php.
  static const List<_Opt> _sortOpts = [
    _Opt('', 'Default'),
    _Opt('name', 'Product Name'),
    _Opt('opening', 'Opening'),
    _Opt('purchase', 'Purchase'),
    _Opt('sales', 'Sales'),
    _Opt('closing', 'Closing'),
    _Opt('in_hand', 'In Hand'),
    _Opt('wastage', 'Wastage'),
    _Opt('claimed', 'Claimed'),
    _Opt('difference', 'Difference'),
  ];

  int get _activeFilterCount {
    var n = 0;
    if (_sortBy.isNotEmpty) n++;
    if (_categoryId.isNotEmpty) n++;
    if (_productId.isNotEmpty) n++;
    if (_statusFilter.isNotEmpty) n++;
    if (_businessType.isNotEmpty) n++;
    return n;
  }

  String get _employeeId => _s(widget.employee['employee_id']);
  String get _employeeName =>
      _s(widget.employee['employee_name'] ?? widget.employee['name']);

  @override
  void initState() {
    super.initState();
    _api = ApiService();
    _loadCategories();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Search ────────────────────────────────────────────────────────────────
  void _onSearchChanged(String v) {
    setState(() {}); // refresh the clear (x) button
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      final q = v.trim();
      if (q == _search) return;
      _search = q;
      _load();
    });
  }

  void _applySearchNow(String v) {
    _searchDebounce?.cancel();
    final q = v.trim();
    if (q == _search) return;
    _search = q;
    _load();
  }

  void _toggleSearch() {
    if (_searchOpen) {
      // collapsing also clears the search
      _searchDebounce?.cancel();
      _searchCtrl.clear();
      final had = _search.isNotEmpty;
      setState(() {
        _searchOpen = false;
        _search = '';
      });
      if (had) _load();
    } else {
      setState(() => _searchOpen = true);
    }
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    setState(() {});
    if (_search.isNotEmpty) {
      _search = '';
      _load();
    }
  }

  // ── Loading ───────────────────────────────────────────────────────────────
  Future<void> _loadCategories() async {
    if (_categoriesLoading) return;
    setState(() => _categoriesLoading = true);
    try {
      final res = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: {},
        requireAuth: true,
      );
      final content = _map(res['content']);
      if (content['error'] == true) throw Exception(content['message']);
      final cats = _list(content['product_category']);
      if (!mounted) return;
      setState(() {
        _categories =
            cats
                .map(
                  (c) =>
                      _Opt(_s(c['category_id']), _s(c['category_name'], '—')),
                )
                .toList();
        _categoriesLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _categoriesLoading = false);
    }
  }

  Future<void> _loadProducts(String categoryId) async {
    if (categoryId.isEmpty) {
      setState(() => _products = []);
      return;
    }
    setState(() => _productsLoading = true);
    try {
      final res = await _api.callApi(
        requestTag: 'get_product_category',
        vcon: {'category_id': categoryId},
        requireAuth: true,
      );
      final content = _map(res['content']);
      if (content['error'] == true) throw Exception(content['message']);
      final prods =
          _list(
            content['products'],
          ).where((p) => _s(p['category_id']) == categoryId).toList();
      if (!mounted) return;
      setState(() {
        _products =
            prods
                .map((p) => _Opt(_s(p['product_id']), _s(p['product_name'])))
                .toList();
        _productsLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _productsLoading = false);
    }
  }

  Future<void> _load({bool reset = true}) async {
    if (!mounted) return;
    if (reset) _page = 1;
    final seq = ++_reqSeq;
    setState(() {
      if (reset) {
        _loading = true;
      } else {
        _loadingMore = true;
      }
      _error = '';
    });

    try {
      final vcon = <String, dynamic>{
        'date': _ymd(_date),
        'page': _page,
        'limit': _kPageSize,
      };
      if (_categoryId.isNotEmpty) vcon['category_id'] = _categoryId;
      if (_productId.isNotEmpty) vcon['product_id'] = _productId;
      // 'all' | 'hyviun' | 'velon'  (the API expects 'all' when unfiltered)
      vcon['business_type'] = _businessType.isEmpty ? 'all' : _businessType;
      if (_statusFilter.isNotEmpty) vcon['match_status'] = _statusFilter;
      if (_search.isNotEmpty) vcon['search'] = _search;
      if (_sortBy.isNotEmpty) {
        vcon['sort_by'] = _sortBy;
        vcon['sort_dir'] = _sortDir;
      }

      final res = await _api.callApi(
        requestTag: 'manual_vs_live_stock',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted || seq != _reqSeq) return;

      final content = _map(res['content']);
      if (content['error'] == true) {
        throw Exception(_s(content['message'], 'Failed to load stock data'));
      }

      final rows = _list(content['data']).map(StockItem.fromJson).toList();
      // Same two-level sort as the web page, applied per page:
      //   1) Difference ascending (most negative first)  2) Sales descending
      // Skipped when the user picked a sort — the server already ordered
      // the full list, so the page order must be kept as received.
      if (_sortBy.isEmpty) {
        rows.sort((a, b) {
          if (a.variance != b.variance) return a.variance.compareTo(b.variance);
          return b.sales.compareTo(a.sales);
        });
      }

      final pg = _map(content['pagination']);
      final meta = _map(content['metadata']);
      final sm = _map(meta['status_summary']);

      setState(() {
        _sumTotal = _num(sm['total_products']).toInt();
        _sumOk = _num(sm['stock_ok']).toInt();
        _sumError = _num(sm['stock_error']).toInt();
        _sumMissed = _num(sm['missed_check']).toInt();
        _items = reset ? rows : [..._items, ...rows];
        _page = (_num(pg['page']).toInt() == 0) ? 1 : _num(pg['page']).toInt();
        _totalPages =
            (_num(pg['total_pages']).toInt() == 0)
                ? 1
                : _num(pg['total_pages']).toInt();
        _totalProducts = _num(meta['record_count']).toInt();
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || seq != _reqSeq) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
        _loadingMore = false;
        if (!reset && _page > 1) _page--;
      });
    }
  }

  void _loadMore() {
    if (_loadingMore || _loading || _page >= _totalPages) return;
    _page++;
    _load(reset: false);
  }

  // ── Action-allowed rule (mirrors `isActionAllowedDate` in the PHP) ─────────
  bool get _isActionAllowedDate {
    final now = DateTime.now();
    final today = _ymd(now);
    final yesterday = _ymd(now.subtract(const Duration(days: 1)));
    final sel = _ymd(_date);
    if (sel == today) return true;
    return sel == yesterday && now.hour < _kYesterdayCutoffHour;
  }

  void _toast(String msg, {bool isError = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? _danger : _success,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  // BUILD
  // ═════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.pop(context);
          },
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: _headerGradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.rule_rounded, size: 20, color: _white),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Stock Approval',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
      ),
      body: Column(children: [_buildTopBar(), Expanded(child: _buildBody())]),
    );
  }

  // ── Top bar:  ‹  date  ›  + filter button ───────────────────────────────────
  bool get _isToday => _ymd(_date) == _ymd(DateTime.now());

  void _shiftDate(int days) {
    final next = _date.add(Duration(days: days));
    if (next.isAfter(DateTime.now())) return;
    HapticFeedback.selectionClick();
    setState(() => _date = next);
    _load();
  }

  Widget _arrowBtn(IconData icon, bool enabled, VoidCallback onTap) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 38,
        height: 40,
        child: Icon(icon, size: 20, color: enabled ? _accent : _border),
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      color: _white,
      child: Column(
        children: [
          _buildDateFilterRow(),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child:
                _searchOpen
                    ? _buildSearchField()
                    : const SizedBox(width: double.infinity),
          ),
          _buildSummaryCards(),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: SizedBox(
        height: 40,
        child: TextField(
          controller: _searchCtrl,
          autofocus: true,
          onChanged: _onSearchChanged,
          onSubmitted: _applySearchNow,
          textInputAction: TextInputAction.search,
          style: const TextStyle(fontSize: 14, color: _ink),
          decoration: InputDecoration(
            hintText: 'Search product or category',
            hintStyle: const TextStyle(fontSize: 13, color: _inkLight),
            prefixIcon: const Icon(
              Icons.search_rounded,
              size: 20,
              color: _accent,
            ),
            suffixIcon:
                _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      color: _inkLight,
                      onPressed: _clearSearch,
                    ),
            filled: true,
            fillColor: const Color(0xFFEEF2FF),
            contentPadding: EdgeInsets.zero,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFDDE3FF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _accent, width: 1.4),
            ),
          ),
        ),
      ),
    );
  }

  // 4 summary cards — same size/shape as the reference (≈80 x 48, radius 12,
  // 8px gap, blue→violet gradient). The active status is shown by a small
  // white pill under the label + soft glow (no outline, so size never shifts).
  Widget _buildSummaryCards() {
    const grad = [Color(0xFF3F7DFF), Color(0xFF6C4DF2)];

    Widget card(String label, int value, String statusId) {
      final selected = _statusFilter == statusId;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            if (_statusFilter == statusId) return;
            HapticFeedback.selectionClick();
            setState(() => _statusFilter = statusId);
            _load();
          },
          child: Container(
            height: 48,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: grad,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow:
                  selected
                      ? const [
                        BoxShadow(
                          color: Color(0x666C4DF2),
                          blurRadius: 8,
                          offset: Offset(0, 3),
                        ),
                      ]
                      : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$value',
                        style: const TextStyle(
                          fontSize: 17,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: _white,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 10.5,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            color: _white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  Positioned(
                    bottom: 3,
                    child: Container(
                      width: 16,
                      height: 3,
                      decoration: BoxDecoration(
                        color: _white,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      color: const Color(0xFFF3F4F6),
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      child: Row(
        children: [
          card('Total Products', _sumTotal, ''),
          card('Stock OK', _sumOk, 'stock_ok'),
          card('Stock Error', _sumError, 'stock_error'),
          card('Missed Check', _sumMissed, 'missed_check'),
        ],
      ),
    );
  }

  Widget _buildDateFilterRow() {
    final active = _activeFilterCount > 0;
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFEEF2FF),
                border: Border.all(color: const Color(0xFFDDE3FF)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  _arrowBtn(
                    Icons.chevron_left_rounded,
                    true,
                    () => _shiftDate(-1),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _pickDate,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.calendar_month_rounded,
                            size: 16,
                            color: _ink,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _fmtLong(_date),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _arrowBtn(
                    Icons.chevron_right_rounded,
                    !_isToday,
                    () => _shiftDate(1),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: _toggleSearch,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: (_searchOpen || _search.isNotEmpty) ? _accent : _white,
                border: Border.all(
                  color:
                      (_searchOpen || _search.isNotEmpty) ? _accent : _border,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _searchOpen ? Icons.close_rounded : Icons.search_rounded,
                size: 20,
                color: (_searchOpen || _search.isNotEmpty) ? _white : _inkLight,
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _showFilterSheet,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: active ? _accent : _white,
                border: Border.all(color: active ? _accent : _border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    Icons.tune_rounded,
                    size: 18,
                    color: active ? _white : _inkLight,
                  ),
                  if (active)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: const BoxDecoration(
                          color: _white,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '$_activeFilterCount',
                            style: const TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              color: _accent,
                            ),
                          ),
                        ),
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

  // ── Body: loading / error / empty / list ───────────────────────────────────
  Widget _buildBody() {
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error.isNotEmpty && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 48, color: _danger),
              const SizedBox(height: 12),
              Text(
                _error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _inkLight, fontSize: 13),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => _load(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.15),
            Icon(
              Icons.search_off_rounded,
              size: 56,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text(
                'No stock records found for the selected filters',
                textAlign: TextAlign.center,
                style: TextStyle(color: _inkLight, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _items.length + 1,
        itemBuilder: (ctx, i) {
          if (i == _items.length) return _buildFooter();
          final item = _items[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _StockCard(
              item: item,
              onTap: () => _openDetailsPage(item),
              onPurchase: () => _openPurchase(item),
              onSales: () => _openSales(item),
              onWastage: () => _openWastage(item),
              onClaimed: () => _openClaimed(item),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFooter() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_error.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: TextButton(
            onPressed: _loadMore,
            child: Text('$_error — tap to retry'),
          ),
        ),
      );
    }
    if (_page < _totalPages) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: OutlinedButton(
            onPressed: _loadMore,
            child: Text('Load more  (page $_page of $_totalPages)'),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(
          '${_items.length} of $_totalProducts products',
          style: const TextStyle(fontSize: 11, color: _inkLight),
        ),
      ),
    );
  }

  // ── Date picker ────────────────────────────────────────────────────────────
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: _accent,
                onPrimary: _white,
                surface: _white,
                onSurface: _ink,
              ),
            ),
            child: child!,
          ),
    );
    if (picked != null && _ymd(picked) != _ymd(_date)) {
      setState(() => _date = picked);
      _load();
    }
  }

  // ── Filter sheet: left tabs + option list (Stock Status • Category • Product)
  void _showFilterSheet() {
    HapticFeedback.lightImpact();
    if (_categories.isEmpty) _loadCategories();
    if (_categoryId.isNotEmpty && _products.isEmpty) _loadProducts(_categoryId);

    var tmpStatus = _statusFilter;
    var tmpBusiness = _businessType;
    var tmpCatId = _categoryId;
    var tmpCatName = _categoryName;
    var tmpProdId = _productId;
    var tmpProdName = _productName;
    var tmpSortBy = _sortBy;
    var tmpSortDir = _sortDir;
    var tab = 0; // 0 status, 1 category, 2 product, 3 sort, 4 business type
    var query = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setSheet) {
              const tabs = [
                'Stock Status',
                'Category',
                'Product',
                'Sort By',
                'Business Type',
              ];

              List<_Opt> options() {
                switch (tab) {
                  case 0:
                    return _statusOpts;
                  case 1:
                    return [const _Opt('', 'All'), ..._categories];
                  case 4:
                    return [
                      const _Opt('', 'All'),
                      for (final b in _kBusinessTypes) _Opt(b.value, b.label),
                    ];
                  default:
                    return [const _Opt('', 'All'), ..._products];
                }
              }

              String selectedId() =>
                  tab == 0
                      ? tmpStatus
                      : tab == 1
                      ? tmpCatId
                      : tab == 4
                      ? tmpBusiness
                      : tmpProdId;

              Future<void> select(_Opt o) async {
                if (tab == 0) {
                  setSheet(() => tmpStatus = o.id);
                } else if (tab == 4) {
                  setSheet(() => tmpBusiness = o.id);
                } else if (tab == 1) {
                  setSheet(() {
                    tmpCatId = o.id;
                    tmpCatName = o.label == 'All' ? '' : o.label;
                    tmpProdId = '';
                    tmpProdName = '';
                  });
                  if (o.id.isEmpty) {
                    setState(() => _products = []);
                  } else {
                    await _loadProducts(o.id);
                    if (mounted) setSheet(() {});
                  }
                } else {
                  setSheet(() {
                    tmpProdId = o.id;
                    tmpProdName = o.label == 'All' ? '' : o.label;
                  });
                }
              }

              Widget tabItem(int i) {
                final sel = tab == i;
                final hasValue =
                    i == 0
                        ? tmpStatus.isNotEmpty
                        : i == 1
                        ? tmpCatId.isNotEmpty
                        : i == 2
                        ? tmpProdId.isNotEmpty
                        : i == 3
                        ? tmpSortBy.isNotEmpty
                        : tmpBusiness.isNotEmpty;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap:
                      () => setSheet(() {
                        tab = i;
                        query = '';
                      }),
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: sel ? _accent : Colors.transparent,
                      border: const Border(
                        bottom: BorderSide(color: _border, width: 0.6),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            tabs[i],
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  sel ? FontWeight.w700 : FontWeight.w500,
                              color: sel ? _white : _ink,
                            ),
                          ),
                        ),
                        if (hasValue && !sel)
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: _accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget optionRow(_Opt o) {
                final sel = selectedId() == o.id;
                return InkWell(
                  onTap: () => select(o),
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: sel ? _accentSoft : _white,
                      border: const Border(
                        bottom: BorderSide(color: _border, width: 0.6),
                      ),
                    ),
                    child: Row(
                      children: [
                        if (tab == 4) ...[
                          _BusinessAvatar(
                            businessType: o.id.isEmpty ? null : o.id,
                            size: 30,
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Text(
                            o.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight:
                                  sel ? FontWeight.w700 : FontWeight.w500,
                              color: sel ? _accent : _ink,
                            ),
                          ),
                        ),
                        if (sel)
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 22,
                            color: _accent,
                          ),
                      ],
                    ),
                  ),
                );
              }

              // One sort row: label + ↑ / ↓ buttons (the active one is filled).
              Widget sortRow(_Opt o) {
                final sel = tmpSortBy == o.id;
                Widget arrow(IconData icon, String dir, String tip) {
                  final on = sel && tmpSortDir == dir;
                  return Tooltip(
                    message: tip,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap:
                          () => setSheet(() {
                            tmpSortBy = o.id;
                            tmpSortDir = dir;
                          }),
                      child: Container(
                        width: 34,
                        height: 34,
                        margin: const EdgeInsets.only(left: 6),
                        decoration: BoxDecoration(
                          color: on ? _accent : _surface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          icon,
                          size: 18,
                          color: on ? _white : _inkLight,
                        ),
                      ),
                    ),
                  );
                }

                final isName = o.id == 'name';
                return InkWell(
                  onTap:
                      () => setSheet(() {
                        tmpSortBy = o.id;
                        if (o.id.isEmpty) tmpSortDir = 'desc';
                      }),
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: sel ? _accentSoft : _white,
                      border: const Border(
                        bottom: BorderSide(color: _border, width: 0.6),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            o.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight:
                                  sel ? FontWeight.w700 : FontWeight.w500,
                              color: sel ? _accent : _ink,
                            ),
                          ),
                        ),
                        if (o.id.isEmpty)
                          (sel
                              ? const Icon(
                                Icons.check_circle_rounded,
                                size: 22,
                                color: _accent,
                              )
                              : const SizedBox.shrink())
                        else ...[
                          arrow(
                            Icons.arrow_upward_rounded,
                            'asc',
                            isName ? 'A → Z' : 'Low → High',
                          ),
                          arrow(
                            Icons.arrow_downward_rounded,
                            'desc',
                            isName ? 'Z → A' : 'High → Low',
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }

              Widget rightPanel() {
                if (tab == 3) {
                  return Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                        color: _surface,
                        child: Row(
                          children: const [
                            Icon(
                              Icons.arrow_upward_rounded,
                              size: 14,
                              color: _inkLight,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'Low → High',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: _inkLight,
                              ),
                            ),
                            SizedBox(width: 12),
                            Icon(
                              Icons.arrow_downward_rounded,
                              size: 14,
                              color: _inkLight,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'High → Low',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: _inkLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          children: [for (final o in _sortOpts) sortRow(o)],
                        ),
                      ),
                    ],
                  );
                }
                if (tab == 2 && tmpCatId.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Select a category first',
                        style: TextStyle(color: _inkLight, fontSize: 13),
                      ),
                    ),
                  );
                }
                final busy =
                    tab == 1
                        ? _categoriesLoading
                        : (tab == 2 && _productsLoading);
                if (busy) {
                  return const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  );
                }
                final all = options();
                final list =
                    query.isEmpty
                        ? all
                        : all
                            .where(
                              (o) => o.label.toLowerCase().contains(
                                query.toLowerCase(),
                              ),
                            )
                            .toList();
                return Column(
                  children: [
                    if (tab != 0 && tab != 4)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                        child: TextField(
                          onChanged: (v) => setSheet(() => query = v),
                          decoration: InputDecoration(
                            hintText: 'Search...',
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 18,
                            ),
                            isDense: true,
                            filled: true,
                            fillColor: _surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child:
                          list.isEmpty
                              ? const Center(
                                child: Text(
                                  'Nothing found',
                                  style: TextStyle(
                                    color: _inkLight,
                                    fontSize: 13,
                                  ),
                                ),
                              )
                              : ListView(
                                children: [for (final o in list) optionRow(o)],
                              ),
                    ),
                  ],
                );
              }

              return SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.85,
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: _headerGradient,
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.tune_rounded,
                              size: 18,
                              color: _white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Text(
                            'Filter Stock',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: _border),
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            width: 132,
                            color: _surface,
                            child: Column(
                              children: [
                                for (var i = 0; i < tabs.length; i++)
                                  tabItem(i),
                              ],
                            ),
                          ),
                          const VerticalDivider(width: 1, color: _border),
                          Expanded(child: rightPanel()),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: _border),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  foregroundColor: _inkLight,
                                  textStyle: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                child: const Text('Cancel'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  setState(() {
                                    _statusFilter = tmpStatus;
                                    _businessType = tmpBusiness;
                                    _categoryId = tmpCatId;
                                    _categoryName = tmpCatName;
                                    _productId = tmpProdId;
                                    _productName = tmpProdName;
                                    _sortBy = tmpSortBy;
                                    _sortDir = tmpSortDir;
                                  });
                                  _load();
                                },
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: const Text('Apply Filters'),
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  backgroundColor: _accent,
                                  foregroundColor: _white,
                                  elevation: 0,
                                  textStyle: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  // DRILL-DOWN SHEETS (purchase / sales / wastage / claimed / stock details)
  // ═════════════════════════════════════════════════════════════════════════
  void _openRemote({
    required String title,
    required IconData icon,
    required Color color,
    required String tag,
    required Map<String, dynamic> vcon,
    required StockItem item,
    required List<Widget> Function(Map<String, dynamic> content) builder,
  }) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _RemoteSheet(
            title: title,
            productName: item.productName,
            productId:
                item.qsProductId.isNotEmpty ? item.qsProductId : item.productId,
            icon: icon,
            color: color,
            loader: () async {
              final res = await _api.callApi(
                requestTag: tag,
                vcon: vcon,
                requireAuth: true,
              );
              final content = _map(res['content']);
              if (content['error'] == true) {
                throw Exception(_s(content['message'], 'Failed to load'));
              }
              return content;
            },
            builder: builder,
          ),
    );
  }

  void _openPurchase(StockItem it) => _openRemote(
    title: 'Purchase Details',
    icon: Icons.shopping_cart_rounded,
    color: _accent,
    tag: 'get_purchase_details',
    vcon: {'qs_product_id': it.qsProductId},
    item: it,
    builder: (c) => _purchaseBody(c, it),
  );

  void _openSales(StockItem it) => _openRemote(
    title: 'Sales Details',
    icon: Icons.point_of_sale_rounded,
    color: _accent,
    tag: 'get_sales_details',
    vcon: {'qs_product_id': it.qsProductId},
    item: it,
    builder: (c) => _salesBody(c, it),
  );

  void _openWastage(StockItem it) => _openRemote(
    title: 'Wastage Details',
    icon: Icons.delete_outline_rounded,
    color: _warning,
    tag: 'get_wastage_details',
    vcon: {'qs_product_id': it.qsProductId},
    item: it,
    builder: (c) => _wastageBody(c, it),
  );

  void _openClaimed(StockItem it) => _openRemote(
    title: 'Claimed Details',
    icon: Icons.request_quote_rounded,
    color: const Color(0xFF0EA5E9),
    tag: 'get_claimed_wastage_details',
    vcon: {'qs_product_id': it.qsProductId},
    item: it,
    builder: (c) => _claimedBody(c, it),
  );

  // ═════════════════════════════════════════════════════════════════════════
  // ACTION SHEET (Approve + Manual stock entry)
  // ═════════════════════════════════════════════════════════════════════════
  /// Returns true when the action sheet changed something (approve / save) and
  /// the list was reloaded.
  Future<bool> _openActionSheet(StockItem it) async {
    HapticFeedback.mediumImpact();
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _ActionSheet(
            item: it,
            date: _date,
            api: _api,
            employeeId: _employeeId,
            employeeName: _employeeName,
          ),
    );
    if (changed == true) {
      // The web page waits 1s before reloading so the backend has settled.
      await Future.delayed(const Duration(milliseconds: 1000));
      if (mounted) _load();
      return true;
    }
    return false;
  }

  // ═════════════════════════════════════════════════════════════════════════
  // DETAILS PAGE (opened by tapping a product card)
  // ═════════════════════════════════════════════════════════════════════════
  void _openDetailsPage(StockItem it) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => _StockDetailsPage(
              item: it,
              api: _api,
              canAct: !it.perfectMatch && _isActionAllowedDate,
              onTakeAction: () => _openActionSheet(it),
              onPurchase: () => _openPurchase(it),
              onSales: () => _openSales(it),
              onWastage: () => _openWastage(it),
              onClaimed: () => _openClaimed(it),
            ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STOCK CARD — photo + name/id, status/NSL/price on the right, tinted metrics
// ─────────────────────────────────────────────────────────────────────────────
class _StockCard extends StatelessWidget {
  final StockItem item;
  final VoidCallback onTap;
  final VoidCallback onPurchase;
  final VoidCallback onSales;
  final VoidCallback onWastage;
  final VoidCallback onClaimed;

  const _StockCard({
    required this.item,
    required this.onTap,
    required this.onPurchase,
    required this.onSales,
    required this.onWastage,
    required this.onClaimed,
  });

  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _panel = Color(0xFFF4F5F7);
  static const Color _cellLine = Color(0xFFE1E4EA);

  Color get _varColor {
    if (item.variance < 0) return const Color(0xFFE30E0E);
    if (item.variance > 0) return const Color(0xFF0EA70E);
    return _ink;
  }

  @override
  Widget build(BuildContext context) {
    final st = _statusOf(item);
    final u = item.unit;
    final radius = BorderRadius.circular(18);
    final bizColor = _businessOption(item.businessType)?.color;
    return Container(
      decoration: BoxDecoration(
        // ~4% brand tint over white; plain white if business type is unknown
        color:
            bizColor == null
                ? Colors.white
                : Color.alphaBlend(bizColor.withOpacity(0.04), Colors.white),
        borderRadius: radius,
        // ~35% brand colour on the border; normal grey border if unknown
        border: Border.all(
          color: bizColor == null ? _border : bizColor.withOpacity(0.35),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── row 1: name | oval status badge ─────────────────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _BusinessAvatar(businessType: item.businessType, size: 34),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item.productName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                          height: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _statusBadge(st),
                  ],
                ),
                const SizedBox(height: 4),
                // ── row 2: id • category • price (tol%) | NSL ────────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                          ),
                          children: [
                            TextSpan(
                              text:
                                  item.productId.isEmpty
                                      ? 'N/A'
                                      : item.productId,
                            ),
                            if (item.categoryName.isNotEmpty)
                              TextSpan(text: '  •  ${item.categoryName}'),
                            const TextSpan(text: '  •  '),
                            TextSpan(
                              text: _priceText(item.actualSalesPrice),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: _success,
                              ),
                            ),
                            TextSpan(text: ' (${_tolText(item.tolerancePct)})'),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.hourglass_bottom_rounded,
                      size: 12,
                      color: _inkLight,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'NSL ${item.nslDate}',
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // ── metrics panel (tappable cells are raised white chips) ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _panel,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _cellLine),
                  ),
                  child: Column(
                    children: [
                      // Row 1 — tappable metrics (flat grid cells with chevron)
                      // Background is lighter than the panel colour (0.70 = 70% toward white; tune here).
                      Container(
                        decoration: BoxDecoration(
                          color: Color.lerp(_panel, Colors.white, 0.70),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(12),
                          ),
                        ),
                        child: _metricRow([
                          _M(
                            Icons.shopping_cart_outlined,
                            'Pur',
                            _f3(item.purchase),
                            u,
                            valueColor: _kSuccess,
                            onTap: onPurchase,
                          ),
                          _M(
                            Icons.storefront_outlined,
                            'Sal',
                            _f3(item.sales),
                            u,
                            valueColor: _kDanger,
                            onTap: onSales,
                          ),
                          _M(
                            Icons.water_drop_outlined,
                            'Wast',
                            _f3(item.wastage),
                            u,
                            onTap: onWastage,
                          ),
                          _M(
                            Icons.description_outlined,
                            'Clm',
                            _f3(item.claimed),
                            u,
                            onTap: onClaimed,
                          ),
                        ]),
                      ),
                      Container(height: 1, color: _cellLine),
                      // Row 2 — plain metrics
                      _metricRow([
                        _M(
                          Icons.view_in_ar_outlined,
                          'Op',
                          _f3(item.opening),
                          u,
                        ),
                        _M(
                          Icons.logout_rounded,
                          'Cl',
                          _f3(item.liveClosing),
                          u,
                        ),
                        _M(
                          Icons.inventory_2_outlined,
                          'IH',
                          item.manualClosing == null
                              ? '—'
                              : _f3(item.manualClosing!),
                          item.manualClosing == null ? '' : u,
                        ),
                        _M(
                          Icons.swap_horiz_rounded,
                          'Diff',
                          _f3(item.variance),
                          u,
                          valueColor: _varColor,
                        ),
                      ]),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 3-decimal quantity format used by the metrics panel.
  static String _f3(num v) => v.toStringAsFixed(3);

  /// One row of four cells. A hairline divider is drawn only between two
  /// neighbouring cells that are both plain (tappable cells are raised chips).
  Widget _metricRow(List<_M> cells) {
    final kids = <Widget>[];
    for (var i = 0; i < cells.length; i++) {
      if (i > 0) {
        kids.add(Container(width: 1, height: 28, color: _cellLine));
      }
      kids.add(_metric(cells[i]));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: kids),
    );
  }

  /// Icon + "Label Unit" on top, centred bold value below.
  /// Tappable cells (Pur / Sal / Wast / Clm) are flat grid cells, marked
  /// only by the chevron after the value.
  Widget _metric(_M m) {
    final highlighted = m.onTap != null;
    final cell = Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(m.icon, size: 15, color: _accent),
                const SizedBox(width: 4),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: m.label,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w400,
                          color: _ink,
                        ),
                      ),
                      if (m.unit.isNotEmpty)
                        TextSpan(
                          text: ' ${m.unit}',
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w300,
                            color: _inkLight,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  m.value,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: m.valueColor ?? _ink,
                  ),
                ),
                if (highlighted)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: m.valueColor ?? _accent,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1.5),
        child:
            highlighted
                ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: m.onTap,
                  child: cell,
                )
                : cell,
      ),
    );
  }
}

/// Plain data holder for one metric cell of [_StockCard].
class _M {
  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final VoidCallback? onTap;
  final Color? valueColor;
  const _M(
    this.icon,
    this.label,
    this.value,
    this.unit, {
    this.onTap,
    this.valueColor,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// DETAILS PAGE — full product details + day-wise history, TAKE ACTION at bottom
// ─────────────────────────────────────────────────────────────────────────────
class _StockDetailsPage extends StatefulWidget {
  final StockItem item;
  final ApiService api;
  final bool canAct;

  /// Opens the action sheet; resolves true when something was approved/saved.
  final Future<bool> Function() onTakeAction;
  final VoidCallback onPurchase;
  final VoidCallback onSales;
  final VoidCallback onWastage;
  final VoidCallback onClaimed;

  const _StockDetailsPage({
    required this.item,
    required this.api,
    required this.canAct,
    required this.onTakeAction,
    required this.onPurchase,
    required this.onSales,
    required this.onWastage,
    required this.onClaimed,
  });

  @override
  State<_StockDetailsPage> createState() => _StockDetailsPageState();
}

class _StockDetailsPageState extends State<_StockDetailsPage> {
  bool _loading = true;
  String _err = '';
  List<Widget> _history = const [];
  bool _pdfBusy = false;
  List<Map<String, dynamic>> _days = const [];
  Map<String, dynamic> _summary = const {};

  StockItem get it => widget.item;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  /// Android: saves into Downloads/MyNativer/ (created if missing).
  /// Elsewhere — or if the write is blocked — falls back to the share sheet.
  Future<void> _savePdf(Uint8List bytes, String fileName) async {
    try {
      if (Platform.isAndroid) {
        final dir = Directory('/storage/emulated/0/Download/MyNativer');
        await dir.create(recursive: true);
        var file = File('${dir.path}/$fileName.pdf');
        var n = 1;
        while (await file.exists()) {
          file = File('${dir.path}/${fileName}_$n.pdf');
          n++;
        }
        await file.writeAsBytes(bytes, flush: true);
        if (!mounted) return;
        final saved = file.uri.pathSegments.last;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved to Downloads/MyNativer/$saved'),
            action: SnackBarAction(
              label: 'SHARE',
              onPressed: () => Printing.sharePdf(bytes: bytes, filename: saved),
            ),
          ),
        );
        return;
      }
    } catch (e) {
      debugPrint('PDF save to Downloads failed: $e');
      // fall through to the share sheet
    }
    await Printing.sharePdf(bytes: bytes, filename: '$fileName.pdf');
  }

  /// Builds the history PDF and saves it to Downloads/MyNativer/.
  Future<void> _sharePdf() async {
    if (_days.isEmpty || _pdfBusy) return;
    setState(() => _pdfBusy = true);
    void toast(String m) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(m), duration: const Duration(seconds: 6)),
        );
    }

    try {
      // step 1 — build
      Uint8List bytes;
      try {
        bytes = await _buildStockHistoryPdf(it, _days, _summary);
      } catch (e, st) {
        debugPrint('PDF build failed: $e\n$st');
        toast('Could not build PDF: $e');
        return;
      }
      // step 2 — save / share
      String clean(String v) => v
          .trim()
          .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
          .replaceAll(RegExp(r'_+'), '_')
          .replaceAll(RegExp(r'^_|_$'), '');
      final name = clean(it.productName);
      final id = clean(it.productId);
      final fileName = [
        'stk',
        name.isEmpty ? 'product' : name,
        if (id.isNotEmpty) id,
        _ymd(DateTime.now()),
      ].join('_');
      try {
        await _savePdf(bytes, fileName);
      } catch (e, st) {
        debugPrint('PDF save failed: $e\n$st');
        toast('PDF created but could not be saved: $e');
      }
    } finally {
      if (mounted) setState(() => _pdfBusy = false);
    }
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loading = true;
      _err = '';
    });
    try {
      final res = await widget.api.callApi(
        requestTag: 'product_stock_details',
        vcon: {'product_id': it.productId},
        requireAuth: true,
      );
      final content = _map(res['content']);
      if (content['error'] == true) {
        throw Exception(_s(content['message'], 'Failed to load'));
      }
      final kids = _stockDetailsBody(content, it);
      final dayList = _list(_map(content['data'])['transaction_history']);
      final sum = _map(_map(content['metadata'])['summary']);
      if (!mounted) return;
      setState(() {
        _history = kids;
        _days = dayList;
        _summary = sum;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _takeAction() async {
    final changed = await widget.onTakeAction();
    // Stock changed → the list has already been reloaded, go back to it.
    if (changed && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kSurface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left_rounded, color: _kInk, size: 34),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: const Text(
          'Stock Details',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: _kInk,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Download PDF',
            icon:
                _pdfBusy
                    ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : Icon(
                      Icons.download_rounded,
                      color: _days.isEmpty ? _kInkLight : _kInk,
                    ),
            onPressed: (_loading || _days.isEmpty) ? null : _sharePdf,
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _kBorder),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          // Product card — always shown (same card as the list).
          _StockCard(
            item: it,
            onTap: () {},
            onPurchase: widget.onPurchase,
            onSales: widget.onSales,
            onWastage: widget.onWastage,
            onClaimed: widget.onClaimed,
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_err.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 44,
                    color: _kDanger,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _err,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _kInkLight),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _loadHistory,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            )
          else
            ..._history,
        ],
      ),
      bottomNavigationBar:
          widget.canAct
              ? SafeArea(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: _kBorder)),
                  ),
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _takeAction,
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('TAKE ACTION'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: it.variance > 0 ? _kSuccess : _kDanger,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
              )
              : null,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED SHEET WIDGETS
// ─────────────────────────────────────────────────────────────────────────────
const Color _kInk = Color(0xFF111318);
const Color _kInkLight = Color(0xFF6B7280);
const Color _kSurface = Color(0xFFF2F4FA);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kAccent = Color(0xFF3B6FFF);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kSuccess = Color(0xFF10B981);

// ── Shared type scale — every card / popup uses only these four sizes ──────
//   16   title            · 13.5 values, inputs, buttons, section titles
//   12   body notes       · 10.5 labels, units, captions
const TextStyle _tsTitle = TextStyle(
  fontSize: 16,
  fontWeight: FontWeight.w800,
  color: _kInk,
);
const TextStyle _tsValue = TextStyle(
  fontSize: 13.5,
  fontWeight: FontWeight.w800,
  color: _kInk,
);
const TextStyle _tsInput = TextStyle(
  fontSize: 13.5,
  fontWeight: FontWeight.w700,
  color: _kInk,
);
const TextStyle _tsBody = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: _kInk,
);
const TextStyle _tsLabel = TextStyle(
  fontSize: 10.5,
  fontWeight: FontWeight.w600,
  color: _kInkLight,
);

Color _tolColor(String status) {
  switch (status) {
    case 'Normal':
      return _kSuccess;
    case 'High':
      return _kWarning;
    case 'Limit Crossed':
      return _kDanger;
    default:
      return _kInkLight;
  }
}

Color _diffColor(double v) {
  if (v < 0) return const Color(0xFFE30E0E);
  if (v > 0) return const Color(0xFF0EA70E);
  return _kInk;
}

Widget _infoCard(List<Widget> children) => Container(
  margin: const EdgeInsets.only(bottom: 12),
  padding: const EdgeInsets.all(12),
  decoration: BoxDecoration(
    color: _kSurface,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: _kBorder),
  ),
  child: Column(children: children),
);

Widget _kv(String k, String v, {Color? valueColor, bool bold = true}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              k,
              style: const TextStyle(fontSize: 12, color: _kInkLight),
            ),
          ),
          Expanded(
            child: Text(
              v,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: valueColor ?? _kInk,
              ),
            ),
          ),
        ],
      ),
    );

Widget _sectionTitle(String t, {IconData? icon}) => Padding(
  padding: const EdgeInsets.only(top: 2, bottom: 8),
  child: Row(
    children: [
      if (icon != null) ...[
        Icon(icon, size: 17, color: _kInk),
        const SizedBox(width: 6),
      ],
      Text(
        t,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          color: _kInk,
        ),
      ),
    ],
  ),
);

Widget _emptyNote(String t) => Container(
  width: double.infinity,
  margin: const EdgeInsets.only(bottom: 6),
  padding: const EdgeInsets.symmetric(vertical: 22),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: _kBorder),
  ),
  child: Column(
    children: [
      Container(
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: _kSurface,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.find_in_page_outlined,
          size: 24,
          color: _kInkLight,
        ),
      ),
      const SizedBox(height: 8),
      Text(t, style: const TextStyle(color: _kInkLight, fontSize: 13)),
    ],
  ),
);

/// "Showing last 10 transactions" hint used above every transaction list.
Widget _last10Note() => const Padding(
  padding: EdgeInsets.only(bottom: 8),
  child: Text(
    'Showing last 10 transactions',
    style: TextStyle(
      fontSize: 11,
      fontStyle: FontStyle.italic,
      color: _kInkLight,
    ),
  ),
);

Widget _pill(String text, Color color) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
  decoration: BoxDecoration(
    color: color.withOpacity(0.12),
    borderRadius: BorderRadius.circular(20),
  ),
  child: Text(
    text,
    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color),
  ),
);

/// Compact 3-column transaction card (white background).
///   row 1:  date        | ₹ rate / unit | qty
///   row 2:  name        | id            | ₹ value
Widget _txnTile({
  required String date,
  required String qty,
  required String name,
  String id = '',
  num? rate,
  String unit = '',
  num? amount,
}) {
  Widget cell(Widget child, {Alignment align = Alignment.centerLeft}) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: align, child: child);

  const lightStyle = TextStyle(fontSize: 11.5, color: _kInkLight);

  return Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _kBorder),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              flex: 4,
              child: cell(
                Text(
                  date,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child:
                  rate == null
                      ? const SizedBox.shrink()
                      : cell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _rupee(
                              rate,
                              size: 11.5,
                              weight: FontWeight.w600,
                              color: _kInkLight,
                            ),
                            if (unit.isNotEmpty)
                              Text(' / $unit', style: lightStyle),
                          ],
                        ),
                      ),
            ),
            Expanded(
              flex: 3,
              child: cell(
                Text(
                  qty,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _kInk,
                  ),
                ),
                align: Alignment.centerRight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Expanded(
              flex: 4,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: lightStyle,
                ),
              ),
            ),
            Expanded(flex: 3, child: Text(id, maxLines: 1, style: lightStyle)),
            Expanded(
              flex: 3,
              child:
                  amount == null
                      ? const SizedBox.shrink()
                      : cell(
                        _rupee(
                          amount,
                          size: 13,
                          weight: FontWeight.w700,
                          color: _kSuccess,
                        ),
                        align: Alignment.centerRight,
                      ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _MC {
  final IconData icon;
  final String label;
  final Widget child;
  const _MC(this.icon, this.label, this.child);
}

/// One card with up to 3 icon + label / value columns.
Widget _miniCols(List<_MC> cols) => Container(
  margin: const EdgeInsets.only(bottom: 8),
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
  decoration: BoxDecoration(
    color: _kAccent.withOpacity(0.05),
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: _kAccent.withOpacity(0.18)),
  ),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children:
        cols
            .map(
              (c) => Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(c.icon, size: 14, color: _kAccent),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            c.label,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: _kInkLight,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    c.child,
                  ],
                ),
              ),
            )
            .toList(),
  ),
);

Widget _miniVal(String t) => Text(
  t,
  style: const TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: _kInk,
  ),
);

/// Marker widget: [_RemoteSheet] lifts this out of the scroll list and pins it
/// at the bottom of the sheet.
class _PinnedTotal extends StatelessWidget {
  final String qty;
  final num amount;
  const _PinnedTotal(this.qty, this.amount);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: _kSurface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _kBorder),
    ),
    child: Row(
      children: [
        const Text(
          'TOTAL',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: _kInkLight,
            letterSpacing: 0.4,
          ),
        ),
        Container(
          width: 1,
          height: 22,
          margin: const EdgeInsets.symmetric(horizontal: 12),
          color: _kBorder,
        ),
        Text(
          qty,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _kInk,
          ),
        ),
        const Spacer(),
        _rupee(amount, size: 17, color: _kSuccess),
      ],
    ),
  );
}

Widget _totalBar(String qty, num amount) => _PinnedTotal(qty, amount);

/// 2-column grid of small stat boxes.
class _StatGrid extends StatelessWidget {
  final List<_Stat> stats;
  final int? perRow; // force N tiles per row (e.g. 4 for claimed details)
  const _StatGrid(this.stats, {this.perRow});

  @override
  Widget build(BuildContext context) {
    // 3 per row (4 items → 2 + 2); a short last row stretches full width.
    final per = perRow ?? (stats.length == 4 ? 2 : 3);
    final rows = <List<_Stat>>[];
    for (var i = 0; i < stats.length; i += per) {
      rows.add(stats.sublist(i, (i + per).clamp(0, stats.length)));
    }

    Widget fit(Widget child) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.center,
      child: child,
    );

    Widget tile(_Stat s, {bool wide = false}) => Container(
      padding: EdgeInsets.fromLTRB(
        perRow != null ? 4 : 8,
        wide ? 6 : 7,
        perRow != null ? 4 : 8,
        wide ? 6 : 7,
      ),
      decoration: BoxDecoration(
        color: s.color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: s.color.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (s.icon != null) ...[
                Icon(s.icon, size: perRow != null ? 12 : 14, color: s.color),
                SizedBox(width: perRow != null ? 3 : 5),
              ],
              Flexible(
                child: fit(
                  Text(
                    s.label,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: _kInkLight,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: wide ? 3 : 4),
          if (wide && s.subAmount != null)
            // short last row: value + amount side by side → less empty space
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: fit(
                    Text(
                      s.value,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: s.color,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: fit(
                    _rupee(
                      s.subAmount!,
                      size: 11,
                      weight: FontWeight.w600,
                      color: _kInkLight,
                    ),
                  ),
                ),
              ],
            )
          else
            fit(
              Text(
                s.value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: s.color,
                ),
              ),
            ),
          if (!wide && s.subAmount != null) ...[
            const SizedBox(height: 1),
            fit(
              _rupee(
                s.subAmount!,
                size: 11,
                weight: FontWeight.w600,
                color: _kInkLight,
              ),
            ),
          ] else if (!wide && s.sub != null) ...[
            const SizedBox(height: 2),
            fit(
              Text(
                s.sub!,
                style: const TextStyle(fontSize: 11, color: _kInkLight),
              ),
            ),
          ],
        ],
      ),
    );

    return Column(
      children: [
        for (var r = 0; r < rows.length; r++)
          Padding(
            padding: EdgeInsets.only(bottom: r == rows.length - 1 ? 0 : 6),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < rows[r].length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: tile(
                        rows[r][i],
                        wide: rows[r].length < per && perRow == null,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Stat {
  final String label;
  final String value;
  final String? sub;
  final num? subAmount; // rendered as "₹ 1,234.00" (small, light symbol)
  final IconData? icon;
  final Color color;
  const _Stat(
    this.label,
    this.value, {
    this.sub,
    this.subAmount,
    this.icon,
    this.color = _kInk,
  });
}

/// Stacked bar replacing the Chart.js pie of the web wastage modal.
class _PctBar extends StatelessWidget {
  final double sales, wastage, claimed;
  const _PctBar(this.sales, this.wastage, this.claimed);

  @override
  Widget build(BuildContext context) {
    int fl(double p) => (p * 100).round().clamp(0, 100000);
    final total = fl(sales) + fl(wastage) + fl(claimed);
    Widget legend(String l, double p, Color c) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$l: ${p.toStringAsFixed(1)}%',
          style: const TextStyle(fontSize: 11),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 12,
            child:
                total == 0
                    ? Container(color: _kBorder)
                    : Row(
                      children: [
                        if (fl(sales) > 0)
                          Expanded(
                            flex: fl(sales),
                            child: Container(color: const Color(0xFF4ADE80)),
                          ),
                        if (fl(wastage) > 0)
                          Expanded(
                            flex: fl(wastage),
                            child: Container(color: const Color(0xFFF59E0B)),
                          ),
                        if (fl(claimed) > 0)
                          Expanded(
                            flex: fl(claimed),
                            child: Container(color: const Color(0xFF0EA5E9)),
                          ),
                      ],
                    ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            legend('Sales', sales, const Color(0xFF4ADE80)),
            legend('Wastage', wastage, const Color(0xFFF59E0B)),
            legend('Claimed', claimed, const Color(0xFF0EA5E9)),
          ],
        ),
      ],
    );
  }
}

/// Draggable bottom sheet that loads once and renders `builder(content)`.
class _RemoteSheet extends StatefulWidget {
  final String title;
  final String productName;
  final String productId;
  final IconData icon;
  final Color color;
  final Future<Map<String, dynamic>> Function() loader;
  final List<Widget> Function(Map<String, dynamic> content) builder;

  const _RemoteSheet({
    required this.title,
    this.productName = '',
    this.productId = '',
    required this.icon,
    required this.color,
    required this.loader,
    required this.builder,
  });

  @override
  State<_RemoteSheet> createState() => _RemoteSheetState();
}

class _RemoteSheetState extends State<_RemoteSheet> {
  bool _loading = true;
  String _err = '';
  List<Widget> _children = const [];
  Widget? _footer;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() {
      _loading = true;
      _err = '';
    });
    try {
      final content = await widget.loader();
      final all = widget.builder(content);
      Widget? foot;
      for (final w in all) {
        if (w is _PinnedTotal) foot = w;
      }
      final kids = all.where((w) => w is! _PinnedTotal).toList();
      if (!mounted) return;
      setState(() {
        _children = kids;
        _footer = foot;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder:
          (ctx, sc) => Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _kBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: widget.color.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(widget.icon, size: 22, color: widget.color),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: _kInk,
                              ),
                            ),
                            if (widget.productName.isNotEmpty ||
                                widget.productId.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: widget.productName,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: _kInk,
                                      ),
                                    ),
                                    if (widget.productId.isNotEmpty)
                                      TextSpan(
                                        text: '  •  ${widget.productId}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          color: _kInkLight,
                                        ),
                                      ),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: _kBorder),
                Expanded(
                  child: ListView(
                    controller: sc,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                    children:
                        _loading
                            ? const [
                              SizedBox(height: 60),
                              Center(child: CircularProgressIndicator()),
                            ]
                            : _err.isNotEmpty
                            ? [
                              const SizedBox(height: 40),
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 44,
                                color: _kDanger,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _err,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: _kInkLight),
                              ),
                              const SizedBox(height: 12),
                              Center(
                                child: OutlinedButton.icon(
                                  onPressed: _run,
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Retry'),
                                ),
                              ),
                            ]
                            : _children,
                  ),
                ),
                if (_footer != null && !_loading && _err.isEmpty)
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: _footer!,
                    ),
                  ),
              ],
            ),
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHEET BODIES  (field names taken from the PHP modals)
// ─────────────────────────────────────────────────────────────────────────────
List<Widget> _purchaseBody(Map<String, dynamic> content, StockItem it) {
  final data = _map(content['data']);
  final summary = _map(data['summary']);
  final txns = _list(data['transactions']);
  final unit = _s(summary['unit_name'], 'Units');
  return [
    _last10Note(),
    if (txns.isEmpty) _emptyNote('No purchase transactions found'),
    ...txns
        .take(10)
        .map(
          (t) => _txnTile(
            date: _fmtShort(t['bill_date']),
            qty: '${_f2(_num(t['qty']))} ${_s(t['unit_name'])}',
            name: _s(t['supplier_name'], 'N/A'),
            id: _last8(t['supplier_id']),
            rate:
                t['rate'] != null
                    ? _num(t['rate'])
                    : _rateOf(_num(t['cr']), _num(t['qty'])),
            unit: _s(t['unit_name']),
            amount: _num(t['cr']),
          ),
        ),
    if (txns.isNotEmpty)
      _totalBar(
        '${_f2(_num(summary['total_qty']))} $unit',
        _num(summary['total_value']),
      ),
  ];
}

List<Widget> _salesBody(Map<String, dynamic> content, StockItem it) {
  final data = _map(content['data']);
  final txns = _list(data['transactions']);
  final unit = txns.isNotEmpty ? _s(txns.first['unit_name'], 'Units') : 'Units';
  final totalQs = txns.fold<double>(0, (a, t) => a + _num(t['qs_qty']));
  final totalVal = txns.fold<double>(0, (a, t) => a + _num(t['dr']));
  return [
    _last10Note(),
    if (txns.isEmpty) _emptyNote('No sales transactions found'),
    ...txns
        .take(10)
        .map(
          (t) => _txnTile(
            date: _fmtShort(t['bill_date']),
            qty: '${_f2(_num(t['qs_qty']))} ${_s(t['unit_name'])}',
            name: _s(t['username'], 'N/A'),
            id: _last8(t['user_id']),
            rate:
                t['rate'] != null
                    ? _num(t['rate'])
                    : _rateOf(_num(t['dr']), _num(t['qs_qty'])),
            unit: _s(t['unit_name']),
            amount: _num(t['dr']),
          ),
        ),
    if (txns.isNotEmpty) _totalBar('${_f2(totalQs)} $unit', totalVal),
  ];
}

List<Widget> _claimedBody(Map<String, dynamic> content, StockItem it) {
  final data = _map(content['data']);
  final summary = _map(data['summary']);
  final tol = _map(summary['tolerance_analysis']);
  final det = _map(tol['details']);
  final calc = _map(det['calculation']);
  final thr = _map(det['thresholds']);
  final txns = _list(data['transactions']);
  final unit = _s(summary['unit_name'], 'Units');
  final status = _s(tol['status'], 'N/A');
  final totalQs = txns.fold<double>(0, (a, t) => a + _num(t['qs_qty']));
  final totalVal = txns.fold<double>(0, (a, t) => a + _num(t['dr']));
  return [
    _miniCols([
      _MC(
        Icons.inventory_2_outlined,
        'Total Available',
        _miniVal('${_s(calc['total_available'], '0')} $unit'),
      ),
      _MC(
        Icons.percent_rounded,
        'Tolerance',
        _miniVal('${_s(tol['tolerance_percentage'], '0')}%'),
      ),
      _MC(
        Icons.balance_rounded,
        'Status',
        Align(
          alignment: Alignment.center,
          child: _pill(status, _tolColor(status)),
        ),
      ),
    ]),
    _StatGrid([
      _Stat(
        'Allowed Qty',
        '${_s(det['allowed_wastage_qty'], '0')} $unit',
        icon: Icons.shield_outlined,
        color: _kSuccess,
      ),
      _Stat(
        'Actual Qty',
        '${_s(det['actual_wastage_qty'], '0')} $unit',
        icon: Icons.delete_outline_rounded,
        color: _tolColor(status),
      ),
      _Stat(
        'Normal ≤',
        _f2(_num(thr['normal_threshold'])),
        icon: Icons.check_circle_outline_rounded,
        color: _kAccent,
      ),
      _Stat(
        'High ≤',
        _f2(_num(thr['high_threshold'])),
        icon: Icons.warning_amber_rounded,
        color: _kWarning,
      ),
    ], perRow: 4),
    const SizedBox(height: 12),
    _sectionTitle(
      'Claimed Wastage Transactions',
      icon: Icons.bar_chart_rounded,
    ),
    _last10Note(),
    if (txns.isEmpty) _emptyNote('No claimed wastage transactions found'),
    ...txns
        .take(10)
        .map(
          (t) => _txnTile(
            date: _fmtShort(t['bill_date']),
            qty: '${_f2(_num(t['qs_qty']))} $unit',
            name: _s(t['username'], 'N/A'),
            id: _last8(t['user_id']),
            rate:
                t['rate'] != null
                    ? _num(t['rate'])
                    : _rateOf(_num(t['dr']), _num(t['qs_qty'])),
            unit: unit,
            amount: _num(t['dr']),
          ),
        ),
    if (txns.isNotEmpty) _totalBar('${_f2(totalQs)} $unit', totalVal),
  ];
}

List<Widget> _wastageBody(Map<String, dynamic> content, StockItem it) {
  final data = _map(content['data']);
  final info = _map(data['product_info']);
  final summary = _map(data['summary']);
  final tolDet = _map(_map(summary['tolerance_analysis'])['details']);
  final an = _map(data['comprehensive_analysis']);
  final opening = _map(an['opening_stock']);
  final purchases = _map(an['purchases']);
  final sales = _map(an['sales']);
  final wastage = _map(an['wastage']);
  final claimed = _map(an['claimed_wastage']);
  final diff = _map(an['difference']);
  final daily = _list(_map(data['daily_totals'])['daily_data']);
  final unit = _s(opening['unit_name']);
  final tolStatus = _s(wastage['tolerance_status'], 'N/A');

  _Stat st(String label, IconData ic, Map<String, dynamic> m, Color c) => _Stat(
    label,
    '${_s(m['total_qty'], '0')} ${_s(m['unit_name'], 'Units')}',
    subAmount: _num(m['total_value']),
    icon: ic,
    color: c,
  );

  return [
    _miniCols([
      _MC(
        Icons.inventory_2_outlined,
        'Opening Stock',
        _miniVal('${_s(opening['qty'], '0')} $unit'),
      ),
      _MC(
        Icons.shield_outlined,
        'Allowed Wastage',
        _miniVal('${_s(tolDet['allowed_wastage_qty'], '0')} $unit'),
      ),
      _MC(
        Icons.balance_rounded,
        'Tolerance',
        Align(
          alignment: Alignment.center,
          child: _pill(tolStatus, _tolColor(tolStatus)),
        ),
      ),
    ]),
    _StatGrid([
      st('Total Purchase', Icons.shopping_cart_outlined, purchases, _kAccent),
      st('Total Sales', Icons.bar_chart_rounded, sales, _kSuccess),
      st(
        'Total Wastage',
        Icons.account_balance_wallet_outlined,
        wastage,
        _kWarning,
      ),
      st(
        'Claimed Wastage',
        Icons.check_circle_outline_rounded,
        claimed,
        const Color(0xFF7C3AED),
      ),
      _Stat(
        'Difference',
        '${_s(diff['qty'], '0')} ${_s(diff['unit_name'], 'Units')}',
        subAmount: _num(diff['value']),
        icon: Icons.balance_rounded,
        color: _kDanger,
      ),
    ]),
    const SizedBox(height: 12),
    _PctBar(
      _num(sales['percentage_of_available']),
      _num(wastage['percentage_of_available']),
      _num(claimed['percentage_of_available']),
    ),
    const SizedBox(height: 14),
    _sectionTitle('Wastage Transactions', icon: Icons.bar_chart_rounded),
    _last10Note(),
    if (daily.isEmpty) _emptyNote('No wastage records found'),
    ...daily
        .take(10)
        .map(
          (d) => _txnTile(
            date: _fmtShort(d['bill_date']),
            qty: '${_f2(_num(d['total_qty']))} $unit',
            name: _s(d['username'], 'N/A'),
            id: _last8(d['user_id']),
            rate: _rateOf(_num(d['total_value']), _num(d['total_qty'])),
            unit: unit,
            amount: _num(d['total_value']),
          ),
        ),
    if (daily.isNotEmpty)
      _totalBar(
        '${_s(wastage['total_qty'], '0')} ${_s(wastage['unit_name'], unit)}',
        _num(wastage['total_value']),
      ),
  ];
}

List<Widget> _stockDetailsBody(Map<String, dynamic> content, StockItem it) {
  final data = _map(content['data']);
  final history = _list(data['transaction_history']);
  final summary = _map(_map(content['metadata'])['summary']);
  if (history.isEmpty) return [_emptyNote('No stock history found')];
  return [_HistoryTable(days: history, summary: summary)];
}

/// Day-wise history. On screen each day is its own CARD (same look as the
/// product card) holding 5 columns — labels sit inside the cells:
///   1) date · Op · status pill   2) Pur / Sal   3) Wast / Clm
///   4) Live Cl / In Hand Cl      5) Diff / Corr. Cl
/// The same prepared values feed the PDF export (which keeps its own
/// full-width column table).
class _HistoryTable extends StatelessWidget {
  final List<Map<String, dynamic>> days;
  final Map<String, dynamic> summary;
  const _HistoryTable({required this.days, required this.summary});

  // Natural (scale = 1) sizes.
  static const double _hRow = 28; // header sub-row height
  static const double _row = 38; // body row height
  static const double _dateW = 82;
  // opening, purchase, sales, closing, in-hand, wastage, claimed, diff,
  // corrected closing, status
  static const List<double> _w = [68, 68, 68, 68, 74, 68, 68, 74, 84, 84];
  static final double _naturalW = _dateW + _w.fold<double>(0, (a, b) => a + b);
  static const Color _headBg = Color(0xFFF3F5F9);
  static const Color _totalBg = Color(0xFFF8F9FC);

  static String _f3(dynamic x) =>
      x == null ? 'N/A' : _num(x).toStringAsFixed(3);

  static Color _statusColor(String s) {
    switch (s) {
      case 'Match':
        return _kSuccess;
      case 'Mismatch':
        return _kDanger;
      case 'Unused':
        return _kInkLight;
      default:
        return const Color(0xFF0EA5E9);
    }
  }

  /// Formats the API data into display strings (shared by the on-screen
  /// table and the PDF so both show exactly the same values).
  static _HistoryRows prepare(
    List<Map<String, dynamic>> days,
    Map<String, dynamic> summary,
  ) {
    final rows = <List<String?>>[];
    final statuses = <String>[];
    final dates = <String>[];
    for (final d in days) {
      final live = _map(d['live_stock']);
      final manual = _map(d['manual_stock']);
      final variance = _map(d['variance']);
      final diffRaw = variance['closing_stock_difference'];
      // Corrected closing = live closing only.
      final corrected = live['closing_stock'];
      dates.add(_fmtShort(d['date']));
      statuses.add(_s(variance['status'], 'N/A'));
      rows.add([
        _f3(live['opening_stock']),
        _f3(live['purchases']),
        _f3(live['sales']),
        _f3(live['closing_stock']),
        manual['closing_stock'] == null ? null : _f3(manual['closing_stock']),
        _f3(live['wastage']),
        _f3(live['claimed_wastage']),
        diffRaw == null ? null : _f3(diffRaw),
        _f3(corrected),
      ]);
    }
    final total = <String?>[
      _f3(summary['first_day_opening']),
      _f3(summary['total_purchases']),
      _f3(summary['total_sales']),
      _f3(summary['live_closing_stock']),
      _f3(summary['manual_closing_stock']),
      _f3(summary['total_wastage']),
      _f3(summary['total_claimed_wastage']),
      _f3(summary['difference']),
      _f3(summary['live_closing_stock']),
    ];
    return _HistoryRows(
      dates,
      rows,
      statuses,
      total,
      _s(summary['status'], 'N/A'),
    );
  }

  // ── on-screen layout (5 columns, two stacked metrics per column) ─────────
  static const double _rowH = 92;
  static const int _flexDate = 16;
  static const int _flexCol = 11;

  static const Color _posColor = Color(0xFF0EA70E);
  static const Color _negColor = Color(0xFFE30E0E);

  BoxDecoration _box(Color? bg, {bool lastCol = false}) => BoxDecoration(
    color: bg,
    border: Border(
      right: lastCol ? BorderSide.none : const BorderSide(color: _kBorder),
    ),
  );

  /// Small label above, bold value below — same type styles as the
  /// metrics card (10.5 / w600 label, 13.5 / w800 value).
  Widget _mini(
    String label,
    String? value, {
    Color? color,
    bool bold = false,
    bool center = false,
  }) {
    final na = value == null || value == 'N/A';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: center ? Alignment.center : Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              style: _tsLabel.copyWith(
                fontWeight: FontWeight.w300,
                fontSize: 10,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value ?? 'N/A',
              maxLines: 1,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: bold ? FontWeight.w600 : FontWeight.w300,
                fontStyle: na ? FontStyle.italic : FontStyle.normal,
                color: na ? _kInkLight : (color ?? _kInk),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One column holding two stacked metrics split by a hairline.
  Widget _stack(Widget top, Widget bottom, Color? bg, {bool lastCol = false}) =>
      Expanded(
        flex: _flexCol,
        child: Container(
          decoration: _box(bg, lastCol: lastCol),
          child: Column(
            children: [
              Expanded(child: top),
              Container(height: 1, color: _kBorder),
              Expanded(child: bottom),
            ],
          ),
        ),
      );

  /// Column 1, split like the others: "date (Op)" label with the bold Op
  /// value below it on top, status pill only on the bottom.
  Widget _dateCell(String date, String? op, String status, Color? bg) {
    final bottom = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: _statusColor(status),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            status,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
    return Expanded(
      flex: _flexDate,
      child: Container(
        decoration: _box(bg),
        child: Column(
          children: [
            Expanded(child: _mini('$date (Op)', op, center: true, bold: true)),
            Container(height: 1, color: _kBorder),
            Expanded(child: Center(child: bottom)),
          ],
        ),
      ),
    );
  }

  /// One day (or the Total row).
  /// v: opening, purchase, sales, liveClosing, inHand, wastage, claimed,
  ///    diff, corrected
  Widget _dataRow(
    String dateLabel,
    List<String?> v,
    String status, {
    Color? bg,
    bool isLast = false,
  }) {
    final diffNa = v[7] == null || v[7] == 'N/A';
    return Container(
      height: _rowH,
      decoration: BoxDecoration(
        border:
            isLast ? null : const Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dateCell(dateLabel, v[0], status, bg),
          _stack(
            _mini('Pur', v[1], color: _posColor),
            _mini('Sal', v[2], color: _negColor),
            bg,
          ),
          _stack(_mini('Wast', v[5]), _mini('Clm', v[6]), bg),
          _stack(_mini('Live Cl', v[3]), _mini('In Hand Cl', v[4]), bg),
          _stack(
            _mini('Diff', v[7], color: diffNa ? null : _diffColor(_num(v[7]))),
            _mini('Corr. Cl', v[8], bold: true),
            bg,
            lastCol: true,
          ),
        ],
      ),
    );
  }

  /// Product-card style shell so every date reads as its own block.
  Widget _dayCard(Widget row) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _kBorder),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.04),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    clipBehavior: Clip.antiAlias,
    child: row,
  );

  @override
  Widget build(BuildContext context) {
    final prep = prepare(days, summary);
    return Column(
      children: [
        for (var i = 0; i < prep.rows.length; i++)
          _dayCard(
            _dataRow(
              prep.dates[i],
              prep.rows[i],
              prep.statuses[i],
              isLast: true,
            ),
          ),
        _dayCard(
          _dataRow(
            'Total',
            prep.total,
            _s(summary['status'], 'N/A'),
            bg: _totalBg,
            isLast: true,
          ),
        ),
      ],
    );
  }
}

class _HistoryRows {
  final List<String> dates;
  final List<List<String?>> rows;
  final List<String> statuses;
  final List<String?> total;
  final String totalStatus;
  const _HistoryRows(
    this.dates,
    this.rows,
    this.statuses,
    this.total,
    this.totalStatus,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PDF EXPORT — same columns, order and values as the on-screen table
// ─────────────────────────────────────────────────────────────────────────────
PdfColor _pc(Color c) => PdfColor.fromInt(c.value);

Future<Uint8List> _buildStockHistoryPdf(
  StockItem it,
  List<Map<String, dynamic>> days,
  Map<String, dynamic> summary,
) async {
  final d = _HistoryTable.prepare(days, summary);
  final doc = pw.Document();
  final page = PdfPageFormat.a4.landscape;
  const margin = 24.0;
  // Scale the table's natural widths to the printable page width.
  final k = (page.width - margin * 2 - 1) / _HistoryTable._naturalW;
  double w(double x) => x * k;
  const rowH = 22.0;
  const hRow = 18.0;
  const dateW = _HistoryTable._dateW;
  const cw = _HistoryTable._w;
  final ink = _pc(_kInk);
  final inkLight = _pc(_kInkLight);
  final line = _pc(_kBorder);
  final headBg = _pc(_HistoryTable._headBg);
  final totalBg = _pc(_HistoryTable._totalBg);

  pw.BoxDecoration box(PdfColor? bg) => pw.BoxDecoration(
    color: bg,
    border: pw.Border(
      right: pw.BorderSide(color: line, width: 0.5),
      bottom: pw.BorderSide(color: line, width: 0.5),
    ),
  );

  pw.Widget head(String t, double width, double h) => pw.Container(
    width: w(width),
    height: h,
    alignment: pw.Alignment.center,
    decoration: box(headBg),
    child: pw.Text(
      t,
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(
        fontSize: 8,
        fontWeight: pw.FontWeight.bold,
        color: inkLight,
      ),
    ),
  );

  pw.Widget cell(
    String t,
    double width, {
    PdfColor? bg,
    PdfColor? color,
    bool bold = false,
    bool italic = false,
    pw.Widget? child,
  }) => pw.Container(
    width: w(width),
    height: rowH,
    alignment: pw.Alignment.center,
    decoration: box(bg),
    child:
        child ??
        pw.Text(
          t,
          style: pw.TextStyle(
            fontSize: 8.5,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal,
            color: color ?? ink,
          ),
        ),
  );

  pw.Widget pill(String status, PdfColor? bg) => cell(
    '',
    cw[9],
    bg: bg,
    child: pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: pw.BoxDecoration(
        color: _pc(_HistoryTable._statusColor(status)),
        borderRadius: pw.BorderRadius.circular(3),
      ),
      child: pw.Text(
        status,
        style: pw.TextStyle(
          fontSize: 7,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.white,
        ),
      ),
    ),
  );

  pw.Widget dataRow(
    String dateLabel,
    List<String?> v,
    String status, {
    PdfColor? bg,
    bool bold = false,
  }) {
    final diffRaw = v[7];
    final diffNa = diffRaw == null || diffRaw == 'N/A';
    final inHandNa = v[4] == null || v[4] == 'N/A';
    return pw.Row(
      children: [
        cell(dateLabel, dateW, bg: bg, bold: true),
        for (var i = 0; i < 4; i++)
          cell(v[i] ?? 'N/A', cw[i], bg: bg, bold: bold),
        cell(
          v[4] ?? 'N/A',
          cw[4],
          bg: bg,
          bold: bold,
          italic: inHandNa,
          color: inHandNa ? inkLight : null,
        ),
        cell(v[5] ?? 'N/A', cw[5], bg: bg, bold: bold),
        cell(v[6] ?? 'N/A', cw[6], bg: bg, bold: bold),
        cell(
          diffNa ? 'N/A' : diffRaw,
          cw[7],
          bg: bg,
          bold: bold,
          italic: diffNa,
          color: diffNa ? inkLight : _pc(_diffColor(_num(diffRaw))),
        ),
        cell(v[8] ?? 'N/A', cw[8], bg: bg, bold: true),
        pill(status, bg),
      ],
    );
  }

  final liveW = cw[0] + cw[1] + cw[2] + cw[3];
  final headerRow = pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      head('Date', dateW, hRow * 2),
      pw.Column(
        children: [
          head('Live', liveW, hRow),
          pw.Row(
            children: [
              head('Opening', cw[0], hRow),
              head('Purchase', cw[1], hRow),
              head('Sales', cw[2], hRow),
              head('Closing', cw[3], hRow),
            ],
          ),
        ],
      ),
      pw.Column(
        children: [head('In hand', cw[4], hRow), head('Closing', cw[4], hRow)],
      ),
      head('Wastage', cw[5], hRow * 2),
      head('Claimed', cw[6], hRow * 2),
      head('Diff', cw[7], hRow * 2),
      head('Corrected\nClosing', cw[8], hRow * 2),
      head('Status', cw[9], hRow * 2),
    ],
  );

  final generated = _fmtDateTime12(DateTime.now());
  doc.addPage(
    pw.MultiPage(
      pageFormat: page,
      margin: const pw.EdgeInsets.all(margin),
      // The table header repeats on every page.
      header:
          (ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                it.productName,
                style: pw.TextStyle(
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Stock Details${it.productId.isNotEmpty ? '  ·  ${it.productId}' : ''}  ·  Generated $generated',
                style: pw.TextStyle(fontSize: 8, color: inkLight),
              ),
              pw.SizedBox(height: 8),
              headerRow,
            ],
          ),
      build:
          (ctx) => [
            for (var i = 0; i < d.rows.length; i++)
              dataRow(d.dates[i], d.rows[i], d.statuses[i]),
            dataRow('Total', d.total, d.totalStatus, bg: totalBg, bold: true),
          ],
    ),
  );
  return doc.save();
}

// ─────────────────────────────────────────────────────────────────────────────
// IMAGE UPLOAD (multipart — same endpoint as ManualStockEntry.php)
// ─────────────────────────────────────────────────────────────────────────────
Future<String> _uploadStockImage(File file) async {
  try {
    final req = http.MultipartRequest('POST', Uri.parse(_kImageUploadUrl));
    req.files.add(await http.MultipartFile.fromPath('image', file.path));
    final streamed = await req.send().timeout(const Duration(seconds: 60));
    if (streamed.statusCode != 200) {
      throw Exception('Network response was not ok');
    }
    final body = await streamed.stream.bytesToString();
    final data = jsonDecode(body);
    if (data is Map && _truthy(data['error'])) {
      throw Exception(_s(data['message'], 'Failed to upload image'));
    }
    return _s(data is Map ? data['filename'] : null, file.path.split('/').last);
  } on Exception catch (e) {
    final msg = e.toString().replaceFirst('Exception: ', '');
    throw Exception(
      msg.isEmpty || msg == 'Network response was not ok'
          ? 'Failed to upload image. Please try again.'
          : msg,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ACTION SHEET — "TAKE ACTION"
//   Section 1 : approval (wastage / claimed split → APPROVE)
//   Section 2 : manual closing-stock entry (qty + photo → SAVE)
// ─────────────────────────────────────────────────────────────────────────────
class _ActionSheet extends StatefulWidget {
  final StockItem item;
  final DateTime date;
  final ApiService api;
  final String employeeId;
  final String employeeName;

  const _ActionSheet({
    required this.item,
    required this.date,
    required this.api,
    required this.employeeId,
    required this.employeeName,
  });

  @override
  State<_ActionSheet> createState() => _ActionSheetState();
}

class _ActionSheetState extends State<_ActionSheet> {
  // load state
  bool _loading = true;
  String _loadError = '';

  // product data (from manual_vs_live_stock for this product)
  double _salesPrice = 0;
  double _actualPrice = 0;
  String _unit = 'Lit';
  double _inHandClosing = 0;
  String _qsProductId = '';
  String _stockId = '';

  // manual entry state
  bool _manualSaved = false;
  double _liveClosing = 0;
  double? _manualClosing; // saved manual closing (if any)
  String _savedImageName = ''; // image already on the server
  File? _image; // local preview of the freshly picked photo
  String? _uploadedImageName; // processed + uploaded file name
  bool _imageBusy = false; // processing / uploading photo

  // tolerance (wastage / claimed)
  bool _hasWTol = false;
  bool _hasCTol = false;
  double _allowedW = 0, _actualW = 0, _allowedC = 0, _actualC = 0;
  String _wStatus = '', _cStatus = '';

  // inputs
  final _wCtrl = TextEditingController(text: '0.00');
  final _cCtrl = TextEditingController(text: '0.00');
  final _reasonCtrl = TextEditingController();
  final _closingCtrl = TextEditingController();

  // users
  List<Map<String, dynamic>> _users = [];
  bool _usersLoading = false;
  Map<String, dynamic>? _user;

  bool _approving = false;
  bool _saving = false;

  StockItem get it => widget.item;
  double get _variance => it.variance;

  @override
  void initState() {
    super.initState();
    _stockId = it.stockId;
    _qsProductId = it.qsProductId;
    _liveClosing = it.liveClosing;
    _loadAll();
    _loadUsers();
  }

  @override
  void dispose() {
    _wCtrl.dispose();
    _cCtrl.dispose();
    _reasonCtrl.dispose();
    _closingCtrl.dispose();
    super.dispose();
  }

  // ── Loading ───────────────────────────────────────────────────────────────
  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _loadError = '';
    });
    try {
      // 1) product detail for the selected date (price, unit, manual stock…)
      final res = await widget.api.callApi(
        requestTag: 'manual_vs_live_stock',
        vcon: {'date': _ymd(widget.date), 'product_id': it.productId},
        requireAuth: true,
      );
      final content = _map(res['content']);
      if (content['error'] == true) {
        throw Exception(_s(content['message'], 'Product details not found'));
      }
      final rows = _list(content['data']);
      if (rows.isEmpty) throw Exception('Product details not found');
      final p = rows.firstWhere(
        (r) => _s(r['product_id']) == it.productId,
        orElse: () => rows.first,
      );

      final vc = _map(p['value_calculations']);
      final pr = _map(p['pricing_info']);
      final manual = _map(p['manual_stock']);
      final liveMap = _map(p['live_stock']);
      if (liveMap['closing_stock'] != null) {
        _liveClosing = _num(liveMap['closing_stock']);
      }

      _salesPrice = _num(vc['sales_price'] ?? pr['sales_price']);
      _actualPrice = _num(vc['actual_sales_price'] ?? pr['actual_sales_price']);
      _unit = _s(p['unit'], 'Lit');
      _qsProductId = _s(p['qs_product_id'], it.qsProductId);
      final manualClosing = manual['closing_stock'];
      _inHandClosing = _num(manualClosing ?? p['closing_stock']);

      if (manualClosing != null) {
        _manualSaved = true;
        _manualClosing = _num(manualClosing);
        _closingCtrl.text = _f2(_num(manualClosing));
        final img = _s(manual['closing_stock_image']);
        if (img.isNotEmpty) _savedImageName = img;
        final sid = _s(manual['stock_id']);
        if (sid.isNotEmpty) _stockId = sid;
      }

      if (!mounted) return;
      setState(() => _loading = false);

      // 2) tolerance details (failures are non-fatal, like the web page)
      await Future.wait([_loadWastageTol(), _loadClaimedTol()]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _loadWastageTol() async {
    try {
      final res = await widget.api.callApi(
        requestTag: 'get_wastage_details',
        vcon: {'qs_product_id': _qsProductId},
        requireAuth: true,
      );
      final c = _map(res['content']);
      if (c['error'] == true) return;
      final tol = _map(_map(_map(c['data'])['summary'])['tolerance_analysis']);
      final det = _map(tol['details']);
      if (!mounted) return;
      setState(() {
        _hasWTol = true;
        _allowedW = _num(det['allowed_wastage_qty']);
        _actualW = _num(det['actual_wastage_qty']);
        _wStatus = _s(tol['status'], 'N/A');
      });
    } catch (_) {}
  }

  Future<void> _loadClaimedTol() async {
    try {
      final res = await widget.api.callApi(
        requestTag: 'get_claimed_wastage_details',
        vcon: {'qs_product_id': _qsProductId},
        requireAuth: true,
      );
      final c = _map(res['content']);
      final tol = _map(_map(_map(c['data'])['summary'])['tolerance_analysis']);
      if (tol.isEmpty) return;
      final det = _map(tol['details']);
      if (!mounted) return;
      setState(() {
        _hasCTol = true;
        _allowedC = _num(det['allowed_wastage_qty']);
        _actualC = _num(det['actual_wastage_qty']);
        _cStatus = _s(tol['status'], 'N/A');
      });
    } catch (_) {}
  }

  Future<void> _loadUsers() async {
    setState(() => _usersLoading = true);
    try {
      final res = await widget.api.callApi(
        requestTag: 'user_dropdown_list',
        vcon: {},
        requireAuth: true,
      );
      final c = _map(res['content']);
      if (c['users'] == null) throw Exception('Invalid response format');
      if (!mounted) return;
      setState(() {
        _users = _list(c['users']);
        _usersLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _usersLoading = false);
      _toast('Error loading users. Please try again.');
    }
  }

  void _toast(String m, {bool error = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(m),
        backgroundColor: error ? _kDanger : _kSuccess,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ── Derived validation (ports of validateWastageLimit & friends) ──────────
  double get _w => double.tryParse(_wCtrl.text) ?? 0;
  double get _c => double.tryParse(_cCtrl.text) ?? 0;
  double get _varAbs => _variance.abs();
  bool get _positive => _variance > 0;
  bool get _sumMatches => _varAbs > 0 && ((_w + _c) - _varAbs).abs() <= 0.01;
  bool get _wastageExceeded => _w != 0 && (_actualW + _w) > _allowedW;
  bool get _claimedExceeded => (_actualC + _c) > _allowedC;
  bool get _blocked =>
      _positive ||
      _wastageExceeded ||
      (_kBlockOnClaimedLimit && _claimedExceeded);

  String get _blockLabel {
    if (_positive) return 'POSITIVE VARIANCE - NO WASTAGE ALLOWED';
    if (_wastageExceeded && _kBlockOnClaimedLimit && _claimedExceeded) {
      return 'WASTAGE & CLAIMED LIMIT EXCEEDED';
    }
    if (_wastageExceeded) return 'WASTAGE LIMIT EXCEEDED';
    return 'CLAIMED LIMIT EXCEEDED';
  }

  // wastage ⇄ claimed are linked: they always add up to |variance|
  void _onWastageChanged(String v) {
    if (_variance != 0) {
      final w = double.tryParse(v) ?? 0;
      final c = (_varAbs - w).clamp(0, double.infinity).toDouble();
      _cCtrl.text = _f2(c);
    }
    setState(() {});
  }

  void _onClaimedChanged(String v) {
    if (_variance != 0) {
      final c = double.tryParse(v) ?? 0;
      final w = (_varAbs - c).clamp(0, double.infinity).toDouble();
      _wCtrl.text = _f2(w);
    }
    setState(() {});
  }

  // ── Approve ───────────────────────────────────────────────────────────────
  Future<void> _approve() async {
    if (_blocked) {
      _toast('Cannot approve: Wastage limit exceeded');
      return;
    }
    if (_user == null || _s(_user!['user_id']).isEmpty) {
      _toast('Please select a valid user before approving');
      return;
    }
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      _toast('Please enter a reason');
      return;
    }
    if (_c <= 0 && _w <= 0) {
      _toast(
        'Either claimed quantity or wastage quantity must be greater than 0',
      );
      return;
    }

    setState(() => _approving = true);
    try {
      final res = await widget.api.callApi(
        requestTag: 'stock_approval',
        vcon: {
          'stock_id': _stockId,
          'approved_by_id': widget.employeeId,
          'approved_by_name': widget.employeeName,
          'wastage_qty': _w,
          'claimed_qty': _c,
          'rate': _salesPrice,
          'reason': reason,
          'difference': _variance,
          'user_id': _s(_user!['user_id']),
          'user_name': _s(_user!['first_name'], 'No Name'),
        },
        requireAuth: true,
      );
      final c = _map(res['content']);
      if (c['error'] == true)
        throw Exception(_s(c['message'], 'Approval failed'));
      if (c['error'] != false)
        throw Exception(_s(c['message'], 'Approval failed'));
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_s(c['message'], 'Approved')),
          backgroundColor: _kSuccess,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _approving = false);
      _toast(
        'Failed to approve stock: ${e.toString().replaceFirst('Exception: ', '')}',
      );
    }
  }

  // ── Manual entry (same flow as StockEntryScreen) ──────────────────────────
  //   photo  → ImageProcessor.smartProcess (resize + staff badge) → upload
  //   create → update_manual_stock   |   update → update_closing_stock
  Future<void> _pickImage() async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (c) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_camera_rounded),
                  title: const Text('Take a photo'),
                  onTap: () => Navigator.pop(c, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_rounded),
                  title: const Text('Choose from gallery'),
                  onTap: () => Navigator.pop(c, ImageSource.gallery),
                ),
              ],
            ),
          ),
    );
    if (src == null) return;

    XFile? x;
    try {
      x = await ImagePicker().pickImage(source: src);
    } catch (_) {
      _toast('Could not open the image picker');
      return;
    }
    if (x == null) return;

    final f = File(x.path);
    setState(() {
      _image = f;
      _uploadedImageName = null;
      _imageBusy = true;
    });
    try {
      final name = await _processAndUpload(f);
      if (!mounted) return;
      setState(() {
        _uploadedImageName = name;
        _imageBusy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _image = null;
        _imageBusy = false;
      });
      _toast('Image upload failed. Please try again.');
    }
  }

  Future<String> _processAndUpload(File file) async {
    final location = await ImageProcessor.getCurrentLocation();
    final timestamp = ImageProcessor.formatTimestamp(DateTime.now());
    final result = await ImageProcessor.smartProcess(
      file: file,
      productId: it.productId,
      staff: StaffDetails(
        employeeId: widget.employeeId,
        employeeName: widget.employeeName,
        timestamp: timestamp,
        location: location,
      ),
    );
    final name = await widget.api.uploadStockImage(
      result.bytes,
      result.suggestedFileName,
    );
    if (name == null || name.isEmpty) throw Exception('Upload failed');
    return name;
  }

  Future<bool> _createStockEntry(double cs, String img) async {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    final res = await widget.api.callApi(
      requestTag: 'update_manual_stock',
      vcon: {
        'bulk_data': [
          {
            'category_id': it.categoryId,
            'category_name': it.categoryName,
            'product_id': it.productId,
            'product_name': it.productName,
            'closing_stock': cs,
            'today_sales': 0,
            'closing_stock_image_name': img,
            'entry_date': _ymd(widget.date),
            'entry_time': '$hh:$mm:$ss',
            'employee_id': widget.employeeId,
            'employee_name': widget.employeeName,
          },
        ],
      },
      requireAuth: true,
    );
    final c = _map(res['content']);
    return res['content'] != null && c['error'] != true;
  }

  Future<bool> _updateStockEntry(double cs, String img) async {
    final res = await widget.api.callApi(
      requestTag: 'update_closing_stock',
      vcon: {
        'stock_id': _stockId,
        'closing_stock': cs,
        'updated_by_id': widget.employeeId,
        'updated_by_name': widget.employeeName,
        'source': 'crista',
        if (img.isNotEmpty) 'closing_stock_image_name': img,
      },
      requireAuth: true,
    );
    final c = _map(res['content']);
    return res['content'] != null && c['error'] != true;
  }

  Future<void> _saveManual() async {
    final closing = double.tryParse(_closingCtrl.text.trim());
    if (closing == null || closing < 0) {
      _toast('Please enter a valid closing stock (must be 0 or greater)');
      return;
    }
    if (_imageBusy) {
      _toast('Image is still uploading. Please wait.');
      return;
    }
    if (_uploadedImageName == null) {
      _toast(
        _manualSaved
            ? 'Upload a new image to update'
            : 'Please upload an image of the physical stock',
      );
      return;
    }
    if (!_manualSaved &&
        (it.productId.isEmpty ||
            it.categoryId.isEmpty ||
            it.productName.isEmpty)) {
      _toast('Missing required product information. Please try again.');
      return;
    }

    setState(() => _saving = true);
    try {
      final ok =
          _manualSaved
              ? await _updateStockEntry(closing, _uploadedImageName!)
              : await _createStockEntry(closing, _uploadedImageName!);
      if (!ok) throw Exception('Save failed');
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _manualSaved
                ? 'Stock entry updated! Closing Stock: ${_f2(closing)}'
                : 'Stock entry submitted successfully! Closing Stock: ${_f2(closing)}',
          ),
          backgroundColor: _kSuccess,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(
        'Failed to submit stock entry: ${e.toString().replaceFirst('Exception: ', '')}',
      );
    }
  }

  // ── User picker ───────────────────────────────────────────────────────────
  Future<void> _pickUser() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (c) {
        var q = '';
        return StatefulBuilder(
          builder: (c, setS) {
            final list =
                _users.where((u) {
                  final n =
                      '${_s(u['first_name'], 'No Name')} ${_s(u['user_id'])}';
                  return n.toLowerCase().contains(q.toLowerCase());
                }).toList();
            return SizedBox(
              height: MediaQuery.of(c).size.height * 0.7,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(c).viewInsets.bottom,
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _kBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 14, 20, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Select User', style: _tsTitle),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        onChanged: (v) => setS(() => q = v),
                        style: _tsInput,
                        decoration: InputDecoration(
                          hintText: 'Search user...',
                          hintStyle: _tsInput.copyWith(
                            fontWeight: FontWeight.w500,
                            color: _kInkLight,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                          ),
                          isDense: true,
                          filled: true,
                          fillColor: _kSurface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: list.length,
                        itemBuilder:
                            (_, i) => ListTile(
                              title: Text(
                                _s(list[i]['first_name'], 'No Name'),
                                style: _tsValue,
                              ),
                              subtitle: Text(
                                'ID: ${_s(list[i]['user_id'])}',
                                style: _tsLabel,
                              ),
                              trailing:
                                  _s(_user?['user_id']) ==
                                          _s(list[i]['user_id'])
                                      ? const Icon(
                                        Icons.check_rounded,
                                        color: _kAccent,
                                      )
                                      : null,
                              onTap: () => Navigator.pop(c, list[i]),
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (picked != null) setState(() => _user = picked);
  }

  void _viewImage(Widget image) {
    showDialog(
      context: context,
      builder:
          (c) => Dialog(
            backgroundColor: Colors.black,
            insetPadding: const EdgeInsets.all(12),
            child: Stack(
              children: [
                InteractiveViewer(child: Center(child: image)),
                Positioned(
                  right: 4,
                  top: 4,
                  child: IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.pop(c),
                  ),
                ),
              ],
            ),
          ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  // BUILD  (layout follows the wastage / claimed drill-down sheets)
  // ═════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder:
            (ctx, sc) => Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _kBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  _header(ctx),
                  const Divider(height: 1, color: _kBorder),
                  Expanded(
                    child:
                        _loading
                            ? const Center(child: CircularProgressIndicator())
                            : _loadError.isNotEmpty
                            ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.error_outline_rounded,
                                      size: 44,
                                      color: _kDanger,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _loadError,
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      onPressed: _loadAll,
                                      icon: const Icon(
                                        Icons.refresh_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Retry'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            : ListView(
                              controller: sc,
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                10,
                                16,
                                20,
                              ),
                              children: [
                                _buildApprovalSection(),
                                const SizedBox(height: 14),
                                _buildManualSection(),
                              ],
                            ),
                  ),
                ],
              ),
            ),
      ),
    );
  }

  Widget _header(BuildContext ctx) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _kAccent.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.task_alt_rounded, size: 20, color: _kAccent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Stock Action', style: _tsTitle),
              const SizedBox(height: 1),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: it.productName,
                      style: _tsBody.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (it.categoryName.isNotEmpty)
                      TextSpan(
                        text: '  •  ${it.categoryName}',
                        style: _tsBody.copyWith(
                          fontWeight: FontWeight.w500,
                          color: _kInkLight,
                        ),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(ctx),
        ),
      ],
    ),
  );

  InputDecoration _dec({String? hint, String? suffix}) => InputDecoration(
    hintText: hint,
    hintStyle: _tsInput.copyWith(
      fontWeight: FontWeight.w500,
      color: _kInkLight,
    ),
    suffixText: suffix,
    suffixStyle: _tsBody.copyWith(color: _kInkLight),
    isDense: true,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _kBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _kBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _kAccent),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _kBorder),
    ),
  );

  Widget _banner(String text, Color color, IconData icon) => Container(
    margin: const EdgeInsets.only(top: 6),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withOpacity(0.35)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: _tsBody.copyWith(color: color))),
      ],
    ),
  );

  static const TextStyle _lbl = _tsLabel;

  // ── Section 1 : approval ──────────────────────────────────────────────────
  Widget _buildApprovalSection() {
    final unit = _unit;
    final varianceColor =
        _variance > 0 ? _kSuccess : (_variance < 0 ? _kDanger : _kInkLight);
    final varianceTag =
        _variance > 0 ? 'Excess' : (_variance < 0 ? 'Shortage' : 'Matched');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // summary strip: Price | Live | In-Hand | Diff
        _summaryStrip(unit, varianceColor, varianceTag),

        // wastage + claimed
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _qtyField(
                'Wastage Qty',
                _wCtrl,
                _onWastageChanged,
                _w * _salesPrice,
                _hasWTol ? _actualW : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _qtyField(
                'Claimed Qty',
                _cCtrl,
                _onClaimedChanged,
                _c * _salesPrice,
                _hasCTol ? _actualC : null,
              ),
            ),
          ],
        ),

        if (_hasWTol || _hasCTol)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_hasWTol) ...[
                  _pill(
                    'Wastage: ${_f2(_actualW)} / ${_f2(_allowedW)} $unit',
                    _tolColor(_wStatus),
                  ),
                  Text('($_wStatus)', style: _tsLabel),
                ],
              ],
            ),
          ),
        if (_wastageExceeded)
          _banner(
            'Wastage limit exceeded by: ${_f2((_actualW + _w - _allowedW).abs())} $unit.',
            _kWarning,
            Icons.warning_amber_rounded,
          ),
        if (_claimedExceeded && _hasCTol)
          _banner(
            'Claimed limit exceeded by: ${_f2((_actualC + _c - _allowedC).abs())} $unit.',
            _kWarning,
            Icons.warning_amber_rounded,
          ),

        if (_positive)
          _banner(
            'Purchase Entry Missing. Cannot approve positive variance. '
            'Variance must be negative (shortage) to approve.',
            _kWarning,
            Icons.info_outline_rounded,
          )
        else if (_variance != 0)
          (_sumMatches
              ? _banner(
                'Corrected Closing: ${_f2(_inHandClosing)} $unit. Difference Price: ₹ 0.00',
                _kSuccess,
                Icons.check_circle_outline_rounded,
              )
              : _banner(
                'Sum Mismatch: ${_f2(_w + _c)} $unit ≠ ${_f2(_varAbs)} $unit. '
                'Difference: ${_f2(((_w + _c) - _varAbs).abs())} $unit',
                _kDanger,
                Icons.error_outline_rounded,
              )),

        const SizedBox(height: 10),
        // user
        const Text('Select User', style: _lbl),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: _users.isEmpty ? null : _pickUser,
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    border: Border.all(color: _kBorder),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _usersLoading
                              ? 'Loading users...'
                              : _user == null
                              ? 'Select a user...'
                              : '${_s(_user!['first_name'], 'No Name')} (ID: ${_s(_user!['user_id'])})',
                          overflow: TextOverflow.ellipsis,
                          style: _tsInput.copyWith(
                            color: _user == null ? _kInkLight : _kInk,
                            fontWeight:
                                _user == null
                                    ? FontWeight.w500
                                    : FontWeight.w700,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: _kInkLight,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: _usersLoading ? null : _loadUsers,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  border: Border.all(color: _kBorder),
                  borderRadius: BorderRadius.circular(10),
                ),
                child:
                    _usersLoading
                        ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(
                          Icons.sync_rounded,
                          size: 20,
                          color: _kInkLight,
                        ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text('Reason', style: _lbl),
        const SizedBox(height: 4),
        TextField(
          controller: _reasonCtrl,
          minLines: 2,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: _dec(hint: 'Enter reason...'),
          style: _tsInput,
        ),
        const SizedBox(height: 10),

        // approve button / hint
        if (_positive)
          _disabledBtn('POSITIVE VARIANCE', Icons.block_rounded)
        else if (_variance == 0)
          _hint('No variance to approve')
        else if (!_sumMatches)
          _hint(
            (_w + _c) == 0
                ? 'Enter wastage and claimed quantities to approve'
                : 'Wastage Qty (${_f2(_w)}) + Claimed Qty (${_f2(_c)}) = ${_f2(_w + _c)} '
                    'but should equal ${_f2(_varAbs)} (Off by: ${((_w + _c) - _varAbs).abs().toStringAsFixed(3)})',
          )
        else if (_blocked)
          _disabledBtn(_blockLabel, Icons.block_rounded)
        else
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              onPressed: _approving ? null : _approve,
              icon:
                  _approving
                      ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                      : const Icon(Icons.check_rounded),
              label: Text(_approving ? 'Processing...' : 'APPROVE'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kSuccess,
                foregroundColor: Colors.white,
                elevation: 0,
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _disabledBtn(String label, IconData icon) => SizedBox(
    width: double.infinity,
    height: 44,
    child: ElevatedButton.icon(
      onPressed: null,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        disabledBackgroundColor: _kDanger.withOpacity(0.15),
        disabledForegroundColor: _kDanger,
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );

  Widget _hint(String t) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: _kWarning.withOpacity(0.1),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, size: 15, color: _kWarning),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t,
            style: _tsBody.copyWith(color: const Color(0xFFB45309)),
          ),
        ),
      ],
    ),
  );

  /// 4-cell summary card. Short labels; value on top, unit / tag below so every
  /// cell has the same height and lines up.
  Widget _summaryStrip(String unit, Color varColor, String varTag) {
    Widget cell(
      IconData icon,
      String label,
      String value,
      String sub, {
      Color? color,
    }) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 12, color: _kAccent),
                const SizedBox(width: 3),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: _kInkLight,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: color ?? _kInk,
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                sub,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: color ?? _kInkLight,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    Widget divider() =>
        Container(width: 1, height: 38, color: _kAccent.withOpacity(0.18));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      decoration: BoxDecoration(
        color: _kAccent.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kAccent.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          cell(Icons.sell_outlined, 'Price', '₹${_f2(_salesPrice)}', '/ $unit'),
          divider(),
          cell(Icons.sensors_rounded, 'Live', _f2(_liveClosing), unit),
          divider(),
          cell(
            Icons.inventory_2_outlined,
            'In-Hand',
            _f2(_inHandClosing),
            unit,
          ),
          divider(),
          cell(
            Icons.balance_rounded,
            'Diff',
            _f2(_variance.abs()),
            varTag,
            color: varColor,
          ),
        ],
      ),
    );
  }

  /// Qty input. Label on line 1, consumed qty on line 2 (same height in both
  /// columns so the two inputs always line up), price under the input.
  Widget _qtyField(
    String label,
    TextEditingController ctrl,
    ValueChanged<String> onChanged,
    double price,
    double? consumed,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _lbl),
        const SizedBox(height: 2),
        Text(
          consumed == null ? 'Consumed —' : 'Consumed ${_f2(consumed)} $_unit',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: consumed == null ? _kInkLight : _kSuccess,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          onChanged: onChanged,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,3}')),
          ],
          decoration: _dec(suffix: _unit),
          style: _tsInput,
        ),
        const SizedBox(height: 3),
        Text('Price: ₹${_f2(price)}', style: _tsLabel),
      ],
    );
  }

  // ── Section 2 : manual closing stock (separate compact card) ──────────────
  Widget _buildManualSection() {
    final unit = _unit;
    final busy = _saving || _imageBusy;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // title  …  live / saved-manual pills
          Row(
            children: [
              const Icon(Icons.edit_note_rounded, size: 17, color: _kInk),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Manual Stock Entry',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _tsValue,
                ),
              ),
              if (_manualSaved && _manualClosing != null)
                _pill('Manual: ${_f2(_manualClosing!)} $unit', _kSuccess),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: const [
              Text('Closing Qty', style: _lbl),
              SizedBox(width: 3),
              Text(
                '*',
                style: TextStyle(
                  fontSize: 10.5,
                  color: _kDanger,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          // qty + photo + save : ONE compact row
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 5,
                child: SizedBox(
                  height: 46,
                  child: TextField(
                    controller: _closingCtrl,
                    enabled: !_saving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,3}'),
                      ),
                    ],
                    decoration: _dec(hint: 'Qty', suffix: unit),
                    style: _tsInput,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _imageTile(),
              const SizedBox(width: 8),
              Expanded(
                flex: 4,
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: busy ? null : _saveManual,
                    icon:
                        _saving
                            ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                            : Icon(
                              _manualSaved
                                  ? Icons.sync_rounded
                                  : Icons.save_rounded,
                              size: 17,
                            ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _saving
                            ? 'Saving...'
                            : (_manualSaved ? 'UPDATE' : 'SAVE'),
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      backgroundColor: _kAccent,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: _kAccent.withOpacity(0.5),
                      disabledForegroundColor: Colors.white,
                      elevation: 0,
                      textStyle: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _manualSaved
                ? 'Add a new photo to update the saved entry'
                : 'Photo of the physical stock is required',
            style: _tsLabel,
          ),
        ],
      ),
    );
  }

  /// 46×46 photo tile that sits beside the closing-qty field.
  ///   local file → saved server image → camera icon.  Tap = full size
  ///   (or pick when empty); the small badge re-picks.
  Widget _imageTile() {
    const double s = 46;
    final cacheBust = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    final serverName =
        (_uploadedImageName != null && _uploadedImageName!.isNotEmpty)
            ? _uploadedImageName!
            : _savedImageName;
    final serverUrl =
        serverName.isEmpty
            ? null
            : '${ApiService.stockImageProxyUrl(serverName)}?v=$cacheBust';
    final hasImage = _image != null || serverUrl != null;

    Widget empty() => Container(
      width: s,
      height: s,
      decoration: BoxDecoration(
        color: _kAccent.withOpacity(0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kAccent.withOpacity(0.3)),
      ),
      child: const Icon(Icons.camera_alt_rounded, size: 21, color: _kAccent),
    );

    Widget full() =>
        _image != null
            ? Image.file(_image!, fit: BoxFit.contain)
            : Image.network(serverUrl!, fit: BoxFit.contain);

    if (_imageBusy) {
      return Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          color: _kAccent.withOpacity(0.07),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: _kAccent),
          ),
        ),
      );
    }

    if (!hasImage) {
      return GestureDetector(
        onTap: _saving ? null : _pickImage,
        child: empty(),
      );
    }

    final thumb =
        _image != null
            ? Image.file(
              _image!,
              width: s,
              height: s,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => empty(),
            )
            : Image.network(
              serverUrl!,
              width: s,
              height: s,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => empty(),
            );

    return SizedBox(
      width: s,
      height: s,
      child: Stack(
        children: [
          GestureDetector(
            onTap: () => _viewImage(full()),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: thumb,
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: GestureDetector(
              onTap: _saving ? null : _pickImage,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  color: _kAccent,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(6),
                    bottomRight: Radius.circular(10),
                  ),
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  size: 11,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
