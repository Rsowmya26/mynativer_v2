// lib/screens/package/package_activation_screen.dart
//
// Package Activation Screen — mirrors order_package.php
// ─────────────────────────────────────────────────────────────────────────────
// Flow:
//   1. Load slots (get_slots)  →  fallback slot if it fails
//   2. Load package list (get_active_packages) with filters; package icons
//      are fetched once per page and cached (same method as the listing)
//   3. User taps "Place Order" → full order screen opens (package_order_screen.dart)
//   4. User picks customer (user_dropdown_list), start date
//   5. Schedule auto-built from package_products (backend rules only)
//   6. Drag chips / change slot / bulk-change slots
//   7. Tap Place → check subscriptions (user_start_subscription_list)
//   8. Stop any "Start" subscriptions (stop_subscription_status)
//   9. Confirm → place order (place_package_order)
//
// Availability & quantities come 100% from the backend:
//   - package_products[].delivery_rule     (DAILY | WEEKDAY)
//   - package_products[].allowed_weekdays  (when WEEKDAY)
//   - package_products[].total_qty / fixed_per_delivery_qty /
//     min_delivery_qty / rounding_unit / max_weight_limit
// The frontend only maps those rules onto the user's chosen start date.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:http/http.dart' as http;
// The order screen lives in its own file but shares this library's models,
// theme and helpers (they are private to the library, hence `part`).
part 'package_order_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 1 — CONSTANTS & THEME
// ─────────────────────────────────────────────────────────────────────────────

class _C {
  static const white = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF2F4FA);
  static const ink = Color(0xFF111318);
  static const inkLight = Color(0xFF6B7280);
  static const inkLighter = Color(0xFF9AA1AC);
  static const border = Color(0xFFE4E8F0);
  static const primary = Color(0xFF3B6FFF);
  static const primaryDeep = Color(0xFF6C4EFF);
  static const primarySoft = Color(0xFFEAEEFF);
  static const success = Color(0xFF10B981);
  static const danger = Color(0xFFEF4444);
  static const warning = Color(0xFFF59E0B);
  static const milk = Color(0xFFE8F5E9);
  static const buffalo = Color(0xFFFFF3E0);
  static const card = Color(0xFFFFF8E7);
}

const List<String> _kFullDayNames = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 2 — MODELS
// ─────────────────────────────────────────────────────────────────────────────

/// Mirrors the JS Slot object built in loadSlots()
class PackageSlot {
  final String id; // slot_id
  final String slotName;
  final String startTime;
  final String endTime;
  final String startTimeFormatted;
  final String endTimeFormatted;
  final String noon; // 'AM' | 'PM'

  const PackageSlot({
    required this.id,
    required this.slotName,
    required this.startTime,
    required this.endTime,
    required this.startTimeFormatted,
    required this.endTimeFormatted,
    required this.noon,
  });

  String get displayName =>
      '$slotName ($startTimeFormatted - $endTimeFormatted)';

  static String _noon(String startTime) {
    final h = int.tryParse(startTime.split(':').first) ?? 0;
    return h < 12 ? 'AM' : 'PM';
  }

  factory PackageSlot.fromJson(Map<String, dynamic> j) {
    final start = j['start_time']?.toString() ?? '';
    return PackageSlot(
      id: j['slot_id']?.toString() ?? '',
      slotName: j['slot_name']?.toString() ?? '',
      startTime: start,
      endTime: j['end_time']?.toString() ?? '',
      startTimeFormatted: j['start_time_formatted']?.toString() ?? start,
      endTimeFormatted: j['end_time_formatted']?.toString() ?? '',
      noon: _noon(start),
    );
  }
}

/// A package-product as returned inside `package_products`.
/// All availability + quantity fields come from the backend.
class PackageProduct {
  final String productId;
  final String productName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unit;
  final String qsProductId;
  final String qsProductName;
  final double qsQty;
  final String qsUnit;
  final double totalQty;
  final double productQty; // raw product_qty (display)
  final double minDeliveryQty;
  final double maxWeightLimit;
  final double roundingUnit;
  final double fixedPerDeliveryQty;
  final String deliveryRule; // DAILY | WEEKDAY | ''
  final List<String> allowedWeekdays;
  final String type; // Package_Product
  final double nativerPrice;
  final String spuId;

