// lib/screens/product_approval/product_approval_screen.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../services/api_service.dart';
import '../Products/AllProductScreen.dart' show openProductInfoScreen;
import '../combo/combo_listing_screen.dart' show openComboInfoScreen;

// ─────────────────────────────────────────────────────────────────────────────
// API TAGS
//   get_pending_approval_list  → vcon: { search, page, per_page,
//                                        type (optional: Regular|Combo|Package|Live|Nativer),
//                                        business_type: hyviun|velon }
//   update_product_approval    → vcon: { product_id,
//                                        product_details: { action: approve|reject,
//                                                           rejection_reason (reject only) },
//                                        spu_prices: [ { spu_id, action: approve|reject,
//                                                        rejection_reason (reject only) } ],
//                                        offer_prices: [ { offer_id, action, rejection_reason } ] }
// ─────────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────────
// FORMAT HELPERS
// ─────────────────────────────────────────────────────────────────────────────
double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;

/// null / "" / non-numeric → null (so a missing value is not shown as ₹0).
double? _numOrNull(dynamic v) {
  if (v == null) return null;
  return double.tryParse(v.toString());
}

String _moneyOrDash(double? v) => v == null ? '—' : _money(v);

/// ₹1,29,900 / ₹1,312.50 — Indian digit grouping, decimals only when needed.
String _money(num v, {bool signed = false}) {
  final neg = v < 0;
  final abs = v.abs().toDouble();
  final isWhole = abs == abs.roundToDouble();
  final fixed = isWhole ? abs.toStringAsFixed(0) : abs.toStringAsFixed(2);
  final parts = fixed.split('.');
  var intPart = parts[0];
  if (intPart.length > 3) {
    final last3 = intPart.substring(intPart.length - 3);
    var rest = intPart.substring(0, intPart.length - 3);
    rest = rest.replaceAllMapped(
      RegExp(r'(\d)(?=(\d\d)+$)'),
          (m) => '${m[1]},',
    );
    intPart = '$rest,$last3';
  }
  final body = parts.length > 1 ? '$intPart.${parts[1]}' : intPart;
  final sign = neg ? '-' : (signed && v > 0 ? '+' : '');
  return '$sign₹$body';
}

