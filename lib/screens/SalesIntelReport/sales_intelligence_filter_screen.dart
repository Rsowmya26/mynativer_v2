// lib/screens/sales_intelligence/sales_intelligence_filter_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// SALES INTELLIGENCE — FILTER SCREEN  (self-contained: theme, models, all
// reusable filter widgets, and the screen itself all live in this one file)
//
// Sales head picks filters across static (always-open) cards — Products &
// Categories, Customer Attributes, Purchase Activity, Value Metrics,
// Assignment — then taps the floating "Generate Report" button, which
// navigates to SalesIntelReportScreen (sales_intelligence_report_screen.dart)
// passing the composed SalesIntelFilters.
//
// Request built by SalesIntelFilters.toVcon():
//   { "redir": {"for": "web", "request": "get_sales_intel"},
//     "acon": {...}, "vcon": { ...only the filters actually set..., "page", "per_page" } }
//
// Lookup APIs wired up here (each field below is now an inline searchable
// autocomplete — no separate bottom-sheet / card):
//   • get_product_category_list      → category_bought / category_not_bought
//                                       (Category Bought and Category Not
//                                       Bought share the exact same
//                                       product-category dropdown; each has
//                                       its own date range —
//                                       bought_date_from/to and
//                                       not_bought_date_from/to)
//   • get_cluster_list               → cluster_id
//   • get_team                       → team_id
//   • get_quick_store_product_list_pagination → qs_product_id,
//                                       product_not_bought
//                                       (Product / Product Not Bought fields
//                                       in the Products & Categories card,
//                                       sharing the same _loadProducts
//                                       loader; server-side search +
//                                       pagination via `search_term` +
//                                       `page`, sent with the same default
//                                       filters as the store product list
//                                       screen: status_filter "active",
//                                       empty shelf_life_filter /
//                                       stock_filter / category_id, and
//                                       sort_filter "default")
//
// `customer_group` is now a fixed 3-option picker (Starter / Elite / Premium)
// sent to the API as ids "1" / "2" / "3".
//
// `cluster_id` fetches once (no pagination in its response) and is filtered
// client-side by name/location, same pattern as `product_category_id`.
// `team_id` is paginated/searchable server-side via `search` + `page`, same
// pattern as `qs_product_id`.
//
// All "Any" options have been removed from the boolean / enum pickers below
// — only the real values are shown (Yes/No → true/false, Active/Inactive,
// etc.), and tapping an already-selected pill deselects it (filter omitted
// from the request) instead of an explicit "Any" button.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import 'sales_intelligence_report_screen.dart';

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 1 — DESIGN TOKENS
// ═══════════════════════════════════════════════════════════════════════════

const Color kWhite = Color(0xFFFFFFFF);
const Color kSurface = Color(0xFFF0F2F8);
const Color kInk = Color(0xFF111318);
const Color kInkLight = Color(0xFF6B7280);
const Color kInkLighter = Color(0xFFB0B8C8);
const Color kBorder = Color(0xFFE4E8F0);

const Color kAccent = Color(0xFF3B6FFF);
const Color kAccentDeep = Color(0xFF6C4EFF);
const Color kAccentSoft = Color(0xFFEAEEFF);
const Color kAccentGradStart = Color(0xFF3B6FFF);
const Color kAccentGradEnd = Color(0xFF8B5CF6);

const Color kSuccess = Color(0xFF10B981);
const Color kSuccessSoft = Color(0xFFE7F9F1);
const Color kWarning = Color(0xFFF59E0B);
const Color kWarningSoft = Color(0xFFFEF3E2);
const Color kDanger = Color(0xFFEF4444);
const Color kDangerSoft = Color(0xFFFDECEC);
const Color kInfo = Color(0xFF3B82F6);
const Color kPurple = Color(0xFF8B5CF6);
const Color kCyan = Color(0xFF06B6D4);
const Color kRose = Color(0xFFF43F5E);
const Color kAmber = Color(0xFFD97706);

const LinearGradient kAccentGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [kAccentGradStart, kAccentGradEnd],
);

BoxShadow kSoftShadow({Color color = kInk, double opacity = 0.06}) => BoxShadow(
  color: color.withOpacity(opacity),
  blurRadius: 18,
  offset: const Offset(0, 6),
);

InputDecoration kFieldDecoration({
  required String hint,
  IconData? icon,
  Widget? suffix,
}) {
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: kInkLighter, fontSize: 13),
    prefixIcon: icon == null ? null : Icon(icon, size: 18, color: kInkLight),
    suffixIcon: suffix,
    filled: true,
    fillColor: kSurface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: kAccent, width: 1.4),
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 2 — LOOKUP / FILTER MODELS
// ═══════════════════════════════════════════════════════════════════════════

class LookupItem {
  final String id;
  final String label;
  final String? subtitle;
  final Map<String, dynamic> raw;

  const LookupItem({
    required this.id,
    required this.label,
    this.subtitle,
    this.raw = const {},
  });

  @override
  bool operator ==(Object other) => other is LookupItem && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Product category — from `get_product_category_list`.
class ProductCategory {
  final String categoryId;
  final String categoryName;

  const ProductCategory({required this.categoryId, required this.categoryName});

  factory ProductCategory.fromJson(Map<String, dynamic> j) => ProductCategory(
    categoryId: j['category_id']?.toString() ?? '',
    categoryName: j['category_name']?.toString() ?? '',
  );

  LookupItem toLookup() => LookupItem(id: categoryId, label: categoryName);
}

/// Cluster — from `get_cluster_list`.
class ClusterItem {
  final String clusterId;
  final String clusterName;
  final String location;

  const ClusterItem({
    required this.clusterId,
    required this.clusterName,
    required this.location,
  });

  factory ClusterItem.fromJson(Map<String, dynamic> j) => ClusterItem(
    clusterId: j['id']?.toString() ?? '',
    clusterName: j['name']?.toString() ?? '',
    location: j['location']?.toString() ?? '',
  );

  LookupItem toLookup() => LookupItem(
    id: clusterId,
    label: clusterName,
    subtitle: location.isEmpty ? null : location,
  );
}

/// Sales team — from `get_team`.
class TeamItem {
  final String teamId;
  final String teamName;

  const TeamItem({required this.teamId, required this.teamName});

  factory TeamItem.fromJson(Map<String, dynamic> j) => TeamItem(
    teamId: j['team_id']?.toString() ?? '',
    teamName: j['team_name']?.toString() ?? '',
  );

  LookupItem toLookup() => LookupItem(id: teamId, label: teamName);
}

/// Store product — from `get_quick_store_product_list_pagination`.
/// Selected items are sent to `get_sales_intel` as `qs_product_id`.
class ProductItem {
  final String productId;
  final String displayName;
  final String categoryName;

  const ProductItem({
    required this.productId,
    required this.displayName,
    required this.categoryName,
  });

