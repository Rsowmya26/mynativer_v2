// lib/screens/smart_reach/smart_reach_filter_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// SMART REACH — FILTER SCREEN (screen 1 of 2)
//
// Full strict coverage of the Notification Audience API
// (get_notification_audience — GetNotificationAudience.php).
//
// Every filter field defined in the PDF is represented here, grouped into
// logical cards, with:
//   • correct vcon keys (validated against the PDF),
//   • correct enum values,
//   • client-side validation (date order, ranges, 40-id cap,
//     no_orders mutual exclusion, months_back XOR explicit dates),
//   • months_back / date_from / date_to exclusivity,
//   • notif_days / notif_date_from / notif_date_to exclusivity.
//
// Flow:
//   1. Sales head sets filters (Category & Product come first).
//   2. Taps the floating "Filter Customers" button.
//   3. SmartReachAudienceScreen opens and calls `get_notification_audience`
//      with the composed filters (SmartReachFilters.toVcon()).
//
// Request shape (ApiService.callApi adds redir + acon):
//   { "redir": {"for":"web","request":"get_notification_audience"},
//     "acon":  {employee_id, session_id},
//     "vcon":  {"action":"get_audience", ...filters, "page":N, "per_page":N} }
//
// Lookup APIs used (same contracts as the Sales Intelligence screen):
//   • get_product_category_list                  → category dropdown
//   • get_quick_store_product_list_pagination    → QS product dropdown
//   • get_cluster_list                           → cluster dropdown
//   • get_team                                   → team dropdown
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import 'smart_reach_report_screen.dart';

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 1 — DESIGN TOKENS
// ═══════════════════════════════════════════════════════════════════════════

class SR {
  SR._();
  static const Color white = Color(0xFFFFFFFF);
  static const Color bg = Color(0xFFF4F6FB);
  static const Color field = Color(0xFFF0F2F8);
  static const Color ink = Color(0xFF111318);
  static const Color inkSoft = Color(0xFF6B7280);
  static const Color inkFaint = Color(0xFFB0B8C8);
  static const Color border = Color(0xFFE4E8F0);

  static const Color accent = Color(0xFF3B6FFF);
  static const Color accentDeep = Color(0xFF6C4EFF);
  static const Color accentSoft = Color(0xFFEAEEFF);
  static const Color violet = Color(0xFF8B5CF6);

  static const Color success = Color(0xFF10B981);
  static const Color successSoft = Color(0xFFE7F9F1);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningSoft = Color(0xFFFEF3E2);
  static const Color danger = Color(0xFFEF4444);
  static const Color dangerSoft = Color(0xFFFDECEC);
  static const Color cyan = Color(0xFF06B6D4);
  static const Color rose = Color(0xFFF43F5E);
  static const Color amber = Color(0xFFD97706);
  static const Color teal = Color(0xFF0D9488);

  static const LinearGradient gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, violet],
  );

  static BoxShadow shadow({Color color = ink, double opacity = 0.06}) =>
      BoxShadow(
        color: color.withOpacity(opacity),
        blurRadius: 18,
        offset: const Offset(0, 6),
      );

  static InputDecoration input({
    required String hint,
    String? prefixText,
    IconData? icon,
  }) {
    OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide:
          c == Colors.transparent
              ? BorderSide.none
              : BorderSide(color: c, width: w),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: inkFaint, fontSize: 13),
      prefixText: prefixText,
      prefixStyle: const TextStyle(color: inkSoft, fontSize: 13),
      prefixIcon: icon == null ? null : Icon(icon, size: 18, color: inkSoft),
      filled: true,
      fillColor: field,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: b(Colors.transparent, 0),
      enabledBorder: b(Colors.transparent, 0),
      focusedBorder: b(accent, 1.4),
    );
  }
}

/// What the Smart Reach flow is being used for.
/// Passed Dashboard → Filter screen → Audience (report) screen so every
/// step knows whether the sales head is composing a notification or a campaign.
class SrType {
  SrType._();
  static const String notification = 'notification';
  static const String campaign = 'campaign';

  static String label(String type) =>
      type == campaign ? 'Campaign' : 'Notification';
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 2 — MODELS
// ═══════════════════════════════════════════════════════════════════════════

class SrLookup {
  final String id;
  final String label;
  final String? subtitle;
  const SrLookup({required this.id, required this.label, this.subtitle});

  @override
  bool operator ==(Object other) => other is SrLookup && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

typedef SrLoader =
    Future<(List<SrLookup>, bool)> Function(String search, int page);

/// Structured bought-together config (PDF §5.6).
class SrBoughtTogether {
  List<SrLookup> products = []; // at least 2
  String signal = 'same_order'; // same_order | same_day | 3_days | 7_days
  int minFrequency = 1; // >= 1
  String match = 'any'; // any | all

  bool get isActive => products.length >= 2;

  Map<String, dynamic> toJson() => {
    'product_id': products.map((e) => e.id).toList(),
    'signal': signal,
    'min_frequency': minFrequency,
    'match': match,
  };

  SrBoughtTogether clone() =>
      SrBoughtTogether()
        ..products = List.of(products)
        ..signal = signal
        ..minFrequency = minFrequency
        ..match = match;

  void reset() {
    products.clear();
    signal = 'same_order';
    minFrequency = 1;
    match = 'any';
  }
}

/// Everything selectable on the Smart Reach filter screen.
/// Field names / enums follow the PDF strictly.
class SmartReachFilters {
  // ── §4 action (overridable; default get_audience) ──────────────────────
  String action =
      'get_audience'; // get_audience | count_audience | get_audience_ids | explain_filter

  // ── §5.1 What was bought ───────────────────────────────────────────────
  String?
  categoryType; // all | milk | non_milk | specific | combo  (null = omit)
  List<SrLookup> productCategories = []; // → product_category_id
  List<SrLookup> qsProducts = []; // → qs_product_id
  List<SrLookup> productVariants = []; // → product_id
  Set<String> customerType = {}; // regular | combo | package
  // stock_out_product_ids intentionally omitted from UI (comes from stock API)

  // ── §5.2 Bought / Not bought ───────────────────────────────────────────
  String purchaseStatus = 'bought'; // bought | not_bought
  String matchMode = 'any'; // any | all
  String?
  purchaseStatusMode; // any | all (overrides match_mode for purchase_status only)

  // Explicit bought / not-bought lists (separate from §5.1 selections)
  List<SrLookup> productBought = [];
  List<SrLookup> productNotBought = [];
  List<SrLookup> categoryBought = [];
  List<SrLookup> categoryNotBought = [];
  String productBoughtMode = 'any';
  String productNotBoughtMode = 'any';
  String categoryBoughtMode = 'any';
  String categoryNotBoughtMode = 'any';
  DateTime? boughtDateFrom;
  DateTime? boughtDateTo;
  DateTime? notBoughtDateFrom;
  DateTime? notBoughtDateTo;

  // ── Date window (§4) ───────────────────────────────────────────────────
  int? monthsBack = 3;
  DateTime? dateFrom;
  DateTime? dateTo;

  // ── §5.3 When (days) ───────────────────────────────────────────────────
  Set<String> orderDayPattern =
      {}; // sunday | saturday | weekend | weekday | month_start | month_end
  Set<String> dayOfWeek =
      {}; // "1".."7" (1 = Sunday) — also accepts names on server
  Set<String> dayOfMonth = {}; // "1".."31"

  // ── §5.4 How often / how recently ──────────────────────────────────────
  Set<String> purchaseFrequency = {}; // daily | weekly | monthly | occasionally
  int? daysSincePurchase;
  int? minDaysSincePurchase;
  DateTime? lastPurchaseDateFrom;
  DateTime? lastPurchaseDateTo;
  DateTime? firstPurchaseDateFrom;
  DateTime? firstPurchaseDateTo;
  bool newCustomer = false;
  int? newCustomerDays;
  bool repeatCustomer = false;
  String? frequencyTrend; // increasing | decreasing
  String? spendTrend; // increasing | decreasing
  int? trendDays;
  double? minChangePct;
  bool reorderDue = false;
  int? minPurchaseDays;

  // ── §5.5 How much ──────────────────────────────────────────────────────
  int? minOrderCount;
  int? maxOrderCount;
  double? minAov;
  double? maxAov;
  double? minPurchaseValue;
  double? maxPurchaseValue;
  double? minLtv;
  double? maxLtv;
  double? minLast30DaysPurchase;
  double? maxLast30DaysPurchase;
  double? minTotalPurchase;
  double? maxTotalPurchase;
  double? minArpu;
  double? maxArpu;
  String? quantityOperator; // gt | gte | lt | lte | eq
  double? quantityValue;
  int? minCategoryCount;
  int? maxCategoryCount;

  // ── §5.6 Bought together ───────────────────────────────────────────────
  SrBoughtTogether boughtTogether = SrBoughtTogether();

  // ── §5.7 Customer profile (CRM) ────────────────────────────────────────
  Set<String> customerGroup = {}; // "1" Premium, "2" Elite, "3" Starter
  List<SrLookup> clusters = [];
  List<SrLookup> teams = [];
  String? customerStatus; // active | inactive
  String userType = 'all_users'; // all_users | app_installed | app_target
  bool appOrdersOnly = false;
  int? subscriptionEndingInDays;

  // ── §5.8 App activity / no orders ──────────────────────────────────────
  int? appInactiveDays;
  int? appOpenedWithinDays;
  bool noOrders = false;
  int? noOrdersInDays;

  // ── §5.9 Notification engagement ───────────────────────────────────────
  String? notifOpenStatus; // opened | not_opened
  double? minOpenRate;
  double? maxOpenRate;
  int? minNotifReceived;
  int? maxNotifReceived;
  int? notifDays;
  DateTime? notifDateFrom;
  DateTime? notifDateTo;
  List<SrLookup> uniqueNotificationIds = []; // BATCH... ids
  List<SrLookup> notifProductIds = []; // SPU... / OFR... ids

  // ── Derived helpers ────────────────────────────────────────────────────
  static String fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Display format used on screen, e.g. "23 Nov 26" (API still gets yyyy-MM-dd).
  static String fmtDisplay(DateTime d) {
    const m = [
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
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} $yy';
  }

  bool get hasCustomRange => dateFrom != null || dateTo != null;
  bool get hasAnyNoOrdersFilter => noOrders || noOrdersInDays != null;

  bool get hasPurchaseFilter =>
      categoryType != null ||
      productCategories.isNotEmpty ||
      qsProducts.isNotEmpty ||
      productVariants.isNotEmpty ||
      customerType.isNotEmpty ||
      productBought.isNotEmpty ||
      productNotBought.isNotEmpty ||
      categoryBought.isNotEmpty ||
      categoryNotBought.isNotEmpty ||
      boughtTogether.isActive ||
      purchaseFrequency.isNotEmpty ||
      daysSincePurchase != null ||
      minDaysSincePurchase != null ||
      lastPurchaseDateFrom != null ||
      lastPurchaseDateTo != null ||
      firstPurchaseDateFrom != null ||
      firstPurchaseDateTo != null ||
      newCustomer ||
      repeatCustomer ||
      frequencyTrend != null ||
      spendTrend != null ||
      reorderDue ||
      minOrderCount != null ||
      maxOrderCount != null ||
      minAov != null ||
      maxAov != null ||
      minPurchaseValue != null ||
      maxPurchaseValue != null ||
      minLtv != null ||
      maxLtv != null ||
      minLast30DaysPurchase != null ||
      maxLast30DaysPurchase != null ||
      minTotalPurchase != null ||
      maxTotalPurchase != null ||
      minArpu != null ||
      maxArpu != null ||
      quantityOperator != null ||
      minCategoryCount != null ||
      maxCategoryCount != null ||
      orderDayPattern.isNotEmpty ||
      dayOfWeek.isNotEmpty ||
      dayOfMonth.isNotEmpty;

  int get boughtNotBoughtIdCount =>
      qsProducts.length +
      productVariants.length +
      productCategories.length +
      productBought.length +
      productNotBought.length +
      categoryBought.length +
      categoryNotBought.length +
      (boughtTogether.isActive ? boughtTogether.products.length : 0);