/// 0.25 → "0.25", 0.1 → "0.1", 1.0 → "1" (up to 3 decimals, no rounding to 1).
String _qtyText(num v) {
  var s = v.toStringAsFixed(3);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

String _prettyField(String f) {
  if (f.isEmpty) return f;
  final words = f.replaceAll('_', ' ').split(' ');
  return words
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

String _prettyDateTime(String raw) {
  final d = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
  if (d == null) return raw;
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
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final ap = d.hour >= 12 ? 'PM' : 'AM';
  final mm = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${m[d.month - 1]} ${d.year}, $h12:$mm $ap';
}

/// 12:00 PM  11 Nov 2026
String _submitStamp(String raw) {
  final d = DateTime.tryParse(raw.trim().replaceFirst(' ', 'T'));
  if (d == null) return raw.trim();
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
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final ap = d.hour >= 12 ? 'PM' : 'AM';
  final mm = d.minute.toString().padLeft(2, '0');
  return '$h12:$mm $ap  ${d.day} ${m[d.month - 1]} ${d.year}';
}

String _prettyDate(String raw) {
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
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
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
/// Fields never listed in the NEW-product "Edited details" table:
/// every id field (id, product_id, category_id, unit_id, area_id,
/// qs_product_id, type_id, created_by_id …) and the created / updated stamps.
bool _hiddenNewField(String field) {
  final f = field.toLowerCase();
  return f == 'id' ||
      f.endsWith('_id') ||
      f.endsWith(' id') ||
      f == 'created_at' ||
      f == 'updated_at';
}

class _FieldChange {
  final String field;
  final String previous;
  final String current;
  // Raw JSON values (List / Map for package_details & product_details).
  final dynamic previousRaw;
  final dynamic currentRaw;
  const _FieldChange(
      this.field,
      this.previous,
      this.current, [
        this.previousRaw,
        this.currentRaw,
      ]);

  static List<_FieldChange> parseList(dynamic raw) {
    // New API shape: { before: {..}, after: {..}, changed_fields: [..] }
    if (raw is Map) {
      final before = raw['before'] is Map ? raw['before'] as Map : const {};
      final after = raw['after'] is Map ? raw['after'] as Map : const {};
      final fields =
      raw['changed_fields'] is List
          ? (raw['changed_fields'] as List).map((e) => e.toString())
          : <String>{
        ...before.keys.map((k) => k.toString()),
        ...after.keys.map((k) => k.toString()),
      };
      return fields
          .map(
            (f) => _FieldChange(
          f,
          before[f]?.toString() ?? '',
          after[f]?.toString() ?? '',
          before[f],
          after[f],
        ),
      )
          .toList();
    }
    // Old API shape: [ {field, previous, current}, ... ]
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map(
          (m) => _FieldChange(
        m['field']?.toString() ?? '',
        m['previous']?.toString() ?? '',
        m['current']?.toString() ?? '',
        m['previous'],
        m['current'],
      ),
    )
        .toList();
  }
}

class _SpuPrice {
  final String spuId;
  final double marketPrice;
  final double nativerPrice;
  final String fromDate;
  final String toDate;
  final double? vsMarket;
  final double? vsNativer;
  final bool belowPurchaseCost;

  // Extra fields shown in the "Price entry details" review table.
  final double pmnPrice;
  final String qsProductName;
  final double qsQty;
  final String qsUnit;
  final String staffName;
  final String createdAt;
  final String source;
  final String unitId;
  final String updatedAt;
  final bool isAppListing;
  final bool isInternalListing;
  final double? recommendedSales;

  /// Type of THIS price entry (Regular | Live | Combo …) from
  /// prices.pending_spu_prices[].type — may differ from the product's type.
  final String type;

  const _SpuPrice({
    required this.spuId,
    required this.marketPrice,
    required this.nativerPrice,
    required this.fromDate,
    required this.toDate,
    required this.vsMarket,
    required this.vsNativer,
    required this.belowPurchaseCost,
    this.pmnPrice = 0,
    this.qsProductName = '',
    this.qsQty = 0,
    this.qsUnit = '',
    this.staffName = '',
    this.createdAt = '',
    this.source = '',
    this.unitId = '',
    this.updatedAt = '',
    this.isAppListing = false,
    this.isInternalListing = false,
    this.recommendedSales,
    this.type = '',
  });

  /// Our price vs recommended sales price. Uses the API's vs_recommended when
  /// present, otherwise computes nativer price − recommended sales price.
  double? get deltaVsRecommended {
    if (vsNativer != null) return vsNativer;
    final r = recommendedSales;
    if (r == null || r <= 0) return null;
    return nativerPrice - r;
  }

  /// Discount amount = Market Price (MRP) − Nativer Price (our selling price).
  /// Computed on frontend for regular (SPU) products.
  double get discountPrice {
    final d = marketPrice - nativerPrice;
    return d > 0 ? d : 0;
  }

  /// Discount % = ((MRP − Our Price) / MRP) × 100.
  /// Computed on frontend for regular (SPU) products.
  double get discountPercent {
    if (marketPrice <= 0) return 0;
    final p = ((marketPrice - nativerPrice) / marketPrice) * 100;
    return p > 0 ? p : 0;
  }

  factory _SpuPrice.fromJson(Map<String, dynamic> j) {
    final vs = j['vs_recommended'];
    double? pick(String k) => vs is Map && vs[k] != null ? _num(vs[k]) : null;
    return _SpuPrice(
      spuId: j['spu_id']?.toString() ?? '',
      marketPrice: _num(j['market_price']),
      nativerPrice: _num(j['nativer_price']),
      fromDate: j['spu_from_date']?.toString() ?? '',
      toDate: j['spu_to_date']?.toString() ?? '',
      vsMarket: pick('market_price'),
      vsNativer: pick('nativer_price'),
      belowPurchaseCost: j['below_purchase_cost'] == true,
      pmnPrice: _num(j['pmn_price']),
      qsProductName: j['qs_product_name']?.toString() ?? '',
      qsQty: _num(j['qs_qty']),
      qsUnit: j['qs_unit']?.toString() ?? '',
      staffName: j['staff_name']?.toString() ?? '',
      createdAt: j['created_at']?.toString() ?? '',
      source: j['source']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      isAppListing:
      j['is_app_listing'] == true || j['is_app_listing']?.toString() == '1',
      isInternalListing:
      j['is_internal_listing'] == true ||
          j['is_internal_listing']?.toString() == '1',
      updatedAt: j['updated_at']?.toString() ?? '',
      recommendedSales: _numOrNull(j['recommended_sales_price']),
      type: j['type']?.toString() ?? '',
    );
  }

  static List<_SpuPrice> parseList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => _SpuPrice.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }
}

class _OfferPrice {
  final String offerId;
  final String qsUnit;
  final String qsProductName;
  final String staffName;
  final String createdAt;
  final double mrpPrice;
  final double offerPrice;
  final double discountPrice;
  final double discountPercent;
  final String startDate;
  final String endDate;
  final double? vsRecommended;
  final bool belowPurchaseCost;
  final bool isAppListing;
  final bool isInternalListing;
  final double? recommendedSales;

  /// vs_recommended from the API, else offer price − recommended sales price.
  double? get deltaVsRecommended {
    if (vsRecommended != null) return vsRecommended;
    final r = recommendedSales;
    if (r == null || r <= 0) return null;
    return offerPrice - r;
  }

  const _OfferPrice({
    required this.offerId,
    this.qsUnit = '',
    this.qsProductName = '',
    this.staffName = '',
    this.createdAt = '',
    required this.mrpPrice,
    required this.offerPrice,
    required this.discountPrice,
    required this.discountPercent,
    required this.startDate,
    required this.endDate,
    required this.vsRecommended,
    required this.belowPurchaseCost,
    this.isAppListing = false,
    this.isInternalListing = false,
    this.recommendedSales,
  });

  factory _OfferPrice.fromJson(Map<String, dynamic> j) {
    final vs = j['vs_recommended'];
    return _OfferPrice(
      offerId: j['offer_id']?.toString() ?? '',
      qsUnit: j['qs_unit']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      staffName: j['staff_name']?.toString() ?? '',
      createdAt: j['created_at']?.toString() ?? '',
      mrpPrice: _num(j['mrp_price']),
      offerPrice: _num(j['offer_price']),
      discountPrice: _num(j['discount_price']),
      discountPercent: _num(j['discount_percentage']),
      startDate: j['start_date']?.toString() ?? '',
      endDate: j['end_date']?.toString() ?? '',
      vsRecommended: vs is Map ? _numOrNull(vs['offer_price']) : null,
      belowPurchaseCost: j['below_purchase_cost'] == true,
      isAppListing:
      j['is_app_listing'] == true || j['is_app_listing']?.toString() == '1',
      isInternalListing:
      j['is_internal_listing'] == true ||
          j['is_internal_listing']?.toString() == '1',
      recommendedSales: _numOrNull(j['recommended_sales_price']),
    );
  }

  static List<_OfferPrice> parseList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => _OfferPrice.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }
}

class _ChildCost {
  final String productId;
  final String name;
  final double qty;
  final double unitPrice;
  final double purchasePrice;
  final String billDate;
  const _ChildCost(
      this.productId,
      this.name,
      this.qty,
      this.unitPrice,
      this.purchasePrice, [
        this.billDate = '',
      ]);
}

// ── Combo detail model (one entry per Combo_Product) ──
class _ComboProduct {
  final String productId;
  final String productName;
  final String displayName;
  final String aliasName;
  final String tamilName;
  final String description;
  final String categoryName;
  final String area;
  final double productQty;
  final String unit;
  final String qsProductName;
  final double qsQty;
  final String qsUnit;
  final double? maxWeightLimit; // taken from combo_index.max_weight_limit[i]
  final double? marketPrice;
  final double? pmnPrice;
  final double? nativerPrice;
  final double? unitPrice;
  final double? purchasePrice;
  final String billDate;

  /// combo_products[].changes.change_type: unchanged / changed / added / removed
  final String changeType;

  /// This child as it was before the update (null if the API sent no `before`).
  final _ComboProduct? previous;
  const _ComboProduct({
    required this.productId,
    required this.productName,
    required this.displayName,
    required this.aliasName,
    required this.tamilName,
    required this.description,
    required this.categoryName,
    required this.area,
    required this.productQty,
    required this.unit,
    required this.qsProductName,
    required this.qsQty,
    required this.qsUnit,
    required this.maxWeightLimit,
    required this.marketPrice,
    required this.pmnPrice,
    required this.nativerPrice,
    required this.unitPrice,
    required this.purchasePrice,
    required this.billDate,
    this.changeType = '',
    this.previous,
  });

  /// The child's current JSON with the values in `changes.before` laid over it.
  /// `before` may hold only the changed keys, with prices flat or nested.
  static Map<String, dynamic> _overlay(Map<String, dynamic> c, Map before) {
    final out = Map<String, dynamic>.from(c)..remove('changes');
    const groups = {
      'current_price': ['market_price', 'pmn_price', 'nativer_price'],
      'purchase': ['unit_price', 'purchase_price', 'bill_date'],
    };
    for (final g in groups.entries) {
      out[g.key] = <String, dynamic>{
        if (c[g.key] is Map) ...Map<String, dynamic>.from(c[g.key] as Map),
        if (before[g.key] is Map)
          ...Map<String, dynamic>.from(before[g.key] as Map),
        for (final k in g.value)
          if (before.containsKey(k)) k: before[k],
      };
    }
    for (final e in before.entries) {
      final k = e.key.toString();
      if (!groups.containsKey(k)) out[k] = e.value;
    }
    return out;
  }

  factory _ComboProduct.fromJson(Map<String, dynamic> c, double? maxWeight) {
    final ch = c['changes'] is Map ? c['changes'] as Map : const {};
    final before = ch['before'];
    final cp = c['current_price'] is Map ? c['current_price'] as Map : const {};
    final pu = c['purchase'] is Map ? c['purchase'] as Map : const {};
    String s(String k) => c[k]?.toString() ?? '';
    return _ComboProduct(
      productId: s('product_id'),
      productName: s('product_name'),
      displayName: s('display_name'),
      aliasName: s('alias_name'),
      tamilName: s('tamil_name'),
      description: s('description'),
      categoryName: s('category_name'),
      area: s('area'),
      productQty: _num(c['product_qty']),
      unit: s('unit'),
      qsProductName: s('qs_product_name'),
      qsQty: _num(c['qs_qty']),
      qsUnit: s('qs_unit'),
      maxWeightLimit: maxWeight,
      marketPrice: _numOrNull(cp['market_price']),
      pmnPrice: _numOrNull(cp['pmn_price']),
      nativerPrice: _numOrNull(cp['nativer_price']),
      unitPrice: _numOrNull(pu['unit_price']),
      purchasePrice: _numOrNull(pu['purchase_price']),
      billDate: pu['bill_date']?.toString() ?? '',
      changeType: ch['change_type']?.toString().toLowerCase() ?? '',
      previous:
      before is Map && before.isNotEmpty
          ? _ComboProduct.fromJson(
        _overlay(c, before),
        before.containsKey('max_weight_limit')
            ? _numOrNull(before['max_weight_limit'])
            : maxWeight,
      )
          : null,
    );
  }
}

// ── Package detail models ──
class _PackageProduct {
  final String productId;
  final String productName;
  final String displayName;
  final String categoryName;
  final String unit;
  final double productQty;
  final String qsProductId;
  final String qsProductName;
  final String qsUnit;
  final double qsQty;
  final bool active;
  final String approvalStatus;
  final bool isPending;
  final String deliveryRule;
  final List<String> allowedWeekdays;
  final double totalQty;
  final double? fixedPerDeliveryQty;
  final double? roundingUnit;
  final double? minDeliveryQty;
  final double? maxWeightLimit;
  final String aliasName;
  final String tamilName;
  final String description;
  final String area;

  const _PackageProduct({
    this.aliasName = '',
    this.tamilName = '',
    this.description = '',
    this.area = '',
    required this.productId,
    required this.productName,
    required this.displayName,
    required this.categoryName,
    required this.unit,
    required this.productQty,
    required this.qsProductId,
    this.qsProductName = '',
    this.qsUnit = '',
    required this.qsQty,
    required this.active,
    required this.approvalStatus,
    required this.isPending,
    required this.deliveryRule,
    required this.allowedWeekdays,
    required this.totalQty,
    this.fixedPerDeliveryQty,
    this.roundingUnit,
    this.minDeliveryQty,
    this.maxWeightLimit,
  });

  factory _PackageProduct.fromJson(Map<String, dynamic> j) {
    final wd = j['allowed_weekdays'];
    return _PackageProduct(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      displayName: j['display_name']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      unit: j['unit']?.toString() ?? '',
      productQty: _num(j['product_qty']),
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      qsUnit: j['qs_unit']?.toString() ?? '',
      qsQty: _num(j['qs_qty']),
      active: j['active']?.toString() == 'true',
      approvalStatus: j['approval_status']?.toString() ?? '',
      isPending: j['is_pending'] == true,
      deliveryRule: j['delivery_rule']?.toString() ?? '',
      allowedWeekdays:
      wd is List ? wd.map((e) => e.toString()).toList() : const [],
      totalQty: _num(j['total_qty']),
      fixedPerDeliveryQty: _numOrNull(j['fixed_per_delivery_qty']),
      roundingUnit: _numOrNull(j['rounding_unit']),
      minDeliveryQty: _numOrNull(j['min_delivery_qty']),
      maxWeightLimit: _numOrNull(j['max_weight_limit']),
      aliasName: j['alias_name']?.toString() ?? '',
      tamilName: j['tamil_name']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      area: j['area']?.toString() ?? '',
    );
  }
}

class _DayDelivery {
  final String productId;
  final String productName;
  final double productQty;
  final String qsQty;
  final String qsUnit;
  final String unit;
  final String deliveryRule;
  final double? maxWeightLimit;

  const _DayDelivery({
    required this.productId,
    required this.productName,
    required this.productQty,
    required this.qsQty,
    required this.qsUnit,
    required this.unit,
    required this.deliveryRule,
    this.maxWeightLimit,
  });

  factory _DayDelivery.fromJson(Map<String, dynamic> j) {
    return _DayDelivery(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      productQty: _num(j['product_qty']),
      qsQty: j['qs_qty']?.toString() ?? '',
      qsUnit: j['qs_unit']?.toString() ?? '',
      unit: j['unit']?.toString() ?? '',
      deliveryRule: j['delivery_rule']?.toString() ?? '',
      maxWeightLimit: _numOrNull(j['max_weight_limit']),
    );
  }
}

class _PackageInfo {
  final String packageId;
  final String packageName;
  final String packageDuration;
  final String productPriceLimit;
  final String buffer;
  final String packagePrice;
  final List<String> spuProductList;
  final Map<String, List<_DayDelivery>> packageDetails;
  final String milkCategory;
  final List<_PackageProduct> packageProducts;

  const _PackageInfo({
    required this.packageId,
    required this.packageName,
    required this.packageDuration,
    required this.productPriceLimit,
    required this.buffer,
    required this.packagePrice,
    required this.spuProductList,
    required this.packageDetails,
    required this.milkCategory,
    required this.packageProducts,
  });

  static const List<String> _weekdayOrder = [
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];

  List<MapEntry<String, List<_DayDelivery>>> get orderedDays {
    final out = <MapEntry<String, List<_DayDelivery>>>[];
    for (final d in _weekdayOrder) {
      final v = packageDetails[d];
      if (v != null && v.isNotEmpty) out.add(MapEntry(d, v));
    }
    // any unexpected keys
    for (final e in packageDetails.entries) {
      if (!_weekdayOrder.contains(e.key) && e.value.isNotEmpty) out.add(e);
    }
    return out;
  }

  factory _PackageInfo.fromJson(Map<String, dynamic> j) {
    final detailsRaw = j['package_details'];
    final details = <String, List<_DayDelivery>>{};
    if (detailsRaw is Map) {
      // A day is either [ {..}, {..} ] or the nested shape
      // [ [1], ["Sunday"], [ {..} ] ] — collect every Map at any depth.
      void collect(dynamic n, List<Map> out) {
        if (n is Map) {
          out.add(n);
        } else if (n is List) {
          for (final e in n) {
            collect(e, out);
          }
        }
      }

      detailsRaw.forEach((k, v) {
        if (v is List) {
          final maps = <Map>[];
          collect(v, maps);
          details[k.toString()] =
              maps
                  .map(
                    (m) => _DayDelivery.fromJson(Map<String, dynamic>.from(m)),
              )
                  .toList();
        }
      });
    }
    final prodRaw = j['package_products'];
    final products =
    prodRaw is List
        ? prodRaw
        .whereType<Map>()
        .map(
          (m) => _PackageProduct.fromJson(Map<String, dynamic>.from(m)),
    )
        .toList()
        : <_PackageProduct>[];
    final spuRaw = j['spu_product_list'];
    return _PackageInfo(
      packageId: j['package_id']?.toString() ?? '',
      packageName: j['package_name']?.toString() ?? '',
      packageDuration: j['package_duration']?.toString() ?? '',
      productPriceLimit: j['product_price_limit']?.toString() ?? '',
      buffer: j['buffer']?.toString() ?? '',
      packagePrice: j['package_price']?.toString() ?? '',
      spuProductList:
      spuRaw is List ? spuRaw.map((e) => e.toString()).toList() : const [],
      packageDetails: details,
      milkCategory: j['milk_category']?.toString() ?? '',
      packageProducts: products,
    );
  }
}

/// `submitted_by` is null for brand-new products, so fall back to the staff
/// name stored on the proposed SPU / offer rows. The backend writes the
/// literal placeholder "Staff" on some rows — ignore that.
String _resolveSubmittedBy(
    String? name,
    List<_SpuPrice> spus,
    List<_OfferPrice> offers,
    ) {
  bool ok(String? v) =>
      v != null &&
          v.trim().isNotEmpty &&
          v.trim().toLowerCase() != 'null' &&
          v.trim().toLowerCase() != 'staff';
  if (ok(name)) return name!.trim();
  for (final o in offers) {
    if (ok(o.staffName)) return o.staffName.trim();
  }
  for (final s in spus) {
    if (ok(s.staffName)) return s.staffName.trim();
  }
  return '—';
}

class _PendingProduct {
  final String productId;
  final String productName;
  final String displayName;
  final String aliasName;
  final String tamilName;
  final String description;
  final String type; // Regular | Combo | Package | Live
  final String categoryName;
  final String unit;
  final String submittedByName;
  final String submittedAt;
  final bool currentlyActive;

  // New-product review fields
  final bool isNewProduct;
  final String changeType; // new | update
  final String typeId;
  final String categoryId;
  final double productQty;
  final String qsProductId;
  final double qsQty;
  final String approvalStatus;
  final String costBillId;
  final String costBillDate;

  final bool combosChanged;
  final bool packageChanged;
  final bool priceChanged;
  final List<_FieldChange> productFields;
  final List<_FieldChange> comboSettings;
  final List<_FieldChange> packageSettings;
  final List<_SpuPrice> previousSpu;
  final List<_SpuPrice> proposedSpu;
  final List<_OfferPrice> proposedOffers;

  final _PackageInfo? package;

  final double? purchasePrice;
  final double? recommendedPrice;
  final double marginPercent;
  final String costSource;
  final bool costComplete;
  final String costReason;
  final List<_ChildCost> children;

  // Combo (new) details
  final String area;
  final bool preorder;
  final double? productPriceLimit;
  final double? bufferPrice;
  final double? comboPrice;
  final List<_ComboProduct> comboProducts;
  final List<_ComboProduct> removedComboProducts;

  /// Raw `product` object from the API (shown on the "Product info" tab).
  final Map<String, dynamic> productRaw;

  const _PendingProduct({
    required this.productId,
    required this.productName,
    required this.displayName,
    this.aliasName = '',
    this.tamilName = '',
    this.description = '',
    required this.type,
    required this.categoryName,
    required this.unit,
    required this.submittedByName,
    required this.submittedAt,
    required this.currentlyActive,
    required this.isNewProduct,
    required this.changeType,
    required this.typeId,
    required this.categoryId,
    required this.productQty,
    required this.qsProductId,
    required this.qsQty,
    required this.approvalStatus,
    required this.costBillId,
    required this.costBillDate,
    required this.combosChanged,
    required this.packageChanged,
    required this.priceChanged,
    required this.productFields,
    required this.comboSettings,
    required this.packageSettings,
    required this.previousSpu,
    required this.proposedSpu,
    required this.proposedOffers,
    required this.package,
    required this.purchasePrice,
    required this.recommendedPrice,
    required this.marginPercent,
    required this.costSource,
    required this.costComplete,
    required this.costReason,
    required this.children,
    this.area = '',
    this.preorder = false,
    this.productPriceLimit,
    this.bufferPrice,
    this.comboPrice,
    this.comboProducts = const [],
    this.removedComboProducts = const [],
    this.productRaw = const {},
  });

  bool get isCombo => type.toLowerCase() == 'combo';
  bool get isPackage => type.toLowerCase() == 'package';
  bool get isLive => type.toLowerCase() == 'live';
  bool get isRegular => type.toLowerCase() == 'regular';

  /// Icon file names from the pending list: `product.product_image`.
  /// The API sends it as a JSON string ("[\"PID_1.png\",\"PID_1_2.png\"]"),
  /// a normal list, or null. null / empty -> no icon (nothing is requested).
  /// Key missing -> unknown (the image widget then tries png, then jpg).
  List<String>? get imageFiles {
    if (!productRaw.containsKey('product_image')) return null;
    return _parseApprovalImageNames(productRaw['product_image']);
  }

  bool get belowCost =>
      proposedSpu.any((s) => s.belowPurchaseCost) ||
          proposedOffers.any((o) => o.belowPurchaseCost);
  String get title => displayName.trim().isNotEmpty ? displayName : productName;
  int get totalChanges =>
      productFields.length +
          comboSettings.length +
          packageSettings.length +
          (priceChanged ? proposedSpu.length + proposedOffers.length : 0);

  factory _PendingProduct.fromJson(Map<String, dynamic> j) {
    final changes = j['changes'] is Map ? j['changes'] as Map : const {};
    final price = changes['price'] is Map ? changes['price'] as Map : const {};
    final prev = price['previous'] is Map ? price['previous'] as Map : const {};
    final summary =
    j['change_summary'] is Map ? j['change_summary'] as Map : const {};
    final cost =
    j['purchase_cost'] is Map ? j['purchase_cost'] as Map : const {};
    final submitted =
    j['submitted_by'] is Map ? j['submitted_by'] as Map : const {};
    final active = j['active'] is Map ? j['active'] as Map : const {};
    final prodMap = j['product'] is Map ? j['product'] as Map : const {};
    final pricesMap = j['prices'] is Map ? j['prices'] as Map : const {};
    // Pending prices come only from prices.pending_spu_prices and
    // prices.pending_offer_prices (no fallback to the old changes.price shape).
    final spuList = _SpuPrice.parseList(pricesMap['pending_spu_prices']);
    final offerList = _OfferPrice.parseList(pricesMap['pending_offer_prices']);

    final rawChildren = cost['children'];
    final children =
    rawChildren is List
        ? rawChildren
        .whereType<Map>()
        .map(
          (c) => _ChildCost(
        c['product_id']?.toString() ?? '',
        c['product_name']?.toString() ?? '',
        _num(c['qs_qty']),
        _num(c['unit_price']),
        _num(c['purchase_price']),
        c['bill_date']?.toString() ?? '',
      ),
    )
        .toList()
        : <_ChildCost>[];

    final pkgRaw = j['package'];

    // Combo index + combo products (max_weight_limit is positional).
    final ci = j['combo_index'] is Map ? j['combo_index'] as Map : const {};
    final maxList =
    ci['max_weight_limit'] is List
        ? (ci['max_weight_limit'] as List).map(_numOrNull).toList()
        : <double?>[];
    final rawCombo = j['combo_products'];
    final comboProducts = <_ComboProduct>[];
    if (rawCombo is List) {
      var i = 0;
      for (final c in rawCombo.whereType<Map>()) {
        comboProducts.add(
          _ComboProduct.fromJson(
            Map<String, dynamic>.from(c),
            i < maxList.length ? maxList[i] : null,
          ),
        );
        i++;
      }
    }

    final rawRemoved = j['combo_removed_products'];
    final removedComboProducts = <_ComboProduct>[
      if (rawRemoved is List)
        for (final c in rawRemoved.whereType<Map>())
          _ComboProduct.fromJson(Map<String, dynamic>.from(c), null),
    ];

    return _PendingProduct(
      productRaw: Map<String, dynamic>.from(prodMap),
      area: (j['area'] ?? prodMap['area'])?.toString() ?? '',
      preorder:
      (j['preorder'] ?? prodMap['preorder'])?.toString() == '1' ||
          (j['preorder'] ?? prodMap['preorder']) == true,
      productPriceLimit: _numOrNull(ci['product_price_limit']),
      bufferPrice: _numOrNull(ci['buffer_price']),
      comboPrice: _numOrNull(ci['combo_price']),
      comboProducts: comboProducts,
      removedComboProducts: removedComboProducts,
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      displayName: j['display_name']?.toString() ?? '',
      aliasName: j['alias_name']?.toString() ?? '',
      tamilName: j['tamil_name']?.toString() ?? '',
      description:
      (j['product'] is Map ? (j['product'] as Map)['description'] : null)
          ?.toString() ??
          '',
      type: j['type']?.toString() ?? 'Regular',
      categoryName:
      (j['category_name'] ?? prodMap['category_name'])?.toString() ?? '',
      unit: (j['unit'] ?? prodMap['unit'])?.toString() ?? '',
      submittedByName: _resolveSubmittedBy(
        submitted['name']?.toString(),
        spuList,
        offerList,
      ),
      submittedAt: j['submitted_at']?.toString() ?? '',
      currentlyActive: active['current']?.toString() == 'true',
      isNewProduct:
      j['is_new_product'] == true ||
          j['change_type']?.toString().toLowerCase() == 'new',
      changeType: j['change_type']?.toString() ?? '',
      typeId: j['type_id']?.toString() ?? '',
      categoryId:
      (j['category_id'] ?? prodMap['category_id'])?.toString() ?? '',
      productQty: _num(j['product_qty'] ?? prodMap['product_qty']),
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsQty: _num(j['qs_qty'] ?? prodMap['qs_qty']),
      approvalStatus: j['approval_status']?.toString() ?? '',
      costBillId: cost['bill_id']?.toString() ?? '',
      costBillDate: cost['bill_date']?.toString() ?? '',
      combosChanged: summary['combo_settings_changed'] == true,
      packageChanged: summary['package_settings_changed'] == true,
      priceChanged: summary['price_changed'] == true,
      productFields: () {
        final parsed = _FieldChange.parseList(changes['product_fields']);
        final isNew =
            j['is_new_product'] == true ||
                j['change_type']?.toString().toLowerCase() == 'new';
        final isComboUpdate =
            !isNew &&
                (comboProducts.isNotEmpty || removedComboProducts.isNotEmpty);
        if (parsed.isNotEmpty || (!isNew && !isComboUpdate)) return parsed;
        // COMBO update with an empty changed_fields: the API can still differ
        // between details.before and details.after (e.g. `active`).
        if (isComboUpdate) {
          final det = j['details'] is Map ? j['details'] as Map : const {};
          final before = det['before'];
          final after = det['after'];
          if (before is! Map || after is! Map) return parsed;
          return <_FieldChange>[
            for (final e in after.entries)
              if (before.containsKey(e.key) &&
                  !_hiddenNewField(e.key.toString()) &&
                  jsonEncode(before[e.key]) != jsonEncode(e.value))
                _FieldChange(
                  e.key.toString(),
                  before[e.key]?.toString() ?? 'Not set',
                  e.value?.toString() ?? '',
                  before[e.key],
                  e.value,
                ),
          ];
        }
        // NEW product: nothing to diff against, so list every value of the
        // product (before = empty → "—", after = current value).
        final det = j['details'] is Map ? j['details'] as Map : const {};
        final after =
        det['after'] is Map
            ? det['after'] as Map
            : (j['product'] is Map ? j['product'] as Map : const {});
        final rows = <_FieldChange>[
          for (final e in after.entries)
            if (e.value != null &&
                !(e.value is List && (e.value as List).isEmpty) &&
                !_hiddenNewField(e.key.toString()))
              _FieldChange(
                e.key.toString(),
                '',
                e.value.toString(),
                null,
                e.value,
              ),
        ];
        // Keep these five together, in this exact order; the rest stay put.
        const order = [
          'product_qty',
          'unit',
          'qs_product_name',
          'qs_qty',
          'qs_unit',
        ];
        final block = <_FieldChange>[
          for (final k in order)
            ...rows.where((r) => r.field.toLowerCase() == k),
        ];
        if (block.isEmpty) return rows;
        final rest = rows.where((r) => !block.contains(r)).toList();
        final at = rows.indexWhere((r) => block.contains(r));
        final insertAt = at.clamp(0, rest.length);
        return [...rest.take(insertAt), ...block, ...rest.skip(insertAt)];
      }(),
      comboSettings: _FieldChange.parseList(changes['combo_settings']),
      packageSettings: _FieldChange.parseList(changes['package_settings']),
      previousSpu: _SpuPrice.parseList(prev['spu']),
      proposedSpu: spuList,
      proposedOffers: offerList,
      package:
      pkgRaw is Map
          ? _PackageInfo.fromJson(Map<String, dynamic>.from(pkgRaw))
          : null,
      purchasePrice: _numOrNull(j['purchase_price'] ?? cost['purchase_price']),
      recommendedPrice: _numOrNull(
        j['recommended_sales_price'] ?? cost['recommended_sales_price'],
      ),
      marginPercent: _num(cost['margin_percent']),
      costSource: cost['source']?.toString() ?? '',
      costComplete: cost['is_complete'] != false,
      costReason: () {
        final r = cost['reason']?.toString() ?? '';
        if (r.isNotEmpty) return r;
        final miss = cost['missing_purchase_for'];
        if (miss is List && miss.isNotEmpty) {
          return 'Purchase price missing for ${miss.length} combo '
              'product${miss.length == 1 ? '' : 's'}: ${miss.join(', ')}';
        }
        return '';
      }(),
      children: children,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
// ─── Business types (same logos as AllProductScreen) ────────────────────────
class _BusinessTypeOption {
  final String value; // sent to the API as vcon.business_type
  final String label;
  final String asset;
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
    color: Color(0xFF7C3AED),
  ),
];

class ProductApprovalScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  const ProductApprovalScreen({super.key, required this.employee});

  @override
  State<ProductApprovalScreen> createState() => _ProductApprovalScreenState();
}

class _ProductApprovalScreenState extends State<ProductApprovalScreen> {
  final ApiService _apiService = ApiService();

  // Theme — identical palette to ProjectionScreen
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);

  static const int _perPage = 10;

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _debounce;

  List<_PendingProduct> _items = [];
  Map<String, int> _typeCounts = {};
  int _totalRecords = 0;

  // Summary cards (API: content.summary) — total / new / update per type.
  static const List<String> _cardKeys = [
    'regular',
    'combo',
    'package',
    'live',
    'nativer',
    'other',
  ];
  bool _summaryLoaded = false;
  int _sumTotal = 0;
  int _sumNew = 0;
  int _sumUpdate = 0;
  // key → [total, new, update]
  final Map<String, List<int>> _byType = {
    for (final k in const [
      'regular',
      'combo',
      'package',
      'live',
      'nativer',
      'other',
    ])
      k: [0, 0, 0],
  };

  /// Maps a product's own type to a summary card key. Anything that is not one
  /// of the five named types (e.g. "Sample") belongs to the "other" card.
  String _cardKeyOf(String type) {
    final t = type.toLowerCase();
    return _cardKeys.contains(t) && t != 'other' ? t : 'other';
  }

  void _applySummary(dynamic raw) {
    if (raw is! Map) return;
    int n(dynamic v) => int.tryParse('$v') ?? 0;
    _sumTotal = n(raw['total']);
    _sumNew = n(raw['new']);
    _sumUpdate = n(raw['update']);
    final bt = raw['by_type'];
    for (final k in _cardKeys) {
      final m = bt is Map && bt[k] is Map ? bt[k] as Map : const {};
      _byType[k] = [n(m['total']), n(m['new']), n(m['update'])];
    }
    _summaryLoaded = true;
  }

  void _decrementSummary(_PendingProduct p) {
    final v = _byType[_cardKeyOf(p.type)]!;
    if (v[0] > 0) v[0]--;
    final isNew = p.changeType == 'new' || p.isNewProduct;
    if (isNew) {
      if (v[1] > 0) v[1]--;
      if (_sumNew > 0) _sumNew--;
    } else {
      if (v[2] > 0) v[2]--;
      if (_sumUpdate > 0) _sumUpdate--;
    }
    if (_sumTotal > 0) _sumTotal--;
  }

  String _search = '';
  String _typeFilter = 'all';
  String _businessType = 'hyviun'; // hyviun | velon (default Hyviun)

  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  String _error = '';
  int _token = 0;

  final Set<String> _processing = {};

  List<_PendingProduct> get _visible =>
      _typeFilter == 'all'
          ? _items
          : _items.where((p) => _cardKeyOf(p.type) == _typeFilter).toList();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // ==================== API: LIST ====================
  Future<void> _load({bool loadMore = false, bool showShimmer = true}) async {
    if (!mounted) return;
    if (loadMore && (_loading || _loadingMore || !_hasMore)) return;

    final int token = loadMore ? _token : ++_token;
    final int pageToLoad = loadMore ? _page + 1 : 1;

    setState(() {
      if (loadMore) {
        _loadingMore = true;
        _loadMoreFailed = false;
      } else {
        if (showShimmer) _loading = true;
        _loadingMore = false;
        _loadMoreFailed = false;
        _error = '';
      }
    });

    try {
      final response = await _apiService.callApi(
        requestTag: 'get_pending_approval_list',
        vcon: {
          'search': _search,
          'page': pageToLoad,
          'per_page': _perPage,
          'business_type': _businessType,
          if (_typeFilter != 'all') 'type': _serverType(_typeFilter),
        },
        requireAuth: true,
      );
      if (!mounted || token != _token) return;

      final content =
      response['content'] is Map
          ? Map<String, dynamic>.from(response['content'] as Map)
          : <String, dynamic>{};

      if (content['error'] == true) {
        setState(() {
          if (loadMore) {
            _loadingMore = false;
            _loadMoreFailed = true;
          } else {
            _error = content['message']?.toString() ?? 'Failed to load list';
            _loading = false;
          }
        });
        return;
      }

      final raw = content['pending_products'];
      final pageItems =
      raw is List
          ? raw
          .whereType<Map>()
          .map(
            (m) =>
            _PendingProduct.fromJson(Map<String, dynamic>.from(m)),
      )
          .toList()
          : <_PendingProduct>[];

      final pg =
      content['pagination'] is Map
          ? content['pagination'] as Map
          : const {};
      final rawTypes = content['pending_by_type'];

      setState(() {
        if (loadMore) {
          final seen = _items.map((e) => e.productId).toSet();
          _items = [
            ..._items,
            ...pageItems.where((p) => seen.add(p.productId)),
          ];
          _loadingMore = false;
        } else {
          _items = pageItems;
          _loading = false;
        }
        _applySummary(content['summary']);
        if (rawTypes is Map) {
          _typeCounts = rawTypes.map(
                (k, v) => MapEntry(k.toString(), int.tryParse('$v') ?? 0),
          );
        }
        _totalRecords =
            int.tryParse(pg['total_records']?.toString() ?? '') ??
                _items.length;
        _page = pageToLoad;
        _hasMore = pg['has_next'] == true;
        if (_typeFilter != 'all' && (_byType[_typeFilter]?[0] ?? 0) == 0) {
          _typeFilter = 'all';
        }
      });

      WidgetsBinding.instance.addPostFrameCallback((_) => _loadMoreIfShort());
    } catch (e) {
      if (!mounted || token != _token) return;
      setState(() {
        if (loadMore) {
          _loadingMore = false;
          _loadMoreFailed = true;
        } else {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        }
      });
    }
  }

  /// Re-fetches every page already on screen and swaps the list in one go:
  /// no shimmer, so scroll position, loaded pages, search and filter stay.
  Future<void> _refreshInPlace() async {
    if (!mounted) return;
    final int token = ++_token; // drops any older request still in flight
    final int pages = _page < 1 ? 1 : _page;

    // Blocks "load more" until the refresh is done.
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });

    try {
      final fresh = <_PendingProduct>[];
      final seen = <String>{};
      var lastPage = 0;
      var hasMore = true;
      var total = _totalRecords;
      dynamic summary;
      dynamic rawTypes;

      while (lastPage < pages && hasMore) {
        final response = await _apiService.callApi(
          requestTag: 'get_pending_approval_list',
          vcon: {
            'search': _search,
            'page': lastPage + 1,
            'per_page': _perPage,
            'business_type': _businessType,
            if (_typeFilter != 'all') 'type': _serverType(_typeFilter),
          },
          requireAuth: true,
        );
        if (!mounted || token != _token) return;

        final content =
        response['content'] is Map
            ? Map<String, dynamic>.from(response['content'] as Map)
            : <String, dynamic>{};
        if (content['error'] == true) return; // keep the current list

        final raw = content['pending_products'];
        if (raw is List) {
          fresh.addAll(
            raw
                .whereType<Map>()
                .map(
                  (m) => _PendingProduct.fromJson(Map<String, dynamic>.from(m)),
            )
                .where((p) => seen.add(p.productId)),
          );
        }

        final pg =
        content['pagination'] is Map
            ? content['pagination'] as Map
            : const {};
        hasMore = pg['has_next'] == true;
        total =
            int.tryParse(pg['total_records']?.toString() ?? '') ?? fresh.length;
        summary = content['summary'];
        rawTypes = content['pending_by_type'];
        lastPage++;
      }

      setState(() {
        _items = fresh;
        _page = lastPage;
        _hasMore = hasMore;
        _totalRecords = total;
        _applySummary(summary);
        if (rawTypes is Map) {
          _typeCounts = rawTypes.map(
                (k, v) => MapEntry(k.toString(), int.tryParse('$v') ?? 0),
          );
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadMoreIfShort());
    } catch (_) {
      // The approved item is already removed locally, so keep what is shown.
    } finally {
      if (mounted && token == _token) setState(() => _loadingMore = false);
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    if (p.pixels < p.maxScrollExtent - 300) return;
    if (_hasMore && !_loading && !_loadingMore && !_loadMoreFailed) {
      _load(loadMore: true);
    }
  }

  void _loadMoreIfShort() {
    if (!mounted || !_scroll.hasClients) return;
    if (!_hasMore || _loading || _loadingMore || _loadMoreFailed) return;
    if (_scroll.position.maxScrollExtent <= 0) _load(loadMore: true);
  }

  // ==================== API: APPROVE / REJECT ====================
  /// Returns true when the server accepted the decision.
  Future<bool> _submit(_PendingProduct p, _ApprovalDecision decision) async {
    final action = decision.action;
    final reason = decision.reason;
    if (_processing.contains(p.productId)) return false;
    setState(() => _processing.add(p.productId));
    var ok = false;

    try {
      Map<String, dynamic> priceJson(String idKey, _PriceDecision d) => {
        idKey: d.id,
        'action': d.action,
        if (d.action == 'reject') 'rejection_reason': d.reason ?? '',
      };

      final vcon = <String, dynamic>{
        'product_id': p.productId,
        'product_details': {
          'action': action,
          if (action == 'reject') 'rejection_reason': reason ?? '',
        },
        if (decision.spus.isNotEmpty)
          'spu_prices': [for (final d in decision.spus) priceJson('spu_id', d)],
        if (decision.offers.isNotEmpty)
          'offer_prices': [
            for (final d in decision.offers) priceJson('offer_id', d),
          ],
      };

      final response = await _apiService.callApi(
        requestTag: 'update_product_approval',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted) return false;

      final content =
      response['content'] is Map
          ? Map<String, dynamic>.from(response['content'] as Map)
          : <String, dynamic>{};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Action failed',
          _danger,
          seconds: 3,
        );
      } else {
        ok = true;
        HapticFeedback.mediumImpact();
        final filterBefore = _typeFilter;
        setState(() {
          _items.removeWhere((e) => e.productId == p.productId);
          final left = (_typeCounts[p.type] ?? 1) - 1;
          if (left <= 0) {
            _typeCounts.remove(p.type);
          } else {
            _typeCounts[p.type] = left;
          }
          _decrementSummary(p);
          if ((_byType[_typeFilter]?[0] ?? 1) == 0) _typeFilter = 'all';
          if (_totalRecords > 0) _totalRecords--;
        });
        _showSnack(
          content['message']?.toString() ??
              (action == 'approve' ? 'Product approved' : 'Product rejected'),
          action == 'approve' ? _success : _danger,
        );
        // Success → sync with the server without losing the person's place.
        if (_typeFilter == filterBefore) {
          _refreshInPlace();
        } else {
          // The filtered type is now empty, so the full list is shown.
          if (_scroll.hasClients) _scroll.jumpTo(0);
          _load(showShimmer: false);
        }
      }
    } catch (e) {
      if (mounted) {
        _showSnack(
          e.toString().replaceFirst('Exception: ', ''),
          _danger,
          seconds: 3,
        );
      }
    } finally {
      if (mounted) setState(() => _processing.remove(p.productId));
    }
    return ok;
  }

  /// Card tap → full detail screen (edited details + Reject / Approve at the bottom).
  Future<void> _openDetails(_PendingProduct p) async {
    HapticFeedback.selectionClick();
    // The detail screen calls the API itself (with a loading overlay) and only
    // closes on success, so the person lands back on the refreshed listing.
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder:
            (_) =>
            _ProductDetailSheet(product: p, onSubmit: (d) => _submit(p, d)),
      ),
    );
  }

  void _showSnack(String msg, Color color, {int seconds = 2}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(fontWeight: FontWeight.w600, color: _white),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          duration: Duration(seconds: seconds),
        ),
      );
  }

  // ==================== BUILD ====================
  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildSearchBar(),
            if (!_loading && _error.isEmpty && _summaryLoaded)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
                child: _buildTypeTiles(),
              ),
            Expanded(
              child:
              _loading
                  ? _buildShimmer()
                  : _error.isNotEmpty
                  ? _buildError()
                  : visible.isEmpty
                  ? _buildEmpty()
                  : _buildList(visible),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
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
                colors: [_accent, _accentDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.fact_check_rounded,
              color: _white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Listing Approval',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          Expanded(child: _buildSearchField()),
          const SizedBox(width: 8),
          SizedBox(width: 84, child: _buildBusinessToggle()),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, size: 19, color: _inkLight),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                hintText: 'Search by product name or ID...',
                border: InputBorder.none,
                isDense: true,
              ),
              style: const TextStyle(fontSize: 13, color: _ink),
              onChanged: (v) {
                setState(() => _search = v);
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), () {
                  if (mounted) _load(showShimmer: false);
                });
              },
            ),
          ),
          if (_search.isNotEmpty)
            GestureDetector(
              onTap: () {
                _debounce?.cancel();
                setState(() {
                  _searchController.clear();
                  _search = '';
                });
                _load(showShimmer: false);
              },
              child: const Icon(
                Icons.close_rounded,
                size: 18,
                color: _inkLight,
              ),
            ),
        ],
      ),
    );
  }

  // Type tiles — same rectangular counter style as the Projection status row.
  Color _typeColor(String t) {
    switch (t.toLowerCase()) {
      case 'combo':
        return _accentDeep;
      case 'regular':
        return const Color(0xFF14B8A6);
      case 'package':
        return const Color(0xFFF59E0B);
      case 'live':
        return const Color(0xFF8B5CF6);
      default:
        return const Color(0xFF64748B);
    }
  }

  IconData _typeIcon(String t) {
    switch (t.toLowerCase()) {
      case 'combo':
        return Icons.inventory_2_rounded;
      case 'regular':
        return Icons.shopping_bag_rounded;
      case 'package':
        return Icons.card_giftcard_rounded;
      case 'live':
        return Icons.sensors_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SUMMARY CARDS — compact, 3 per row × 2 rows. Data: content.summary.
  // Tap a card to filter the list by that type; tap again (or the header) to
  // show everything.
  // ─────────────────────────────────────────────────────────────────────────
  static const Color _newFg = Color(0xFF9A3412);
  static const Color _newBg = Color(0xFFFFEDD5);
  static const Color _updFg = Color(0xFF115E59);
  static const Color _updBg = Color(0xFFCCFBF1);

  Color _cardColor(String k) {
    switch (k) {
      case 'regular':
        return const Color(0xFF2563EB);
      case 'combo':
        return const Color(0xFF10B981);
      case 'package':
        return const Color(0xFFF59E0B);
      case 'live':
        return const Color(0xFF8B5CF6);
      case 'nativer':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF64748B);
    }
  }

  IconData _cardIcon(String k) {
    switch (k) {
      case 'regular':
        return Icons.shopping_bag_rounded;
      case 'combo':
        return Icons.inventory_2_rounded;
      case 'package':
        return Icons.card_giftcard_rounded;
      case 'live':
        return Icons.sensors_rounded;
      case 'nativer':
        return Icons.eco_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  String _cardLabel(String k) => k[0].toUpperCase() + k.substring(1);

  /// Value sent as vcon.type for a card. "Other" holds the Sample products.
  String _serverType(String key) => key == 'other' ? 'Sample' : _cardLabel(key);

  void _setTypeFilter(String key) {
    setState(() => _typeFilter = key);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _load(showShimmer: false); // server-side filter (vcon.type)
  }

  // ── Hyviun / Velon logo toggle (same look as AllProductScreen) ──────────
  void _toggleBusiness(String v) {
    if (_businessType == v) return;
    setState(() {
      _businessType = v;
      _typeFilter = 'all';
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _load();
  }

  Widget _buildBusinessToggle() {
    return Container(
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          for (final o in _kBusinessTypes)
            Expanded(
              child: GestureDetector(
                onTap: () => _toggleBusiness(o.value),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color:
                    _businessType == o.value
                        ? Colors.white
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color:
                      _businessType == o.value
                          ? o.color.withOpacity(0.55)
                          : Colors.transparent,
                      width: 1.2,
                    ),
                    boxShadow:
                    _businessType == o.value
                        ? [
                      BoxShadow(
                        color: o.color.withOpacity(0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                        : null,
                  ),
                  child: Opacity(
                    opacity: _businessType == o.value ? 1.0 : 0.55,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: o.color.withOpacity(0.35)),
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          o.asset,
                          fit: BoxFit.cover,
                          errorBuilder:
                              (_, __, ___) => Icon(
                            Icons.storefront_outlined,
                            size: 14,
                            color: o.color,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTypeTiles() {
    // All 6 colour cards in ONE row. Tap a card to filter; tap again to clear.
    return Row(
      children: [
        for (int i = 0; i < _cardKeys.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(child: _summaryCard(_cardKeys[i])),
        ],
      ],
    );
  }

  Widget _summaryCard(String key) {
    final v = _byType[key]!;
    final total = v[0], nw = v[1], up = v[2];
    final zero = total == 0;
    final color = _cardColor(key);
    final active = _typeFilter == key;
    final bg = zero ? const Color(0xFFE5E7EB) : color;
    final fg = zero ? const Color(0xFF6B7280) : _white;
    return GestureDetector(
      onTap:
      zero
          ? null
          : () {
        HapticFeedback.selectionClick();
        _setTypeFilter(active ? 'all' : key);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? _ink : Colors.transparent,
            width: 2,
          ),
          boxShadow:
          zero
              ? null
              : [
            BoxShadow(
              color: color.withOpacity(active ? 0.40 : 0.22),
              blurRadius: active ? 8 : 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _cardLabel(key),
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '$total',
                style: TextStyle(
                  fontSize: 22,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _miniStat(Icons.add_rounded, nw, fg),
                  const SizedBox(width: 5),
                  _miniStat(Icons.edit_rounded, up, fg),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniStat(IconData icon, int n, Color c) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11, color: c),
        const SizedBox(width: 1),
        Text(
          '$n',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: c,
          ),
        ),
      ],
    );
  }

  Widget _buildList(List<_PendingProduct> items) {
    final showFooter = _hasMore || _loadingMore || _loadMoreFailed;
    return RefreshIndicator(
      color: _accent,
      onRefresh: () => _load(showShimmer: false),
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: items.length + (showFooter ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          if (i >= items.length) return _buildFooter();
          final p = items[i];
          return _ApprovalCard(
            key: ValueKey(p.productId),
            product: p,
            processing: _processing.contains(p.productId),
            businessType: _businessType,
            onTap: () => _openDetails(p),
          );
        },
      ),
    );
  }

  Widget _buildFooter() {
    if (_loadMoreFailed) {
      return Center(
        child: TextButton.icon(
          onPressed: () => _load(loadMore: true),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Could not load more. Tap to retry'),
        ),
      );
    }
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      ),
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: 4,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: _danger),
            const SizedBox(height: 16),
            Text(
              _error,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _inkLight),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _load,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('Retry', style: TextStyle(color: _white)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    final searching = _search.isNotEmpty;
    return RefreshIndicator(
      color: _accent,
      onRefresh: () => _load(showShimmer: false),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.15),
          Icon(
            searching ? Icons.search_off_rounded : Icons.verified_rounded,
            size: 56,
            color: searching ? _inkLight : _success,
          ),
          const SizedBox(height: 14),
          Text(
            searching ? 'No matching products' : 'All caught up!',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            searching
                ? 'Try a different name or product ID'
                : 'There are no products waiting for approval',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _inkLight),
          ),
        ],
      ),
    );
  }
}

/// Text that renders every "₹" as a smaller, grey symbol followed by a space,
/// e.g. "₹1,299" → small grey ₹ + " 1,299" (number keeps the given style).
class _RupeeText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  const _RupeeText(
      this.text, {
        this.style,
        this.maxLines,
        this.overflow,
        this.textAlign,
      });

  static const Color _symbolGrey = Color(0xFF9AA1AC);

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    if (!text.contains('₹')) {
      return Text(
        text,
        style: base,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
      );
    }
    final symbolSize = (base.fontSize ?? 14) * 0.72;
    final parts = text.split('₹');
    final spans = <InlineSpan>[TextSpan(text: parts.first)];
    for (int i = 1; i < parts.length; i++) {
      spans.add(
        TextSpan(
          text: '₹',
          style: TextStyle(
            fontSize: symbolSize,
            color: _symbolGrey,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      spans.add(TextSpan(text: ' ${parts[i]}'));
    }
    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT IMAGE (private to this screen)
// Uses the file names the pending list already returns (product.product_image)
// so only icons that really exist are requested.
// ─────────────────────────────────────────────────────────────────────────────

/// "PID_01582.png" / "products/PID_01582.png?x=1" -> "PID_01582.png"
String _approvalBaseName(String f) {
  var s = f.trim();
  final q = s.indexOf('?');
  if (q >= 0) s = s.substring(0, q);
  final slash = s.lastIndexOf('/');
  return slash >= 0 ? s.substring(slash + 1) : s;
}

String _approvalStem(String f) {
  final b = _approvalBaseName(f);
  final d = b.lastIndexOf('.');
  return d <= 0 ? b : b.substring(0, d);
}

String _approvalExt(String f) {
  final b = _approvalBaseName(f);
  final d = b.lastIndexOf('.');
  return d <= 0 || d == b.length - 1 ? 'png' : b.substring(d + 1).toLowerCase();
}

/// Accepts a JSON string, a list (of names or maps) or null.
/// Always returns a list (empty = no icons).
List<String> _parseApprovalImageNames(dynamic raw) {
  dynamic v = raw;
  if (v is String) {
    final s = v.trim();
    if (s.isEmpty || s.toLowerCase() == 'null') return const [];
    if (s.startsWith('[')) {
      try {
        v = jsonDecode(s);
      } catch (_) {
        return const [];
      }
    } else {
      v = s.split(',');
    }
  }
  if (v is! List) return const [];
  return v
      .map((e) {
    if (e is Map) {
      return (e['filename'] ??
          e['file_name'] ??
          e['url'] ??
          e['path'] ??
          e['name'] ??
          '')
          .toString();
    }
    return e?.toString() ?? '';
  })
      .map(_approvalBaseName)
      .where((e) => e.isNotEmpty && e.toLowerCase() != 'null')
      .toList();
}

/// "PID_01582" (slot 1) / "PID_01582_2" (slot 2) ...
String _approvalSlotId(String productId, int slot) =>
    slot <= 1 ? productId : '${productId}_$slot';

/// The saved file for a slot id, or null. Prefers .png.
String? _approvalFileFor(List<String> files, String slotId) {
  final want = slotId.toLowerCase();
  String? found;
  for (final f in files) {
    if (_approvalStem(f).toLowerCase() != want) continue;
    if (_approvalExt(f) == 'png') return f;
    found ??= f;
  }
  return found;
}

/// Shows one product icon.
///  * [files] known  -> one request for the saved file, none if it isn't saved
///  * [files] null   -> unknown: try png, then jpg (old behaviour)
class _ApprovalImage extends StatefulWidget {
  final String slotId;
  final List<String>? files;
  final double width;
  final double height;
  final BoxFit fit;
  const _ApprovalImage({
    super.key,
    required this.slotId,
    required this.files,
    required this.width,
    required this.height,
    this.fit = BoxFit.cover,
  });

  @override
  State<_ApprovalImage> createState() => _ApprovalImageState();
}

class _ApprovalImageState extends State<_ApprovalImage> {
  int _stage = 0; // only used when the file list is unknown

  @override
  void didUpdateWidget(covariant _ApprovalImage old) {
    super.didUpdateWidget(old);
    if (old.slotId != widget.slotId) _stage = 0;
  }

  Widget _placeholder() {
    final side =
    widget.width.isFinite && widget.height.isFinite
        ? (widget.width < widget.height ? widget.width : widget.height)
        : 44.0;
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: Center(child: _DefaultProductIcon(size: side)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final files = widget.files;
    String stem = widget.slotId;
    String ext;
    if (files != null) {
      final file = _approvalFileFor(files, widget.slotId);
      if (file == null) return _placeholder(); // not saved -> no request
      stem = _approvalStem(file);
      ext = _approvalExt(file);
    } else {
      if (_stage >= 2) return _placeholder();
      ext = _stage == 0 ? 'png' : 'jpg';
    }
    final url = ApiService.productIconProxyUrl(stem, extension: ext);
    return Image.network(
      url,
      key: ValueKey(url),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (context, error, stack) {
        if (files == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _stage++);
          });
        }
        return _placeholder();
      },
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: const Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      },
    );
  }
}

/// Static placeholder (same look as ProductIcon's fallback) — never hits the
/// network. Used for combo child products.
class _DefaultProductIcon extends StatelessWidget {
  final double size;
  const _DefaultProductIcon({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F2F7),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'default.png',
        fit: BoxFit.contain,
        errorBuilder:
            (_, __, ___) => Icon(
          Icons.inventory_2_rounded,
          size: size * 0.6,
          color: const Color(0xFF9AA1AC),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED SMALL WIDGETS
// ─────────────────────────────────────────────────────────────────────────────
Widget _pillWidget(String text, Color color, {IconData? icon}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    ),
  );
}

/// Green "NEW" badge — shown on the list card and in the detail popup for
/// products that are being submitted for the first time.
Widget _newBadge() {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF10B981), Color(0xFF059669)],
      ),
      borderRadius: BorderRadius.circular(8),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.auto_awesome_rounded, size: 11, color: Colors.white),
        SizedBox(width: 4),
        Text(
          'NEW',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            letterSpacing: 0.6,
          ),
        ),
      ],
    ),
  );
}

