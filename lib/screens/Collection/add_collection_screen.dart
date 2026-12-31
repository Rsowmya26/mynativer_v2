// lib/screens/admin/add_collection_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../services/api_service.dart';
import 'healthy_shopping_screen.dart';
import '../Users/UserSubscriptionScreen.dart';
import '../call_log_modal.dart';
import '../package/package_activation.dart';
import '../package/package_orders_screen.dart' show PackageOrdersScreen;
import '../LiveOrders/cart_payment_link_screen.dart';

/// Blocks any edit that would make the amount field exceed 99999.99 — caps
/// the whole-number part at 5 digits and the decimal part at 2 digits, and
/// rejects the keystroke outright if the resulting value parses above the
/// ceiling. Keeps the collection amount within a sane, single-transaction
/// range at the point of entry rather than only at submit time.
class _MaxAmountInputFormatter extends TextInputFormatter {
  static const double _ceiling = 99999.99;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) return newValue;

    // Only digits and a single decimal point are allowed.
    if (!RegExp(r'^\d*\.?\d*$').hasMatch(text)) return oldValue;

    final parts = text.split('.');
    if (parts[0].length > 5) return oldValue; // max 5 digits before "."
    if (parts.length > 2) return oldValue; // only one "."
    if (parts.length == 2 && parts[1].length > 2)
      return oldValue; // max 2 digits after "."

    final parsed = double.tryParse(text);
    if (parsed != null && parsed > _ceiling) return oldValue;

    return newValue;
  }
}

/// Converts a raw exception/error into a short, human-friendly message —
/// never surfaces a URL, stack trace, or technical exception type to the
/// customer-facing UI. Falls back to a generic connectivity message when
/// the raw text looks technical (contains a URL, a scheme, or an
/// exception-style token) rather than a message a backend meant for display.
String _friendlyError(Object e) {
  var msg = e.toString().replaceFirst('Exception: ', '').trim();
  final looksTechnical = RegExp(
    r'https?://|www\.|SocketException|FormatException|TimeoutException|HandshakeException|XMLHttpRequest|ClientException|Failed host lookup|Connection (refused|reset|closed)|errno|status code',
    caseSensitive: false,
  ).hasMatch(msg);
  if (msg.isEmpty || looksTechnical) {
    return 'Something went wrong. Please check your connection and try again.';
  }
  return msg;
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS  –  sourced from get_customer_collection_dashboard
// ─────────────────────────────────────────────────────────────────────────────

/// One row in account_ledger. Also doubles as the model for a single item
/// inside a grouped (`is_grouped: true`) row's `items` array — the shape is
/// the same, just missing a handful of the group-only fields.
class _LedgerRow {
  final String billId;
  final String date;
  final String noon;
  final String type; // "sales" | "collection"
  final String description;
  final String qty;
  final double debit;
  final double credit;
  final double balance;
  final String staffName;
  final String createdAt;
  final String categoryId;
  final String categoryName;
  final String planType;

  /// Raw `order_flag` from the API — "upcoming_orders" marks a scheduled
  /// order that has not been delivered/billed yet.
  final String orderFlag;

  // ── Grouped-order fields (guoru_id + same-day, 2+ non-Milk items) ────────
  final bool isGrouped;
  final String guoruId;
  final int itemsCount;
  final double overValue;
  final List<_LedgerRow> groupItems;

  // ── Grouped-order bill breakdown — all optional; a field renders in the
  // bill sheet/invoice only when the API actually sends a non-zero value,
  // so orders without these charges stay clean. ───────────────────────────
  final double deliveryFee;
  final double gstAmount;
  final double taxAmount;
  final double packagingFee;
  final double discountAmount;
  final String paymentMode;
  final String orderStatus;

  /// Order's payment status on collection rows: "Paid" / "Partially Paid".
  final String paymentStatusLabel;

  /// Number of items in the order, on payment and cancel-return rows.
  final int orderItemsCount;

  /// `is_cancelled` / `item_status: cancelled` from the API.
  final bool isCancelled;

  const _LedgerRow({
    required this.billId,
    required this.date,
    required this.noon,
    required this.type,
    required this.description,
    required this.qty,
    required this.debit,
    required this.credit,
    required this.balance,
    required this.staffName,
    required this.createdAt,
    required this.categoryId,
    required this.categoryName,
    this.paymentStatusLabel = '',
    this.orderItemsCount = 0,
    this.planType = '',
    this.orderFlag = '',
    this.isGrouped = false,
    this.guoruId = '',
    this.itemsCount = 1,
    this.overValue = 0,
    this.groupItems = const [],
    this.deliveryFee = 0,
    this.gstAmount = 0,
    this.taxAmount = 0,
    this.packagingFee = 0,
    this.discountAmount = 0,
    this.paymentMode = '',
    this.orderStatus = '',
    this.isCancelled = false,
  });

  bool get isCollection => type == 'collection';
  bool get isSales => type == 'sales';
  bool get isSalesReturn => type == 'sales_return';

  /// Money going back to the customer's balance.
  bool get isReturn => isSalesReturn || isCancelRefund;

  /// Payment given back for a cancelled order.
  bool get isCancelRefund => type == 'cancelled_order' && credit > 0;
  bool get isCredit => isCollection || isReturn;

  /// A cancelled line (includes a cancelled order with no payment). A paid
  /// order (`order_placed`) is always shown as a normal order.
  bool get showsCancelled =>
      type == 'cancelled_item' ||
      (isCancelled && type != 'order_placed' && !isCancelRefund);

  /// Several payments against one guoru_id. Checked from the items, because
  /// a sales group's own `type` comes from whichever row is newest.
  bool get isPaymentGroup =>
      isGrouped &&
      groupItems.isNotEmpty &&
      groupItems.every((i) => i.isCollection);

  bool get hasCancelledItems => groupItems.any((i) => i.showsCancelled);
  bool get hasReturnedItems => groupItems.any((i) => i.isReturn);

  /// True for scheduled orders (order_flag == "upcoming_orders" or
  /// type == "upcoming_order") that are not yet delivered/billed.
  bool get isUpcoming =>
      orderFlag == 'upcoming_orders' || type == 'upcoming_order';

  /// True when this row is a package/package-product line (per plan_type).
  bool get isPackagePlan =>
      planType == 'Package' || planType == 'Package_Product';

  /// True when this is a Milk-category row (PCID_00001) with no plan_type —
  /// treated as a subscription line rather than a one-off sale.
  bool get isSubscriptionPlan =>
      categoryId == 'PCID_00001' && planType.trim().isEmpty;

  /// A stable key for tracking expand/collapse state of a grouped row —
  /// guoru_id is unique per same-day order, so it's sufficient on its own.
  /// A payment group and an order group can share a guoru_id, so the kind,
  /// date and noon are part of the key.
  String get groupKey =>
      '${isPaymentGroup ? 'pay' : (groupItems.every((i) => i.isReturn) ? 'ret' : 'ord')}|$guoruId|$date|$noon|$orderFlag';

  factory _LedgerRow.fromJson(Map<String, dynamic> j) {
    final grouped = j['is_grouped'] == true;

    if (grouped) {
      final itemsRaw = j['items'] as List? ?? [];
      final items =
          itemsRaw
              .whereType<Map>()
              .map((e) => _LedgerRow.fromJson(Map<String, dynamic>.from(e)))
              .toList();
      return _LedgerRow(
        billId: '',
        date: j['date']?.toString() ?? '',
        noon: j['noon']?.toString() ?? '',
        type: j['type']?.toString() ?? '',
        description: '',
        qty: '0',
        debit: _d(j['debit']),
        credit: _d(j['credit']),
        balance: _d(j['balance']),
        staffName: j['staff_name']?.toString() ?? '',
        createdAt: j['created_at']?.toString() ?? '',
        categoryId: '',
        categoryName: '',
        planType: '',
        orderFlag: j['order_flag']?.toString() ?? '',
        paymentStatusLabel: j['payment_status_label']?.toString() ?? '',
        orderItemsCount: int.tryParse('${j['order_items_count']}') ?? 0,
        isGrouped: true,
        guoruId: j['guoru_id']?.toString() ?? '',
        itemsCount:
            (j['items_count'] is num)
                ? (j['items_count'] as num).toInt()
                : items.length,
        overValue: _d(j['over_value']),
        groupItems: items,
        deliveryFee: _d(j['delivery_fee'] ?? j['delivery_charge']),
        gstAmount: _d(j['gst_amount'] ?? j['gst']),
        taxAmount: _d(j['tax_amount'] ?? j['taxes']),
        packagingFee: _d(j['packaging_fee'] ?? j['restaurant_packaging']),
        discountAmount: _d(j['discount_amount'] ?? j['discount']),
        paymentMode: j['payment_mode']?.toString() ?? '',
        orderStatus:
            j['order_status']?.toString() ?? j['status']?.toString() ?? '',
      );
    }

    return _LedgerRow(
      billId: j['bill_id']?.toString() ?? '',
      date: j['date']?.toString() ?? '',
      noon: j['noon']?.toString() ?? '',
      type: j['type']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      qty: j['qty']?.toString() ?? '0',
      debit: _d(j['debit']),
      credit: _d(j['credit']),
      balance: _d(j['balance']),
      staffName: j['staff_name']?.toString() ?? '',
      createdAt: j['created_at']?.toString() ?? '',
      categoryId: j['product_category_id']?.toString() ?? '',
      categoryName: j['product_category_name']?.toString() ?? '',
      planType: j['plan_type']?.toString() ?? '',
      orderFlag: j['order_flag']?.toString() ?? '',
      guoruId: j['guoru_id']?.toString() ?? '',
      paymentStatusLabel: j['payment_status_label']?.toString() ?? '',
      orderItemsCount: int.tryParse('${j['order_items_count']}') ?? 0,
      isCancelled:
          j['is_cancelled'] == true ||
          j['is_cancelled']?.toString() == '1' ||
          j['item_status']?.toString() == 'cancelled',
    );
  }

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }
}

/// account_ledger.range_summary block — opening/closing/totals SCOPED to the
/// currently selected from/to date window (not lifetime).
class _RangeSummary {
  final double openingBalance;
  final double closingBalance;
  final double totalDebit;
  final double totalCredit;
  final double totalCollection;
  final double totalSalesReturn;
  final int recordCount;

  const _RangeSummary({
    required this.openingBalance,
    required this.closingBalance,
    required this.totalDebit,
    required this.totalCredit,
    required this.totalCollection,
    required this.totalSalesReturn,
    required this.recordCount,
  });

  factory _RangeSummary.fromJson(Map<String, dynamic> j) => _RangeSummary(
    openingBalance: _d(j['opening_balance']),
    closingBalance: _d(j['closing_balance']),
    totalDebit: _d(j['total_debit']),
    totalCredit: _d(j['total_credit']),
    totalCollection: _d(j['total_collection']),
    totalSalesReturn: _d(j['total_sales_return']),
    recordCount:
        (j['record_count'] is num) ? (j['record_count'] as num).toInt() : 0,
  );

  static const empty = _RangeSummary(
    openingBalance: 0,
    closingBalance: 0,
    totalDebit: 0,
    totalCredit: 0,
    totalCollection: 0,
    totalSalesReturn: 0,
    recordCount: 0,
  );

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }
}

/// One entry in subscriptions.subscriptions
class _SubscriptionItem {
  final String productName;
  final String qty;
  final String unitName;
  final String noon;
  final bool isActive;
  final String currentStatus;

  const _SubscriptionItem({
    required this.productName,
    required this.qty,
    required this.unitName,
    required this.noon,
    required this.isActive,
    required this.currentStatus,
  });

  factory _SubscriptionItem.fromJson(Map<String, dynamic> j) =>
      _SubscriptionItem(
        productName: j['product_name']?.toString() ?? '',
        qty: j['qty']?.toString() ?? '',
        unitName: j['unit_name']?.toString() ?? '',
        noon: j['noon']?.toString() ?? '',
        isActive: j['is_active'] == true,
        currentStatus: j['current_status']?.toString() ?? '',
      );
}

/// subscriptions block
class _Subscriptions {
  final bool hasSubscription;
  final String tier;
  final List<_SubscriptionItem> items;

  const _Subscriptions({
    required this.hasSubscription,
    required this.tier,
    required this.items,
  });

  factory _Subscriptions.fromJson(Map<String, dynamic> j) {
    final raw = j['subscriptions'] as List? ?? [];
    return _Subscriptions(
      hasSubscription: j['has_subscription'] == true,
      tier: j['subscription_tier']?.toString() ?? '',
      items:
          raw
              .whereType<Map>()
              .map(
                (e) => _SubscriptionItem.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList(),
    );
  }

  static const empty = _Subscriptions(
    hasSubscription: false,
    tier: '',
    items: [],
  );

  int get activeCount => items.where((s) => s.isActive).length;
}

/// One entry in packages.packages
class _PackageItem {
  final String packageName;
  final String startDate;
  final String endDate;
  final int daysUntilEnd;
  final int daysElapsed;
  final int packageDuration;
  final String endsInLabel;
  final String tier;
  final double consumedValueEstimate;
  final double packagePrice;

  const _PackageItem({
    required this.packageName,
    required this.startDate,
    required this.endDate,
    required this.daysUntilEnd,
    required this.daysElapsed,
    required this.packageDuration,
    required this.endsInLabel,
    required this.tier,
    required this.consumedValueEstimate,
    required this.packagePrice,
  });

  factory _PackageItem.fromJson(Map<String, dynamic> j) => _PackageItem(
    packageName: j['package_name']?.toString() ?? '',
    startDate: j['start_date']?.toString() ?? '',
    endDate: j['end_date']?.toString() ?? '',
    daysUntilEnd:
        (j['days_until_end'] is num) ? (j['days_until_end'] as num).toInt() : 0,
    daysElapsed:
        (j['days_elapsed'] is num) ? (j['days_elapsed'] as num).toInt() : 0,
    packageDuration:
        (j['package_duration'] is num)
            ? (j['package_duration'] as num).toInt()
            : int.tryParse(j['package_duration']?.toString() ?? '') ?? 0,
    endsInLabel: j['ends_in_label']?.toString() ?? '',
    tier: j['package_tier']?.toString() ?? '',
    consumedValueEstimate: _d(j['consumed_value_estimate']),
    packagePrice: _d(j['package_price']),
  );

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }
}

/// packages block
class _Packages {
  final bool hasPackage;
  final List<_PackageItem> items;

  const _Packages({required this.hasPackage, required this.items});

  factory _Packages.fromJson(Map<String, dynamic> j) {
    final raw = j['packages'] as List? ?? [];
    return _Packages(
      hasPackage: j['has_package'] == true,
      items:
          raw
              .whereType<Map>()
              .map((e) => _PackageItem.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
    );
  }

  static const empty = _Packages(hasPackage: false, items: []);
}

/// customer_health block
class _CustomerHealth {
  final String customerSince;
  final int activeSubscriptions;
  final int activePackages;
  final double monthlySpendEstimate;
  final String lastPurchaseDate;
  final int? daysInactive;
  final bool isActive;

  const _CustomerHealth({
    required this.customerSince,
    required this.activeSubscriptions,
    required this.activePackages,
    required this.monthlySpendEstimate,
    required this.lastPurchaseDate,
    required this.daysInactive,
    required this.isActive,
  });

  factory _CustomerHealth.fromJson(Map<String, dynamic> j) => _CustomerHealth(
    customerSince: j['customer_since']?.toString() ?? '',
    activeSubscriptions:
        (j['active_subscriptions'] is num)
            ? (j['active_subscriptions'] as num).toInt()
            : 0,
    activePackages:
        (j['active_packages'] is num)
            ? (j['active_packages'] as num).toInt()
            : 0,
    monthlySpendEstimate: _d(j['monthly_spend_estimate']),
    lastPurchaseDate: j['last_purchase_date']?.toString() ?? '',
    daysInactive:
        (j['days_inactive'] is num)
            ? (j['days_inactive'] as num).toInt()
            : null,
    isActive: j['is_active'] == true,
  );

  static const empty = _CustomerHealth(
    customerSince: '',
    activeSubscriptions: 0,
    activePackages: 0,
    monthlySpendEstimate: 0,
    lastPurchaseDate: '',
    daysInactive: null,
    isActive: false,
  );

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }
}

/// One day in upcoming_orders.days
class _UpcomingDay {
  final String date;
  final List<Map<String, dynamic>> am;
  final List<Map<String, dynamic>> pm;
  final double amQty;
  final double pmQty;

  const _UpcomingDay({
    required this.date,
    required this.am,
    required this.pm,
    required this.amQty,
    required this.pmQty,
  });