  // ── badge counts per card ──────────────────────────────────────────────
  int get productCount =>
      (categoryType != null ? 1 : 0) +
      productCategories.length +
      qsProducts.length +
      productVariants.length +
      customerType.length;

  int get boughtNotBoughtCount =>
      (productBought.isNotEmpty ? 1 : 0) +
      (productNotBought.isNotEmpty ? 1 : 0) +
      (categoryBought.isNotEmpty ? 1 : 0) +
      (categoryNotBought.isNotEmpty ? 1 : 0) +
      (boughtDateFrom != null || boughtDateTo != null ? 1 : 0) +
      (notBoughtDateFrom != null || notBoughtDateTo != null ? 1 : 0) +
      (boughtTogether.isActive ? 1 : 0);

  int get windowCount => hasCustomRange ? 1 : (monthsBack != 3 ? 1 : 0);

  int get whenCount =>
      orderDayPattern.length + dayOfWeek.length + dayOfMonth.length;

  int get frequencyCount =>
      purchaseFrequency.length +
      (daysSincePurchase != null ? 1 : 0) +
      (minDaysSincePurchase != null ? 1 : 0) +
      (lastPurchaseDateFrom != null || lastPurchaseDateTo != null ? 1 : 0) +
      (firstPurchaseDateFrom != null || firstPurchaseDateTo != null ? 1 : 0) +
      (newCustomer ? 1 : 0) +
      (newCustomerDays != null ? 1 : 0) +
      (repeatCustomer ? 1 : 0) +
      (frequencyTrend != null ? 1 : 0) +
      (spendTrend != null ? 1 : 0) +
      (minChangePct != null ? 1 : 0) +
      (reorderDue ? 1 : 0) +
      (minPurchaseDays != null ? 1 : 0) +
      (subscriptionEndingInDays != null ? 1 : 0);

  int get valueCount =>
      (minOrderCount != null || maxOrderCount != null ? 1 : 0) +
      (minAov != null || maxAov != null ? 1 : 0) +
      (minPurchaseValue != null || maxPurchaseValue != null ? 1 : 0) +
      (minLtv != null || maxLtv != null ? 1 : 0) +
      (minLast30DaysPurchase != null || maxLast30DaysPurchase != null ? 1 : 0) +
      (minTotalPurchase != null || maxTotalPurchase != null ? 1 : 0) +
      (minArpu != null || maxArpu != null ? 1 : 0) +
      (quantityOperator != null ? 1 : 0) +
      (minCategoryCount != null || maxCategoryCount != null ? 1 : 0);

  int get profileCount =>
      customerGroup.length +
      (customerStatus != null ? 1 : 0) +
      (userType != 'all_users' ? 1 : 0) +
      (appOrdersOnly ? 1 : 0) +
      (appInactiveDays != null ? 1 : 0) +
      (appOpenedWithinDays != null ? 1 : 0) +
      (noOrders ? 1 : 0) +
      (noOrdersInDays != null ? 1 : 0);

  int get notifCount =>
      (notifOpenStatus != null ? 1 : 0) +
      (minOpenRate != null || maxOpenRate != null ? 1 : 0) +
      (minNotifReceived != null || maxNotifReceived != null ? 1 : 0) +
      (notifDays != null ? 1 : 0) +
      (notifDateFrom != null || notifDateTo != null ? 1 : 0) +
      (uniqueNotificationIds.isNotEmpty ? 1 : 0) +
      (notifProductIds.isNotEmpty ? 1 : 0);

  int get assignmentCount => clusters.length + teams.length;

  int get matchCount =>
      (matchMode != 'any' ? 1 : 0) + (purchaseStatusMode != null ? 1 : 0);

  int get totalCount =>
      productCount +
      boughtNotBoughtCount +
      windowCount +
      whenCount +
      frequencyCount +
      valueCount +
      profileCount +
      notifCount +
      assignmentCount +
      matchCount;

  // ── clone / reset ──────────────────────────────────────────────────────
  SmartReachFilters clone() =>
      SmartReachFilters()
        ..action = action
        ..categoryType = categoryType
        ..productCategories = List.of(productCategories)
        ..qsProducts = List.of(qsProducts)
        ..productVariants = List.of(productVariants)
        ..customerType = Set.of(customerType)
        ..purchaseStatus = purchaseStatus
        ..matchMode = matchMode
        ..purchaseStatusMode = purchaseStatusMode
        ..productBought = List.of(productBought)
        ..productNotBought = List.of(productNotBought)
        ..categoryBought = List.of(categoryBought)
        ..categoryNotBought = List.of(categoryNotBought)
        ..productBoughtMode = productBoughtMode
        ..productNotBoughtMode = productNotBoughtMode
        ..categoryBoughtMode = categoryBoughtMode
        ..categoryNotBoughtMode = categoryNotBoughtMode
        ..boughtDateFrom = boughtDateFrom
        ..boughtDateTo = boughtDateTo
        ..notBoughtDateFrom = notBoughtDateFrom
        ..notBoughtDateTo = notBoughtDateTo
        ..monthsBack = monthsBack
        ..dateFrom = dateFrom
        ..dateTo = dateTo
        ..orderDayPattern = Set.of(orderDayPattern)
        ..dayOfWeek = Set.of(dayOfWeek)
        ..dayOfMonth = Set.of(dayOfMonth)
        ..purchaseFrequency = Set.of(purchaseFrequency)
        ..daysSincePurchase = daysSincePurchase
        ..minDaysSincePurchase = minDaysSincePurchase
        ..lastPurchaseDateFrom = lastPurchaseDateFrom
        ..lastPurchaseDateTo = lastPurchaseDateTo
        ..firstPurchaseDateFrom = firstPurchaseDateFrom
        ..firstPurchaseDateTo = firstPurchaseDateTo
        ..newCustomer = newCustomer
        ..newCustomerDays = newCustomerDays
        ..repeatCustomer = repeatCustomer
        ..frequencyTrend = frequencyTrend
        ..spendTrend = spendTrend
        ..trendDays = trendDays
        ..minChangePct = minChangePct
        ..reorderDue = reorderDue
        ..minPurchaseDays = minPurchaseDays
        ..minOrderCount = minOrderCount
        ..maxOrderCount = maxOrderCount
        ..minAov = minAov
        ..maxAov = maxAov
        ..minPurchaseValue = minPurchaseValue
        ..maxPurchaseValue = maxPurchaseValue
        ..minLtv = minLtv
        ..maxLtv = maxLtv
        ..minLast30DaysPurchase = minLast30DaysPurchase
        ..maxLast30DaysPurchase = maxLast30DaysPurchase
        ..minTotalPurchase = minTotalPurchase
        ..maxTotalPurchase = maxTotalPurchase
        ..minArpu = minArpu
        ..maxArpu = maxArpu
        ..quantityOperator = quantityOperator
        ..quantityValue = quantityValue
        ..minCategoryCount = minCategoryCount
        ..maxCategoryCount = maxCategoryCount
        ..boughtTogether = boughtTogether.clone()
        ..customerGroup = Set.of(customerGroup)
        ..clusters = List.of(clusters)
        ..teams = List.of(teams)
        ..customerStatus = customerStatus
        ..userType = userType
        ..appOrdersOnly = appOrdersOnly
        ..subscriptionEndingInDays = subscriptionEndingInDays
        ..appInactiveDays = appInactiveDays
        ..appOpenedWithinDays = appOpenedWithinDays
        ..noOrders = noOrders
        ..noOrdersInDays = noOrdersInDays
        ..notifOpenStatus = notifOpenStatus
        ..minOpenRate = minOpenRate
        ..maxOpenRate = maxOpenRate
        ..minNotifReceived = minNotifReceived
        ..maxNotifReceived = maxNotifReceived
        ..notifDays = notifDays
        ..notifDateFrom = notifDateFrom
        ..notifDateTo = notifDateTo
        ..uniqueNotificationIds = List.of(uniqueNotificationIds)
        ..notifProductIds = List.of(notifProductIds);

  void reset() {
    action = 'get_audience';
    categoryType = null;
    productCategories.clear();
    qsProducts.clear();
    productVariants.clear();
    customerType.clear();
    purchaseStatus = 'bought';
    matchMode = 'any';
    purchaseStatusMode = null;
    productBought.clear();
    productNotBought.clear();
    categoryBought.clear();
    categoryNotBought.clear();
    productBoughtMode = 'any';
    productNotBoughtMode = 'any';
    categoryBoughtMode = 'any';
    categoryNotBoughtMode = 'any';
    boughtDateFrom = null;
    boughtDateTo = null;
    notBoughtDateFrom = null;
    notBoughtDateTo = null;
    monthsBack = 3;
    dateFrom = null;
    dateTo = null;
    orderDayPattern.clear();
    dayOfWeek.clear();
    dayOfMonth.clear();
    purchaseFrequency.clear();
    daysSincePurchase = null;
    minDaysSincePurchase = null;
    lastPurchaseDateFrom = null;
    lastPurchaseDateTo = null;
    firstPurchaseDateFrom = null;
    firstPurchaseDateTo = null;
    newCustomer = false;
    newCustomerDays = null;
    repeatCustomer = false;
    frequencyTrend = null;
    spendTrend = null;
    trendDays = null;
    minChangePct = null;
    reorderDue = false;
    minPurchaseDays = null;
    minOrderCount = null;
    maxOrderCount = null;
    minAov = null;
    maxAov = null;
    minPurchaseValue = null;
    maxPurchaseValue = null;
    minLtv = null;
    maxLtv = null;
    minLast30DaysPurchase = null;
    maxLast30DaysPurchase = null;
    minTotalPurchase = null;
    maxTotalPurchase = null;
    minArpu = null;
    maxArpu = null;
    quantityOperator = null;
    quantityValue = null;
    minCategoryCount = null;
    maxCategoryCount = null;
    boughtTogether.reset();
    customerGroup.clear();
    clusters.clear();
    teams.clear();
    customerStatus = null;
    userType = 'all_users';
    appOrdersOnly = false;
    subscriptionEndingInDays = null;
    appInactiveDays = null;
    appOpenedWithinDays = null;
    noOrders = false;
    noOrdersInDays = null;
    notifOpenStatus = null;
    minOpenRate = null;
    maxOpenRate = null;
    minNotifReceived = null;
    maxNotifReceived = null;
    notifDays = null;
    notifDateFrom = null;
    notifDateTo = null;
    uniqueNotificationIds.clear();
    notifProductIds.clear();
  }

