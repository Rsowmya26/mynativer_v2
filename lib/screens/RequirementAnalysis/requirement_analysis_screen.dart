// lib/screens/Procurement/requirement_analysis_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../PreOrders/preorders_list_screen.dart'
    show PreOrderCustomerGroup, PreOrderProductGroup;
import '../PreOrders/preorder_customer_detail_screen.dart';
import 'purchase_requirement_tracking_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// (mirror the keys returned by GetLowStockAnalysis.php)
// ─────────────────────────────────────────────────────────────────────────────

double _num(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final s = v.toString().replaceAll(',', '').trim();
  return double.tryParse(s) ?? 0;
}

// ── Shared date/time formatting for anything coming back from the API as a
//    raw "YYYY-MM-DD" / "YYYY-MM-DD HH:MM:SS" / "HH:MM:SS" string — shown
//    everywhere as "31 July 2026" and "2:23 PM" (12-hour, AM/PM). Top-level
//    (not class methods) so both _RequirementAnalysisScreenState and
//    _LowStockCard can call them.
const List<String> _monthNamesFull = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "2026-07-31" -> "31 July 2026". Falls back to the original string if it
/// isn't a parseable date, so we never show a blank field.
String _fmtDateStrLong(String raw) {
  if (raw.isEmpty) return raw;
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  return '${d.day} ${_monthNamesFull[d.month - 1]} ${d.year}';
}

/// "2026-07-30 14:23:11" -> "30 July 2026, 2:23 PM".
String _fmtDateTimeStrLong(String raw) {
  if (raw.isEmpty) return raw;
  final d = DateTime.tryParse(
    raw.contains('T') ? raw : raw.replaceFirst(' ', 'T'),
  );
  if (d == null) return raw;
  final datePart = '${d.day} ${_monthNamesFull[d.month - 1]} ${d.year}';
  final timePart = _fmtTime12(
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}:00',
  );
  return timePart != null ? '$datePart, $timePart' : datePart;
}

/// "14:23:00" -> "2:23 PM". Returns null if raw is empty/unparseable.
String? _fmtTime12(String raw) {
  if (raw.isEmpty) return null;
  final parts = raw.split(':');
  if (parts.length < 2) return null;
  final hh = int.tryParse(parts[0]);
  final mm = int.tryParse(parts[1]);
  if (hh == null || mm == null) return null;
  final period = hh >= 12 ? 'PM' : 'AM';
  final h12 = hh % 12 == 0 ? 12 : hh % 12;
  return '$h12:${mm.toString().padLeft(2, '0')} $period';
}

/// A purchase_requirement row that has already been raised but is NOT YET
/// approved (is_approved = 0). Mirrors the shape returned by
/// GetLowStockAnalysis.php's `pending_purchase_requirements` array.
class PendingPurchaseRequirement {
  final String purReqId;
  final double requiredQty;
  final String purchaseDate;
  final String? deliveryClusterName;
  final String? assignedPurchasedPersonName;
  final String raisedById;
  final String raisedByName;
  final String raisedAt;
  final String status;

  const PendingPurchaseRequirement({
    required this.purReqId,
    required this.requiredQty,
    required this.purchaseDate,
    this.deliveryClusterName,
    this.assignedPurchasedPersonName,
    required this.raisedById,
    required this.raisedByName,
    required this.raisedAt,
    required this.status,
  });

  factory PendingPurchaseRequirement.fromJson(Map<String, dynamic> j) =>
      PendingPurchaseRequirement(
        purReqId: j['pur_req_id']?.toString() ?? '',
        requiredQty: _num(j['required_qty']),
        purchaseDate: j['purchase_date']?.toString() ?? '',
        deliveryClusterName: j['delivery_cluster_name']?.toString(),
        assignedPurchasedPersonName:
            j['assigned_purchased_person_name']?.toString(),
        raisedById: j['raised_by_id']?.toString() ?? '',
        raisedByName: j['raised_by_name']?.toString() ?? '',
        raisedAt: j['raised_at']?.toString() ?? '',
        status: j['status']?.toString() ?? 'Pending',
      );
}

/// A purchase_requirement row that is ALREADY APPROVED (is_approved = 1)
/// whose purchase_date is tomorrow. Mirrors the shape returned by
/// GetLowStockAnalysis.php's `approved_purchase_requirements` array.
class ApprovedPurchaseRequirement {
  final String purReqId;
  final double requiredQty;
  final String purchaseDate;
  final String? deliveryClusterName;
  final String? assignedPurchasedPersonName;
  final String raisedById;
  final String raisedByName;
  final String raisedAt;
  final String status;

  const ApprovedPurchaseRequirement({
    required this.purReqId,
    required this.requiredQty,
    required this.purchaseDate,
    this.deliveryClusterName,
    this.assignedPurchasedPersonName,
    required this.raisedById,
    required this.raisedByName,
    required this.raisedAt,
    required this.status,
  });

  factory ApprovedPurchaseRequirement.fromJson(Map<String, dynamic> j) =>
      ApprovedPurchaseRequirement(
        purReqId: j['pur_req_id']?.toString() ?? '',
        requiredQty: _num(j['required_qty']),
        purchaseDate: j['purchase_date']?.toString() ?? '',
        deliveryClusterName: j['delivery_cluster_name']?.toString(),
        assignedPurchasedPersonName:
            j['assigned_purchased_person_name']?.toString(),
        raisedById: j['raised_by_id']?.toString() ?? '',
        raisedByName: j['raised_by_name']?.toString() ?? '',
        raisedAt: j['raised_at']?.toString() ?? '',
        status: j['status']?.toString() ?? 'Approved',
      );
}

class LowStockProduct {
  final String productId;
  final String productName;
  final String categoryId;
  final String categoryName;
  final String unit;
  final double lastMonthSales;
  final double liveOpeningStock;
  final double todayPurchase;
  final double todaySales;
  final double todayWastage;
  final double todayClaimedWastage;
  final double currentStock;
  final double suggestedMinQty;
  final double suggestedAvgQty;
  final double stockVsSalesRatio;

  // percentage-mode only
  final String? stockLevel; // critical | urgent | warning
  final bool needsRestock;

  // qty-mode only
  final double? stockThreshold;
  final double? stockDeficit;
  final String? status;

  // preorder linkage (mirrors preorder_count_total / approved_count from
  // GetLowStockAnalysis.php — same fields used in the PreOrders screen)
  final int preorderCountTotal;
  final int approvedCount;

  // purchase requirements already raised but NOT YET approved (is_approved = 0)
  final List<PendingPurchaseRequirement> pendingPurchaseRequirements;
  final int pendingPurchaseRequirementCount;
  final double pendingPurchaseRequirementQty;
  final bool hasPendingPurchaseRequirement;

  // purchase requirements ALREADY APPROVED (is_approved = 1) for tomorrow only
  final List<ApprovedPurchaseRequirement> approvedPurchaseRequirements;
  final int approvedPurchaseRequirementCount;
  final double approvedPurchaseRequirementQty;
  final bool hasApprovedPurchaseRequirement;

  const LowStockProduct({
    required this.productId,
    required this.productName,
    required this.categoryId,
    required this.categoryName,
    required this.unit,
    required this.lastMonthSales,
    required this.liveOpeningStock,
    required this.todayPurchase,
    required this.todaySales,
    required this.todayWastage,
    required this.todayClaimedWastage,
    required this.currentStock,
    required this.suggestedMinQty,
    required this.suggestedAvgQty,
    required this.stockVsSalesRatio,
    this.stockLevel,
    this.needsRestock = false,
    this.stockThreshold,
    this.stockDeficit,
    this.status,
    this.preorderCountTotal = 0,
    this.approvedCount = 0,
    this.pendingPurchaseRequirements = const [],
    this.pendingPurchaseRequirementCount = 0,
    this.pendingPurchaseRequirementQty = 0,
    this.hasPendingPurchaseRequirement = false,
    this.approvedPurchaseRequirements = const [],
    this.approvedPurchaseRequirementCount = 0,
    this.approvedPurchaseRequirementQty = 0,
    this.hasApprovedPurchaseRequirement = false,
  });

  factory LowStockProduct.fromJson(Map<String, dynamic> j) => LowStockProduct(
    productId: j['product_id']?.toString() ?? '',
    productName: j['product_name']?.toString() ?? '',
    categoryId: j['product_category_id']?.toString() ?? '',
    categoryName: j['product_category_name']?.toString() ?? '',
    unit: j['unit']?.toString() ?? '',
    lastMonthSales: _num(j['last_month_sales']),
    liveOpeningStock: _num(j['live_opening_stock']),
    todayPurchase: _num(j['today_purchase']),
    todaySales: _num(j['today_sales']),
    todayWastage: _num(j['today_wastage']),
    todayClaimedWastage: _num(j['today_claimed_wastage']),
    currentStock: _num(j['current_stock']),
    suggestedMinQty: _num(j['suggested_min_qty']),
    suggestedAvgQty: _num(j['suggested_avg_qty']),
    stockVsSalesRatio: _num(j['stock_vs_sales_ratio']),
    stockLevel: j['stock_level']?.toString(),
    needsRestock: j['needs_restock'] == true,
    stockThreshold:
        j['stock_threshold'] != null ? _num(j['stock_threshold']) : null,
    stockDeficit: j['stock_deficit'] != null ? _num(j['stock_deficit']) : null,
    status: j['status']?.toString(),
    preorderCountTotal: (j['preorder_count_total'] as num?)?.toInt() ?? 0,
    approvedCount: (j['approved_count'] as num?)?.toInt() ?? 0,
    pendingPurchaseRequirements:
        (j['pending_purchase_requirements'] as List? ?? [])
            .whereType<Map>()
            .map(
              (e) => PendingPurchaseRequirement.fromJson(
                Map<String, dynamic>.from(e),
              ),
            )
            .toList(),
    pendingPurchaseRequirementCount:
        (j['pending_purchase_requirement_count'] as num?)?.toInt() ?? 0,
    pendingPurchaseRequirementQty: _num(j['pending_purchase_requirement_qty']),
    hasPendingPurchaseRequirement:
        j['has_pending_purchase_requirement'] == true,
    approvedPurchaseRequirements:
        (j['approved_purchase_requirements'] as List? ?? [])
            .whereType<Map>()
            .map(
              (e) => ApprovedPurchaseRequirement.fromJson(
                Map<String, dynamic>.from(e),
              ),
            )
            .toList(),
    approvedPurchaseRequirementCount:
        (j['approved_purchase_requirement_count'] as num?)?.toInt() ?? 0,
    approvedPurchaseRequirementQty: _num(
      j['approved_purchase_requirement_qty'],
    ),
    hasApprovedPurchaseRequirement:
        j['has_approved_purchase_requirement'] == true,
  );
}

class LowStockSummary {
  final int totalProductsAnalyzed;
  final int lowStockProductsCount;
  final String mode;
  final int critical;
  final int urgent;
  final int warning;
  // Items that only matched the qty rule and have no sales history to
  // compute a percentage tier from (stock_level_breakdown.low_stock).
  final int lowStock;

  // "Keep Preorders" — count of products (in the filtered list) that
  // currently have at least one pending (not-yet-completed) preorder.
  final int withPreordersCount;

  // Products with at least one purchase_requirement raised but not yet
  // approved, plus the total required_qty across all such pending rows.
  final int purchaseRaisedPendingCount;
  final double purchaseRaisedPendingQty;

  const LowStockSummary({
    required this.totalProductsAnalyzed,
    required this.lowStockProductsCount,
    required this.mode,
    this.critical = 0,
    this.urgent = 0,
    this.warning = 0,
    this.lowStock = 0,
    this.withPreordersCount = 0,
    this.purchaseRaisedPendingCount = 0,
    this.purchaseRaisedPendingQty = 0,
  });