/// What the detail sheet hands back to the screen.
class _ApprovalDecision {
  final String action; // product_details: 'approve' | 'reject'
  final String? reason;
  final List<_PriceDecision> spus; // one per pending SPU price
  final List<_PriceDecision> offers; // one per pending offer price
  const _ApprovalDecision(
      this.action, [
        this.reason,
        this.spus = const [],
        this.offers = const [],
      ]);
}

/// Small centred confirmation popup shown before a product is verified.
Future<bool> _confirmApproveDialog(BuildContext context) async {
  HapticFeedback.selectionClick();
  final ok = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.45),
    builder:
        (ctx) => Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 44),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withOpacity(0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.verified_rounded,
                size: 30,
                color: Color(0xFF10B981),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Verify this product?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF111318),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'The product will be approved and listed in the app.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: Color(0xFF6B7280),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF6B7280),
                        side: const BorderSide(color: Color(0xFFE4E8F0)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      child: const Text('Yes, verify'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return ok == true;
}

/// Decision for ONE price entry (SPU or offer).
class _PriceDecision {
  final String id; // spu_id / offer_id
  final String action; // 'approve' | 'reject'
  final String? reason; // required when rejecting
  const _PriceDecision(this.id, this.action, [this.reason]);
}

/// Live approve / reject choice + rejection reason for every price entry.
class _PriceDecisions extends ChangeNotifier {
  final Map<String, String> _action = {};
  final Map<String, TextEditingController> _reason = {};

  /// null → the reviewer has not chosen ✓ or ✗ yet.
  String? stateOf(String key) => _action[key];

  /// Combo / Package never show per-price buttons, so they stay 'approve'.
  String actionOf(String key) => _action[key] ?? 'approve';

  void approve(String key) {
    _reason[key]?.clear();
    _action[key] = 'approve';
    notifyListeners();
  }

  /// Tapping a selected badge again un-selects it.
  void clear(String key) {
    _reason[key]?.clear();
    _action.remove(key);
    notifyListeners();
  }

  void reject(String key, String reason) {
    controllerOf(key).text = reason;
    _action[key] = 'reject';
    notifyListeners();
  }

  TextEditingController controllerOf(String key) =>
      _reason.putIfAbsent(key, () => TextEditingController());

  String reasonOf(String key) => controllerOf(key).text.trim();

  @override
  void dispose() {
    for (final c in _reason.values) {
      c.dispose();
    }
    super.dispose();
  }
}

/// Small popup that previews a product's icon at a larger size.
void _showIconPreview(BuildContext context, _PendingProduct p) {
  HapticFeedback.selectionClick();
  showDialog(
    context: context,
    barrierColor: Colors.black.withOpacity(0.55),
    builder: (_) => _IconPreviewDialog(product: p),
  );
}

class _IconPreviewDialog extends StatefulWidget {
  final _PendingProduct product;
  const _IconPreviewDialog({required this.product});

  @override
  State<_IconPreviewDialog> createState() => _IconPreviewDialogState();
}

class _IconPreviewDialogState extends State<_IconPreviewDialog> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _blue = Color(0xFF3B6FFF);

  int _slot = 1;

  /// Slots (1..4) that have a saved icon in `product_image`.
  /// List unknown -> only slot 1 is tried.
  late final List<int> _slots = () {
    final files = widget.product.imageFiles;
    if (files == null) return const <int>[1];
    final found = <int>[
      for (int i = 1; i <= 4; i++)
        if (_approvalFileFor(
          files,
          _approvalSlotId(widget.product.productId, i),
        ) !=
            null)
          i,
    ];
    return found.isEmpty ? const <int>[1] : found;
  }();

  @override
  void initState() {
    super.initState();
    _slot = _slots.first;
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final files = product.imageFiles;
    final slotId = _approvalSlotId(product.productId, _slot);
    final side = (MediaQuery.of(context).size.width - 120).clamp(180.0, 280.0);
    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    product.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _inkLight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: side,
              height: side,
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _border),
              ),
              clipBehavior: Clip.antiAlias,
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: _ApprovalImage(
                  key: ValueKey(slotId),
                  slotId: slotId,
                  files: files,
                  width: side,
                  height: side,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            // More than one saved icon -> thumbnails to switch (view only).
            if (_slots.length > 1) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final s in _slots)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: GestureDetector(
                        onTap: () => setState(() => _slot = s),
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: s == _slot ? _blue : _border,
                              width: s == _slot ? 2 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _ApprovalImage(
                            slotId: _approvalSlotId(product.productId, s),
                            files: files,
                            width: 52,
                            height: 52,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LIST CARD — compact summary only. Tap → opens the detail sheet where the
// edited details and the Reject / Approve buttons live.
// ─────────────────────────────────────────────────────────────────────────────
class _ApprovalCard extends StatelessWidget {
  final _PendingProduct product;
  final bool processing;
  final String businessType; // hyviun | velon
  final VoidCallback onTap;

  const _ApprovalCard({
    super.key,
    required this.product,
    required this.processing,
    required this.businessType,
    required this.onTap,
  });

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFF9AA1AC);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _success = Color(0xFF10B981);
  static const Color _package = Color(0xFFF59E0B);
  static const Color _live = Color(0xFF8B5CF6);

  _PendingProduct get p => product;

  Color get _typeColor {
    if (p.isCombo) return _accentDeep;
    if (p.isPackage) return _package;
    if (p.isLive) return _live;
    return const Color(0xFF14B8A6);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: processing ? 0.55 : 1,
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color:
            p.belowCost
                ? _danger.withOpacity(0.35)
                : p.isNewProduct
                ? _success.withOpacity(0.45)
                : _border.withOpacity(0.6),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: processing ? null : onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(context),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Divider(height: 1, color: _border),
                ),
                _footer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _showIconPreview(context, p),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: _ApprovalImage(
                slotId: p.productId,
                files: p.imageFiles,
                width: 40,
                height: 40,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                if (p.categoryName.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    p.categoryName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: _inkLight,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.person_outline_rounded,
                      size: 12,
                      color: _inkLighter,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${p.submittedByName} · ${_prettyDateTime(p.submittedAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: _inkLighter,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _pillWidget(p.type, _typeColor),
              if (p.isNewProduct) ...[const SizedBox(height: 6), _newBadge()],
            ],
          ),
        ],
      ),
    );
  }

  /// Velon → amber badge, Hyviun → blue badge.
  Widget _businessBadge() {
    final isVelon = businessType.toLowerCase() == 'velon';
    return _pillWidget(
      isVelon ? 'Velon' : 'Hyviun',
      isVelon ? _warning : _accent,
      icon: Icons.storefront_rounded,
    );
  }

  Widget _footer() {
    final chips = <Widget>[
      if (p.priceChanged)
        _pillWidget('Price change', _accent, icon: Icons.sell_rounded),
      if (p.combosChanged)
        _pillWidget('Combo settings', _accentDeep, icon: Icons.tune_rounded),
      if (p.packageChanged)
        _pillWidget('Package settings', _package, icon: Icons.tune_rounded),
      if (p.productFields.isNotEmpty)
        _pillWidget(
          '${p.productFields.length} field${p.productFields.length > 1 ? 's' : ''} edited',
          _warning,
          icon: Icons.edit_note_rounded,
        ),
      if (p.belowCost)
        _pillWidget('Below cost', _danger, icon: Icons.warning_amber_rounded),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      child: Row(
        children: [
          Expanded(
            child:
            chips.isEmpty
                ? Align(
              alignment: Alignment.centerLeft,
              child: _businessBadge(),
            )
                : Wrap(spacing: 6, runSpacing: 6, children: chips),
          ),
          const SizedBox(width: 8),
          if (processing)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            )
          else
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Review',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _accent,
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: _accent),
              ],
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DETAIL SHEET — opens when a card is tapped. Shows everything that was
// edited, with Reject / Approve pinned at the bottom.
//
//   • New product  → full details for its type
//       · Package  → package header + package products + package details
//       · Combo    → combo children
//       · Live     → offer block
//       · Regular  → SPU block
//   • Update (not new) → only the changed sections / price blocks
// ─────────────────────────────────────────────────────────────────────────────
class _ProductDetailSheet extends StatefulWidget {
  final _PendingProduct product;
  final Future<bool> Function(_ApprovalDecision decision) onSubmit;
  const _ProductDetailSheet({required this.product, required this.onSubmit});

  @override
  State<_ProductDetailSheet> createState() => _ProductDetailSheetState();
}

class _ProductDetailSheetState extends State<_ProductDetailSheet> {
  final _PriceDecisions _decisions = _PriceDecisions();

  @override
  void dispose() {
    _decisions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ProductDetailView(
    product: widget.product,
    decisions: _decisions,
    onSubmit: widget.onSubmit,
  );
}

/// Thin dashed divider used inside the price cards.
/// Wraps a card with press-in feedback: shrinks slightly while the finger is
/// down and springs back on release. [builder] receives the pressed state so
/// the card can tint its border while pressed.
class _PressScale extends StatefulWidget {
  final VoidCallback onTap;
  final Widget Function(bool pressed) builder;
  const _PressScale({required this.onTap, required this.builder});

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.builder(_down),
      ),
    );
  }
}