  /// Validates the filter set. Returns an error string, or null if OK.
  String? validate() {
    if (dateFrom != null && dateTo != null && dateFrom!.isAfter(dateTo!)) {
      return 'date_from is after date_to';
    }
    if (boughtDateFrom != null &&
        boughtDateTo != null &&
        boughtDateFrom!.isAfter(boughtDateTo!)) {
      return 'bought_date_from is after bought_date_to';
    }
    if (notBoughtDateFrom != null &&
        notBoughtDateTo != null &&
        notBoughtDateFrom!.isAfter(notBoughtDateTo!)) {
      return 'not_bought_date_from is after not_bought_date_to';
    }
    if (lastPurchaseDateFrom != null &&
        lastPurchaseDateTo != null &&
        lastPurchaseDateFrom!.isAfter(lastPurchaseDateTo!)) {
      return 'last_purchase_date_from is after last_purchase_date_to';
    }
    if (firstPurchaseDateFrom != null &&
        firstPurchaseDateTo != null &&
        firstPurchaseDateFrom!.isAfter(firstPurchaseDateTo!)) {
      return 'first_purchase_date_from is after first_purchase_date_to';
    }
    if (notifDateFrom != null &&
        notifDateTo != null &&
        notifDateFrom!.isAfter(notifDateTo!)) {
      return 'notif_date_from is after notif_date_to';
    }
    if (monthsBack != null && (monthsBack! < 1 || monthsBack! > 60)) {
      return 'months_back must be between 1 and 60';
    }
    if (minOpenRate != null && (minOpenRate! < 0 || minOpenRate! > 100)) {
      return 'min_open_rate must be between 0 and 100';
    }
    if (maxOpenRate != null && (maxOpenRate! < 0 || maxOpenRate! > 100)) {
      return 'max_open_rate must be between 0 and 100';
    }
    if (minOpenRate != null &&
        maxOpenRate != null &&
        minOpenRate! > maxOpenRate!) {
      return 'min_open_rate is greater than max_open_rate';
    }
    if (maxNotifReceived != null &&
        (maxNotifReceived! < 1 || maxNotifReceived! > 100000)) {
      return 'max_notif_received must be between 1 and 100000';
    }
    if (trendDays != null && (trendDays! < 1 || trendDays! > 180)) {
      return 'trend_days must be between 1 and 180';
    }
    if (minPurchaseDays != null && minPurchaseDays! < 2) {
      return 'min_purchase_days must be 2 or more';
    }
    if (minDaysSincePurchase != null &&
        (minDaysSincePurchase! < 0 || minDaysSincePurchase! > 3650)) {
      return 'min_days_since_purchase must be between 0 and 3650';
    }
    if (daysSincePurchase != null &&
        (daysSincePurchase! < 0 || daysSincePurchase! > 3650)) {
      return 'days_since_purchase must be between 0 and 3650';
    }
    if (appInactiveDays != null &&
        (appInactiveDays! < 1 || appInactiveDays! > 3650)) {
      return 'app_inactive_days must be between 1 and 3650';
    }
    if (appOpenedWithinDays != null &&
        (appOpenedWithinDays! < 0 || appOpenedWithinDays! > 3650)) {
      return 'app_opened_within_days must be between 0 and 3650';
    }
    if (noOrdersInDays != null &&
        (noOrdersInDays! < 1 || noOrdersInDays! > 3650)) {
      return 'no_orders_in_days must be between 1 and 3650';
    }
    if (quantityOperator != null && quantityValue == null) {
      return 'quantity_value is required with quantity_operator';
    }
    if (boughtTogether.isActive && boughtTogether.minFrequency < 1) {
      return 'bought_together.min_frequency must be at least 1';
    }
    if (boughtNotBoughtIdCount > 40) {
      return 'Total ids across bought / not-bought lists must be 40 or fewer '
          '(currently $boughtNotBoughtIdCount)';
    }
    // Mutually exclusive window specs
    if (hasCustomRange && monthsBack != null && !hasCustomRange) {
      // unreachable; kept for clarity
    }
    // no_orders cannot combine with purchase filters (PDF §5.8)
    if (hasAnyNoOrdersFilter && hasPurchaseFilter) {
      return 'no_orders / no_orders_in_days cannot be combined with purchase filters';
    }
    return null;
  }

  /// Builds the `vcon` for `get_notification_audience`.
  /// Only filters the user actually set are included.
  Map<String, dynamic> toVcon({int page = 1, int perPage = 50}) {
    final v = <String, dynamic>{'action': action};

    // §5.1 What was bought
    if (categoryType != null) v['category_type'] = categoryType;
    if (productCategories.isNotEmpty) {
      v['product_category_id'] = productCategories.map((e) => e.id).toList();
    }
    if (qsProducts.isNotEmpty)
      v['qs_product_id'] = qsProducts.map((e) => e.id).toList();
    if (productVariants.isNotEmpty) {
      v['product_id'] = productVariants.map((e) => e.id).toList();
    }
    if (customerType.isNotEmpty) v['customer_type'] = customerType.toList();

    // §5.2 Bought / Not bought
    if (productCategories.isNotEmpty ||
        qsProducts.isNotEmpty ||
        productVariants.isNotEmpty ||
        customerType.isNotEmpty) {
      v['purchase_status'] = purchaseStatus;
      v['match_mode'] = matchMode;
      if (purchaseStatusMode != null)
        v['purchase_status_mode'] = purchaseStatusMode;
    }
    if (productBought.isNotEmpty) {
      v['product_bought'] = productBought.map((e) => e.id).toList();
      v['product_bought_mode'] = productBoughtMode;
    }
    if (productNotBought.isNotEmpty) {
      v['product_not_bought'] = productNotBought.map((e) => e.id).toList();
      v['product_not_bought_mode'] = productNotBoughtMode;
    }
    if (categoryBought.isNotEmpty) {
      v['category_bought'] = categoryBought.map((e) => e.id).toList();
      v['category_bought_mode'] = categoryBoughtMode;
    }
    if (categoryNotBought.isNotEmpty) {
      v['category_not_bought'] = categoryNotBought.map((e) => e.id).toList();
      v['category_not_bought_mode'] = categoryNotBoughtMode;
    }
    if (boughtDateFrom != null)
      v['bought_date_from'] = fmtDate(boughtDateFrom!);
    if (boughtDateTo != null) v['bought_date_to'] = fmtDate(boughtDateTo!);
    if (notBoughtDateFrom != null) {
      v['not_bought_date_from'] = fmtDate(notBoughtDateFrom!);
    }
    if (notBoughtDateTo != null)
      v['not_bought_date_to'] = fmtDate(notBoughtDateTo!);

    // Date window — months_back XOR explicit range
    if (hasCustomRange) {
      if (dateFrom != null) v['date_from'] = fmtDate(dateFrom!);
      if (dateTo != null) v['date_to'] = fmtDate(dateTo!);
    } else if (monthsBack != null) {
      v['months_back'] = monthsBack;
    }

    // §5.3 When
    if (orderDayPattern.isNotEmpty) {
      v['order_day_pattern'] = orderDayPattern.toList();
    }
    if (dayOfWeek.isNotEmpty) v['day_of_week'] = dayOfWeek.toList();
    if (dayOfMonth.isNotEmpty) v['day_of_month'] = dayOfMonth.toList();

    // §5.4 How often / how recently
    if (purchaseFrequency.isNotEmpty) {
      v['purchase_frequency'] = purchaseFrequency.toList();
    }
    if (daysSincePurchase != null) v['days_since_purchase'] = daysSincePurchase;
    if (minDaysSincePurchase != null) {
      v['min_days_since_purchase'] = minDaysSincePurchase;
    }
    if (lastPurchaseDateFrom != null) {
      v['last_purchase_date_from'] = fmtDate(lastPurchaseDateFrom!);
    }
    if (lastPurchaseDateTo != null) {
      v['last_purchase_date_to'] = fmtDate(lastPurchaseDateTo!);
    }
    if (firstPurchaseDateFrom != null) {
      v['first_purchase_date_from'] = fmtDate(firstPurchaseDateFrom!);
    }
    if (firstPurchaseDateTo != null) {
      v['first_purchase_date_to'] = fmtDate(firstPurchaseDateTo!);
    }
    if (newCustomer || newCustomerDays != null) v['new_customer'] = true;
    if (newCustomerDays != null) v['new_customer_days'] = newCustomerDays;
    if (repeatCustomer) v['repeat_customer'] = true;
    if (frequencyTrend != null) v['frequency_trend'] = frequencyTrend;
    if (spendTrend != null) v['spend_trend'] = spendTrend;
    if (trendDays != null) v['trend_days'] = trendDays;
    if (minChangePct != null) v['min_change_pct'] = minChangePct;
    if (reorderDue || minPurchaseDays != null) v['reorder_due'] = true;
    if (minPurchaseDays != null) v['min_purchase_days'] = minPurchaseDays;

    // §5.5 How much
    if (minOrderCount != null) v['min_order_count'] = minOrderCount;
    if (maxOrderCount != null) v['max_order_count'] = maxOrderCount;
    if (minAov != null) v['min_aov'] = minAov;
    if (maxAov != null) v['max_aov'] = maxAov;
    if (minPurchaseValue != null) v['min_purchase_value'] = minPurchaseValue;
    if (maxPurchaseValue != null) v['max_purchase_value'] = maxPurchaseValue;
    if (minLtv != null) v['min_ltv'] = minLtv;
    if (maxLtv != null) v['max_ltv'] = maxLtv;
    if (minLast30DaysPurchase != null) {
      v['min_last_30_days_purchase'] = minLast30DaysPurchase;
    }
    if (maxLast30DaysPurchase != null) {
      v['max_last_30_days_purchase'] = maxLast30DaysPurchase;
    }
    if (minTotalPurchase != null) v['min_total_purchase'] = minTotalPurchase;
    if (maxTotalPurchase != null) v['max_total_purchase'] = maxTotalPurchase;
    if (minArpu != null) v['min_arpu'] = minArpu;
    if (maxArpu != null) v['max_arpu'] = maxArpu;
    if (quantityOperator != null) v['quantity_operator'] = quantityOperator;
    if (quantityValue != null) v['quantity_value'] = quantityValue;
    if (minCategoryCount != null) v['min_category_count'] = minCategoryCount;
    if (maxCategoryCount != null) v['max_category_count'] = maxCategoryCount;

    // §5.6 Bought together
    if (boughtTogether.isActive) {
      v['bought_together'] = boughtTogether.toJson();
    }

    // §5.7 Customer profile
    if (customerGroup.isNotEmpty) v['customer_group'] = customerGroup.toList();
    if (clusters.isNotEmpty)
      v['cluster_id'] = clusters.map((e) => e.id).toList();
    if (teams.isNotEmpty) v['team_id'] = teams.map((e) => e.id).toList();
    if (customerStatus != null) v['customer_status'] = customerStatus;
    if (userType != 'all_users') v['user_type'] = userType;
    if (appOrdersOnly) v['app_orders_only'] = true;
    if (subscriptionEndingInDays != null) {
      v['subscription_ending_in_days'] = subscriptionEndingInDays;
    }

    // §5.8 App activity / no orders
    if (appInactiveDays != null) v['app_inactive_days'] = appInactiveDays;
    if (appOpenedWithinDays != null) {
      v['app_opened_within_days'] = appOpenedWithinDays;
    }
    if (noOrders) v['no_orders'] = true;
    if (noOrdersInDays != null) v['no_orders_in_days'] = noOrdersInDays;

    // §5.9 Notification engagement
    if (notifOpenStatus != null) v['notif_open_status'] = notifOpenStatus;
    if (minOpenRate != null) v['min_open_rate'] = minOpenRate;
    if (maxOpenRate != null) v['max_open_rate'] = maxOpenRate;
    if (minNotifReceived != null) v['min_notif_received'] = minNotifReceived;
    if (maxNotifReceived != null) v['max_notif_received'] = maxNotifReceived;
    if (notifDays != null) v['notif_days'] = notifDays;
    if (notifDateFrom != null) v['notif_date_from'] = fmtDate(notifDateFrom!);
    if (notifDateTo != null) v['notif_date_to'] = fmtDate(notifDateTo!);
    if (uniqueNotificationIds.isNotEmpty) {
      v['unique_notification_id'] =
          uniqueNotificationIds.map((e) => e.id).toList();
    }
    if (notifProductIds.isNotEmpty) {
      v['notif_product_id'] = notifProductIds.map((e) => e.id).toList();
    }

    // §4 paging — cap per_page as per PDF (200 default, 1000 for ids)
    final cap = action == 'get_audience_ids' ? 1000 : 200;
    v['page'] = page;
    v['per_page'] = perPage > cap ? cap : perPage;
    return v;
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 3 — REUSABLE WIDGETS
// ═══════════════════════════════════════════════════════════════════════════

class SrSectionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final int count;
  final Widget child;

  const SrSectionCard({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.count,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: SR.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: SR.border),
        boxShadow: [SR.shadow(opacity: 0.03)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 20),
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
                          fontWeight: FontWeight.w800,
                          color: SR.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: SR.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                if (count > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      gradient: SR.gradient,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        color: SR.white,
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

class SrLabel extends StatelessWidget {
  final String text;
  const SrLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 5, top: 0),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: SR.inkSoft,
      ),
    ),
  );
}

class SrDivider extends StatelessWidget {
  final double gap;
  const SrDivider({super.key, this.gap = 10});
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: gap),
    child: const Divider(height: 1, color: SR.border),
  );
}

class SrPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const SrPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.color = SR.accent,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : SR.field,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 1.3,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: selected ? color : SR.inkSoft),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? color : SR.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SrOption {
  final String value;
  final String label;
  final IconData? icon;
  final Color color;
  const SrOption(this.value, this.label, {this.icon, this.color = SR.accent});
}

class SrSingleSelect extends StatelessWidget {
  final List<SrOption> options;
  final String? value;
  final bool allowClear;
  final ValueChanged<String?> onChanged;

  const SrSingleSelect({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.allowClear = true,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          SrPill(
            label: o.label,
            icon: o.icon,
            color: o.color,
            selected: value == o.value,
            onTap: () {
              if (value == o.value) {
                if (allowClear) onChanged(null);
              } else {
                onChanged(o.value);
              }
            },
          ),
      ],
    );
  }
}

class SrMultiSelect extends StatelessWidget {
  final List<SrOption> options;
  final Set<String> values;
  final ValueChanged<Set<String>> onChanged;

  const SrMultiSelect({
    super.key,
    required this.options,
    required this.values,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          SrPill(
            label: o.label,
            icon: o.icon,
            color: o.color,
            selected: values.contains(o.value),
            onTap: () {
              final next = Set<String>.of(values);
              next.contains(o.value) ? next.remove(o.value) : next.add(o.value);
              onChanged(next);
            },
          ),
      ],
    );
  }
}

class SrNumField extends StatefulWidget {
  final String hint;
  final String? prefix;
  final num? value;
  final bool isInt;
  final ValueChanged<num?> onChanged;
  final bool enabled;

  const SrNumField({
    super.key,
    required this.hint,
    required this.value,
    required this.onChanged,
    this.prefix,
    this.isInt = true,
    this.enabled = true,
  });

  @override
  State<SrNumField> createState() => _SrNumFieldState();
}

class _SrNumFieldState extends State<SrNumField> {
  late final TextEditingController _c = TextEditingController(
    text:
        widget.value == null
            ? ''
            : (widget.isInt
                ? widget.value!.toInt().toString()
                : widget.value.toString()),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _c,
      enabled: widget.enabled,
      keyboardType: TextInputType.numberWithOptions(
        decimal: !widget.isInt,
        signed: true,
      ),
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: SR.ink,
      ),
      decoration: SR.input(hint: widget.hint, prefixText: widget.prefix),
      onChanged: (t) {
        final s = t.trim();
        if (s.isEmpty) return widget.onChanged(null);
        widget.onChanged(widget.isInt ? int.tryParse(s) : double.tryParse(s));
      },
    );
  }
}

class SrRangeRow extends StatelessWidget {
  final String label;
  final String? prefix;
  final bool isInt;
  final num? min;
  final num? max;
  final ValueChanged<num?> onMin;
  final ValueChanged<num?> onMax;
  final bool enabled;