  factory ProductItem.fromJson(Map<String, dynamic> j) => ProductItem(
    productId: j['product_id']?.toString() ?? '',
    displayName:
        (j['display_name']?.toString().trim().isNotEmpty ?? false)
            ? j['display_name'].toString()
            : (j['product_name']?.toString() ?? ''),
    categoryName: j['category_name']?.toString() ?? '',
  );

  LookupItem toLookup() => LookupItem(
    id: productId,
    label: displayName,
    subtitle: categoryName.isEmpty ? null : categoryName,
  );
}

/// Everything the sales head can select on the filter screen, plus
/// conversion into the exact `vcon` shape the API expects.
class SalesIntelFilters {
  // Category bought / not bought (both use the same product-category
  // dropdown — `get_product_category_list`) plus their own date ranges.
  List<LookupItem> categoryBought = [];
  DateTime? boughtDateFrom;
  DateTime? boughtDateTo;
  List<LookupItem> categoryNotBought = [];
  DateTime? notBoughtDateFrom;
  DateTime? notBoughtDateTo;

  // Product — backed by `get_quick_store_product_list_pagination`,
  // sent to `get_sales_intel` as `qs_product_id`.
  List<LookupItem> qsProductId = [];

  // Product Not Bought — same product dropdown, sent as `product_not_bought`.
  List<LookupItem> productNotBought = [];

  // Purchase activity
  DateTime? dateFrom;
  DateTime? dateTo;
  int? minDaysSincePurchase;
  DateTime? firstPurchaseFrom;
  DateTime? firstPurchaseTo;
  DateTime? lastPurchaseFrom;
  DateTime? lastPurchaseTo;
  int? minOrderCount;
  int? maxOrderCount;

  // Value metrics
  double? minLtv;
  double? maxLtv;
  double? minAov;
  double? maxAov;
  double? minTotalPurchase;
  double? maxTotalPurchase;
  double? minLast30DaysPurchase;
  double? maxLast30DaysPurchase;

  // Customer attributes
  // customerGroup holds fixed ids: "1" = Starter, "2" = Elite, "3" = Premium.
  List<String> customerGroup = [];
  String? customerStatus; // active / inactive
  bool? repeatCustomer;
  String? userType; // app_installed / non_app_user / guest
  bool? newCustomer;
  bool? appOrdersOnly;

  // Assignment
  List<LookupItem> clusterId = [];
  List<LookupItem> teamId = [];

  SalesIntelFilters clone() =>
      SalesIntelFilters()
        ..categoryBought = List.of(categoryBought)
        ..boughtDateFrom = boughtDateFrom
        ..boughtDateTo = boughtDateTo
        ..categoryNotBought = List.of(categoryNotBought)
        ..notBoughtDateFrom = notBoughtDateFrom
        ..notBoughtDateTo = notBoughtDateTo
        ..qsProductId = List.of(qsProductId)
        ..productNotBought = List.of(productNotBought)
        ..dateFrom = dateFrom
        ..dateTo = dateTo
        ..minDaysSincePurchase = minDaysSincePurchase
        ..firstPurchaseFrom = firstPurchaseFrom
        ..firstPurchaseTo = firstPurchaseTo
        ..lastPurchaseFrom = lastPurchaseFrom
        ..lastPurchaseTo = lastPurchaseTo
        ..minOrderCount = minOrderCount
        ..maxOrderCount = maxOrderCount
        ..minLtv = minLtv
        ..maxLtv = maxLtv
        ..minAov = minAov
        ..maxAov = maxAov
        ..minTotalPurchase = minTotalPurchase
        ..maxTotalPurchase = maxTotalPurchase
        ..minLast30DaysPurchase = minLast30DaysPurchase
        ..maxLast30DaysPurchase = maxLast30DaysPurchase
        ..customerGroup = List.of(customerGroup)
        ..customerStatus = customerStatus
        ..repeatCustomer = repeatCustomer
        ..userType = userType
        ..newCustomer = newCustomer
        ..appOrdersOnly = appOrdersOnly
        ..clusterId = List.of(clusterId)
        ..teamId = List.of(teamId);

  void reset() {
    categoryBought.clear();
    boughtDateFrom = null;
    boughtDateTo = null;
    categoryNotBought.clear();
    notBoughtDateFrom = null;
    notBoughtDateTo = null;
    qsProductId.clear();
    productNotBought.clear();
    dateFrom = null;
    dateTo = null;
    minDaysSincePurchase = null;
    firstPurchaseFrom = null;
    firstPurchaseTo = null;
    lastPurchaseFrom = null;
    lastPurchaseTo = null;
    minOrderCount = null;
    maxOrderCount = null;
    minLtv = null;
    maxLtv = null;
    minAov = null;
    maxAov = null;
    minTotalPurchase = null;
    maxTotalPurchase = null;
    minLast30DaysPurchase = null;
    maxLast30DaysPurchase = null;
    customerGroup.clear();
    customerStatus = null;
    repeatCustomer = null;
    userType = null;
    newCustomer = null;
    appOrdersOnly = null;
    clusterId.clear();
    teamId.clear();
  }

  static String fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // Per-section active-filter counts, used for the little badges in the UI.
  int get productsSectionCount =>
      categoryBought.length +
      (boughtDateFrom != null || boughtDateTo != null ? 1 : 0) +
      categoryNotBought.length +
      (notBoughtDateFrom != null || notBoughtDateTo != null ? 1 : 0) +
      qsProductId.length +
      productNotBought.length;

  int get activitySectionCount =>
      (dateFrom != null || dateTo != null ? 1 : 0) +
      (minDaysSincePurchase != null ? 1 : 0) +
      (firstPurchaseFrom != null || firstPurchaseTo != null ? 1 : 0) +
      (lastPurchaseFrom != null || lastPurchaseTo != null ? 1 : 0) +
      (minOrderCount != null || maxOrderCount != null ? 1 : 0);

  int get valueSectionCount =>
      (minLtv != null || maxLtv != null ? 1 : 0) +
      (minAov != null || maxAov != null ? 1 : 0) +
      (minTotalPurchase != null || maxTotalPurchase != null ? 1 : 0) +
      (minLast30DaysPurchase != null || maxLast30DaysPurchase != null ? 1 : 0);

  int get attributesSectionCount =>
      customerGroup.length +
      (customerStatus != null ? 1 : 0) +
      (repeatCustomer != null ? 1 : 0) +
      (userType != null ? 1 : 0) +
      (newCustomer != null ? 1 : 0) +
      (appOrdersOnly != null ? 1 : 0);

  int get assignmentSectionCount => clusterId.length + teamId.length;

  int get totalActiveCount =>
      productsSectionCount +
      activitySectionCount +
      valueSectionCount +
      attributesSectionCount +
      assignmentSectionCount;