/// Dashed rounded-rectangle outline (used on price cards that still need a
/// selection). Painted over the card content so the dashes are always visible.
class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;
  final double strokeWidth;
  const _DashedBorderPainter({
    required this.color,
    required this.radius,
    this.strokeWidth = 1.8,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (color.opacity == 0) return;
    final paint =
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    ).deflate(strokeWidth / 2);
    const dash = 7.0, gap = 5.0;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) =>
      old.color != color ||
          old.radius != radius ||
          old.strokeWidth != strokeWidth;
}

class _DashedLine extends StatelessWidget {
  final Color color;
  const _DashedLine({this.color = const Color(0xFFE4E8F0)});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 1,
      child: CustomPaint(painter: _DashedLinePainter(color)),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  final Color color;
  _DashedLinePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
    Paint()
      ..color = color
      ..strokeWidth = 1.2;
    const dash = 4.0, gap = 3.0;
    for (double d = 0; d < size.width; d += dash + gap) {
      final end = (d + dash).clamp(0.0, size.width);
      canvas.drawLine(Offset(d, 0.5), Offset(end, 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter old) => old.color != color;
}

class _ProductDetailView extends StatelessWidget {
  final _PendingProduct product;
  final _PriceDecisions decisions;
  final Future<bool> Function(_ApprovalDecision decision) onSubmit;
  const _ProductDetailView({
    required this.product,
    required this.decisions,
    required this.onSubmit,
  });

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFF9AA1AC);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _package = Color(0xFFF59E0B);
  static const Color _live = Color(0xFF8B5CF6);

  _PendingProduct get p => product;

  /// Regular / Live / other products: each price gets its own ✓ / ✗ and the
  /// bottom bar is a single "Verified" button. Combo & Package keep the
  /// whole-product Approve / Reject bar.
  bool get _perPriceDecisions => !(p.isCombo || p.isPackage);

  bool get _showPriceHeader =>
      _perPriceDecisions ||
          (p.proposedOffers.length + p.proposedSpu.length) > 1;

  /// NEW Package products (pending approval).
  bool get _isNewPackage => p.isPackage && p.isNewProduct;

  /// Regular, Live, Combo and NEW Package products: hide internal ID fields in the popup.
  bool get _hideIds => p.isRegular || p.isLive || p.isCombo || p.isPackage;

  Color get _typeColor {
    if (p.isCombo) return _accentDeep;
    if (p.isPackage) return _package;
    if (p.isLive) return _live;
    return const Color(0xFF14B8A6);
  }

  // ── Actions ──
  void _toast(BuildContext context, String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(fontWeight: FontWeight.w600, color: _white),
          ),
          backgroundColor: _danger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  Future<void> _approve(BuildContext context) async {
    HapticFeedback.lightImpact();

    // Regular / Live: every price needs a ✓ or ✗ first.
    if (_perPriceDecisions) {
      final undecided =
          p.proposedOffers.any((o) => decisions.stateOf(o.offerId) == null) ||
              p.proposedSpu.any((sp) => decisions.stateOf(sp.spuId) == null);
      if (undecided) {
        _toast(context, 'Tap every price card to select it');
        return;
      }
    }

    // Small centred confirmation before anything is sent.
    if (!await _confirmApproveDialog(context)) return;
    if (!context.mounted) return;

    // Every price entry carries its own approve / reject choice.
    final spus = <_PriceDecision>[];
    final offers = <_PriceDecision>[];
    for (final sp in p.proposedSpu) {
      final a = decisions.actionOf(sp.spuId);
      final r = decisions.reasonOf(sp.spuId);
      if (a == 'reject' && r.isEmpty) {
        _toast(context, 'Enter a rejection reason for the rejected price');
        return;
      }
      spus.add(_PriceDecision(sp.spuId, a, a == 'reject' ? r : null));
    }
    for (final o in p.proposedOffers) {
      final a = decisions.actionOf(o.offerId);
      final r = decisions.reasonOf(o.offerId);
      if (a == 'reject' && r.isEmpty) {
        _toast(context, 'Enter a rejection reason for the rejected offer');
        return;
      }
      offers.add(_PriceDecision(o.offerId, a, a == 'reject' ? r : null));
    }

    // Extra safety net only when an APPROVED price sells below purchase cost.
    final approvedBelowCost =
        p.proposedSpu.any(
              (sp) =>
          sp.belowPurchaseCost && decisions.actionOf(sp.spuId) == 'approve',
        ) ||
            p.proposedOffers.any(
                  (o) =>
              o.belowPurchaseCost && decisions.actionOf(o.offerId) == 'approve',
            );
    if (approvedBelowCost) {
      final ok = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ApproveSheet(product: p),
      );
      if (ok != true) return;
    }
    if (context.mounted) {
      await _finish(context, _ApprovalDecision('approve', null, spus, offers));
    }
  }