  const SrRangeRow({
    super.key,
    required this.label,
    required this.min,
    required this.max,
    required this.onMin,
    required this.onMax,
    this.prefix,
    this.isInt = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SrLabel(label),
        Row(
          children: [
            Expanded(
              child: SrNumField(
                hint: 'Min',
                prefix: prefix,
                isInt: isInt,
                value: min,
                onChanged: onMin,
                enabled: enabled,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '–',
                style: TextStyle(color: SR.inkSoft, fontSize: 16),
              ),
            ),
            Expanded(
              child: SrNumField(
                hint: 'Max',
                prefix: prefix,
                isInt: isInt,
                value: max,
                onChanged: onMax,
                enabled: enabled,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class SrDateChip extends StatelessWidget {
  final String hint;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? first;
  final DateTime? last;
  final bool enabled;

  const SrDateChip({
    super.key,
    required this.hint,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
    this.enabled = true,
  });

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? now,
      firstDate: first ?? DateTime(2022),
      lastDate: last ?? DateTime(now.year + 1),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: SR.accent,
                onSurface: SR.ink,
              ),
            ),
            child: child!,
          ),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final has = value != null;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: enabled ? () => _pick(context) : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            color: has ? SR.accentSoft : SR.field,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: has ? SR.accent.withOpacity(0.5) : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_rounded,
                size: 15,
                color: has ? SR.accent : SR.inkSoft,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  has ? SmartReachFilters.fmtDisplay(value!) : hint,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: has ? FontWeight.w800 : FontWeight.w500,
                    color: has ? SR.accent : SR.inkFaint,
                  ),
                ),
              ),
              if (has)
                InkWell(
                  onTap: enabled ? () => onChanged(null) : null,
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: SR.inkSoft,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class SrLookupField extends StatelessWidget {
  final String label;
  final String hint;
  final IconData icon;
  final Color color;
  final List<SrLookup> selected;
  final SrLoader loader;
  final ValueChanged<List<SrLookup>> onChanged;
  final bool enabled;
  final Widget? trailing; // shown at the end of the label row

  const SrLookupField({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.selected,
    required this.loader,
    required this.onChanged,
    this.color = SR.accent,
    this.enabled = true,
    this.trailing,
  });

  Future<void> _open(BuildContext context) async {
    final result = await showModalBottomSheet<List<SrLookup>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _SrLookupSheet(
            title: label,
            hint: hint,
            icon: icon,
            color: color,
            loader: loader,
            initial: selected,
          ),
    );
    if (result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: SrLabel(label)),
            if (trailing != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: trailing!,
              ),
          ],
        ),
        Opacity(
          opacity: enabled ? 1 : 0.55,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: enabled ? () => _open(context) : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: SR.field,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: SR.inkSoft),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      selected.isEmpty ? hint : '${selected.length} selected',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            selected.isEmpty
                                ? FontWeight.w500
                                : FontWeight.w700,
                        color: selected.isEmpty ? SR.inkFaint : SR.ink,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.unfold_more_rounded,
                    size: 20,
                    color: SR.inkSoft,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (selected.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in selected)
                Container(
                  padding: const EdgeInsets.only(
                    left: 12,
                    right: 6,
                    top: 6,
                    bottom: 6,
                  ),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: color.withOpacity(0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: Text(
                          s.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap:
                            enabled
                                ? () => onChanged(List.of(selected)..remove(s))
                                : null,
                        child: Icon(
                          Icons.cancel_rounded,
                          size: 17,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SrLookupSheet extends StatefulWidget {
  final String title;
  final String hint;
  final IconData icon;
  final Color color;
  final SrLoader loader;
  final List<SrLookup> initial;

  const _SrLookupSheet({
    required this.title,
    required this.hint,
    required this.icon,
    required this.color,
    required this.loader,
    required this.initial,
  });

  @override
  State<_SrLookupSheet> createState() => _SrLookupSheetState();
}

class _SrLookupSheetState extends State<_SrLookupSheet> {
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();
  late List<SrLookup> _picked = List.of(widget.initial);
  final List<SrLookup> _items = [];
  Timer? _debounce;
  int _page = 1;
  int _gen = 0;
  bool _hasMore = true;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 120 &&
          _hasMore &&
          !_loading &&
          !_loadingMore) {
        _load();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    final gen = ++_gen;
    if (reset) {
      setState(() {
        _page = 1;
        _items.clear();
        _hasMore = true;
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final (list, more) = await widget.loader(_search.text.trim(), _page);
      if (!mounted || gen != _gen) return;
      setState(() {
        _items.addAll(list);
        _hasMore = more;
        _page += 1;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _toggle(SrLookup item) {
    setState(() {
      _picked.contains(item) ? _picked.remove(item) : _picked.add(item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        height: h * 0.78,
        decoration: const BoxDecoration(
          color: SR.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: SR.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 6),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: widget.color.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(widget.icon, color: widget.color, size: 19),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: SR.ink,
                      ),
                    ),
                  ),
                  if (_picked.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(_picked.clear),
                      child: const Text(
                        'Clear',
                        style: TextStyle(
                          color: SR.danger,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: TextField(
                controller: _search,
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(
                    const Duration(milliseconds: 350),
                    () => _load(reset: true),
                  );
                },
                style: const TextStyle(fontSize: 14, color: SR.ink),
                decoration: SR.input(
                  hint: widget.hint,
                  icon: Icons.search_rounded,
                ),
              ),
            ),
            Expanded(child: _body()),
            Container(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                12 + MediaQuery.of(context).padding.bottom,
              ),
              decoration: const BoxDecoration(
                color: SR.white,
                border: Border(top: BorderSide(color: SR.border)),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: SR.gradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, _picked),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: SR.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      _picked.isEmpty
                          ? 'Done'
                          : 'Apply ${_picked.length} selected',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: SR.accent, strokeWidth: 2.6),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 36, color: SR.inkFaint),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: SR.inkSoft, fontSize: 13),
              ),
              TextButton(
                onPressed: () => _load(reset: true),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(
        child: Text(
          'No results found',
          style: TextStyle(color: SR.inkSoft, fontSize: 13),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      itemBuilder: (_, i) {
        if (i >= _items.length) {
          return const Padding(
            padding: EdgeInsets.all(14),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: SR.accent,
                ),
              ),
            ),
          );
        }
        final item = _items[i];
        final on = _picked.contains(item);
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _toggle(item),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: on ? widget.color.withOpacity(0.08) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                          color: SR.ink,
                        ),
                      ),
                      if (item.subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.subtitle!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: SR.inkSoft,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: on ? widget.color : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: on ? widget.color : SR.inkFaint,
                      width: 1.5,
                    ),
                  ),
                  child:
                      on
                          ? const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: SR.white,
                          )
                          : null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 4 — FILTER SCREEN
// ═══════════════════════════════════════════════════════════════════════════

class SmartReachFilterScreen extends StatefulWidget {
  /// 'notification' or 'campaign' (see [SrType]).
  final String currentType;
  const SmartReachFilterScreen({
    super.key,
    this.currentType = SrType.notification,
  });

  @override
  State<SmartReachFilterScreen> createState() => _SmartReachFilterScreenState();
}

class _SmartReachFilterScreenState extends State<SmartReachFilterScreen> {
  final ApiService _api = ApiService();
  final SmartReachFilters _f = SmartReachFilters();

  int _resetGen = 0;
  final ScrollController _scroll = ScrollController();
  final GlobalKey _noOrdersRowKey = GlobalKey();
  final GlobalKey _daysRowKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Runs [change] inside setState while keeping the widget behind [key] at
  /// the same place on screen. Clearing filters / showing the banner changes
  /// the height of the cards above, which would otherwise make the page jump.
  void _keepAnchor(GlobalKey key, VoidCallback change) {
    double? yOf() {
      final ro = key.currentContext?.findRenderObject();
      if (ro is RenderBox && ro.attached) {
        return ro.localToGlobal(Offset.zero).dy;
      }
      return null;
    }

    final before = yOf();
    setState(change);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final after = yOf();
      if (before == null || after == null || !_scroll.hasClients) return;
      final d = after - before;
      if (d.abs() > 0.5) {
        final target = (_scroll.offset + d).clamp(
          0.0,
          _scroll.position.maxScrollExtent,
        );
        _scroll.jumpTo(target.toDouble());
      }
    });
  }

  int _linkGen = 0; // rebuilds Min Purchase Days / New Customer Days fields

  // ── option lists ────────────────────────────────────────────────────────
  static const _groups = [
    SrOption(
      '1',
      'Premium',
      icon: Icons.workspace_premium_rounded,
      color: SR.amber,
    ),
    SrOption('2', 'Elite', icon: Icons.star_rounded, color: SR.accentDeep),
    SrOption('3', 'Starter', icon: Icons.emoji_objects_rounded, color: SR.cyan),
  ];
  static const _freqBands = [
    SrOption('daily', 'Daily', icon: Icons.today_rounded, color: SR.success),
    SrOption(
      'weekly',
      'Weekly',
      icon: Icons.date_range_rounded,
      color: SR.accent,
    ),
    SrOption(
      'monthly',
      'Monthly',
      icon: Icons.calendar_month_rounded,
      color: SR.violet,
    ),
    SrOption(
      'occasional',
      'Occasional',
      icon: Icons.hourglass_bottom_rounded,
      color: SR.amber,
    ),
  ];
  static const _customerTypes = [
    SrOption('regular', 'Regular'),
    SrOption('combo', 'Combo'),
    SrOption('package', 'Package'),
  ];
  static const _categoryTypes = [
    SrOption('all', 'All Cat'),
    SrOption('milk', 'Milk'),
    SrOption('non_milk', 'Non-milk'),
    SrOption('specific', 'Specific'),
    SrOption('combo', 'Combo'),
  ];
  static const _dayPatterns = [
    SrOption('sunday', 'Sunday', icon: Icons.wb_sunny_rounded, color: SR.amber),
    SrOption(
      'saturday',
      'Saturday',
      icon: Icons.nightlight_round,
      color: SR.violet,
    ),
    SrOption(
      'weekend',
      'Weekend',
      icon: Icons.weekend_rounded,
      color: SR.accent,
    ),
    SrOption('weekday', 'Weekday', icon: Icons.work_rounded, color: SR.teal),
    SrOption(
      'month_start',
      'Month start (1–5)',
      icon: Icons.first_page_rounded,
      color: SR.success,
    ),
    SrOption(
      'month_end',
      'Month end (25+)',
      icon: Icons.last_page_rounded,
      color: SR.rose,
    ),
  ];
  static const _quantityOps = [
    SrOption('gt', '>'),
    SrOption('gte', '≥'),
    SrOption('lt', '<'),
    SrOption('lte', '≤'),
    SrOption('eq', '='),
  ];
  static const _trends = [
    SrOption(
      'increasing',
      'Increasing',
      icon: Icons.trending_up_rounded,
      color: SR.success,
    ),
    SrOption(
      'decreasing',
      'Decreasing',
      icon: Icons.trending_down_rounded,
      color: SR.danger,
    ),
  ];
  static const _signals = [
    SrOption('same_order', 'Same order'),
    SrOption('same_day', 'Same day'),
    SrOption('3_days', '≤ 3 days'),
    SrOption('7_days', '≤ 7 days'),
  ];

  // ── lookup loaders ──────────────────────────────────────────────────────
  List<SrLookup>? _categoryCache;
  Future<(List<SrLookup>, bool)> _loadCategories(
    String search,
    int page,
  ) async {
    if (page > 1) return (const <SrLookup>[], false);
    if (_categoryCache == null) {
      final res = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      _categoryCache =
          (content['product_category'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e))
              .map(
                (j) => SrLookup(
                  id: j['category_id']?.toString() ?? '',
                  label: j['category_name']?.toString() ?? '',
                ),
              )
              .toList();
    }
    final t = search.toLowerCase();
    return (
      t.isEmpty
          ? _categoryCache!
          : _categoryCache!
              .where((c) => c.label.toLowerCase().contains(t))
              .toList(),
      false,
    );
  }

  /// Current business type ('hyviun' | 'velon' | '') saved by ApiService at
  /// login / toggle. Read fresh on every call so a toggle is picked up.
  Future<String> _businessType() async {
    final profile = await _api.getEmployeeProfile();
    return profile['current_business_type']?.toString().trim() ?? '';
  }

  /// QS Product dropdown (qs_product_id field ONLY).
  /// → get_quick_store_product_list_pagination
  /// Filtered by the categories picked in "Product Category" (category_id).
  Future<(List<SrLookup>, bool)> _loadQsProducts(
    String search,
    int page,
  ) async {
    final bt = await _businessType();
    final res = await _api.callApi(
      requestTag: 'get_quick_store_product_list_pagination',
      vcon: {
        'page': page,
        'per_page': 20,
        'search_term': search,
        'status_filter': 'active',
        'shelf_life_filter': const [],
        'stock_filter': const [],
        'category_id': _f.productCategories.map((e) => e.id).toList(),
        'sort_filter': 'default',
        if (bt.isNotEmpty) 'business_type': bt,
      },
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    final list =
        (content['products'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .map((j) {
              final dn = j['display_name']?.toString().trim() ?? '';
              final cat = j['category_name']?.toString() ?? '';
              return SrLookup(
                id: j['product_id']?.toString() ?? '',
                label:
                    dn.isNotEmpty ? dn : (j['product_name']?.toString() ?? ''),
                subtitle: cat.isEmpty ? null : cat,
              );
            })
            .toList();
    final pg = content['pagination'] as Map<String, dynamic>?;
    return (list, pg?['has_next_page'] == true);
  }

  /// All other product dropdowns → get_product_with_price.
  /// When [qsProducts] is non-empty, qs_product_id is sent so only the
  /// variants of those QS products are listed.
  Future<(List<SrLookup>, bool)> _loadProductsWithPrice(
    String search,
    int page, {
    List<SrLookup> qsProducts = const [],
  }) async {
    final vcon = <String, dynamic>{'page': page, 'per_page': 20};
    if (search.isNotEmpty) vcon['search'] = search;
    final bt = await _businessType();
    if (bt.isNotEmpty) vcon['business_type'] = bt;
    if (qsProducts.length == 1) {
      vcon['qs_product_id'] = qsProducts.first.id; // same as pinned request
    } else if (qsProducts.length > 1) {
      vcon['qs_product_id'] = qsProducts.map((e) => e.id).toList();
    }
    final res = await _api.callApi(
      requestTag: 'get_product_with_price',
      vcon: vcon,
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    if (content['error'] == true) {
      throw Exception(content['message']?.toString() ?? 'Failed to load');
    }
    final list =
        (content['products'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .map((j) {
              final cat = j['category_name']?.toString() ?? '';
              final status = j['listing_status']?.toString() ?? '';
              final sub = [cat, status].where((e) => e.isNotEmpty).join(' • ');
              return SrLookup(
                id: j['product_id']?.toString() ?? '',
                label: j['product_name']?.toString() ?? '',
                subtitle: sub.isEmpty ? null : sub,
              );
            })
            .toList();
    final pg = content['pagination'] as Map<String, dynamic>?;
    return (list, pg?['has_next'] == true);
  }

  // Unfiltered (bought / not bought / bought together / notif products)
  Future<(List<SrLookup>, bool)> _loadProducts(String search, int page) =>
      _loadProductsWithPrice(search, page);

  // Product Variant (product_id) — filtered by the selected QS products
  Future<(List<SrLookup>, bool)> _loadVariants(String search, int page) =>
      _loadProductsWithPrice(search, page, qsProducts: _f.qsProducts);

  List<SrLookup>? _clusterCache;
  Future<(List<SrLookup>, bool)> _loadClusters(String search, int page) async {
    if (page > 1) return (const <SrLookup>[], false);
    if (_clusterCache == null) {
      final res = await _api.callApi(
        requestTag: 'get_cluster_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      _clusterCache =
          (content['clusters'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e))
              .map((j) {
                final loc = j['location']?.toString() ?? '';
                return SrLookup(
                  id: j['id']?.toString() ?? '',
                  label: j['name']?.toString() ?? '',
                  subtitle: loc.isEmpty ? null : loc,
                );
              })
              .toList();
    }
    final t = search.toLowerCase();
    return (
      t.isEmpty
          ? _clusterCache!
          : _clusterCache!
              .where(
                (c) =>
                    c.label.toLowerCase().contains(t) ||
                    (c.subtitle?.toLowerCase().contains(t) ?? false),
              )
              .toList(),
      false,
    );
  }

  Future<(List<SrLookup>, bool)> _loadTeams(String search, int page) async {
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
            .map((e) => Map<String, dynamic>.from(e))
            .map(
              (j) => SrLookup(
                id: j['team_id']?.toString() ?? '',
                label: j['team_name']?.toString() ?? '',
              ),
            )
            .toList();
    final pg = content['pagination'] as Map<String, dynamic>?;
    return (list, pg?['has_next_page'] == true);
  }

  // ── actions ─────────────────────────────────────────────────────────────
  void _openAudience() {
    FocusScope.of(context).unfocus();
    final err = _f.validate();
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: SR.danger,
          behavior: SnackBarBehavior.floating,
          content: Text(err, style: const TextStyle(color: Colors.white)),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => SmartReachAudienceScreen(
              filters: _f.clone(),
              currentType: widget.currentType,
            ),
      ),
    );
  }

  void _resetAll() {
    setState(() {
      _f.reset();
      _resetGen++;
    });
  }

  // ── build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SR.bg,
      body: SafeArea(
        child: Column(
          children: [
            _header(_f.totalCount),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          color: SR.accent.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Icon(
                          Icons.filter_alt_rounded,
                          size: 40,
                          color: SR.accent,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'No filters applied',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: SR.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Tap the button below to select your audience.',
                        style: TextStyle(fontSize: 13, color: SR.inkSoft),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: SR.gradient,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: SR.accent.withOpacity(0.38),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder:
                            (_) => _FilterSheet(
                              filters: _f,
                              api: _api,
                              onApply: () {
                                Navigator.pop(context);
                                _openAudience();
                              },
                              onReset: _resetAll,
                              loadCategories: _loadCategories,
                              loadQsProducts: _loadQsProducts,
                              loadVariants: _loadVariants,
                              loadProducts: _loadProducts,
                              loadClusters: _loadClusters,
                              loadTeams: _loadTeams,
                              groups: _groups,
                              freqBands: _freqBands,
                              customerTypes: _customerTypes,
                              categoryTypes: _categoryTypes,
                              dayPatterns: _dayPatterns,
                              quantityOps: _quantityOps,
                              trends: _trends,
                              signals: _signals,
                              resetGen: _resetGen,
                              scrollController: _scroll,
                              noOrdersRowKey: _noOrdersRowKey,
                              daysRowKey: _daysRowKey,
                              linkGen: _linkGen,
                            ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: SR.white,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.filter_alt_rounded, size: 20),
                        const SizedBox(width: 10),
                        const Text(
                          'Filter Customers',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                        if (_f.totalCount > 0) ...[
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: SR.white.withOpacity(0.24),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${_f.totalCount}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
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
          ],
        ),
      ),
    );
  }

  Widget _header(int count) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 14),
      decoration: const BoxDecoration(
        color: SR.white,
        border: Border(bottom: BorderSide(color: SR.border)),
      ),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Navigator.maybePop(context),
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: SR.field,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: SR.ink,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Choose Audience',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: SR.ink,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  count == 0
                      ? 'Build your target audience'
                      : '$count filter${count == 1 ? '' : 's'} applied',
                  style: const TextStyle(fontSize: 12, color: SR.inkSoft),
                ),
              ],
            ),
          ),
          if (count > 0)
            TextButton.icon(
              onPressed: _resetAll,
              icon: const Icon(
                Icons.refresh_rounded,
                size: 16,
                color: SR.danger,
              ),
              label: const Text(
                'Reset',
                style: TextStyle(
                  color: SR.danger,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// FILTER BOTTOM SHEET (contains all the filters)
// ═══════════════════════════════════════════════════════════════════════════

class _FilterSheet extends StatefulWidget {
  final SmartReachFilters filters;
  final ApiService api;
  final VoidCallback onApply;
  final VoidCallback onReset;
  final SrLoader loadCategories;
  final SrLoader loadQsProducts;
  final SrLoader loadVariants;
  final SrLoader loadProducts;
  final SrLoader loadClusters;
  final SrLoader loadTeams;
  final List<SrOption> groups;
  final List<SrOption> freqBands;
  final List<SrOption> customerTypes;
  final List<SrOption> categoryTypes;
  final List<SrOption> dayPatterns;
  final List<SrOption> quantityOps;
  final List<SrOption> trends;
  final List<SrOption> signals;
  final int resetGen;
  final ScrollController scrollController;
  final GlobalKey noOrdersRowKey;
  final GlobalKey daysRowKey;
  final int linkGen;

  const _FilterSheet({
    required this.filters,
    required this.api,
    required this.onApply,
    required this.onReset,
    required this.loadCategories,
    required this.loadQsProducts,
    required this.loadVariants,
    required this.loadProducts,
    required this.loadClusters,
    required this.loadTeams,
    required this.groups,
    required this.freqBands,
    required this.customerTypes,
    required this.categoryTypes,
    required this.dayPatterns,
    required this.quantityOps,
    required this.trends,
    required this.signals,
    required this.resetGen,
    required this.scrollController,
    required this.noOrdersRowKey,
    required this.daysRowKey,
    required this.linkGen,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  SmartReachFilters get _f => widget.filters;
  int get _resetGen => widget.resetGen;
  int get _linkGen => widget.linkGen;

  @override
  Widget build(BuildContext context) {
    final noOrdersLock = _f.hasAnyNoOrdersFilter;

    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(
        color: SR.bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(top: 10),
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: SR.border,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          // Sheet header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 6),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: SR.gradient,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.filter_alt_rounded,
                    color: SR.white,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Filter Orders',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: SR.ink,
                    ),
                  ),
                ),
                if (_f.totalCount > 0)
                  TextButton(
                    onPressed: widget.onReset,
                    child: const Text(
                      'Reset',
                      style: TextStyle(
                        color: SR.danger,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Scrollable filter content
          Expanded(
            child: ListView(
              controller: widget.scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              children: [
                if (noOrdersLock) _noOrdersBanner(),
                _productSection(disabled: noOrdersLock),
                _profileSection(),
                _boughtNotBoughtSection(disabled: noOrdersLock),
                _matchSection(),
                _frequencySection(disabled: noOrdersLock),
                _windowSection(),
                _whenSection(disabled: noOrdersLock),
                _valueSection(disabled: noOrdersLock),
                _notifSection(),
                _assignmentSection(),
              ],
            ),
          ),
          // Bottom action buttons
          Container(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              12 + MediaQuery.of(context).padding.bottom,
            ),
            decoration: const BoxDecoration(
              color: SR.white,
              border: Border(top: BorderSide(color: SR.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: SR.inkSoft,
                      side: const BorderSide(color: SR.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 50,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: SR.gradient,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: ElevatedButton(
                        onPressed: widget.onApply,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          foregroundColor: SR.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.check_rounded, size: 18),
                            SizedBox(width: 6),
                            Text(
                              'Apply Filters',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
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
        ],
      ),
    );
  }

  Widget _noOrdersBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SR.warningSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SR.warning.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: SR.warning, size: 18),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'No-orders filters are active. Purchase filters are disabled '
              '(the API rejects the combination).',
              style: TextStyle(fontSize: 12, color: SR.ink, height: 1.35),
            ),
          ),
          TextButton(
            onPressed:
                () => setState(() {
                  _f.noOrders = false;
                  _f.noOrdersInDays = null;
                }),
            child: const Text(
              'Undo',
              style: TextStyle(color: SR.warning, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  /// Label on the left, compact control on the right (one short row).
  Widget _compactRow(String label, Widget control) {
    return Row(
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: SR.inkSoft,
            ),
          ),
        ),
        Expanded(child: Align(alignment: Alignment.centerLeft, child: control)),
      ],
    );
  }

  // 1 ── Category & Product (§5.1) ──────────────────────────────────────────
  Widget _productSection({required bool disabled}) {
    return SrSectionCard(
      icon: Icons.category_rounded,
      color: SR.accent,
      title: 'Category & Product',
      subtitle: 'Who bought (or skipped) what',
      count: _f.productCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Category Group'),
          _SrSegment(
            expand: true,
            options: widget.categoryTypes,
            selected: {if (_f.categoryType != null) _f.categoryType!},
            onTap:
                (v) => setState(
                  () => _f.categoryType = _f.categoryType == v ? null : v,
                ),
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Product Category',
            hint: 'Select categories',
            icon: Icons.category_rounded,
            color: SR.accent,
            selected: _f.productCategories,
            loader: widget.loadCategories,
            onChanged: (v) => setState(() => _f.productCategories = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'QS Product',
            hint: 'Search products',
            icon: Icons.inventory_2_rounded,
            color: SR.violet,
            selected: _f.qsProducts,
            loader: widget.loadQsProducts,
            onChanged: (v) => setState(() => _f.qsProducts = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Product Variant',
            hint: 'Search variants',
            icon: Icons.qr_code_2_rounded,
            color: SR.teal,
            selected: _f.productVariants,
            loader: widget.loadVariants,
            onChanged: (v) => setState(() => _f.productVariants = v),
            enabled: !disabled,
          ),
          const SrDivider(),
          _compactRow(
            'Customer Type',
            _SrSegment(
              options: widget.customerTypes,
              selected: _f.customerType,
              onTap:
                  (v) => setState(() {
                    _f.customerType.contains(v)
                        ? _f.customerType.remove(v)
                        : _f.customerType.add(v);
                  }),
            ),
          ),
          const SizedBox(height: 10),
          _compactRow(
            'Purchase Status',
            _SrSegment(
              options: const [
                SrOption('bought', 'Bought', color: SR.success),
                SrOption('not_bought', 'Not Bought', color: SR.danger),
              ],
              selected: {_f.purchaseStatus},
              onTap: (v) => setState(() => _f.purchaseStatus = v),
            ),
          ),
        ],
      ),
    );
  }

  // Last card ── Match settings (match_mode / purchase_status_mode)
  Widget _matchSection() {
    return SrSectionCard(
      icon: Icons.tune_rounded,
      color: SR.amber,
      title: 'Match Settings',
      subtitle: 'How multiple selections are matched',
      count: _f.matchCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Match Mode'),
          _SrSegment(
            expand: true,
            options: const [SrOption('any', 'Any'), SrOption('all', 'All')],
            selected: {_f.matchMode},
            onTap: (v) => setState(() => _f.matchMode = v),
          ),
          const SizedBox(height: 10),
          const SrLabel('Purchase Status Mode'),
          _SrSegment(
            expand: true,
            options: const [SrOption('any', 'Any'), SrOption('all', 'All')],
            selected: {
              if (_f.purchaseStatusMode != null) _f.purchaseStatusMode!,
            },
            onTap:
                (v) => setState(
                  () =>
                      _f.purchaseStatusMode =
                          _f.purchaseStatusMode == v ? null : v,
                ),
          ),
        ],
      ),
    );
  }

  // 2 ── Bought / Not bought (§5.2) ────────────────────────────────────────
  Widget _boughtNotBoughtSection({required bool disabled}) {
    return SrSectionCard(
      icon: Icons.rule_rounded,
      color: SR.accentDeep,
      title: 'Bought / Not Bought',
      subtitle: 'Explicit inclusion & exclusion lists (max 40 ids total)',
      count: _f.boughtNotBoughtCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SrLookupField(
            label: 'Products Bought',
            hint: 'Select products',
            icon: Icons.check_circle_rounded,
            color: SR.success,
            selected: _f.productBought,
            trailing: _SrAnyAll(
              value: _f.productBoughtMode,
              enabled: !disabled,
              onChanged: (v) => setState(() => _f.productBoughtMode = v),
            ),
            loader: widget.loadProducts,
            onChanged: (v) => setState(() => _f.productBought = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Products NOT Bought',
            hint: 'Select products',
            icon: Icons.block_rounded,
            color: SR.danger,
            selected: _f.productNotBought,
            trailing: _SrAnyAll(
              value: _f.productNotBoughtMode,
              enabled: !disabled,
              onChanged: (v) => setState(() => _f.productNotBoughtMode = v),
            ),
            loader: widget.loadProducts,
            onChanged: (v) => setState(() => _f.productNotBought = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Categories Bought',
            hint: 'Select categories',
            icon: Icons.check_circle_rounded,
            color: SR.teal,
            selected: _f.categoryBought,
            trailing: _SrAnyAll(
              value: _f.categoryBoughtMode,
              enabled: !disabled,
              onChanged: (v) => setState(() => _f.categoryBoughtMode = v),
            ),
            loader: widget.loadCategories,
            onChanged: (v) => setState(() => _f.categoryBought = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Categories NOT Bought',
            hint: 'Select categories',
            icon: Icons.block_rounded,
            color: SR.rose,
            selected: _f.categoryNotBought,
            trailing: _SrAnyAll(
              value: _f.categoryNotBoughtMode,
              enabled: !disabled,
              onChanged: (v) => setState(() => _f.categoryNotBoughtMode = v),
            ),
            loader: widget.loadCategories,
            onChanged: (v) => setState(() => _f.categoryNotBought = v),
            enabled: !disabled,
          ),
          const SrDivider(),
          const SrLabel('Bought date range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.boughtDateFrom,
                  last: _f.boughtDateTo,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.boughtDateFrom = d),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.boughtDateTo,
                  first: _f.boughtDateFrom,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.boughtDateTo = d),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const SrLabel('Not-bought date range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.notBoughtDateFrom,
                  last: _f.notBoughtDateTo,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.notBoughtDateFrom = d),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.notBoughtDateTo,
                  first: _f.notBoughtDateFrom,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.notBoughtDateTo = d),
                ),
              ),
            ],
          ),
          const SrDivider(),
          // ── Bought together (§5.6) ──────────────────────────────────────
          const SrLabel('Bought Together'),
          SrLookupField(
            label: 'Products (choose at least 2)',
            hint: 'Select products',
            icon: Icons.link_rounded,
            color: SR.violet,
            selected: _f.boughtTogether.products,
            loader: widget.loadProducts,
            onChanged: (v) => setState(() => _f.boughtTogether.products = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 10),
          const SrLabel('Signal'),
          _SrSegment(
            expand: true,
            options: widget.signals,
            selected: {_f.boughtTogether.signal},
            onTap: (v) => setState(() => _f.boughtTogether.signal = v),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SrLabel('Min frequency'),
                    SrNumField(
                      key: ValueKey('bt-freq-$_resetGen'),
                      hint: '1',
                      isInt: true,
                      value: _f.boughtTogether.minFrequency,
                      onChanged:
                          (v) => setState(
                            () =>
                                _f.boughtTogether.minFrequency =
                                    v?.toInt() ?? 1,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SrLabel('Match'),
                    _SrSegment(
                      expand: true,
                      options: const [
                        SrOption('any', 'Any (≥2)'),
                        SrOption('all', 'All'),
                      ],
                      selected: {_f.boughtTogether.match},
                      onTap: (v) => setState(() => _f.boughtTogether.match = v),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Selected ids across all bought / not-bought lists: '
            '${_f.boughtNotBoughtIdCount} / 40',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: _f.boughtNotBoughtIdCount > 40 ? SR.danger : SR.inkSoft,
            ),
          ),
        ],
      ),
    );
  }

  // 3 ── Time window ───────────────────────────────────────────────────────
  Widget _windowSection() {
    return SrSectionCard(
      icon: Icons.date_range_rounded,
      color: SR.violet,
      title: 'Time Window',
      subtitle: 'Period the purchase is checked in',
      count: _f.windowCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Quick Range'),
          _SrSegment(
            expand: true,
            options: const [
              SrOption('1', '1 Month', color: SR.violet),
              SrOption('3', '3 Months', color: SR.violet),
              SrOption('6', '6 Months', color: SR.violet),
              SrOption('12', '12 Months', color: SR.violet),
            ],
            selected: {
              if (!_f.hasCustomRange && _f.monthsBack != null)
                '${_f.monthsBack}',
            },
            onTap:
                (v) => setState(() {
                  _f.monthsBack = int.parse(v);
                  _f.dateFrom = null;
                  _f.dateTo = null;
                }),
          ),
          const SizedBox(height: 16),
          const SrLabel('Or Custom Range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.dateFrom,
                  last: _f.dateTo,
                  onChanged:
                      (d) => setState(() {
                        _f.dateFrom = d;
                        if (d != null) _f.monthsBack = null;
                        if (!_f.hasCustomRange) _f.monthsBack ??= 3;
                      }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.dateTo,
                  first: _f.dateFrom,
                  onChanged:
                      (d) => setState(() {
                        _f.dateTo = d;
                        if (d != null) _f.monthsBack = null;
                        if (!_f.hasCustomRange) _f.monthsBack ??= 3;
                      }),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 4 ── When (§5.3) ───────────────────────────────────────────────────────
  /// Dropdown (bottom-sheet multi-select) over a fixed list of options.
  Widget _optionDropdown({
    required String label,
    required String hint,
    required IconData icon,
    required Color color,
    required List<SrLookup> all,
    required Set<String> values,
    required ValueChanged<Set<String>> onChanged,
    required bool enabled,
    bool numericSort = false,
  }) {
    return SrLookupField(
      label: label,
      hint: hint,
      icon: icon,
      color: color,
      enabled: enabled,
      selected: all.where((o) => values.contains(o.id)).toList(),
      loader: (search, page) async {
        final t = search.toLowerCase();
        return (
          page > 1
              ? const <SrLookup>[]
              : all.where((o) => o.label.toLowerCase().contains(t)).toList(),
          false,
        );
      },
      onChanged: (list) {
        final ids = list.map((e) => e.id).toList();
        if (numericSort) {
          ids.sort((x, y) => int.parse(x).compareTo(int.parse(y)));
        }
        setState(() => onChanged(ids.toSet()));
      },
    );
  }

  Widget _whenSection({required bool disabled}) {
    const weekNames = [
      'Sunday',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
    ];
    return SrSectionCard(
      icon: Icons.calendar_today_rounded,
      color: SR.teal,
      title: 'When (Days)',
      subtitle: 'Day-of-week, month-day patterns',
      count: _f.whenCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _optionDropdown(
            label: 'Order Day Pattern',
            hint: 'Select patterns',
            icon: Icons.event_repeat_rounded,
            color: SR.teal,
            all: [
              for (final o in widget.dayPatterns)
                SrLookup(id: o.value, label: o.label),
            ],
            values: _f.orderDayPattern,
            onChanged: (v) => _f.orderDayPattern = v,
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          _optionDropdown(
            label: 'Day of Week',
            hint: 'Select days',
            icon: Icons.view_week_rounded,
            color: SR.accent,
            all: [
              for (var i = 0; i < 7; i++)
                SrLookup(id: '${i + 1}', label: weekNames[i]),
            ],
            values: _f.dayOfWeek,
            onChanged: (v) => _f.dayOfWeek = v,
            enabled: !disabled,
            numericSort: true,
          ),
          const SizedBox(height: 14),
          _optionDropdown(
            label: 'Day of Month',
            hint: 'Select dates',
            icon: Icons.calendar_month_rounded,
            color: SR.violet,
            all: [
              for (var d = 1; d <= 31; d++) SrLookup(id: '$d', label: '$d'),
            ],
            values: _f.dayOfMonth,
            onChanged: (v) => _f.dayOfMonth = v,
            enabled: !disabled,
            numericSort: true,
          ),
        ],
      ),
    );
  }

  // 5 ── How often / recently (§5.4) ───────────────────────────────────────
  Widget _frequencySection({required bool disabled}) {
    Widget single(
      String label,
      String hint,
      int? value,
      ValueChanged<int?> cb, {
      bool enabled = true,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SrLabel(label),
          SrNumField(
            key: ValueKey('$label-$_resetGen'),
            hint: hint,
            value: value,
            enabled: enabled,
            onChanged: (v) => setState(() => cb(v?.toInt())),
          ),
        ],
      );
    }

    return SrSectionCard(
      icon: Icons.timeline_rounded,
      color: SR.violet,
      title: 'How Often / How Recently',
      subtitle: 'Recency, loyalty and trend',
      count: _f.frequencyCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Purchase Frequency'),
          Opacity(
            opacity: disabled ? 0.55 : 1,
            child: IgnorePointer(
              ignoring: disabled,
              child: _SrSegment(
                expand: true,
                options: widget.freqBands,
                selected: _f.purchaseFrequency,
                onTap:
                    (v) => setState(() {
                      _f.purchaseFrequency.contains(v)
                          ? _f.purchaseFrequency.remove(v)
                          : _f.purchaseFrequency.add(v);
                    }),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: single(
                  'Days Since Purchase',
                  '0–3650',
                  _f.daysSincePurchase,
                  (v) => _f.daysSincePurchase = v,
                  enabled: !disabled,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: single(
                  'Min Days Since Purchase',
                  '0–3650',
                  _f.minDaysSincePurchase,
                  (v) => _f.minDaysSincePurchase = v,
                  enabled: !disabled,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const SrLabel('Last Purchase Date Range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.lastPurchaseDateFrom,
                  last: _f.lastPurchaseDateTo,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.lastPurchaseDateFrom = d),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.lastPurchaseDateTo,
                  first: _f.lastPurchaseDateFrom,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.lastPurchaseDateTo = d),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const SrLabel('First Purchase Date Range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.firstPurchaseDateFrom,
                  last: _f.firstPurchaseDateTo,
                  enabled: !disabled,
                  onChanged:
                      (d) => setState(() => _f.firstPurchaseDateFrom = d),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.firstPurchaseDateTo,
                  first: _f.firstPurchaseDateFrom,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.firstPurchaseDateTo = d),
                ),
              ),
            ],
          ),
          const SrDivider(),
          _SwitchRow(
            label: 'Repeat Customer (2+ orders)',
            value: _f.repeatCustomer,
            enabled: !disabled,
            onChanged: (v) => setState(() => _f.repeatCustomer = v),
          ),
          const SrDivider(),
          _compactRow(
            'Frequency Trend',
            Opacity(
              opacity: disabled ? 0.55 : 1,
              child: IgnorePointer(
                ignoring: disabled,
                child: _SrSegment(
                  expand: true,
                  showIcons: true,
                  options: widget.trends,
                  selected: {if (_f.frequencyTrend != null) _f.frequencyTrend!},
                  onTap:
                      (v) => setState(
                        () =>
                            _f.frequencyTrend =
                                _f.frequencyTrend == v ? null : v,
                      ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _compactRow(
            'Spend Trend',
            Opacity(
              opacity: disabled ? 0.55 : 1,
              child: IgnorePointer(
                ignoring: disabled,
                child: _SrSegment(
                  expand: true,
                  showIcons: true,
                  options: widget.trends,
                  selected: {if (_f.spendTrend != null) _f.spendTrend!},
                  onTap:
                      (v) => setState(
                        () => _f.spendTrend = _f.spendTrend == v ? null : v,
                      ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: single(
                  'Trend Days',
                  '1–180',
                  _f.trendDays,
                  (v) => _f.trendDays = v,
                  enabled: !disabled,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SrLabel('Min Change %'),
                    SrNumField(
                      key: ValueKey('mcp-$_resetGen'),
                      hint: 'e.g. 30',
                      isInt: false,
                      enabled: !disabled,
                      value: _f.minChangePct,
                      onChanged:
                          (v) =>
                              setState(() => _f.minChangePct = v?.toDouble()),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SrDivider(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SrLabel('Min Purchase Days'),
                    SrNumField(
                      key: ValueKey('mpd-$_resetGen-$_linkGen'),
                      hint: '2+',
                      value: _f.minPurchaseDays,
                      enabled: !disabled,
                      onChanged:
                          (v) =>
                              setState(() => _f.minPurchaseDays = v?.toInt()),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SrLabel('New Customer Days'),
                    SrNumField(
                      key: ValueKey('ncd-$_resetGen-$_linkGen'),
                      hint: '30',
                      value: _f.newCustomerDays,
                      enabled: !disabled,
                      onChanged:
                          (v) =>
                              setState(() => _f.newCustomerDays = v?.toInt()),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          single(
            'Subscription Ending In Days (0–365)',
            'e.g. 7',
            _f.subscriptionEndingInDays,
            (v) => _f.subscriptionEndingInDays = v,
          ),
        ],
      ),
    );
  }

  // 6 ── How much (§5.5) ───────────────────────────────────────────────────
  Widget _valueSection({required bool disabled}) {
    return SrSectionCard(
      icon: Icons.payments_rounded,
      color: SR.success,
      title: 'How Much',
      subtitle: 'Orders, spend, LTV, ARPU, quantity',
      count: _f.valueCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SrRangeRow(
            key: ValueKey('orders-$_resetGen'),
            label: 'Order Count',
            isInt: true,
            enabled: !disabled,
            min: _f.minOrderCount,
            max: _f.maxOrderCount,
            onMin: (v) => setState(() => _f.minOrderCount = v?.toInt()),
            onMax: (v) => setState(() => _f.maxOrderCount = v?.toInt()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('aov-$_resetGen'),
            label: 'Average Order Value',
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minAov,
            max: _f.maxAov,
            onMin: (v) => setState(() => _f.minAov = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxAov = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('spend-$_resetGen'),
            label: 'Total Spend in Window',
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minPurchaseValue,
            max: _f.maxPurchaseValue,
            onMin: (v) => setState(() => _f.minPurchaseValue = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxPurchaseValue = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('ltv-$_resetGen'),
            label: 'Lifetime Spend (LTV)',
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minLtv,
            max: _f.maxLtv,
            onMin: (v) => setState(() => _f.minLtv = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxLtv = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('l30-$_resetGen'),
            label: 'Last 30 Days Spend',
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minLast30DaysPurchase,
            max: _f.maxLast30DaysPurchase,
            onMin:
                (v) => setState(() => _f.minLast30DaysPurchase = v?.toDouble()),
            onMax:
                (v) => setState(() => _f.maxLast30DaysPurchase = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('lmp-$_resetGen'),
            label: "Last Month's Sales (CRM)",
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minTotalPurchase,
            max: _f.maxTotalPurchase,
            onMin: (v) => setState(() => _f.minTotalPurchase = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxTotalPurchase = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('arpu-$_resetGen'),
            label: 'Monthly Spend per User (ARPU)',
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minArpu,
            max: _f.maxArpu,
            onMin: (v) => setState(() => _f.minArpu = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxArpu = v?.toDouble()),
          ),
          const SrDivider(),
          const SrLabel('Total Quantity Bought'),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Opacity(
                  opacity: disabled ? 0.55 : 1,
                  child: _SrSegment(
                    expand: true,
                    options: widget.quantityOps,
                    selected: {_f.quantityOperator ?? 'gte'},
                    onTap: (v) => setState(() => _f.quantityOperator = v),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SrNumField(
                  key: ValueKey('qty-$_resetGen'),
                  hint: 'Quantity',
                  isInt: false,
                  enabled: !disabled,
                  value: _f.quantityValue,
                  onChanged:
                      (v) => setState(() => _f.quantityValue = v?.toDouble()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('cat-$_resetGen'),
            label: 'Different Categories Bought',
            isInt: true,
            enabled: !disabled,
            min: _f.minCategoryCount,
            max: _f.maxCategoryCount,
            onMin: (v) => setState(() => _f.minCategoryCount = v?.toInt()),
            onMax: (v) => setState(() => _f.maxCategoryCount = v?.toInt()),
          ),
        ],
      ),
    );
  }

  /// Compact numeric field with a fixed two-line label area, so several can
  /// sit side by side and the inputs stay aligned.
  Widget _daysField(
    String label,
    String hint,
    String keyId,
    int? value,
    void Function(int?) cb, {
    GlobalKey? anchor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SrLabel(label),
        SrNumField(
          key: ValueKey('$keyId-$_resetGen'),
          hint: hint,
          value: value,
          onChanged:
              (v) =>
                  anchor == null
                      ? setState(() => cb(v?.toInt()))
                      : _keepAnchor(anchor, () => cb(v?.toInt())),
        ),
      ],
    );
  }

  /// Anchor-preserving setState (used by the days fields).
  void _keepAnchor(GlobalKey key, VoidCallback change) {
    double? yOf() {
      final ro = key.currentContext?.findRenderObject();
      if (ro is RenderBox && ro.attached) {
        return ro.localToGlobal(Offset.zero).dy;
      }
      return null;
    }

    final before = yOf();
    setState(change);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final after = yOf();
      if (before == null ||
          after == null ||
          !widget.scrollController.hasClients)
        return;
      final d = after - before;
      if (d.abs() > 0.5) {
        final target = (widget.scrollController.offset + d).clamp(
          0.0,
          widget.scrollController.position.maxScrollExtent,
        );
        widget.scrollController.jumpTo(target.toDouble());
      }
    });
  }

  // 7 ── Customer profile + App activity (§5.7, §5.8) ─────────────────────
  Widget _profileSection() {
    return SrSectionCard(
      icon: Icons.groups_rounded,
      color: SR.teal,
      title: 'Customer Profile & Activity',
      subtitle: 'Tier, app usage, no-orders',
      count: _f.profileCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Customer Group'),
          _SrSegment(
            expand: true,
            showIcons: true,
            options: widget.groups,
            selected: _f.customerGroup,
            onTap:
                (v) => setState(() {
                  _f.customerGroup.contains(v)
                      ? _f.customerGroup.remove(v)
                      : _f.customerGroup.add(v);
                }),
          ),
          const SizedBox(height: 10),
          const SrLabel('Customer Status'),
          _SrSegment(
            expand: true,
            showIcons: true,
            selected: {if (_f.customerStatus != null) _f.customerStatus!},
            onTap:
                (v) => setState(
                  () => _f.customerStatus = _f.customerStatus == v ? null : v,
                ),
            options: const [
              SrOption(
                'active',
                'Active',
                icon: Icons.bolt_rounded,
                color: SR.success,
              ),
              SrOption(
                'inactive',
                'Inactive',
                icon: Icons.pause_circle_rounded,
                color: SR.inkSoft,
              ),
            ],
          ),
          const SizedBox(height: 10),
          const SrLabel('User Type'),
          _SrSegment(
            expand: true,
            selected: {_f.userType},
            onTap: (v) => setState(() => _f.userType = v),
            options: const [
              SrOption('all_users', 'All Users'),
              SrOption('app_installed', 'App Installed', color: SR.success),
              SrOption('app_target', 'App NOT Installed', color: SR.amber),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            key: widget.noOrdersRowKey,
            children: [
              Expanded(
                child: _CheckRow(
                  label: 'App Orders Only',
                  value: _f.appOrdersOnly,
                  onChanged: (v) => setState(() => _f.appOrdersOnly = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CheckRow(
                  label: 'No Orders',
                  value: _f.noOrders,
                  onChanged:
                      (v) => _keepAnchor(widget.noOrdersRowKey, () {
                        _f.noOrders = v;
                        if (v) _clearPurchaseFilters();
                      }),
                ),
              ),
            ],
          ),
          const SrDivider(gap: 6),
          Row(
            key: widget.daysRowKey,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _daysField(
                  'App Inactive Days',
                  '1–3650',
                  'aid',
                  _f.appInactiveDays,
                  (v) => _f.appInactiveDays = v,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _daysField(
                  'Last Opened (Days)',
                  '0–3650',
                  'aod',
                  _f.appOpenedWithinDays,
                  (v) => _f.appOpenedWithinDays = v,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _daysField(
                  'No Orders In Days',
                  '1–3650',
                  'noid',
                  _f.noOrdersInDays,
                  (v) {
                    _f.noOrdersInDays = v;
                    if (v != null) _clearPurchaseFilters();
                  },
                  anchor: widget.daysRowKey,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 8 ── Notification engagement (§5.9) ────────────────────────────────────
  Widget _notifSection() {
    return SrSectionCard(
      icon: Icons.notifications_active_rounded,
      color: SR.rose,
      title: 'Notification Engagement',
      subtitle: 'Open rate, received count, campaign',
      count: _f.notifCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Open Status'),
          _SrSegment(
            expand: true,
            showIcons: true,
            selected: {if (_f.notifOpenStatus != null) _f.notifOpenStatus!},
            onTap:
                (v) => setState(
                  () => _f.notifOpenStatus = _f.notifOpenStatus == v ? null : v,
                ),
            options: const [
              SrOption(
                'opened',
                'Opened',
                icon: Icons.mark_email_read_rounded,
                color: SR.success,
              ),
              SrOption(
                'not_opened',
                'Not Opened',
                icon: Icons.mark_email_unread_rounded,
                color: SR.danger,
              ),
            ],
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('or-$_resetGen'),
            label: 'Open Rate % (0–100)',
            prefix: '',
            min: _f.minOpenRate,
            max: _f.maxOpenRate,
            onMin: (v) => setState(() => _f.minOpenRate = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxOpenRate = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('nr-$_resetGen'),
            label: 'Notifications Received',
            isInt: true,
            min: _f.minNotifReceived,
            max: _f.maxNotifReceived,
            onMin: (v) => setState(() => _f.minNotifReceived = v?.toInt()),
            onMax: (v) => setState(() => _f.maxNotifReceived = v?.toInt()),
          ),
          const SrDivider(),
          const SrLabel('Notification Window'),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SrLabel('Notif Days (1–3650)'),
                    SrNumField(
                      key: ValueKey('nd-$_resetGen'),
                      hint: '30',
                      value: _f.notifDays,
                      enabled:
                          _f.notifDateFrom == null && _f.notifDateTo == null,
                      onChanged:
                          (v) => setState(() => _f.notifDays = v?.toInt()),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const SrLabel('Or explicit notification date range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.notifDateFrom,
                  last: _f.notifDateTo,
                  enabled: _f.notifDays == null,
                  onChanged:
                      (d) => setState(() {
                        _f.notifDateFrom = d;
                        if (d != null) _f.notifDays = null;
                      }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.notifDateTo,
                  first: _f.notifDateFrom,
                  enabled: _f.notifDays == null,
                  onChanged:
                      (d) => setState(() {
                        _f.notifDateTo = d;
                        if (d != null) _f.notifDays = null;
                      }),
                ),
              ),
            ],
          ),
          const SrDivider(),
          SrLookupField(
            label: 'Campaign IDs',
            hint: 'BATCH… ids',
            icon: Icons.campaign_rounded,
            color: SR.rose,
            selected: _f.uniqueNotificationIds,
            loader: (_, __) async => (const <SrLookup>[], false),
            onChanged: (v) => setState(() => _f.uniqueNotificationIds = v),
          ),
          const SizedBox(height: 12),
          SrLookupField(
            label: 'Notification Products',
            hint: 'Search products',
            icon: Icons.local_offer_rounded,
            color: SR.amber,
            selected: _f.notifProductIds,
            loader: widget.loadProducts,
            onChanged: (v) => setState(() => _f.notifProductIds = v),
          ),
        ],
      ),
    );
  }

  // 9 ── Assignment ────────────────────────────────────────────────────────
  Widget _assignmentSection() {
    return SrSectionCard(
      icon: Icons.map_rounded,
      color: SR.accentDeep,
      title: 'Assignment',
      subtitle: 'Cluster and sales team',
      count: _f.assignmentCount,
      child: Column(
        children: [
          SrLookupField(
            label: 'Cluster',
            hint: 'Select clusters',
            icon: Icons.location_on_rounded,
            color: SR.rose,
            selected: _f.clusters,
            loader: widget.loadClusters,
            onChanged: (v) => setState(() => _f.clusters = v),
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Team',
            hint: 'Select teams',
            icon: Icons.badge_rounded,
            color: SR.amber,
            selected: _f.teams,
            loader: widget.loadTeams,
            onChanged: (v) => setState(() => _f.teams = v),
          ),
        ],
      ),
    );
  }

  void _clearPurchaseFilters() {
    _f.categoryType = null;
    _f.productCategories.clear();
    _f.qsProducts.clear();
    _f.productVariants.clear();
    _f.customerType.clear();
    _f.productBought.clear();
    _f.productNotBought.clear();
    _f.categoryBought.clear();
    _f.categoryNotBought.clear();
    _f.boughtTogether.reset();
    _f.purchaseFrequency.clear();
    _f.daysSincePurchase = null;
    _f.minDaysSincePurchase = null;
    _f.lastPurchaseDateFrom = null;
    _f.lastPurchaseDateTo = null;
    _f.firstPurchaseDateFrom = null;
    _f.firstPurchaseDateTo = null;
    _f.newCustomer = false;
    _f.newCustomerDays = null;
    _f.repeatCustomer = false;
    _f.frequencyTrend = null;
    _f.spendTrend = null;
    _f.trendDays = null;
    _f.minChangePct = null;
    _f.reorderDue = false;
    _f.minPurchaseDays = null;
    _f.minOrderCount = null;
    _f.maxOrderCount = null;
    _f.minAov = null;
    _f.maxAov = null;
    _f.minPurchaseValue = null;
    _f.maxPurchaseValue = null;
    _f.minLtv = null;
    _f.maxLtv = null;
    _f.minLast30DaysPurchase = null;
    _f.maxLast30DaysPurchase = null;
    _f.minTotalPurchase = null;
    _f.maxTotalPurchase = null;
    _f.minArpu = null;
    _f.maxArpu = null;
    _f.quantityOperator = null;
    _f.quantityValue = null;
    _f.minCategoryCount = null;
    _f.maxCategoryCount = null;
    _f.orderDayPattern.clear();
    _f.dayOfWeek.clear();
    _f.dayOfMonth.clear();
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Small helper widgets
// ─────────────────────────────────────────────────────────────────────────

/// Option chips shown as separate small rectangular cards with a light gap
/// between each one (single or multi — caller handles the logic).
class _SrSegment extends StatelessWidget {
  final List<SrOption> options;
  final Set<String> selected;
  final ValueChanged<String> onTap;
  final bool expand; // true → fills the row, cards share the width
  final bool showIcons; // show each option's icon before its label
  final int? perRow; // null → all options in one row; else wrap in grid rows

  const _SrSegment({
    required this.options,
    required this.selected,
    required this.onTap,
    this.expand = false,
    this.showIcons = false,
    this.perRow,
  });

  static const double _gap = 6; // light separation between cards

  @override
  Widget build(BuildContext context) {
    Widget card(SrOption o) {
      final on = selected.contains(o.value);
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => onTap(o.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: BoxDecoration(
            color: on ? o.color : SR.field,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: on ? o.color : SR.border, width: 1),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showIcons && o.icon != null) ...[
                  Icon(o.icon, size: 15, color: on ? SR.white : o.color),
                  const SizedBox(width: 5),
                ],
                Text(
                  o.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: on ? SR.white : SR.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Always a single row: every card shares the width equally and the
    // label text scales down if needed, so nothing wraps onto a second line.
    final n = perRow ?? options.length;
    final rows = <List<SrOption>>[];
    for (var i = 0; i < options.length; i += n) {
      rows.add(
        options.sublist(i, i + n > options.length ? options.length : i + n),
      );
    }
    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: _gap),
          Row(
            children: [
              for (var i = 0; i < n; i++) ...[
                if (i > 0) const SizedBox(width: _gap),
                Expanded(
                  child:
                      i < rows[r].length
                          ? card(rows[r][i])
                          : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// Compact Any / All toggle that sits at the end of a field's label row.
class _SrAnyAll extends StatelessWidget {
  final String value; // 'any' | 'all'
  final ValueChanged<String> onChanged;
  final bool enabled;

  const _SrAnyAll({
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    Widget seg(String v, String label) {
      final on = value == v;
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: enabled ? () => onChanged(v) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: on ? SR.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: on ? SR.white : SR.inkSoft,
            ),
          ),
        ),
      );
    }

    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: SR.field,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [seg('any', 'Any'), seg('all', 'All')],
        ),
      ),
    );
  }
}

/// Tappable checkbox with a label (used for compact boolean filters).
class _CheckRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  const _CheckRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: enabled ? () => onChanged(!value) : null,
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: value,
              activeColor: SR.accent,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5),
              ),
              onChanged: enabled ? (v) => onChanged(v ?? false) : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: enabled ? SR.ink : SR.inkSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: enabled ? SR.ink : SR.inkSoft,
            ),
          ),
        ),
        Switch.adaptive(
          value: value,
          activeColor: SR.accent,
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }
}