  /// Builds the exact `vcon` map for `get_sales_intel`, omitting anything
  /// left unset so the payload only carries filters actually chosen.
  Map<String, dynamic> toVcon({int page = 1, int perPage = 100}) {
    final v = <String, dynamic>{};

    void addList(String key, List<String> ids) {
      if (ids.isNotEmpty) v[key] = ids;
    }

    addList('category_bought', categoryBought.map((e) => e.id).toList());
    if (boughtDateFrom != null) {
      v['bought_date_from'] = fmtDate(boughtDateFrom!);
    }
    if (boughtDateTo != null) {
      v['bought_date_to'] = fmtDate(boughtDateTo!);
    }
    addList('category_not_bought', categoryNotBought.map((e) => e.id).toList());
    if (notBoughtDateFrom != null) {
      v['not_bought_date_from'] = fmtDate(notBoughtDateFrom!);
    }
    if (notBoughtDateTo != null) {
      v['not_bought_date_to'] = fmtDate(notBoughtDateTo!);
    }
    addList('qs_product_id', qsProductId.map((e) => e.id).toList());
    addList('product_not_bought', productNotBought.map((e) => e.id).toList());

    // NOTE: date keys use the `_override` / `_from` / `_to` suffixes below
    // because that's what the backend's `filters_applied` echo confirmed it
    // actually reads (date_from_override, date_to_override,
    // first_purchase_from/to, last_purchase_from/to) — not the
    // `_date_from` / `_date_to` style used elsewhere.
    if (dateFrom != null) v['date_from_override'] = fmtDate(dateFrom!);
    if (dateTo != null) v['date_to_override'] = fmtDate(dateTo!);
    if (minDaysSincePurchase != null) {
      v['min_days_since_purchase'] = minDaysSincePurchase;
    }
    if (firstPurchaseFrom != null) {
      v['first_purchase_from'] = fmtDate(firstPurchaseFrom!);
    }
    if (firstPurchaseTo != null) {
      v['first_purchase_to'] = fmtDate(firstPurchaseTo!);
    }
    if (lastPurchaseFrom != null) {
      v['last_purchase_from'] = fmtDate(lastPurchaseFrom!);
    }
    if (lastPurchaseTo != null) {
      v['last_purchase_to'] = fmtDate(lastPurchaseTo!);
    }
    if (minOrderCount != null) v['min_order_count'] = minOrderCount;
    if (maxOrderCount != null) v['max_order_count'] = maxOrderCount;
    if (minLtv != null) v['min_ltv'] = minLtv;
    if (maxLtv != null) v['max_ltv'] = maxLtv;
    if (minAov != null) v['min_aov'] = minAov;
    if (maxAov != null) v['max_aov'] = maxAov;
    if (minTotalPurchase != null) v['min_total_purchase'] = minTotalPurchase;
    if (maxTotalPurchase != null) v['max_total_purchase'] = maxTotalPurchase;
    if (minLast30DaysPurchase != null) {
      v['min_last_30_days_purchase'] = minLast30DaysPurchase;
    }
    if (maxLast30DaysPurchase != null) {
      v['max_last_30_days_purchase'] = maxLast30DaysPurchase;
    }

    // customer_group is sent as fixed ids: "1" Starter, "2" Elite, "3" Premium.
    addList('customer_group', customerGroup);
    if (customerStatus != null) v['customer_status'] = customerStatus;
    if (repeatCustomer != null) v['repeat_customer'] = repeatCustomer;
    if (userType != null) v['user_type'] = userType;
    if (newCustomer != null) v['new_customer'] = newCustomer;
    if (appOrdersOnly != null) v['app_orders_only'] = appOrdersOnly;

    addList('cluster_id', clusterId.map((e) => e.id).toList());
    addList('team_id', teamId.map((e) => e.id).toList());

    v['page'] = page;
    v['per_page'] = perPage;
    return v;
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 3 — REUSABLE FILTER WIDGETS
// ═══════════════════════════════════════════════════════════════════════════

// ─────────────────────────────────────────────────────────────────────────
// SECTION CARD — static (non-collapsible) group with a title, icon and
// active-count badge. Always shows its content — no expand/collapse.
// ─────────────────────────────────────────────────────────────────────────
class FilterSectionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final int activeCount;
  final Widget child;

  const FilterSectionCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.activeCount,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBorder),
        boxShadow: [kSoftShadow(opacity: 0.03)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: iconColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: kInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: kInkLight,
                        ),
                      ),
                    ],
                  ),
                ),
                if (activeCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      gradient: kAccentGradient,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$activeCount',
                      style: const TextStyle(
                        color: kWhite,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: child,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// FIELD LABEL
// ─────────────────────────────────────────────────────────────────────────
class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6, top: 2),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: kInkLight,
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────
// LOOKUP AUTOCOMPLETE FIELD — inline searchable multi-select. Typing filters
// the dropdown (via `loader`), tapping a suggestion adds it as a chip below
// the field. No separate sheet/card — everything happens in place.
// ─────────────────────────────────────────────────────────────────────────
/// `loader` receives (searchTerm, page) and returns (items, hasMore).
typedef LookupLoader =
    Future<(List<LookupItem>, bool)> Function(String search, int page);

class LookupAutocompleteField extends StatefulWidget {
  final String label;
  final String hint;
  final IconData icon;
  final List<LookupItem> selected;
  final LookupLoader loader;
  final ValueChanged<List<LookupItem>> onChanged;

  const LookupAutocompleteField({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.selected,
    required this.loader,
    required this.onChanged,
  });

  @override
  State<LookupAutocompleteField> createState() =>
      _LookupAutocompleteFieldState();
}

class _LookupAutocompleteFieldState extends State<LookupAutocompleteField> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final LayerLink _layerLink = LayerLink();
  // Key on the field box itself (not the whole label+field+chips column)
  // so the overlay's offset is measured from the actual input, not from
  // whatever else happens to be stacked above/below it.
  final GlobalKey _fieldBoxKey = GlobalKey();
  OverlayEntry? _overlayEntry;
  List<LookupItem> _suggestions = [];
  bool _loading = false;
  Object? _error;
  Timer? _debounce;

  // Bumped on every new fetch; a response is only applied if it's still the
  // most recent one requested. Without this, an in-flight empty-search
  // fetch (fired on focus) can resolve *after* a later, debounced,
  // typed-search fetch and silently clobber the filtered results with the
  // full unfiltered list — which is why typing appeared to "not filter".
  int _fetchGeneration = 0;

  bool get _isOpen => _overlayEntry != null;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      _fetch('');
      _showOverlay();
    } else {
      // Small delay so a tap on a suggestion registers before we tear the
      // overlay down (losing focus fires before the tap's onTap runs).
      Future.delayed(const Duration(milliseconds: 150), () {
        if (!_focusNode.hasFocus) _removeOverlay();
      });
    }
  }

  Future<void> _fetch(String search) async {
    final int generation = ++_fetchGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (items, _) = await widget.loader(search, 1);
      if (!mounted) return;
      // A newer fetch (e.g. from further typing) has already started —
      // this response is stale, so drop it instead of overwriting.
      if (generation != _fetchGeneration) return;
      setState(() {
        _suggestions =
            items.where((i) => !widget.selected.contains(i)).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _fetchGeneration) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
    _overlayEntry?.markNeedsBuild();
  }

  void _onTextChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _fetch(v));
  }

  void _select(LookupItem item) {
    final next = List.of(widget.selected)..add(item);
    widget.onChanged(next);
    _ctrl.clear();
    _fetch('');
  }

  void _remove(LookupItem item) {
    final next = List.of(widget.selected)..remove(item);
    widget.onChanged(next);
  }

  // Closes the dropdown and drops focus. Used by the outside-tap barrier
  // and by tapping the trailing arrow while the dropdown is open.
  void _closeDropdown() {
    _removeOverlay();
    if (_focusNode.hasFocus) _focusNode.unfocus();
  }

  void _toggleDropdown() {
    if (_isOpen) {
      _closeDropdown();
    } else {
      // Requesting focus triggers _onFocusChange, which fetches + opens.
      _focusNode.requestFocus();
    }
  }

  void _showOverlay() {
    _removeOverlay();
    final overlay = Overlay.of(context);
    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        final renderObject = _fieldBoxKey.currentContext?.findRenderObject();
        final size =
            renderObject is RenderBox ? renderObject.size : const Size(0, 46);
        return Stack(
          children: [
            // Full-screen invisible barrier so tapping anywhere outside the
            // field/list closes the dropdown. Previously there was nothing
            // handling outside taps at all, so the dropdown only ever
            // closed via a text field losing focus to another text field.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeDropdown,
                child: const SizedBox.shrink(),
              ),
            ),
            Positioned(
              width: size.width,
              child: CompositedTransformFollower(
                link: _layerLink,
                showWhenUnlinked: false,
                offset: Offset(0, size.height + 6),
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.transparent,
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 220),
                    decoration: BoxDecoration(
                      color: kWhite,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kBorder),
                      boxShadow: [kSoftShadow(opacity: 0.08)],
                    ),
                    child: _buildDropdownContent(),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    overlay.insert(_overlayEntry!);
    setState(() {}); // refresh the arrow icon (expand_more <-> expand_less)
  }

  Widget _buildDropdownContent() {
    if (_loading && _suggestions.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: kAccent),
          ),
        ),
      );
    }
    if (_error != null && _suggestions.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          "Couldn't load the list",
          style: TextStyle(color: kDanger, fontSize: 12.5),
        ),
      );
    }
    if (_suggestions.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'No results',
          style: TextStyle(color: kInkLight, fontSize: 12.5),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      shrinkWrap: true,
      itemCount: _suggestions.length,
      itemBuilder: (context, i) {
        final item = _suggestions[i];
        return InkWell(
          onTap: () => _select(item),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.label,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: kInk,
                        ),
                      ),
                      if (item.subtitle != null)
                        Text(
                          item.subtitle!,
                          style: const TextStyle(
                            fontSize: 11,
                            color: kInkLight,
                          ),
                        ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.add_circle_outline_rounded,
                  size: 16,
                  color: kAccent,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _removeOverlay() {
    if (_overlayEntry == null) return;
    _overlayEntry?.remove();
    _overlayEntry = null;
    if (mounted) setState(() {}); // refresh the arrow icon
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _removeOverlay();
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(widget.label),
        CompositedTransformTarget(
          link: _layerLink,
          child: Container(
            key: _fieldBoxKey,
            child: TextField(
              controller: _ctrl,
              focusNode: _focusNode,
              onChanged: _onTextChanged,
              style: const TextStyle(fontSize: 13, color: kInk),
              decoration: kFieldDecoration(
                hint: widget.hint,
                icon: widget.icon,
                suffix:
                    _loading
                        ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                        // Wrapped in a GestureDetector so the arrow actually
                        // toggles the dropdown (previously it was a static
                        // icon with no tap handler at all, so tapping it
                        // never closed an already-open list).
                        : GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _toggleDropdown,
                          child: Icon(
                            _isOpen
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 18,
                            color: kInkLight,
                          ),
                        ),
              ),
            ),
          ),
        ),
        if (widget.selected.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children:
                widget.selected
                    .map(
                      (item) => Chip(
                        label: Text(
                          item.label,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: kAccentDeep,
                          ),
                        ),
                        backgroundColor: kAccentSoft,
                        deleteIcon: const Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: kAccentDeep,
                        ),
                        onDeleted: () => _remove(item),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        side: BorderSide.none,
                      ),
                    )
                    .toList(),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// MIN / MAX RANGE ROW
// ─────────────────────────────────────────────────────────────────────────
class RangeInputRow extends StatelessWidget {
  final String label;
  final String? prefix; // e.g. "₹"
  final num? minValue;
  final num? maxValue;
  final ValueChanged<num?> onMinChanged;
  final ValueChanged<num?> onMaxChanged;
  final bool isInt;

  const RangeInputRow({
    super.key,
    required this.label,
    this.prefix,
    required this.minValue,
    required this.maxValue,
    required this.onMinChanged,
    required this.onMaxChanged,
    this.isInt = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label),
        Row(
          children: [
            Expanded(
              child: _NumField(
                hint: 'Min',
                prefix: prefix,
                value: minValue,
                isInt: isInt,
                onChanged: onMinChanged,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'to',
              style: TextStyle(color: kInkLighter, fontSize: 12),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _NumField(
                hint: 'Max',
                prefix: prefix,
                value: maxValue,
                isInt: isInt,
                onChanged: onMaxChanged,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _NumField extends StatefulWidget {
  final String hint;
  final String? prefix;
  final num? value;
  final bool isInt;
  final ValueChanged<num?> onChanged;

  const _NumField({
    required this.hint,
    required this.prefix,
    required this.value,
    required this.isInt,
    required this.onChanged,
  });

  @override
  State<_NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<_NumField> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.value?.toString() ?? '',
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      keyboardType: TextInputType.numberWithOptions(decimal: !widget.isInt),
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: kInk,
      ),
      decoration: kFieldDecoration(hint: widget.hint).copyWith(
        prefixText: widget.prefix,
        prefixStyle: const TextStyle(color: kInkLight, fontSize: 13),
      ),
      onChanged: (v) {
        if (v.trim().isEmpty) {
          widget.onChanged(null);
          return;
        }
        final parsed = widget.isInt ? int.tryParse(v) : double.tryParse(v);
        widget.onChanged(parsed);
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// DATE RANGE FIELD
// ─────────────────────────────────────────────────────────────────────────
class DateRangeRow extends StatelessWidget {
  final String label;
  final DateTime? from;
  final DateTime? to;
  final ValueChanged<DateTime?> onFromChanged;
  final ValueChanged<DateTime?> onToChanged;

  const DateRangeRow({
    super.key,
    required this.label,
    required this.from,
    required this.to,
    required this.onFromChanged,
    required this.onToChanged,
  });

  Future<void> _pick(
    BuildContext context,
    DateTime? initial,
    ValueChanged<DateTime?> onChanged,
  ) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1),
      builder:
          (context, child) => Theme(
            data: Theme.of(
              context,
            ).copyWith(colorScheme: const ColorScheme.light(primary: kAccent)),
            child: child!,
          ),
    );
    if (picked != null) onChanged(picked);
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label),
        Row(
          children: [
            Expanded(
              child: _DateChip(
                text: from == null ? 'From' : _fmt(from!),
                filled: from != null,
                onTap: () => _pick(context, from, onFromChanged),
                onClear: from == null ? null : () => onFromChanged(null),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _DateChip(
                text: to == null ? 'To' : _fmt(to!),
                filled: to != null,
                onTap: () => _pick(context, to, onToChanged),
                onClear: to == null ? null : () => onToChanged(null),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DateChip extends StatelessWidget {
  final String text;
  final bool filled;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _DateChip({
    required this.text,
    required this.filled,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: filled ? kAccentSoft : kSurface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 14,
              color: filled ? kAccentDeep : kInkLight,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: filled ? kAccentDeep : kInkLighter,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (onClear != null)
              GestureDetector(
                onTap: onClear,
                child: const Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: kAccentDeep,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// RADIO OPTION CARD GROUP — single choice, laid out as a responsive grid of
// bordered "badge" cards with a leading icon and a trailing radio dot.
// No "Any" card — tap the selected card again to clear it back to unset.
// ─────────────────────────────────────────────────────────────────────────
class RadioOption<T> {
  final T value;
  final String label;
  final IconData? icon;

  const RadioOption({required this.value, required this.label, this.icon});
}

class RadioCardGroup<T> extends StatelessWidget {
  final String label;
  final List<RadioOption<T>> options;
  final T? selected;
  final ValueChanged<T?> onChanged;

  const RadioCardGroup({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label),
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 10.0;
            final perRow = options.length <= 2 ? options.length : 2;
            final cardWidth =
                (constraints.maxWidth - spacing * (perRow - 1)) / perRow;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children:
                  options.map((opt) {
                    final isSel = selected == opt.value;
                    return SizedBox(
                      width: cardWidth,
                      child: GestureDetector(
                        onTap: () => onChanged(isSel ? null : opt.value),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isSel ? kAccentSoft : kSurface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSel ? kAccent : kBorder,
                              width: isSel ? 1.6 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              if (opt.icon != null) ...[
                                Icon(
                                  opt.icon,
                                  size: 16,
                                  color: isSel ? kAccentDeep : kInkLight,
                                ),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: Text(
                                  opt.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: isSel ? kAccentDeep : kInk,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isSel ? kAccent : Colors.transparent,
                                  border: Border.all(
                                    color: isSel ? kAccent : kInkLighter,
                                    width: 1.6,
                                  ),
                                ),
                                child:
                                    isSel
                                        ? const Icon(
                                          Icons.check_rounded,
                                          size: 11,
                                          color: kWhite,
                                        )
                                        : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
            );
          },
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// TIER BADGE SELECTOR — fixed set of options, multiple selections, styled
// as colour-coded tier badges with an icon and a check overlay when picked.
// Used for Customer Group (Starter / Elite / Premium → 1 / 2 / 3).
// ─────────────────────────────────────────────────────────────────────────
class TierOption {
  final String value; // id sent to the API
  final String label;
  final IconData icon;
  final Color color;

  const TierOption({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
  });
}

class TierBadgeSelector extends StatelessWidget {
  final String label;
  final List<TierOption> options;
  final List<String> selected;
  final ValueChanged<List<String>> onChanged;

  const TierBadgeSelector({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label),
        Row(
          children:
              options.asMap().entries.map((entry) {
                final i = entry.key;
                final opt = entry.value;
                final isSel = selected.contains(opt.value);
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: i == options.length - 1 ? 0 : 10,
                    ),
                    child: GestureDetector(
                      onTap: () {
                        final next = List.of(selected);
                        if (isSel) {
                          next.remove(opt.value);
                        } else {
                          next.add(opt.value);
                        }
                        onChanged(next);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSel ? opt.color.withOpacity(0.10) : kSurface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSel ? opt.color : kBorder,
                            width: isSel ? 1.6 : 1,
                          ),
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.topCenter,
                          children: [
                            Column(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color:
                                        isSel
                                            ? opt.color
                                            : opt.color.withOpacity(0.14),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    opt.icon,
                                    size: 17,
                                    color: isSel ? kWhite : opt.color,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  opt.label,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: isSel ? opt.color : kInk,
                                  ),
                                ),
                              ],
                            ),
                            if (isSel)
                              Positioned(
                                top: -8,
                                right: 6,
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: opt.color,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: kWhite, width: 2),
                                  ),
                                  child: const Icon(
                                    Icons.check_rounded,
                                    size: 11,
                                    color: kWhite,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// YES / NO TOGGLE ROW — for booleans like repeat_customer. No "Any" pill;
// tapping the active pill again clears it back to unset (filter omitted).
// ─────────────────────────────────────────────────────────────────────────
class TristateToggleRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool? value;
  final ValueChanged<bool?> onChanged;

  const TristateToggleRow({
    super.key,
    required this.label,
    required this.icon,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isSet = value != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isSet ? kAccentSoft : kSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSet ? kAccent : kBorder,
          width: isSet ? 1.2 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: kWhite,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: kBorder),
            ),
            child: Icon(icon, size: 15, color: isSet ? kAccentDeep : kInkLight),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: isSet ? kAccentDeep : kInk,
              ),
            ),
          ),
          _TriPill(
            text: 'Yes',
            selected: value == true,
            onTap: () => onChanged(value == true ? null : true),
          ),
          const SizedBox(width: 6),
          _TriPill(
            text: 'No',
            selected: value == false,
            onTap: () => onChanged(value == false ? null : false),
          ),
        ],
      ),
    );
  }
}

class _TriPill extends StatelessWidget {
  final String text;
  final bool selected;
  final VoidCallback onTap;

  const _TriPill({
    required this.text,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? kAccent : kSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? kWhite : kInkLight,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// FREEFORM ID CHIP INPUT — for fields with no lookup API (cluster_id,
// team_id): type an id, hit enter/comma to add as a chip.
// ─────────────────────────────────────────────────────────────────────────
class IdChipInput extends StatefulWidget {
  final String label;
  final String hint;
  final IconData icon;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;

  const IdChipInput({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.values,
    required this.onChanged,
  });

  @override
  State<IdChipInput> createState() => _IdChipInputState();
}

class _IdChipInputState extends State<IdChipInput> {
  final _ctrl = TextEditingController();

  void _commit() {
    final raw = _ctrl.text.trim();
    if (raw.isEmpty) return;
    final next = List.of(widget.values);
    for (final part in raw.split(',')) {
      final v = part.trim();
      if (v.isNotEmpty && !next.contains(v)) next.add(v);
    }
    widget.onChanged(next);
    _ctrl.clear();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(widget.label),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: kSurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...widget.values.map(
                (v) => Chip(
                  label: Text(
                    v,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: kAccentDeep,
                    ),
                  ),
                  backgroundColor: kAccentSoft,
                  deleteIcon: const Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: kAccentDeep,
                  ),
                  onDeleted: () {
                    final next = List.of(widget.values)..remove(v);
                    widget.onChanged(next);
                  },
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  side: BorderSide.none,
                ),
              ),
              SizedBox(
                width: 130,
                child: TextField(
                  controller: _ctrl,
                  style: const TextStyle(fontSize: 12.5, color: kInk),
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    hintStyle: const TextStyle(
                      color: kInkLighter,
                      fontSize: 12,
                    ),
                    isDense: true,
                    border: InputBorder.none,
                    icon: Icon(widget.icon, size: 15, color: kInkLight),
                  ),
                  onSubmitted: (_) => _commit(),
                  onChanged: (v) {
                    if (v.endsWith(',')) _commit();
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 4 — FILTER SCREEN
// ═══════════════════════════════════════════════════════════════════════════

class SalesIntelligenceFilterScreen extends StatefulWidget {
  const SalesIntelligenceFilterScreen({super.key});

  @override
  State<SalesIntelligenceFilterScreen> createState() =>
      _SalesIntelligenceFilterScreenState();
}

class _SalesIntelligenceFilterScreenState
    extends State<SalesIntelligenceFilterScreen> {
  final ApiService _api = ApiService();
  final SalesIntelFilters _filters = SalesIntelFilters();
  bool _generating = false;

  // Fixed customer-group tiers — id sent to the API is "1" / "2" / "3".
  static const List<TierOption> _customerGroupOptions = [
    TierOption(
      value: '1',
      label: 'Starter',
      icon: Icons.emoji_objects_rounded,
      color: kCyan,
    ),
    TierOption(
      value: '2',
      label: 'Elite',
      icon: Icons.star_rounded,
      color: kAccentDeep,
    ),
    TierOption(
      value: '3',
      label: 'Premium',
      icon: Icons.workspace_premium_rounded,
      color: kAmber,
    ),
  ];

  // ── Lookup loaders ────────────────────────────────────────────────────

  // Categories: fetched once, filtered client-side (no pagination in API).
  List<LookupItem>? _categoryCache;

  Future<(List<LookupItem>, bool)> _loadCategories(
    String search,
    int page,
  ) async {
    if (page > 1) return (const <LookupItem>[], false);
    if (_categoryCache == null) {
      final res = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      final list =
          (content['product_category'] as List? ?? [])
              .map(
                (e) =>
                    ProductCategory.fromJson(
                      Map<String, dynamic>.from(e),
                    ).toLookup(),
              )
              .toList();
      _categoryCache = list;
    }
    final filtered =
        search.trim().isEmpty
            ? _categoryCache!
            : _categoryCache!
                .where(
                  (c) => c.label.toLowerCase().contains(
                    search.trim().toLowerCase(),
                  ),
                )
                .toList();
    return (filtered, false);
  }

  // Clusters: fetched once, filtered client-side (no pagination in API,
  // same as categories) — matches `get_cluster_list`.
  List<LookupItem>? _clusterCache;

  Future<(List<LookupItem>, bool)> _loadClusters(
    String search,
    int page,
  ) async {
    if (page > 1) return (const <LookupItem>[], false);
    if (_clusterCache == null) {
      final res = await _api.callApi(
        requestTag: 'get_cluster_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      final list =
          (content['clusters'] as List? ?? [])
              .map(
                (e) =>
                    ClusterItem.fromJson(
                      Map<String, dynamic>.from(e),
                    ).toLookup(),
              )
              .toList();
      _clusterCache = list;
    }
    final term = search.trim().toLowerCase();
    final filtered =
        term.isEmpty
            ? _clusterCache!
            : _clusterCache!
                .where(
                  (c) =>
                      c.label.toLowerCase().contains(term) ||
                      (c.subtitle?.toLowerCase().contains(term) ?? false),
                )
                .toList();
    return (filtered, false);
  }

  // Teams: server-side search + pagination — matches `get_team`.
  Future<(List<LookupItem>, bool)> _loadTeams(String search, int page) async {
    final res = await _api.callApi(
      requestTag: 'get_team',
      vcon: {
        'page': page,
        'per_page': 20,
        'search': search,
        'sort_by': 'created_at',
        'sort_order': 'DESC',
      },
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    final list =
        (content['teams'] as List? ?? [])
            .map(
              (e) => TeamItem.fromJson(Map<String, dynamic>.from(e)).toLookup(),
            )
            .toList();
    final pagination = content['pagination'] as Map<String, dynamic>?;
    final hasMore = pagination?['has_next_page'] == true;
    return (list, hasMore);
  }

  // Products: server-side search + pagination — matches
  // `get_quick_store_product_list_pagination`. Selected items are sent to
  // `get_sales_intel` as `qs_product_id`.
  Future<(List<LookupItem>, bool)> _loadProducts(
    String search,
    int page,
  ) async {
    final res = await _api.callApi(
      requestTag: 'get_quick_store_product_list_pagination',
      vcon: {
        'page': page,
        'per_page': 20,
        'search_term': search,
        'status_filter': 'active',
        'shelf_life_filter': const [],
        'stock_filter': const [],
        'category_id': const [],
        'sort_filter': 'default',
      },
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    final list =
        (content['products'] as List? ?? [])
            .map(
              (e) =>
                  ProductItem.fromJson(Map<String, dynamic>.from(e)).toLookup(),
            )
            .toList();
    final pagination = content['pagination'] as Map<String, dynamic>?;
    final hasMore = pagination?['has_next_page'] == true;
    return (list, hasMore);
  }

  // ── Generate report ───────────────────────────────────────────────────

  Future<void> _generateReport() async {
    if (_generating) return;
    setState(() => _generating = true);
    // Small tactile delay so the button's loading state registers before
    // navigation — the actual first page fetch happens on the report screen.
    await Future.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    setState(() => _generating = false);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SalesIntelReportScreen(filters: _filters.clone()),
      ),
    );
  }

  void _resetAll() {
    setState(() => _filters.reset());
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _filters.totalActiveCount;
    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(activeCount),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
                children: [
                  // 1 — Products & Categories: category bought (+ date
                  // range), category not bought (+ date range).
                  FilterSectionCard(
                    icon: Icons.inventory_2_rounded,
                    iconColor: kAccent,
                    title: 'Products & Categories',
                    subtitle: 'Narrow by categories customers bought or missed',
                    activeCount: _filters.productsSectionCount,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LookupAutocompleteField(
                          label: 'Product',
                          hint: 'Search products...',
                          icon: Icons.inventory_2_rounded,
                          selected: _filters.qsProductId,
                          loader: _loadProducts,
                          onChanged:
                              (v) => setState(() => _filters.qsProductId = v),
                        ),
                        const SizedBox(height: 14),
                        LookupAutocompleteField(
                          label: 'Product Not Bought',
                          hint: 'Search products...',
                          icon: Icons.remove_shopping_cart_rounded,
                          selected: _filters.productNotBought,
                          loader: _loadProducts,
                          onChanged:
                              (v) =>
                                  setState(() => _filters.productNotBought = v),
                        ),
                        const SizedBox(height: 14),
                        LookupAutocompleteField(
                          label: 'Category Bought',
                          hint: 'Search categories...',
                          icon: Icons.check_circle_rounded,
                          selected: _filters.categoryBought,
                          loader: _loadCategories,
                          onChanged:
                              (v) =>
                                  setState(() => _filters.categoryBought = v),
                        ),
                        const SizedBox(height: 14),
                        DateRangeRow(
                          label: 'Bought Date Range',
                          from: _filters.boughtDateFrom,
                          to: _filters.boughtDateTo,
                          onFromChanged:
                              (d) =>
                                  setState(() => _filters.boughtDateFrom = d),
                          onToChanged:
                              (d) => setState(() => _filters.boughtDateTo = d),
                        ),
                        const SizedBox(height: 14),
                        LookupAutocompleteField(
                          label: 'Category Not Bought',
                          hint: 'Search categories...',
                          icon: Icons.cancel_rounded,
                          selected: _filters.categoryNotBought,
                          loader: _loadCategories,
                          onChanged:
                              (v) => setState(
                                () => _filters.categoryNotBought = v,
                              ),
                        ),
                        const SizedBox(height: 14),
                        DateRangeRow(
                          label: 'Not Bought Date Range',
                          from: _filters.notBoughtDateFrom,
                          to: _filters.notBoughtDateTo,
                          onFromChanged:
                              (d) => setState(
                                () => _filters.notBoughtDateFrom = d,
                              ),
                          onToChanged:
                              (d) =>
                                  setState(() => _filters.notBoughtDateTo = d),
                        ),
                      ],
                    ),
                  ),
                  // 2 — Customer Attributes: group, status, type, behaviour.
                  FilterSectionCard(
                    icon: Icons.people_alt_rounded,
                    iconColor: kInfo,
                    title: 'Customer Attributes',
                    subtitle: 'Group, status, type and behaviour',
                    activeCount: _filters.attributesSectionCount,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TierBadgeSelector(
                          label: 'Customer Group',
                          options: _customerGroupOptions,
                          selected: _filters.customerGroup,
                          onChanged:
                              (v) => setState(() => _filters.customerGroup = v),
                        ),
                        const SizedBox(height: 16),
                        RadioCardGroup<String>(
                          label: 'Customer Status',
                          selected: _filters.customerStatus,
                          options: const [
                            RadioOption(
                              value: 'active',
                              label: 'Active',
                              icon: Icons.check_circle_outline_rounded,
                            ),
                            RadioOption(
                              value: 'inactive',
                              label: 'Inactive',
                              icon: Icons.pause_circle_outline_rounded,
                            ),
                          ],
                          onChanged:
                              (v) =>
                                  setState(() => _filters.customerStatus = v),
                        ),
                        const SizedBox(height: 16),
                        RadioCardGroup<String>(
                          label: 'User Type',
                          selected: _filters.userType,
                          options: const [
                            RadioOption(
                              value: 'app_installed',
                              label: 'App Installed',
                              icon: Icons.phone_android_rounded,
                            ),
                            RadioOption(
                              value: 'non_app_user',
                              label: 'Non-App User',
                              icon: Icons.public_rounded,
                            ),
                            RadioOption(
                              value: 'guest',
                              label: 'Guest',
                              icon: Icons.person_outline_rounded,
                            ),
                          ],
                          onChanged:
                              (v) => setState(() => _filters.userType = v),
                        ),
                        const SizedBox(height: 16),
                        FieldLabel('Behaviour'),
                        TristateToggleRow(
                          label: 'Repeat Customer',
                          icon: Icons.replay_circle_filled_rounded,
                          value: _filters.repeatCustomer,
                          onChanged:
                              (v) =>
                                  setState(() => _filters.repeatCustomer = v),
                        ),
                        TristateToggleRow(
                          label: 'New Customer',
                          icon: Icons.fiber_new_rounded,
                          value: _filters.newCustomer,
                          onChanged:
                              (v) => setState(() => _filters.newCustomer = v),
                        ),
                        TristateToggleRow(
                          label: 'App Orders Only',
                          icon: Icons.phone_iphone_rounded,
                          value: _filters.appOrdersOnly,
                          onChanged:
                              (v) => setState(() => _filters.appOrdersOnly = v),
                        ),
                      ],
                    ),
                  ),
                  // 3 — Purchase Activity
                  FilterSectionCard(
                    icon: Icons.timeline_rounded,
                    iconColor: kPurple,
                    title: 'Purchase Activity',
                    subtitle: 'Order timing, recency and frequency',
                    activeCount: _filters.activitySectionCount,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DateRangeRow(
                          label: 'Order Date Range',
                          from: _filters.dateFrom,
                          to: _filters.dateTo,
                          onFromChanged:
                              (d) => setState(() => _filters.dateFrom = d),
                          onToChanged:
                              (d) => setState(() => _filters.dateTo = d),
                        ),
                        const SizedBox(height: 14),
                        FieldLabel('Min Days Since Last Purchase'),
                        _SimpleIntField(
                          hint: 'e.g. 15',
                          value: _filters.minDaysSincePurchase,
                          onChanged:
                              (v) => setState(
                                () => _filters.minDaysSincePurchase = v,
                              ),
                        ),
                        const SizedBox(height: 14),
                        DateRangeRow(
                          label: 'First Purchase Date',
                          from: _filters.firstPurchaseFrom,
                          to: _filters.firstPurchaseTo,
                          onFromChanged:
                              (d) => setState(
                                () => _filters.firstPurchaseFrom = d,
                              ),
                          onToChanged:
                              (d) =>
                                  setState(() => _filters.firstPurchaseTo = d),
                        ),
                        const SizedBox(height: 14),
                        DateRangeRow(
                          label: 'Last Purchase Date',
                          from: _filters.lastPurchaseFrom,
                          to: _filters.lastPurchaseTo,
                          onFromChanged:
                              (d) =>
                                  setState(() => _filters.lastPurchaseFrom = d),
                          onToChanged:
                              (d) =>
                                  setState(() => _filters.lastPurchaseTo = d),
                        ),
                        const SizedBox(height: 14),
                        RangeInputRow(
                          label: 'Order Count',
                          isInt: true,
                          minValue: _filters.minOrderCount,
                          maxValue: _filters.maxOrderCount,
                          onMinChanged:
                              (v) => setState(
                                () => _filters.minOrderCount = v?.toInt(),
                              ),
                          onMaxChanged:
                              (v) => setState(
                                () => _filters.maxOrderCount = v?.toInt(),
                              ),
                        ),
                      ],
                    ),
                  ),
                  // 4 — Value Metrics
                  FilterSectionCard(
                    icon: Icons.payments_rounded,
                    iconColor: kSuccess,
                    title: 'Value Metrics',
                    subtitle: 'Lifetime value, order value and spend',
                    activeCount: _filters.valueSectionCount,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RangeInputRow(
                          label: 'Lifetime Value (LTV)',
                          prefix: '₹',
                          minValue: _filters.minLtv,
                          maxValue: _filters.maxLtv,
                          onMinChanged:
                              (v) => setState(
                                () => _filters.minLtv = v?.toDouble(),
                              ),
                          onMaxChanged:
                              (v) => setState(
                                () => _filters.maxLtv = v?.toDouble(),
                              ),
                        ),
                        const SizedBox(height: 14),
                        RangeInputRow(
                          label: 'Average Order Value (AOV)',
                          prefix: '₹',
                          minValue: _filters.minAov,
                          maxValue: _filters.maxAov,
                          onMinChanged:
                              (v) => setState(
                                () => _filters.minAov = v?.toDouble(),
                              ),
                          onMaxChanged:
                              (v) => setState(
                                () => _filters.maxAov = v?.toDouble(),
                              ),
                        ),
                        const SizedBox(height: 14),
                        RangeInputRow(
                          label: 'Total Purchase',
                          prefix: '₹',
                          minValue: _filters.minTotalPurchase,
                          maxValue: _filters.maxTotalPurchase,
                          onMinChanged:
                              (v) => setState(
                                () => _filters.minTotalPurchase = v?.toDouble(),
                              ),
                          onMaxChanged:
                              (v) => setState(
                                () => _filters.maxTotalPurchase = v?.toDouble(),
                              ),
                        ),
                        const SizedBox(height: 14),
                        RangeInputRow(
                          label: 'Purchase (Last 30 Days)',
                          prefix: '₹',
                          minValue: _filters.minLast30DaysPurchase,
                          maxValue: _filters.maxLast30DaysPurchase,
                          onMinChanged:
                              (v) => setState(
                                () =>
                                    _filters.minLast30DaysPurchase =
                                        v?.toDouble(),
                              ),
                          onMaxChanged:
                              (v) => setState(
                                () =>
                                    _filters.maxLast30DaysPurchase =
                                        v?.toDouble(),
                              ),
                        ),
                      ],
                    ),
                  ),
                  // 5 — Assignment
                  FilterSectionCard(
                    icon: Icons.map_rounded,
                    iconColor: kRose,
                    title: 'Assignment',
                    subtitle: 'Cluster and sales team ownership',
                    activeCount: _filters.assignmentSectionCount,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LookupAutocompleteField(
                          label: 'Cluster',
                          hint: 'Search clusters...',
                          icon: Icons.location_on_rounded,
                          selected: _filters.clusterId,
                          loader: _loadClusters,
                          onChanged:
                              (v) => setState(() => _filters.clusterId = v),
                        ),
                        const SizedBox(height: 14),
                        LookupAutocompleteField(
                          label: 'Team',
                          hint: 'Search teams...',
                          icon: Icons.badge_rounded,
                          selected: _filters.teamId,
                          loader: _loadTeams,
                          onChanged: (v) => setState(() => _filters.teamId = v),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _buildGenerateButton(activeCount),
    );
  }

  Widget _buildHeader(int activeCount) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      decoration: const BoxDecoration(
        color: kWhite,
        border: Border(bottom: BorderSide(color: kBorder)),
      ),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => Navigator.maybePop(context),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: kInk,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sales Intelligence',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
                Text(
                  activeCount == 0
                      ? 'Apply filters to build your audience'
                      : '$activeCount filter${activeCount == 1 ? '' : 's'} applied',
                  style: const TextStyle(fontSize: 12, color: kInkLight),
                ),
              ],
            ),
          ),
          if (activeCount > 0)
            TextButton.icon(
              onPressed: _resetAll,
              icon: const Icon(Icons.refresh_rounded, size: 16, color: kDanger),
              label: const Text(
                'Reset',
                style: TextStyle(
                  color: kDanger,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGenerateButton(int activeCount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: MediaQuery.of(context).size.width - 40,
        height: 54,
        child: ElevatedButton(
          onPressed: _generating ? null : _generateReport,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: kWhite,
            disabledBackgroundColor: Colors.transparent,
            elevation: 6,
            shadowColor: kAccent.withOpacity(0.4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            padding: EdgeInsets.zero,
          ),
          child: Ink(
            decoration: BoxDecoration(
              gradient: kAccentGradient,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Container(
              alignment: Alignment.center,
              child:
                  _generating
                      ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: kWhite,
                        ),
                      )
                      : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.auto_awesome_rounded, size: 19),
                          const SizedBox(width: 10),
                          const Text(
                            'Generate Report',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                          if (activeCount > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: kWhite.withOpacity(0.22),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '$activeCount',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: kWhite,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
            ),
          ),
        ),
      ),
    );
  }
}

// Small dedicated numeric field used for single min-only values.
class _SimpleIntField extends StatefulWidget {
  final String hint;
  final String? prefix;
  final int? value;
  final ValueChanged<int?> onChanged;

  const _SimpleIntField({
    required this.hint,
    this.prefix,
    required this.value,
    required this.onChanged,
  });

  @override
  State<_SimpleIntField> createState() => _SimpleIntFieldState();
}

class _SimpleIntFieldState extends State<_SimpleIntField> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.value?.toString() ?? '',
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      keyboardType: TextInputType.number,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: kInk,
      ),
      decoration: kFieldDecoration(hint: widget.hint).copyWith(
        prefixText: widget.prefix,
        prefixStyle: const TextStyle(color: kInkLight, fontSize: 13),
      ),
      onChanged:
          (v) => widget.onChanged(v.trim().isEmpty ? null : int.tryParse(v)),
    );
  }
}