  /// Sends the decision with a blocking loader; closes this screen only when
  /// the API succeeds (the listing behind it has already been reloaded).
  Future<void> _finish(BuildContext context, _ApprovalDecision d) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    );
    final ok = await onSubmit(d);
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop(); // close loader
    if (ok) Navigator.of(context).pop(true); // back to the listing
  }

  Future<void> _reject(BuildContext context) async {
    HapticFeedback.lightImpact();
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RejectSheet(product: p),
    );
    if (reason != null && reason.trim().isNotEmpty && context.mounted) {
      final r = reason.trim();
      // Rejecting the product rejects all of its pending prices too.
      await _finish(
        context,
        _ApprovalDecision(
          'reject',
          r,
          [
            for (final sp in p.proposedSpu)
              _PriceDecision(sp.spuId, 'reject', r),
          ],
          [
            for (final o in p.proposedOffers)
              _PriceDecision(o.offerId, 'reject', r),
          ],
        ),
      );
    }
  }

  // ── Build ──
  @override
  Widget build(BuildContext context) {
    final edits =
    <MapEntry<bool, _FieldChange>>[
      ...p.comboSettings.map((c) => MapEntry(true, c)),
      ...p.packageSettings.map((c) => MapEntry(true, c)),
      ...p.productFields.map((c) => MapEntry(false, c)),
    ].where((e) {
      // Package product / schedule dumps are shown in structured form.
      if (_isStructuredPkgChange(e.value)) return false;
      if (p.isCombo && _isStructuredComboChange(e.value)) return false;
      // Combo & package popup: don't show ID-related rows.
      if (!(p.isCombo || p.isPackage)) return true;
      final f = e.value.field.toLowerCase();
      return !(f == 'id' || f.endsWith('_id') || f.endsWith(' id'));
    }).toList();

    final hasPrice = p.proposedOffers.isNotEmpty || p.proposedSpu.isNotEmpty;

    // ── TAB 2: Review — chips, purchase & recommended, our price, warning,
    //    edited details, price entry details ──
    final noCost = p.purchasePrice == null && p.recommendedPrice == null;
    final noCostCard = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: _inkLight),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              p.costReason.isNotEmpty
                  ? p.costReason
                  : p.isNewProduct
                  ? 'This is a new product — no purchase cost or recommended price is available yet.'
                  : 'No purchase cost or recommended price is available for this product.',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _inkLight,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );

    final reviewChildren = <Widget>[
      _changeChips(top: 0),
      _sectionTitle('Purchase & recommended', top: 14),
      noCost ? noCostCard : _costSection(),
      if (hasPrice) ...[
        _sectionTitle('Our price', top: 12),
        for (int i = 0; i < p.proposedOffers.length; i++) ...[
          _offerBlock(p.proposedOffers[i], i),
          _rejectedNote(p.proposedOffers[i].offerId),
        ],
        for (int i = 0; i < p.proposedSpu.length; i++) ...[
          _priceBlock(p.proposedSpu[i], p.proposedOffers.length + i),
          _rejectedNote(p.proposedSpu[i].spuId),
        ],
      ],
      if (p.belowCost) ...[const SizedBox(height: 4), _costWarning()],
      if (edits.isNotEmpty) ...[
        Row(
          children: [
            Expanded(child: _sectionTitle('Edited details (${edits.length})')),
            if (p.isNewProduct)
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 8),
                child: _newBadge(),
              ),
          ],
        ),
        _editsTable(edits),
      ],
      // Combo products — same Field | Before | After table, below the
      // edited details (before is "—" for a NEW combo).
      if (p.isCombo) ..._comboEditTables(),
      // Package products — same Field | Before | After table.
      if (p.isPackage) ..._packageEditTables(),
    ];

    // ONE page: dark product card on top (tap → details popup),
    // the whole review content right below it.
    final info = _infoParts(context);

    return Scaffold(
      backgroundColor: _white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(context),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: [info.key, ...reviewChildren],
              ),
            ),
            // Approve / Reject stay pinned at the bottom.
            _decisionSummary(),
            _actionBar(context),
          ],
        ),
      ),
    );
  }

  // ── TAB 1: Product info — every date + every value inside `product` ──
  /// "2026-11-17" → "17 Nov 2026"; "2026-11-17 12:48:13" → "17 Nov 2026, 12:48 PM".
  static String _anyDate(String raw) {
    if (raw.trim().isEmpty) return '—';
    return raw.contains(':') ? _prettyDateTime(raw) : _prettyDate(raw);
  }

  static bool _truthy(dynamic v) {
    final t = v?.toString().toLowerCase();
    return t == '1' || t == 'true';
  }

  /// File name of a URL, e.g. ".../PID_00001_audio_1.mp3" → "PID_00001_audio_1.mp3".
  static String _fileName(String url) {
    final segs = Uri.tryParse(url)?.pathSegments ?? const <String>[];
    return segs.isNotEmpty && segs.last.isNotEmpty ? segs.last : url;
  }

  /// Swap the body for `launchUrl(Uri.parse(url))` if url_launcher is in the app.
  void _openLink(BuildContext context, String url) {
    HapticFeedback.selectionClick();
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Link copied'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 1),
        ),
      );
  }

  /// Playable audio row (play / pause + seek bar) for the Product info tab.
  Widget _audioFileTile(BuildContext context, String url) =>
      _AudioPlayTile(url: url, label: _fileName(url));

  Widget _videoLink(BuildContext context, String url) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openLink(context, url),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.play_circle_fill_rounded,
                size: 16,
                color: Color(0xFFFF0000),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                url,
                style: const TextStyle(
                  fontSize: 12,
                  color: _accent,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                  decorationColor: _accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mediaList(List<Widget> items) {
    if (items.isEmpty) {
      return const Text(
        '—',
        style: TextStyle(
          fontSize: 12.5,
          color: _ink,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: items,
    );
  }

  // ───────────────────────── Product info tab (enhanced UI) ─────────────────────────

  static const Color _flagOnBg = Color(0xFFE7F8F1);
  static const Color _flagOnFg = Color(0xFF047857);
  static const Color _heroGlass = Color(0x29FFFFFF);

  /// White rounded card with a soft shadow.
  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D111318),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _cardHeader(IconData icon, String title, {String? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 16, color: _accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _inkLight,
              ),
            ),
        ],
      ),
    );
  }

  Widget _gridTile(MapEntry<String, String> e) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          e.key,
          style: const TextStyle(
            fontSize: 10.5,
            color: _inkLight,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        SelectableText(
          e.value.trim().isEmpty ? '—' : e.value,
          style: const TextStyle(
            fontSize: 13,
            color: _ink,
            fontWeight: FontWeight.w700,
            height: 1.25,
          ),
        ),
      ],
    );
  }

  /// Two-column label/value tiles; `wide` entries get a full-width row.
  Widget _gridTiles(
      List<MapEntry<String, String>> items, {
        List<MapEntry<String, String>> wide = const [],
      }) {
    final rows = <Widget>[];
    for (int i = 0; i < items.length; i += 2) {
      final a = items[i];
      final b = i + 1 < items.length ? items[i + 1] : null;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _gridTile(a)),
              const SizedBox(width: 14),
              Expanded(child: b == null ? const SizedBox() : _gridTile(b)),
            ],
          ),
        ),
      );
    }
    for (final w in wide) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _gridTile(w),
        ),
      );
    }
    if (rows.isNotEmpty) {
      // trim the trailing gap of the last row
      rows[rows.length - 1] = Padding(
        padding: const EdgeInsets.only(bottom: 0),
        child: (rows.last as Padding).child,
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }

  /// Soft tinted stat block (label + big value).
  Widget _statTile(String label, String value, {Color color = _ink}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statRow(List<Widget> tiles) {
    return Row(
      children: [
        for (int i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          tiles[i],
        ],
      ],
    );
  }

  Widget _flagChip(IconData icon, String label, {required bool on}) {
    final fg = on ? _flagOnFg : _inkLight;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: on ? _flagOnBg : _surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _timeTile(IconData icon, String label, String value) {
    return Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              color: _surface,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 17, color: _inkLight),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: _inkLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: _ink,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Collapsible card (used for each combo / package child product).
  Widget _expandCard(
      BuildContext context, {
        required int index,
        required String title,
        required String subtitle,
        String? badge,
        required Widget body,
      }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D111318),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 2,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            iconColor: _accent,
            collapsedIconColor: _inkLight,
            leading: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$index',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _accent,
                ),
              ),
            ),
            title: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            subtitle:
            subtitle.isEmpty
                ? null
                : Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: _inkLight,
                ),
              ),
            ),
            trailing:
            badge == null
                ? null
                : Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                badge,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: _accent,
                ),
              ),
            ),
            children: [
              const Divider(height: 1, color: _border),
              const SizedBox(height: 14),
              body,
            ],
          ),
        ),
      ),
    );
  }

  /// Popup opened by tapping the dark product card — holds everything that
  /// used to sit below it on the "Product info" tab.
  void _showInfoPopup(BuildContext context) {
    HapticFeedback.selectionClick();
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.55),
      builder: (dctx) {
        final h = MediaQuery.of(dctx).size.height;
        return Dialog(
          backgroundColor: _white,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: h * 0.85),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                  decoration: const BoxDecoration(
                    color: _white,
                    border: Border(bottom: BorderSide(color: _border)),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Product info',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.pop(dctx),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: _surface,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: _inkLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Container(
                    color: _surface,
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                      children: _infoParts(dctx).value,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// key = dark hero card (shown on the page), value = the detail widgets
  /// (shown inside the popup).
  MapEntry<Widget, List<Widget>> _infoParts(BuildContext context) {
    final raw = p.productRaw;
    final pkg = p.package;

    String rs(String k) {
      final t = raw[k]?.toString() ?? '';
      return t.trim().isEmpty ? '—' : t;
    }

    String pick(String k, String fallback) =>
        raw[k]?.toString().trim().isNotEmpty == true
            ? raw[k].toString()
            : (fallback.trim().isEmpty ? '—' : fallback);

    String priceRange() {
      final pr = raw['price_range'];
      if (pr is! Map) return '—';
      final mn = _numOrNull(pr['min_price']);
      final mx = _numOrNull(pr['max_price']);
      if (mn == null && mx == null) return '—';
      return '${_moneyOrDash(mn)} – ${_moneyOrDash(mx)}';
    }

    // preorder: 0 → Preorder, 1 → stock dependent, 2 → stock independent listing
    final pre = int.tryParse(raw['preorder']?.toString() ?? '') ?? 0;
    final String preLabel =
    pre == 1
        ? 'Stock dependent listing'
        : pre == 2
        ? 'Stock independent listing'
        : 'Preorder';

    List<String> urls(String k) =>
        raw[k] is List
            ? (raw[k] as List)
            .map((e) => e.toString())
            .where((e) => e.trim().isNotEmpty)
            .toList()
            : <String>[];
    final audios = urls('product_audio');
    final videos = urls('product_video');

    final unitTxt = pick('unit', p.unit);
    final qtyTxt =
    '${_qtyText(_num(raw['product_qty']))} ${unitTxt == '—' ? '' : unitTxt}'
        .trim();
    final qsUnitTxt = rs('qs_unit');
    final qsTxt =
    '${_qtyText(_num(raw['qs_qty']))} ${qsUnitTxt == '—' ? '' : qsUnitTxt}'
        .trim();

    final displayName = pick('display_name', p.displayName);
    final productName = pick('product_name', p.productName);

    // ── Hero: icon, display name, unit & qty only ──
    final heroCard = Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_accent, _accentDeep],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x333B6FFF),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _showIconPreview(context, p),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: const Color(0x66FFFFFF),
                      width: 1.5,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13.5),
                    child: _ApprovalImage(
                      slotId: p.productId,
                      files: p.imageFiles,
                      width: 46,
                      height: 46,
                      fit: BoxFit.cover,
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
                      displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _heroGlass,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.scale_rounded,
                                size: 12,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                qtyTxt,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        const Text(
                          'View details',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final hero = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        // Combo → combo details page (combo listing screen);
        // Package keeps the popup; others open Product Info (All Products).
        if (p.isCombo) {
          // type_id of a Combo product = combo id (CMBO_…)
          final comboId = p.typeId.trim();
          if (comboId.isEmpty) {
            _showInfoPopup(context);
          } else {
            HapticFeedback.selectionClick();
            openComboInfoScreen(context, comboId, initialTab: 0);
          }
        } else if (p.isPackage || p.productId.trim().isEmpty) {
          _showInfoPopup(context);
        } else {
          HapticFeedback.selectionClick();
          openProductInfoScreen(context, p.productId, initialTab: 0);
        }
      },
      child: heroCard,
    );

    // ── Basic details ──
    final details = _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(Icons.info_outline_rounded, 'Product details'),
          _gridTiles(
            [
              MapEntry('Product name', productName),
              MapEntry('Display name', displayName),
              MapEntry('Alias name', pick('alias_name', p.aliasName)),
              MapEntry('Tamil name', pick('tamil_name', p.tamilName)),
              MapEntry('Category', pick('category_name', p.categoryName)),
              MapEntry('Area', pick('area', p.area)),
              MapEntry('Product qty / unit', qtyTxt),
              MapEntry('QS qty / unit', qsTxt),
              MapEntry('QS product name', rs('qs_product_name')),
              MapEntry('Price range', priceRange()),
            ],
            wide: [
              MapEntry('Product type', preLabel),
              MapEntry('Description', pick('description', p.description)),
            ],
          ),
        ],
      ),
    );

    // ── Media ──
    Widget mediaLabel(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        t,
        style: const TextStyle(
          fontSize: 10.5,
          color: _inkLight,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
    final media = _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            Icons.perm_media_rounded,
            'Media',
            trailing: '${audios.length} audio · ${videos.length} video',
          ),
          mediaLabel('AUDIO FILES'),
          _mediaList([for (final u in audios) _audioFileTile(context, u)]),
          const SizedBox(height: 8),
          mediaLabel('VIDEO LINKS'),
          _mediaList([for (final u in videos) _videoLink(context, u)]),
        ],
      ),
    );

    // ── Timeline ──
    final timeline = _card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _timeTile(
            Icons.add_circle_outline_rounded,
            'Created at',
            _anyDate(rs('created_at')),
          ),
          const SizedBox(width: 12),
          _timeTile(
            Icons.update_rounded,
            'Updated at',
            _anyDate(rs('updated_at')),
          ),
        ],
      ),
    );

    return MapEntry(hero, <Widget>[
      details,
      if (p.isCombo) ..._comboInfoSections(context, pricing: false),
      if (p.isPackage) ..._packageInfoSections(context, pricing: false),
      if (p.isCombo) ..._comboInfoSections(context, pricing: true),
      if (p.isPackage) ..._packageInfoSections(context, pricing: true),
      media,
      timeline,
    ]);
  }

  // ───────────────────────── Combo ─────────────────────────

  List<Widget> _comboInfoSections(
      BuildContext context, {
        required bool pricing,
      }) {
    String d(String v) => v.trim().isEmpty ? '—' : v;

    return [
      if (pricing)
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _cardHeader(
                Icons.redeem_rounded,
                'Combo pricing',
                trailing: '${p.comboProducts.length} products',
              ),
              _statRow([
                _statTile(
                  'Combo price',
                  _moneyOrDash(p.comboPrice),
                  color: _accent,
                ),
                _statTile('Price limit', _moneyOrDash(p.productPriceLimit)),
                _statTile('Buffer', _moneyOrDash(p.bufferPrice)),
              ]),
            ],
          ),
        ),
      if (!pricing) ...[
        _sectionTitle('Products in combo (${p.comboProducts.length})', top: 6),
        if (p.comboProducts.isEmpty)
          const Text(
            'No combo products',
            style: TextStyle(fontSize: 12.5, color: _inkLight),
          ),
        for (int i = 0; i < p.comboProducts.length; i++)
          Builder(
            builder: (_) {
              final c = p.comboProducts[i];
              final name =
              c.displayName.trim().isNotEmpty
                  ? c.displayName
                  : c.productName;
              return _expandCard(
                context,
                index: i + 1,
                title: name,
                subtitle: '',
                badge: '${_qtyText(c.productQty)} ${c.unit}'.trim(),
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _gridTiles(
                      [
                        MapEntry('Product name', d(c.productName)),
                        MapEntry('Display name', d(c.displayName)),
                        MapEntry('Alias name', d(c.aliasName)),
                        MapEntry('Tamil name', d(c.tamilName)),
                        MapEntry('Category', d(c.categoryName)),
                        MapEntry('Area', d(c.area)),
                        MapEntry(
                          'Product qty',
                          '${_qtyText(c.productQty)} ${c.unit}'.trim(),
                        ),
                        MapEntry(
                          'QS qty',
                          '${_qtyText(c.qsQty)} ${c.qsUnit}'.trim(),
                        ),
                        MapEntry('QS product name', d(c.qsProductName)),
                        if (c.maxWeightLimit != null)
                          MapEntry(
                            'Max weight limit',
                            _qtyText(c.maxWeightLimit!),
                          ),
                      ],
                      wide: [MapEntry('Description', d(c.description))],
                    ),
                    const SizedBox(height: 14),
                    _statRow([
                      _statTile('Market', _moneyOrDash(c.marketPrice)),
                      _statTile(
                        'Nativer',
                        _moneyOrDash(c.nativerPrice),
                        color: _accent,
                      ),
                      _statTile('Purchase', _moneyOrDash(c.purchasePrice)),
                    ]),
                    const SizedBox(height: 12),
                    _gridTiles([
                      MapEntry(
                        'Purchase unit price',
                        _moneyOrDash(c.unitPrice),
                      ),
                      MapEntry(
                        'Purchase bill date',
                        c.billDate.isEmpty ? '—' : _anyDate(c.billDate),
                      ),
                    ]),
                  ],
                ),
              );
            },
          ),
      ],
    ];
  }

  // ───────────────────────── Package ─────────────────────────

  List<Widget> _packageInfoSections(
      BuildContext context, {
        required bool pricing,
      }) {
    final pkg = p.package;
    if (pkg == null) return const [];

    String d(String v) => v.trim().isEmpty ? '—' : v;
    String ruleText(String r) {
      switch (r.toUpperCase()) {
        case 'DAILY':
          return 'Daily';
        case 'WEEKDAY':
          return 'Weekday';
        default:
          return r.isEmpty ? '—' : r;
      }
    }

    return [
      if (pricing)
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _cardHeader(
                Icons.inventory_rounded,
                'Package pricing',
                trailing:
                pkg.packageDuration.isEmpty
                    ? null
                    : '${pkg.packageDuration} days',
              ),
              _statRow([
                _statTile(
                  'Package price',
                  _money(_num(pkg.packagePrice)),
                  color: _accent,
                ),
                _statTile('Price limit', _money(_num(pkg.productPriceLimit))),
                _statTile('Buffer', _money(_num(pkg.buffer))),
              ]),
            ],
          ),
        ),
      if (!pricing) ...[
        _sectionTitle(
          'Products in package (${pkg.packageProducts.length})',
          top: 6,
        ),
        if (pkg.packageProducts.isEmpty)
          const Text(
            'No package products',
            style: TextStyle(fontSize: 12.5, color: _inkLight),
          ),
        for (int i = 0; i < pkg.packageProducts.length; i++)
          Builder(
            builder: (_) {
              final it = pkg.packageProducts[i];
              final name =
              it.displayName.trim().isNotEmpty
                  ? it.displayName
                  : it.productName;
              return _expandCard(
                context,
                index: i + 1,
                title: name,
                subtitle:
                '${_qtyText(it.productQty)} ${it.unit} · Total ${_qtyText(it.totalQty)} ${it.qsUnit}'
                    .trim(),
                badge: ruleText(it.deliveryRule),
                body: _gridTiles([
                  MapEntry('Product name', d(it.productName)),
                  MapEntry('Display name', d(it.displayName)),
                  MapEntry('Category', d(it.categoryName)),
                  MapEntry(
                    'Product qty',
                    '${_qtyText(it.productQty)} ${it.unit}'.trim(),
                  ),
                  MapEntry('QS product name', d(it.qsProductName)),
                  MapEntry(
                    'QS qty',
                    '${_qtyText(it.qsQty)} ${it.qsUnit}'.trim(),
                  ),
                  MapEntry('Delivery rule', ruleText(it.deliveryRule)),
                  MapEntry(
                    'Total qty',
                    '${_qtyText(it.totalQty)} ${it.qsUnit}'.trim(),
                  ),
                  if (it.allowedWeekdays.isNotEmpty)
                    MapEntry('Allowed weekdays', it.allowedWeekdays.join(', ')),
                  if (it.fixedPerDeliveryQty != null)
                    MapEntry(
                      'Fixed qty / delivery',
                      _qtyText(it.fixedPerDeliveryQty!),
                    ),
                  if (it.roundingUnit != null)
                    MapEntry('Rounding unit', _qtyText(it.roundingUnit!)),
                  if (it.minDeliveryQty != null)
                    MapEntry('Min delivery qty', _qtyText(it.minDeliveryQty!)),
                  if (it.maxWeightLimit != null)
                    MapEntry('Max weight limit', _qtyText(it.maxWeightLimit!)),
                ]),
              );
            },
          ),
      ],
    ];
  }

  Widget _header(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_rounded, color: _ink),
            splashRadius: 20,
          ),
          const SizedBox(width: 2),
          const Expanded(
            child: Text(
              'Product verification',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── New product: banner + "all fields" tables ──
  Widget _newProductBanner() {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _success.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _success.withOpacity(0.25)),
      ),
      child: const Row(
        children: [
          Icon(Icons.auto_awesome_rounded, size: 18, color: _success),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'New product — review all the details below before approving.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _success,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Each inner list is ONE visual row: [title → value] pairs side by side.
  List<List<MapEntry<String, String>>> _productDetailRows() {
    final spu = p.proposedSpu.isNotEmpty ? p.proposedSpu.first : null;
    final offer = p.proposedOffers.isNotEmpty ? p.proposedOffers.first : null;
    final qsName =
    (spu != null && spu.qsProductName.isNotEmpty)
        ? spu.qsProductName
        : (offer != null && offer.qsProductName.isNotEmpty)
        ? offer.qsProductName
        : (_hideIds ? '' : p.qsProductId);
    final status =
    p.approvalStatus.isEmpty
        ? ''
        : '${p.approvalStatus[0].toUpperCase()}${p.approvalStatus.substring(1)}';
    return [
      [
        if (!_hideIds) MapEntry('Product ID', p.productId),
        MapEntry(
          'Type',
          (_hideIds || p.typeId.isEmpty) ? p.type : '${p.type} (${p.typeId})',
        ),
      ],
      [
        MapEntry('Product name', p.productName),
        MapEntry('Display name', p.displayName),
      ],
      [
        MapEntry('Category', p.categoryName),
        if (!_hideIds) MapEntry('Category ID', p.categoryId),
      ],
      [
        MapEntry('Product qty', _qtyText(p.productQty)),
        MapEntry('Unit', p.unit),
      ],
      [
        MapEntry('QS product name', qsName),
        if (!_hideIds) MapEntry('QS product ID', p.qsProductId),
      ],
      [
        MapEntry('QS qty', _qtyText(p.qsQty)),
        MapEntry('QS unit', spu?.qsUnit ?? offer?.qsUnit ?? ''),
      ],
      [
        MapEntry('Purchase price', _moneyOrDash(p.purchasePrice)),
        MapEntry('Recommended price', _moneyOrDash(p.recommendedPrice)),
      ],
      [
        if (!_hideIds) MapEntry('Bill ID', p.costBillId),
        MapEntry(
          'Bill date',
          p.costBillDate.isEmpty ? '' : _prettyDate(p.costBillDate),
        ),
      ],
      [
        MapEntry('Active status', p.currentlyActive ? 'Active' : 'Inactive'),
        MapEntry('Approval status', status),
      ],
      [
        MapEntry(
          'Submitted at',
          p.submittedAt.isEmpty ? '' : _prettyDateTime(p.submittedAt),
        ),
        MapEntry('Submitted by', p.submittedByName),
      ],
    ];
  }

  List<List<MapEntry<String, String>>> _spuDetailRows(_SpuPrice s) {
    return [
      [
        MapEntry('Source', s.source),
        MapEntry(
          'Updated at',
          s.updatedAt.isEmpty ? '' : _prettyDateTime(s.updatedAt),
        ),
      ],
      [
        MapEntry('Added by', s.staffName),
        MapEntry(
          'Created at',
          s.createdAt.isEmpty ? '' : _prettyDateTime(s.createdAt),
        ),
      ],
    ];
  }

  List<List<MapEntry<String, String>>> _offerDetailRows(_OfferPrice o) {
    return [
      [MapEntry('Added by', o.staffName)],
    ];
  }

  // ── Package meta rows (id / name / duration / limits / price) ──
  List<List<MapEntry<String, String>>> _packageMetaRows(_PackageInfo pkg) {
    return [
      [
        if (!_hideIds) MapEntry('Package ID', pkg.packageId),
        MapEntry('Package name', pkg.packageName),
      ],
      [
        MapEntry('Duration', '${pkg.packageDuration} days'),
        MapEntry('Milk category', pkg.milkCategory),
      ],
      [
        MapEntry('Product price limit', _money(_num(pkg.productPriceLimit))),
        MapEntry('Buffer', _money(_num(pkg.buffer))),
      ],
      [
        MapEntry('Package price', _money(_num(pkg.packagePrice))),
        if (!_hideIds)
          MapEntry(
            'SPUs',
            pkg.spuProductList.isEmpty ? '—' : pkg.spuProductList.join(', '),
          ),
      ],
    ];
  }

  // ── NEW PACKAGE: full detail layout ──
  List<Widget> _newPackageSections() {
    final pkg = p.package;
    return [
      _sectionTitle('Package overview'),
      _detailCard([
        [
          MapEntry('Product name', p.productName),
          MapEntry('Display name', p.displayName),
        ],
        [
          MapEntry('Alias name', p.aliasName),
          MapEntry('Tamil name', p.tamilName),
        ],
        [
          MapEntry('Category', p.categoryName),
          MapEntry(
            'Package duration',
            (pkg == null || pkg.packageDuration.isEmpty)
                ? ''
                : '${pkg.packageDuration} days',
          ),
        ],
        [MapEntry('Description', p.description)],
        [
          MapEntry(
            'Product price limit',
            pkg == null ? '' : _money(_num(pkg.productPriceLimit)),
          ),
          MapEntry('Buffer', pkg == null ? '' : _money(_num(pkg.buffer))),
        ],
      ]),
      if (pkg != null && pkg.packageProducts.isNotEmpty) ...[
        _sectionTitle('Package products (${pkg.packageProducts.length})'),
        for (final it in pkg.packageProducts) _newPackageProductCard(it),
      ],
    ];
  }

  Widget _newPackageProductCard(_PackageProduct it) {
    final name =
    it.displayName.trim().isEmpty ? it.productName : it.displayName;
    final isDaily = it.deliveryRule.toUpperCase() == 'DAILY';
    final days = it.allowedWeekdays;
    String rule;
    switch (it.deliveryRule.toUpperCase()) {
      case 'DAILY':
        rule = 'Daily';
        break;
      case 'WEEKDAY':
        rule = 'Weekday';
        break;
      default:
        rule = it.deliveryRule.isEmpty ? '—' : it.deliveryRule;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: const BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
          ),
          _detailCardBare([
            [
              MapEntry('Product name', it.productName),
              MapEntry('Category', it.categoryName),
            ],
            [
              MapEntry('Qty', '${_qtyText(it.productQty)} ${it.unit}'.trim()),
              MapEntry('QS product name', it.qsProductName),
              MapEntry('QS qty', '${_qtyText(it.qsQty)} ${it.qsUnit}'.trim()),
            ],
            [
              MapEntry(
                'Per delivery',
                it.fixedPerDeliveryQty == null
                    ? ''
                    : _qtyText(it.fixedPerDeliveryQty!),
              ),
              MapEntry(
                'Min delivery',
                it.minDeliveryQty == null ? '' : _qtyText(it.minDeliveryQty!),
              ),
              MapEntry(
                'Max weight limit',
                it.maxWeightLimit == null ? '' : _qtyText(it.maxWeightLimit!),
              ),
              MapEntry(
                'Rounding unit',
                it.roundingUnit == null ? '' : _qtyText(it.roundingUnit!),
              ),
            ],
          ]),
          const Divider(height: 1, color: _border),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                const Text(
                  'Delivery',
                  style: TextStyle(
                    fontSize: 11,
                    color: _inkLight,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 8),
                _pillWidget(rule, _accent, icon: Icons.local_shipping_rounded),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (isDaily || days.isEmpty)
                  _pillWidget('Every day', _success)
                else
                  for (final d in days)
                    _pillWidget(
                      d.length > 3 ? d.substring(0, 3) : d,
                      _accentDeep,
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Same row layout as [_detailCard] but without its own outer border,
  /// for embedding inside another card.
  Widget _detailCardBare(List<List<MapEntry<String, String>>> rows) {
    return Column(
      children: [
        for (int i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: _border),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int j = 0; j < rows[i].length; j++) ...[
                  if (j > 0) const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rows[i][j].key,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          rows[i][j].value.trim().isEmpty
                              ? '—'
                              : rows[i][j].value,
                          style: const TextStyle(
                            fontSize: 13,
                            color: _ink,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ── Package products table ──
  Widget _packageProductsTable(List<_PackageProduct> items) {
    Widget cell(
        String text, {
          Color color = _ink,
          FontWeight weight = FontWeight.w500,
          double size = 12,
        }) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: _RupeeText(
          text,
          style: TextStyle(
            fontSize: size,
            fontWeight: weight,
            color: color,
            height: 1.35,
          ),
        ),
      );
    }

    TableRow headerRow() => TableRow(
      decoration: const BoxDecoration(color: _surface),
      children: [
        cell('Product', color: _inkLight, weight: FontWeight.w800, size: 11.5),
        cell('Qty', color: _inkLight, weight: FontWeight.w800, size: 11.5),
        cell('Total', color: _inkLight, weight: FontWeight.w800, size: 11.5),
        cell('Rule', color: _inkLight, weight: FontWeight.w800, size: 11.5),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Table(
        border: TableBorder.all(
          color: _border,
          borderRadius: BorderRadius.circular(12),
        ),
        columnWidths: const {
          0: FlexColumnWidth(3.2),
          1: FlexColumnWidth(1.6),
          2: FlexColumnWidth(1.6),
          3: FlexColumnWidth(2),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          headerRow(),
          for (final it in items)
            TableRow(
              children: [
                cell(
                  it.displayName.trim().isEmpty
                      ? it.productName
                      : it.displayName,
                  weight: FontWeight.w700,
                ),
                cell('${_qtyText(it.productQty)} ${it.unit}'),
                cell(_qtyText(it.totalQty)),
                cell(
                  it.deliveryRule.isEmpty ? '—' : it.deliveryRule,
                  color: _accent,
                  weight: FontWeight.w600,
                ),
              ],
            ),
        ],
      ),
    );
  }

  // ── Package delivery schedule (per day list) ──
  Widget _packageSchedule(_PackageInfo pkg) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _accentSoft.withOpacity(0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final day in pkg.orderedDays) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    day.key,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  for (final d in day.value)
                    Padding(
                      padding: const EdgeInsets.only(left: 6, top: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              d.productName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: _ink),
                            ),
                          ),
                          Text(
                            '${_qtyText(d.productQty)} ${d.unit}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _inkLight,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _accent.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              d.deliveryRule,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Card of rows; each row shows its fields side by side, title on top and
  /// the value underneath (no table borders).
  Widget _detailCard(List<List<MapEntry<String, String>>> rows) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: _border),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int j = 0; j < rows[i].length; j++) ...[
                    if (j > 0) const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rows[i][j].key,
                            style: const TextStyle(
                              fontSize: 11,
                              color: _inkLight,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 3),
                          _RupeeText(
                            rows[i][j].value.trim().isEmpty
                                ? '—'
                                : rows[i][j].value,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _ink,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // PACKAGE UPDATE — structured before / after (no IDs, no raw dumps)
  // ───────────────────────────────────────────────────────────────────────
  /// These two fields are big JSON blobs — never print them as plain text in
  /// the generic "Edited details" table, even if the raw value is missing.
  bool _isStructuredPkgChange(_FieldChange c) =>
      c.field == 'product_details' || c.field == 'package_details';

  static String _shortDay(String d) => d.length > 3 ? d.substring(0, 3) : d;

  int _dayIndex(String d) => _PackageInfo._weekdayOrder.indexOf(d);

  /// Formats one field of a package product map for display.
  String _pkgVal(Map m, String key) {
    final v = m[key];
    if (v == null) return '';
    switch (key) {
      case 'product_qty':
        return '${_qtyText(_num(v))} ${m['unit'] ?? ''}'.trim();
      case 'qs_qty':
        return '${_qtyText(_num(v))} ${m['qs_unit'] ?? ''}'.trim();
      case 'delivery_rule':
        {
          final r = v.toString().toUpperCase();
          if (r == 'DAILY') return 'Daily';
          if (r == 'WEEKDAY') return 'Weekday';
          return v.toString();
        }
      case 'allowed_weekdays':
        {
          final days =
          v is List ? v.map((e) => e.toString()).toList() : <String>[];
          if (days.isEmpty) {
            return m['delivery_rule']?.toString().toUpperCase() == 'DAILY'
                ? 'Every day'
                : '';
          }
          days.sort((a, b) => _dayIndex(a).compareTo(_dayIndex(b)));
          return days.map(_shortDay).join(', ');
        }
      default:
        return _qtyText(_num(v));
    }
  }

  Widget _changeGroup(String title, String? badge, Widget child) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 8),
                  _pillWidget(badge, badge == 'Added' ? _success : _danger),
                ],
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }

  /// `product_details` → one before/after table per changed product.
  List<Widget> _packageProductChanges(_FieldChange c) {
    Map<String, Map> toMap(dynamic raw) {
      final out = <String, Map>{};
      if (raw is List) {
        for (final e in raw) {
          if (e is Map) out[e['product_id']?.toString() ?? '${out.length}'] = e;
        }
      }
      return out;
    }

    final prev = toMap(c.previousRaw);
    final cur = toMap(c.currentRaw);
    final ids = <String>[
      ...cur.keys,
      ...prev.keys.where((k) => !cur.containsKey(k)),
    ];
    const specs = <List<String>>[
      ['product_qty', 'Qty'],
      ['qs_qty', 'QS qty'],
      ['delivery_rule', 'Delivery rule'],
      ['allowed_weekdays', 'Delivery days'],
      ['total_qty', 'Total qty'],
      ['fixed_per_delivery_qty', 'Per delivery'],
      ['min_delivery_qty', 'Min delivery'],
      ['max_weight_limit', 'Max weight limit'],
      ['rounding_unit', 'Rounding unit'],
      ['max_deliveries', 'Max deliveries'],
    ];

    final out = <Widget>[];
    for (final id in ids) {
      final a = prev[id] ?? const {};
      final b = cur[id] ?? const {};
      final rows = <MapEntry<bool, _FieldChange>>[];
      for (final sp in specs) {
        final before = a.isEmpty ? '' : _pkgVal(a, sp[0]);
        final after = b.isEmpty ? '' : _pkgVal(b, sp[0]);
        if (before != after) {
          rows.add(MapEntry(false, _FieldChange(sp[1], before, after)));
        }
      }
      if (rows.isEmpty) continue;
      final name = ((b.isNotEmpty ? b : a)['product_name'] ?? '').toString();
      out.add(
        _changeGroup(
          name,
          a.isEmpty
              ? 'Added'
              : b.isEmpty
              ? 'Removed'
              : null,
          _editsTable(rows),
        ),
      );
    }
    return out;
  }

  /// `package_details` → one row per weekday whose deliveries changed.
  List<MapEntry<bool, _FieldChange>> _packageScheduleRows(_FieldChange c) {
    Map<String, List<Map>> toDays(dynamic raw) {
      final out = <String, List<Map>>{};
      if (raw is Map) {
        raw.forEach((k, v) {
          if (v is List) out[k.toString()] = v.whereType<Map>().toList();
        });
      }
      return out;
    }

    String fmt(List<Map>? items) => (items ?? const <Map>[])
        .map(
          (m) =>
          '${m['product_name'] ?? ''}  ·  ${_qtyText(_num(m['product_qty']))} ${m['unit'] ?? ''}'
              .trim(),
    )
        .join('\n');

    final prev = toDays(c.previousRaw);
    final cur = toDays(c.currentRaw);
    final days =
    <String>{...prev.keys, ...cur.keys}.toList()
      ..sort((a, b) => _dayIndex(a).compareTo(_dayIndex(b)));

    final rows = <MapEntry<bool, _FieldChange>>[];
    for (final d in days) {
      final before = fmt(prev[d]);
      final after = fmt(cur[d]);
      if (before != after) {
        rows.add(MapEntry(false, _FieldChange(d, before, after)));
      }
    }
    return rows;
  }

  List<Widget> _packageStructuredChanges() {
    final out = <Widget>[];
    for (final c in p.packageSettings) {
      if (!_isStructuredPkgChange(c)) continue;
      if (c.field == 'product_details') {
        final w = _packageProductChanges(c);
        if (w.isNotEmpty) {
          out.add(_sectionTitle('Package product changes'));
          out.addAll(w);
        }
      } else if (c.field == 'package_details') {
        final rows = _packageScheduleRows(c);
        if (rows.isNotEmpty) {
          out.add(_sectionTitle('Delivery schedule changes (${rows.length})'));
          out.add(_editsTable(rows));
        }
      }
    }
    return out;
  }

  Widget _changeChips({double top = 14}) {
    final chips = <Widget>[
      if (p.priceChanged)
        _pillWidget('Price change', _accent, icon: Icons.sell_rounded),
      if (p.combosChanged)
        _pillWidget('Combo settings', _accentDeep, icon: Icons.tune_rounded),
      if (p.packageChanged)
        _pillWidget('Package settings', _package, icon: Icons.tune_rounded),
      if (p.productFields.isNotEmpty)
        _pillWidget(
          '${p.productFields.length} field${p.productFields.length > 1 ? 's' : ''} edited',
          _warning,
          icon: Icons.edit_note_rounded,
        ),
      if (p.belowCost)
        _pillWidget('Below cost', _danger, icon: Icons.warning_amber_rounded),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Wrap(spacing: 6, runSpacing: 6, children: chips),
    );
  }

  Widget _sectionTitle(String t, {double top = 18}) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 8),
      child: Text(
        t.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: _inkLight,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _costWarning() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _danger.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _danger.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, size: 18, color: _danger),
          const SizedBox(width: 8),
          Expanded(
            child: _RupeeText(
              'Proposed price is below the purchase cost${p.purchasePrice != null ? ' of ${_money(p.purchasePrice!)}' : ''}. Approving will sell at a loss.',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _danger,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Our price card (same look as the product-info price cards) ──
  //   ribbon : Offer (offer_prices) / Regular (spu_prices)
  //   row 1  : number · price · MRP (struck)
  //   row 2  : "Hyviun price" · product type · listing chip · vs recommended
  //   row 3  : validity · days left   (+ discount when any)
  //   footer : Pending | Submitted by
  Widget _offerBlock(_OfferPrice o, int index) => _ourPriceCard(
    isOffer: true,
    number: index + 1,
    decisionKey: o.offerId,
    from: o.startDate,
    to: o.endDate,
    ourPrice: o.offerPrice,
    delta: o.deltaVsRecommended,
    mrp: o.mrpPrice,
    discountAmount: o.discountPrice,
    discountPercent: o.discountPercent,
    staffName: o.staffName,
    createdAt: o.createdAt,
    isAppListing: o.isAppListing,
    isInternalListing: o.isInternalListing,
  );

  Widget _priceBlock(_SpuPrice s, int index) => _ourPriceCard(
    isOffer: false,
    number: index + 1,
    decisionKey: s.spuId,
    from: s.fromDate,
    to: s.toDate,
    ourPrice: s.nativerPrice,
    delta: s.deltaVsRecommended,
    mrp: s.marketPrice,
    discountAmount: s.discountPrice,
    discountPercent: s.discountPercent,
    staffName: s.staffName,
    createdAt: s.createdAt,
    isAppListing: s.isAppListing,
    isInternalListing: s.isInternalListing,
    priceType: s.type,
  );

  static const Color _footerShade = Color(0xFFF2F5FA);

  Widget _priceCornerRibbon(String text, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 14, 7),
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            text,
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

  /// 1, 2 … badge. Display only — the whole card handles the tap. When the
  /// price is selected the number swaps to a green tick with a bounce.
  Widget _priceNumberBadge(int n, String? key) {
    final tappable = key != null && _perPriceDecisions;
    Widget circle(bool selected) => AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? _success : _accent.withOpacity(0.12),
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? _success : _accent.withOpacity(0.35),
        ),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.elasticOut,
        switchOutCurve: Curves.easeIn,
        transitionBuilder:
            (child, anim) => ScaleTransition(scale: anim, child: child),
        child:
        selected
            ? const Icon(
          Icons.check_rounded,
          key: ValueKey('tick'),
          size: 15,
          color: Colors.white,
        )
            : Text(
          '$n',
          key: const ValueKey('num'),
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w900,
            color: _accent,
            height: 1.0,
          ),
        ),
      ),
    );
    if (!tappable) return circle(false);
    return AnimatedBuilder(
      animation: decisions,
      builder: (context, _) {
        final selected = decisions.stateOf(key!) == 'approve';
        return Padding(
          padding: const EdgeInsets.fromLTRB(0, 6, 6, 6),
          child: circle(selected),
        );
      },
    );
  }

  Widget _priceTypeBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _accent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _priceChip(
      IconData icon,
      String text, {
        required Color bg,
        required Color fg,
      }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Days left until the end date → coloured badge next to the validity.
  Widget _daysLeftBadge(String toDate) {
    final end = DateTime.tryParse(toDate.trim());
    if (end == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final endDay = DateTime.utc(end.year, end.month, end.day);
    final days = endDay.difference(today).inDays;

    late final String label;
    late final Color color;
    late final IconData icon;
    if (days < 0) {
      label = 'Expired';
      color = _inkLight;
      icon = Icons.history_rounded;
    } else if (days == 0) {
      label = 'Ends today';
      color = _danger;
      icon = Icons.schedule_rounded;
    } else {
      label = days == 1 ? '1 day left' : '$days days left';
      color = days <= 15 ? _warning : _success;
      icon = Icons.schedule_rounded;
    }
    final fg = Color.alphaBlend(Colors.black.withOpacity(0.35), color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  /// One half of the footer (icon circle + title + optional name + time).
  Widget _priceStamp({
    required IconData icon,
    required String title,
    required Color color,
    String name = '',
    String when = '',
  }) {
    final who = name.trim();
    final at = when.trim().isEmpty ? '' : _submitStamp(when);
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: color.withOpacity(0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: who.isEmpty ? title : '$title : ',
                      style: TextStyle(
                        fontSize: who.isEmpty ? 12.5 : 11.5,
                        fontWeight:
                        who.isEmpty ? FontWeight.w800 : FontWeight.w600,
                        color: who.isEmpty ? color : _inkLight,
                      ),
                    ),
                    if (who.isNotEmpty)
                      TextSpan(
                        text: who,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (at.isNotEmpty)
                Text(
                  at,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: _inkLighter,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _ourPriceCard({
    required bool isOffer,
    required int number,
    String? decisionKey,
    required String from,
    required String to,
    required double ourPrice,
    required double? delta,
    required double mrp,
    double discountAmount = 0,
    double discountPercent = 0,
    String staffName = '',
    String createdAt = '',
    bool isAppListing = false,
    bool isInternalListing = false,
    String priceType = '',
  }) {
    final priceColor = isOffer ? _danger : _success;
    final listing = <String>[
      if (isAppListing) 'App',
      if (isInternalListing) 'Internal',
    ];
    // Per-price type (e.g. Live / Regular); fall back to the product type.
    final type = priceType.trim().isNotEmpty ? priceType.trim() : p.type.trim();
    final tappable = decisionKey != null && _perPriceDecisions;

    Widget buildCard(bool selected, {bool pressed = false}) {
      // Selectable price that is still waiting for a tap → dashed amber outline.
      final needsSelect = tappable && !selected;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          // Light green wash once selected.
          color:
          selected
              ? Color.alphaBlend(_success.withOpacity(0.07), _white)
              : _white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            // Solid green when selected; dashed amber (painted below) while
            // waiting; plain grey for cards that can't be selected.
            color:
            selected
                ? _success
                : (needsSelect
                ? Colors.transparent
                : const Color(0xFFCBD2DF)),
            width: selected ? 2.2 : 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.10),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: needsSelect ? 1.0 : 0.0),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          builder:
              (context, t, child) => CustomPaint(
            foregroundPainter: _DashedBorderPainter(
              // amber → green tint while the finger is down
              color: Color.lerp(
                _warning,
                _success,
                pressed ? 0.6 : 0.0,
              )!.withOpacity(0.9 * t),
              radius: 23,
              strokeWidth: pressed ? 2.4 : 1.8,
            ),
            child: child,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Row 1 : number / tick badge + price + MRP
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _priceNumberBadge(number, decisionKey),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  _RupeeText(
                                    _money(ourPrice),
                                    style: TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w900,
                                      color: priceColor,
                                      height: 1.05,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'MRP',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: _inkLight,
                                            decoration:
                                            TextDecoration.lineThrough,
                                            decorationColor: _inkLight,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: _RupeeText(
                                            _money(mrp),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: _inkLight,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        // Row 2 : title + type + listing (+ vs recommended)
                        Padding(
                          padding: const EdgeInsets.only(left: 34),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text(
                                'Hyviun price',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: _inkLight,
                                ),
                              ),
                              if (type.isNotEmpty) _priceTypeBadge(type),
                              listing.isEmpty
                                  ? _priceChip(
                                Icons.inventory_2_outlined,
                                'List: None',
                                bg: const Color(0xFFF0F3F3),
                                fg: _inkLight,
                              )
                                  : _priceChip(
                                Icons.inventory_2_outlined,
                                'List: ${listing.join(', ')}',
                                bg: const Color(0xFFFFF0D6),
                                fg: const Color(0xFFB45309),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Row 3 : validity + days left
                        Padding(
                          padding: const EdgeInsets.only(left: 34),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _priceChip(
                                Icons.calendar_today_outlined,
                                '${_prettyDate(from)} → ${_prettyDate(to)}',
                                bg: const Color(0xFFF0F3F3),
                                fg: _ink,
                              ),
                              _daysLeftBadge(to),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child:
                    isOffer
                        ? _priceCornerRibbon(
                      'Offer',
                      _danger,
                      Icons.local_fire_department_rounded,
                    )
                        : _priceCornerRibbon(
                      type.isNotEmpty ? type : 'Regular',
                      _success,
                      Icons.sell_outlined,
                    ),
                  ),
                ],
              ),
              const _DashedLine(),
              // Footer : pending | submitted by
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Container(
                        color: _footerShade,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        child: _priceStamp(
                          icon: Icons.hourglass_top_rounded,
                          title: 'Pending',
                          color: _warning,
                        ),
                      ),
                    ),
                    Container(width: 1.5, color: Colors.white),
                    Expanded(
                      child: Container(
                        color: _footerShade,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        child: _priceStamp(
                          icon: Icons.person_rounded,
                          title: 'Sub',
                          color: _inkLight,
                          name: staffName,
                          when: createdAt,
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
    }

    // Tapping anywhere on the card toggles its selection (same as the badge).
    if (!tappable) return buildCard(false);
    return AnimatedBuilder(
      animation: decisions,
      builder: (context, _) {
        final k = decisionKey!;
        final selected = decisions.stateOf(k) == 'approve';
        return _PressScale(
          onTap: () {
            HapticFeedback.selectionClick();
            if (selected) {
              decisions.clear(k);
            } else {
              decisions.approve(k);
            }
          },
          builder: (pressed) => buildCard(selected, pressed: pressed),
        );
      },
    );
  }

  Widget _listingBadge(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: _success.withOpacity(0.12),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _success.withOpacity(0.35)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.check_circle_rounded, size: 11, color: _success),
        const SizedBox(width: 3),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: _success,
          ),
        ),
      ],
    ),
  );

  /// Plain text (no box): ↓ ₹ 47 vs recommended
  Widget _deltaText(double delta) {
    final isNeg = delta < 0;
    final c = isNeg ? _danger : _success;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isNeg ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
          size: 12,
          color: c,
        ),
        const SizedBox(width: 2),
        _RupeeText(
          _money(delta.abs()),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: c,
          ),
        ),
        const SizedBox(width: 5),
        const Text(
          'vs recommended',
          style: TextStyle(fontSize: 10, color: _inkLighter),
        ),
      ],
    );
  }

  // ── Purchase cost + recommended price ──
  Widget _costSection() {
    final note =
    !p.costComplete
        ? (p.costReason.isNotEmpty
        ? p.costReason
        : 'Purchase cost is incomplete')
        : '';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _costItem(
                  'Purchase cost',
                  _moneyOrDash(p.purchasePrice),
                ),
              ),
              Expanded(
                child: _costItem(
                  'Recommended (${p.marginPercent.toStringAsFixed(0)}% margin)',
                  _moneyOrDash(p.recommendedPrice),
                ),
              ),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: _warning,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    note,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: _warning,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // COMBO — overview + child product cards (new & existing)
  // ───────────────────────────────────────────────────────────────────────
  List<Widget> _comboSections({bool overview = true}) {
    final spu = p.proposedSpu.isNotEmpty ? p.proposedSpu.first : null;
    return [
      if (overview) ...[
        _sectionTitle('Combo overview'),
        _detailCard([
          [
            MapEntry('Combo name', p.productName),
            MapEntry('Display name', p.displayName),
          ],
          [
            MapEntry('Category', p.categoryName),
            MapEntry('Items in combo', '${p.children.length}'),
          ],
          [
            MapEntry('Combo qty', '${_qtyText(p.productQty)} ${p.unit}'.trim()),
            MapEntry(
              'Validity',
              spu == null || spu.fromDate.isEmpty
                  ? ''
                  : '${_prettyDate(spu.fromDate)} → ${_prettyDate(spu.toDate)}',
            ),
          ],
          [
            MapEntry('Total purchase cost', _moneyOrDash(p.purchasePrice)),
            MapEntry(
              'Recommended (${p.marginPercent.toStringAsFixed(0)}%)',
              _moneyOrDash(p.recommendedPrice),
            ),
          ],
        ]),
      ],
      if (p.children.isNotEmpty) ...[_comboTitle(), _comboChildren()],
    ];
  }

  // ── "2 COMBO PRODUCTS · Total purchase cost ₹180" ──
  Widget _comboTitle() {
    final total =
        p.purchasePrice ??
            p.children.fold<double>(0, (a, c) => a + c.purchasePrice);
    final n = p.children.length;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$n COMBO PRODUCT${n == 1 ? '' : 'S'}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: _inkLight,
                letterSpacing: 0.6,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: _RupeeText(
              'Purchase cost ${_money(total)}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: _accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Combo child products: one card each (name on top, 3 stat columns) ──
  Widget _comboChildren() {
    Widget stat(String label, String value, {bool bold = false}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              color: _inkLight,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          _RupeeText(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: _ink,
            ),
          ),
        ],
      ),
    );

    return Column(
      children: [
        for (int i = 0; i < p.children.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const _DefaultProductIcon(size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        p.children[i].name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                    ),
                    _pillWidget('#${i + 1}', _accentDeep),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1, color: _border),
                const SizedBox(height: 10),
                Row(
                  children: [
                    stat('Qty', _qtyText(p.children[i].qty)),
                    stat('Unit price', _money(p.children[i].unitPrice)),
                    stat(
                      'Purchase cost',
                      _money(p.children[i].purchasePrice),
                      bold: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (!p.costComplete)
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Text(
              'Some purchase prices are missing',
              style: TextStyle(fontSize: 11, color: _danger),
            ),
          ),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // NEW LIVE — product details card
  // ───────────────────────────────────────────────────────────────────────
  List<Widget> _newLiveSections() {
    final spu = p.proposedSpu.isNotEmpty ? p.proposedSpu.first : null;
    final offer = p.proposedOffers.isNotEmpty ? p.proposedOffers.first : null;
    final qsName =
    (spu != null && spu.qsProductName.isNotEmpty)
        ? spu.qsProductName
        : (offer?.qsProductName ?? '');
    final qsUnit = spu?.qsUnit ?? offer?.qsUnit ?? '';
    return [
      _sectionTitle('Product details'),
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _accentDeep.withOpacity(0.07),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(14),
                ),
              ),
              child: Row(
                children: [
                  const _DefaultProductIcon(size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.productName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        if (p.area.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.location_on_outlined,
                                  size: 12,
                                  color: _inkLight,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  p.area,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: _inkLight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  _pillWidget(
                    p.preorder ? 'Pre-order' : 'No pre-order',
                    p.preorder ? _success : _inkLight,
                    icon:
                    p.preorder
                        ? Icons.event_available_rounded
                        : Icons.event_busy_rounded,
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: _border),
            _kvRows([
              [
                MapEntry('Product name', p.productName),
                MapEntry('Display name', p.displayName),
              ],
              [
                MapEntry('Alias name', p.aliasName),
                MapEntry('Tamil name', p.tamilName),
              ],
              [MapEntry('Description', p.description)],
              [MapEntry('Area', p.area), MapEntry('QS product name', qsName)],
              [
                MapEntry(
                  'Product qty / unit',
                  '${_qtyText(p.productQty)} ${p.unit}'.trim(),
                ),
                MapEntry(
                  'QS qty / unit',
                  '${_qtyText(p.qsQty)} $qsUnit'.trim(),
                ),
              ],
            ]),
          ],
        ),
      ),
    ];
  }

  // ───────────────────────────────────────────────────────────────────────
  // NEW COMBO — combo details + each combo product
  // ───────────────────────────────────────────────────────────────────────
  List<Widget> _newComboSections() {
    final n = p.comboProducts.length;
    return [
      _sectionTitle('Combo details'),
      _comboDetailsCard(),
      _comboLimitChips(),
      Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$n COMBO PRODUCT${n == 1 ? '' : 'S'}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: _inkLight,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            _pillWidget(
              'Combo_Product',
              _accentDeep,
              icon: Icons.layers_rounded,
            ),
          ],
        ),
      ),
      if (p.comboProducts.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'No combo products found',
            style: TextStyle(fontSize: 12, color: _inkLight),
          ),
        ),
      for (int i = 0; i < p.comboProducts.length; i++)
        _comboProductCard(i, p.comboProducts[i]),
    ];
  }

  Widget _comboDetailsCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _accentDeep.withOpacity(0.07),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                const _DefaultProductIcon(size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.productName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      if (p.categoryName.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            p.categoryName,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _inkLight,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                _pillWidget(
                  p.preorder ? 'Pre-order' : 'No pre-order',
                  p.preorder ? _success : _inkLight,
                  icon:
                  p.preorder
                      ? Icons.event_available_rounded
                      : Icons.event_busy_rounded,
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          _kvRows([
            [
              MapEntry('Product name', p.productName),
              MapEntry('Display name', p.displayName),
            ],
            [
              MapEntry('Alias name', p.aliasName),
              MapEntry('Tamil name', p.tamilName),
            ],
            [MapEntry('Category', p.categoryName), MapEntry('Area', p.area)],
            [MapEntry('Description', p.description)],
          ]),
        ],
      ),
    );
  }

  // Product price limit / buffer price / combo price as highlighted tiles.
  Widget _comboLimitChips() {
    Widget tile(String label, double? v, IconData icon, Color color) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: color.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withOpacity(0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 13, color: color),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _RupeeText(
                  _moneyOrDash(v),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),
        );
    return Row(
      children: [
        tile(
          'Price limit',
          p.productPriceLimit,
          Icons.vertical_align_top_rounded,
          _accent,
        ),
        const SizedBox(width: 8),
        tile('Buffer price', p.bufferPrice, Icons.shield_outlined, _warning),
        const SizedBox(width: 8),
        tile('Combo price', p.comboPrice, Icons.sell_rounded, _success),
      ],
    );
  }

  // Plain key/value rows (no outer border) used inside custom cards.
  Widget _kvRows(List<List<MapEntry<String, String>>> rows) {
    return Column(
      children: [
        for (int i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: _border),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int j = 0; j < rows[i].length; j++) ...[
                  if (j > 0) const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rows[i][j].key,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: _inkLight,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        _RupeeText(
                          rows[i][j].value.trim().isEmpty
                              ? '—'
                              : rows[i][j].value,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _ink,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _comboProductCard(int i, _ComboProduct c) {
    final mw = c.maxWeightLimit;
    Widget priceTile(String label, double? v, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            _RupeeText(
              _moneyOrDash(v),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Row(
              children: [
                const _DefaultProductIcon(size: 32),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.productName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      Text(
                        '${c.categoryName}${c.area.isEmpty ? '' : ' · ${c.area}'}',
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                      ),
                    ],
                  ),
                ),
                _pillWidget('#${i + 1}', _accentDeep),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          _kvRows([
            [
              MapEntry('Display name', c.displayName),
              MapEntry('Alias name', c.aliasName),
            ],
            [
              MapEntry('Tamil name', c.tamilName),
              MapEntry('Description', c.description),
            ],
            [
              MapEntry(
                'Product qty',
                '${_qtyText(c.productQty)} ${c.unit}'.trim(),
              ),
              MapEntry('Max weight limit', mw == null ? '' : _qtyText(mw)),
            ],
            [
              MapEntry('QS product name', c.qsProductName),
              MapEntry('QS qty', '${_qtyText(c.qsQty)} ${c.qsUnit}'.trim()),
            ],
          ]),
          const Divider(height: 1, color: _border),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                priceTile('Market price', c.marketPrice, _accent),
                const SizedBox(width: 8),
                priceTile('PMN price', c.pmnPrice, _warning),
                const SizedBox(width: 8),
                priceTile('Nativer price', c.nativerPrice, _success),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Combo update: structured before / after ──
  /// Any combo_settings entry whose value is a list/map blob (children etc.)
  bool _isStructuredComboChange(_FieldChange c) =>
      c.previousRaw is List ||
          c.currentRaw is List ||
          c.previousRaw is Map ||
          c.currentRaw is Map;

  String _comboItemKey(Map m) =>
      (m['product_id'] ?? m['child_product_id'] ?? m['product_name'] ?? '')
          .toString();

  String _comboItemName(Map m) =>
      (m['product_name'] ?? m['display_name'] ?? m['name'] ?? _comboItemKey(m))
          .toString();

  String _comboItemVal(Map m, String key) {
    final v = m[key];
    if (v == null) return '';
    if (key == 'product_qty' || key == 'qty' || key == 'quantity') {
      return '${_qtyText(_num(v))} ${m['unit'] ?? ''}'.trim();
    }
    if (key == 'qs_qty') {
      return '${_qtyText(_num(v))} ${m['qs_unit'] ?? ''}'.trim();
    }
    if (v is num) return _qtyText(v);
    return v.toString();
  }

  List<Widget> _comboStructuredChanges() {
    final out = <Widget>[];
    for (final c in p.comboSettings) {
      if (!_isStructuredComboChange(c)) continue;
      if (c.previousRaw is! List && c.currentRaw is! List) continue;
      Map<String, Map> toMap(dynamic raw) {
        final o = <String, Map>{};
        if (raw is List) {
          for (final e in raw) {
            if (e is Map)
              o[_comboItemKey(e).isEmpty ? '${o.length}' : _comboItemKey(e)] =
                  e;
          }
        }
        return o;
      }

      final prev = toMap(c.previousRaw);
      final cur = toMap(c.currentRaw);
      final ids = <String>[
        ...cur.keys,
        ...prev.keys.where((k) => !cur.containsKey(k)),
      ];
      const specs = <List<String>>[
        ['product_qty', 'Qty'],
        ['qty', 'Qty'],
        ['quantity', 'Qty'],
        ['qs_qty', 'QS qty'],
        ['unit_price', 'Unit price'],
        ['price', 'Price'],
      ];
      final groups = <Widget>[];
      for (final id in ids) {
        final a = prev[id] ?? const {};
        final b = cur[id] ?? const {};
        final rows = <MapEntry<bool, _FieldChange>>[];
        final seen = <String>{};
        for (final sp in specs) {
          if (!seen.add(sp[1])) continue;
          final key = sp[0];
          if (!a.containsKey(key) && !b.containsKey(key)) {
            seen.remove(sp[1]);
            continue;
          }
          final before = a.isEmpty ? '' : _comboItemVal(a, key);
          final after = b.isEmpty ? '' : _comboItemVal(b, key);
          if (before != after) {
            rows.add(MapEntry(false, _FieldChange(sp[1], before, after)));
          }
        }
        final added = a.isEmpty, removed = b.isEmpty;
        if (rows.isEmpty && !added && !removed) continue;
        if (rows.isEmpty) {
          final m = added ? b : a;
          rows.add(
            MapEntry(
              false,
              _FieldChange(
                'Qty',
                added ? '' : _comboItemVal(m, 'product_qty'),
                added ? _comboItemVal(m, 'product_qty') : '',
              ),
            ),
          );
        }
        groups.add(
          _changeGroup(
            _comboItemName(b.isNotEmpty ? b : a),
            added ? 'Added' : (removed ? 'Removed' : null),
            _editsTable(rows),
          ),
        );
      }
      if (groups.isNotEmpty) {
        out.add(_sectionTitle('Combo product changes'));
        out.addAll(groups);
      }
    }
    return out;
  }

  Widget _costItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: _inkLight,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        _RupeeText(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
      ],
    );
  }

  // ── Audio helpers for the Before / After table ──
  static bool _isAudioField(String f) => f.toLowerCase().contains('audio');

  /// Backend sends audio as a JSON-encoded string ("[\"https://..mp3\"]"),
  /// sometimes as a real list, sometimes as a single URL. Handle all three.
  static List<String> _audioUrls(dynamic raw, String text) {
    List<String> clean(Iterable it) =>
        it.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    if (raw is List) return clean(raw);
    final t = (raw?.toString() ?? text).trim();
    if (t.isEmpty) return const [];
    try {
      final d = jsonDecode(t);
      if (d is List) return clean(d);
      if (d is String && d.isNotEmpty) return [d];
    } catch (_) {}
    return t.startsWith('http') ? [t] : const [];
  }

  Widget _audioCell(_FieldChange c, {required bool before}) {
    final mine = _audioUrls(
      before ? c.previousRaw : c.currentRaw,
      before ? c.previous : c.current,
    );
    final other = _audioUrls(
      before ? c.currentRaw : c.previousRaw,
      before ? c.current : c.previous,
    );
    if (mine.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Text('—', style: TextStyle(fontSize: 12, color: _inkLight)),
      );
    }
    final color = before ? _danger : _success;
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < mine.length; i++)
            _AudioPlayTile(
              url: mine[i],
              compact: true,
              color: color,
              label:
              'Audio ${i + 1}'
                  '${other.contains(mine[i]) ? '' : (before ? ' · removed' : ' · new')}',
            ),
        ],
      ),
    );
  }

  // ── Package: pricing + one before / after table per package product ──
  List<Widget> _packageEditTables() {
    final pk = p.package;
    if (pk == null) return const [];

    MapEntry<bool, _FieldChange> row(
        String field,
        String? value, {
          bool money = false,
        }) {
      final v = (value ?? '').trim();
      return MapEntry(
        money,
        _FieldChange(field, '', v == 'null' ? '' : v, null, v),
      );
    }

    bool has(MapEntry<bool, _FieldChange> e) =>
        e.value.current.trim().isNotEmpty;
    String q(double? v) => v == null ? '' : _qtyText(v);
    String qtyU(double v, String u) => '${_qtyText(v)} $u'.trim();

    final out = <Widget>[];

    // Package settings / pricing
    final settings =
    <MapEntry<bool, _FieldChange>>[
      row(
        'package_duration',
        pk.packageDuration.isEmpty ? '' : '${pk.packageDuration} days',
      ),
      row('milk_category', pk.milkCategory),
      row('product_price_limit', pk.productPriceLimit, money: true),
      row('buffer', pk.buffer, money: true),
      row('package_price', pk.packagePrice, money: true),
    ].where(has).toList();
    if (settings.isNotEmpty) {
      out.add(_sectionTitle('Package pricing'));
      out.add(_editsTable(settings));
    }

    // Each package product
    final n = pk.packageProducts.length;
    out.add(_sectionTitle('Package products ($n)'));
    if (n == 0) {
      out.add(
        const Text(
          'No package products found',
          style: TextStyle(fontSize: 12, color: _inkLight),
        ),
      );
    }
    for (int i = 0; i < n; i++) {
      final c = pk.packageProducts[i];
      // purchase info comes from purchase_cost.children (matched by id)
      _ChildCost? cost;
      for (final ch in p.children) {
        if (ch.productId == c.productId) cost = ch;
      }
      final unitP = cost != null && cost.unitPrice > 0 ? cost.unitPrice : null;
      final purP =
      cost != null && cost.purchasePrice > 0 ? cost.purchasePrice : null;

      final rows =
      <MapEntry<bool, _FieldChange>>[
        row('product_name', c.productName),
        row('display_name', c.displayName),
        row('alias_name', c.aliasName),
        row('tamil_name', c.tamilName),
        row('category_name', c.categoryName),
        row('area', c.area),
        row('description', c.description),
        row('product_qty', qtyU(c.productQty, c.unit)),
        row('qs_product_name', c.qsProductName),
        row('qs_qty', qtyU(c.qsQty, c.qsUnit)),
        row('delivery_rule', c.deliveryRule),
        row('allowed_weekdays', c.allowedWeekdays.join(', ')),
        row('total_qty', c.totalQty > 0 ? q(c.totalQty) : ''),
        row('fixed_per_delivery_qty', q(c.fixedPerDeliveryQty)),
        row('rounding_unit', q(c.roundingUnit)),
        row('min_delivery_qty', q(c.minDeliveryQty)),
        row('max_weight_limit', q(c.maxWeightLimit)),
        row('purchase_unit_price', unitP?.toString(), money: true),
        row('purchase_price', purP?.toString(), money: true),
        row('purchase_bill_date', cost?.billDate),
      ].where(has).toList();

      final name =
      c.displayName.trim().isNotEmpty ? c.displayName : c.productName;
      out.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 16, bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '#${i + 1}  $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              if (p.isNewProduct) _newBadge(),
            ],
          ),
        ),
      );
      out.add(_editsTable(rows));
    }
    return out;
  }

  // ── Combo: pricing limits + one before / after table per combo product ──
  List<Widget> _comboEditTables() {
    // NEW combo → Before is "—". UPDATE combo → Before is never "—".
    final isNew = p.isNewProduct;

    MapEntry<bool, _FieldChange> row(
        String field,
        String? previous,
        String? value, {
          bool money = false,
        }) {
      String clean(String? x) {
        final v = (x ?? '').trim();
        return v == 'null' ? '' : v;
      }

      return MapEntry(
        money,
        _FieldChange(field, clean(previous), clean(value)),
      );
    }

    String num2(double? v) => v == null ? '' : _qtyText(v);
    String qty(double q, String u) => '${_qtyText(q)} $u'.trim();

    Map<String, String> values(_ComboProduct c) => {
      'product_name': c.productName,
      'display_name': c.displayName,
      'alias_name': c.aliasName,
      'tamil_name': c.tamilName,
      'category_name': c.categoryName,
      'area': c.area,
      'description': c.description,
      'product_qty': qty(c.productQty, c.unit),
      'qs_product_name': c.qsProductName,
      'qs_qty': qty(c.qsQty, c.qsUnit),
      'max_weight_limit': num2(c.maxWeightLimit),
      'market_price': c.marketPrice?.toString() ?? '',
      'pmn_price': c.pmnPrice?.toString() ?? '',
      'nativer_price': c.nativerPrice?.toString() ?? '',
      'purchase_unit_price': c.unitPrice?.toString() ?? '',
      'purchase_price': c.purchasePrice?.toString() ?? '',
      'purchase_bill_date': c.billDate,
    };
    const moneyFields = {
      'market_price',
      'pmn_price',
      'nativer_price',
      'purchase_unit_price',
      'purchase_price',
    };

    final out = <Widget>[];

    // Combo pricing (combo_index)
    MapEntry<bool, _FieldChange> priceRow(String field, double? value) {
      final current = value?.toString() ?? '';
      var previous = isNew ? '' : current;
      if (!isNew) {
        final changed = p.comboSettings.where((c) => c.field == field);
        if (changed.isNotEmpty) {
          final old = changed.first.previous;
          previous = old.isEmpty ? 'Not set' : old;
        } else if (p.combosChanged && p.comboSettings.isEmpty) {
          previous = 'Not sent';
        }
      }
      return row(field, previous, current, money: true);
    }

    final pricing =
    <MapEntry<bool, _FieldChange>>[
      priceRow('product_price_limit', p.productPriceLimit),
      priceRow('buffer_price', p.bufferPrice),
      priceRow('combo_price', p.comboPrice),
    ]
        .where(
          (e) =>
      e.value.current.isNotEmpty &&
          (isNew || e.value.previous != e.value.current),
    )
        .toList();
    if (pricing.isNotEmpty) {
      out.add(_sectionTitle('Combo pricing'));
      out.add(_editsTable(pricing));
    }

    // NEW combo: every product. UPDATE: only changed, added and removed ones.
    final current = [
      for (final c in p.comboProducts)
        if (isNew || c.changeType != 'unchanged') c,
    ];
    final children = <_ComboProduct>[...current, ...p.removedComboProducts];
    final n = current.length;
    if (!isNew && children.isEmpty) return out;
    out.add(
      _sectionTitle(
        isNew
            ? 'Combo products ($n)'
            : 'Combo product changes (${children.length})',
      ),
    );
    if (children.isEmpty) {
      out.add(
        const Text(
          'No combo products found',
          style: TextStyle(fontSize: 12, color: _inkLight),
        ),
      );
    }
    for (int i = 0; i < children.length; i++) {
      final c = children[i];
      final removed = i >= n;
      final added = !removed && !isNew && c.changeType == 'added';
      final latest = values(c);
      final old = c.previous == null ? null : values(c.previous!);

      final rows = <MapEntry<bool, _FieldChange>>[];
      for (final field in latest.keys) {
        final now = latest[field]!;
        String before;
        var after = now;
        if (removed) {
          before = old?[field] ?? now;
          after = '';
        } else if (isNew || added) {
          before = '';
        } else if (c.changeType == 'unchanged') {
          before = now;
        } else if (old != null) {
          before = old[field]!;
          if (before.isEmpty && now.isNotEmpty) before = 'Not set';
        } else {
          // Changed, but the API sent no old values: don't pretend they match.
          before = 'Not sent';
        }
        final hasValue =
        removed
            ? before.isNotEmpty
            : now.isNotEmpty || (old?[field] ?? '').isNotEmpty;
        // A changed product lists only the fields that differ.
        final same = !isNew && !added && !removed && before == after;
        if (hasValue && !same) {
          rows.add(
            row(field, before, after, money: moneyFields.contains(field)),
          );
        }
      }

      final name =
      c.displayName.trim().isNotEmpty ? c.displayName : c.productName;
      final tag = removed ? 'Removed' : (added ? 'Added' : null);
      out.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 16, bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '#${i + 1}  $name${tag == null ? '' : ' · $tag'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              if (isNew) _newBadge(),
            ],
          ),
        ),
      );
      out.add(_editsTable(rows));
    }
    return out;
  }

  // ── Before / after table: Field | Before | After ──
  Widget _editsTable(List<MapEntry<bool, _FieldChange>> edits) {
    const flagFields = {
      'is_app_listing',
      'is_internal_listing',
      'hide',
      'active',
      'velon_listing',
    };
    String fmt(String v, bool isMoney, String field) {
      if (v.trim().isEmpty) return '—';
      // preorder: 0 → In Stock Listing, 1 → Stock Dependent Listing,
      //           2 → Stock Independent Listing
      if (field.toLowerCase() == 'preorder') {
        switch (v.trim()) {
          case '0':
            return 'In Stock Listing';
          case '1':
            return 'Stock Dependent Listing';
          case '2':
            return 'Stock Independent Listing';
        }
        return v;
      }
      if (flagFields.contains(field.toLowerCase())) {
        final t = v.trim().toLowerCase();
        if (t == '1' || t == 'true') return 'Yes';
        if (t == '0' || t == 'false') return 'No';
      }
      // price_range arrives as a JSON string: {"min_price":55,"max_price":95}
      final t = v.trim();
      if (field.toLowerCase() == 'price_range' || t.startsWith('{')) {
        try {
          final d = jsonDecode(t);
          if (d is Map &&
              (d.containsKey('min_price') || d.containsKey('max_price'))) {
            final mn = _numOrNull(d['min_price']);
            final mx = _numOrNull(d['max_price']);
            if (mn == null && mx == null) return '—';
            return '${_moneyOrDash(mn)} – ${_moneyOrDash(mx)}';
          }
        } catch (_) {}
      }
      final n = double.tryParse(v);
      return isMoney && n != null ? _money(n) : v;
    }

    Widget cell(
        String text, {
          Color color = _ink,
          FontWeight weight = FontWeight.w500,
          double size = 12,
        }) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: _RupeeText(
          text,
          style: TextStyle(
            fontSize: size,
            fontWeight: weight,
            color: color,
            height: 1.35,
          ),
        ),
      );
    }

    TableRow headerRow() => TableRow(
      decoration: const BoxDecoration(color: _surface),
      children: [
        cell('Field', color: _inkLight, weight: FontWeight.w800, size: 11.5),
        cell('Before', color: _danger, weight: FontWeight.w800, size: 11.5),
        cell('After', color: _success, weight: FontWeight.w800, size: 11.5),
      ],
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Table(
        border: TableBorder.all(
          color: _border,
          borderRadius: BorderRadius.circular(12),
        ),
        columnWidths: const {
          0: FlexColumnWidth(2.2),
          1: FlexColumnWidth(3),
          2: FlexColumnWidth(3),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.top,
        children: [
          headerRow(),
          for (final e in edits)
            if (_isAudioField(e.value.field))
              TableRow(
                children: [
                  cell(_prettyField(e.value.field), weight: FontWeight.w700),
                  _audioCell(e.value, before: true),
                  _audioCell(e.value, before: false),
                ],
              )
            else
              TableRow(
                children: [
                  cell(_prettyField(e.value.field), weight: FontWeight.w700),
                  cell(
                    fmt(e.value.previous, e.key, e.value.field),
                    color: _danger,
                  ),
                  cell(
                    fmt(e.value.current, e.key, e.value.field),
                    color: _success,
                    weight: FontWeight.w600,
                  ),
                ],
              ),
        ],
      ),
    );
  }

  // ── Bottom action bar ──
  // ── Per-price ✓ / ✗ ──
  Widget _priceHeader(String title, List<String> tags, {String? key}) {
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 4, left: 2),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final t in tags)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      t,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: _inkLight,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (key != null && _perPriceDecisions) _priceDecisionIcons(key),
        ],
      ),
    );
  }

  Widget _decisionIcon(
      IconData icon,
      Color color, {
        required bool selected,
        required String tooltip,
        required VoidCallback onTap,
      }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: selected ? color : _white,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: selected ? color : _border),
          ),
          child: Icon(icon, size: 17, color: selected ? _white : _inkLighter),
        ),
      ),
    );
  }

  /// Two small icon buttons: ✓ approve, ✗ reject (asks for a reason).
  Widget _priceDecisionIcons(String key) {
    return AnimatedBuilder(
      animation: decisions,
      builder: (context, _) {
        final state = decisions.stateOf(key);
        final rejecting = state == 'reject';
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _decisionIcon(
              Icons.check_rounded,
              _success,
              selected: state == 'approve',
              tooltip: 'Approve price',
              onTap: () {
                HapticFeedback.selectionClick();
                decisions.approve(key);
              },
            ),
            const SizedBox(width: 6),
            _decisionIcon(
              Icons.close_rounded,
              _danger,
              selected: rejecting,
              tooltip: 'Reject price',
              onTap: () => _rejectPrice(context, key),
            ),
          ],
        );
      },
    );
  }

  Future<void> _rejectPrice(BuildContext context, String key) async {
    HapticFeedback.selectionClick();
    final r = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PriceRejectSheet(initial: decisions.reasonOf(key)),
    );
    if (r != null && r.trim().isNotEmpty) decisions.reject(key, r.trim());
  }

  /// Shows the reason under a rejected price (tap to edit).
  Widget _rejectedNote(String key) {
    if (!_perPriceDecisions) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: decisions,
      builder: (context, _) {
        if (decisions.actionOf(key) != 'reject') {
          return const SizedBox(height: 2);
        }
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _rejectPrice(context, key),
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _danger.withOpacity(0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(Icons.cancel_rounded, size: 15, color: _danger),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Rejected: ${decisions.reasonOf(key)}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _danger,
                      height: 1.3,
                    ),
                  ),
                ),
                const Icon(Icons.edit_rounded, size: 14, color: _danger),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Strip pinned above the bottom bar: "1 of 3 prices selected" + progress.
  /// Amber while prices are waiting, turns green when all are selected.
  Widget _decisionSummary() {
    final keys = <String>[
      for (final o in p.proposedOffers) o.offerId,
      for (final sp in p.proposedSpu) sp.spuId,
    ];
    if (keys.isEmpty || !_perPriceDecisions) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: decisions,
      builder: (context, _) {
        final total = keys.length;
        final done =
            keys.where((k) => decisions.stateOf(k) == 'approve').length;
        final complete = done == total;
        final accent = complete ? _success : _warning;
        final plural = total > 1 ? 's' : '';
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          width: double.infinity,
          color: complete ? const Color(0xFFE8F8F1) : const Color(0xFFFFF7E6),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    switchInCurve: Curves.elasticOut,
                    transitionBuilder:
                        (c, a) => ScaleTransition(scale: a, child: c),
                    child: Icon(
                      complete
                          ? Icons.check_circle_rounded
                          : Icons.touch_app_rounded,
                      key: ValueKey(complete),
                      size: 17,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      complete
                          ? 'All $total price$plural selected'
                          : '$done of $total price$plural selected · tap a card to select',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
                  Text(
                    '$done/$total',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(end: total == 0 ? 0 : done / total),
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                builder:
                    (context, v, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: v,
                    minHeight: 5,
                    backgroundColor: Colors.black.withOpacity(0.07),
                    valueColor: AlwaysStoppedAnimation<Color>(accent),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _verifiedBar(BuildContext context) {
    final keys = <String>[
      for (final o in p.proposedOffers) o.offerId,
      for (final sp in p.proposedSpu) sp.spuId,
    ];
    return Container(
      decoration: const BoxDecoration(
        color: _white,
        border: Border(top: BorderSide(color: _border)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SafeArea(
        top: false,
        child: AnimatedBuilder(
          animation: decisions,
          builder: (context, _) {
            // prices exist → every one must be selected;
            // only edited fields (no prices) → always enabled.
            final ready = keys.every((k) => decisions.stateOf(k) == 'approve');
            return Row(
              children: [
                // Reject → asks for a reason, rejects the whole product
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: () => _reject(context),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Reject'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _danger,
                        side: BorderSide(color: _danger.withOpacity(0.5)),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: ready ? () => _approve(context) : null,
                      icon: const Icon(Icons.verified_rounded, size: 18),
                      label: const Text('Complete verification'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _success,
                        foregroundColor: _white,
                        disabledBackgroundColor: const Color(0xFFD1D5DB),
                        disabledForegroundColor: Colors.white,
                        elevation: 0,
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _actionBar(BuildContext context) {
    if (_perPriceDecisions) return _verifiedBar(context);
    return Container(
      decoration: const BoxDecoration(
        color: _white,
        border: Border(top: BorderSide(color: _border)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () => _reject(context),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Reject'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _danger,
                    side: BorderSide(color: _danger.withOpacity(0.5)),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () => _approve(context),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Approve'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _success,
                    foregroundColor: _white,
                    elevation: 0,
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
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
}

// ─────────────────────────────────────────────────────────────────────────────
// BOTTOM SHEETS
// ─────────────────────────────────────────────────────────────────────────────
Widget _sheetShell({required BuildContext context, required Widget child}) {
  return Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
    child: Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE4E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    ),
  );
}

/// Small sheet that asks why ONE price is being rejected.
class _PriceRejectSheet extends StatefulWidget {
  final String initial;
  const _PriceRejectSheet({this.initial = ''});

  @override
  State<_PriceRejectSheet> createState() => _PriceRejectSheetState();
}

class _PriceRejectSheetState extends State<_PriceRejectSheet> {
  static const Color _danger = Color(0xFFEF4444);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);

  late final TextEditingController _c = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final empty = _c.text.trim().isEmpty;
    return _sheetShell(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.cancel_rounded, color: _danger, size: 22),
              SizedBox(width: 10),
              Text(
                'Reject this price?',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Tell the team why this price is being rejected.',
            style: TextStyle(fontSize: 12.5, color: _inkLight),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _c,
            autofocus: true,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 14, color: _ink),
            decoration: InputDecoration(
              hintText: 'Reason (required)',
              hintStyle: const TextStyle(fontSize: 13.5, color: _inkLight),
              contentPadding: const EdgeInsets.all(12),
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
                borderSide: const BorderSide(color: _danger),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _inkLight,
                      side: const BorderSide(color: _border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed:
                    empty
                        ? null
                        : () => Navigator.pop(context, _c.text.trim()),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Reject price'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _danger,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: _danger.withOpacity(0.35),
                      disabledForegroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ApproveSheet extends StatelessWidget {
  final _PendingProduct product;
  const _ApproveSheet({required this.product});

  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _border = Color(0xFFE4E8F0);

  @override
  Widget build(BuildContext context) {
    final p = product;
    return _sheetShell(
      context: context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _success.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.check_circle_rounded, color: _success),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Approve this product?',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            p.title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            p.isCombo
                ? 'The combo and its ${p.children.length} child products will go live together.'
                : p.isPackage && p.package != null
                ? 'The package and its ${p.package!.packageProducts.length} child products will go live together.'
                : 'The proposed changes will go live for this product.',
            style: const TextStyle(fontSize: 13, color: _inkLight, height: 1.4),
          ),
          if (p.belowCost) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _danger.withOpacity(0.25)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 18, color: _danger),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This price is below the purchase cost. Are you sure?',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: _danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _inkLight,
                      side: const BorderSide(color: _border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _success,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      p.belowCost ? 'Approve anyway' : 'Yes, approve',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RejectSheet extends StatefulWidget {
  final _PendingProduct product;
  const _RejectSheet({required this.product});

  @override
  State<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<_RejectSheet> {
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);

  final TextEditingController _ctrl = TextEditingController();

  static const List<String> _quick = [
    'Price is below the recommended price',
    'Price is below purchase cost',
    'Incorrect product details',
    'Wrong date range',
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _ctrl.text.trim().isNotEmpty;
    return _sheetShell(
      context: context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _danger.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.cancel_rounded, color: _danger),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Reject product',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    Text(
                      widget.product.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: _inkLight),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Reason (required)',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final q in _quick)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _ctrl.text = q;
                      _ctrl.selection = TextSelection.collapsed(
                        offset: q.length,
                      );
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color:
                      _ctrl.text == q
                          ? _danger.withOpacity(0.12)
                          : _surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _ctrl.text == q ? _danger : _border,
                      ),
                    ),
                    child: Text(
                      q,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _ctrl.text == q ? _danger : _inkLight,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            maxLines: 3,
            maxLength: 250,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13.5, color: _ink),
            decoration: InputDecoration(
              hintText: 'Tell the submitter why this was rejected…',
              hintStyle: const TextStyle(fontSize: 13, color: _inkLight),
              filled: true,
              fillColor: _surface,
              contentPadding: const EdgeInsets.all(12),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _danger, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _inkLight,
                      side: const BorderSide(color: _border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton(
                    onPressed:
                    valid ? () => Navigator.pop(context, _ctrl.text) : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _danger,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: _danger.withOpacity(0.3),
                      disabledForegroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Reject product',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER (same pulse as ProjectionScreen, taller to fit an approval card)
// ─────────────────────────────────────────────────────────────────────────────
class _ShimmerCard extends StatefulWidget {
  const _ShimmerCard();

  @override
  State<_ShimmerCard> createState() => _ShimmerCardState();
}

class _ShimmerCardState extends State<_ShimmerCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _anim = Tween<double>(
      begin: 0.35,
      end: 0.85,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _bar(Color c, double h, {double? w}) => Container(
    height: h,
    width: w ?? double.infinity,
    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6)),
  );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        final c =
        Color.lerp(
          const Color(0xFFE4E8F0),
          const Color(0xFFF6F7FA),
          _anim.value,
        )!;
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _bar(c, 12),
                        const SizedBox(height: 8),
                        _bar(c, 10, w: 120),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _bar(c, 64),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: _bar(c, 40)),
                  const SizedBox(width: 10),
                  Expanded(flex: 2, child: _bar(c, 40)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// AUDIO PLAYER (audioplayers) — plays product_audio URLs inside the app.
// Only one clip plays at a time.
// ─────────────────────────────────────────────────────────────────────────────
/// Audio files on ni.nativer.in have no CORS headers, so the browser blocks
/// them. They are streamed through this PHP proxy instead.
const String _kAudioProxy =
    'https://ni.nativer.in/ac/gamma/crista/api/Product/audio_proxy.php';

String _audioProxyUrl(String url) =>
    url.startsWith(_kAudioProxy)
        ? url
        : '$_kAudioProxy?url=${Uri.encodeQueryComponent(url)}';

class _AudioHub {
  static final ValueNotifier<String?> active = ValueNotifier<String?>(null);
}

class _AudioPlayTile extends StatefulWidget {
  final String url;
  final String label;
  final bool compact;
  final Color color;
  const _AudioPlayTile({
    required this.url,
    required this.label,
    this.compact = false,
    this.color = const Color(0xFF3B6FFF),
  });

  @override
  State<_AudioPlayTile> createState() => _AudioPlayTileState();
}

class _AudioPlayTileState extends State<_AudioPlayTile> {
  late final String _id = identityHashCode(this).toString();
  AudioPlayer? _player;
  final List<StreamSubscription> _subs = [];
  PlayerState _state = PlayerState.stopped;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _AudioHub.active.addListener(_onHub);
  }

  void _onHub() {
    if (_AudioHub.active.value != _id && _state == PlayerState.playing) {
      _player?.pause();
    }
  }

  AudioPlayer _ensure() {
    var pl = _player;
    if (pl != null) return pl;
    pl = _player = AudioPlayer();
    _subs.addAll([
      pl.onPlayerStateChanged.listen((s) {
        if (mounted) setState(() => _state = s);
      }),
      pl.onPositionChanged.listen((d) {
        if (mounted) setState(() => _pos = d);
      }),
      pl.onDurationChanged.listen((d) {
        if (mounted) setState(() => _dur = d);
      }),
      pl.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _pos = Duration.zero);
      }),
    ]);
    return pl;
  }

  Future<void> _toggle() async {
    HapticFeedback.selectionClick();
    try {
      if (_state == PlayerState.playing) {
        await _player?.pause();
        return;
      }
      final pl = _ensure();
      _AudioHub.active.value = _id;
      setState(() => _loading = true);
      if (_state == PlayerState.paused) {
        await pl.resume();
      } else {
        try {
          await pl.play(UrlSource(_audioProxyUrl(widget.url)));
        } catch (_) {
          // Proxy unreachable → try the direct link (works on mobile).
          await pl.play(UrlSource(widget.url));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text("Couldn't play this audio"),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(1, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _AudioHub.active.removeListener(_onHub);
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playing = _state == PlayerState.playing;
    final c = widget.color;
    final total = _dur.inMilliseconds;
    final progress =
    total <= 0 ? 0.0 : (_pos.inMilliseconds / total).clamp(0.0, 1.0);

    final button = GestureDetector(
      onTap: _toggle,
      child: Container(
        width: widget.compact ? 28 : 34,
        height: widget.compact ? 28 : 34,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        child:
        _loading
            ? const Padding(
          padding: EdgeInsets.all(8),
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white,
          ),
        )
            : Icon(
          playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
          color: Colors.white,
          size: widget.compact ? 18 : 22,
        ),
      ),
    );

    if (widget.compact) {
      return Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: c.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            button,
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: c,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                      backgroundColor: c.withOpacity(0.15),
                      valueColor: AlwaysStoppedAnimation(c),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 4),
      decoration: BoxDecoration(
        color: const Color(0xFFEAEEFF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              button,
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c,
                  ),
                ),
              ),
              Text(
                '${_fmt(_pos)} / ${_fmt(_dur)}',
                style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: SliderComponentShape.noOverlay,
              activeTrackColor: c,
              inactiveTrackColor: c.withOpacity(0.2),
              thumbColor: c,
            ),
            child: Slider(
              value: progress,
              onChanged:
              total <= 0
                  ? null
                  : (v) => _player?.seek(
                Duration(milliseconds: (v * total).round()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}