  const PackageProduct({
    required this.productId,
    required this.productName,
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unit,
    required this.qsProductId,
    required this.qsProductName,
    required this.qsQty,
    required this.qsUnit,
    required this.totalQty,
    this.productQty = 0,
    required this.minDeliveryQty,
    required this.maxWeightLimit,
    required this.roundingUnit,
    required this.fixedPerDeliveryQty,
    required this.deliveryRule,
    required this.allowedWeekdays,
    required this.type,
    required this.nativerPrice,
    required this.spuId,
  });

  factory PackageProduct.fromJson(Map<String, dynamic> j) {
    final pricing = (j['pricing'] as Map?)?.cast<String, dynamic>() ?? const {};
    double d(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
    return PackageProduct(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unit: j['unit']?.toString() ?? '',
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      qsQty: d(j['qs_qty']),
      qsUnit: j['qs_unit']?.toString() ?? '',
      totalQty: d(j['total_qty'] ?? j['product_qty']),
      productQty: d(j['product_qty']),
      minDeliveryQty: d(j['min_delivery_qty']),
      maxWeightLimit: d(j['max_weight_limit']),
      roundingUnit: d(j['rounding_unit']),
      fixedPerDeliveryQty: d(j['fixed_per_delivery_qty']),
      deliveryRule: j['delivery_rule']?.toString() ?? '',
      allowedWeekdays:
          (j['allowed_weekdays'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      type: j['type']?.toString() ?? 'Package_Product',
      nativerPrice: d(pricing['nativer_price']),
      spuId: pricing['spu_id']?.toString() ?? '',
    );
  }
}

/// A package card returned by get_active_packages
class ActivePackage {
  final String packageId;
  final String packageName;
  final int packageDuration;
  final double packagePrice;
  final String productId;
  final String productName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unit;
  final String qsProductId;
  final String qsProductName;
  final double qsQty;
  final String qsUnit;
  final String type;
  final double marketPrice;
  final String spuFromDate;
  final String spuToDate;
  final String spuId;
  final double nativerPrice;
  final String description; // product.description
  final List<PackageProduct> packageProducts;

  const ActivePackage({
    required this.packageId,
    required this.packageName,
    required this.packageDuration,
    required this.packagePrice,
    required this.productId,
    required this.productName,
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unit,
    required this.qsProductId,
    required this.qsProductName,
    required this.qsQty,
    required this.qsUnit,
    required this.type,
    required this.marketPrice,
    required this.spuFromDate,
    required this.spuToDate,
    required this.spuId,
    required this.nativerPrice,
    this.description = '',
    required this.packageProducts,
  });

  factory ActivePackage.fromJson(Map<String, dynamic> j) {
    final product = (j['product'] as Map?)?.cast<String, dynamic>() ?? const {};
    final pricing =
        (product['pricing'] as Map?)?.cast<String, dynamic>() ?? const {};
    double d(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
    final products =
        (j['package_products'] as List?)
            ?.whereType<Map>()
            .map((e) => PackageProduct.fromJson(e.cast<String, dynamic>()))
            .toList() ??
        const <PackageProduct>[];
    return ActivePackage(
      packageId: j['package_id']?.toString() ?? '',
      packageName:
          j['package_name']?.toString() ??
          product['product_name']?.toString() ??
          '-',
      packageDuration:
          int.tryParse(j['package_duration']?.toString() ?? '') ?? 7,
      packagePrice: d(j['package_price'] ?? pricing['nativer_price']),
      productId: product['product_id']?.toString() ?? '',
      productName: product['product_name']?.toString() ?? '',
      categoryId: product['category_id']?.toString() ?? '',
      categoryName: product['category_name']?.toString() ?? '',
      unitId: product['unit_id']?.toString() ?? '',
      unit: product['unit']?.toString() ?? '',
      qsProductId: product['qs_product_id']?.toString() ?? '',
      qsProductName: product['qs_product_name']?.toString() ?? '',
      qsQty: d(product['qs_qty']),
      qsUnit: product['qs_unit']?.toString() ?? '',
      type: product['type']?.toString() ?? 'Package',
      marketPrice: d(pricing['market_price']),
      spuFromDate: pricing['spu_from_date']?.toString() ?? '',
      spuToDate: pricing['spu_to_date']?.toString() ?? '',
      spuId: pricing['spu_id']?.toString() ?? '',
      nativerPrice: d(pricing['nativer_price']),
      description: (product['description']?.toString() ?? '').trim(),
      packageProducts: products,
    );
  }
}

/// A user from user_dropdown_list
class AppUserLite {
  final String userId;
  final String name;
  const AppUserLite({required this.userId, required this.name});
  factory AppUserLite.fromJson(Map<String, dynamic> j) => AppUserLite(
    userId: j['user_id']?.toString() ?? '',
    name: j['first_name']?.toString() ?? '',
  );
}

/// A subscription from user_start_subscription_list
class ActiveSubscription {
  final String subscriptionId;
  final String productName;
  final String qty;
  final String unitName;
  final String noon;
  final String orderIntervalName;
  final String updatedByName;
  final String status; // Start | Stop
  const ActiveSubscription({
    required this.subscriptionId,
    required this.productName,
    required this.qty,
    required this.unitName,
    required this.noon,
    required this.orderIntervalName,
    required this.updatedByName,
    required this.status,
  });
  factory ActiveSubscription.fromJson(Map<String, dynamic> j) =>
      ActiveSubscription(
        subscriptionId: j['subscription_id']?.toString() ?? '',
        productName: j['product_name']?.toString() ?? '',
        qty: j['qty']?.toString() ?? '',
        unitName: j['unit_name']?.toString() ?? '',
        noon: j['noon']?.toString() ?? '',
        orderIntervalName: j['order_interval_name']?.toString() ?? '',
        updatedByName: j['updated_by_name']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
      );
}

/// One chip = a single product scheduled on a day
class ScheduleChip {
  final String productId;
  final String productName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unit;
  final String qsProductId;
  final String qsProductName;
  final double qsQty;
  final String qsUnit;
  final double orderQty;
  final double nativerPrice;
  final String spuId;
  final String type;
  final double totalQty;
  final double maxLimit;
  final String displayQsUnit;
  final double displayQsQty;
  final bool isBalance;
  // mutable
  String slotId;
  String slotName;
  String slotDisplay;
  String slotNoon;

  ScheduleChip({
    required this.productId,
    required this.productName,
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unit,
    required this.qsProductId,
    required this.qsProductName,
    required this.qsQty,
    required this.qsUnit,
    required this.orderQty,
    required this.nativerPrice,
    required this.spuId,
    required this.type,
    required this.totalQty,
    required this.maxLimit,
    required this.displayQsUnit,
    required this.displayQsQty,
    this.isBalance = false,
    required this.slotId,
    required this.slotName,
    required this.slotDisplay,
    required this.slotNoon,
  });

  ScheduleChip copy() => ScheduleChip(
    productId: productId,
    productName: productName,
    categoryId: categoryId,
    categoryName: categoryName,
    unitId: unitId,
    unit: unit,
    qsProductId: qsProductId,
    qsProductName: qsProductName,
    qsQty: qsQty,
    qsUnit: qsUnit,
    orderQty: orderQty,
    nativerPrice: nativerPrice,
    spuId: spuId,
    type: type,
    totalQty: totalQty,
    maxLimit: maxLimit,
    displayQsUnit: displayQsUnit,
    displayQsQty: displayQsQty,
    isBalance: isBalance,
    slotId: slotId,
    slotName: slotName,
    slotDisplay: slotDisplay,
    slotNoon: slotNoon,
  );
}

/// One day of the delivery schedule
class ScheduleDay {
  final int index;
  final DateTime date;
  final String dayName; // Monday
  final String dayAbbr; // Mon
  final String displayDate;
  final List<ScheduleChip> products;

  ScheduleDay({
    required this.index,
    required this.date,
    required this.dayName,
    required this.dayAbbr,
    required this.displayDate,
    required this.products,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 4 — DATE / NUMBER HELPERS
// ─────────────────────────────────────────────────────────────────────────────

String fmtYmd(DateTime d) => '${d.year}-${_p(d.month)}-${_p(d.day)}';
String _p(int n) => n.toString().padLeft(2, '0');

const _kMonths = [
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
const _kDayAbbr = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

String fmtReadable(String ymd) {
  if (ymd.isEmpty) return '—';
  try {
    final parts = ymd.split('-');
    final y = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final d = int.parse(parts[2]);
    return '${_p(d)} ${_kMonths[m - 1]} $y';
  } catch (_) {
    return ymd;
  }
}

String fmtDisplayDate(DateTime d) =>
    '${_p(d.day)} ${_kMonths[d.month - 1]} ${d.year} (${_kDayAbbr[d.weekday % 7]})';

String dayNameOf(DateTime d) => _kFullDayNames[d.weekday % 7];

String fmtQty(double q) =>
    q == q.roundToDouble()
        ? q.toInt().toString()
        : q
            .toStringAsFixed(2)
            .replaceAll(RegExp(r'0+$'), '')
            .replaceAll(RegExp(r'\.$'), '');

DateTime tomorrow() {
  final t = DateTime.now().add(const Duration(days: 1));
  return DateTime(t.year, t.month, t.day);
}

DateTime addDays(DateTime d, int n) {
  final r = d.add(Duration(days: n));
  return DateTime(r.year, r.month, r.day);
}

/// Renders any '₹' in [text] smaller than the digits, followed by a space
/// (e.g. "₹ 1,250.00"). Use instead of Text() wherever a price is shown.
class RupeeText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final double symbolScale;
  const RupeeText(this.text, {super.key, this.style, this.symbolScale = 0.62});

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final symbolSize = (base.fontSize ?? 14) * symbolScale;
    final parts = text.split('₹');
    final spans = <InlineSpan>[];
    for (int i = 0; i < parts.length; i++) {
      if (i > 0) {
        spans.add(
          TextSpan(
            text: '₹ ',
            style: TextStyle(fontSize: symbolSize, fontWeight: FontWeight.w600),
          ),
        );
      }
      final chunk = i > 0 ? parts[i].trimLeft() : parts[i];
      if (chunk.isNotEmpty) spans.add(TextSpan(text: chunk));
    }
    return Text.rich(TextSpan(style: style, children: spans));
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 5 — MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class PackageActivationScreen extends StatefulWidget {
  final Map<String, dynamic> employee;

  /// Optional: when this screen is opened for one specific customer (e.g.
  /// from the Add Collection screen), the order screen shows that customer
  /// pre-filled and read-only. Null (default) = normal flow, unchanged.
  final String? presetUserId;
  final String? presetUserName;

  const PackageActivationScreen({
    super.key,
    required this.employee,
    this.presetUserId,
    this.presetUserName,
  });

  @override
  State<PackageActivationScreen> createState() =>
      _PackageActivationScreenState();
}

class _PackageActivationScreenState extends State<PackageActivationScreen>
    with TickerProviderStateMixin {
  final ApiService _api = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  String _employeeId = '';
  String _employeeName = '';

  // Slots (shared across the whole screen)
  List<PackageSlot> _slots = [];
  PackageSlot? _defaultSlot;
  bool _slotsLoading = false;

  // Packages list
  List<ActivePackage> _packages = [];
  bool _packagesLoading = true;
  String _packagesError = '';
  int _totalRecords = 0;
  int _currentPage = 1;
  static const int _perPage = 10;
  int _totalPages = 1;

  // Filters
  String _search = '';
  String _category = ''; // '' | 'milk' | 'non_milk'
  String _duration = ''; // '' | '7' | '15' | '30' | custom

  // Users
  List<AppUserLite> _users = [];
  bool _usersLoading = false;

  // ── Icon cache (same method as PackageListingScreen) ───────────────────
  // Icons are fetched ONCE when a page of packages loads, then kept here.
  // Scrolling only reads from this map — no network calls while scrolling.
  final http.Client _http = http.Client(); // one client → connections reused
  final Map<String, Uint8List?> _iconCache = {}; // null = no icon found
  final Set<String> _iconLoadingIds = {};

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _http.close();
    super.dispose();
  }

  // ── Icons: fetch once per product, in small parallel batches ────────────
  Future<void> _preloadIcons(List<ActivePackage> list) async {
    final ids =
        <String>{
          for (final p in list)
            if (p.productId.isNotEmpty &&
                !_iconCache.containsKey(p.productId) &&
                !_iconLoadingIds.contains(p.productId))
              p.productId,
        }.toList();
    if (ids.isEmpty) return;

    if (mounted) setState(() => _iconLoadingIds.addAll(ids));

    const batch = 8; // 8 products at a time (each tries 3 extensions at once)
    for (var i = 0; i < ids.length; i += batch) {
      final chunk = ids.skip(i).take(batch);
      await Future.wait(
        chunk.map((id) async {
          final bytes = await _fetchIcon(id);
          if (!mounted) return;
          setState(() {
            _iconCache[id] = bytes;
            _iconLoadingIds.remove(id);
          });
        }),
      );
      if (!mounted) return;
    }
  }

  /// Same proxy as EditPackageScreen._loadIcon(); the 3 extensions are
  /// requested in parallel and the first valid one (jpeg → png → jpg) wins.
  Future<Uint8List?> _fetchIcon(String productId) async {
    Future<Uint8List?> one(String ext) async {
      try {
        final url = ApiService.packageIconProxyUrl(productId, extension: ext);
        final res = await _http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 12));
        if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
          // make sure the body really is an image (proxy may send HTML/JSON)
          await ui.instantiateImageCodec(res.bodyBytes, targetWidth: 32);
          return res.bodyBytes;
        }
      } catch (e) {
        debugPrint('🖼️ package icon ($ext) → $e');
      }
      return null;
    }

    final results = await Future.wait([one('jpeg'), one('png'), one('jpg')]);
    for (final r in results) {
      if (r != null) return r;
    }
    return null;
  }

  Future<void> _bootstrap() async {
    // Employee info comes from the screen's `employee` map (same as the
    // other screens); ApiService handles employee_id / session_id on calls.
    _employeeId = widget.employee['employee_id']?.toString() ?? '';
    _employeeName = widget.employee['employee_name']?.toString() ?? 'Staff';

    await Future.wait([_loadSlots(), _loadUsers()]);
    await _loadPackages();
  }

  // ── API: get_slots ──────────────────────────────────────────────────────
  Future<void> _loadSlots() async {
    if (!mounted) return;
    setState(() => _slotsLoading = true);
    try {
      final resp = await _api.callApi(
        requestTag: 'get_slots',
        vcon: const {},
        requireAuth: true,
      );
      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};
      if (content['error'] == false) {
        final raw = (content['data'] as List?) ?? const [];
        final slots =
            raw
                .whereType<Map>()
                .map((e) => PackageSlot.fromJson(e.cast<String, dynamic>()))
                .toList();
        if (!mounted) return;
        setState(() {
          _slots = slots;
          _defaultSlot = slots.isNotEmpty ? slots.first : _fallbackSlot();
          _slotsLoading = false;
        });
      } else {
        _applyFallbackSlot();
      }
    } catch (_) {
      _applyFallbackSlot();
    }
  }

  void _applyFallbackSlot() {
    if (!mounted) return;
    setState(() {
      _defaultSlot = _fallbackSlot();
      _slots = [_defaultSlot!];
      _slotsLoading = false;
    });
  }

  PackageSlot _fallbackSlot() => const PackageSlot(
    id: 'SLOT_0001',
    slotName: 'Morning',
    startTime: '06:00:00',
    endTime: '09:00:00',
    startTimeFormatted: '6:00 AM',
    endTimeFormatted: '9:00 AM',
    noon: 'AM',
  );

  // ── API: user_dropdown_list ─────────────────────────────────────────────
  Future<void> _loadUsers() async {
    if (!mounted) return;
    setState(() => _usersLoading = true);
    try {
      final resp = await _api.callApi(
        requestTag: 'user_dropdown_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};
      final raw = (content['users'] as List?) ?? const [];
      final list =
          raw
              .whereType<Map>()
              .map((e) => AppUserLite.fromJson(e.cast<String, dynamic>()))
              .toList();
      if (!mounted) return;
      setState(() {
        _users = list;
        _usersLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _users = [];
        _usersLoading = false;
      });
    }
  }

  // ── API: get_active_packages ────────────────────────────────────────────
  Future<void> _loadPackages({int? page}) async {
    if (!mounted) return;
    final p = page ?? _currentPage;
    setState(() {
      _packagesLoading = true;
      _packagesError = '';
    });

    try {
      final vcon = <String, dynamic>{
        'search': _search,
        'page': p,
        'per_page': _perPage,
        'milk_category': _category,
        'package_duration': _duration,
      };

      final resp = await _api.callApi(
        requestTag: 'get_active_packages',
        vcon: vcon,
        requireAuth: true,
      );
      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};

      if (content['error'] == false) {
        final rawPkgs = (content['packages'] as List?) ?? const [];
        final pkgs =
            rawPkgs
                .whereType<Map>()
                .map((e) => ActivePackage.fromJson(e.cast<String, dynamic>()))
                .toList();
        final pag =
            (content['pagination'] as Map?)?.cast<String, dynamic>() ?? {};
        if (!mounted) return;
        setState(() {
          _packages = pkgs;
          _currentPage =
              int.tryParse(pag['current_page']?.toString() ?? '') ?? p;
          _totalPages = int.tryParse(pag['total_pages']?.toString() ?? '') ?? 1;
          _totalRecords =
              int.tryParse(pag['total_records']?.toString() ?? '') ??
              pkgs.length;
          _packagesLoading = false;
        });
        _preloadIcons(pkgs); // not awaited — icons fill in as they arrive
      } else {
        if (!mounted) return;
        setState(() {
          _packagesError =
              content['message']?.toString() ?? 'Failed to load packages';
          _packages = [];
          _packagesLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _packagesError = e.toString().replaceFirst('Exception: ', '');
        _packages = [];
        _packagesLoading = false;
      });
    }
  }

  // Opens the order as a separate full screen (package_order_screen.dart),
  // passing everything this page already has loaded.
  void _openOrderScreen(ActivePackage pkg) {
    // Customer fixed by the caller (optional) → hand it to the order screen.
    AppUserLite? presetUser;
    final presetId = widget.presetUserId ?? '';
    if (presetId.isNotEmpty) {
      for (final u in _users) {
        if (u.userId == presetId) {
          presetUser = u;
          break;
        }
      }
      presetUser ??= AppUserLite(
        userId: presetId,
        name: widget.presetUserName ?? '',
      );
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => PackageOrderScreen(
              pkg: pkg,
              slots: _slots,
              defaultSlot: _defaultSlot ?? _fallbackSlot(),
              users: _users,
              employeeId: _employeeId,
              employeeName: _employeeName,
              presetUser: presetUser,
              api: _api,
              onCompleted: () {
                // Close the order screen, then refresh the package list
                Navigator.of(context).pop();
                _loadPackages();
              },
            ),
      ),
    );
  }

  // ── Search / filter handlers ────────────────────────────────────────────
  void _onSearchChanged(String v) {
    _search = v.trim();
  }

  void _commitSearch() {
    _currentPage = 1;
    _loadPackages(page: 1);
  }

  void _setCategory(String cat) {
    setState(() => _category = cat);
    _currentPage = 1;
    _loadPackages(page: 1);
  }

  void _clearFilters() {
    _searchCtrl.clear();
    setState(() {
      _search = '';
      _category = '';
      _duration = '';
      _currentPage = 1;
    });
    _loadPackages(page: 1);
  }

  // ── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildFilterBar(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _C.white,
        border: Border(bottom: BorderSide(color: _C.border)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _C.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: _C.ink,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_C.primary, _C.primaryDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.inventory_2_rounded,
              color: _C.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Active Packages',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _C.ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
          // ── Pagination (same style as Stock Entry app-bar) ──
          if (_totalPages > 1) ...[
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_left_rounded,
                size: 30,
                color: _currentPage > 1 ? _C.primary : _C.inkLighter,
              ),
              onPressed:
                  _currentPage > 1 && !_packagesLoading
                      ? () => _loadPackages(page: _currentPage - 1)
                      : null,
            ),
            Text(
              '$_currentPage/$_totalPages',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _C.ink,
              ),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_right_rounded,
                size: 30,
                color: _currentPage < _totalPages ? _C.primary : _C.inkLighter,
              ),
              onPressed:
                  _currentPage < _totalPages && !_packagesLoading
                      ? () => _loadPackages(page: _currentPage + 1)
                      : null,
            ),
            const SizedBox(width: 4),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      color: _C.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        children: [
          // Search row
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _C.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _C.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 19, color: _C.inkLight),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      hintText: 'Search packages...',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    style: const TextStyle(fontSize: 13, color: _C.ink),
                    onChanged: _onSearchChanged,
                    onSubmitted: (_) => _commitSearch(),
                  ),
                ),
                if (_searchCtrl.text.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _searchCtrl.clear();
                      _onSearchChanged('');
                      _clearFilters();
                    },
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _C.inkLight,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Category / Duration filters
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _catChip('All', '', Icons.apps_rounded),
                const SizedBox(width: 6),
                _catChip('Milk', 'milk', Icons.local_drink_rounded),
                const SizedBox(width: 6),
                _catChip('Non-Milk', 'non_milk', Icons.eco_rounded),
                const SizedBox(width: 12),
                _durationDropdown(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _catChip(String label, String value, IconData icon) {
    final active = _category == value;
    return GestureDetector(
      onTap: () => _setCategory(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? _C.primary : _C.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? _C.primary : _C.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: active ? _C.white : _C.inkLight),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: active ? _C.white : _C.inkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _durationDropdown() {
    return PopupMenuButton<String>(
      onSelected: (v) {
        setState(() => _duration = v);
        _currentPage = 1;
        _loadPackages(page: 1);
      },
      color: _C.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _C.border),
      ),
      itemBuilder:
          (_) => [
            _durationItem('', 'Any'),
            _durationItem('7', '7 days'),
            _durationItem('15', '15 days'),
            _durationItem('30', '30 days'),
          ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: _C.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _C.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.schedule_rounded, size: 13, color: _C.inkLight),
            const SizedBox(width: 5),
            Text(
              _duration.isEmpty ? 'Any Duration' : '$_duration days',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _C.inkLight,
              ),
            ),
            const Icon(Icons.expand_more_rounded, size: 15, color: _C.inkLight),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _durationItem(String v, String label) => PopupMenuItem(
    value: v,
    child: Text(label, style: const TextStyle(fontSize: 13, color: _C.ink)),
  );

  Widget _buildBody() {
    if (_packagesLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_packagesError.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 44, color: _C.danger),
            const SizedBox(height: 12),
            Text(_packagesError, style: const TextStyle(color: _C.inkLight)),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () => _loadPackages(),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: _C.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('Retry', style: TextStyle(color: _C.white)),
              ),
            ),
          ],
        ),
      );
    }
    if (_packages.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_rounded, size: 44, color: _C.inkLight),
            SizedBox(height: 12),
            Text(
              'No active packages found',
              style: TextStyle(color: _C.inkLight),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _packages.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder:
          (_, i) => _PackageCard(
            pkg: _packages[i],
            iconBytes: _iconCache[_packages[i].productId],
            iconLoading: _iconLoadingIds.contains(_packages[i].productId),
            onPlace: () => _openOrderScreen(_packages[i]),
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SECTION 6 — PACKAGE LIST CARD
// Same design as the card in package_listing_screen.dart: round package icon,
// title + description, price box, what's included, and a date / duration footer.
// ─────────────────────────────────────────────────────────────────────────────

class _PackageCard extends StatelessWidget {
  final ActivePackage pkg;
  final Uint8List? iconBytes; // pre-fetched by the screen (null = none found)
  final bool iconLoading;
  final VoidCallback onPlace;
  const _PackageCard({
    required this.pkg,
    required this.iconBytes,
    required this.iconLoading,
    required this.onPlace,
  });

  // ── Palette — same as the listing card ──
  static const _navy = Color(0xFF14246B);
  static const _subText = Color(0xFF6B7280);
  static const _saveGreen = Color(0xFF1B7F3B);

  /// Soft price-box gradient: the screen's blue tint fading into mint.
  static const _priceGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFE9EEFF), Color(0xFFE6F6EE)],
  );

  /// 3599 -> "₹3,599"   |   130100 -> "₹1,30,100"   (Indian grouping)
  String _inr(double v) {
    final isWhole = v == v.roundToDouble();
    final fixed = isWhole ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    final parts = fixed.split('.');
    final s = parts[0];
    String grouped;
    if (s.length <= 3) {
      grouped = s;
    } else {
      final last3 = s.substring(s.length - 3);
      var rest = s.substring(0, s.length - 3);
      final buf = <String>[];
      while (rest.length > 2) {
        buf.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) buf.insert(0, rest);
      grouped = '${buf.join(',')},$last3';
    }
    return '₹$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  String _qty(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  /// "Regular Milk" (qs_product_name) — falls back to the product name.
  String _prodName(PackageProduct p) =>
      p.qsProductName.isNotEmpty ? p.qsProductName : p.productName;

  /// "30 Ltr" (product_qty + unit)
  String _prodQty(PackageProduct p) =>
      '${p.productQty > 0 ? '${_qty(p.productQty)} ' : ''}${p.unit}'.trim();

  String get _description {
    if (pkg.description.trim().isNotEmpty) return pkg.description.trim();
    final names =
        pkg.packageProducts
            .map((p) => _prodName(p))
            .where((n) => n.isNotEmpty)
            .toList();
    if (names.isEmpty) return pkg.packageName;
    return 'Package packed with ${names.take(3).join(', ')}'
        '${names.length > 3 ? ' & more' : ''}.';
  }

  @override
  Widget build(BuildContext context) {
    final save = pkg.marketPrice - pkg.packagePrice;
    final hasSave = save > 0 && pkg.marketPrice > 0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onPlace,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: _navy.withOpacity(0.10),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Icon + title / description ──
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _PackageIconAvatar(
                  bytes: iconBytes,
                  loading: iconLoading,
                  size: 50,
                  accent: _C.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pkg.packageName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.25,
                          color: _subText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // ── Package price box ──
            _priceBox(save, hasSave),
            const SizedBox(height: 10),

            // ── What's included ──
            if (pkg.packageProducts.isNotEmpty) _included(),
          ],
        ),
      ),
    );
  }

  // ── "PACKAGE PRICE  ₹3,599 ₹4,900        [Save ₹1,301]" ──
  Widget _priceBox(double save, bool hasSave) {
    final hasMrp = pkg.marketPrice > pkg.packagePrice;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        gradient: _priceGradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.primary.withOpacity(0.10)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'PACKAGE PRICE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: _C.primary,
                  ),
                ),
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      RupeeText(
                        _inr(pkg.packagePrice),
                        symbolScale: 0.8,
                        style: const TextStyle(
                          fontSize: 24,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: Colors.black,
                        ),
                      ),
                      if (hasMrp) ...[
                        const SizedBox(width: 8),
                        RupeeText(
                          _inr(pkg.marketPrice),
                          symbolScale: 0.8,
                          style: const TextStyle(
                            fontSize: 13,
                            color: _subText,
                            decoration: TextDecoration.lineThrough,
                            decorationThickness: 1.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (hasSave) ...[const SizedBox(width: 8), _saveBadge(save)],
        ],
      ),
    );
  }

  // ── Green "Save ₹1,301" pill ──
  Widget _saveBadge(double save) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _saveGreen,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.sell_outlined, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          RupeeText(
            'Save ${_inr(save)}',
            symbolScale: 0.85,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // ── WHAT'S INCLUDED  [N items] + product rows ──
  Widget _included() {
    final count = pkg.packageProducts.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                "WHAT'S INCLUDED",
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: _subText,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                color: _C.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count ${count == 1 ? 'item' : 'items'}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: _C.white,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                color: _C.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.schedule_rounded, size: 12, color: _C.white),
                  const SizedBox(width: 4),
                  Text(
                    '${pkg.packageDuration} Days',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _C.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        for (final p in pkg.packageProducts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2.5),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _prodName(p),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  _prodQty(p),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _subText,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PACKAGE ICON AVATAR — display only; bytes are pre-fetched by the screen
// ─────────────────────────────────────────────────────────────────────────────

class _PackageIconAvatar extends StatelessWidget {
  final Uint8List? bytes;
  final bool loading;
  final double size;
  final Color accent;

  const _PackageIconAvatar({
    required this.bytes,
    required this.loading,
    required this.size,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(
      Icons.inventory_2_rounded,
      size: size * 0.41,
      color: accent.withOpacity(0.7),
    );
    final px = (size * MediaQuery.of(context).devicePixelRatio).round();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: [
          BoxShadow(
            color: accent.withOpacity(0.18),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipOval(
        child:
            bytes != null
                ? Image.memory(
                  bytes!,
                  fit: BoxFit.cover,
                  width: size,
                  height: size,
                  cacheWidth: px, // decode at display size, not full size
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => Center(child: fallback),
                )
                : loading
                ? const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
                : Center(child: fallback),
      ),
    );
  }
}