  factory _UpcomingDay.fromJson(Map<String, dynamic> j) => _UpcomingDay(
    date: j['date']?.toString() ?? '',
    am:
        (j['am'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
    pm:
        (j['pm'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
    amQty: _d(j['am_estimated_qty']),
    pmQty: _d(j['pm_estimated_qty']),
  );

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  double get totalQty => amQty + pmQty;
}

/// upcoming_orders block
class _UpcomingOrders {
  final String rangeFrom;
  final String rangeTo;
  final List<_UpcomingDay> days;

  const _UpcomingOrders({
    required this.rangeFrom,
    required this.rangeTo,
    required this.days,
  });

  factory _UpcomingOrders.fromJson(Map<String, dynamic> j) {
    final raw = j['days'] as List? ?? [];
    return _UpcomingOrders(
      rangeFrom: j['range_from']?.toString() ?? '',
      rangeTo: j['range_to']?.toString() ?? '',
      days:
          raw
              .whereType<Map>()
              .map((e) => _UpcomingDay.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
    );
  }

  static const empty = _UpcomingOrders(rangeFrom: '', rangeTo: '', days: []);
}

/// One category in estimated_spend.by_category
class _SpendCategory {
  final String name;
  final double last10DayTotal;
  final double estimatedMonthly;

  const _SpendCategory({
    required this.name,
    required this.last10DayTotal,
    required this.estimatedMonthly,
  });

  factory _SpendCategory.fromJson(Map<String, dynamic> j) => _SpendCategory(
    name: j['category_name']?.toString() ?? '',
    last10DayTotal: _d(j['last_10_day_total']),
    estimatedMonthly: _d(j['estimated_monthly']),
  );

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }
}

/// estimated_spend block
class _EstimatedSpend {
  final double dailyAverage;
  final double monthlyProjection;
  final List<_SpendCategory> byCategory;

  const _EstimatedSpend({
    required this.dailyAverage,
    required this.monthlyProjection,
    required this.byCategory,
  });

  factory _EstimatedSpend.fromJson(Map<String, dynamic> j) {
    final raw = j['by_category'] as List? ?? [];
    return _EstimatedSpend(
      dailyAverage: _d(j['daily_average']),
      monthlyProjection: _d(j['monthly_projection']),
      byCategory:
          raw
              .whereType<Map>()
              .map((e) => _SpendCategory.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
    );
  }

  static const empty = _EstimatedSpend(
    dailyAverage: 0,
    monthlyProjection: 0,
    byCategory: [],
  );

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }
}

/// billing_forecast block
class _BillingForecast {
  final double currentWeek;
  final double nextWeek;
  final double currentMonth;

  const _BillingForecast({
    required this.currentWeek,
    required this.nextWeek,
    required this.currentMonth,
  });

  factory _BillingForecast.fromJson(Map<String, dynamic> j) => _BillingForecast(
    currentWeek: _d(j['current_week']),
    nextWeek: _d(j['next_week']),
    currentMonth: _d(j['current_month']),
  );

  static const empty = _BillingForecast(
    currentWeek: 0,
    nextWeek: 0,
    currentMonth: 0,
  );

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }
}

/// user contact info block
class _UserContact {
  final String mobile;
  final String alterMobile;
  final String email;
  final String address;
  final String area;
  final String city;
  final String pincode;
  final String clusterName;
  final bool isPrepaid;
  final String customerSince;
  final String latLong;

  const _UserContact({
    required this.mobile,
    required this.alterMobile,
    required this.email,
    required this.address,
    required this.area,
    required this.city,
    required this.pincode,
    required this.clusterName,
    required this.isPrepaid,
    required this.customerSince,
    this.latLong = '',
  });

  factory _UserContact.fromJson(Map<String, dynamic> j) => _UserContact(
    mobile: j['mobile_number']?.toString() ?? '',
    alterMobile: j['alter_mobile_number']?.toString() ?? '',
    email: j['email_id']?.toString() ?? '',
    address: j['address']?.toString() ?? '',
    area: j['area']?.toString() ?? '',
    city: j['city']?.toString() ?? '',
    pincode: j['pincode']?.toString() ?? '',
    clusterName: j['cluster_name']?.toString() ?? '',
    isPrepaid: j['is_prepaid'] == true,
    customerSince: j['customer_since']?.toString() ?? '',
    latLong: j['lat_long']?.toString() ?? '',
  );

  static const empty = _UserContact(
    mobile: '',
    alterMobile: '',
    email: '',
    address: '',
    area: '',
    city: '',
    pincode: '',
    clusterName: '',
    isPrepaid: false,
    customerSince: '',
  );
}

/// financial_summary block
class _FinancialSummary {
  final double openingBalance;
  final double closingBalance;
  final double outstanding;
  final double totalBilled;
  final double totalCollected;
  final String lastBillDate;
  final String lastPaymentDate;
  // Upcoming (not yet billed) orders folded into the summary.
  final double upcomingAmount;
  final double? projectedClosingBalance;

  const _FinancialSummary({
    required this.openingBalance,
    required this.closingBalance,
    required this.outstanding,
    required this.totalBilled,
    required this.totalCollected,
    required this.lastBillDate,
    required this.lastPaymentDate,
    this.upcomingAmount = 0,
    this.projectedClosingBalance,
  });

  factory _FinancialSummary.fromJson(Map<String, dynamic> j) =>
      _FinancialSummary(
        openingBalance: _d(j['opening_balance']),
        closingBalance: _d(j['closing_balance']),
        outstanding: _d(j['outstanding']),
        totalBilled: _d(j['total_billed']),
        totalCollected: _d(j['total_collected']),
        lastBillDate: j['last_bill_date']?.toString() ?? '',
        lastPaymentDate: j['last_payment_date']?.toString() ?? '',
        upcomingAmount: _d(j['upcoming_amount']),
        projectedClosingBalance:
            j['projected_closing_balance'] == null
                ? null
                : _d(j['projected_closing_balance']),
      );

  /// Balance including upcoming orders (falls back to the posted balance
  /// when the API doesn't send the projection).
  double get balanceWithUpcoming => projectedClosingBalance ?? closingBalance;

  static double _d(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }
}

/// Full dashboard response
class _CustomerDashboard {
  final _FinancialSummary financialSummary;
  final _RangeSummary rangeSummary;
  final String ledgerFrom;
  final String ledgerTo;
  final List<_LedgerRow> ledgerRows;
  final int ledgerCurrentPage;
  final int ledgerTotalPages;
  final int ledgerPerPage;
  final int ledgerTotalRecords;
  final double packageSpend;
  final double subscriptionSpend;
  final double othersSpend;
  final _Subscriptions subscriptions;
  final _Packages packages;
  final _CustomerHealth customerHealth;
  final _UpcomingOrders upcomingOrders;
  final _EstimatedSpend estimatedSpend;
  final _BillingForecast billingForecast;
  final List<Map<String, dynamic>> alerts;
  final _UserContact userContact;

  const _CustomerDashboard({
    required this.financialSummary,
    required this.rangeSummary,
    required this.ledgerFrom,
    required this.ledgerTo,
    required this.ledgerRows,
    this.ledgerCurrentPage = 1,
    this.ledgerTotalPages = 1,
    this.ledgerPerPage = 25,
    this.ledgerTotalRecords = 0,
    this.packageSpend = 0,
    this.subscriptionSpend = 0,
    this.othersSpend = 0,
    required this.subscriptions,
    required this.packages,
    required this.customerHealth,
    required this.upcomingOrders,
    required this.estimatedSpend,
    required this.billingForecast,
    required this.alerts,
    required this.userContact,
  });

  factory _CustomerDashboard.fromJson(Map<String, dynamic> data) {
    final fs = _FinancialSummary.fromJson(
      Map<String, dynamic>.from(data['financial_summary'] ?? {}),
    );
    final al = data['account_ledger'] as Map<String, dynamic>? ?? {};
    final dr = al['date_range'] as Map<String, dynamic>? ?? {};
    final rs = al['range_summary'] as Map<String, dynamic>?;
    final rawRows = al['rows'] as List? ?? [];
    final rows =
        rawRows
            .whereType<Map>()
            .map((e) => _LedgerRow.fromJson(Map<String, dynamic>.from(e)))
            .toList();
    final pg = al['pagination'] as Map<String, dynamic>? ?? {};
    int _i(dynamic v) =>
        (v is num) ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;
    double _dd(dynamic v) {
      if (v == null) return 0.0;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString()) ?? 0.0;
    }

    final sb = al['spend_breakdown'] as Map<String, dynamic>? ?? {};
    final subs = _Subscriptions.fromJson(
      Map<String, dynamic>.from(data['subscriptions'] ?? {}),
    );
    final pkgs = _Packages.fromJson(
      Map<String, dynamic>.from(data['packages'] ?? {}),
    );
    final health = _CustomerHealth.fromJson(
      Map<String, dynamic>.from(data['customer_health'] ?? {}),
    );
    final upcoming =
        data['upcoming_orders'] != null
            ? _UpcomingOrders.fromJson(
              Map<String, dynamic>.from(data['upcoming_orders']),
            )
            : _UpcomingOrders.empty;
    final spend =
        data['estimated_spend'] != null
            ? _EstimatedSpend.fromJson(
              Map<String, dynamic>.from(data['estimated_spend']),
            )
            : _EstimatedSpend.empty;
    final forecast =
        data['billing_forecast'] != null
            ? _BillingForecast.fromJson(
              Map<String, dynamic>.from(data['billing_forecast']),
            )
            : _BillingForecast.empty;
    final rawAlerts = data['alerts'] as List? ?? [];
    final alertsList =
        rawAlerts
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
    final contact =
        data['user'] != null
            ? _UserContact.fromJson(Map<String, dynamic>.from(data['user']))
            : _UserContact.empty;
    return _CustomerDashboard(
      financialSummary: fs,
      rangeSummary:
          rs != null ? _RangeSummary.fromJson(rs) : _RangeSummary.empty,
      ledgerFrom: dr['from']?.toString() ?? '',
      ledgerTo: dr['to']?.toString() ?? '',
      ledgerRows: rows,
      ledgerCurrentPage: _i(pg['current_page'] ?? 1),
      ledgerTotalPages: _i(pg['total_pages'] ?? 1),
      ledgerPerPage: _i(pg['per_page'] ?? 25),
      ledgerTotalRecords: _i(pg['total_records'] ?? rows.length),
      packageSpend: _dd(sb['package']),
      subscriptionSpend: _dd(sb['subscription']),
      othersSpend: _dd(sb['others']),
      subscriptions: subs,
      packages: pkgs,
      customerHealth: health,
      upcomingOrders: upcoming,
      estimatedSpend: spend,
      billingForecast: forecast,
      alerts: alertsList,
      userContact: contact,
    );
  }

  /// Whether another page of ledger rows is available.
  bool get hasMoreLedgerPages => ledgerCurrentPage < ledgerTotalPages;

  /// Returns a copy with extra ledger rows appended (used for "Load More")
  /// and the pagination cursor advanced to the newly-fetched page.
  _CustomerDashboard withAppendedLedgerPage(_CustomerDashboard next) {
    return _CustomerDashboard(
      financialSummary: financialSummary,
      rangeSummary: rangeSummary,
      ledgerFrom: ledgerFrom,
      ledgerTo: ledgerTo,
      ledgerRows: [...ledgerRows, ...next.ledgerRows],
      ledgerCurrentPage: next.ledgerCurrentPage,
      ledgerTotalPages: next.ledgerTotalPages,
      ledgerPerPage: next.ledgerPerPage,
      ledgerTotalRecords: next.ledgerTotalRecords,
      packageSpend: next.packageSpend,
      subscriptionSpend: next.subscriptionSpend,
      othersSpend: next.othersSpend,
      subscriptions: subscriptions,
      packages: packages,
      customerHealth: customerHealth,
      upcomingOrders: upcomingOrders,
      estimatedSpend: estimatedSpend,
      billingForecast: billingForecast,
      alerts: alerts,
      userContact: userContact,
    );
  }

  /// Only collection-type rows (for history section)
  List<_LedgerRow> get collectionRows =>
      ledgerRows.where((r) => r.isCollection).toList();

  /// Only sales-type rows (for the day table)
  List<_LedgerRow> get salesRows => ledgerRows.where((r) => r.isSales).toList();

  double get totalDebits => ledgerRows.fold(0, (s, r) => s + r.debit);
  double get totalCredits => ledgerRows.fold(0, (s, r) => s + r.credit);
}

// ─────────────────────────────────────────────────────────────────────────────
// Week helper model (unchanged – loaded from get_week_list)
// ─────────────────────────────────────────────────────────────────────────────
class _WeekItem {
  final String weekName;
  final String startDate;
  final String endDate;

  const _WeekItem({
    required this.weekName,
    required this.startDate,
    required this.endDate,
  });

  factory _WeekItem.fromJson(Map<String, dynamic> j) => _WeekItem(
    weekName: j['week_name']?.toString() ?? '',
    startDate: j['start_date']?.toString() ?? '',
    endDate: j['end_date']?.toString() ?? '',
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class AddCollectionScreen extends StatefulWidget {
  /// Called on mount with `true` so the parent can hide its bottom nav bar
  /// for this screen, and with `false` on dispose to restore it.
  final ValueChanged<bool>? onScreenActive;

  /// When true (i.e. reached via the CRM department), the FAB opens the
  /// Call Log sheet. When false (reached via the Admin department), the
  /// FAB opens the Add Collection/Payment sheet instead.
  final bool isCrmMode;

  /// When true, this screen was opened directly from a specific user's
  /// card (e.g. the User List screen). In that case [fromUserId] /
  /// [fromUserName] are pre-selected on open and the customer search bar
  /// is hidden entirely, since the customer is already known.
  final bool isFromUser;
  final String? fromUserId;
  final String? fromUserName;

  const AddCollectionScreen({
    super.key,
    this.onScreenActive,
    this.isCrmMode = false,
    this.isFromUser = false,
    this.fromUserId,
    this.fromUserName,
  });

  @override
  State<AddCollectionScreen> createState() => _AddCollectionScreenState();
}

class _AddCollectionScreenState extends State<AddCollectionScreen> {
  final ApiService _apiService = ApiService();

  // ── Design tokens ──────────────────────────────────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF5F7FB);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _salesColor = Color(0xFF0284C7);
  static const Color _salesBg = Color(0xFFE0F2FE);
  static const Color _colColor = Color(0xFF10B981);
  static const Color _colBg = Color(0xFFD1FAE5);
  // Colour code: green = payment, pink = return, red = cancelled.
  static const Color _returnColor = Color(0xFFDB2777);
  static const Color _returnBg = Color(0xFFFCE7F3);
  static const Color _cancelBg = Color(0xFFFEE2E2);
  // Clock badge shown on upcoming (scheduled, not yet billed) orders
  static const Color _upcomingColor = Color(0xFFD97706);

  // Subtle background tints so Subscription vs Package cards are
  // distinguishable at a glance by colour, not just by icon/label.
  // Subscriptions use the same amber/orange identity as the "Subs" plan
  // tag on ledger rows (see _rowAccentColor / _rowBgColor below).
  static const Color _subBgTint = Color(0xFFFFFBEB); // amber tint (lighter)
  static const Color _pkgBgTint = Color(0xFFF7F4FF); // purple tint

  // Wallet summary card header — plain blue, matching the app's primary
  // accent, kept distinct from the orange used for Active Subscriptions.
  static const Color _subsAccent = Color(0xFF3B6FFF);
  static const Color _subsAccentSoft = Color(0xFFEAEEFF);

  // Active Subscriptions identity — amber/orange, same family as the
  // "Subs" plan tag shown on individual ledger rows.
  static const Color _subsTagColor = Color(0xFFD97706);
  static const Color _subsTagBg = Color(0xFFFEF3C7);

  // Invoice PDF accent — blue theme; all bold text in the invoice uses this.
  static const PdfColor _invoiceBrand = PdfColor.fromInt(0xFF3B6FFF);

  // ── State ──────────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _userList = [];
  bool _userListLoading = false;
  String _userSearchQuery = '';
  String _selectedUserId = '';
  String _selectedUserName = '';

  /// CRM speed-dial (+) open/closed.
  bool _fabOpen = false;

  /// Shows only the last 8 characters of the user ID everywhere in the UI and PDF
  String get _shortUserId =>
      _selectedUserId.length > 8
          ? '...${_selectedUserId.substring(_selectedUserId.length - 8)}'
          : _selectedUserId;
  final TextEditingController _userSearchCtrl = TextEditingController();

  _CustomerDashboard? _dashboard;
  bool _dashLoading = false;
  String _dashError = '';
  bool _ledgerLoadingMore = false;
  static const int _ledgerPageSize = 25;

  /// Transaction Details filter — 'all' | 'payment' | 'purchase'. Drives the
  /// radio row under the "Transaction Details" heading and is sent to the
  /// backend as `ledger_type` so filtering happens server-side (not just a
  /// client-side hide/show of already-fetched rows).
  String _ledgerFilter = 'all';

  /// guoru_id (groupKey) of ledger groups currently expanded to show items.
  final Set<String> _expandedLedgerGroups = {};

  // ── Call log (FAB) reference data — used only when widget.isCrmMode ────────
  static const List<String> _callTypeOptions = [
    'Collection Calls',
    'Offer Calls',
    'Lead Management',
    'Stopped Customers',
    'Feedback Calls',
    'User Incoming Calls',
  ];

  static const List<Map<String, String>> _quickCallOptions = [
    {'val': 'Stopped', 'lbl': 'Stopped'},
    {'val': 'Followups later', 'lbl': 'Followups later'},
    {'val': 'Out of station', 'lbl': 'Out of station'},
    {'val': 'Prepaid issue', 'lbl': 'Prepaid issue'},
    {'val': 'Delivery issue', 'lbl': 'Delivery issue'},
    {'val': 'Billing issue', 'lbl': 'Billing issue'},
    {'val': 'Quality issue', 'lbl': 'Quality issue'},
    {'val': 'Near by shop available', 'lbl': 'Near by shop available'},
    {'val': 'Shifted Home', 'lbl': 'Shifted Home'},
    {'val': 'Milk demand is low now', 'lbl': 'Milk demand is low now'},
    {'val': 'Health Issues', 'lbl': 'Health Issues'},
    {'val': 'High Price', 'lbl': 'High Price'},
    {'val': 'Converted', 'lbl': 'Converted'},
    {'val': 'Order Placed', 'lbl': 'Order Placed'},
    {'val': 'Not interested', 'lbl': 'Not interested'},
    {'val': 'Update Later', 'lbl': 'Update Later'},
    {'val': 'Interested - send details', 'lbl': 'Interested - send details'},
    {'val': 'call scheduled', 'lbl': 'Call scheduled'},
    {'val': 'ready_to_buy_milk', 'lbl': 'Ready to buy milk'},
    {'val': 'ready_to_buy_non_milk', 'lbl': 'Ready to buy non-milk'},
    {'val': '1 Missed Call', 'lbl': '1 Missed Call'},
    {'val': '2 Missed Calls', 'lbl': '2 Missed Calls'},
    {'val': '3+ Missed Calls', 'lbl': '3+ Missed Calls'},
    {'val': 'Responded Within 1 Hour', 'lbl': 'Responded Within 1 Hour'},
    {'val': 'Responded Within 2 Hours', 'lbl': 'Responded Within 2 Hours'},
    {'val': 'Responded After 3+ Hours', 'lbl': 'Responded After 3+ Hours'},
    {'val': 'others', 'lbl': 'Others'},
  ];
  static const List<Map<String, String>> _behaviourOptions = [
    {'val': 'Very Happy', 'lbl': '😊 Very Happy'},
    {'val': 'Happy', 'lbl': '😀 Happy'},
    {'val': 'Neutral', 'lbl': '😐 Neutral'},
    {'val': 'Disappointed', 'lbl': '🙁 Disappointed'},
    {'val': 'Frustrated', 'lbl': '😡 Frustrated'},
    {'val': 'Network Issue', 'lbl': '📶 Network Issue'},
    {'val': 'Disturbance', 'lbl': '🎧 Disturbance'},
    {'val': 'Polite Interaction', 'lbl': '🙂 Polite Interaction'},
    {'val': 'Rude Behavior', 'lbl': '😒 Rude Behavior'},
    {'val': 'Confused', 'lbl': '🤔 Confused'},
  ];

  static const List<Map<String, String>> _durationOptions = [
    {'val': '00:00:30', 'lbl': '30 secs'},
    {'val': '00:01:00', 'lbl': '1 min'},
    {'val': '00:02:00', 'lbl': '2 mins'},
    {'val': '00:03:00', 'lbl': '3 mins'},
    {'val': 'other', 'lbl': 'Other'},
    {'val': '00:00:00', 'lbl': 'Not Attended'},
  ];

  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _transactionIdCtrl = TextEditingController();
  final TextEditingController _remarksCtrl = TextEditingController();
  static const List<String> _paymentModes = [
    'UPI',
    'Cash',
    'Bank Transfer',
    'Card',
  ];
  String _paymentMode = '';
  bool _addLoading = false;
  String _addError = '';

  // ── Received-by employee — mandatory for Cash, optional for every other
  // payment mode. List is fetched lazily the first time the Add Payment
  // sheet is opened and cached for the rest of the session.
  List<Map<String, dynamic>> _receivedByStaffList = [];
  bool _receivedByStaffLoading = false;
  String _receivedById = '';
  String _receivedByName = '';

  Future<void> _ensureStaffListLoaded() async {
    if (_receivedByStaffList.isNotEmpty || _receivedByStaffLoading) return;
    setState(() => _receivedByStaffLoading = true);
    try {
      final raw = await _apiService.getEmployees();
      if (mounted)
        setState(
          () => _receivedByStaffList = List<Map<String, dynamic>>.from(raw),
        );
    } catch (_) {
      // Silent — the field still works as a manual fallback to the
      // logged-in staff member if the list can't be fetched.
    } finally {
      if (mounted) setState(() => _receivedByStaffLoading = false);
    }
  }

  /// Searchable employee picker for "who received this payment" — same
  /// look and feel as the staff filter list on the Collections admin screen.
  void _showReceivedByPicker(StateSetter setSheet) {
    String searchQuery = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              final filtered =
                  _receivedByStaffList.where((s) {
                    if (searchQuery.isEmpty) return true;
                    final q = searchQuery.toLowerCase();
                    final name =
                        (s['employee_name'] ?? s['staff_name'] ?? '')
                            .toString()
                            .toLowerCase();
                    final id =
                        (s['employee_id'] ?? s['staff_id'] ?? '')
                            .toString()
                            .toLowerCase();
                    return name.contains(q) || id.contains(q);
                  }).toList();
              return Container(
                height: MediaQuery.of(context).size.height * 0.65,
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 14, 6),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Received By',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: _ink,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              color: _inkLight,
                              size: 20,
                            ),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                      child: TextField(
                        onChanged: (v) => setModal(() => searchQuery = v),
                        style: const TextStyle(fontSize: 13, color: _ink),
                        decoration: InputDecoration(
                          hintText: 'Search employee…',
                          hintStyle: const TextStyle(
                            color: _inkLight,
                            fontSize: 13,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: _inkLight,
                            size: 16,
                          ),
                          filled: true,
                          fillColor: _surface,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 6,
                          ),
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
                            borderSide: const BorderSide(
                              color: _accent,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: _border),
                    Expanded(
                      child:
                          _receivedByStaffLoading &&
                                  _receivedByStaffList.isEmpty
                              ? const Center(
                                child: CircularProgressIndicator(
                                  color: _accent,
                                  strokeWidth: 2,
                                ),
                              )
                              : filtered.isEmpty
                              ? const Center(
                                child: Text(
                                  'No employees found',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: _inkLight,
                                  ),
                                ),
                              )
                              : ListView(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                children:
                                    filtered.map((s) {
                                      final id =
                                          (s['employee_id']?.toString() ??
                                                  s['staff_id']?.toString() ??
                                                  '')
                                              .trim();
                                      if (id.isEmpty)
                                        return const SizedBox.shrink();
                                      final name =
                                          s['employee_name']?.toString() ??
                                          s['staff_name']?.toString() ??
                                          '';
                                      final active = _receivedById == id;
                                      return GestureDetector(
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          setSheet(() {
                                            _receivedById = id;
                                            _receivedByName =
                                                name.isNotEmpty ? name : id;
                                          });
                                          setModal(() {});
                                          Navigator.pop(ctx);
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 18,
                                            vertical: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                active
                                                    ? const Color(0xFFEFF6FF)
                                                    : _white,
                                            border: const Border(
                                              bottom: BorderSide(
                                                color: Color(0xFFF3F4F6),
                                              ),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  name.isNotEmpty ? name : id,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight:
                                                        active
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                    color:
                                                        active ? _accent : _ink,
                                                  ),
                                                ),
                                              ),
                                              if (active)
                                                const Icon(
                                                  Icons.check_rounded,
                                                  color: _accent,
                                                  size: 18,
                                                ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }).toList(),
                              ),
                    ),
                  ],
                ),
              );
            },
          ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  String _fmtApi(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtApiStr(String s) {
    // keeps YYYY-MM-DD as-is (dashboard API expects YYYY-MM-DD)
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return s;
    try {
      return _fmtApi(DateTime.parse(s));
    } catch (_) {
      return s;
    }
  }

  // DD-MM-YYYY from DateTime
  String _fmtDDMMYYYY(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

  // DD-MM-YYYY from YYYY-MM-DD string
  String _fmtStrDDMMYYYY(String s) {
    if (s.isEmpty) return s;
    try {
      final dt = DateTime.parse(s.split(' ').first);
      return _fmtDDMMYYYY(dt);
    } catch (_) {
      final p = s.split('-');
      if (p.length == 3 && p[0].length == 4) return '${p[2]}-${p[1]}-${p[0]}';
      return s;
    }
  }

  // "Mon, 26-05-2026" for table
  String _dayLabel(String raw) {
    try {
      final dt = DateTime.parse(raw);
      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return '${days[dt.weekday - 1]}, ${_fmtDDMMYYYY(dt)}';
    } catch (_) {
      return raw;
    }
  }

  String _fmtDDMMMYYYY(DateTime d) {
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
    return '${d.day.toString().padLeft(2, '0')}-${months[d.month - 1]}-${d.year}';
  }

  String _fmtStrDDMMMYYYY(String s) {
    if (s.isEmpty) return s;
    try {
      final dt = DateTime.parse(s.split(' ').first);
      return _fmtDDMMMYYYY(dt);
    } catch (_) {
      final p = s.split('-');
      if (p.length == 3 && p[0].length == 4) {
        try {
          return _fmtDDMMMYYYY(
            DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2])),
          );
        } catch (_) {}
      }
      return s;
    }
  }

  /// Same as [_fmtStrDDMMMYYYY] but space-separated (e.g. "14 Apr 2026")
  /// instead of dash-separated — used for customer-facing bill copy.
  String _fmtStrDDMMMYYYYSpaced(String s) {
    if (s.isEmpty) return s;
    return _fmtStrDDMMMYYYY(s).replaceAll('-', ' ');
  }

  String _chipLabel(DateTime d) => _fmtDDMMYYYY(d);
  String _chipLabelStr(String s) => _fmtStrDDMMYYYY(s);

  String _fmtWeekName(String from, String to) {
    if (from.isEmpty && to.isEmpty) return 'Last 90 days';
    return '${_fmtStrDDMMYYYY(from)} – ${_fmtStrDDMMYYYY(to)}';
  }

  String _fmtAmt(double v) {
    final s = v.abs().toStringAsFixed(2);
    final parts = s.split('.');
    final intPart = parts[0];
    final dec = '.${parts[1]}';
    final len = intPart.length;
    if (len <= 3) return '${v < 0 ? '-' : ''}$intPart$dec';
    final last3 = intPart.substring(len - 3);
    final rest = intPart.substring(0, len - 3);
    final rc = rest.replaceAllMapped(
      RegExp(r'(\d{1,2})(?=(\d{2})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return '${v < 0 ? '-' : ''}$rc,$last3$dec';
  }

  String _fmtAmtRs(double v) => '₹ ${_fmtAmt(v)}';

  // ── Lifecycle ──────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    // Tell parent to hide its bottom nav while this screen is active
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onScreenActive?.call(true);
    });
    if (widget.isFromUser && (widget.fromUserId ?? '').isNotEmpty) {
      _selectedUserId = widget.fromUserId!;
      _selectedUserName = widget.fromUserName ?? '';
      _loadDashboard();
    }
    _loadUsers();
  }

  @override
  void dispose() {
    widget.onScreenActive?.call(false);
    _userSearchCtrl.dispose();
    _amountCtrl.dispose();
    _transactionIdCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  // ── API ────────────────────────────────────────────────────────────────────
  Future<void> _loadUsers() async {
    setState(() => _userListLoading = true);
    try {
      final res = await _apiService.callApi(
        requestTag: 'user_dropdown_list',
        vcon: {'per_page': 500, 'is_active': 1},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      final raw =
          content['users'] ?? content['user_list'] ?? content['data'] ?? [];
      if (raw is List && mounted) {
        setState(() {
          _userList =
              raw
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
          _userListLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _userListLoading = false);
    }
  }

  /// Single API call replacing both get_collection_list + get_collection_history.
  /// Always fetches page 1 — used on initial load and whenever the selected
  /// customer changes or a collection is added.
  Future<void> _loadDashboard() async {
    if (_selectedUserId.isEmpty) return;
    setState(() {
      _dashLoading = true;
      _dashError = '';
    });
    try {
      final res = await _apiService.callApi(
        requestTag: 'get_customer_collection_dashboard',
        vcon: {
          'user_id': _selectedUserId,
          'ledger_page': 1,
          'ledger_limit': _ledgerPageSize,
          'ledger_type': _ledgerFilter,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        setState(() {
          _dashError =
              content['message']?.toString() ?? 'Failed to load dashboard';
          _dashLoading = false;
        });
        return;
      }
      final data = content['data'] as Map<String, dynamic>? ?? {};
      setState(() {
        _dashboard = _CustomerDashboard.fromJson(data);
        _dashLoading = false;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _dashError = _friendlyError(e);
          _dashLoading = false;
        });
    }
  }

  /// Switches the Transaction Details filter (All / Payment / Purchases) and
  /// re-fetches the dashboard from page 1 with the new `ledger_type`, since
  /// filtering happens server-side.
  void _onLedgerFilterChanged(String value) {
    if (_ledgerFilter == value || _dashLoading) return;
    HapticFeedback.selectionClick();
    setState(() {
      _ledgerFilter = value;
      _expandedLedgerGroups.clear();
    });
    _loadDashboard();
  }

  /// Fetches the next page of ledger rows (25 at a time) and appends them
  /// to the currently-loaded dashboard, for the "Load More" button.
  Future<void> _loadMoreLedger() async {
    final d = _dashboard;
    if (d == null || _selectedUserId.isEmpty) return;
    if (!d.hasMoreLedgerPages || _ledgerLoadingMore) return;
    setState(() => _ledgerLoadingMore = true);
    try {
      final res = await _apiService.callApi(
        requestTag: 'get_customer_collection_dashboard',
        vcon: {
          'user_id': _selectedUserId,
          'ledger_page': d.ledgerCurrentPage + 1,
          'ledger_limit': _ledgerPageSize,
          'ledger_type': _ledgerFilter,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        if (mounted) {
          setState(() => _ledgerLoadingMore = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                content['message']?.toString() ?? 'Could not load more',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
      final data = content['data'] as Map<String, dynamic>? ?? {};
      final next = _CustomerDashboard.fromJson(data);
      if (!mounted) return;
      setState(() {
        _dashboard = d.withAppendedLedgerPage(next);
        _ledgerLoadingMore = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _ledgerLoadingMore = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_friendlyError(e)),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Opens the bottom-sheet order tracking timeline for a given bill_id.
  /// Backed by get_bill_tracking.php — 5 stages (Order Placed, Packing
  /// Approval, Packed, Delivery Approval, Delivered), timestamps only.
  ///
  /// [row] is the single (non-grouped) ledger row this bill belongs to —
  /// it's optional only for backward compatibility, but whenever it's
  /// available it powers the "Download Invoice" button in the sheet, since
  /// a standalone item's invoice needs its own qty/amount/date/category.
  void _showBillTracking(
    String billId, [
    String productName = '',
    _LedgerRow? row,
    String parentGuoruId = '',
  ]) {
    // Items inside a payment group carry no guoru_id of their own.
    final guoruId =
        (row?.guoruId.isNotEmpty ?? false) ? row!.guoruId : parentGuoruId;
    final partlyPaid = row?.paymentStatusLabel == 'Partially Paid';
    // Payment and return rows open the whole order: items, payment, changes.
    final wantsSummary =
        partlyPaid ||
        (row?.isCollection ?? false) ||
        (row?.isReturn ?? false);
    // Cancel Return rows have no bill_id; open them by guoru_id.
    if (billId.isEmpty && !(wantsSummary && guoruId.isNotEmpty)) return;
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _BillTrackingSheet(
            apiService: _apiService,
            billId: billId,
            guoruId: wantsSummary ? guoruId : '',
            productName: productName,
            initialPlanType: row?.planType ?? '',
            initialIsSubscription: row?.isSubscriptionPlan ?? false,
            onDownloadInvoice:
                row == null
                    ? null
                    : () => _downloadInvoice(
                      orderId: row.billId.isNotEmpty ? row.billId : billId,
                      orderDate: row.date,
                      items: [row],
                    ),
          ),
    );
  }

  /// Opens the full itemised order sheet for a grouped ledger row — the
  /// Swiggy/Blinkit-style "View Bill" screen with a line-by-line breakdown
  /// and the invoice download action for the whole order.
  void _showGroupOrderBill(_LedgerRow row) {
    HapticFeedback.lightImpact();
    Future<void> downloadInvoice() => _downloadInvoice(
      orderId: row.guoruId.isNotEmpty ? row.guoruId : row.date,
      orderDate: row.date,
      items: row.groupItems,
      deliveryFee: row.deliveryFee,
      gstAmount: row.gstAmount,
      taxAmount: row.taxAmount,
      packagingFee: row.packagingFee,
      discountAmount: row.discountAmount,
      paymentMode: row.paymentMode,
      // A fully returned order totals 0, not the item sum.
      billTotalOverride:
          row.overValue > 0 || row.hasReturnedItems
              ? (row.overValue > 0 ? row.overValue : 0.0)
              : null,
    );
    // Same single sheet as a payment row.
    if (row.guoruId.isNotEmpty) {
      final billIds = row.groupItems
          .map((i) => i.billId)
          .where((id) => id.isNotEmpty);
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder:
            (_) => _BillTrackingSheet(
              apiService: _apiService,
              billId: billIds.isEmpty ? '' : billIds.first,
              guoruId: row.guoruId,
              invoiceWithSummary: true,
              onDownloadInvoice: downloadInvoice,
            ),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _GroupOrderBillSheet(
            order: row,
            customerName: _selectedUserName,
            customerId: _shortUserId,
            onDownloadInvoice: downloadInvoice,
          ),
    );
  }

  /// Builds a simple, printable invoice PDF for one or more ledger lines
  /// and hands it to the OS share/print sheet via `Printing.sharePdf`.
  ///
  /// Kept deliberately minimal but complete — the fields a customer or an
  /// accounts team actually needs to reconcile a bill: who it's for, what
  /// was bought, how much each line and the order came to, and the running
  /// account balance right after it, since Hyviun bills against a running
  /// wallet rather than settling each order on the spot.
  Future<void> _downloadInvoice({
    required String orderId,
    required String orderDate,
    required List<_LedgerRow> items,
    double deliveryFee = 0,
    double gstAmount = 0,
    double taxAmount = 0,
    double packagingFee = 0,
    double discountAmount = 0,
    String paymentMode = '',
    double? billTotalOverride,
  }) async {
    if (items.isEmpty) return;
    HapticFeedback.mediumImpact();
    try {
      final itemTotal = items.fold<double>(0, (sum, it) => sum + it.debit);
      final billTotal =
          billTotalOverride ??
          (itemTotal +
              deliveryFee +
              gstAmount +
              taxAmount +
              packagingFee -
              discountAmount);
      final returnedTotal = items
          .where((i) => i.isReturn)
          .fold<double>(0, (sum, i) => sum + i.credit);
      final balanceAfter = items.last.balance;
      final doc = pw.Document();

      const brandColor = _invoiceBrand;
      const headerBg = PdfColors.grey200;
      const boxBorder = PdfColors.grey300;

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(40),
          build:
              (ctx) => pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // ── Header: brand + date only (no internal bill/order id) ────
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'Hyviun',
                            style: pw.TextStyle(
                              fontSize: 24,
                              fontWeight: pw.FontWeight.bold,
                              color: brandColor,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            'Tax Invoice',
                            style: const pw.TextStyle(
                              fontSize: 11,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ],
                      ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text(
                            'DATE',
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: brandColor,
                              letterSpacing: 1,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            _fmtStrDDMMYYYY(orderDate),
                            style: pw.TextStyle(
                              fontSize: 12,
                              fontWeight: pw.FontWeight.bold,
                              color: brandColor,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 10),
                  pw.Container(
                    height: 2.5,
                    width: double.infinity,
                    color: brandColor,
                  ),
                  pw.SizedBox(height: 20),
                  // ── Billed To box ──────────────────────────────────────────
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.grey50,
                      border: pw.Border.all(color: boxBorder, width: 0.6),
                      borderRadius: const pw.BorderRadius.all(
                        pw.Radius.circular(6),
                      ),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'BILLED TO',
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            fontWeight: pw.FontWeight.bold,
                            color: brandColor,
                            letterSpacing: 1,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          _selectedUserName,
                          style: pw.TextStyle(
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                            color: brandColor,
                          ),
                        ),
                        if (_dashboard != null &&
                            _dashboard!.userContact.address.isNotEmpty)
                          pw.Text(
                            _dashboard!.userContact.address,
                            style: const pw.TextStyle(
                              fontSize: 9.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        if (_dashboard != null &&
                            _dashboard!.userContact.mobile.isNotEmpty)
                          pw.Text(
                            _dashboard!.userContact.mobile,
                            style: const pw.TextStyle(
                              fontSize: 9.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 20),
                  // ── Items table — "Rs." appears only in the column headers,
                  // never repeated on every row. ────────────────────────────
                  pw.Table(
                    border: pw.TableBorder.all(color: boxBorder, width: 0.6),
                    columnWidths: const {
                      0: pw.FlexColumnWidth(4),
                      1: pw.FlexColumnWidth(1.2),
                      2: pw.FlexColumnWidth(1.6),
                      3: pw.FlexColumnWidth(1.8),
                    },
                    children: [
                      pw.TableRow(
                        decoration: const pw.BoxDecoration(color: headerBg),
                        children: [
                          _pdfCell('Item', bold: true, color: brandColor),
                          _pdfCell(
                            'Qty',
                            bold: true,
                            align: pw.TextAlign.center,
                            color: brandColor,
                          ),
                          _pdfCell(
                            'Rate (Rs.)',
                            bold: true,
                            align: pw.TextAlign.right,
                            color: brandColor,
                          ),
                          _pdfCell(
                            'Amount (Rs.)',
                            bold: true,
                            align: pw.TextAlign.right,
                            color: brandColor,
                          ),
                        ],
                      ),
                      ...items.map((it) {
                        final qtyNum = double.tryParse(it.qty) ?? 0;
                        final rate = qtyNum > 0 ? it.debit / qtyNum : it.debit;
                        return pw.TableRow(
                          children: [
                            _pdfCell(
                              '${it.description.isNotEmpty ? it.description : 'Item'}'
                              '${it.showsCancelled ? ' (Cancelled)' : ''}',
                            ),
                            _pdfCell(it.qty, align: pw.TextAlign.center),
                            _pdfCell(_fmtAmt(rate), align: pw.TextAlign.right),
                            _pdfCell(
                              _fmtAmt(it.debit),
                              align: pw.TextAlign.right,
                            ),
                          ],
                        );
                      }),
                    ],
                  ),
                  pw.SizedBox(height: 18),
                  // ── Charge breakdown — Delivery Fee and GST always show
                  // (Rs. 0 when not applicable) and are already folded into
                  // billTotal above; other optional charges stay hidden when
                  // zero so a plain order still reads cleanly. ───────────────
                  pw.Align(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Container(
                      width: 260,
                      padding: const pw.EdgeInsets.all(12),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey50,
                        border: pw.Border.all(color: boxBorder, width: 0.6),
                        borderRadius: const pw.BorderRadius.all(
                          pw.Radius.circular(6),
                        ),
                      ),
                      child: pw.Column(
                        children: [
                          _pdfBillLine('Item Total', itemTotal),
                          if (packagingFee > 0)
                            _pdfBillLine('Packaging', packagingFee),
                          _pdfBillLine('GST', gstAmount),
                          _pdfBillLine('Delivery Fee', deliveryFee),
                          if (discountAmount > 0)
                            _pdfBillLine('Discount', -discountAmount),
                          if (taxAmount > 0) _pdfBillLine('Taxes', taxAmount),
                          if (returnedTotal > 0)
                            _pdfBillLine('Returned', -returnedTotal),
                          pw.Divider(color: boxBorder),
                          pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text(
                                'Bill Total',
                                style: pw.TextStyle(
                                  fontSize: 13,
                                  fontWeight: pw.FontWeight.bold,
                                  color: brandColor,
                                ),
                              ),
                              pw.Text(
                                'Rs.${_fmtAmt(billTotal)}',
                                style: pw.TextStyle(
                                  fontSize: 13,
                                  fontWeight: pw.FontWeight.bold,
                                  color: brandColor,
                                ),
                              ),
                            ],
                          ),
                          if (paymentMode.isNotEmpty) ...[
                            pw.SizedBox(height: 4),
                            pw.Align(
                              alignment: pw.Alignment.centerRight,
                              child: pw.Text(
                                'Paid via $paymentMode',
                                style: const pw.TextStyle(
                                  fontSize: 9,
                                  color: PdfColors.grey700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  pw.SizedBox(height: 10),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.end,
                    children: [
                      pw.Text(
                        'Account balance after this bill: ',
                        style: const pw.TextStyle(
                          fontSize: 9,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.Text(
                        'Rs.${_fmtAmt(balanceAfter.abs())} ${balanceAfter > 0 ? '(Due)' : '(Credit)'}',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: brandColor,
                        ),
                      ),
                    ],
                  ),
                  pw.Spacer(),
                  pw.Divider(color: boxBorder),
                  pw.Center(
                    child: pw.Text(
                      'Billed against your Hyviun account - thank you for your business.',
                      style: const pw.TextStyle(
                        fontSize: 8,
                        color: PdfColors.grey600,
                      ),
                    ),
                  ),
                ],
              ),
        ),
      );

      await Printing.sharePdf(
        bytes: await doc.save(),
        filename: 'Invoice_$orderId.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not generate invoice: ${_friendlyError(e)}'),
            backgroundColor: _danger,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: const EdgeInsets.all(12),
          ),
        );
      }
    }
  }

  pw.Widget _pdfCell(
    String text, {
    bool bold = false,
    pw.TextAlign align = pw.TextAlign.left,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 9,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color,
        ),
      ),
    );
  }

  pw.Widget _pdfBillLine(String label, double amount) {
    final isNeg = amount < 0;
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
          ),
          pw.Text(
            '${isNeg ? '-' : ''}Rs.${_fmtAmt(amount.abs())}',
            style: const pw.TextStyle(fontSize: 9.5),
          ),
        ],
      ),
    );
  }

  Future<void> _submitCollection(
    String amount,
    String paymentMode,
    String transactionId,
    String remarks, {
    VoidCallback? onUpdate,
  }) async {
    // Ignore a second tap while the first request is still in flight.
    if (_addLoading) return;
    final parsedAmount = double.tryParse(amount);
    if (amount.isEmpty || parsedAmount == null) {
      setState(() => _addError = 'Enter a valid amount');
      return;
    }
    if (parsedAmount <= 0) {
      setState(() => _addError = 'Amount must be greater than 0');
      return;
    }
    if (parsedAmount > 99999.99) {
      setState(() => _addError = 'Amount cannot exceed ₹99,999.99');
      return;
    }
    if (_selectedUserId.isEmpty) {
      setState(() => _addError = 'Select a customer first');
      return;
    }
    if (paymentMode.isEmpty) {
      setState(() => _addError = 'Select a payment mode');
      return;
    }
    if (paymentMode != 'Cash' && transactionId.isEmpty) {
      setState(() => _addError = 'Transaction ID is required for $paymentMode');
      return;
    }
    if (paymentMode == 'Cash' && _receivedById.isEmpty) {
      setState(() => _addError = 'Select who received the cash payment');
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _addLoading = true;
      _addError = '';
    });
    onUpdate?.call(); // rebuild the bottom sheet so the button disables now
    try {
      final authCtx = await _apiService.getAuthContext();
      final profile = await _apiService.getEmployeeProfile();
      final res = await _apiService.callApi(
        requestTag: 'add_collection',
        vcon: {
          'user_id': _selectedUserId,
          'username': _selectedUserName,
          'amount': amount,
          'staff_id': authCtx['employee_id'] ?? '',
          'staff_name': profile['name'] ?? '',
          'payment_mode': paymentMode,
          if (transactionId.isNotEmpty) 'transaction_id': transactionId,
          if (remarks.isNotEmpty) 'payment_remarks': remarks,
          if (_receivedById.isNotEmpty) 'payment_received_by_id': _receivedById,
          if (_receivedByName.isNotEmpty)
            'payment_received_by_name': _receivedByName,
        },
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (!mounted) return;
      if (content['error'] == true) {
        setState(() {
          _addError = content['message'] ?? 'Failed';
          _addLoading = false;
        });
        onUpdate?.call(); // response received — re-enable the button
        return;
      }
      setState(() {
        _addLoading = false;
        _amountCtrl.clear();
        _transactionIdCtrl.clear();
        _remarksCtrl.clear();
        _paymentMode = '';
        _receivedById = '';
        _receivedByName = '';
      });
      onUpdate?.call();
      _loadDashboard(); // refresh dashboard after adding collection
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(content['message'] ?? 'Payment added successfully'),
            backgroundColor: _success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            margin: const EdgeInsets.all(12),
          ),
        );
      }
    } catch (e) {
      if (mounted)
        setState(() {
          _addError = _friendlyError(e);
          _addLoading = false;
        });
      onUpdate?.call(); // error response received — re-enable the button
    }
  }

  List<Map<String, dynamic>> get _filteredUsers {
    if (_userSearchQuery.isEmpty) return _userList;
    final q = _userSearchQuery.toLowerCase();
    return _userList.where((u) {
      final name =
          (u['first_name'] ?? u['user_name'] ?? '').toString().toLowerCase();
      final mobile = (u['mobile_number'] ?? '').toString();
      final id = (u['user_id'] ?? '').toString().toLowerCase();
      return name.contains(q) ||
          mobile.contains(_userSearchQuery) ||
          id.contains(q);
    }).toList();
  }

  // ── Add Payment FAB sheet ──────────────────────────────────────────────────
  // Call Log FAB sheet (used when reached via CRM department)
  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _danger : _success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(12),
      ),
    );
  }

  // ── Add Call Log FAB sheet ──────────────────────────────────────────────────
  Future<void> _showCallLogSheet() async {
    if (_selectedUserId.isEmpty) return;
    HapticFeedback.lightImpact();

    final userId = _selectedUserId;
    final userName = _selectedUserName;
    final mobileNumber = _dashboard?.userContact.mobile ?? '';
    final closingBalance = _dashboard?.financialSummary.closingBalance ?? 0.0;

    final descController = TextEditingController();
    final nextFollowUpController = TextEditingController(
      text: _fmtApi(DateTime.now().add(const Duration(days: 1))),
    );
    final otherDurMinsCtrl = TextEditingController();

    String interactionType = 'call';
    String? callType;
    String callStatus = 'Completed';
    String duration = '';
    bool showOtherDur = false;
    List<String> behaviours = [];
    List<String> quickOpts = [];
    bool isSubmitting = false;
    bool historyLoading = true;
    List<Map<String, dynamic>> callLogs = [];
    int callLogsCount = 0;

    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setSheet) {
              if (historyLoading) {
                historyLoading = false;
                Future.microtask(() async {
                  try {
                    final res = await _apiService.getCallLogs(userId);
                    if (!ctx.mounted) return;
                    setSheet(() {
                      callLogs = List<Map<String, dynamic>>.from(
                        (res['call_logs'] ?? []).map(
                          (e) => Map<String, dynamic>.from(e as Map),
                        ),
                      );
                      callLogsCount = (res['call_logs_count'] ?? 0) as int;
                    });
                  } catch (_) {
                    if (!ctx.mounted) return;
                    setSheet(() {});
                  }
                });
              }

              Future<void> submit() async {
                if (callType == null || callType!.isEmpty) {
                  _showSnack('Please select a Call Type', isError: true);
                  return;
                }
                if (interactionType == 'call' &&
                    quickOpts.isEmpty &&
                    descController.text.trim().isEmpty) {
                  _showSnack(
                    'Please select a quick option or enter a description',
                    isError: true,
                  );
                  return;
                }

                String finalDuration = duration;
                if (duration == 'other') {
                  final mins = int.tryParse(otherDurMinsCtrl.text.trim()) ?? 0;
                  final secs = mins * 60;
                  final h2 = secs ~/ 3600;
                  final m = (secs % 3600) ~/ 60;
                  final s = secs % 60;
                  finalDuration =
                      '${h2.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
                }

                setSheet(() => isSubmitting = true);
                try {
                  final authCtx = await _apiService.getAuthContext();
                  final profile = await _apiService.getEmployeeProfile();

                  final Map<String, dynamic> callLogData = {
                    'user_id': userId,
                    'user_name': userName,
                    'mobile_number': mobileNumber,
                    'closing_balance': closingBalance,
                    'interaction_type': interactionType,
                    'call_type': callType ?? '',
                    'call_status': callStatus,
                    'duration': finalDuration,
                    'description': descController.text.trim(),
                    'customer_behaviour': behaviours.join(', '),
                    'tag': quickOpts.join(', '),
                    'next_follow_up_date': nextFollowUpController.text.trim(),
                    'date': _fmtApi(DateTime.now()),
                    'added_staff_id': authCtx['employee_id'] ?? '',
                    'added_staff_name': profile['name'] ?? '',
                  };

                  final res = await _apiService.addCallLog(callLogData);

                  if (res['error'] == false) {
                    _showSnack(
                      res['message'] ?? 'Call log saved successfully!',
                    );
                    setSheet(() {
                      descController.clear();
                      otherDurMinsCtrl.clear();
                      quickOpts = [];
                      behaviours = [];
                      duration = '';
                      showOtherDur = false;
                      callStatus = 'Completed';
                      interactionType = 'call';
                      callType = null;
                      nextFollowUpController.text = _fmtApi(
                        DateTime.now().add(const Duration(days: 1)),
                      );
                    });
                    final r2 = await _apiService.getCallLogs(userId);
                    if (ctx.mounted) {
                      setSheet(() {
                        callLogs = List<Map<String, dynamic>>.from(
                          (r2['call_logs'] ?? []).map(
                            (e) => Map<String, dynamic>.from(e as Map),
                          ),
                        );
                        callLogsCount = (r2['call_logs_count'] ?? 0) as int;
                      });
                    }
                  } else {
                    throw Exception(
                      res['message'] ?? 'Failed to save call log',
                    );
                  }
                } catch (e) {
                  _showSnack(_friendlyError(e), isError: true);
                } finally {
                  if (ctx.mounted) setSheet(() => isSubmitting = false);
                }
              }

              return Container(
                height: MediaQuery.of(ctx).size.height * 0.92,
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 10),
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: _border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: _accentSoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.call_rounded,
                                color: _accent,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    userName,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: _ink,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    mobileNumber.isEmpty ? '-' : mobileNumber,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: _inkLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                color: _inkLight,
                                size: 20,
                              ),
                              onPressed: () => Navigator.pop(ctx),
                            ),
                          ],
                        ),
                      ),
                      const Divider(color: _border, height: 20),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                color: _surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: _border),
                              ),
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(
                                        Icons.add_circle_rounded,
                                        size: 15,
                                        color: _accent,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Add Call Log',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: _ink,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  // Interaction type + Call type
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _sheetLabel('Interaction Type'),
                                            const SizedBox(height: 6),
                                            Row(
                                              children: [
                                                _typeChip(
                                                  'call',
                                                  'Call',
                                                  interactionType,
                                                  (v) => setSheet(() {
                                                    interactionType = v;
                                                    quickOpts = [];
                                                  }),
                                                  icon: Icons.call_rounded,
                                                ),
                                                const SizedBox(width: 8),
                                                _typeChip(
                                                  'sms',
                                                  'SMS',
                                                  interactionType,
                                                  (v) => setSheet(() {
                                                    interactionType = v;
                                                    quickOpts = [];
                                                  }),
                                                  icon: Icons.sms_rounded,
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              _sheetLabel('Call Type *'),
                                              const SizedBox(height: 6),
                                              Expanded(
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    border: Border.all(
                                                      color: _border,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                    color: _white,
                                                  ),
                                                  child: DropdownButton<String>(
                                                    value: callType,
                                                    hint: const Text(
                                                      'Call Type',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: _inkLighter,
                                                      ),
                                                    ),
                                                    items:
                                                        _callTypeOptions
                                                            .map(
                                                              (
                                                                opt,
                                                              ) => DropdownMenuItem(
                                                                value: opt,
                                                                child: Text(
                                                                  opt,
                                                                  style:
                                                                      const TextStyle(
                                                                        fontSize:
                                                                            12,
                                                                      ),
                                                                ),
                                                              ),
                                                            )
                                                            .toList(),
                                                    onChanged:
                                                        (v) => setSheet(
                                                          () => callType = v,
                                                        ),
                                                    underline: const SizedBox(),
                                                    isExpanded: true,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: _ink,
                                                    ),
                                                    dropdownColor: _white,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                    isDense: true,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  _sheetLabel('Status'),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      _statusChip(
                                        'Completed',
                                        callStatus,
                                        (v) => setSheet(() => callStatus = v),
                                        _success,
                                      ),
                                      _statusChip(
                                        'Not Completed',
                                        callStatus,
                                        (v) => setSheet(() => callStatus = v),
                                        _danger,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  _sheetLabel('Duration'),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children:
                                        _durationOptions.map((d) {
                                          final sel = duration == d['val'];
                                          return GestureDetector(
                                            onTap:
                                                () => setSheet(() {
                                                  duration = d['val']!;
                                                  showOtherDur =
                                                      d['val'] == 'other';
                                                }),
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 150,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: sel ? _accent : _white,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color:
                                                      sel ? _accent : _border,
                                                ),
                                              ),
                                              child: Text(
                                                d['lbl']!,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color:
                                                      sel
                                                          ? Colors.white
                                                          : _inkLight,
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                  ),
                                  if (showOtherDur) ...[
                                    const SizedBox(height: 8),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 160,
                                      ),
                                      child: TextField(
                                        controller: otherDurMinsCtrl,
                                        keyboardType: TextInputType.number,
                                        style: const TextStyle(fontSize: 13),
                                        decoration: InputDecoration(
                                          hintText: 'Minutes',
                                          suffixText: 'mins',
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 8,
                                              ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            borderSide: const BorderSide(
                                              color: _border,
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            borderSide: const BorderSide(
                                              color: _border,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            borderSide: const BorderSide(
                                              color: _accent,
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 12),

                                  _sheetLabel('Customer Behaviour'),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children:
                                        _behaviourOptions.map((b) {
                                          final sel = behaviours.contains(
                                            b['val'],
                                          );
                                          return GestureDetector(
                                            onTap:
                                                () => setSheet(() {
                                                  if (sel)
                                                    behaviours.remove(b['val']);
                                                  else
                                                    behaviours.add(b['val']!);
                                                }),
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                milliseconds: 150,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color:
                                                    sel ? _accentSoft : _white,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color:
                                                      sel ? _accent : _border,
                                                  width: sel ? 1.5 : 1,
                                                ),
                                              ),
                                              child: Text(
                                                b['lbl']!,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                  color:
                                                      sel ? _accent : _inkLight,
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                  ),
                                  const SizedBox(height: 12),

                                  if (interactionType == 'call') ...[
                                    _sheetLabel(
                                      'Quick Options (auto-fills description)',
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children:
                                          _quickCallOptions.map((q) {
                                            final sel = quickOpts.contains(
                                              q['val'],
                                            );
                                            return GestureDetector(
                                              onTap:
                                                  () => setSheet(() {
                                                    if (sel) {
                                                      quickOpts.remove(
                                                        q['val'],
                                                      );
                                                    } else {
                                                      quickOpts.add(q['val']!);
                                                    }
                                                    descController.text =
                                                        quickOpts.join(', ');
                                                  }),
                                              child: AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 150,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      sel
                                                          ? _success
                                                              .withOpacity(0.12)
                                                          : _white,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color:
                                                        sel
                                                            ? _success
                                                            : _border,
                                                    width: sel ? 1.5 : 1,
                                                  ),
                                                ),
                                                child: Text(
                                                  q['lbl']!,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                    color:
                                                        sel
                                                            ? _success
                                                            : _inkLight,
                                                  ),
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                    ),
                                    const SizedBox(height: 12),
                                  ],

                                  _sheetLabel('Description'),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: descController,
                                    maxLines: 3,
                                    style: const TextStyle(fontSize: 13),
                                    decoration: InputDecoration(
                                      hintText: 'Enter call details…',
                                      hintStyle: const TextStyle(
                                        color: _inkLighter,
                                        fontSize: 13,
                                      ),
                                      contentPadding: const EdgeInsets.all(12),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: const BorderSide(
                                          color: _border,
                                        ),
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
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  _sheetLabel('Next Follow-up'),
                                  const SizedBox(height: 6),
                                  GestureDetector(
                                    onTap: () async {
                                      final picked = await showDatePicker(
                                        context: ctx,
                                        initialDate: DateTime.now().add(
                                          const Duration(days: 1),
                                        ),
                                        firstDate: DateTime.now(),
                                        lastDate: DateTime.now().add(
                                          const Duration(days: 365),
                                        ),
                                        builder:
                                            (c, child) => Theme(
                                              data: ThemeData.light().copyWith(
                                                colorScheme:
                                                    const ColorScheme.light(
                                                      primary: _accent,
                                                    ),
                                              ),
                                              child: child!,
                                            ),
                                      );
                                      if (picked != null) {
                                        setSheet(
                                          () =>
                                              nextFollowUpController
                                                  .text = _fmtApi(picked),
                                        );
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        border: Border.all(color: _border),
                                        borderRadius: BorderRadius.circular(10),
                                        color: _white,
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.calendar_today_rounded,
                                            size: 15,
                                            color: _accent,
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              _fmtStrDDMMMYYYY(
                                                nextFollowUpController.text,
                                              ),
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: _ink,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),

                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: isSubmitting ? null : submit,
                                      icon:
                                          isSubmitting
                                              ? const SizedBox(
                                                width: 14,
                                                height: 14,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: Colors.white,
                                                    ),
                                              )
                                              : const Icon(
                                                Icons.save_rounded,
                                                size: 16,
                                              ),
                                      label: Text(
                                        isSubmitting ? 'Saving…' : 'Save Log',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _accent,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 13,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),

                            Row(
                              children: [
                                const Icon(
                                  Icons.history_rounded,
                                  size: 15,
                                  color: _inkLight,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Call History ($callLogsCount records)',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: _ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            if (callLogs.isEmpty && !historyLoading)
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: _surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: _border),
                                ),
                                child: const Center(
                                  child: Text(
                                    'No call log records found',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: _inkLighter,
                                    ),
                                  ),
                                ),
                              )
                            else if (historyLoading)
                              const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(24),
                                  child: CircularProgressIndicator(
                                    color: _accent,
                                  ),
                                ),
                              )
                            else
                              ...callLogs.map(
                                (log) => _buildCallLogHistoryCard(log),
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

    descController.dispose();
    nextFollowUpController.dispose();
    otherDurMinsCtrl.dispose();
  }

  // ── Call log sheet helper widgets ───────────────────────────────────────────
  Widget _sheetLabel(String label) => Text(
    label,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: _inkLight,
    ),
  );

  Widget _typeChip(
    String val,
    String lbl,
    String current,
    void Function(String) onTap, {
    IconData? icon,
  }) {
    final sel = current == val;
    return GestureDetector(
      onTap: () => onTap(val),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: sel ? _accentSoft : _white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: sel ? _accent : _border,
            width: sel ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: sel ? _accent : _inkLight),
              const SizedBox(width: 6),
            ],
            Text(
              lbl,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: sel ? _accent : _inkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(
    String label,
    String current,
    void Function(String) onTap,
    Color color,
  ) {
    final sel = current == label;
    return GestureDetector(
      onTap: () => onTap(label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: sel ? color : _white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: sel ? color : _border,
            width: sel ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: sel ? Colors.white : _inkLight,
          ),
        ),
      ),
    );
  }

  Widget _buildCallLogHistoryCard(Map<String, dynamic> log) {
    final formattedDate = _fmtStrDDMMMYYYY(log['date']?.toString() ?? '');
    final itype = (log['interaction_type'] ?? 'Call').toString();
    final status = (log['call_status'] ?? '-').toString();
    final dur = log['duration']?.toString() ?? '-';
    final desc = log['description']?.toString() ?? 'No description';
    final behaviour = log['customer_behaviour']?.toString() ?? '';
    final staff = log['added_staff_name']?.toString() ?? '-';
    final callType = log['call_type']?.toString() ?? '';
    final followUp = log['next_follow_up_date']?.toString() ?? '';

    Color statusColor = _inkLighter;
    Color statusBg = _surface;
    final sl = status.toLowerCase();
    if (sl.contains('completed') && !sl.contains('not')) {
      statusColor = _success;
      statusBg = _success.withOpacity(0.1);
    } else if (sl.contains('not completed') || sl.contains('missed')) {
      statusColor = _danger;
      statusBg = _danger.withOpacity(0.1);
    }

    final icon =
        itype.toLowerCase().contains('sms')
            ? Icons.sms_rounded
            : Icons.phone_rounded;
    final iconColor = itype.toLowerCase().contains('sms') ? _success : _accent;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                formattedDate.isEmpty ? '-' : formattedDate,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 12, color: iconColor),
                  const SizedBox(width: 3),
                  Text(
                    itype,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: iconColor,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
              if (dur.isNotEmpty && dur != '-' && dur != '00:00:00')
                Text(
                  '• $dur',
                  style: const TextStyle(fontSize: 11, color: _inkLight),
                ),
            ],
          ),
          if (callType.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              callType,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _accent,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(desc, style: const TextStyle(fontSize: 12, color: _ink)),
          if (behaviour.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Behaviour: $behaviour',
              style: const TextStyle(fontSize: 11, color: _inkLight),
            ),
          ],
          if (followUp.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Next follow-up: ${_fmtStrDDMMMYYYY(followUp)}',
              style: const TextStyle(fontSize: 11, color: _inkLight),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            'By $staff',
            style: const TextStyle(fontSize: 10, color: _inkLighter),
          ),
        ],
      ),
    );
  }

  void _showAddPaymentSheet() {
    HapticFeedback.lightImpact();
    _amountCtrl.clear();
    _transactionIdCtrl.clear();
    _remarksCtrl.clear();
    setState(() {
      _addError = '';
      _paymentMode = '';
      _receivedById = '';
      _receivedByName = '';
    });
    _ensureStaffListLoaded();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: StatefulBuilder(
              builder:
                  (ctx, setSheet) => Container(
                    decoration: const BoxDecoration(
                      color: _white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            margin: const EdgeInsets.only(top: 10, bottom: 16),
                            width: 32,
                            height: 4,
                            decoration: BoxDecoration(
                              color: _border,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.payments_rounded,
                                color: _success,
                                size: 17,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Add Payment',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        // Customer info chip
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: _surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _border),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.person_outline_rounded,
                                size: 15,
                                color: _inkLight,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _selectedUserName,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: _ink,
                                      ),
                                    ),
                                    Text(
                                      _shortUserId,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: _inkLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_dashboard != null) ...[
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    const Text(
                                      'Outstanding',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: _inkLight,
                                      ),
                                    ),
                                    Text(
                                      _fmtAmtRs(
                                        _dashboard!
                                            .financialSummary
                                            .outstanding,
                                      ),
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color:
                                            _dashboard!
                                                        .financialSummary
                                                        .outstanding >
                                                    0
                                                ? _danger
                                                : _success,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Amount field
                        TextField(
                          controller: _amountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [_MaxAmountInputFormatter()],
                          autofocus: true,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                          decoration: InputDecoration(
                            hintText: '0.00',
                            hintStyle: TextStyle(
                              color: _border,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                            prefixText: '₹ ',
                            prefixStyle: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w500,
                              color: _accent.withOpacity(0.55),
                            ),
                            filled: true,
                            fillColor: _surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: _accent,
                                width: 1.5,
                              ),
                            ),
                          ),
                          onChanged: (_) {
                            if (_addError.isNotEmpty) setSheet(() {});
                          },
                        ),
                        if (_addError.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                Icons.info_outline_rounded,
                                size: 13,
                                color: _danger,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _addError,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _danger,
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 16),
                        // Payment mode — required
                        const Text(
                          'Payment Mode',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children:
                              _paymentModes.map((mode) {
                                final selected = _paymentMode == mode;
                                return GestureDetector(
                                  onTap:
                                      () => setSheet(() {
                                        _paymentMode = mode;
                                        _addError = '';
                                      }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected ? _accent : _surface,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: selected ? _accent : _border,
                                      ),
                                    ),
                                    child: Text(
                                      mode,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: selected ? _white : _inkLight,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                        ),
                        const SizedBox(height: 14),
                        // Received By — mandatory when Cash is selected, optional
                        // otherwise (UPI/Bank Transfer/Card already carry a
                        // transaction ID that identifies the payment).
                        if (_paymentMode.isNotEmpty) ...[
                          Row(
                            children: [
                              Text(
                                'Received By',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _inkLight,
                                ),
                              ),
                              if (_paymentMode == 'Cash') ...[
                                const SizedBox(width: 3),
                                const Text(
                                  '*',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _danger,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap: () => _showReceivedByPicker(setSheet),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: _surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _border),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.badge_outlined,
                                    size: 16,
                                    color: _inkLight,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _receivedByName.isNotEmpty
                                          ? _receivedByName
                                          : 'Select employee',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color:
                                            _receivedByName.isNotEmpty
                                                ? _ink
                                                : _inkLighter,
                                      ),
                                    ),
                                  ),
                                  if (_receivedByStaffLoading)
                                    const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: _accent,
                                      ),
                                    )
                                  else
                                    const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 18,
                                      color: _inkLight,
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        // Transaction ID — required for any payment mode other than Cash
                        TextField(
                          controller: _transactionIdCtrl,
                          style: const TextStyle(fontSize: 13, color: _ink),
                          decoration: InputDecoration(
                            labelText:
                                _paymentMode.isNotEmpty &&
                                        _paymentMode != 'Cash'
                                    ? 'Transaction ID *'
                                    : 'Transaction ID (optional)',
                            labelStyle: const TextStyle(
                              fontSize: 12,
                              color: _inkLight,
                            ),
                            filled: true,
                            fillColor: _surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: _accent,
                                width: 1.5,
                              ),
                            ),
                          ),
                          onChanged: (_) {
                            if (_addError.isNotEmpty)
                              setSheet(() => _addError = '');
                          },
                        ),
                        const SizedBox(height: 12),
                        // Remarks — optional
                        TextField(
                          controller: _remarksCtrl,
                          minLines: 1,
                          maxLines: 3,
                          style: const TextStyle(fontSize: 13, color: _ink),
                          decoration: InputDecoration(
                            labelText: 'Remarks (optional)',
                            labelStyle: const TextStyle(
                              fontSize: 12,
                              color: _inkLight,
                            ),
                            filled: true,
                            fillColor: _surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: _accent,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        GestureDetector(
                          onTap:
                              _addLoading
                                  ? null
                                  : () async {
                                    final amount = _amountCtrl.text.trim();
                                    final transactionId =
                                        _transactionIdCtrl.text.trim();
                                    final remarks = _remarksCtrl.text.trim();
                                    await _submitCollection(
                                      amount,
                                      _paymentMode,
                                      transactionId,
                                      remarks,
                                      onUpdate: () {
                                        if (ctx.mounted) setSheet(() {});
                                      },
                                    );
                                    if (mounted && _addError.isEmpty)
                                      Navigator.pop(ctx);
                                    setSheet(() {});
                                  },
                          child: AnimatedOpacity(
                            opacity: _addLoading ? 0.5 : 1.0,
                            duration: const Duration(milliseconds: 150),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              decoration: BoxDecoration(
                                color: _addLoading ? _inkLighter : _success,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow:
                                    _addLoading
                                        ? []
                                        : [
                                          BoxShadow(
                                            color: _success.withOpacity(0.3),
                                            blurRadius: 10,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                              ),
                              child: Center(
                                child:
                                    _addLoading
                                        ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            color: _white,
                                            strokeWidth: 2.5,
                                          ),
                                        )
                                        : const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.check_rounded,
                                              color: _white,
                                              size: 18,
                                            ),
                                            SizedBox(width: 8),
                                            Text(
                                              'Confirm Payment',
                                              style: TextStyle(
                                                fontSize: 15,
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
            ),
          ),
    );
  }

  // ── CRM speed-dial (+): Call · Message · Get Payment · Add Log ───────────────
  String get _contactMobile => _dashboard?.userContact.mobile ?? '';

  Future<void> _contactUser(String channel, {String text = ''}) async {
    final mobile = _contactMobile;
    if (mobile.isEmpty) {
      _showSnack('No mobile number available', isError: true);
      return;
    }
    Uri uri;
    if (channel == 'whatsapp') {
      final cleaned = mobile.replaceAll(RegExp(r'[^0-9]'), '');
      final number = cleaned.startsWith('91') ? cleaned : '91$cleaned';
      uri = Uri.parse(
        text.isEmpty
            ? 'https://wa.me/$number'
            : 'https://wa.me/$number?text=${Uri.encodeComponent(text)}',
      );
    } else {
      uri = Uri(
        scheme: channel,
        path: mobile,
        queryParameters: text.isEmpty ? null : {'body': text},
      );
    }
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showSnack('Could not open $channel', isError: true);
    }
  }

  /// Sends an in-app push notification to the selected customer
  /// (request: push_notification).
  Future<void> _sendNotification(String title, String text) async {
    try {
      final authCtx = await _apiService.getAuthContext();
      final profile = await _apiService.getEmployeeProfile();
      final res = await _apiService.callApi(
        requestTag: 'push_notification',
        vcon: {
          'target_app': 'hyviun',
          'title': title,
          'content': text,
          'sent_by_id': authCtx['employee_id'] ?? '',
          'sent_by_name': profile['name'] ?? '',
          'users': [
            {'user_id': _selectedUserId},
          ],
        },
        requireAuth: true,
      );
      // response may or may not be wrapped in `content`
      final content =
          res['content'] is Map
              ? Map<String, dynamic>.from(res['content'] as Map)
              : Map<String, dynamic>.from(res);
      if (content['error'] == true) {
        _showSnack(
          (content['message'] ?? 'Failed to send notification').toString(),
          isError: true,
        );
        return;
      }
      final summary = content['summary'];
      final failed = summary is Map ? (summary['failed'] ?? 0) : 0;
      final fcmSent = summary is Map ? (summary['fcm_sent'] ?? 0) : 0;
      if (failed is num && failed > 0) {
        _showSnack('Notification failed', isError: true);
      } else if (fcmSent is num && fcmSent == 0) {
        // saved in the app, but no push went out (e.g. no FCM token)
        String reason = '';
        final data = content['data'];
        if (data is List && data.isNotEmpty && data.first is Map) {
          final fcm = (data.first as Map)['fcm'];
          if (fcm is Map && fcm['error'] != null) reason = '${fcm['error']}';
        }
        _showSnack(
          reason.isEmpty
              ? 'Notification saved, push not delivered'
              : 'Notification saved, push not delivered: $reason',
          isError: true,
        );
      } else {
        _showSnack('Notification sent');
      }
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  /// Popup: pick Message / WhatsApp / Notification. Content is pre-filled from
  /// the get_call_logs response (`message_content` → subscription / package):
  ///   Message & WhatsApp → "Dear Customer, <detail>"
  ///   Notification       → title = `title`, content = `detail`
  void _showMessageDialog() {
    final userId = _selectedUserId;
    final msgCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String channel = 'sms'; // sms | whatsapp | notification
    String topic = ''; // subscription | package
    bool loading = true;
    bool started = false;
    Map<String, Map<String, dynamic>> templates = {};

    void fill() {
      final t = templates[topic];
      if (t == null) return;
      final detail = (t['detail'] ?? t['body'] ?? '').toString();
      titleCtrl.text = (t['title'] ?? '').toString();
      bodyCtrl.text = detail;
      msgCtrl.text = 'Dear Customer,\n$detail';
    }

    showDialog(
      context: context,
      builder:
          (dCtx) => StatefulBuilder(
            builder: (dCtx, setD) {
              if (!started) {
                started = true;
                Future.microtask(() async {
                  try {
                    final res = await _apiService.getCallLogs(userId);
                    final mc = res['message_content'];
                    if (mc is Map) {
                      for (final k in ['subscription', 'package']) {
                        if (mc[k] is Map) {
                          templates[k] = Map<String, dynamic>.from(mc[k]);
                        }
                      }
                    }
                  } catch (_) {}
                  if (!dCtx.mounted) return;
                  setD(() {
                    loading = false;
                    if (templates.isNotEmpty) {
                      topic = templates.keys.first;
                      fill();
                    }
                  });
                });
              }

              InputDecoration deco(String hint) => InputDecoration(
                hintText: hint,
                filled: true,
                fillColor: _surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              );

              Widget option(
                Widget icon,
                String label,
                Color tint,
                String kind,
              ) {
                final sel = channel == kind;
                return Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setD(() => channel = kind),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: sel ? _accent : Colors.transparent,
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        children: [
                          SizedBox(height: 24, child: Center(child: icon)),
                          const SizedBox(height: 4),
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              Future<void> send() async {
                if (channel == 'notification') {
                  final t = titleCtrl.text.trim();
                  final b = bodyCtrl.text.trim();
                  if (t.isEmpty || b.isEmpty) {
                    _showSnack('Enter title and content', isError: true);
                    return;
                  }
                  Navigator.pop(dCtx);
                  await _sendNotification(t, b);
                } else {
                  final m = msgCtrl.text.trim();
                  if (m.isEmpty) {
                    _showSnack('Enter a message', isError: true);
                    return;
                  }
                  Navigator.pop(dCtx);
                  await _contactUser(channel, text: m);
                }
              }

              return AlertDialog(
                backgroundColor: _white,
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 24,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                title: const Text(
                  'Message',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                content: SizedBox(
                  width: double.maxFinite,
                  child:
                      loading
                          ? const SizedBox(
                            height: 120,
                            child: Center(child: CircularProgressIndicator()),
                          )
                          : SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (templates.length > 1) ...[
                                  Wrap(
                                    spacing: 8,
                                    children:
                                        templates.keys
                                            .map(
                                              (k) => ChoiceChip(
                                                label: Text(
                                                  k == 'package'
                                                      ? 'Package'
                                                      : 'Subscription',
                                                ),
                                                selected: topic == k,
                                                onSelected:
                                                    (_) => setD(() {
                                                      topic = k;
                                                      fill();
                                                    }),
                                              ),
                                            )
                                            .toList(),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                Row(
                                  children: [
                                    option(
                                      const Icon(
                                        Icons.sms_rounded,
                                        color: _accent,
                                        size: 22,
                                      ),
                                      'Message',
                                      _accentSoft,
                                      'sms',
                                    ),
                                    const SizedBox(width: 8),
                                    option(
                                      SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CustomPaint(
                                          painter: _WhatsAppIconPainter(),
                                        ),
                                      ),
                                      'WhatsApp',
                                      _success.withOpacity(0.12),
                                      'whatsapp',
                                    ),
                                    const SizedBox(width: 8),
                                    option(
                                      const Icon(
                                        Icons.notifications_active_rounded,
                                        color: _accentDeep,
                                        size: 22,
                                      ),
                                      'Notification',
                                      _accentDeep.withOpacity(0.12),
                                      'notification',
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                if (channel == 'notification') ...[
                                  TextField(
                                    controller: titleCtrl,
                                    decoration: deco('Title'),
                                  ),
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: bodyCtrl,
                                    minLines: 3,
                                    maxLines: 5,
                                    decoration: deco('Content'),
                                  ),
                                ] else
                                  TextField(
                                    controller: msgCtrl,
                                    minLines: 4,
                                    maxLines: 6,
                                    decoration: deco('Type your message…'),
                                  ),
                              ],
                            ),
                          ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dCtx),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: loading ? null : send,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: _white,
                    ),
                    child: const Text('Send'),
                  ),
                ],
              );
            },
          ),
    ).then((_) {
      msgCtrl.dispose();
      titleCtrl.dispose();
      bodyCtrl.dispose();
    });
  }

  /// Opens only the add-log modal (not the full call-log page).
  Future<void> _openAddLog() async {
    await CallLogModal.show(
      context,
      userId: _selectedUserId,
      userName: _selectedUserName,
      mobileNumber: _contactMobile,
      closingBalance: _dashboard?.financialSummary.closingBalance ?? 0.0,
    );
    if (mounted) _loadDashboard();
  }

  /// Opens the Razorpay collection-link generator.
  Future<void> _openGetPayment() async {
    final generated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder:
            (_) => CartPaymentLinkScreen.collection(
              userId: _selectedUserId,
              userName: _selectedUserName,
            ),
      ),
    );
    if (generated == true && mounted) _loadDashboard();
  }

  Widget _buildCrmSpeedDial() {
    Widget row(
      Widget icon,
      Color tint,
      String label,
      VoidCallback onTap, {
      bool divider = true,
    }) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() => _fabOpen = false);
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(child: icon),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: _inkLight,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          if (divider)
            const Padding(
              padding: EdgeInsets.only(left: 58),
              child: Divider(height: 1, color: _border),
            ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_fabOpen) ...[
          Container(
            width: 250,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.18),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row(
                  const Icon(Icons.call_rounded, color: _accent, size: 22),
                  _accentSoft,
                  'Call',
                  _showCallLogSheet,
                ),
                row(
                  const Icon(Icons.sms_rounded, color: _success, size: 22),
                  _success.withOpacity(0.12),
                  'Message',
                  _showMessageDialog,
                ),
                row(
                  const Icon(
                    Icons.payments_rounded,
                    color: _accentDeep,
                    size: 22,
                  ),
                  _accentDeep.withOpacity(0.12),
                  'Get Payment',
                  _openGetPayment,
                ),
                row(
                  const Icon(Icons.edit_note_rounded, color: _accent, size: 24),
                  _accentSoft,
                  'Add Log',
                  _openAddLog,
                  divider: false,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        FloatingActionButton(
          onPressed: () {
            HapticFeedback.lightImpact();
            setState(() => _fabOpen = !_fabOpen);
          },
          tooltip: 'Actions',
          backgroundColor: _accent,
          elevation: 3,
          child: AnimatedRotation(
            turns: _fabOpen ? 0.125 : 0,
            duration: const Duration(milliseconds: 200),
            child: const Icon(Icons.add, color: _white, size: 30),
          ),
        ),
      ],
    );
  }

  // ── Ledger row detail sheet ───────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final scaffold = _buildScaffold(context);
    if (!widget.isCrmMode || _selectedUserId.isEmpty) return scaffold;
    return Stack(
      children: [
        scaffold,
        if (_fabOpen)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _fabOpen = false),
              child: Container(color: Colors.black.withOpacity(0.35)),
            ),
          ),
        Positioned(
          right: 16,
          bottom: MediaQuery.of(context).padding.bottom + 16,
          child: Material(
            type: MaterialType.transparency,
            child: _buildCrmSpeedDial(),
          ),
        ),
      ],
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      extendBody: true,
      // CRM mode draws its own + button/menu in build() (needs a scrim)
      floatingActionButton:
          (_selectedUserId.isNotEmpty && !widget.isCrmMode)
              ? FloatingActionButton(
                onPressed: _showAddPaymentSheet,
                tooltip: 'Add Payment',
                backgroundColor: _success,
                elevation: 3,
                child: const Icon(Icons.add, color: _white, size: 26),
              )
              : null,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget.isFromUser) _buildUserSearch(),
                    if (_selectedUserId.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _buildDashboardSection(),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: _white,
        border: const Border(bottom: BorderSide(color: _border, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: _inkLight,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'My Wallet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (_dashboard != null) ...[
            // Call
            IconButton(
              tooltip: 'Call',
              icon: const Icon(Icons.call_rounded, color: _accent, size: 22),
              onPressed: () async {
                final mobile = _dashboard!.userContact.mobile;
                if (mobile.isEmpty) return;
                final uri = Uri(scheme: 'tel', path: mobile);
                if (await canLaunchUrl(uri)) launchUrl(uri);
              },
            ),
            // SMS
            IconButton(
              tooltip: 'SMS',
              icon: const Icon(Icons.sms_rounded, color: _success, size: 22),
              onPressed: () async {
                final mobile = _dashboard!.userContact.mobile;
                if (mobile.isEmpty) return;
                final uri = Uri(scheme: 'sms', path: mobile);
                if (await canLaunchUrl(uri)) launchUrl(uri);
              },
            ),
            // WhatsApp
            IconButton(
              tooltip: 'WhatsApp',
              icon: SizedBox(
                width: 24,
                height: 24,
                child: CustomPaint(painter: _WhatsAppIconPainter()),
              ),
              onPressed: () async {
                final mobile = _dashboard!.userContact.mobile;
                if (mobile.isEmpty) return;
                final cleaned = mobile.replaceAll(RegExp(r'[^0-9]'), '');
                final number =
                    cleaned.startsWith('91') ? cleaned : '91$cleaned';
                final uri = Uri.parse('https://wa.me/$number');
                if (await canLaunchUrl(uri))
                  launchUrl(uri, mode: LaunchMode.externalApplication);
              },
            ),
            // Map / Lat-Long
            IconButton(
              tooltip: 'Open in Maps',
              icon: const Icon(
                Icons.location_on_rounded,
                color: _danger,
                size: 22,
              ),
              onPressed: () async {
                final ll = _dashboard!.userContact.latLong;
                if (ll.isEmpty) {
                  if (mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('No location available'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  return;
                }
                final parts = ll.split(',');
                final lat = parts.isNotEmpty ? parts[0].trim() : '';
                final lng = parts.length > 1 ? parts[1].trim() : '';
                final nativeUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng');
                final webUri = Uri.parse(
                  'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                );
                try {
                  await launchUrl(
                    nativeUri,
                    mode: LaunchMode.externalApplication,
                  );
                } catch (_) {
                  await launchUrl(webUri, mode: LaunchMode.externalApplication);
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionLabel(String text, IconData icon) => Row(
    children: [
      Icon(icon, size: 14, color: _inkLight),
      const SizedBox(width: 6),
      Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: _inkLight,
        ),
      ),
    ],
  );

  Widget _healthTile(String label, String value, {Color? valueColor}) =>
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 10, color: _inkLight)),
            const SizedBox(height: 3),
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: valueColor ?? _ink,
              ),
            ),
          ],
        ),
      );

  Future<void> _openUserSubscriptionScreen({bool closeSheet = false}) async {
    if (_selectedUserId.isEmpty) return;

    // If tapped from the customer info bottom sheet, close it first so it
    // doesn't keep showing stale data after we come back.
    if (closeSheet) Navigator.of(context).pop();

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => UserSubscriptionScreen(
              userId: _selectedUserId,
              userName: _selectedUserName,
              mobileNumber: _dashboard?.userContact.mobile ?? '',
            ),
      ),
    );

    // Back on this screen: reload so new/changed subscriptions show up.
    if (mounted) _loadDashboard();
  }

  /// "View Packages": opens the package orders list (package_orders_screen)
  /// locked to the selected customer, with an Add button in its top bar.
  Future<void> _openPackageOrders({bool closeSheet = false}) async {
    if (_selectedUserId.isEmpty) return;
    if (closeSheet) Navigator.of(context).pop();

    final authCtx = await _apiService.getAuthContext();
    final profile = await _apiService.getEmployeeProfile();
    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => PackageOrdersScreen(
              presetUserId: _selectedUserId,
              presetUserName: _selectedUserName,
              employee: {
                'employee_id': authCtx['employee_id']?.toString() ?? '',
                'employee_name':
                    profile['name']?.toString() ??
                    authCtx['employee_name']?.toString() ??
                    '',
              },
            ),
      ),
    );

    // Back on this screen: reload so new/changed packages show up.
    if (mounted) _loadDashboard();
  }

  /// "Add Package" tile: opens the package list (package_activation) for the
  /// selected customer, then reloads the dashboard on return.
  Future<void> _openPackageListing({bool closeSheet = false}) async {
    if (_selectedUserId.isEmpty) return;
    if (closeSheet) Navigator.of(context).pop();

    // The package screen needs the logged-in employee's id and name.
    final authCtx = await _apiService.getAuthContext();
    final profile = await _apiService.getEmployeeProfile();
    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => PackageActivationScreen(
              // Order screen opens with this customer pre-filled (read-only).
              presetUserId: _selectedUserId,
              presetUserName: _selectedUserName,
              employee: {
                'employee_id': authCtx['employee_id']?.toString() ?? '',
                'employee_name':
                    profile['name']?.toString() ??
                    authCtx['employee_name']?.toString() ??
                    '',
              },
            ),
      ),
    );

    // Back on this screen: reload so new/changed packages show up.
    if (mounted) _loadDashboard();
  }

  /// Dashed-feel call-to-action tile shown when a customer has none of
  /// something yet (no subscription / no package). Whole tile is tappable.
  Widget _buildAddCtaTile({
    required String title,
    required String subtitle,
    required Color accent,
    required Color accentSoft,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: accentSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withOpacity(0.25)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.15),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(Icons.add_rounded, color: accent, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11, color: _inkLight),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: accent, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildSubscriptionsBlock(
    _Subscriptions s, {
    bool hideIfEmpty = false,
    bool inSheet = false,
    List<Map<String, dynamic>> alerts = const [],
  }) {
    final activeItems = s.items.where((i) => i.isActive).toList();
    if (activeItems.isEmpty && hideIfEmpty) return const SizedBox.shrink();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openUserSubscriptionScreen(closeSheet: inSheet),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _sectionLabel('Active Subscriptions', Icons.repeat_rounded),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _subsTagBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${activeItems.length} active',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _subsTagColor,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _openUserSubscriptionScreen(closeSheet: inSheet),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _subsAccentSoft,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _subsAccent.withOpacity(0.25)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.open_in_new_rounded,
                        size: 11,
                        color: _subsAccent,
                      ),
                      const SizedBox(width: 3),
                      const Text(
                        'View Subs',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _subsAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (activeItems.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: const Text(
                'No active subscriptions',
                style: TextStyle(fontSize: 12, color: _inkLight),
              ),
            )
          else
            ...activeItems.asMap().entries.expand((entry) {
              final item = entry.value;
              final alert =
                  entry.key < alerts.length ? alerts[entry.key] : null;
              return [
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _subBgTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: _subsTagColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.productName,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                            Text(
                              '${item.qty} ${item.unitName} · ${item.noon}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: _inkLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Text(
                        'Active',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _subsTagColor,
                        ),
                      ),
                    ],
                  ),
                ),
                if (alert != null) _bulletAlert(alert),
              ];
            }),
        ],
      ),
    );
  }

  Widget _buildPackagesBlock(
    _Packages p, {
    bool inSheet = false,
    List<Map<String, dynamic>> alerts = const [],
  }) {
    // Tapping anywhere in this block opens the package page.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openPackageOrders(closeSheet: inSheet),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _sectionLabel('Active Packages', Icons.card_giftcard_rounded),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1ECFF),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${p.items.length} active',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _accentDeep,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _openPackageOrders(closeSheet: inSheet),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1ECFF),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _accentDeep.withOpacity(0.25)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.open_in_new_rounded,
                        size: 11,
                        color: _accentDeep,
                      ),
                      SizedBox(width: 3),
                      Text(
                        'View Packages',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _accentDeep,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (p.items.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.inbox_outlined,
                    size: 12,
                    color: _inkLighter,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'No active packages',
                    style: TextStyle(fontSize: 11, color: _inkLighter),
                  ),
                ],
              ),
            )
          else
            ...p.items.asMap().entries.expand((entry) {
              final pkg = entry.value;
              final alert =
                  entry.key < alerts.length ? alerts[entry.key] : null;
              final duration =
                  pkg.packageDuration > 0 ? pkg.packageDuration : 1;
              final daysUsed = pkg.daysElapsed.clamp(0, duration);
              final pct = (daysUsed / duration).clamp(0.0, 1.0);
              return [
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _pkgBgTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              pkg.packageName,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                          ),
                          Text(
                            _fmtAmtRs(pkg.packagePrice),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: _accentDeep,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              pkg.startDate.isNotEmpty
                                  ? '${_fmtStrDDMMYYYY(pkg.startDate)} – ${pkg.endDate.isNotEmpty ? _fmtStrDDMMYYYY(pkg.endDate) : '—'}'
                                  : '—',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: _inkLight,
                              ),
                            ),
                          ),
                          Text(
                            '$daysUsed/$duration days',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 6,
                          backgroundColor: _border,
                          color: pct > 0.85 ? _danger : _accent,
                        ),
                      ),
                    ],
                  ),
                ),
                if (alert != null) _bulletAlert(alert),
              ];
            }),
        ],
      ),
    );
  }

  /// Notification-style chip for a package/subscription alert — a soft
  /// tinted card with a small bell/warning icon badge, styled to read as
  /// an actual notification rather than a plain bullet line.
  Widget _bulletAlert(Map<String, dynamic> a) {
    final detail = a['detail']?.toString() ?? '';
    final severity = a['severity']?.toString() ?? '';
    final isHigh = severity == 'high';
    final tint = isHigh ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB);
    final accent = isHigh ? _danger : const Color(0xFFF59E0B);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            child: Icon(
              isHigh
                  ? Icons.priority_high_rounded
                  : Icons.notifications_active_rounded,
              size: 13,
              color: _white,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                detail,
                style: TextStyle(
                  fontSize: 10.5,
                  color: _ink.withOpacity(0.75),
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contactRow(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 13, color: _inkLight),
        const SizedBox(width: 8),
        SizedBox(
          width: 84,
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, color: _inkLight),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _ink,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _forecastTile(String label, String value, {bool highlight = false}) =>
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 10, color: _inkLight),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: highlight ? _accent : _ink,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );

  Widget _vDividerDark() => Container(
    width: 1,
    height: 32,
    color: _border,
    margin: const EdgeInsets.symmetric(horizontal: 8),
  );

  Widget _noonBadge(String noon, double qty) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: noon == 'AM' ? _salesBg : const Color(0xFFF3E8FF),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      '$noon · ${qty % 1 == 0 ? qty.toInt() : qty} L',
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: noon == 'AM' ? _salesColor : const Color(0xFF7C3AED),
      ),
    ),
  );

  // ── User search ────────────────────────────────────────────────────────────
  Widget _buildUserSearch() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _userSearchCtrl,
          style: const TextStyle(fontSize: 13, color: _ink),
          decoration: InputDecoration(
            hintText: 'Search customer by name or ID…',
            hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: _inkLight,
              size: 20,
            ),
            suffixIcon:
                _userSearchQuery.isNotEmpty
                    ? IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: _inkLight,
                      ),
                      onPressed: () {
                        _userSearchCtrl.clear();
                        setState(() => _userSearchQuery = '');
                      },
                    )
                    : null,
            filled: true,
            fillColor: _white,
            contentPadding: const EdgeInsets.symmetric(vertical: 11),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _accent, width: 1.5),
            ),
          ),
          onChanged: (v) => setState(() => _userSearchQuery = v),
        ),
        if (_userSearchQuery.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.07),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child:
                _userListLoading
                    ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: _accent,
                          strokeWidth: 2,
                        ),
                      ),
                    )
                    : _filteredUsers.isEmpty
                    ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'No customers found',
                        style: TextStyle(color: _inkLight, fontSize: 13),
                      ),
                    )
                    : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: _filteredUsers.length,
                      separatorBuilder:
                          (_, __) => const Divider(
                            height: 1,
                            indent: 52,
                            color: _border,
                          ),
                      itemBuilder: (_, i) {
                        final u = _filteredUsers[i];
                        final id = u['user_id']?.toString() ?? '';
                        final name =
                            u['first_name']?.toString() ??
                            u['user_name']?.toString() ??
                            id;
                        final mob = u['mobile_number']?.toString() ?? '';
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedUserId = id;
                              _selectedUserName = name;
                              _userSearchQuery = '';
                            });
                            _userSearchCtrl.clear();
                            _loadDashboard();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: const BoxDecoration(
                                    color: _accentSoft,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Text(
                                      name.isNotEmpty
                                          ? name[0].toUpperCase()
                                          : '?',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: _accent,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: _ink,
                                        ),
                                      ),
                                      if (mob.isNotEmpty)
                                        Text(
                                          mob,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: _inkLight,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Text(
                                  id,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: _inkLight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
          ),
        ],
      ],
    );
  }

  // ── Dashboard section (replaces bill section) ──────────────────────────────
  Widget _buildDashboardSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_dashLoading)
          Container(
            height: 80,
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
            ),
            child: const Center(
              child: CircularProgressIndicator(color: _accent, strokeWidth: 2),
            ),
          )
        else if (_dashError.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _danger.withOpacity(0.25)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: _danger,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _dashError,
                    style: const TextStyle(fontSize: 12, color: _danger),
                  ),
                ),
                GestureDetector(
                  onTap: _loadDashboard,
                  child: const Icon(
                    Icons.refresh_rounded,
                    color: _danger,
                    size: 18,
                  ),
                ),
              ],
            ),
          )
        else if (_dashboard != null) ...[
          _buildWalletBalanceCard(_dashboard!),
          const SizedBox(height: 14),
          // Transaction Details heading — "Healthy Shopping" shortcut sits
          // in the top-right corner of this row, opening a dedicated
          // screen for family details + the recommended-vs-purchased
          // nutrition dashboard for the currently selected customer.
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                const Icon(
                  Icons.receipt_long_rounded,
                  size: 14,
                  color: _inkLight,
                ),
                const SizedBox(width: 6),
                const Text(
                  'Transaction Details',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (_) => HealthyShoppingScreen(
                              userId: _selectedUserId,
                              userName: _selectedUserName,
                            ),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _success.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _success.withOpacity(0.25)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.eco_rounded,
                          size: 13,
                          color: _success,
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Healthy Shopping',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _success,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          _buildLedgerFilterRow(),
          _buildLedgerTable(_dashboard!),
          _buildLedgerFooter(_dashboard!),
        ],
      ],
    );
  }

  // ── Wallet balance card ─────────────────────────────────────────────────────
  // Replaces the old multi-figure summary card. Shows a single headline
  // number: if the customer is in credit (negative balance) it's shown as-is;
  // otherwise it's labelled "Due" alongside the closing balance.
  Widget _buildWalletBalanceCard(_CustomerDashboard d) {
    // Headline balance includes the upcoming orders.
    final balance = d.financialSummary.balanceWithUpcoming;
    final inCredit = balance < 0;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Header: user-info row on a blue fill, balance row on the
          // light-grey surface below it ────────────────────────────────────
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // User info row — same teal used by the Active Subscriptions
                // block, so the summary card reads as part of one family.
                Container(
                  color: _subsAccent,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              _selectedUserName.isNotEmpty
                                  ? _selectedUserName[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _selectedUserName,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _white,
                                ),
                              ),
                              Text(
                                _shortUserId,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _white.withOpacity(0.75),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!widget.isFromUser)
                          GestureDetector(
                            onTap:
                                () => setState(() {
                                  _selectedUserId = '';
                                  _selectedUserName = '';
                                  _dashboard = null;
                                  _userSearchCtrl.clear();
                                }),
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                color: _white,
                                size: 14,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Overdue / Balance row (white background)
                Container(
                  color: _white,
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(
                          inCredit
                              ? Icons.account_balance_wallet_rounded
                              : Icons.error_outline_rounded,
                          size: 14,
                          color: _inkLight,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          inCredit ? 'Balance' : 'Overdue',
                          style: const TextStyle(
                            fontSize: 14,
                            color: _inkLight,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          // Balance is always shown as a plain magnitude — no +/- sign.
                          // Colour alone conveys direction: red = overdue, green = in credit.
                          _fmtAmtRs(balance.abs()),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: inCredit ? _success : _danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // ── Active Subscriptions + Active Packages, embedded in this same
          // card on a white background (not blue — keeps the icon/text
          // colors used by those blocks legible). ────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Subscriptions: active -> block with "View Subs";
                // none -> "Add subscription" tile.
                if (d.subscriptions.activeCount > 0)
                  _buildSubscriptionsBlock(
                    d.subscriptions,
                    hideIfEmpty: true,
                    alerts:
                        d.alerts
                            .where(
                              (a) =>
                                  a['type']?.toString() ==
                                  'subscription_expiry',
                            )
                            .toList(),
                  )
                else
                  _buildAddCtaTile(
                    title: 'No active subscription',
                    subtitle: 'Tap to add a subscription for this customer',
                    accent: _subsAccent,
                    accentSoft: _subsAccentSoft,
                    onTap: _openUserSubscriptionScreen,
                  ),
                const SizedBox(height: 14),
                // Packages: has package -> block with "View Packages";
                // none -> "Add package" tile. Independent of subscriptions,
                // so a customer with neither sees both add tiles.
                if (d.packages.hasPackage && d.packages.items.isNotEmpty)
                  _buildPackagesBlock(
                    d.packages,
                    alerts:
                        d.alerts
                            .where(
                              (a) => a['type']?.toString() == 'package_expiry',
                            )
                            .toList(),
                  )
                else
                  _buildAddCtaTile(
                    title: 'No active package',
                    subtitle: 'Tap to add a package for this customer',
                    accent: _accentDeep,
                    accentSoft: const Color(0xFFF1ECFF),
                    onTap: _openPackageListing,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Superseded by per-item bullet alerts rendered inline within
  /// [_buildSubscriptionsBlock] / [_buildPackagesBlock] via [_bulletAlert].
  List<Widget> _alertCardsForType_unused(
    List<Map<String, dynamic>> alerts,
    String type,
  ) {
    final matches = alerts.where((a) => a['type']?.toString() == type).toList();
    if (matches.isEmpty) return const [];
    return [const SizedBox(height: 8), ...matches.map((a) => _bulletAlert(a))];
  }

  Widget _infoPill(IconData icon, String label, String value) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, size: 12, color: Colors.white70),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 9,
                    color: _white.withOpacity(0.65),
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _sumTile(
    String label,
    String value,
    bool highlight, {
    double? balanceValue,
  }) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 9, color: _white.withOpacity(0.65)),
            textAlign: TextAlign.right,
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color:
                    highlight
                        ? (balanceValue != null
                            ? (balanceValue < 0
                                ? const Color(0xFF6EE7B7)
                                : (balanceValue > 0
                                    ? const Color(0xFFFCA5A5)
                                    : const Color(0xFFFCD34D)))
                            : const Color(0xFFFCD34D))
                        : _white,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _vDivider() => Container(
    width: 1,
    height: 26,
    color: Colors.white.withOpacity(0.15),
    margin: const EdgeInsets.symmetric(horizontal: 4),
  );

  // ── Transaction filter: All / Payment / Purchases ──────────────────────────
  // All      -> unchanged existing behaviour (every row, with running balance).
  // Payment  -> collection rows only; balance line hidden.
  // Purchases -> sales rows only; balance line hidden too — a running
  //              balance isn't meaningful for a purchases-only slice either.
  Widget _buildLedgerFilterRow() {
    Widget option(String value, String label) {
      final selected = _ledgerFilter == value;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _onLedgerFilterChanged(value),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Radio<String>(
                  value: value,
                  groupValue: _ledgerFilter,
                  onChanged: (v) {
                    if (v != null) _onLedgerFilterChanged(v);
                  },
                  activeColor: _accent,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? _ink : _inkLight,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            option('all', 'All'),
            option('payment', 'Payment'),
            option('purchase', 'Purchases'),
          ],
        ),
      ),
    );
  }

  // ── Ledger list (transaction-history style, grouped by day) ───────────────
  Widget _buildLedgerTable(_CustomerDashboard d) {
    final rows = d.ledgerRows;

    if (rows.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        padding: const EdgeInsets.all(28),
        child: const Center(
          child: Text(
            'No ledger entries for this period',
            style: TextStyle(fontSize: 12, color: _inkLight),
          ),
        ),
      );
    }

    // Group consecutive-by-date rows under a day header, preserving the
    // incoming order (rows already come ordered by date/created_at).
    final groups = <String, List<_LedgerRow>>{};
    for (final r in rows) {
      groups.putIfAbsent(r.date, () => []).add(r);
    }

    // An order and its payment(s) share a guoru_id. Adjacent rows of such a
    // set are joined by leaving out the divider between them.
    bool isPay(_LedgerRow r) => r.isCollection || r.isPaymentGroup;
    final paidIds = {
      for (final r in rows)
        if (isPay(r) && r.guoruId.isNotEmpty) r.guoruId,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...groups.entries.map((g) {
          final dayRows = g.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 2, bottom: 8),
                  child: Text(
                    _dayGroupLabel(g.key),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    children:
                        dayRows.asMap().entries.map((entry) {
                          final i = entry.key;
                          final row = entry.value;
                          final isLast = i == dayRows.length - 1;
                          // An order and its payment are linked by a dashed
                          // line. An expanded group keeps the normal divider.
                          bool joins(_LedgerRow a, _LedgerRow b) =>
                              paidIds.contains(a.guoruId) &&
                              a.guoruId == b.guoruId &&
                              !(a.isGrouped &&
                                  _expandedLedgerGroups.contains(a.groupKey));
                          final joinsNext =
                              !isLast && joins(row, dayRows[i + 1]);
                          final joinsPrev = i > 0 && joins(dayRows[i - 1], row);
                          return Column(
                            children: [
                              CustomPaint(
                                foregroundPainter: _DashedLinkPainter(
                                  top: joinsPrev,
                                  bottom: joinsNext,
                                ),
                                child:
                                    row.isGrouped
                                        ? _buildGroupedLedgerRow(row)
                                        : GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          // Every bill can be tracked now — the sheet itself
                                          // adapts: milk shows a single Delivered stage,
                                          // collections show payment details instead of an
                                          // order timeline, and everything else gets the
                                          // full 5-stage pipeline.
                                          onTap:
                                              () => _showBillTracking(
                                                row.billId,
                                                row.description,
                                                row,
                                              ),
                                          child: _buildLedgerRow(
                                            row,
                                            showBalance: _ledgerFilter == 'all',
                                          ),
                                        ),
                              ),
                              if (!isLast && !joinsNext)
                                const Divider(
                                  height: 1,
                                  indent: 64,
                                  endIndent: 12,
                                  color: _border,
                                ),
                            ],
                          );
                        }).toList(),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ── Load More + historical statement footer ────────────────────────────────
  Widget _buildLedgerFooter(_CustomerDashboard d) {
    if (d.ledgerRows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: Column(
        children: [
          if (d.hasMoreLedgerPages)
            GestureDetector(
              onTap: _ledgerLoadingMore ? null : _loadMoreLedger,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _border),
                ),
                child: Center(
                  child:
                      _ledgerLoadingMore
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: _accent,
                              strokeWidth: 2,
                            ),
                          )
                          : const Text(
                            'Load More',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _accent,
                            ),
                          ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                children: [
                  const Text(
                    'You\u2019re all caught up — that\u2019s the full recent history.',
                    style: TextStyle(fontSize: 11, color: _inkLight),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: () async {
                      final uri = Uri(
                        scheme: 'mailto',
                        path: 'admin@hyviun.com',
                        queryParameters: {
                          'subject':
                              'Request for historical statement — $_selectedUserName ($_shortUserId)',
                        },
                      );
                      if (await canLaunchUrl(uri)) launchUrl(uri);
                    },
                    child: RichText(
                      textAlign: TextAlign.center,
                      text: TextSpan(
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                        children: [
                          const TextSpan(
                            text:
                                'To see the historical statement, please mail us at ',
                          ),
                          const TextSpan(
                            text: 'admin@hyviun.com',
                            style: TextStyle(
                              color: _accent,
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
    );
  }

  // "Today" / "Yesterday" / "Wednesday, 12 Feb 2026"
  String _dayGroupLabel(String raw) {
    try {
      final dt = DateTime.parse(raw.split(' ').first);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final that = DateTime(dt.year, dt.month, dt.day);
      final diff = today.difference(that).inDays;
      const weekdays = [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday',
      ];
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
      final name =
          diff == 0
              ? 'Today'
              : (diff == 1 ? 'Yesterday' : weekdays[dt.weekday - 1]);
      return '$name, ${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return _fmtStrDDMMYYYY(raw);
    }
  }

  // Icon by product category — keyed by category_id (stable identifier)
  // against the full product_category list, with a name-based fallback in
  // case an id is missing/unmapped. Collections always show the wallet icon.
  static const Map<String, IconData> _categoryIconById = {
    'PCID_00001': Icons.local_drink_rounded, // Milk
    'PCID_00002': Icons.grass_rounded, // Vegetables
    'PCID_00003': Icons.scatter_plot_rounded, // Pulses and Spices
    'PCID_00004': Icons.water_drop_rounded, // Oils
    'PCID_00005': Icons.eco_rounded, // Dry Fruits and Nuts
    'PCID_00006': Icons.apple_rounded, // Fruits
    'PCID_00007': Icons.rice_bowl_rounded, // Rice and Millets
    'PCID_00008': Icons.kebab_dining_rounded, // Non Veg
    'PCID_00009': Icons.yard_rounded, // Micro Greens
    'PCID_00010': Icons.grain_rounded, // Millets
    'PCID_00011': Icons.rice_bowl_rounded, // Traditional Rice
    'PCID_00013': Icons.soup_kitchen_rounded, // Homemade Thokku
    'PCID_00014': Icons.dinner_dining_rounded, // Homemade
    'PCID_00015': Icons.blender_rounded, // Batter
    'PCID_00016': Icons.yard_rounded, // Greens
    'PCID_00017': Icons.ramen_dining_rounded, // Instant Food
    'PCID_00018': Icons.pets_rounded, // Feed
    'PCID_00019': Icons.bakery_dining_rounded, // Flours
    'PCID_00020': Icons.icecream_rounded, // Dairy
    'PCID_00021': Icons.local_fire_department_rounded, // Spice
    'PCID_00022': Icons.inventory_2_rounded, // Packaged Essentials
    'PCID_00023': Icons.cake_rounded, // Chocolate
    'PCID_00024': Icons.local_drink_rounded, // Sample Milk
    'PCID_00025': Icons.card_giftcard_rounded, // Package
  };

  IconData _categoryIcon(_LedgerRow row) {
    if (row.isCollection) return Icons.account_balance_wallet_rounded;
    if (row.isReturn) return Icons.keyboard_return_rounded;
    if (row.showsCancelled) return Icons.cancel_rounded;
    final byId = _categoryIconById[row.categoryId];
    if (byId != null) return byId;
    // Fallback by name, for rows missing a category_id
    final c = row.categoryName.toLowerCase();
    if (c.contains('milk')) return Icons.local_drink_rounded;
    if (c.contains('dairy')) return Icons.icecream_rounded;
    if (c.contains('fruit') && !c.contains('dry')) return Icons.apple_rounded;
    if (c.contains('veg') || c.contains('green')) return Icons.grass_rounded;
    if (c.contains('non veg') ||
        c.contains('meat') ||
        c.contains('chicken') ||
        c.contains('mutton'))
      return Icons.kebab_dining_rounded;
    if (c.contains('feed')) return Icons.pets_rounded;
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
    return Icons.shopping_bag_rounded;
  }

  // Colour variation by plan_type: package/package-product lines get a
  // purple tint, milk rows with no plan_type (treated as subscription) get
  // a yellow/orange tint, sales_return uses the same green as collections,
  // everything else falls back to the normal sales colours.
  Color _rowAccentColor(_LedgerRow row) {
    if (row.isCollection) return _colColor;
    if (row.isReturn) return _returnColor;
    if (row.showsCancelled) return _danger;
    if (row.isPackagePlan) return _accentDeep;
    if (row.isSubscriptionPlan) return const Color(0xFFD97706); // amber/orange
    return _salesColor;
  }

  Color _rowBgColor(_LedgerRow row) {
    if (row.isCollection) return _colBg;
    if (row.isReturn) return _returnBg;
    if (row.showsCancelled) return _cancelBg;
    if (row.isPackagePlan) return const Color(0xFFF1ECFF);
    if (row.isSubscriptionPlan) return const Color(0xFFFEF3C7); // amber-100
    return _salesBg;
  }

  /// Small identification tag for a ledger row — "Subs" or "Pack" —
  /// or null for a regular one-off sale/collection.
  String? _planTagLabel(_LedgerRow row) {
    if (row.isCollection) return null;
    if (row.planType == 'Package') return 'Pack';
    if (row.planType == 'Package_Product') return 'Pack';
    if (row.isSubscriptionPlan) return 'Subs';
    return null;
  }

  /// "25 Dec 2026, 08:48 pm" from the payment's `created_at`; falls back to
  /// the row's date when no time is available.
  String _paymentDateTime(_LedgerRow r) {
    final d = DateTime.tryParse(r.createdAt.trim());
    if (d == null) {
      return r.createdAt.isNotEmpty ? r.createdAt : _fmtStrDDMMMYYYY(r.date);
    }
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} ${d.year}, '
        '${two(h)}:${two(d.minute)} ${d.hour >= 12 ? 'pm' : 'am'}';
  }

  Widget _paymentStatusTag(String label) =>
      label == 'Paid'
          ? _statusTag(label, const Color(0xFF047857), const Color(0xFFD1FAE5))
          : _statusTag(label, const Color(0xFFB45309), const Color(0xFFFEF3C7));

  Widget _statusTag(String label, Color color, Color bg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 8.5,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );

  /// Small "Upcoming" tag shown beside the Subs / Pack tag for scheduled
  /// orders that have not been delivered / billed yet.
  Widget _upcomingBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(5),
      ),
      child: const Text(
        'Upcoming',
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w700,
          color: _upcomingColor,
        ),
      ),
    );
  }

  /// Leading 40x40 avatar. Upcoming orders get a small clock badge pinned to
  /// the bottom-right corner so they are recognisable at a glance.
  Widget _ledgerAvatar({
    required IconData icon,
    required Color color,
    required Color bg,
    required bool upcoming,
  }) {
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: upcoming ? const Color(0xFFFEF3C7) : bg,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 18,
              color: upcoming ? _upcomingColor : color,
            ),
          ),
          if (upcoming)
            Positioned(
              right: -4,
              bottom: -4,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: _upcomingColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: _white, width: 1.5),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.schedule_rounded,
                  size: 11,
                  color: _white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLedgerRow(_LedgerRow row, {bool showBalance = true}) {
    final isCol = row.isCollection;
    // Returns that belong to an order are titled like its payment.
    final isOrderReturn = row.isReturn && row.guoruId.isNotEmpty;
    final itemCount =
        isOrderReturn && row.orderItemsCount == 0 ? 1 : row.orderItemsCount;
    // Payments and returns are both credits to the customer.
    final isCreditRow = row.isCredit;
    final isVoid = row.showsCancelled && !row.isReturn;
    final color = _rowAccentColor(row);
    final bgCol = _rowBgColor(row);
    final icon = _categoryIcon(row);
    final planTag = _planTagLabel(row);
    // Balance never shows a leading "-": direction is conveyed by the
    // "Overdue" / "Balance" label and colour instead.
    final balanceIsDue = row.balance > 0;
    final balanceLabel = balanceIsDue ? 'Overdue' : 'Bal';
    final balanceColor =
        balanceIsDue ? _danger : (row.balance < 0 ? _success : _inkLighter);
    // Upcoming orders now show their overdue / balance just like billed rows.
    final showRowBalance = showBalance;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Leading icon avatar — Material icon by category (same mapping as
          // the old screen), wallet icon for collections.
          _ledgerAvatar(
            icon: icon,
            color: color,
            bg: bgCol,
            upcoming: row.isUpcoming,
          ),
          const SizedBox(width: 10),
          // Title + noon line
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isCol
                      ? [
                        row.description.isEmpty ||
                                row.description.trim().toLowerCase() ==
                                    'collection'
                            ? 'Payment'
                            : row.description,
                        if (row.guoruId.isNotEmpty) row.guoruId,
                      ].join(' · ')
                      : isOrderReturn
                      ? 'Return · ${row.guoruId}'
                      : (row.description.isNotEmpty ? row.description : 'Sale'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 3,
                  children: [
                    if ((isCol || isOrderReturn) && itemCount > 0) ...[
                      Text(
                        '$itemCount ${itemCount == 1 ? 'item' : 'items'}',
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (row.noon.isNotEmpty && !isOrderReturn)
                      Text(
                        row.noon,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: _inkLight,
                        ),
                      ),
                    if (!isOrderReturn && row.qty != '0' && row.qty != '0.00') ...[
                      if (row.noon.isNotEmpty) const SizedBox(width: 6),
                      Text(
                        'Qty ${row.qty}',
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                      ),
                    ],
                    // Upcoming and return rows: order id in thin text after qty.
                    if (!isOrderReturn &&
                        (row.isUpcoming || row.isReturn) &&
                        row.guoruId.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(
                        row.guoruId,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w300,
                          color: _inkLight,
                        ),
                      ),
                    ],
                    if (planTag != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: bgCol,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          planTag,
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                    if (isCol && row.paymentStatusLabel != 'Partially Paid')
                      Text(
                        _paymentDateTime(row),
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                      ),
                    if (isCol && row.paymentStatusLabel.isNotEmpty) ...[
                      // The item count already leaves a gap when no date shows
                      if (row.paymentStatusLabel != 'Partially Paid' ||
                          itemCount == 0)
                        const SizedBox(width: 6),
                      _paymentStatusTag(row.paymentStatusLabel),
                    ],
                    if (row.isCancelRefund) ...[
                      _statusTag('Cancel Return', _returnColor, _returnBg),
                    ],
                    if (row.isSalesReturn) ...[
                      if (!isOrderReturn) const SizedBox(width: 6),
                      _statusTag('Return', _returnColor, _returnBg),
                    ],
                    if (row.isUpcoming) ...[
                      const SizedBox(width: 6),
                      _upcomingBadge(),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Amount + running balance, right aligned
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!(isVoid && row.debit == 0))
                _amountText(
                  _fmtAmt(isCreditRow ? row.credit : row.debit),
                  sign: isCreditRow ? '+' : '',
                  color:
                      row.isReturn
                          ? _returnColor
                          : (isCol ? _success : (isVoid ? _inkLight : _ink)),
                  strike: isVoid && row.debit > 0,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              if (row.showsCancelled) ...[
                const SizedBox(height: 3),
                _statusTag('Cancelled', _danger, _cancelBg),
              ],
              if (showRowBalance) ...[
                const SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      balanceLabel,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w400,
                        color: balanceColor.withOpacity(0.7),
                      ),
                    ),
                    const SizedBox(width: 4),
                    _amountText(
                      _fmtAmt(row.balance.abs()),
                      color: balanceColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ── Grouped ledger row (same guoru_id + same day, 2+ non-Milk items) ──────
  // Collapsed: shows item count, over_value, and balance in the usual row
  // layout. Tapping expands to reveal each item with its own value + balance.
  Widget _buildGroupedLedgerRow(_LedgerRow row) {
    final expanded = _expandedLedgerGroups.contains(row.groupKey);
    final isPay = row.isPaymentGroup;
    final color = isPay ? _colColor : _salesColor;
    final bgCol = isPay ? _colBg : _salesBg;
    // A net-negative order means more was returned than billed.
    final netReturn = !isPay && row.overValue < 0;
    final balanceIsDue = row.balance > 0;
    final balanceLabel = balanceIsDue ? 'Overdue' : 'Bal';
    final balanceColor =
        balanceIsDue ? _danger : (row.balance < 0 ? _success : _inkLighter);

    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap:
              () => setState(() {
                if (expanded) {
                  _expandedLedgerGroups.remove(row.groupKey);
                } else {
                  _expandedLedgerGroups.add(row.groupKey);
                }
              }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ledgerAvatar(
                  icon:
                      isPay
                          ? Icons.account_balance_wallet_rounded
                          : Icons.receipt_long_rounded,
                  color: color,
                  bg: bgCol,
                  upcoming: row.isUpcoming,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Order id first — this is what staff actually need to
                      // identify the order at a glance.
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              row.guoruId.isNotEmpty
                                  ? '${isPay ? 'Payment' : 'Order'} · ${row.guoruId}'
                                  : row.date,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          AnimatedRotation(
                            turns: expanded ? 0.5 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        runSpacing: 3,
                        children: [
                          if (row.noon.isNotEmpty) ...[
                            Text(
                              row.noon,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: _inkLight,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          if (isPay &&
                              row.paymentStatusLabel != 'Partially Paid') ...[
                            Text(
                              _paymentDateTime(row),
                              style: const TextStyle(
                                fontSize: 11,
                                color: _inkLight,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            '${row.itemsCount} ${isPay ? 'payments' : 'items'}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: _inkLight,
                            ),
                          ),
                          if (isPay && row.paymentStatusLabel.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            _paymentStatusTag(row.paymentStatusLabel),
                          ],
                          if (isPay && row.orderItemsCount > 0)
                            Text(
                              ' · ${row.orderItemsCount} ${row.orderItemsCount == 1 ? 'item' : 'items'}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: _inkLight,
                              ),
                            ),
                          if (row.hasReturnedItems) ...[
                            const SizedBox(width: 6),
                            _statusTag('Return', _returnColor, _returnBg),
                          ],
                          if (row.isUpcoming) ...[
                            const SizedBox(width: 6),
                            _upcomingBadge(),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _amountText(
                      _fmtAmt(isPay ? row.credit : row.overValue.abs()),
                      sign: isPay || netReturn ? '+' : '',
                      color:
                          isPay ? _success : (netReturn ? _returnColor : _ink),
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                    ...[
                      const SizedBox(height: 3),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            balanceLabel,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w400,
                              color: balanceColor.withOpacity(0.7),
                            ),
                          ),
                          const SizedBox(width: 4),
                          _amountText(
                            _fmtAmt(row.balance.abs()),
                            color: balanceColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        if (expanded)
          Container(
            color: _surface,
            padding: const EdgeInsets.only(left: 14, right: 12, bottom: 8),
            child: Column(
              children: [
                ...row.groupItems.asMap().entries.map((e) {
                  final item = e.value;
                  final isLastItem = e.key == row.groupItems.length - 1;
                  return Column(
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap:
                            () => _showBillTracking(
                              item.billId,
                              item.description,
                              item,
                              row.guoruId,
                            ),
                        child: _buildGroupItemTile(item),
                      ),
                      if (!isLastItem)
                        const Divider(height: 1, indent: 40, color: _border),
                    ],
                  );
                }),
                if (!isPay) ...[
                  const Divider(height: 1, indent: 40, color: _border),
                  // Swiggy/Blinkit-style "View bill" footer — opens the full
                  // itemised order bottom sheet with the invoice download option,
                  // separate from the inline expand above.
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _showGroupOrderBill(row),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          const SizedBox(width: 34),
                          const Icon(
                            Icons.receipt_long_rounded,
                            size: 14,
                            color: _salesColor,
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'View Bill',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _salesColor,
                            ),
                          ),
                          const Spacer(),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: _inkLight,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  /// A single item row inside an expanded group — same value/balance shape
  /// as a normal ledger row, but slightly smaller/indented.
  Widget _buildGroupItemTile(_LedgerRow item) {
    final isVoid = item.showsCancelled && !item.isReturn;
    final hasQty = !item.isCollection && item.qty != '0' && item.qty != '0.00';
    // Installments can fall on different days, so show each one's date.
    final detail = [
      if (hasQty) 'Qty ${item.qty}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: _rowBgColor(item),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(
              _categoryIcon(item),
              size: 13,
              color: _rowAccentColor(item),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.isCollection
                      ? 'Payment'
                      : (item.description.isNotEmpty
                          ? item.description
                          : 'Sale'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isVoid ? _inkLight : _ink,
                    decoration: isVoid ? TextDecoration.lineThrough : null,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (item.isCollection) ...[
                  const SizedBox(height: 2),
                  Text(
                    _paymentDateTime(item),
                    style: const TextStyle(fontSize: 10, color: _inkLight),
                  ),
                ],
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: const TextStyle(fontSize: 10, color: _inkLight),
                  ),
                ],
                if (item.isReturn) ...[
                  const SizedBox(height: 3),
                  _statusTag('Return', _returnColor, _returnBg),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!(isVoid && item.debit == 0))
                _amountText(
                  _fmtAmt(item.isCredit ? item.credit : item.debit),
                  sign: item.isCredit ? '+' : '',
                  color:
                      item.isReturn
                          ? _returnColor
                          : (item.isCollection
                              ? _success
                              : (isVoid ? _inkLight : _ink)),
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                ),
              if (isVoid) ...[
                const SizedBox(height: 3),
                _statusTag('Cancelled', _danger, _cancelBg),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// Rupee-formatted amount as rich text — the ₹ symbol renders a shade
  /// lighter and a couple points smaller than the digits, and (when a sign
  /// is given) is separated from the sign by a single space.
  Widget _amountText(
    String amount, {
    String sign = '',
    required Color color,
    required double fontSize,
    required FontWeight fontWeight,
    bool strike = false,
  }) {
    return RichText(
      text: TextSpan(
        children: [
          if (sign.isNotEmpty)
            TextSpan(
              text: '$sign ',
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: fontWeight,
                color: color,
              ),
            ),
          TextSpan(
            text: '₹ ',
            style: TextStyle(
              fontSize: fontSize - 2,
              // Never heavier than the digits (thin amounts stay thin).
              fontWeight:
                  fontWeight == FontWeight.w400
                      ? FontWeight.w400
                      : FontWeight.w500,
              color: color.withOpacity(0.55),
            ),
          ),
          TextSpan(
            text: amount,
            style: TextStyle(
              decoration: strike ? TextDecoration.lineThrough : null,
              fontSize: fontSize,
              fontWeight: fontWeight,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLedgerTotalsRow(_CustomerDashboard d) {
    return Container(
      decoration: const BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(13)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _inkLight,
                  ),
                ),
              ),
            ),
            Container(width: 1, color: _border),
            Container(
              width: 72,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  _fmtAmtRs(d.totalDebits),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _danger,
                  ),
                ),
              ),
            ),
            Container(width: 1, color: _border),
            Container(
              width: 72,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  _fmtAmtRs(d.totalCredits),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _success,
                  ),
                ),
              ),
            ),
            Container(width: 1, color: _border),
            // Closing balance — final running balance for the period shown
            Container(
              width: 84,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  _fmtAmtRs(d.rangeSummary.closingBalance),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color:
                        d.rangeSummary.closingBalance < 0
                            ? _success
                            : (d.rangeSummary.closingBalance > 0
                                ? _danger
                                : _inkLighter),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Bill tracking bottom sheet — backed by get_bill_tracking.php.
// Fetches a 5-stage timestamp-only timeline (Order Placed, Packing Approval,
// Packed, Delivery Approval, Delivered) for a single bill_id and renders it
// as a vertical stepper.
// ─────────────────────────────────────────────────────────────────────────────
class _TrackingStage {
  final String stage;
  final bool completed;
  final String staffId;
  final String staffName;
  final String timestamp;
  final String paymentMode;

  const _TrackingStage({
    required this.stage,
    required this.completed,
    required this.staffId,
    required this.staffName,
    required this.timestamp,
    required this.paymentMode,
  });

  factory _TrackingStage.fromJson(Map<String, dynamic> j) {
    String s(String key) => j[key]?.toString() ?? '';
    return _TrackingStage(
      stage: s('stage'),
      completed: j['completed'] == true,
      staffId: s('staff_id'),
      staffName: s('staff_name'),
      timestamp: s('timestamp'),
      paymentMode: s('payment_mode'),
    );
  }
}

class _BillTrackingSheet extends StatefulWidget {
  final ApiService apiService;
  final String billId;
  final String guoruId;
  /// Keeps "Download Invoice" under the order summary (View Bill).
  final bool invoiceWithSummary;
  final String productName;

  /// Best-known plan type before the API responds — derived from the
  /// ledger row that was tapped ("Package" / "Package_Product" / "" for a
  /// milk/subscription row / "" for a regular one-off sale). The API's own
  /// `plan_type` field, once loaded, takes precedence over this.
  final String initialPlanType;
  final bool initialIsSubscription;

  /// Present only for a standalone (non-grouped) item — shows the
  /// "Download Invoice" button when set.
  final Future<void> Function()? onDownloadInvoice;

  const _BillTrackingSheet({
    required this.apiService,
    required this.billId,
    this.guoruId = '',
    this.invoiceWithSummary = false,
    this.productName = '',
    this.initialPlanType = '',
    this.initialIsSubscription = false,
    this.onDownloadInvoice,
  });

  @override
  State<_BillTrackingSheet> createState() => _BillTrackingSheetState();
}

class _BillTrackingSheetState extends State<_BillTrackingSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);

  bool _loading = true;
  bool _downloading = false;
  String _error = '';
  List<_TrackingStage> _stages = [];

  /// Whole-order summary; when present it replaces the other views.
  Map<String, dynamic>? _summary;
  String _billNo = '';
  String _productName = '';
  String _billType = '';
  String _paymentMode = '';
  String _transactionId = '';
  String _paymentRemarks = '';
  String _paidOn = '';
  late String _planType;
  late bool _isSubscription;

  bool get _isPayment =>
      _billType == 'collection' || _billType == 'sales_return';

  /// "Pack" for a package/package-product bill, "Subs" for a subscription
  /// (e.g. milk) bill, or nothing at all for a regular one-off sale/product —
  /// never shown for collection/sales_return bills, which have no plan concept.
  String? get _planTagLabel {
    if (_isPayment) return null;
    if (_planType == 'Package' || _planType == 'Package_Product') return 'Pack';
    if (_isSubscription || _planType.toLowerCase().contains('subscription'))
      return 'Subs';
    return null;
  }

  Color get _planTagColor {
    final label = _planTagLabel;
    if (label == 'Pack')
      return const Color(0xFF6D28D9); // purple, matches ledger package tint
    if (label == 'Subs')
      return const Color(
        0xFFD97706,
      ); // amber/orange, matches ledger subscription tint
    return _inkLight; // regular product — neutral
  }

  Color get _planTagBgColor {
    final label = _planTagLabel;
    if (label == 'Pack') return const Color(0xFFF1ECFF);
    if (label == 'Subs') return const Color(0xFFFEF3C7);
    return const Color(0xFFF1F3F6);
  }

  @override
  void initState() {
    super.initState();
    _productName = widget.productName;
    _planType = widget.initialPlanType;
    _isSubscription = widget.initialIsSubscription;
    _load();
  }

  /// A package bill itself has no delivery tracking and no product list.
  bool get _isPackageBill => _planType == 'Package';

  Future<void> _load() async {
    if (_isPackageBill) {
      _loading = false;
      return;
    }
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final res = await widget.apiService.callApi(
        requestTag: 'get_bill_tracking',
        vcon: {'bill_id': widget.billId, 'guoru_id': widget.guoruId},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        setState(() {
          _error = content['message']?.toString() ?? 'Could not load tracking';
          _loading = false;
        });
        return;
      }
      final raw = content['tracking'] as List? ?? [];
      final payment = content['payment'] as Map<String, dynamic>?;
      final summary = content['order_summary'];
      setState(() {
        _summary =
            summary is Map ? Map<String, dynamic>.from(summary) : null;
        _billNo = content['bill_no']?.toString() ?? '';
        _billType = content['bill_type']?.toString() ?? '';
        // Prefer the product name returned by the API, if any; otherwise
        // keep the one passed in from the ledger row that was tapped.
        final apiProductName = content['product_name']?.toString() ?? '';
        if (apiProductName.isNotEmpty) _productName = apiProductName;
        _paymentMode = payment?['payment_mode']?.toString() ?? '';
        _transactionId = payment?['transaction_id']?.toString() ?? '';
        _paymentRemarks = payment?['payment_remarks']?.toString() ?? '';
        _paidOn = payment?['paid_on']?.toString() ?? '';
        // API's own plan_type, once available, overrides the hint passed
        // in from the ledger row.
        final apiPlanType = content['plan_type']?.toString() ?? '';
        if (apiPlanType.isNotEmpty) _planType = apiPlanType;
        _stages =
            raw
                .whereType<Map>()
                .map(
                  (e) => _TrackingStage.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _error = _friendlyError(e);
          _loading = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color:
                            _planTagLabel != null
                                ? _planTagBgColor
                                : _accentSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        _isPayment && _summary == null
                            ? Icons.payments_rounded
                            : Icons.local_shipping_rounded,
                        size: 17,
                        color: _planTagLabel != null ? _planTagColor : _accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                _summary != null
                                    ? 'Order Summary'
                                    : _isPayment
                                    ? 'Payment Details'
                                    : 'Order Tracking',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                ),
                              ),
                              if (_planTagLabel != null) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _planTagBgColor,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    _planTagLabel!,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: _planTagColor,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (_productName.isNotEmpty &&
                              _summary == null &&
                              !(_loading && widget.guoruId.isNotEmpty)) ...[
                            const SizedBox(height: 2),
                            Text(
                              _productName,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: _inkLight,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: _inkLight,
                        size: 20,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: _border),
              Expanded(
                child:
                    _loading
                        ? const Center(
                          child: CircularProgressIndicator(
                            color: _accent,
                            strokeWidth: 2,
                          ),
                        )
                        : _isPackageBill
                        ? ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.all(24),
                          children: const [
                            Icon(
                              Icons.info_outline_rounded,
                              color: _inkLighter,
                              size: 32,
                            ),
                            SizedBox(height: 10),
                            Text(
                              'No Tracking Available',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'No products',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: _inkLight),
                            ),
                          ],
                        )
                        : _error.isNotEmpty
                        ? ListView(
                          controller: scrollController,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.info_outline_rounded,
                                    color: _inkLighter,
                                    size: 32,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    _error,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: _inkLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                        : _summary != null
                        ? _summaryView(scrollController)
                        : _isPayment
                        ? ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                          children: [
                            // Bill/transaction id intentionally hidden from this view.
                            if (_paidOn.isNotEmpty)
                              _paymentDetailTile(
                                Icons.event_rounded,
                                'Paid On',
                                _fmtTrackTime(_paidOn),
                              ),
                            _paymentDetailTile(
                              Icons.payment_rounded,
                              'Payment Mode',
                              _paymentMode.isNotEmpty ? _paymentMode : '—',
                            ),
                            if (_transactionId.isNotEmpty)
                              _paymentDetailTile(
                                Icons.receipt_long_rounded,
                                'Transaction ID',
                                _transactionId,
                              ),
                            if (_paymentRemarks.isNotEmpty)
                              _paymentDetailTile(
                                Icons.notes_rounded,
                                'Remarks',
                                _paymentRemarks,
                              ),
                          ],
                        )
                        : ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                          itemCount: _stages.length,
                          itemBuilder: (context, i) {
                            final s = _stages[i];
                            final isLast = i == _stages.length - 1;
                            return _stageTile(s, isLast);
                          },
                        ),
              ),
              if (widget.onDownloadInvoice != null &&
                  (_summary == null
                      ? !_isPayment
                      : widget.invoiceWithSummary)) ...[
                const Divider(height: 1, color: _border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed:
                          _downloading
                              ? null
                              : () async {
                                setState(() => _downloading = true);
                                await widget.onDownloadInvoice!();
                                if (mounted)
                                  setState(() => _downloading = false);
                              },
                      icon:
                          _downloading
                              ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _white,
                                ),
                              )
                              : const Icon(
                                Icons.download_rounded,
                                size: 18,
                                color: _white,
                              ),
                      label: Text(
                        _downloading ? 'Preparing…' : 'Download Invoice',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  // ── Order summary: one sheet, placed → payment → cancelled / returned ─────

  String _money(dynamic v) =>
      '₹ ${(double.tryParse('$v') ?? 0).toStringAsFixed(2)}';

  Widget _summaryView(ScrollController controller) {
    final data = _summary!;
    List<Map> list(String key) =>
        (data[key] as List? ?? []).whereType<Map>().toList();
    double num_(String key) => double.tryParse('${data[key]}') ?? 0;

    final items = list('items');
    final payments = list('payments');
    final updates = list('updates');
    final placedAt = '${data['placed_at'] ?? ''}';
    final status = '${data['payment_status_label'] ?? ''}';
    final cancelled = num_('cancelled_value');
    final returned = num_('returned_value');
    final credited = num_('credited_back');

    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      children: [
        // 1. The order exactly as it was placed
        _sectionTitle('Order placed', placedAt),
        for (final item in items) _itemLine(item),
        _amountLine('Order value', data['order_value'], bold: true),

        // 2. Payment
        const Divider(height: 28, color: _border),
        _sectionTitle('Payment', status),
        if (payments.isEmpty)
          const Text(
            'No payment entry for this order',
            style: TextStyle(fontSize: 12, color: _inkLight),
          ),
        for (final p in payments)
          _paymentDetailTile(
            Icons.payment_rounded,
            [
              '${p['paid_at'] ?? ''}',
              '${p['payment_mode'] ?? ''}',
            ].where((t) => t.isNotEmpty).join(', '),
            _money(p['amount']),
          ),

        // 3. What changed afterwards
        if (updates.isNotEmpty) ...[
          const Divider(height: 28, color: _border),
          _sectionTitle('Cancelled / Returned', ''),
          for (final u in updates) _updateLine(u),
        ],

        // 4. Where the money stands
        const Divider(height: 28, color: _border),
        _amountLine('Order value', data['order_value']),
        if (cancelled > 0) _amountLine('Cancelled', cancelled, color: _danger),
        if (returned > 0) _amountLine('Returned', returned, color: _danger),
        if (cancelled > 0 || returned > 0)
          _amountLine('Final value', data['net_value'], bold: true),
        if (payments.isNotEmpty)
          _amountLine('Paid', data['amount_paid'], color: _success),
        if (data['balance_due'] != null)
          _amountLine('Balance due', data['balance_due'], bold: true),
        if (credited > 0)
          _amountLine('Credited to balance', credited, color: _success),
      ],
    );
  }

  Widget _sectionTitle(String title, String trailing) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
        ),
        Text(
          trailing,
          style: const TextStyle(fontSize: 11, color: _inkLight),
        ),
      ],
    ),
  );

  String _qtyText(dynamic v) {
    final qty = double.tryParse('$v') ?? 0;
    return qty == qty.roundToDouble() ? '${qty.toInt()}' : '$qty';
  }

  Widget _itemLine(Map item) => _detailLine(
    '${item['product_name'] ?? ''}',
    'Qty ${_qtyText(item['qty'])} × ${_money(item['price'])}',
    _money(item['total']),
  );

  Widget _updateLine(Map u) {
    final amount = double.tryParse('${u['amount']}') ?? 0;
    return _detailLine(
      '${u['product_name'] ?? ''}',
      [
        '${u['type'] ?? ''}',
        'Qty ${_qtyText(u['qty'])}',
        '${u['at'] ?? ''}',
      ].where((t) => t.isNotEmpty).join(', '),
      amount > 0 ? '- ${_money(amount)}' : '',
      color: _danger,
    );
  }

  Widget _detailLine(
    String title,
    String subtitle,
    String amount, {
    Color color = _ink,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11, color: _inkLight),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(amount, style: TextStyle(fontSize: 13, color: color)),
        ],
      ),
    );
  }

  Widget _amountLine(
    String label,
    dynamic value, {
    bool bold = false,
    Color color = _ink,
  }) {
    final style = TextStyle(
      fontSize: 13,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(_money(value), style: style),
        ],
      ),
    );
  }

  /// A single labelled row inside the "Payment Details" view — used for
  /// collection/sales_return bills, which have no order timeline.
  Widget _paymentDetailTile(IconData icon, String label, String value) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F7FB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: _accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Formats a tracking timestamp like "6 Jan 06:35 pm" — same compact
  /// style used for the payment/collection timeline, dropping seconds and
  /// the redundant full date.
  String _fmtTrackTime(String raw) {
    if (raw.trim().isEmpty) return raw;
    try {
      final parts = raw.trim().split(' ');
      if (parts.length < 2) return raw;
      final datePart = parts[0];
      final timePart = parts[1];
      String ampm = parts.length > 2 ? parts[2].toLowerCase() : '';

      int day, month, year;
      if (datePart.contains('/')) {
        final dp = datePart.split('/');
        if (dp.length != 3) return raw;
        day = int.parse(dp[0]);
        month = int.parse(dp[1]);
        year = int.parse(dp[2]);
      } else if (datePart.contains('-')) {
        final dp = datePart.split('-');
        if (dp.length != 3) return raw;
        if (dp[0].length == 4) {
          year = int.parse(dp[0]);
          month = int.parse(dp[1]);
          day = int.parse(dp[2]);
        } else {
          day = int.parse(dp[0]);
          month = int.parse(dp[1]);
          year = int.parse(dp[2]);
        }
      } else {
        return raw;
      }
      // year is parsed for validation/parity with the source string, even
      // though the compact display below intentionally omits it.
      if (year < 1900) return raw;

      final tp = timePart.split(':');
      if (tp.length < 2) return raw;
      int hour = int.parse(tp[0]);
      final minute = tp[1];

      if (ampm.isEmpty) {
        // Source was 24-hour — derive am/pm and convert to 12-hour.
        ampm = hour >= 12 ? 'pm' : 'am';
        int h12 = hour % 12;
        if (h12 == 0) h12 = 12;
        hour = h12;
      }

      if (month < 1 || month > 12) return raw;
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
      final hh = hour.toString().padLeft(2, '0');
      return '$day ${months[month - 1]} $hh:$minute $ampm';
    } catch (_) {
      return raw;
    }
  }

  Widget _stageTile(_TrackingStage s, bool isLast) {
    final dotColor = s.completed ? _success : _border;
    final lineColor = s.completed ? _success.withOpacity(0.4) : _border;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline column: dot + vertical connector
          SizedBox(
            width: 20,
            child: Column(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    color: s.completed ? _success : const Color(0xFFF5F7FB),
                    shape: BoxShape.circle,
                    border: Border.all(color: dotColor, width: 2),
                  ),
                  child:
                      s.completed
                          ? const Icon(
                            Icons.check_rounded,
                            size: 8,
                            color: _white,
                          )
                          : null,
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: lineColor,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 16, top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.stage,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: s.completed ? _ink : _inkLight,
                          ),
                        ),
                      ),
                      Text(
                        s.timestamp.isNotEmpty
                            ? _fmtTrackTime(s.timestamp)
                            : (s.completed ? '—' : 'Pending'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          color: s.completed ? _inkLight : _inkLighter,
                        ),
                      ),
                    ],
                  ),
                  if (s.staffName.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.person_outline_rounded,
                          size: 11,
                          color: _inkLight,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          s.staffName +
                              (s.staffId.isNotEmpty ? ' (${s.staffId})' : ''),
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (s.paymentMode.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.payment_rounded,
                          size: 11,
                          color: _inkLight,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          s.paymentMode,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full itemised order sheet for a grouped ledger entry — modelled on the
/// Swiggy/Blinkit "view bill" screen: order id + date up top, every item
/// with its qty and amount, a total, and a single "Download Invoice"
/// action that generates the same invoice PDF used for standalone items.
class _GroupOrderBillSheet extends StatefulWidget {
  final _LedgerRow order;
  final String customerName;
  final String customerId;
  final Future<void> Function() onDownloadInvoice;

  const _GroupOrderBillSheet({
    required this.order,
    required this.customerName,
    required this.customerId,
    required this.onDownloadInvoice,
  });

  @override
  State<_GroupOrderBillSheet> createState() => _GroupOrderBillSheetState();
}

class _GroupOrderBillSheetState extends State<_GroupOrderBillSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF5F7FB);
  static const Color _success = Color(0xFF10B981);

  bool _downloading = false;

  /// Formats amount with comma separation and exactly 2 decimal places
  /// e.g., 218.00 -> "218.00", 2180.00 -> "2,180.00"
  String _fmtAmt(double v) {
    final s = v.abs().toStringAsFixed(2);
    final parts = s.split('.');
    final intPart = parts[0];
    final dec = '.${parts[1]}';
    final len = intPart.length;
    if (len <= 3) return '${v < 0 ? '-' : ''}$intPart$dec';
    final last3 = intPart.substring(len - 3);
    final rest = intPart.substring(0, len - 3);
    final rc = rest.replaceAllMapped(
      RegExp(r'(\d{1,2})(?=(\d{2})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return '${v < 0 ? '-' : ''}$rc,$last3$dec';
  }

  /// Formats a date string as "14 Apr 2026" for this customer-facing bill.
  String _fmtStrDDMMMYYYYSpaced(String s) {
    if (s.isEmpty) return s;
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
    try {
      final dt = DateTime.parse(s.split(' ').first);
      return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      final p = s.split('-');
      if (p.length == 3 && p[0].length == 4) {
        try {
          final dt = DateTime(
            int.parse(p[0]),
            int.parse(p[1]),
            int.parse(p[2]),
          );
          return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
        } catch (_) {}
      }
      return s;
    }
  }

  /// Rupee-formatted amount as rich text — the ₹ symbol renders a shade
  /// lighter and a couple points smaller than the digits, with a single
  /// space separating it from the amount (and from a leading sign, if any).
  Widget _amountText(
    String amount, {
    String sign = '',
    required Color color,
    required double fontSize,
    required FontWeight fontWeight,
  }) {
    return RichText(
      text: TextSpan(
        children: [
          if (sign.isNotEmpty)
            TextSpan(
              text: '$sign ',
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: fontWeight,
                color: color,
              ),
            ),
          TextSpan(
            text: '₹ ',
            style: TextStyle(
              fontSize: fontSize - 2,
              fontWeight: FontWeight.w500,
              color: color.withOpacity(0.55),
            ),
          ),
          TextSpan(
            text: amount,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: fontWeight,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final itemTotal = order.groupItems.fold<double>(
      0,
      (sum, it) => sum + it.debit,
    );
    // Bill total prefers the API's own order value (over_value) — falls
    // back to items + charges - discount if that's ever missing.
    final returnedTotal = order.groupItems
        .where((i) => i.isReturn)
        .fold<double>(0, (sum, i) => sum + i.credit);
    final billTotal =
        order.overValue > 0 || returnedTotal > 0
            ? (order.overValue > 0 ? order.overValue : 0.0)
            : (itemTotal +
                order.deliveryFee +
                order.gstAmount +
                order.taxAmount +
                order.packagingFee -
                order.discountAmount);
    // Upcoming (scheduled) orders arent delivered yet: show only the status
    // (e.g. On the way) without an "on <date>" suffix.
    final isUpcoming = order.isUpcoming;
    final statusLabel =
        isUpcoming
            ? (order.orderStatus.isNotEmpty ? order.orderStatus : 'On the way')
            : (order.orderStatus.isNotEmpty ? order.orderStatus : 'Delivered');

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              // ── Header: back/close, ORDER #id, status · items, total ──────
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 14, 4),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: _ink,
                        size: 20,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            order.guoruId.isNotEmpty
                                ? 'ORDER · ${order.guoruId}'
                                : 'ORDER BILL',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            '$statusLabel · ${order.itemsCount} Items',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Show total in header, right-aligned
                    _amountText(
                      _fmtAmt(billTotal),
                      color: _ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              const Divider(height: 1, color: _border),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: EdgeInsets.zero,
                  children: [
                    // ── Status/date row ───────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            isUpcoming
                                ? Icons.local_shipping_outlined
                                : Icons.check_circle_rounded,
                            size: 16,
                            color:
                                isUpcoming ? const Color(0xFFD97706) : _success,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isUpcoming
                                  ? statusLabel
                                  : '$statusLabel on ${_fmtStrDDMMMYYYYSpaced(order.date)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(height: 8, color: _surface),
                    // ── BILL DETAILS label ───────────────────────────────────
                    const Padding(
                      padding: EdgeInsets.fromLTRB(18, 14, 18, 8),
                      child: Text(
                        'BILL DETAILS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _inkLight,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    // ── Item list ────────────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Column(
                        children:
                            order.groupItems
                                .map(
                                  (item) => Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          item.isReturn
                                              ? Icons.keyboard_return_rounded
                                              : (item.showsCancelled
                                                  ? Icons.cancel_rounded
                                                  : Icons.check_box_rounded),
                                          size: 15,
                                          color:
                                              item.isReturn
                                                  ? const Color(0xFFDB2777)
                                                  : (item.showsCancelled
                                                      ? const Color(0xFFEF4444)
                                                      : _success),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            '${item.description.isNotEmpty ? item.description : 'Item'}'
                                            '${item.showsCancelled ? ' (Cancelled)' : ''}',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  item.showsCancelled
                                                      ? const Color(0xFFEF4444)
                                                      : _ink,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 46,
                                          child: Text(
                                            'x ${double.tryParse(item.qty)?.toStringAsFixed(2) ?? item.qty}',
                                            textAlign: TextAlign.right,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: _inkLight,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        SizedBox(
                                          width: 92,
                                          child: Align(
                                            alignment: Alignment.centerRight,
                                            child: _amountText(
                                              _fmtAmt(
                                                item.isReturn
                                                    ? item.credit
                                                    : item.debit,
                                              ),
                                              sign: item.isReturn ? '+' : '',
                                              color:
                                                  item.isReturn
                                                      ? const Color(0xFFDB2777)
                                                      : _ink,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(),
                      ),
                    ),
                    const Divider(height: 20, color: _border),
                    // ── Cost breakdown — only non-zero lines render ────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Column(
                        children: [
                          _billLine('Item Total', itemTotal),
                          if (order.packagingFee > 0)
                            _billLine('Packaging', order.packagingFee),
                          if (order.gstAmount > 0)
                            _billLine('GST', order.gstAmount),
                          if (order.deliveryFee > 0)
                            _billLine('Delivery Fee', order.deliveryFee),
                          if (order.discountAmount > 0)
                            _billLine(
                              'Discount',
                              -order.discountAmount,
                              color: _success,
                            ),
                          if (order.taxAmount > 0)
                            _billLine('Taxes', order.taxAmount),
                          if (returnedTotal > 0)
                            _billLine(
                              'Returned',
                              -returnedTotal,
                              color: const Color(0xFFDB2777),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 20, color: _border),
                    // ── Payment method + Bill total ──────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            order.paymentMode.isNotEmpty
                                ? 'Paid Via ${order.paymentMode}'
                                : 'Billed to account',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _inkLight,
                            ),
                          ),
                          _amountText(
                            _fmtAmt(billTotal),
                            color: _ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
              const Divider(height: 1, color: _border),
              // ── Download invoice ─────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed:
                        _downloading
                            ? null
                            : () async {
                              setState(() => _downloading = true);
                              await widget.onDownloadInvoice();
                              if (mounted) setState(() => _downloading = false);
                            },
                    icon:
                        _downloading
                            ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _white,
                              ),
                            )
                            : const Icon(
                              Icons.download_rounded,
                              size: 18,
                              color: _white,
                            ),
                    label: Text(
                      _downloading ? 'Preparing…' : 'Download Invoice',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      elevation: 0,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _billLine(String label, double amount, {Color? color}) {
    final isNeg = amount < 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12.5, color: _inkLight)),
          _amountText(
            _fmtAmt(amount.abs()),
            sign: isNeg ? '-' : '',
            color: color ?? _ink,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ],
      ),
    );
  }
}

class _WhatsAppIconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF25D366);
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width / 2,
      bg,
    );

    final fg =
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.09
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;

    final path = Path();
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.28;
    path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawPath(path, fg..style = PaintingStyle.stroke);

    final tail =
        Path()
          ..moveTo(cx - r * 0.3, cy + r * 0.85)
          ..lineTo(cx - r * 0.9, cy + r * 1.4)
          ..lineTo(cx + r * 0.2, cy + r * 0.95);
    canvas.drawPath(
      tail,
      fg
        ..style = PaintingStyle.fill
        ..color = const Color(0xFF25D366),
    );
    canvas.drawPath(
      tail,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.07
        ..strokeJoin = StrokeJoin.round,
    );

    final phone =
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.08
          ..strokeCap = StrokeCap.round;
    final phonePath =
        Path()
          ..moveTo(cx - r * 0.45, cy - r * 0.6)
          ..quadraticBezierTo(
            cx - r * 0.6,
            cy - r * 0.1,
            cx - r * 0.1,
            cy + r * 0.15,
          )
          ..quadraticBezierTo(
            cx + r * 0.3,
            cy + r * 0.5,
            cx + r * 0.55,
            cy + r * 0.3,
          );
    canvas.drawPath(phonePath, phone);
    canvas.drawPath(phonePath, phone);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Dashed vertical line through the avatar column, linking an order row
/// with its payment row.
class _DashedLinkPainter extends CustomPainter {
  const _DashedLinkPainter({required this.top, required this.bottom});

  final bool top;
  final bool bottom;

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = const Color(0xFF9CA3AF)
          ..strokeWidth = 1.5;
    const x = 32.0; // row padding 12 + half of the 40px avatar

    void dashes(double from, double to) {
      for (var y = from; y < to; y += 5) {
        final end = y + 3 < to ? y + 3 : to;
        canvas.drawLine(Offset(x, y), Offset(x, end), paint);
      }
    }

    if (top) dashes(0, 8); // down to the avatar's top edge
    if (bottom) dashes(52, size.height); // from the avatar's bottom edge
  }

  @override
  bool shouldRepaint(covariant _DashedLinkPainter old) =>
      old.top != top || old.bottom != bottom;
}