  factory LowStockSummary.fromJson(Map<String, dynamic> j) {
    final breakdown = (j['stock_level_breakdown'] as Map?) ?? {};
    return LowStockSummary(
      totalProductsAnalyzed:
          (j['total_products_analyzed'] as num?)?.toInt() ?? 0,
      lowStockProductsCount:
          (j['low_stock_products_count'] as num?)?.toInt() ?? 0,
      mode: j['mode']?.toString() ?? 'qty',
      critical: (breakdown['critical'] as num?)?.toInt() ?? 0,
      urgent: (breakdown['urgent'] as num?)?.toInt() ?? 0,
      warning: (breakdown['warning'] as num?)?.toInt() ?? 0,
      lowStock: (breakdown['low_stock'] as num?)?.toInt() ?? 0,
      withPreordersCount: (j['with_preorders_count'] as num?)?.toInt() ?? 0,
      purchaseRaisedPendingCount:
          (j['purchase_raised_pending_count'] as num?)?.toInt() ?? 0,
      purchaseRaisedPendingQty: _num(j['purchase_raised_pending_qty']),
    );
  }
}

class PaginationInfo {
  final int currentPage;
  final int perPage;
  final int totalRecords;
  final int totalPages;
  final bool hasNext;

  const PaginationInfo({
    required this.currentPage,
    required this.perPage,
    required this.totalRecords,
    required this.totalPages,
    required this.hasNext,
  });

  factory PaginationInfo.fromJson(Map<String, dynamic> j) => PaginationInfo(
    currentPage: (j['current_page'] as num?)?.toInt() ?? 1,
    perPage: (j['per_page'] as num?)?.toInt() ?? 20,
    totalRecords: (j['total_records'] as num?)?.toInt() ?? 0,
    totalPages: (j['total_pages'] as num?)?.toInt() ?? 1,
    hasNext: j['has_next'] == true,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class RequirementAnalysisScreen extends StatefulWidget {
  // When true, the screen renders as bare body content (no Scaffold/AppBar
  // of its own) so it can be hosted inside another screen's TabBarView —
  // e.g. the "Requirement Analysis" tab in PreOrdersListScreen.
  final bool embedded;

  // Lets an embedding parent (e.g. a shared AppBar refresh button) trigger
  // this screen's reload without needing access to its private State type.
  final ValueChanged<VoidCallback>? onRefreshReady;

  // Stamped on approve/place-order calls made from the product-wise preorder
  // detail screen opened via the "Preorders" chip on a product card.
  final Map<String, dynamic>? employee;

  const RequirementAnalysisScreen({
    Key? key,
    this.embedded = false,
    this.onRefreshReady,
    this.employee,
  }) : super(key: key);

  @override
  State<RequirementAnalysisScreen> createState() =>
      _RequirementAnalysisScreenState();
}

class _RequirementAnalysisScreenState extends State<RequirementAnalysisScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Procurement';

  @override
  String getAnalyticsPageName() => 'RequirementAnalysis';

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _success = Color(0xFF10B981);
  static const Color _preorder = Color(0xFF22C55E);
  static const Color _preorderDeep = Color(0xFF16A34A);

  // ── Time picker theme: white dial/background, blue (_accent) selection —
  //    shared by every showTimePicker() call in this screen.
  Widget _timePickerThemeWrap(BuildContext tctx, Widget? child) {
    return Theme(
      data: Theme.of(tctx).copyWith(
        colorScheme: Theme.of(tctx).colorScheme.copyWith(
          primary: _accent,
          onPrimary: _white,
          surface: _white,
          onSurface: _ink,
        ),
        timePickerTheme: TimePickerThemeData(
          backgroundColor: _white,
          dialBackgroundColor: _white,
          dialHandColor: _accent,
          dialTextColor: MaterialStateColor.resolveWith(
            (states) => states.contains(MaterialState.selected) ? _white : _ink,
          ),
          hourMinuteColor: MaterialStateColor.resolveWith(
            (states) =>
                states.contains(MaterialState.selected) ? _accent : _surface,
          ),
          hourMinuteTextColor: MaterialStateColor.resolveWith(
            (states) => states.contains(MaterialState.selected) ? _white : _ink,
          ),
          dayPeriodColor: MaterialStateColor.resolveWith(
            (states) =>
                states.contains(MaterialState.selected)
                    ? _accent.withOpacity(0.12)
                    : Colors.transparent,
          ),
          dayPeriodTextColor: MaterialStateColor.resolveWith(
            (states) =>
                states.contains(MaterialState.selected) ? _accent : _inkLight,
          ),
          dayPeriodBorderSide: const BorderSide(color: _border),
          entryModeIconColor: _accent,
          helpTextStyle: const TextStyle(
            color: _inkLight,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      child: child!,
    );
  }

  // ── Date picker theme: white calendar background, blue (_accent)
  //    selection — shared by every showDatePicker() call in this screen.
  Widget _datePickerThemeWrap(BuildContext dctx, Widget? child) {
    return Theme(
      data: Theme.of(dctx).copyWith(
        colorScheme: Theme.of(dctx).colorScheme.copyWith(
          primary: _accent,
          onPrimary: _white,
          surface: _white,
          onSurface: _ink,
        ),
        datePickerTheme: DatePickerThemeData(
          backgroundColor: _white,
          headerBackgroundColor: _white,
          headerForegroundColor: _ink,
          todayForegroundColor: MaterialStateColor.resolveWith(
            (states) =>
                states.contains(MaterialState.selected) ? _white : _accent,
          ),
          todayBackgroundColor: MaterialStateColor.resolveWith(
            (states) =>
                states.contains(MaterialState.selected)
                    ? _accent
                    : Colors.transparent,
          ),
          todayBorder: const BorderSide(color: _accent),
          dayForegroundColor: MaterialStateColor.resolveWith(
            (states) => states.contains(MaterialState.selected) ? _white : _ink,
          ),
          dayBackgroundColor: MaterialStateColor.resolveWith(
            (states) =>
                states.contains(MaterialState.selected)
                    ? _accent
                    : Colors.transparent,
          ),
          dayOverlayColor: MaterialStateColor.resolveWith(
            (states) => _accent.withOpacity(0.08),
          ),
          yearForegroundColor: MaterialStateColor.resolveWith(
            (states) => states.contains(MaterialState.selected) ? _white : _ink,
          ),
          yearBackgroundColor: MaterialStateColor.resolveWith(
            (states) =>
                states.contains(MaterialState.selected)
                    ? _accent
                    : Colors.transparent,
          ),
          confirmButtonStyle: TextButton.styleFrom(foregroundColor: _accent),
          cancelButtonStyle: TextButton.styleFrom(foregroundColor: _inkLight),
        ),
      ),
      child: child!,
    );
  }

  late ApiService _apiService;
  final TextEditingController _searchCtrl = TextEditingController();

  bool _isLoading = true;
  String _errorMessage = '';
  List<LowStockProduct> _products = [];
  LowStockSummary _summary = const LowStockSummary(
    totalProductsAnalyzed: 0,
    lowStockProductsCount: 0,
    mode: 'combined',
  );
  PaginationInfo _pagination = const PaginationInfo(
    currentPage: 1,
    perPage: 20,
    totalRecords: 0,
    totalPages: 1,
    hasNext: false,
  );

  // Filters
  String _mode = 'combined';
  double _threshold = 3;
  String _filterCategory = '';
  String _filterProduct = '';
  String _searchTerm = '';
  int _currentPage = 1;

  // Sort — mirrors GetLowStockAnalysis.php's sort_by / sort_order params.
  String _sortBy = 'suggested_avg_qty';
  String _sortOrder = 'desc';

  // "Keep Preorders" mode — when true, only products that currently have at
  // least one pending (not-yet-completed) preorder are kept in the list.
  bool _onlyWithPreorders = false;

  // "Awaiting Approval" mode — when true, only products that currently have
  // at least one purchase_requirement raised but not yet approved
  // (is_approved = 0) are kept in the list.
  bool _onlyAwaitingApproval = false;

  // Quick stock-level filter from tapping a summary card — 'all' | 'critical' | 'urgent' | 'warning' | 'low'.
  // Narrows the already-loaded page client-side (mirrors the 'ready' quick
  // filter in preorders_list_screen.dart, since stock_level isn't a query param).
  // 'low' matches items with no stock_level tier (qty-rule-only matches).
  String _levelFilter = 'all';

  List<LowStockProduct> get _visibleProducts {
    switch (_levelFilter) {
      case 'all':
        return _products;
      case 'low':
        return _products.where((p) => p.stockLevel == null).toList();
      default:
        return _products.where((p) => p.stockLevel == _levelFilter).toList();
    }
  }

  void _applyQuickLevelFilter(String level) {
    HapticFeedback.selectionClick();
    setState(() => _levelFilter = _levelFilter == level ? 'all' : level);
  }

  // Active-filter count shown as a badge on the filter (tune) icon —
  // mirrors preorders_list_screen.dart's _activeFilterCount.
  int get _activeFilterCount {
    var n = 0;
    if (_searchTerm.isNotEmpty) n++;
    if (_filterCategory.isNotEmpty) n++;
    if (_filterProduct.isNotEmpty) n++;
    if (_onlyWithPreorders) n++;
    if (_onlyAwaitingApproval) n++;
    if (_sortBy != 'suggested_avg_qty' || _sortOrder != 'desc') n++;
    return n;
  }

  // Filter data
  List<Map<String, dynamic>> _categoryList = [];
  List<Map<String, dynamic>> _productList = [];
  bool _filterDataLoading = false;

  // Debounced remote product search used by the Raise Purchase sheet's
  // product Autocomplete (searches get_quick_store_product_list_pagination
  // by search_term instead of only filtering the locally cached page).
  Timer? _productSearchDebounce;
  bool _productAutocompleteLoading = false;

  // Manual cluster list for the Raise Purchase sheet's Delivery Cluster
  // dropdown — sourced from get_manual_cluster, scoped to the Purchase
  // department AND the currently-selected purchase date (clusters are
  // day-specific), so it's cached per date rather than once per screen
  // lifetime like _productList/_categoryList are.
  List<Map<String, dynamic>> _manualClusterList = [];
  bool _manualClusterListLoading = false;
  String? _manualClusterListDate;

  @override
  void initState() {
    super.initState();
    _apiService = ApiService();
    _getBusinessType(); // warm the cache; product lookups reuse it
    _load();
    widget.onRefreshReady?.call(() => _load(resetPage: true));
  }

  @override
  void dispose() {
    _productSearchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  // Employee's current business type ('hyviun' | 'velon' | ''), from the
  // profile (saved at login / updated by the Hyviun-Velon toggle). Used to
  // scope the quick-store product lookups, as in the Purchase Entry screen.
  // get_low_stock_analysis scopes itself server-side from the logged-in
  // employee, so it doesn't need this. Fetched once and cached.
  Future<String>? _businessTypeFuture;

  Future<String> _getBusinessType() {
    return _businessTypeFuture ??= () async {
      try {
        final profile = await _apiService.getEmployeeProfile();
        return (profile['current_business_type'] ?? '').toString().trim();
      } catch (_) {
        return '';
      }
    }();
  }

  Future<void> _load({bool resetPage = true}) async {
    if (resetPage) _currentPage = 1;
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final vcon = <String, dynamic>{
        'mode': _mode,
        'page': _currentPage,
        'per_page': 20,
      };
      // Threshold value goes to the param the backend actually reads for
      // the selected mode (percentage_threshold vs stock_threshold).
      if (_mode == 'percentage') {
        vcon['percentage_threshold'] = _threshold;
      } else {
        vcon['stock_threshold'] = _threshold;
      }

      if (_filterCategory.isNotEmpty) {
        final cats =
            _filterCategory.split(',').where((s) => s.isNotEmpty).toList();
        vcon['category_id'] = cats.length == 1 ? cats[0] : cats;
      }
      if (_filterProduct.isNotEmpty) {
        final prods =
            _filterProduct.split(',').where((s) => s.isNotEmpty).toList();
        vcon['product_id'] = prods.length == 1 ? prods[0] : prods;
      }
      if (_searchTerm.isNotEmpty) {
        vcon['search_term'] = _searchTerm;
      }
      if (_onlyWithPreorders) {
        vcon['only_with_preorders'] = true;
      }
      if (_onlyAwaitingApproval) {
        vcon['only_awaiting_approval'] = true;
      }
      vcon['sort_by'] = _sortBy;
      vcon['sort_order'] = _sortOrder;

      final response = await _apiService.callApi(
        requestTag: 'get_low_stock_analysis',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      final content = response['content'] as Map<String, dynamic>? ?? {};
      final error = content['error'] ?? true;

      if (error) {
        setState(() {
          _errorMessage = content['message'] ?? 'Failed to load data';
          _isLoading = false;
        });
        return;
      }

      final rawData = content['data'] as List? ?? [];
      final rawSummary = content['summary'] as Map<String, dynamic>? ?? {};
      final rawPagination =
          content['pagination'] as Map<String, dynamic>? ?? {};

      setState(() {
        _products =
            resetPage
                ? rawData
                    .whereType<Map>()
                    .map(
                      (e) => LowStockProduct.fromJson(
                        Map<String, dynamic>.from(e),
                      ),
                    )
                    .toList()
                : [
                  ..._products,
                  ...rawData.whereType<Map>().map(
                    (e) =>
                        LowStockProduct.fromJson(Map<String, dynamic>.from(e)),
                  ),
                ];
        _summary = LowStockSummary.fromJson(rawSummary);
        _pagination = PaginationInfo.fromJson(rawPagination);
        _isLoading = false;
        _errorMessage = '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _loadFilterData() async {
    if (_filterDataLoading) return;
    if (mounted) setState(() => _filterDataLoading = true);

    try {
      final catRes = await _apiService.callApi(
        requestTag: 'get_product_category_list',
        vcon: {},
        requireAuth: true,
      );
      final catContent = catRes['content'] as Map<String, dynamic>? ?? {};
      final catRaw =
          catContent['product_category'] ??
          catContent['categories'] ??
          catContent['category_list'] ??
          catContent['data'] ??
          [];

      final businessType = await _getBusinessType();
      final prodRes = await _apiService.callApi(
        requestTag: 'get_quick_store_product_list_pagination',
        vcon: {
          'business_type': businessType,
          'page': 1,
          'per_page': 100, // Fetch enough products for autocomplete
          'search_term': '', // Empty for initial load, will be filtered later
          'status_filter': 'active',
          'shelf_life_filter': [],
          'stock_filter': [],
          'category_id': [],
          'sort_filter': 'default',
        },
        requireAuth: true,
      );
      final prodContent = prodRes['content'] as Map<String, dynamic>? ?? {};
      final prodRaw =
          prodContent['products'] ??
          prodContent['product_list'] ??
          prodContent['data'] ??
          [];

      if (mounted) {
        setState(() {
          _categoryList =
              (catRaw is List)
                  ? catRaw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList()
                  : [];
          _productList =
              (prodRaw is List)
                  ? prodRaw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList()
                  : [];
          _filterDataLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _filterDataLoading = false);
    }
  }

  // Loads the manual cluster list for the Raise Purchase sheet's Delivery
  // Cluster picker. Delivery clusters are day-specific, so this is scoped
  // to the given purchase date (from_date == to_date) as well as the
  // Purchase department, and caches per date — re-opening the picker for
  // a date already fetched won't re-hit the API.
  Future<void> _loadManualClusterData(String dateStr) async {
    if (_manualClusterListLoading) return;
    if (_manualClusterListDate == dateStr && _manualClusterList.isNotEmpty) {
      return;
    }
    if (mounted) setState(() => _manualClusterListLoading = true);

    try {
      final res = await _apiService.callApi(
        requestTag: 'get_manual_cluster',
        vcon: {
          'from_date': dateStr,
          'to_date': dateStr,
          'department': 'Purchase',
          'sort_order': 'recent',
          'page': 1,
          'per_page': 100,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      final rawList = content['manual_clusters_list'] as List? ?? [];
      if (mounted) {
        setState(() {
          _manualClusterList =
              rawList
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
          _manualClusterListDate = dateStr;
          _manualClusterListLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _manualClusterListLoading = false);
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // ADVANCED FILTER SHEET — CRM-style left categories + right options,
  // mirrors preorders_list_screen.dart's _showAdvancedFilter for a
  // consistent filter experience across the Procurement module.
  // ═══════════════════════════════════════════════════════════════════════
  void _showFilterSheet() {
    HapticFeedback.lightImpact();
    if (_categoryList.isEmpty && _productList.isEmpty) {
      _loadFilterData();
    }

    String tmpMode = _mode;
    double tmpThreshold = _threshold;
    Set<String> tmpCategory = Set.from(
      _filterCategory.split(',').where((s) => s.isNotEmpty),
    );
    Set<String> tmpProduct = Set.from(
      _filterProduct.split(',').where((s) => s.isNotEmpty),
    );
    bool tmpOnlyWithPreorders = _onlyWithPreorders;
    String tmpSortBy = _sortBy;
    String tmpSortOrder = _sortOrder;
    String activeCategory = 'threshold';
    String searchQuery = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              if (!_filterDataLoading &&
                  _categoryList.isEmpty &&
                  _productList.isEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadFilterData();
                  if (ctx.mounted) setModal(() {});
                });
              }

              Widget radioListTile(
                String label,
                String val,
                String current,
                ValueChanged<String> onSelect,
              ) {
                final active = current == val;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(val);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFFEFF6FF) : _white,
                      border: Border(
                        bottom: const BorderSide(color: Color(0xFFF3F4F6)),
                        left: BorderSide(
                          color: active ? _accent : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w400,
                              color: active ? _accent : _ink,
                            ),
                          ),
                        ),
                        if (active)
                          Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              color: _accent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: _white,
                              size: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget checkListTile(
                String label,
                String id,
                Set<String> selected,
                ValueChanged<Set<String>> onChanged,
              ) {
                final active = selected.contains(id);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    final next = Set<String>.from(selected);
                    if (active)
                      next.remove(id);
                    else
                      next.add(id);
                    onChanged(next);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFFEFF6FF) : _white,
                      border: Border(
                        bottom: const BorderSide(color: Color(0xFFF3F4F6)),
                        left: BorderSide(
                          color: active ? _accent : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w400,
                              color: active ? _accent : _ink,
                            ),
                          ),
                        ),
                        if (active)
                          Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              color: _accent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: _white,
                              size: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget searchBar(ValueChanged<String> onChanged) => Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: TextField(
                  onChanged: onChanged,
                  style: const TextStyle(fontSize: 13, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Search…',
                    hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: _inkLight,
                      size: 16,
                    ),
                    filled: true,
                    fillColor: _surface,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _accent, width: 1.5),
                    ),
                  ),
                ),
              );

              Widget emptyFilterState(String msg) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    msg,
                    style: const TextStyle(fontSize: 13, color: _inkLight),
                  ),
                ),
              );

              const sortOptions = <String, String>{
                'suggested_avg_qty': 'Suggested Avg Qty',
                'suggested_min_qty': 'Suggested Min Qty',
                'last_month_sales': 'Last Month Sales',
                'current_stock': 'Current Stock',
                'preorder_count_total': 'Preorders Count',
                'approved_count': 'Approved Count',
              };

              int catCount(String cat) {
                switch (cat) {
                  case 'threshold':
                    return (tmpMode != 'combined' || tmpThreshold != 3) ? 1 : 0;
                  case 'category':
                    return tmpCategory.length;
                  case 'product':
                    return tmpProduct.length;
                  case 'preorders':
                    return tmpOnlyWithPreorders ? 1 : 0;
                  case 'sort':
                    return (tmpSortBy != 'suggested_avg_qty' ||
                            tmpSortOrder != 'desc')
                        ? 1
                        : 0;
                  default:
                    return 0;
                }
              }

              Widget catButton(String cat, String label) {
                final isActive = activeCategory == cat;
                final count = catCount(cat);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setModal(() {
                      activeCategory = cat;
                      searchQuery = '';
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: isActive ? _accent : Colors.transparent,
                      border: const Border(
                        bottom: BorderSide(color: Color(0xFFF3F4F6)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  isActive ? FontWeight.w700 : FontWeight.w500,
                              color: isActive ? _white : _ink,
                            ),
                          ),
                        ),
                        if (count > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isActive ? _white : _accent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: isActive ? _accent : _white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget buildRightPanel() {
                switch (activeCategory) {
                  case 'threshold':
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      children: [
                        const Text(
                          'Threshold Type',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Stacked one-by-one (not side-by-side) so each option
                        // has room to breathe and labels never get cramped.
                        SizedBox(
                          width: double.infinity,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setModal(() {
                                tmpMode = 'combined';
                                tmpThreshold = 3;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color:
                                    tmpMode == 'combined'
                                        ? _accent
                                        : _accentSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color:
                                      tmpMode == 'combined' ? _accent : _border,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  'Combined',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color:
                                        tmpMode == 'combined'
                                            ? _white
                                            : _accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setModal(() {
                                if (tmpMode != 'percentage') tmpThreshold = 15;
                                tmpMode = 'percentage';
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color:
                                    tmpMode == 'percentage'
                                        ? _accent
                                        : _accentSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color:
                                      tmpMode == 'percentage'
                                          ? _accent
                                          : _border,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  'Percentage',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color:
                                        tmpMode == 'percentage'
                                            ? _white
                                            : _accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setModal(() {
                                if (tmpMode != 'qty') tmpThreshold = 3;
                                tmpMode = 'qty';
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: tmpMode == 'qty' ? _accent : _accentSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: tmpMode == 'qty' ? _accent : _border,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  'Fixed Qty (${tmpThreshold.toInt()} u)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: tmpMode == 'qty' ? _white : _accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          tmpMode == 'percentage'
                              ? 'Below ${tmpThreshold.toInt()}% of last month sales'
                              : tmpMode == 'qty'
                              ? 'Below ${tmpThreshold.toInt()} units in stock'
                              : 'Below ${tmpThreshold.toInt()} units in stock, OR below 15% of last month sales',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SliderTheme(
                          data: SliderTheme.of(ctx).copyWith(
                            activeTrackColor: _accent,
                            inactiveTrackColor: _border,
                            thumbColor: _accent,
                            overlayColor: _accent.withOpacity(0.15),
                          ),
                          child: Slider(
                            value:
                                tmpThreshold
                                    .clamp(
                                      1,
                                      tmpMode == 'percentage' ? 100 : 50,
                                    )
                                    .toDouble(),
                            min: 1,
                            max: tmpMode == 'percentage' ? 100 : 50,
                            divisions: tmpMode == 'percentage' ? 99 : 49,
                            label: '${tmpThreshold.toInt()}',
                            onChanged: (v) => setModal(() => tmpThreshold = v),
                          ),
                        ),
                      ],
                    );

                  case 'category':
                    final filtered =
                        _categoryList
                            .where(
                              (c) =>
                                  searchQuery.isEmpty ||
                                  (c['product_category_name'] ??
                                          c['category_name'] ??
                                          c['name'] ??
                                          '')
                                      .toString()
                                      .toLowerCase()
                                      .contains(searchQuery.toLowerCase()),
                            )
                            .toList();
                    return Column(
                      children: [
                        searchBar((v) => setModal(() => searchQuery = v)),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filtered.isEmpty
                                  ? emptyFilterState('No categories found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filtered.map((c) {
                                          final id =
                                              (c['product_category_id'] ??
                                                      c['category_id'] ??
                                                      c['id'])
                                                  ?.toString() ??
                                              '';
                                          final name =
                                              (c['product_category_name'] ??
                                                      c['category_name'] ??
                                                      c['name'])
                                                  ?.toString() ??
                                              '';
                                          return checkListTile(
                                            name,
                                            id,
                                            tmpCategory,
                                            (next) => setModal(
                                              () => tmpCategory = next,
                                            ),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  case 'product':
                    final filtered =
                        _productList
                            .where(
                              (p) =>
                                  searchQuery.isEmpty ||
                                  (p['product_name'] ?? p['name'] ?? '')
                                      .toString()
                                      .toLowerCase()
                                      .contains(searchQuery.toLowerCase()),
                            )
                            .toList();
                    return Column(
                      children: [
                        searchBar((v) => setModal(() => searchQuery = v)),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filtered.isEmpty
                                  ? emptyFilterState('No products found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filtered.map((p) {
                                          final id =
                                              (p['product_id'] ?? p['id'])
                                                  ?.toString() ??
                                              '';
                                          final name =
                                              (p['product_name'] ?? p['name'])
                                                  ?.toString() ??
                                              '';
                                          return checkListTile(
                                            name,
                                            id,
                                            tmpProduct,
                                            (next) => setModal(
                                              () => tmpProduct = next,
                                            ),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  case 'preorders':
                    return ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                          child: Text(
                            'Keep only products that currently have at least one preorder that is not yet completed (pending or approved).',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _inkLight,
                              height: 1.4,
                            ),
                          ),
                        ),
                        radioListTile(
                          'All products',
                          'all',
                          tmpOnlyWithPreorders ? 'only' : 'all',
                          (v) => setModal(
                            () => tmpOnlyWithPreorders = v == 'only',
                          ),
                        ),
                        radioListTile(
                          'Only with pending preorders',
                          'only',
                          tmpOnlyWithPreorders ? 'only' : 'all',
                          (v) => setModal(
                            () => tmpOnlyWithPreorders = v == 'only',
                          ),
                        ),
                      ],
                    );

                  case 'sort':
                    return ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                          child: Text(
                            'Sort by',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ),
                        ...sortOptions.entries.map(
                          (e) => radioListTile(
                            e.value,
                            e.key,
                            tmpSortBy,
                            (v) => setModal(() => tmpSortBy = v),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
                          child: Text(
                            'Order',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ),
                        radioListTile(
                          'Highest first',
                          'desc',
                          tmpSortOrder,
                          (v) => setModal(() => tmpSortOrder = v),
                        ),
                        radioListTile(
                          'Lowest first',
                          'asc',
                          tmpSortOrder,
                          (v) => setModal(() => tmpSortOrder = v),
                        ),
                      ],
                    );

                  default:
                    return const SizedBox.shrink();
                }
              }

              final totalActive =
                  catCount('threshold') +
                  tmpCategory.length +
                  tmpProduct.length +
                  (tmpOnlyWithPreorders ? 1 : 0) +
                  catCount('sort');

              return DraggableScrollableSheet(
                initialChildSize: 0.75,
                minChildSize: 0.5,
                maxChildSize: 0.92,
                expand: false,
                builder:
                    (_, scrollCtrl) => Container(
                      decoration: const BoxDecoration(
                        color: _white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(20),
                        ),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                            child: Row(
                              children: [
                                const Text(
                                  'Filters',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () => Navigator.pop(ctx),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    color: _inkLight,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1, color: _border),
                          Expanded(
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 128,
                                  child: ListView(
                                    children: [
                                      catButton('threshold', 'Threshold'),
                                      catButton('category', 'Category'),
                                      catButton('product', 'Product'),
                                      catButton('sort', 'Sort'),
                                      catButton('preorders', 'Preorders'),
                                    ],
                                  ),
                                ),
                                Container(width: 1, color: _border),
                                Expanded(child: buildRightPanel()),
                              ],
                            ),
                          ),
                          Container(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              12,
                              16,
                              MediaQuery.of(ctx).padding.bottom + 12,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(top: BorderSide(color: _border)),
                            ),
                            child: Row(
                              children: [
                                TextButton(
                                  onPressed: () {
                                    setModal(() {
                                      tmpMode = 'combined';
                                      tmpThreshold = 3;
                                      tmpCategory.clear();
                                      tmpProduct.clear();
                                      tmpOnlyWithPreorders = false;
                                      tmpSortBy = 'suggested_avg_qty';
                                      tmpSortOrder = 'desc';
                                    });
                                  },
                                  child: const Text(
                                    'Clear all',
                                    style: TextStyle(
                                      color: _inkLight,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _mode = tmpMode;
                                      _threshold = tmpThreshold;
                                      _filterCategory = tmpCategory.join(',');
                                      _filterProduct = tmpProduct.join(',');
                                      _onlyWithPreorders = tmpOnlyWithPreorders;
                                      _sortBy = tmpSortBy;
                                      _sortOrder = tmpSortOrder;
                                      _currentPage = 1;
                                    });
                                    Navigator.pop(ctx);
                                    _load(resetPage: true);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [_accent, _accentDeep],
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.check_rounded,
                                          color: _white,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          totalActive > 0
                                              ? 'Apply ($totalActive)'
                                              : 'Apply Filters',
                                          style: const TextStyle(
                                            color: _white,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
              );
            },
          ),
    );
  }

  Color _getUrgencyColor(LowStockProduct product) {
    if (product.stockLevel == 'critical') return _danger;
    if (product.stockLevel == 'urgent') return _warning;
    return _accent;
  }

  String _getUrgencyLabel(LowStockProduct product) {
    if (product.stockLevel == 'critical') return 'Critical';
    if (product.stockLevel == 'urgent') return 'Urgent';
    return 'Low Stock';
  }

  void _showProductDetails(LowStockProduct product) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => Container(
            decoration: const BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(24),
                topRight: Radius.circular(24),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ── Header ───────────────────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: _border)),
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(24),
                        topRight: Radius.circular(24),
                      ),
                    ),
                    child: Column(
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: _border,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.productName,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: _ink,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    product.categoryName,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: _inkLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: const Icon(
                                Icons.close_rounded,
                                color: _inkLight,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ── Content ──────────────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        // Product Info
                        _DetailRow('Product ID', product.productId),
                        _DetailRow('Category', product.categoryName),
                        _DetailRow('Unit', product.unit),
                        if (product.hasPendingPurchaseRequirement)
                          _DetailRow(
                            'Purchase Raised',
                            '${product.pendingPurchaseRequirementQty.toStringAsFixed(2)} ${product.unit}',
                            color: _warning,
                          ),
                        const Divider(height: 24, color: _border),

                        // Stock Information
                        const Text(
                          'Stock Information',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _DetailRow(
                          'Current Stock',
                          '${product.currentStock.toStringAsFixed(2)} ${product.unit}',
                        ),
                        _DetailRow(
                          'Stock Threshold',
                          '${product.stockThreshold?.toStringAsFixed(2) ?? '-'} ${product.unit}',
                        ),
                        if (product.stockDeficit != null)
                          _DetailRow(
                            'Stock Deficit',
                            '${product.stockDeficit!.toStringAsFixed(2)} ${product.unit}',
                            color: _danger,
                          ),
                        const Divider(height: 24, color: _border),

                        // Sales & Suggestions
                        const Text(
                          'Sales & Suggestions',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _DetailRow(
                          'Last Month Sales',
                          '${product.lastMonthSales.toStringAsFixed(2)} ${product.unit}',
                        ),
                        _DetailRow(
                          'Suggested Minimum',
                          '${product.suggestedMinQty.toStringAsFixed(2)} ${product.unit}',
                          color: _warning,
                        ),
                        _DetailRow(
                          'Suggested Average',
                          '${product.suggestedAvgQty.toStringAsFixed(2)} ${product.unit}',
                          color: _success,
                        ),
                        const Divider(height: 24, color: _border),

                        // Today's Activity
                        const Text(
                          'Today\'s Activity',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _DetailRow(
                          'Purchase',
                          '${product.todayPurchase.toStringAsFixed(2)} ${product.unit}',
                        ),
                        _DetailRow(
                          'Sales',
                          '${product.todaySales.toStringAsFixed(2)} ${product.unit}',
                        ),
                        _DetailRow(
                          'Wastage',
                          '${product.todayWastage.toStringAsFixed(2)} ${product.unit}',
                        ),
                        _DetailRow(
                          'Claimed Wastage',
                          '${product.todayClaimedWastage.toStringAsFixed(2)} ${product.unit}',
                        ),

                        if (product.preorderCountTotal > 0) ...[
                          const Divider(height: 24, color: _border),
                          const Text(
                            'Preorders',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _DetailRow(
                            'Pending (not yet completed)',
                            '${product.preorderCountTotal}',
                          ),
                          _DetailRow(
                            'Approved',
                            '${product.approvedCount}',
                            color: _success,
                          ),
                        ],

                        if (product.hasPendingPurchaseRequirement) ...[
                          const Divider(height: 24, color: _border),
                          const Text(
                            'Purchase Raised · Awaiting Approval',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _DetailRow(
                            'Requests Raised',
                            '${product.pendingPurchaseRequirementCount}',
                          ),
                          _DetailRow(
                            'Total Qty Raised',
                            '${product.pendingPurchaseRequirementQty.toStringAsFixed(2)} ${product.unit}',
                            color: _warning,
                          ),
                          const SizedBox(height: 8),
                          ...product.pendingPurchaseRequirements.map(
                            (r) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: _surface,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _border),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${r.requiredQty.toStringAsFixed(1)} ${product.unit} Raised',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _warning,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Raised by ${r.raisedByName.isNotEmpty ? r.raisedByName : r.raisedById} · ${r.raisedAt}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Purchase Date: ${r.purchaseDate}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: _inkLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Content + a bottom-right "+" FAB that opens Raise Purchase with no
    // product pre-selected (user picks category/product inside the sheet).
    // Built as a Stack so the FAB shows up whether this screen is embedded
    // inside another Scaffold's tab or hosted standalone.
    final content = Stack(
      children: [
        Positioned.fill(child: _buildContentBody()),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton(
            onPressed: () => _showRaisePurchaseSheet(context),
            backgroundColor: _accent,
            tooltip: 'Raise Purchase',
            child: const Icon(Icons.add_rounded, color: _white),
          ),
        ),
      ],
    );

    if (widget.embedded) {
      // Hosted inside PreOrdersListScreen's "Requirement Analysis" tab —
      // the parent screen already supplies the Scaffold/AppBar/background.
      return content;
    }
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
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_accent, _accentDeep],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.insights_rounded,
                size: 18,
                color: _white,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Requirement Analysis',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                  letterSpacing: -0.3,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'Purchase requirements',
              icon: const Icon(
                Icons.info_outline_rounded,
                color: _accent,
                size: 22,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const PurchaseRequirementTrackingScreen(),
                  ),
                );
              },
            ),
          ],
        ),
        centerTitle: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: GestureDetector(
                onTap: () => _load(resetPage: true),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.refresh_rounded,
                    color: _accent,
                    size: 18,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: content,
    );
  }

  Widget _buildContentBody() {
    return _isLoading && _products.isEmpty
        ? _buildShimmer()
        : _errorMessage.isNotEmpty
        ? _buildError()
        : Column(
          children: [
            // ── Search + compact stat strip (was: 3 stacked blocks) ────
            Container(
              color: _white,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Column(
                children: [
                  // Search & Filter
                  // (Threshold type — Percentage / Fixed Qty / Combined — now
                  // lives inside the filter sheet; see _showFilterSheet.)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (val) => _searchTerm = val,
                          onSubmitted: (_) => _load(resetPage: true),
                          decoration: InputDecoration(
                            hintText: 'Search by product, category, ID...',
                            hintStyle: const TextStyle(
                              fontSize: 13,
                              color: _inkLight,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              color: _inkLight,
                              size: 18,
                            ),
                            suffixIcon:
                                _searchTerm.isNotEmpty
                                    ? IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: _inkLight,
                                      ),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() => _searchTerm = '');
                                        _load(resetPage: true);
                                      },
                                    )
                                    : null,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: _border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: _border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: _accent),
                            ),
                            filled: true,
                            fillColor: _white,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                            ),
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
                            color: _activeFilterCount > 0 ? _accent : _white,
                            border: Border.all(
                              color: _activeFilterCount > 0 ? _accent : _border,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Icon(
                                Icons.tune_rounded,
                                color:
                                    _activeFilterCount > 0 ? _white : _inkLight,
                                size: 18,
                              ),
                              if (_activeFilterCount > 0)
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
                  const SizedBox(height: 8),
                  // Summary card: Critical / Urgent / Warning / Low — each shown
                  // as "count/total" against the full low-stock list so the
                  // overall size is still visible without a separate Total tile.
                  Row(
                    children: [
                      Expanded(
                        child: _statChip(
                          'Critical',
                          _summary.critical,
                          _summary.lowStockProductsCount,
                          'critical',
                          Icons.warning_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _statChip(
                          'Urgent',
                          _summary.urgent,
                          _summary.lowStockProductsCount,
                          'urgent',
                          Icons.error_outline_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _statChip(
                          'Warning',
                          _summary.warning,
                          _summary.lowStockProductsCount,
                          'warning',
                          Icons.notification_important_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _statChip(
                          'Low',
                          _summary.lowStock,
                          _summary.lowStockProductsCount,
                          'low',
                          Icons.trending_down_rounded,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Below the summary card: two horizontal cards — Preorders
                  // (highlighted, tap to quick-filter) and Awaiting Approval.
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _preordersChip()),
                        const SizedBox(width: 8),
                        Expanded(child: _purchaseRaisedChip()),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── Product List ────────────────────────────────────────
            Expanded(
              child:
                  _visibleProducts.isEmpty
                      ? _buildEmpty()
                      : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                        itemCount:
                            _visibleProducts.length +
                            (_pagination.hasNext ? 1 : 0),
                        itemBuilder: (ctx, i) {
                          if (i == _visibleProducts.length) {
                            return _buildLoadMore();
                          }
                          final product = _visibleProducts[i];
                          return _LowStockCard(
                            product: product,
                            urgencyColor: _getUrgencyColor(product),
                            urgencyLabel: _getUrgencyLabel(product),
                            onRaise:
                                () => _showRaisePurchaseSheet(
                                  context,
                                  product: product,
                                ),
                            onInfoTap: () => _showProductDetails(product),
                            onPreordersTap:
                                () => _openProductPreorders(product),
                          );
                        },
                      ),
            ),
          ],
        );
  }

  // ── Stat chip: compact, fixed-width, gradient, tap-to-filter.
  //    Shows "count/total" (e.g. "2/31") instead of a bare count so the
  //    overall list size stays visible on every tile.
  Widget _statChip(
    String label,
    int count,
    int total,
    String? levelKey,
    IconData icon,
  ) {
    final active = levelKey != null && _levelFilter == levelKey;
    return GestureDetector(
      onTap: levelKey == null ? null : () => _applyQuickLevelFilter(levelKey),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: active ? [_accentDeep, _accent] : [_accent, _accentDeep],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(10),
          border: active ? Border.all(color: _white, width: 1.5) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: _white),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$count/$total',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _white,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: _white,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ── "With Preorders" card — highlighted, tap to quick-toggle Keep
  //    Preorders mode. Sits below the summary card as a horizontal card.
  Widget _preordersChip() {
    final active = _onlyWithPreorders;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _onlyWithPreorders = !_onlyWithPreorders;
          _currentPage = 1;
        });
        _load(resetPage: true);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_preorder, _preorderDeep],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
          border: active ? Border.all(color: _white, width: 1.5) : null,
        ),
        child: Row(
          children: [
            const Icon(Icons.event_note_rounded, size: 18, color: _white),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_summary.withPreordersCount}/${_summary.lowStockProductsCount}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'With Preorders',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: _white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── "Awaiting Approval" card — tap to toggle only_awaiting_approval:
  //    restricts the list to products with a purchase requirement already
  //    raised but not yet approved. Mirrors the Preorders chip's behaviour.
  Widget _purchaseRaisedChip() {
    final active = _onlyAwaitingApproval;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _onlyAwaitingApproval = !_onlyAwaitingApproval;
          _currentPage = 1;
        });
        _load(resetPage: true);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: active ? null : _surface,
          gradient:
              active
                  ? const LinearGradient(
                    colors: [_warning, Color(0xFFD97706)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                  : null,
          borderRadius: BorderRadius.circular(12),
          border:
              active
                  ? Border.all(color: _white, width: 1.5)
                  : Border.all(color: _border),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color:
                    active
                        ? _white.withOpacity(0.18)
                        : _warning.withOpacity(0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.receipt_long_rounded,
                size: 17,
                color: active ? _white : _warning,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_summary.purchaseRaisedPendingCount}/${_summary.lowStockProductsCount}',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: active ? _white : _ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Awaiting Approval',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: active ? _white : _inkLight,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadMore() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: GestureDetector(
        onTap: () {
          setState(() => _currentPage++);
          _load(resetPage: false);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _accent.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.expand_more_rounded, color: _accent, size: 18),
              const SizedBox(width: 6),
              Text(
                'Load more (${_pagination.totalRecords - _products.length} remaining)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder:
          (_, __) => Container(
            height: 120,
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
          ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: _danger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Could not load analysis',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: () => _load(resetPage: true),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: _white, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: _white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _accentSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              size: 36,
              color: _accent,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No low stock products',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'All products are within healthy stock levels.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: _inkLight),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // RAISE PURCHASE — create_purchase_requirement
  // Mirrors the payload/response shape used by RequirementAnalysis.php's
  // web "Raise Purchase" modal:
  //   request: create_purchase_requirement
  //   vcon: { product_category_id, product_category_name, qs_product_id,
  //           qs_product_name, required_qty, purchase_date, notes }
  //   response.content.data: { pur_req_id, purchase_requirement: {...} }
  // If `product` is passed (raised from a product card), category/product
  // are locked. If omitted (raised from the + FAB), the user picks both.
  // ═══════════════════════════════════════════════════════════════════════
  void _toast(BuildContext ctx, String msg, {bool isError = true}) {
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? _danger : _success,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ── Preorders chip tap → product-wise view ────────────────────────────────
  // Calls the SAME get_preorder endpoint the PreOrders tab uses, but scoped to
  // this one product_id. get_preorder.php still groups its response by
  // customer, so we reuse PreOrderCustomerGroup.fromJson for parsing and wrap
  // the result in a PreOrderProductGroup for the product-wise detail screen.
  Future<void> _openProductPreorders(LowStockProduct product) async {
    HapticFeedback.selectionClick();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final res = await _apiService.callApi(
        requestTag: 'get_preorder',
        vcon: {'product_id': product.productId, 'page': 1, 'per_page': 200},
        requireAuth: true,
      );

      if (!mounted) return;
      Navigator.pop(context); // close loading dialog

      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        _toast(
          context,
          content['message']?.toString() ?? 'Failed to load preorders',
        );
        return;
      }

      final rawUsers = content['users'] as List? ?? [];
      final customers =
          rawUsers
              .whereType<Map>()
              .map(
                (e) => PreOrderCustomerGroup.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList();

      final productGroup = PreOrderProductGroup.fromUserGroups(
        productId: product.productId,
        productName: product.productName,
        productCategoryName: product.categoryName,
        customers: customers,
      );

      if (productGroup.allItems.isEmpty) {
        _toast(context, 'No preorders found for this product');
        return;
      }

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder:
              (_) => PreOrderCustomerDetailScreen(
                productGroup: productGroup,
                employee: widget.employee,
              ),
        ),
      ).then((_) => _load());
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      _toast(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  // Bolds/colors the portion of an option's label matching what was typed —
  // mirrors PurchaseEntryScreen.dart's _highlightedLabel.
  Widget _highlightMatch(String text, String query) {
    const style = TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      color: _ink,
    );
    if (query.isEmpty) {
      return Text(
        text,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    final start = text.toLowerCase().indexOf(query.toLowerCase());
    if (start < 0) {
      return Text(
        text,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    final end = start + query.length;
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: style,
        children: [
          TextSpan(text: text.substring(0, start)),
          TextSpan(
            text: text.substring(start, end),
            style: const TextStyle(fontWeight: FontWeight.w800, color: _accent),
          ),
          TextSpan(text: text.substring(end)),
        ],
      ),
    );
  }

  // Shared blue/white autocomplete dropdown overlay — same "type to search,
  // tap to pick" look used by every searchable field in this app (mirrors
  // PurchaseEntryScreen.dart's _dropdownOptionsView), including a plain
  // "No matches found" row instead of a full empty-state illustration.
  Widget _autocompleteOptionsView({
    required double width,
    required List<Map<String, dynamic>> options,
    required String Function(Map<String, dynamic>) labelOf,
    required String Function(Map<String, dynamic>) subtitleOf,
    required IconData icon,
    required String query,
    required void Function(Map<String, dynamic>) onSelected,
    bool isLoading = false,
  }) {
    return Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 6,
        shadowColor: _accent.withOpacity(0.18),
        borderRadius: BorderRadius.circular(12),
        color: _white,
        child: Container(
          width: width,
          constraints: const BoxConstraints(maxHeight: 260),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _accentSoft, width: 1.2),
          ),
          child:
              isLoading
                  ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _accent,
                          ),
                        ),
                        SizedBox(width: 10),
                        Text(
                          'Searching…',
                          style: TextStyle(color: _inkLight, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                  : options.isEmpty
                  ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.search_off_rounded,
                          size: 16,
                          color: _inkLight,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'No matches found',
                          style: TextStyle(color: _inkLight, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                  : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder:
                        (_, __) => const Divider(height: 1, color: _border),
                    itemBuilder: (ctx, i) {
                      final option = options[i];
                      final subtitle = subtitleOf(option);
                      return InkWell(
                        onTap: () => onSelected(option),
                        hoverColor: _accentSoft,
                        splashColor: _accentSoft,
                        highlightColor: _accentSoft,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: _accentSoft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(icon, size: 14, color: _accent),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _highlightMatch(labelOf(option), query),
                                    if (subtitle.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        subtitle,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: _inkLight,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
        ),
      ),
    );
  }

  Future<void> _showRaisePurchaseSheet(
    BuildContext context, {
    LowStockProduct? product,
  }) async {
    HapticFeedback.lightImpact();
    if (_categoryList.isEmpty && _productList.isEmpty) {
      _loadFilterData();
    }

    String categoryId = product?.categoryId ?? '';
    String categoryName = product?.categoryName ?? '';
    String productId = product?.productId ?? '';
    String productName = product?.productName ?? '';
    String productQuery = '';
    final qtyCtrl = TextEditingController(
      text:
          product != null && product.suggestedAvgQty > 0
              ? product.suggestedAvgQty.toStringAsFixed(1)
              : '',
    );
    final notesCtrl = TextEditingController();

    // Delivery Cluster — optional, picked from the get_manual_cluster
    // dropdown. deliveryClusterId (the cluster's manual_cluster_id, e.g.
    // "MCL_00024") is what's sent to the API; deliveryClusterName/
    // deliveryClusterEmployeeName are display-only, shown together as
    // "Cluster Name (Employee Name)".
    String deliveryClusterId = '';
    String deliveryClusterName = '';
    String deliveryClusterEmployeeName = '';

    // Purchase date defaults to tomorrow (matches the future-date-only
    // validation) so the user doesn't have to pick it for the common case.
    final _tomorrow = DateTime.now().add(const Duration(days: 1));
    DateTime purchaseDate = DateTime(
      _tomorrow.year,
      _tomorrow.month,
      _tomorrow.day,
    );

    String fmtDate(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    // Delivery clusters are day-specific, so kick off the fetch for the
    // default purchase date now; it'll usually have landed by the time the
    // user opens the cluster picker.
    _loadManualClusterData(fmtDate(purchaseDate));

    // Display-only — the Purchase Date picker field shows "DD-MM-YYYY"
    // (e.g. "31-07-2026"). fmtDate above (ISO "YYYY-MM-DD") still goes to
    // the API and stays unchanged.
    String fmtDateDMY(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year.toString().padLeft(4, '0')}';

    const _monthNames = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    String fmtDateLong(DateTime d) =>
        '${d.day} ${_monthNames[d.month - 1]} ${d.year}';

    // Already-raised requests for this product (raised but not yet
    // approved) — shown as the actual raised quantity, one compact
    // "qty · name (id)" line per request.
    final pending =
        product?.pendingPurchaseRequirements ??
        const <PendingPurchaseRequirement>[];
    final pendingTotalQty =
        product?.pendingPurchaseRequirementQty ??
        pending.fold<double>(0, (s, r) => s + r.requiredQty);

    // Already-APPROVED requests for this product for tomorrow's purchase
    // date only (is_approved = 1, purchase_date = tomorrow).
    final approved =
        product?.approvedPurchaseRequirements ??
        const <ApprovedPurchaseRequirement>[];
    final approvedTotalQty =
        product?.approvedPurchaseRequirementQty ??
        approved.fold<double>(0, (s, r) => s + r.requiredQty);

    Widget _raiseBreakdownRow(
      String label,
      double value,
      String unit, {
      bool emphasize = false,
    }) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: emphasize ? 12.5 : 11.5,
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
              color: emphasize ? _ink : _inkLight,
            ),
          ),
          Text(
            '${value.toStringAsFixed(1)} $unit',
            style: TextStyle(
              fontSize: emphasize ? 12.5 : 11.5,
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w700,
              color: emphasize ? Color(0xFFB45309) : _ink,
            ),
          ),
        ],
      );
    }

    // One detail card per already-raised/approved purchase_requirement row —
    // qty, who raised it, and purchase date (long format).
    Widget _raiseDetailCard({
      required double qty,
      required String unit,
      required String raisedByName,
      required String raisedById,
      required String purchaseDate,
      required Color accentColor,
    }) {
      final name = raisedByName.isNotEmpty ? raisedByName : 'Unknown';
      final id = raisedById.isNotEmpty ? raisedById : '—';
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${qty.toStringAsFixed(1)} $unit',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                ),
                Flexible(
                  child: Text(
                    '$name ($id)',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: _inkLight,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Purchase Date: ${_fmtDateStrLong(purchaseDate)}',
              style: const TextStyle(
                fontSize: 10.5,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    Widget alreadyRaisedCard([double? currentQty]) {
      if (pending.isEmpty) return const SizedBox.shrink();
      final unit = product?.unit ?? '';
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF59E0B).withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.history_rounded,
                  size: 14,
                  color: Color(0xFFF59E0B),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Already Raised: ${pendingTotalQty.toStringAsFixed(1)} $unit',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
              ],
            ),
            ...pending.map(
              (r) => _raiseDetailCard(
                qty: r.requiredQty,
                unit: unit,
                raisedByName: r.raisedByName,
                raisedById: r.raisedById,
                purchaseDate: r.purchaseDate,
                accentColor: const Color(0xFFB45309),
              ),
            ),
            if (currentQty != null) ...[
              const SizedBox(height: 10),
              Container(
                height: 1,
                color: const Color(0xFFF59E0B).withOpacity(0.2),
              ),
              const SizedBox(height: 10),
              _raiseBreakdownRow('Already Raised', pendingTotalQty, unit),
              const SizedBox(height: 4),
              _raiseBreakdownRow('Current Qty Raised', currentQty, unit),
              const SizedBox(height: 6),
              Container(
                height: 1,
                color: const Color(0xFFF59E0B).withOpacity(0.2),
              ),
              const SizedBox(height: 6),
              _raiseBreakdownRow(
                'Total Purchase Raised',
                pendingTotalQty + currentQty,
                unit,
                emphasize: true,
              ),
            ],
          ],
        ),
      );
    }

    Widget alreadyApprovedCard() {
      if (approved.isEmpty) return const SizedBox.shrink();
      final unit = product?.unit ?? '';
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _success.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _success.withOpacity(0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 14,
                  color: _success,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Already Approved (${fmtDateLong(_tomorrow)}): ${approvedTotalQty.toStringAsFixed(1)} $unit',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _success,
                    ),
                  ),
                ),
              ],
            ),
            ...approved.map(
              (r) => _raiseDetailCard(
                qty: r.requiredQty,
                unit: unit,
                raisedByName: r.raisedByName,
                raisedById: r.raisedById,
                purchaseDate: r.purchaseDate,
                accentColor: _success,
              ),
            ),
          ],
        ),
      );
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              Future<void> pickDate() async {
                final now = DateTime.now();
                final tomorrow = DateTime(now.year, now.month, now.day + 1);
                final picked = await showDatePicker(
                  context: ctx,
                  initialDate: purchaseDate,
                  firstDate: tomorrow,
                  lastDate: tomorrow.add(const Duration(days: 365)),
                  builder: (dctx, child) => _datePickerThemeWrap(dctx, child),
                );
                if (picked != null) {
                  setModal(() {
                    purchaseDate = picked;
                    // The previously-picked cluster belonged to the old
                    // date — clear it so the user re-picks one that's
                    // actually valid for the new delivery date.
                    deliveryClusterId = '';
                    deliveryClusterName = '';
                    deliveryClusterEmployeeName = '';
                  });
                  _loadManualClusterData(fmtDate(picked));
                }
              }

              // Bottom sheet picker for Delivery Cluster — search + radio
              // list, sourced from get_manual_cluster for the currently
              // selected purchase date. Each row shows
              // "Cluster Name (Employee Name)".
              void showManualClusterPicker() {
                String clusterQuery = '';
                final clusterDateStr = fmtDate(purchaseDate);
                _loadManualClusterData(clusterDateStr);
                showModalBottomSheet(
                  context: ctx,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder:
                      (_) => StatefulBuilder(
                        builder: (sctx, setClusterModal) {
                          if (_manualClusterListLoading &&
                              _manualClusterListDate != clusterDateStr) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (sctx.mounted) setClusterModal(() {});
                            });
                          }
                          final filtered =
                              _manualClusterListDate == clusterDateStr
                                  ? _manualClusterList.where((c) {
                                    if (clusterQuery.isEmpty) return true;
                                    final q = clusterQuery.toLowerCase();
                                    final name =
                                        (c['manual_cluster_name'] ?? '')
                                            .toString()
                                            .toLowerCase();
                                    final emp =
                                        (c['employee_name'] ?? '')
                                            .toString()
                                            .toLowerCase();
                                    return name.contains(q) || emp.contains(q);
                                  }).toList()
                                  : <Map<String, dynamic>>[];

                          return Container(
                            constraints: BoxConstraints(
                              maxHeight: MediaQuery.of(sctx).size.height * 0.7,
                            ),
                            decoration: const BoxDecoration(
                              color: _white,
                              borderRadius: BorderRadius.only(
                                topLeft: Radius.circular(20),
                                topRight: Radius.circular(20),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    12,
                                    16,
                                    12,
                                  ),
                                  decoration: const BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(color: _border),
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Center(
                                        child: Container(
                                          width: 40,
                                          height: 4,
                                          decoration: BoxDecoration(
                                            color: _border,
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          const Expanded(
                                            child: Text(
                                              'Delivery Cluster',
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                                color: _ink,
                                              ),
                                            ),
                                          ),
                                          GestureDetector(
                                            onTap: () => Navigator.pop(sctx),
                                            child: const Icon(
                                              Icons.close_rounded,
                                              color: _inkLight,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'For ${fmtDateDMY(purchaseDate)}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: _inkLight,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      TextField(
                                        autofocus: false,
                                        onChanged:
                                            (v) => setClusterModal(
                                              () => clusterQuery = v,
                                            ),
                                        style: const TextStyle(fontSize: 13),
                                        decoration: InputDecoration(
                                          hintText:
                                              'Search cluster or employee name',
                                          hintStyle: const TextStyle(
                                            fontSize: 12.5,
                                            color: _inkLight,
                                          ),
                                          prefixIcon: const Icon(
                                            Icons.search_rounded,
                                            size: 18,
                                            color: _inkLight,
                                          ),
                                          isDense: true,
                                          filled: true,
                                          fillColor: _surface,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 10,
                                              ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            borderSide: BorderSide.none,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Flexible(
                                  child:
                                      _manualClusterListLoading &&
                                              _manualClusterListDate !=
                                                  clusterDateStr
                                          ? const Padding(
                                            padding: EdgeInsets.symmetric(
                                              vertical: 24,
                                            ),
                                            child: Center(
                                              child: CircularProgressIndicator(
                                                color: _accent,
                                                strokeWidth: 2,
                                              ),
                                            ),
                                          )
                                          : filtered.isEmpty
                                          ? const Padding(
                                            padding: EdgeInsets.symmetric(
                                              vertical: 24,
                                            ),
                                            child: Center(
                                              child: Text(
                                                'No clusters found for this date',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: _inkLight,
                                                ),
                                              ),
                                            ),
                                          )
                                          : ListView.builder(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 6,
                                            ),
                                            shrinkWrap: true,
                                            itemCount: filtered.length,
                                            itemBuilder: (ctx2, i) {
                                              final c = filtered[i];
                                              final id =
                                                  (c['manual_cluster_id']
                                                              ?.toString() ??
                                                          '')
                                                      .trim();
                                              if (id.isEmpty)
                                                return const SizedBox.shrink();
                                              final name =
                                                  c['manual_cluster_name']
                                                      ?.toString() ??
                                                  'Cluster $id';
                                              final emp =
                                                  c['employee_name']
                                                      ?.toString() ??
                                                  '';
                                              final isSelected =
                                                  deliveryClusterId == id;
                                              return ListTile(
                                                dense: true,
                                                title: Text(
                                                  emp.isNotEmpty
                                                      ? '$name ($emp)'
                                                      : name,
                                                  style: const TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: _ink,
                                                  ),
                                                ),
                                                trailing:
                                                    isSelected
                                                        ? const Icon(
                                                          Icons
                                                              .check_circle_rounded,
                                                          color: _accent,
                                                          size: 20,
                                                        )
                                                        : null,
                                                onTap: () {
                                                  setModal(() {
                                                    deliveryClusterId = id;
                                                    deliveryClusterName = name;
                                                    deliveryClusterEmployeeName =
                                                        emp;
                                                  });
                                                  Navigator.pop(sctx);
                                                },
                                              );
                                            },
                                          ),
                                ),
                                SizedBox(
                                  height:
                                      MediaQuery.of(sctx).padding.bottom + 8,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                );
              }

              // Opens a confirmation dialog: recap of what's about to be raised
              // (plus the already-raised info), a 10s delay before OK/Raise is
              // enabled, performs the actual API call, and surfaces any error
              // inline in the dialog itself rather than closing it.
              Future<void> confirmAndRaise() async {
                if (productId.isEmpty) {
                  _toast(ctx, 'Please select a product');
                  return;
                }
                if (categoryId.isEmpty) {
                  _toast(ctx, 'Selected product has no category on file');
                  return;
                }
                final qty = double.tryParse(qtyCtrl.text.trim());
                if (qty == null || qty <= 0) {
                  _toast(ctx, 'Please enter a valid quantity');
                  return;
                }

                final bool hasAlreadyRaised = pending.isNotEmpty;
                int dCountdown = hasAlreadyRaised ? 10 : 0;
                Timer? dTimer;
                bool dSubmitting = false;
                String? dError;

                await showDialog(
                  context: ctx,
                  barrierDismissible: false,
                  builder:
                      (dctx) => StatefulBuilder(
                        builder: (dctx2, setDialog) {
                          if (hasAlreadyRaised) {
                            dTimer ??= Timer.periodic(
                              const Duration(seconds: 1),
                              (t) {
                                if (dCountdown <= 0) {
                                  t.cancel();
                                  return;
                                }
                                dCountdown--;
                                if (dctx2.mounted) setDialog(() {});
                                if (dCountdown <= 0) t.cancel();
                              },
                            );
                          }
                          final canOk = dCountdown <= 0 && !dSubmitting;

                          Future<void> doRaise() async {
                            setDialog(() {
                              dSubmitting = true;
                              dError = null;
                            });
                            try {
                              final res = await _apiService.callApi(
                                requestTag: 'create_purchase_requirement',
                                vcon: {
                                  'product_category_id': categoryId,
                                  'product_category_name': categoryName,
                                  'qs_product_id': productId,
                                  'qs_product_name': productName,
                                  'required_qty': qty,
                                  'purchase_date': fmtDate(purchaseDate),
                                  'notes': notesCtrl.text.trim(),
                                  if (deliveryClusterId.isNotEmpty)
                                    'delivery_cluster_id': deliveryClusterId,
                                },
                                requireAuth: true,
                              );

                              final content =
                                  res['content'] as Map<String, dynamic>? ?? {};
                              if (content['error'] == true) {
                                throw Exception(
                                  content['message']?.toString() ??
                                      'Failed to raise purchase',
                                );
                              }

                              dTimer?.cancel();
                              if (dctx2.mounted) Navigator.pop(dctx2);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Purchase requirement raised for $productName',
                                    ),
                                    backgroundColor: _success,
                                  ),
                                );
                                _load(resetPage: true);
                              }
                            } catch (e) {
                              setDialog(() {
                                dSubmitting = false;
                                dError = e.toString().replaceFirst(
                                  'Exception: ',
                                  '',
                                );
                              });
                            }
                          }

                          return Dialog(
                            backgroundColor: Colors.transparent,
                            insetPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: _white,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.add_shopping_cart_rounded,
                                        color: _accent,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      const Expanded(
                                        child: Text(
                                          'Confirm Purchase Raise',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: _ink,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: _surface,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          productName,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: _ink,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '$categoryName · ${qty.toStringAsFixed(1)} ${product?.unit ?? ''} · ${fmtDate(purchaseDate)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: _inkLight,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (deliveryClusterName.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            'Cluster: $deliveryClusterName${deliveryClusterEmployeeName.isNotEmpty ? ' ($deliveryClusterEmployeeName)' : ''}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: _inkLight,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (hasAlreadyRaised) ...[
                                    const SizedBox(height: 10),
                                    alreadyRaisedCard(qty),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'A purchase has already been raised for this product. Are you sure you want to raise another one?',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: _ink,
                                      ),
                                    ),
                                  ],
                                  if (approved.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    alreadyApprovedCard(),
                                  ],
                                  if (dError != null) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: _danger.withOpacity(0.08),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: _danger.withOpacity(0.25),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.error_outline_rounded,
                                            size: 15,
                                            color: _danger,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              dError!,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: _danger,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: GestureDetector(
                                          onTap:
                                              dSubmitting
                                                  ? null
                                                  : () {
                                                    dTimer?.cancel();
                                                    Navigator.pop(dctx2);
                                                  },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 12,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _surface,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            alignment: Alignment.center,
                                            child: const Text(
                                              'Cancel',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: _inkLight,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: GestureDetector(
                                          onTap: canOk ? doRaise : null,
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 150,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 12,
                                            ),
                                            decoration: BoxDecoration(
                                              gradient:
                                                  canOk
                                                      ? const LinearGradient(
                                                        colors: [
                                                          _accent,
                                                          _accentDeep,
                                                        ],
                                                      )
                                                      : null,
                                              color: canOk ? null : _border,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            alignment: Alignment.center,
                                            child:
                                                dSubmitting
                                                    ? const SizedBox(
                                                      width: 16,
                                                      height: 16,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: _white,
                                                          ),
                                                    )
                                                    : Text(
                                                      canOk
                                                          ? 'OK, Raise'
                                                          : (hasAlreadyRaised
                                                              ? 'Raise in ${dCountdown}s'
                                                              : 'OK, Raise'),
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color:
                                                            canOk
                                                                ? _white
                                                                : _inkLight,
                                                      ),
                                                    ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                );
                dTimer?.cancel();
              }

              return DraggableScrollableSheet(
                initialChildSize: 0.72,
                minChildSize: 0.5,
                maxChildSize: 0.95,
                expand: false,
                builder:
                    (_, scrollCtrl) => Container(
                      decoration: const BoxDecoration(
                        color: _white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(20),
                        ),
                      ),
                      child: Column(
                        children: [
                          // ── Header ──────────────────────────────────────────
                          Container(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: _border),
                              ),
                            ),
                            child: Column(
                              children: [
                                Center(
                                  child: Container(
                                    width: 40,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: _border,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.add_shopping_cart_rounded,
                                      color: _accent,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text(
                                        'Raise Purchase',
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: _ink,
                                        ),
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () => Navigator.pop(ctx),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        color: _inkLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          // ── Form ────────────────────────────────────────────
                          Expanded(
                            child: ListView(
                              controller: scrollCtrl,
                              padding: const EdgeInsets.all(16),
                              children: [
                                // Category & Product.
                                // If a product was pre-picked (raised from a product
                                // card) both are locked and just displayed. If not
                                // (raised from the + FAB), there's a single
                                // searchable Product field with type-ahead — no
                                // separate category step; picking a product derives
                                // its category automatically for the backend.
                                if (product != null) ...[
                                  Row(
                                    children: [
                                      const SizedBox(
                                        width: 72,
                                        child: Text(
                                          'Category:',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: _inkLight,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          categoryName.isNotEmpty
                                              ? categoryName
                                              : '—',
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: _ink,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      const SizedBox(
                                        width: 72,
                                        child: Text(
                                          'Product:',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: _inkLight,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          productName.isNotEmpty
                                              ? productName
                                              : '—',
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: _ink,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                ] else ...[
                                  const Text(
                                    'Product',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _ink,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  LayoutBuilder(
                                    builder: (lctx, constraints) {
                                      String plabel(Map<String, dynamic> p) =>
                                          (p['product_name'] ?? p['name'] ?? '')
                                              .toString();
                                      String pcategory(
                                        Map<String, dynamic> p,
                                      ) =>
                                          (p['product_category_name'] ??
                                                  p['category_name'] ??
                                                  '')
                                              .toString();

                                      return Autocomplete<Map<String, dynamic>>(
                                        displayStringForOption: plabel,
                                        optionsBuilder: (v) async {
                                          productQuery = v.text;
                                          final text = v.text.trim();

                                          // Below the minimum length, just
                                          // show the cached/default list
                                          // (no server round-trip needed).
                                          if (text.length < 2) {
                                            _productSearchDebounce?.cancel();
                                            if (_productAutocompleteLoading) {
                                              setModal(
                                                () =>
                                                    _productAutocompleteLoading =
                                                        false,
                                              );
                                            }
                                            return text.isEmpty
                                                ? _productList
                                                : _productList.where((p) {
                                                  final q = text.toLowerCase();
                                                  final name =
                                                      plabel(p).toLowerCase();
                                                  final id =
                                                      (p['product_id'] ??
                                                              p['id'] ??
                                                              '')
                                                          .toString()
                                                          .toLowerCase();
                                                  return name.contains(q) ||
                                                      id.contains(q);
                                                });
                                          }

                                          // Debounce: wait for the user to
                                          // pause typing before hitting the
                                          // API, and drop stale responses
                                          // from a query that's since
                                          // changed.
                                          _productSearchDebounce?.cancel();
                                          setModal(
                                            () =>
                                                _productAutocompleteLoading =
                                                    true,
                                          );

                                          final completer =
                                              Completer<
                                                Iterable<Map<String, dynamic>>
                                              >();
                                          _productSearchDebounce = Timer(
                                            const Duration(milliseconds: 300),
                                            () async {
                                              try {
                                                final businessType =
                                                    await _getBusinessType();
                                                final result = await _apiService
                                                    .callApi(
                                                      requestTag:
                                                          'get_quick_store_product_list_pagination',
                                                      vcon: {
                                                        'business_type':
                                                            businessType,
                                                        'page': 1,
                                                        'per_page': 50,
                                                        'search_term': text,
                                                        'status_filter':
                                                            'active',
                                                        'shelf_life_filter': [],
                                                        'stock_filter': [],
                                                        'category_id': [],
                                                        'sort_filter':
                                                            'default',
                                                      },
                                                      requireAuth: true,
                                                    );
                                                final content =
                                                    result['content']
                                                        as Map<
                                                          String,
                                                          dynamic
                                                        >? ??
                                                    {};
                                                final raw =
                                                    content['products'] ??
                                                    content['product_list'] ??
                                                    content['data'] ??
                                                    [];
                                                final results =
                                                    (raw is List)
                                                        ? raw
                                                            .whereType<Map>()
                                                            .map(
                                                              (e) => Map<
                                                                String,
                                                                dynamic
                                                              >.from(e),
                                                            )
                                                            .toList()
                                                        : <
                                                          Map<String, dynamic>
                                                        >[];
                                                if (!completer.isCompleted) {
                                                  completer.complete(results);
                                                }
                                              } catch (_) {
                                                if (!completer.isCompleted) {
                                                  completer.complete(
                                                    const <
                                                      Map<String, dynamic>
                                                    >[],
                                                  );
                                                }
                                              } finally {
                                                if (mounted) {
                                                  setModal(
                                                    () =>
                                                        _productAutocompleteLoading =
                                                            false,
                                                  );
                                                }
                                              }
                                            },
                                          );

                                          return completer.future;
                                        },
                                        onSelected: (p) {
                                          HapticFeedback.selectionClick();
                                          setModal(() {
                                            productId =
                                                (p['product_id'] ??
                                                        p['id'] ??
                                                        '')
                                                    .toString();
                                            productName = plabel(p);
                                            categoryId =
                                                (p['product_category_id'] ??
                                                        p['category_id'] ??
                                                        '')
                                                    .toString();
                                            categoryName = pcategory(p);
                                            // Fall back to the category list if the
                                            // product entry itself didn't carry a name.
                                            if (categoryName.isEmpty &&
                                                categoryId.isNotEmpty) {
                                              final match = _categoryList.firstWhere(
                                                (c) =>
                                                    (c['product_category_id'] ??
                                                            c['category_id'] ??
                                                            c['id'])
                                                        ?.toString() ==
                                                    categoryId,
                                                orElse:
                                                    () =>
                                                        const <
                                                          String,
                                                          dynamic
                                                        >{},
                                              );
                                              categoryName =
                                                  (match['product_category_name'] ??
                                                          match['category_name'] ??
                                                          match['name'] ??
                                                          '')
                                                      .toString();
                                            }
                                          });
                                        },
                                        optionsViewBuilder:
                                            (
                                              actx,
                                              onSel,
                                              options,
                                            ) => _autocompleteOptionsView(
                                              width: constraints.maxWidth,
                                              options: options.toList(),
                                              labelOf: plabel,
                                              subtitleOf: pcategory,
                                              icon: Icons.inventory_2_outlined,
                                              query: productQuery,
                                              onSelected: onSel,
                                              isLoading:
                                                  _productAutocompleteLoading,
                                            ),
                                        fieldViewBuilder: (
                                          fctx,
                                          controller,
                                          focusNode,
                                          onSubmit,
                                        ) {
                                          if (productName.isNotEmpty &&
                                              controller.text.isEmpty) {
                                            controller.text = productName;
                                          }
                                          return TextFormField(
                                            controller: controller,
                                            focusNode: focusNode,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: _ink,
                                            ),
                                            decoration: InputDecoration(
                                              hintText:
                                                  'Search product by name or ID (min 2 chars)',
                                              hintStyle: const TextStyle(
                                                fontSize: 13,
                                                color: _inkLight,
                                              ),
                                              prefixIcon: const Icon(
                                                Icons.search_rounded,
                                                size: 18,
                                                color: _inkLight,
                                              ),
                                              suffixIcon:
                                                  controller.text.isEmpty
                                                      ? null
                                                      : IconButton(
                                                        icon: const Icon(
                                                          Icons.close_rounded,
                                                          size: 16,
                                                          color: _inkLight,
                                                        ),
                                                        onPressed:
                                                            () => setModal(() {
                                                              _productSearchDebounce
                                                                  ?.cancel();
                                                              _productAutocompleteLoading =
                                                                  false;
                                                              controller
                                                                  .clear();
                                                              productId = '';
                                                              productName = '';
                                                              categoryId = '';
                                                              categoryName = '';
                                                            }),
                                                      ),
                                              isDense: true,
                                              filled: true,
                                              fillColor: _white,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 12,
                                                  ),
                                              enabledBorder: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                borderSide: const BorderSide(
                                                  color: _border,
                                                ),
                                              ),
                                              focusedBorder: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                borderSide: const BorderSide(
                                                  color: _accent,
                                                ),
                                              ),
                                              border: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                  if (categoryName.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.sell_outlined,
                                          size: 13,
                                          color: _inkLight,
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: Text(
                                            'Category: $categoryName',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: _inkLight,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                ],

                                // Already raised — raised qty + who, kept compact.
                                if (pending.isNotEmpty) ...[
                                  alreadyRaisedCard(),
                                  const SizedBox(height: 14),
                                ],

                                // Already approved for tomorrow — approved qty + who.
                                if (approved.isNotEmpty) ...[
                                  alreadyApprovedCard(),
                                  const SizedBox(height: 14),
                                ],

                                // Required Quantity + Purchase Date — one row.
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Required Quantity *',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: _ink,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          TextField(
                                            controller: qtyCtrl,
                                            keyboardType:
                                                const TextInputType.numberWithOptions(
                                                  decimal: true,
                                                ),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            decoration: InputDecoration(
                                              suffixText: product?.unit,
                                              isDense: true,
                                              filled: true,
                                              fillColor: _white,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 12,
                                                  ),
                                              enabledBorder: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                borderSide: const BorderSide(
                                                  color: _border,
                                                ),
                                              ),
                                              focusedBorder: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                borderSide: const BorderSide(
                                                  color: _accent,
                                                ),
                                              ),
                                              border: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Purchase Date',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: _ink,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          GestureDetector(
                                            onTap: pickDate,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 12,
                                                  ),
                                              decoration: BoxDecoration(
                                                border: Border.all(
                                                  color: _border,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      fmtDateDMY(purchaseDate),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: _ink,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  const Icon(
                                                    Icons.edit_calendar_rounded,
                                                    size: 15,
                                                    color: _accent,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),

                                // Delivery Cluster — optional, dropdown
                                // sourced from get_manual_cluster for the
                                // selected purchase date.
                                const Text(
                                  'Delivery Cluster (optional)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: showManualClusterPicker,
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color:
                                            deliveryClusterId.isNotEmpty
                                                ? _accent
                                                : _border,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.map_outlined,
                                          size: 16,
                                          color:
                                              deliveryClusterId.isNotEmpty
                                                  ? _accent
                                                  : _inkLight,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            deliveryClusterName.isNotEmpty
                                                ? '$deliveryClusterName${deliveryClusterEmployeeName.isNotEmpty ? ' ($deliveryClusterEmployeeName)' : ''}'
                                                : 'Select cluster (optional)',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  deliveryClusterName.isNotEmpty
                                                      ? _ink
                                                      : _inkLight,
                                            ),
                                          ),
                                        ),
                                        if (deliveryClusterId.isNotEmpty)
                                          GestureDetector(
                                            onTap:
                                                () => setModal(() {
                                                  deliveryClusterId = '';
                                                  deliveryClusterName = '';
                                                  deliveryClusterEmployeeName =
                                                      '';
                                                }),
                                            child: const Icon(
                                              Icons.close_rounded,
                                              size: 16,
                                              color: _inkLight,
                                            ),
                                          )
                                        else
                                          const Icon(
                                            Icons.chevron_right_rounded,
                                            size: 18,
                                            color: _inkLight,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),

                                // Notes
                                const Text(
                                  'Notes (optional)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: notesCtrl,
                                  maxLines: 2,
                                  style: const TextStyle(fontSize: 13),
                                  decoration: InputDecoration(
                                    hintText: 'Any additional notes…',
                                    isDense: true,
                                    filled: true,
                                    fillColor: _white,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(
                                        color: _border,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(
                                        color: _accent,
                                      ),
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // ── Footer ────────────────────────────────────────
                          Container(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              12,
                              16,
                              MediaQuery.of(ctx).padding.bottom + 12,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(top: BorderSide(color: _border)),
                            ),
                            child: SizedBox(
                              width: double.infinity,
                              child: GestureDetector(
                                onTap: confirmAndRaise,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [_accent, _accentDeep],
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        color: _white,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      const Text(
                                        'Confirm Raise Purchase',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: _white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
              );
            },
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPER WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _DetailRow(this.label, this.value, {this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color ?? const Color(0xFF111318),
            ),
          ),
        ],
      ),
    );
  }
}

class _LowStockCard extends StatelessWidget {
  final LowStockProduct product;
  final Color urgencyColor;
  final String urgencyLabel;
  final VoidCallback onRaise;
  final VoidCallback onInfoTap;
  final VoidCallback onPreordersTap;

  const _LowStockCard({
    required this.product,
    required this.urgencyColor,
    required this.urgencyLabel,
    required this.onRaise,
    required this.onInfoTap,
    required this.onPreordersTap,
  });

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);

  // Category → icon for the small product avatar (mirrors the mapping used
  // on the collection ledger rows).
  static IconData _categoryIcon(String categoryName) {
    final c = categoryName.toLowerCase();
    if (c.contains('milk')) return Icons.local_drink_rounded;
    if (c.contains('dairy')) return Icons.icecream_rounded;
    if (c.contains('veg') || c.contains('green')) return Icons.grass_rounded;
    if (c.contains('fruit')) return Icons.apple_rounded;
    if (c.contains('non veg') ||
        c.contains('meat') ||
        c.contains('chicken') ||
        c.contains('mutton')) {
      return Icons.kebab_dining_rounded;
    }
    if (c.contains('rice') || c.contains('millet'))
      return Icons.rice_bowl_rounded;
    if (c.contains('pulse') || c.contains('spice'))
      return Icons.scatter_plot_rounded;
    if (c.contains('oil')) return Icons.water_drop_rounded;
    if (c.contains('nut')) return Icons.eco_rounded;
    if (c.contains('flour')) return Icons.bakery_dining_rounded;
    if (c.contains('chocolate')) return Icons.cake_rounded;
    if (c.contains('instant')) return Icons.ramen_dining_rounded;
    if (c.contains('package') || c.contains('essential'))
      return Icons.card_giftcard_rounded;
    if (c.contains('homemade')) return Icons.dinner_dining_rounded;
    if (c.contains('batter')) return Icons.blender_rounded;
    if (c.contains('feed')) return Icons.pets_rounded;
    return Icons.inventory_2_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onRaise,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: urgencyColor.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Product Info Row ────────────────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onInfoTap();
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _accentSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        _categoryIcon(product.categoryName),
                        size: 18,
                        color: _accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.productName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${product.categoryName} · ${product.productId}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: urgencyColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: urgencyColor.withOpacity(0.2)),
                    ),
                    child: Text(
                      urgencyLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: urgencyColor,
                      ),
                    ),
                  ),
                ],
              ),

              // ── Preorders / Approved / Raised badges — one row ──────────
              if (product.preorderCountTotal > 0 ||
                  product.hasPendingPurchaseRequirement) ...[
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      if (product.preorderCountTotal > 0)
                        GestureDetector(
                          onTap: onPreordersTap,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _accentSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.event_note_rounded,
                                  size: 11,
                                  color: _accent,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Preorders: ${product.preorderCountTotal}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: _accent,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 12,
                                  color: _accent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (product.preorderCountTotal > 0)
                        const SizedBox(width: 8),
                      if (product.preorderCountTotal > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.thumb_up_rounded,
                                size: 11,
                                color: Color(0xFF10B981),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Approved: ${product.approvedCount}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (product.preorderCountTotal > 0 &&
                          product.hasPendingPurchaseRequirement)
                        const SizedBox(width: 8),
                      if (product.hasPendingPurchaseRequirement)
                        GestureDetector(
                          onTap:
                              () => _showPendingPurchaseSheet(context, product),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B).withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.receipt_long_rounded,
                                  size: 11,
                                  color: Color(0xFFF59E0B),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Raised: ${product.pendingPurchaseRequirementQty.toStringAsFixed(1)} ${product.unit}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFF59E0B),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 13,
                                  color: Color(0xFFF59E0B),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // ── Data Row (icon stacked above a wrapping label so 4 columns
              //    never have to fit icon+text on one line — that's what was
              //    overflowing before) ────────────────────────────────────
              IntrinsicHeight(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _metricCell(
                      Icons.inventory_rounded,
                      'In Stock',
                      product.currentStock,
                      product.unit,
                    ),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: _border,
                      indent: 2,
                      endIndent: 2,
                    ),
                    _metricCell(
                      Icons.trending_up_rounded,
                      'Last Month',
                      product.lastMonthSales,
                      product.unit,
                    ),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: _border,
                      indent: 2,
                      endIndent: 2,
                    ),
                    _metricCell(
                      Icons.show_chart_rounded,
                      'Suggest Avg',
                      product.suggestedAvgQty,
                      product.unit,
                    ),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: _border,
                      indent: 2,
                      endIndent: 2,
                    ),
                    _metricCell(
                      Icons.notification_important_rounded,
                      'Suggest Min',
                      product.suggestedMinQty,
                      product.unit,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  // ── One column of the 4-up data row: icon centered on its own line above
  //    a (possibly 2-line) label, then the value. Icon and label never share
  //    a row, so a long label can wrap instead of forcing a horizontal
  //    overflow in a quarter-width column. Value is wrapped in FittedBox as
  //    a safety net for long unit strings.
  Widget _metricCell(IconData icon, String label, double value, String unit) {
    return Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 14, color: _accent),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              height: 1.15,
              color: _inkLight,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${value.toStringAsFixed(1)} $unit',
              maxLines: 1,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Maps a purchase_requirement.status value to a display color so the
  //    sheet reflects Pending / Approved / Rejected (or any other status
  //    string coming from the backend) distinctly instead of one fixed color.
  Color _purchaseStatusColor(String status) {
    switch (status.trim().toLowerCase()) {
      case 'approved':
        return const Color(0xFF10B981); // green
      case 'rejected':
      case 'cancelled':
        return const Color(0xFFEF4444); // red
      case 'pending':
      default:
        return const Color(0xFFF59E0B); // amber
    }
  }

  // ── Bottom sheet: who raised the pending purchase requirement(s), when,
  //    and how much — one row per purchase_requirement still awaiting
  //    approval (is_approved = 0) for this product.
  void _showPendingPurchaseSheet(
    BuildContext context,
    LowStockProduct product,
  ) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.7,
            ),
            decoration: const BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(24),
                topRight: Radius.circular(24),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: _border)),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(24),
                      topRight: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: _border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Purchase Raised · Awaiting Approval',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  product.productName,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: _inkLight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: const Icon(
                              Icons.close_rounded,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    shrinkWrap: true,
                    itemCount: product.pendingPurchaseRequirements.length,
                    separatorBuilder:
                        (_, __) => const Divider(height: 20, color: _border),
                    itemBuilder: (ctx, i) {
                      final r = product.pendingPurchaseRequirements[i];
                      final statusColor = _purchaseStatusColor(r.status);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.inventory_2_outlined,
                                    size: 13,
                                    color: _inkLight,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${r.requiredQty.toStringAsFixed(1)} ${product.unit} Raised',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: _ink,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  r.status.isNotEmpty ? r.status : 'Pending',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: statusColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(
                                Icons.person_outline_rounded,
                                size: 13,
                                color: _inkLight,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  'Raised by ${r.raisedByName.isNotEmpty ? r.raisedByName : r.raisedById}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: _inkLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 12,
                                color: _inkLight,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _fmtDateTimeStrLong(r.raisedAt),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _inkLight,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                Icons.event_rounded,
                                size: 12,
                                color: _inkLight,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Purchase Date: ${_fmtDateStrLong(r.purchaseDate)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _inkLight,
                                ),
                              ),
                            ],
                          ),
                          if (r.deliveryClusterName != null &&
                              r.deliveryClusterName!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(
                                  Icons.local_shipping_outlined,
                                  size: 12,
                                  color: _inkLight,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    'Cluster: ${r.deliveryClusterName}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: _inkLight,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (r.assignedPurchasedPersonName != null &&
                              r.assignedPurchasedPersonName!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(
                                  Icons.badge_outlined,
                                  size: 12,
                                  color: _inkLight,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    'Assigned to: ${r.assignedPurchasedPersonName}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: _inkLight,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                SizedBox(height: MediaQuery.of(context).padding.bottom + 12),
              ],
            ),
          ),
    );
  }
}
