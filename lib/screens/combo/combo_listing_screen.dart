// lib/screens/combo/combo_listing_screen.dart

import 'dart:ui';
import 'dart:ui' as ui show TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import 'add_combo_screen.dart';
import 'edit_combo_screen.dart';
import '../Products/product_icon_slots.dart';
import '../Products/AllProductScreen.dart' show ProductIconPreviewDialog;

// ─── Design Tokens ────────────────────────────────────────────────────────────
const Color _cBg = Color(0xFFF5F6FA);
const Color _cWhite = Color(0xFFFFFFFF);
const Color _cCard = Color(0xFFFFFFFF);
const Color _cBorder = Color(0xFFE8ECF2);
const Color _cInk = Color(0xFF0F1724);
const Color _cSub = Color(0xFF7A849A);
const Color _cPrimary = Color(0xFF2563EB);
const Color _cPrimaryLight = Color(0xFF818CF8);
const Color _cPrimaryDark = Color(0xFF4338CA);
const Color _cSuccess = Color(0xFF10B981);
const Color _cDanger = Color(0xFFEF4444);
const Color _cWarning = Color(0xFFF59E0B);
const Color _cInfo = Color(0xFF3B82F6);
const Color _cGray = Color(0xFF6B7280);
const Color _cGrayLight = Color(0xFFE5E7EB);
const double _cRadius = 12.0;
// price-card footer (approved | submitted) – both halves share this shade
const Color _kPriceFooterShade = Color(0xFFF2F5FA);
const int _cPerPage = 20;

// ─── Data Models ──────────────────────────────────────────────────────────────

class ComboPrice {
  final String spuId;
  final double marketPrice;
  final double pmnPrice;
  final double nativerPrice;
  final String fromDate;
  final String toDate;
  final String staffId;
  final String staffName;
  final String source;
  final int priority;
  final String priceCreatedAt;
  final String priceUpdatedAt;

  // Price-row details (get_combo_details → spu_prices[])
  final bool isCurrent;
  final bool isAppListing;
  final bool isInternalListing;
  final String status; // approved | pending | rejected
  final String approvedByName;
  final String approvedAt;
  final String? rejectionReason;

  ComboPrice({
    required this.spuId,
    required this.marketPrice,
    required this.pmnPrice,
    required this.nativerPrice,
    required this.fromDate,
    required this.toDate,
    this.staffId = '',
    this.staffName = '',
    this.source = '',
    this.priority = 0,
    this.priceCreatedAt = '',
    this.priceUpdatedAt = '',
    this.isCurrent = false,
    this.isAppListing = false,
    this.isInternalListing = false,
    this.status = 'approved',
    this.approvedByName = '',
    this.approvedAt = '',
    this.rejectionReason,
  });

  factory ComboPrice.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    int i(dynamic v) => int.tryParse(v?.toString() ?? '0') ?? 0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    String s(dynamic v) {
      final t = v?.toString().trim() ?? '';
      return t == 'null' ? '' : t;
    }

    return ComboPrice(
      spuId: j['spu_id']?.toString() ?? '',
      marketPrice: d(j['market_price']),
      pmnPrice: d(j['pmn_price']),
      nativerPrice: d(j['nativer_price']),
      fromDate: j['spu_from_date']?.toString() ?? '',
      toDate: j['spu_to_date']?.toString() ?? '',
      staffId: j['staff_id']?.toString() ?? '',
      staffName: j['staff_name']?.toString() ?? '',
      source: j['source']?.toString() ?? '',
      priority: i(j['priority']),
      priceCreatedAt:
          (j['price_created_at'] ?? j['created_at'])?.toString() ?? '',
      priceUpdatedAt:
          (j['price_updated_at'] ?? j['updated_at'])?.toString() ?? '',
      isCurrent: b(j['is_current']),
      isAppListing: b(j['is_app_listing']),
      isInternalListing: b(j['is_internal_listing']),
      status:
          (s(j['status']).isEmpty ? 'approved' : s(j['status'])).toLowerCase(),
      approvedByName: s(j['approved_by_name']),
      approvedAt: s(j['approved_at']),
      rejectionReason:
          s(j['rejection_reason']).isEmpty ? null : s(j['rejection_reason']),
    );
  }

  Map<String, dynamic> toJson() => {
    'spu_id': spuId,
    'market_price': marketPrice,
    'pmn_price': pmnPrice,
    'nativer_price': nativerPrice,
    'spu_from_date': fromDate,
    'spu_to_date': toDate,
    'staff_id': staffId,
    'staff_name': staffName,
    'source': source,
    'priority': priority,
    'price_created_at': priceCreatedAt,
    'price_updated_at': priceUpdatedAt,
  };
}

class ComboIndex {
  final String comboId;
  final List<double> maxWeightLimit;
  final double productPriceLimit;
  final double bufferPrice;
  final double comboPrice;
  final List<ComboProductDetail> productDetails;

  ComboIndex({
    required this.comboId,
    this.maxWeightLimit = const [],
    this.productPriceLimit = 0.0,
    this.bufferPrice = 0.0,
    this.comboPrice = 0.0,
    this.productDetails = const [],
  });

  factory ComboIndex.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;

    List<double> weights = [];
    if (j['max_weight_limit'] is List) {
      weights =
          (j['max_weight_limit'] as List)
              .map((e) => double.tryParse(e?.toString() ?? '0') ?? 0.0)
              .toList();
    }

    List<ComboProductDetail> details = [];
    if (j['product_details'] is List) {
      details =
          (j['product_details'] as List)
              .map(
                (e) => ComboProductDetail.fromJson(e as Map<String, dynamic>),
              )
              .toList();
    }

    return ComboIndex(
      comboId: j['combo_id']?.toString() ?? '',
      maxWeightLimit: weights,
      productPriceLimit: d(j['product_price_limit']),
      bufferPrice: d(j['buffer_price']),
      comboPrice: d(j['combo_price']),
      productDetails: details,
    );
  }
}

class ComboProductDetail {
  final String productId;
  final String productName;
  final double productQty;
  final String unit;
  final double qsQty;
  final String qsUnit;
  // Extra editable fields. Not always present on the combo listing/index
  // response (which only guarantees the fields above), so these come
  // through as optional/defaulted and are refined once the product is
  // opened for editing. Mirrors SelectedProduct (add_combo_screen.dart) so
  // this record can prefill the same product modal used on Add Combo.
  final String displayName;
  final String tamilName;
  final String aliasName;
  final String description;
  final bool active;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String qsProductId;
  final String qsProductName;
  final String qsUnitId;
  final String areaId;
  final String area;
  final double marketPrice;
  final double pmnPrice;
  final double nativerPrice;
  final String spuFromDate;
  final String spuToDate;
  // Current price info (from products[].current_price)
  final String spuId;
  final bool hasCurrentPrice;
  // Stock (products[].stock) + latest purchase (products[].latest_purchase)
  final double? stockAvailable;
  final String? stockStatus;
  final int? setsPossible;
  final bool? inStock;
  final double? purchasePrice;
  final String? purchaseBillDate;

  ComboProductDetail({
    required this.productId,
    required this.productName,
    required this.productQty,
    required this.unit,
    required this.qsQty,
    required this.qsUnit,
    this.displayName = '',
    this.tamilName = '',
    this.aliasName = '',
    this.description = '',
    this.active = true,
    this.categoryId = '',
    this.categoryName = '',
    this.unitId = '',
    this.qsProductId = '',
    this.qsProductName = '',
    this.qsUnitId = '',
    this.areaId = '',
    this.area = '',
    this.marketPrice = 0,
    this.pmnPrice = 0,
    this.nativerPrice = 0,
    this.spuFromDate = '',
    this.spuToDate = '',
    this.spuId = '',
    this.hasCurrentPrice = false,
    this.stockAvailable,
    this.stockStatus,
    this.setsPossible,
    this.inStock,
    this.purchasePrice,
    this.purchaseBillDate,
  });

  factory ComboProductDetail.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    // Prices live inside `current_price` on products[] items; fall back to
    // top-level keys for any payload that still sends them flat.
    // get_combo_details sends `current_price: null` for children and puts
    // the price in `spu_prices[]` instead, so fall back to that row.
    final cp =
        j['current_price'] is Map
            ? Map<String, dynamic>.from(j['current_price'] as Map)
            : (_comboPickSpuRow(j['spu_prices']) ?? <String, dynamic>{});
    dynamic pick(String key) => cp[key] ?? j[key];
    final st =
        j['stock'] is Map
            ? Map<String, dynamic>.from(j['stock'] as Map)
            : <String, dynamic>{};
    final lp =
        j['latest_purchase'] is Map
            ? Map<String, dynamic>.from(j['latest_purchase'] as Map)
            : <String, dynamic>{};
    return ComboProductDetail(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      productQty: d(j['product_qty']),
      unit: j['unit']?.toString() ?? '',
      qsQty: d(j['qs_qty']),
      qsUnit: j['qs_unit']?.toString() ?? '',
      displayName:
          j['display_name']?.toString() ?? j['product_name']?.toString() ?? '',
      tamilName: j['tamil_name']?.toString() ?? '',
      aliasName: j['alias_name']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      active: j.containsKey('active') ? b(j['active']) : true,
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      qsUnitId: j['qs_unit_id']?.toString() ?? '',
      areaId: j['area_id']?.toString() ?? '',
      area: j['area']?.toString() ?? '',
      marketPrice: d(pick('market_price')),
      pmnPrice: d(pick('pmn_price')),
      nativerPrice: d(pick('nativer_price')),
      spuFromDate: pick('spu_from_date')?.toString() ?? '',
      spuToDate: pick('spu_to_date')?.toString() ?? '',
      spuId: pick('spu_id')?.toString() ?? '',
      hasCurrentPrice: b(j['has_current_price']) || cp.isNotEmpty,
      stockAvailable: _comboD(st['available_stock']),
      stockStatus: _comboNz(st['stock_status']),
      setsPossible: _comboD(st['sets_possible'])?.floor(),
      inStock: st.containsKey('in_stock') ? b(st['in_stock']) : null,
      purchasePrice: _comboD(lp['purchase_price']),
      purchaseBillDate: _comboNz(lp['bill_date']),
    );
  }

  ComboProductDetail copyWith({
    String? productName,
    double? productQty,
    String? unit,
    String? displayName,
    String? tamilName,
    String? aliasName,
    String? description,
    bool? active,
    String? categoryId,
    String? categoryName,
    String? unitId,
    String? qsProductId,
    String? qsProductName,
    double? qsQty,
    String? qsUnit,
    String? qsUnitId,
    String? areaId,
    String? area,
    double? marketPrice,
    double? pmnPrice,
    double? nativerPrice,
    String? spuFromDate,
    String? spuToDate,
    String? spuId,
    bool? hasCurrentPrice,
  }) {
    return ComboProductDetail(
      productId: productId,
      productName: productName ?? this.productName,
      productQty: productQty ?? this.productQty,
      unit: unit ?? this.unit,
      qsQty: qsQty ?? this.qsQty,
      qsUnit: qsUnit ?? this.qsUnit,
      displayName: displayName ?? this.displayName,
      tamilName: tamilName ?? this.tamilName,
      aliasName: aliasName ?? this.aliasName,
      description: description ?? this.description,
      active: active ?? this.active,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      unitId: unitId ?? this.unitId,
      qsProductId: qsProductId ?? this.qsProductId,
      qsProductName: qsProductName ?? this.qsProductName,
      qsUnitId: qsUnitId ?? this.qsUnitId,
      areaId: areaId ?? this.areaId,
      area: area ?? this.area,
      marketPrice: marketPrice ?? this.marketPrice,
      pmnPrice: pmnPrice ?? this.pmnPrice,
      nativerPrice: nativerPrice ?? this.nativerPrice,
      spuFromDate: spuFromDate ?? this.spuFromDate,
      spuToDate: spuToDate ?? this.spuToDate,
      spuId: spuId ?? this.spuId,
      hasCurrentPrice: hasCurrentPrice ?? this.hasCurrentPrice,
      stockAvailable: stockAvailable,
      stockStatus: stockStatus,
      setsPossible: setsPossible,
      inStock: inStock,
      purchasePrice: purchasePrice,
      purchaseBillDate: purchaseBillDate,
    );
  }
}

// ─── Purchase cost models (from GetComboList → purchase_cost) ────────────────

double? _comboD(dynamic v) => double.tryParse(v?.toString() ?? '');
String? _comboNz(dynamic v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

/// Picks the price row to use from a `spu_prices` list: the `is_current` one,
/// else the first. Returns null when the list is empty / missing.
Map<String, dynamic>? _comboPickSpuRow(dynamic list) {
  if (list is! List) return null;
  final rows =
      list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  if (rows.isEmpty) return null;
  for (final r in rows) {
    final v = r['is_current'];
    if (v == true || v == 1 || v == '1' || v == 'true') return r;
  }
  return rows.first;
}

class ComboPurchaseChild {
  final String productId;
  final String productName;
  final String qsProductId;
  final double qsQty;
  final double? unitPrice;
  final double? purchasePrice;
  final String billId;
  final String billDate;

  ComboPurchaseChild({
    required this.productId,
    required this.productName,
    required this.qsProductId,
    required this.qsQty,
    this.unitPrice,
    this.purchasePrice,
    this.billId = '',
    this.billDate = '',
  });

  bool get hasPurchase => purchasePrice != null;

  factory ComboPurchaseChild.fromJson(Map<String, dynamic> j) =>
      ComboPurchaseChild(
        productId: j['product_id']?.toString() ?? '',
        productName: j['product_name']?.toString() ?? '',
        qsProductId: j['qs_product_id']?.toString() ?? '',
        qsQty: _comboD(j['qs_qty']) ?? 0,
        unitPrice: _comboD(j['unit_price']),
        purchasePrice: _comboD(j['purchase_price']),
        billId: j['bill_id']?.toString() ?? '',
        billDate: j['bill_date']?.toString() ?? '',
      );
}

class ComboPurchaseCost {
  final double? purchasePrice;
  final double? marginPercent;
  final double? recommendedSalesPrice;
  final bool isComplete;
  final int childrenCount;
  final List<String> missingPurchaseFor;
  final List<ComboPurchaseChild> children;

  ComboPurchaseCost({
    this.purchasePrice,
    this.marginPercent,
    this.recommendedSalesPrice,
    this.isComplete = false,
    this.childrenCount = 0,
    this.missingPurchaseFor = const [],
    this.children = const [],
  });

  /// Names of children that have no usable purchase bill.
  List<String> get missingNames {
    final fromChildren = children
        .where((c) => !c.hasPurchase)
        .map((c) => c.productName);
    final names = fromChildren.where((n) => n.isNotEmpty).toList();
    return names.isNotEmpty ? names : missingPurchaseFor;
  }

  factory ComboPurchaseCost.fromJson(Map<String, dynamic> j) {
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    return ComboPurchaseCost(
      purchasePrice: _comboD(j['purchase_price']),
      marginPercent: _comboD(j['margin_percent']),
      recommendedSalesPrice: _comboD(j['recommended_sales_price']),
      isComplete: b(j['is_complete']),
      childrenCount: int.tryParse(j['children_count']?.toString() ?? '0') ?? 0,
      missingPurchaseFor:
          (j['missing_purchase_for'] as List? ?? [])
              .map((e) => e.toString())
              .toList(),
      children:
          (j['children'] as List? ?? [])
              .whereType<Map>()
              .map(
                (e) =>
                    ComboPurchaseChild.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList(),
    );
  }
}

class Combo {
  final String comboProductId;
  // Real product id of the combo (e.g. PID_02954) from `product_id`.
  // `comboProductId` falls back to combo_id (CMBO_…) on the details payload,
  // so anything that must send a product_id uses [apiProductId] instead.
  final String productId;
  final String comboName;
  final String comboDisplayName;
  final String? comboTamilName;
  final String? comboAliasName;
  final String categoryId;
  final String categoryName;
  final String description;
  final int preorder;
  final bool active;
  final bool hasCurrentPrice;
  final ComboPrice? currentPrice;
  final ComboIndex? comboIndex;
  final String areaId;
  final String area;
  final List<ComboProductDetail> products;
  final String createdAt;
  final String updatedAt;

  // Approval workflow (pending | approved | rejected)
  final String approvalStatus;
  final String? rejectionReason;
  final String? updatedByName;
  final String? approvedByName;
  final String? approvedAt;

  // Purchase cost + recommended sales price (sum of child purchase bills)
  final ComboPurchaseCost? purchaseCost;

  // Listing visibility flags (0 / 1)
  final int isInternalListing;
  final int isAppListing;

  // Listing status (from get_combo_list / get_combo_details)
  final String? listingStatus; // Listed | Delisted | Preorder
  final String? delistReason; // no_price | out_of_stock | …
  final bool warning; // price validity ends within 15 days
  final String? warningMessage;
  final String? priceValidTill;
  final int? priceDaysRemaining;

  // Stock: combo stock = whole combos that can be made from its products
  final int? currentStock;
  final String? stockStatus;
  final String? orderType; // Regular Order | Preorder …
  final String unit;
  final double productQty;
  final int productsCount;
  final bool hidden;

  // Every SPU price row (get_combo_details → spu_prices[])
  final List<ComboPrice> spuPrices;

  // Saved icon file names from `product_image` (list + details API),
  // e.g. ["PID_01744.png"]. null = key not sent -> icons try png / jpg.
  final List<String>? imageFiles;

  Combo({
    required this.comboProductId,
    this.productId = '',
    required this.comboName,
    required this.comboDisplayName,
    this.comboTamilName,
    this.comboAliasName,
    required this.categoryId,
    required this.categoryName,
    this.description = '',
    this.preorder = 0,
    required this.active,
    required this.hasCurrentPrice,
    this.currentPrice,
    this.comboIndex,
    this.areaId = '',
    this.area = '',
    this.products = const [],
    this.createdAt = '',
    this.updatedAt = '',
    this.approvalStatus = 'approved',
    this.rejectionReason,
    this.updatedByName,
    this.approvedByName,
    this.approvedAt,
    this.purchaseCost,
    this.isInternalListing = 0,
    this.isAppListing = 0,
    this.listingStatus,
    this.delistReason,
    this.warning = false,
    this.warningMessage,
    this.priceValidTill,
    this.priceDaysRemaining,
    this.currentStock,
    this.stockStatus,
    this.orderType,
    this.unit = '',
    this.productQty = 0,
    this.productsCount = 0,
    this.hidden = false,
    this.spuPrices = const [],
    this.imageFiles,
  });

  int get itemCount =>
      productsCount > 0
          ? productsCount
          : (comboIndex?.productDetails.length ?? products.length);

  String get qtyLabel {
    final q =
        productQty == productQty.roundToDouble()
            ? productQty.toStringAsFixed(0)
            : productQty.toString();
    return '$q $unit'.trim();
  }

  bool get isDelisted => (listingStatus ?? '').toLowerCase() == 'delisted';
  bool get isPreorderListing =>
      (listingStatus ?? '').toLowerCase() == 'preorder';

  String get warningText {
    if ((warningMessage ?? '').isNotEmpty) return warningMessage!;
    final d = priceDaysRemaining;
    if (d != null) {
      return 'Price validity ends in $d day(s)'
          '${(priceValidTill ?? '').isNotEmpty ? ' ($priceValidTill)' : ''}';
    }
    return 'Price validity ends soon';
  }

  String get delistReasonText {
    final code = (delistReason ?? '').trim();
    switch (code.toLowerCase()) {
      case 'no_price':
        return 'No price is valid today.';
      case 'app_listing_off':
        return 'App listing is turned off for this combo.';
      case 'out_of_stock':
        return 'One or more combo products are out of stock.';
      case 'combo_component_inactive':
        return 'A product inside this combo is inactive.';
      case 'no_slots':
        return 'No delivery slots are available.';
      case '':
        return 'No reason was provided.';
      default:
        final t = code.replaceAll('_', ' ');
        return '${t[0].toUpperCase()}${t.substring(1)}.';
    }
  }

  bool get isRejected => approvalStatus == 'rejected';
  bool get isPending => approvalStatus == 'pending';

  String get approvalLabel =>
      approvalStatus.isEmpty
          ? 'Approved'
          : approvalStatus[0].toUpperCase() + approvalStatus.substring(1);

  factory Combo.fromJson(Map<String, dynamic> j) {
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    int i(dynamic v) => int.tryParse(v?.toString() ?? '0') ?? 0;

    ComboPrice? price;
    if (j['current_price'] is Map) {
      price = ComboPrice.fromJson(j['current_price'] as Map<String, dynamic>);
    } else if (j['app_price'] is Map) {
      // get_combo_list only sends the live app price, not the SPU row.
      final ap = Map<String, dynamic>.from(j['app_price'] as Map);
      price = ComboPrice.fromJson({
        'market_price': ap['mrp_price'],
        'nativer_price': ap['nativer_price'],
        'spu_to_date': j['price_valid_till'],
      });
    }

    ComboIndex? index;
    if (j['combo_index'] is Map) {
      index = ComboIndex.fromJson(j['combo_index'] as Map<String, dynamic>);
    }

    List<ComboProductDetail> products = [];
    if (j['products'] is List) {
      products =
          (j['products'] as List)
              .map(
                (e) => ComboProductDetail.fromJson(e as Map<String, dynamic>),
              )
              .toList();
    }

    final spuList =
        (j['spu_prices'] as List? ?? [])
            .whereType<Map>()
            .map((e) => ComboPrice.fromJson(Map<String, dynamic>.from(e)))
            .toList();

    return Combo(
      comboProductId:
          j['combo_product_id']?.toString() ?? j['combo_id']?.toString() ?? '',
      productId: j['product_id']?.toString() ?? '',
      comboName:
          j['combo_name']?.toString() ?? j['product_name']?.toString() ?? '',
      comboDisplayName:
          j['combo_display_name']?.toString() ??
          j['display_name']?.toString() ??
          '',
      // list payload: combo_tamil_name / combo_alias_name
      // details payload: tamil_name / alias_name
      comboTamilName: (j['combo_tamil_name'] ?? j['tamil_name'])?.toString(),
      comboAliasName: (j['combo_alias_name'] ?? j['alias_name'])?.toString(),
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      preorder: i(j['preorder']),
      active: b(j['active']),
      hasCurrentPrice:
          j.containsKey('has_current_price')
              ? (b(j['has_current_price']) || price != null)
              : price != null,
      currentPrice: price,
      comboIndex: index,
      areaId: j['area_id']?.toString() ?? '',
      area: j['area']?.toString() ?? '',
      products: products,
      createdAt: j['created_at']?.toString().trim() ?? '',
      updatedAt: j['updated_at']?.toString().trim() ?? '',
      approvalStatus:
          (_comboNz(j['approval_status']) ?? 'approved').toLowerCase(),
      rejectionReason: _comboNz(j['rejection_reason']),
      updatedByName: _comboNz(j['updated_by_name']),
      approvedByName: _comboNz(j['approved_by_name']),
      approvedAt: _comboNz(j['approved_at']),
      purchaseCost:
          j['purchase_cost'] is Map
              ? ComboPurchaseCost.fromJson(
                Map<String, dynamic>.from(j['purchase_cost'] as Map),
              )
              : null,
      isInternalListing: i(j['is_internal_listing']),
      isAppListing: i(j['is_app_listing']),
      listingStatus: _comboNz(j['listing_status']),
      delistReason: _comboNz(j['delist_reason'] ?? j['listing_status_reason']),
      warning: b(j['warning']),
      warningMessage: _comboNz(j['warning_message']),
      priceValidTill: _comboNz(j['price_valid_till']),
      priceDaysRemaining: int.tryParse(
        j['price_days_remaining']?.toString() ?? '',
      ),
      currentStock: _comboD(j['current_stock'])?.floor(),
      stockStatus: _comboNz(j['stock_status']),
      orderType: _comboNz(j['order_type']),
      unit: j['unit']?.toString() ?? '',
      productQty: _comboD(j['product_qty']) ?? 0,
      productsCount:
          int.tryParse(j['products_count']?.toString() ?? '') ??
          (index?.productDetails.length ?? products.length),
      hidden: b(j['hide']),
      spuPrices: spuList,
      imageFiles: parseProductImageFiles(j['product_image']),
    );
  }

  /// Builds a [Combo] from the `get_combo_details` response
  /// (`content.combo`). Differences from the list payload:
  ///  • price lives in `spu_prices[]` (the `is_current` row) instead of
  ///    `current_price`
  ///  • `is_internal_listing` / `is_app_listing` are booleans on that price row
  ///  • purchase cost comes as `latest_purchase_price`
  factory Combo.fromDetailsJson(Map<String, dynamic> j) {
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    final m = Map<String, dynamic>.from(j);

    final prices =
        (j['spu_prices'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
    Map<String, dynamic>? cur;
    for (final p in prices) {
      if (b(p['is_current'])) {
        cur = p;
        break;
      }
    }
    cur ??= prices.isNotEmpty ? prices.first : null;

    if (cur != null) {
      m['current_price'] = cur;
      m['has_current_price'] = true;
      // normalise bool -> 0/1 (fromJson parses these with int.tryParse)
      m['is_internal_listing'] = b(cur['is_internal_listing']) ? 1 : 0;
      m['is_app_listing'] = b(cur['is_app_listing']) ? 1 : 0;
    }
    if (j['latest_purchase_price'] is Map) {
      m['purchase_cost'] = j['latest_purchase_price'];
    }
    return Combo.fromJson(m);
  }

  /// combo_index order (matches maxWeightLimit[i]) enriched with the full
  /// product data (incl. current_price) from the top-level `products` list.
  List<ComboProductDetail> get mergedProducts {
    final idx = comboIndex?.productDetails ?? const <ComboProductDetail>[];
    if (idx.isEmpty) return products;
    final richById = {for (final p in products) p.productId: p};
    return idx.map((s) => richById[s.productId] ?? s).toList();
  }

  /// Value to send as `product_id` in update calls (PID_…, never CMBO_…).
  String get apiProductId =>
      productId.isNotEmpty && !productId.startsWith('CMBO')
          ? productId
          : comboProductId;

  String get shortId =>
      comboProductId.length > 4 ? comboProductId.substring(4) : comboProductId;
}

// ─── Category Model ──────────────────────────────────────────────────────────

class ComboCategory {
  final String id;
  final String name;

  ComboCategory({required this.id, required this.name});

  factory ComboCategory.fromJson(Map<String, dynamic> j) => ComboCategory(
    id: j['category_id']?.toString() ?? '',
    name: j['category_name']?.toString() ?? '',
  );
}

// ─── Main Screen ─────────────────────────────────────────────────────────────

class ComboListingScreen extends StatefulWidget {
  final bool isAdmin;
  const ComboListingScreen({super.key, this.isAdmin = false});

  @override
  State<ComboListingScreen> createState() => _ComboListingScreenState();
}

class _ComboListingScreenState extends State<ComboListingScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Admin';

  @override
  String getAnalyticsPageName() => 'ComboListing';
  final _api = ApiService();
  final _searchCtrl = TextEditingController();

  // ── List state ──────────────────────────────────────────────────────────────
  List<Combo> _combos = [];
  bool _loading = false;
  bool _refreshing = false;
  String? _loadError;

  // ── Pagination ──────────────────────────────────────────────────────────────
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalItems = 0;

  // ── Filters ─────────────────────────────────────────────────────────────────
  String _statusFilter = ''; // 'active' | 'inactive' | ''
  String _approvalFilter = ''; // 'pending' | 'approved' | 'rejected' | ''

  // Listing summary cards: all | listed | delisted | warning | preorder
  String _listingStatusFilter = 'all';
  Map<String, int> _listingSummary = const {};

  // ── Employee ────────────────────────────────────────────────────────────────
  String _employeeId = '';

  // ── Form state ──────────────────────────────────────────────────────────────
  bool _openingForm = false;

  @override
  void initState() {
    super.initState();
    _loadEmployeeProfile();
    _loadCombos();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API Methods
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadEmployeeProfile() async {
    try {
      final p = await _api.getEmployeeProfile();
      if (mounted)
        setState(() => _employeeId = p['employee_id']?.toString() ?? '');
    } catch (_) {}
  }

  Future<void> _loadCombos({bool silent = false}) async {
    setState(() {
      if (silent)
        _refreshing = true;
      else
        _loading = true;
      _loadError = null;
    });

    try {
      final data = await _api.callApi(
        requestTag: 'get_combo_list',
        vcon: {
          'page': _currentPage,
          'per_page': _cPerPage,
          'search_term':
              _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim(),
          'status': _statusFilter.isEmpty ? 'all' : _statusFilter,
          'approval_status': _approvalFilter.isEmpty ? 'all' : _approvalFilter,
          'listing_status': _listingStatusFilter,
        }..removeWhere((_, v) => v == null),
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final c = data['content'] as Map<String, dynamic>;
        final list =
            (c['combo_products'] as List? ?? [])
                .map((e) => Combo.fromJson(e as Map<String, dynamic>))
                .toList();

        if (c['pagination'] is Map) {
          final p = c['pagination'] as Map<String, dynamic>;
          _currentPage =
              int.tryParse(p['current_page']?.toString() ?? '1') ?? 1;
          _totalPages = int.tryParse(p['total_pages']?.toString() ?? '1') ?? 1;
          _totalItems =
              int.tryParse(p['total_records']?.toString() ?? '0') ?? 0;
        } else {
          _totalItems = list.length;
          _totalPages = (_totalItems / _cPerPage).ceil().clamp(1, 9999);
        }

        final sum = c['summary'];
        final summary = <String, int>{};
        if (sum is Map) {
          for (final k in const [
            'total',
            'listed',
            'delisted',
            'warning',
            'preorder',
          ]) {
            summary[k] = int.tryParse(sum[k]?.toString() ?? '') ?? 0;
          }
        }

        if (mounted) {
          setState(() {
            _combos = list;
            if (summary.isNotEmpty) _listingSummary = summary;
          });
        }
      } else {
        throw Exception(data['content']?['message'] ?? 'Failed to load combos');
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = e.toString());
    } finally {
      if (mounted)
        setState(() {
          _loading = false;
          _refreshing = false;
        });
    }
  }

  Future<void> _toggleComboStatus(Combo combo, bool newActive) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(newActive ? 'Enable Combo?' : 'Disable Combo?'),
            content: Text(
              '${newActive ? 'Enable' : 'Disable'} "${combo.comboName}"?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: newActive ? _cSuccess : _cDanger,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(newActive ? 'Enable' : 'Disable'),
              ),
            ],
          ),
    );

    if (confirm != true || !mounted) return;

    try {
      final data = await _api.callApi(
        requestTag: 'enable_disable_product',
        vcon: {'product_id': combo.comboProductId, 'active': newActive ? 1 : 0},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        _loadCombos(silent: true);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                data['content']?['message'] ?? 'Failed to update status',
              ),
              backgroundColor: _cDanger,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: _cDanger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Navigation
  // ─────────────────────────────────────────────────────────────────────────

  void _navigateToAddCombo() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddComboScreen()),
    ).then((_) => _loadCombos(silent: true));
  }

  bool _fetchingDetails = false;

  /// The list payload is only a summary. Edit, Info and Price popups all
  /// load their data from `get_combo_details` instead of the listing row.
  /// Shows a loader while fetching; returns null (and a snackbar) on failure.
  Future<Combo?> _fetchComboDetails(Combo combo) async {
    if (_fetchingDetails) return null;
    _fetchingDetails = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (_) =>
              const Center(child: CircularProgressIndicator(color: _cPrimary)),
    );

    Combo? detailed;
    String? error;
    try {
      final data = await _api.callApi(
        requestTag: 'get_combo_details',
        vcon: {'combo_id': combo.comboProductId},
      );
      final content = data['content'];
      if (content is Map &&
          content['error'] != true &&
          content['combo'] is Map) {
        detailed = Combo.fromDetailsJson(
          Map<String, dynamic>.from(content['combo'] as Map),
        );
      } else {
        error =
            content is Map
                ? content['message']?.toString()
                : 'Failed to load combo details';
      }
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    }

    _fetchingDetails = false;
    if (!mounted) return null;
    Navigator.of(context, rootNavigator: true).pop(); // close loader

    if (detailed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'Failed to load combo details'),
          backgroundColor: _cDanger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    return detailed;
  }

  Future<void> _navigateToEditCombo(Combo combo) async {
    final detailed = await _fetchComboDetails(combo);
    if (detailed == null || !mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EditComboScreen(combo: detailed)),
    ).then((_) => _loadCombos(silent: true));
  }

  Future<void> _showComboDetails(Combo combo) async {
    final detailed = await _fetchComboDetails(combo);
    if (detailed == null || !mounted) return;
    // Full page (tabs: Price Details · Products · Combo Info)
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => _ComboDetailsPage(
              combo: detailed,
              api: _api,
              onViewIcon: () => _openIconPreview(detailed),
            ),
      ),
    );
  }

  void _openIconPreview(Combo combo) {
    showDialog(
      context: context,
      builder:
          (_) => ProductIconPreviewDialog(
            productId: combo.apiProductId,
            productName: combo.comboName,
            imageFiles: combo.imageFiles,
            onChanged: () {
              ComboIcon.refresh(combo.apiProductId);
              _loadCombos(silent: true);
            },
          ),
    );
  }

  Future<void> _showPriceDetails(Combo combo) async {
    final detailed = await _fetchComboDetails(combo);
    if (detailed == null || !mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _ComboPriceDetailsModal(
            combo: detailed,
            onUpdate: () => _loadCombos(silent: true),
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _cBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildSearchBar(),
          _buildListingSummaryCards(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  // ── Listing summary cards (Listed / Warning / Preorder / Delisted) ──────
  // Tap a card to filter by that listing status; tap again to clear.
  void _setListingFilter(String key) {
    setState(() {
      _listingStatusFilter = _listingStatusFilter == key ? 'all' : key;
      _currentPage = 1;
    });
    _loadCombos();
  }

  Widget _buildListingSummaryCards() {
    final items = <({String key, String label, IconData icon, Color color})>[
      (
        key: 'listed',
        label: 'Listed',
        icon: Icons.check_circle_outline_rounded,
        color: _cSuccess,
      ),
      (
        key: 'warning',
        label: 'Warning',
        icon: Icons.warning_amber_rounded,
        color: _cWarning,
      ),
      (
        key: 'preorder',
        label: 'Preorder',
        icon: Icons.schedule_rounded,
        color: _cPrimary,
      ),
      (
        key: 'delisted',
        label: 'Delisted',
        icon: Icons.block_rounded,
        color: _cDanger,
      ),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: _cWhite,
        border: Border(bottom: BorderSide(color: _cBorder)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _ListingSummaryCard(
                label: items[i].label,
                icon: items[i].icon,
                color: items[i].color,
                count: _listingSummary[items[i].key],
                selected: _listingStatusFilter == items[i].key,
                onTap: () => _setListingFilter(items[i].key),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Small popup anchored under the status badge with the reason(s):
  /// delist reason, warning message and/or rejection reason. The list payload
  /// has no rejection_reason, so it is loaded from get_combo_details if
  /// missing.
  Future<void> _showReasonPopup(
    BuildContext badgeCtx,
    Combo combo,
    String kind,
  ) async {
    final approval = kind == 'approval';
    // Work out the anchor first (before any await).
    final box = badgeCtx.findRenderObject() as RenderBox;
    final overlay =
        Overlay.of(badgeCtx).context.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero, ancestor: overlay);
    final position = RelativeRect.fromRect(
      Rect.fromLTWH(
        approval ? origin.dx : origin.dx + box.size.width,
        origin.dy + box.size.height + 4,
        0,
        0,
      ),
      Offset.zero & overlay.size,
    );

    final entries = <({String title, String message, Color color})>[];
    if (approval && combo.isRejected) {
      var reason = combo.rejectionReason;
      if (reason == null || reason.isEmpty) {
        final detailed = await _fetchComboDetails(combo);
        if (!mounted) return;
        reason = detailed?.rejectionReason;
      }
      entries.add((
        title: 'Rejected',
        message:
            (reason == null || reason.isEmpty) ? 'No reason provided' : reason,
        color: _cDanger,
      ));
    }
    if (!approval && combo.isDelisted) {
      entries.add((
        title: 'Delisted',
        message: combo.delistReasonText,
        color: _cDanger,
      ));
    }
    if (!approval && combo.warning) {
      entries.add((
        title: 'Warning',
        message: combo.warningText,
        color: _cWarning,
      ));
    }
    if (entries.isEmpty || !mounted) return;

    showMenu<void>(
      context: context,
      position: position,
      color: Colors.white,
      elevation: 8,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: entries.first.color.withOpacity(0.35)),
      ),
      constraints: const BoxConstraints(minWidth: 170, maxWidth: 240),
      items: [
        PopupMenuItem<void>(
          enabled: false,
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < entries.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 14,
                        color: entries[i].color,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        entries[i].title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: entries[i].color,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    entries[i].message,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: _cInk,
                      fontWeight: FontWeight.w500,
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

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: _cWhite,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: _cBorder,
      surfaceTintColor: Colors.transparent,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _cInk),
        onPressed: () => Navigator.pop(context),
      ),
      title: const Text(
        'Combo Management',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: _cInk,
          letterSpacing: -0.3,
        ),
      ),
      actions: [
        // Pagination controls
        if (_totalPages > 1) ...[
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28),
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 28,
              color: _currentPage > 1 ? _cPrimary : _cSub,
            ),
            onPressed:
                _currentPage > 1 && !_loading
                    ? () {
                      setState(() => _currentPage--);
                      _loadCombos();
                    }
                    : null,
          ),
          Text(
            '$_currentPage/$_totalPages',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _cInk,
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28),
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 28,
              color: _currentPage < _totalPages ? _cPrimary : _cSub,
            ),
            onPressed:
                _currentPage < _totalPages && !_loading
                    ? () {
                      setState(() => _currentPage++);
                      _loadCombos();
                    }
                    : null,
          ),
        ],
        IconButton(
          icon: const Icon(Icons.add_rounded, color: _cPrimary),
          tooltip: 'Add Combo',
          onPressed: _navigateToAddCombo,
        ),
        const SizedBox(width: 4),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _cBorder),
      ),
    );
  }

  Widget _buildSearchBar() {
    final hasActiveFilters =
        _statusFilter.isNotEmpty || _approvalFilter.isNotEmpty;

    return Container(
      color: _cWhite,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SizedBox(
        height: 42,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                style: const TextStyle(fontSize: 14, color: _cInk),
                decoration: InputDecoration(
                  hintText: 'Search combos…',
                  hintStyle: const TextStyle(fontSize: 13, color: _cSub),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: _cSub,
                  ),
                  suffixIcon:
                      _searchCtrl.text.isNotEmpty
                          ? IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: _cSub,
                            ),
                            onPressed: () {
                              _searchCtrl.clear();
                              _currentPage = 1;
                              _loadCombos();
                              setState(() {});
                            },
                          )
                          : null,
                  filled: true,
                  fillColor: _cBg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_cRadius),
                    borderSide: const BorderSide(color: _cBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_cRadius),
                    borderSide: const BorderSide(color: _cBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_cRadius),
                    borderSide: const BorderSide(color: _cPrimary, width: 1.5),
                  ),
                ),
                onSubmitted: (_) {
                  _currentPage = 1;
                  _loadCombos();
                },
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            // ── Filter icon ───────────────────────────────────────────────────
            GestureDetector(
              onTap: _openFilterSheet,
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: hasActiveFilters ? _cPrimary.withOpacity(0.08) : _cBg,
                  borderRadius: BorderRadius.circular(_cRadius),
                  border: Border.all(
                    color:
                        hasActiveFilters
                            ? _cPrimary.withOpacity(0.4)
                            : _cBorder,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 19,
                      color: hasActiveFilters ? _cPrimary : _cSub,
                    ),
                    if (hasActiveFilters)
                      Positioned(
                        top: 7,
                        right: 8,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: _cDanger,
                            shape: BoxShape.circle,
                          ),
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

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (_) => _ComboFilterSheet(
            statusFilter: _statusFilter,
            approvalFilter: _approvalFilter,
            onApply: (status, approval) {
              setState(() {
                _statusFilter = status;
                _approvalFilter = approval;
                _currentPage = 1;
              });
              _loadCombos();
            },
          ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _cPrimary));
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _cDanger.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  color: _cDanger,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _cSub, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loadCombos,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _cPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_combos.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _cBorder,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.inbox_rounded, color: _cSub, size: 32),
            ),
            const SizedBox(height: 12),
            const Text(
              'No combos found',
              style: TextStyle(
                color: _cSub,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tap + to create your first combo',
              style: TextStyle(color: _cSub, fontSize: 12),
            ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 100),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: 292, // fixed height: all cards identical
          ),
          itemCount: _combos.length,
          itemBuilder:
              (_, i) => _ComboCard(
                combo: _combos[i],
                onTap: () => _navigateToEditCombo(_combos[i]),
                onIconTap: () => _openIconPreview(_combos[i]),
                onInfoTap: () => _showComboDetails(_combos[i]),
                onToggle: (v) => _toggleComboStatus(_combos[i], v),
                onReason:
                    (ctx, kind) => _showReasonPopup(ctx, _combos[i], kind),
              ),
        ),
        if (_refreshing)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: _cPrimary.withOpacity(0.1),
              valueColor: const AlwaysStoppedAnimation<Color>(_cPrimary),
            ),
          ),
      ],
    );
  }
}

class _ListingSummaryCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final int? count; // null = not loaded yet
  final bool selected;
  final VoidCallback onTap;

  const _ListingSummaryCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(selected ? 0.18 : 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? color : color.withOpacity(0.22),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              count?.toString() ?? '–',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: color,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO CARD
// ─────────────────────────────────────────────────────────────────────────────

class _ComboCard extends StatelessWidget {
  final Combo combo;
  final VoidCallback onTap; // card tap → edit
  final VoidCallback onIconTap; // image tap → icon preview
  final VoidCallback onInfoTap; // ⓘ → details page
  final void Function(bool) onToggle;
  // Tap on a badge that has a reason behind it. Gets the badge's own context
  // so the reason popup can be anchored right under it.
  // kind: 'status' (listing badge) | 'approval' (approval badge)
  final void Function(BuildContext badgeContext, String kind)? onReason;

  const _ComboCard({
    required this.combo,
    required this.onTap,
    required this.onIconTap,
    required this.onInfoTap,
    required this.onToggle,
    this.onReason,
  });

  // Fixed height of the details zone so the image zone is the same size on
  // every card (no big / small cards side by side).
  static const double _detailsHeight = 142;

  static String _fmtPrice(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  bool get _hasReason => combo.isDelisted || combo.warning;

  Color get _listingColor =>
      combo.isDelisted
          ? _cDanger
          : combo.isPreorderListing
          ? _cPrimary
          : (combo.warning ? _cWarning : _cSuccess);

  @override
  Widget build(BuildContext context) {
    final listing = combo.listingStatus;
    final stock = combo.stockStatus;
    final name =
        combo.comboDisplayName.isNotEmpty
            ? combo.comboDisplayName
            : (combo.comboName.trim().isEmpty
                ? '(Untitled combo)'
                : combo.comboName);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border:
              combo.isRejected
                  ? Border.all(color: _cDanger.withOpacity(0.7), width: 1.5)
                  : Border.all(color: _cBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Image zone ────────────────────────────────────────────
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: onIconTap,
                      child: ComboIcon(
                        comboId: combo.apiProductId,
                        imageFiles: combo.imageFiles,
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  // Top-left: listing status
                  if (listing != null && listing.isNotEmpty)
                    Positioned(top: 6, left: 6, child: _listingBadge(listing)),
                  // Top-right: tap to open the details page
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onInfoTap,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: _cBorder),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.12),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: _cPrimary,
                        ),
                      ),
                    ),
                  ),
                  // Bottom-right: number of products inside the combo
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: _pill(
                      '${combo.itemCount} ${combo.itemCount == 1 ? 'item' : 'items'}',
                      _cPrimary,
                      solid: true,
                    ),
                  ),
                ],
              ),
            ),
            // ── Details zone (fixed height) ───────────────────────────
            SizedBox(
              height: _detailsHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Price + active toggle
                    SizedBox(
                      height: 28,
                      child: Row(
                        children: [
                          Expanded(child: _priceRow()),
                          SizedBox(
                            width: 38,
                            height: 24,
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: Switch(
                                value: combo.active,
                                onChanged: onToggle,
                                activeColor: _cSuccess,
                                activeTrackColor: _cSuccess.withOpacity(0.35),
                                inactiveThumbColor: _cDanger,
                                inactiveTrackColor: _cDanger.withOpacity(0.3),
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _cInk,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      combo.categoryName.isNotEmpty
                          ? combo.categoryName
                          : (combo.description.isNotEmpty
                              ? combo.description
                              : 'No category'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: _cSub,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Badges — always ONE row (scales down if the card is narrow)
                    SizedBox(
                      height: 18,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (stock != null && stock.isNotEmpty)
                              _pill(_stockBadgeText(), _stockColor(stock)),
                            if (combo.isRejected || combo.isPending) ...[
                              const SizedBox(width: 4),
                              _approvalFlag(),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    _validityFooter(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Badges ────────────────────────────────────────────────────────────
  Widget _approvalFlag() {
    if (combo.isRejected) {
      return Builder(
        builder:
            (ctx) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onReason?.call(ctx, 'approval'),
              child: _pill('Rejected', _cDanger, solid: true, info: true),
            ),
      );
    }
    return _pill('Pending', _cWarning, solid: true);
  }

  /// Listing badge. Delisted / warning is tappable → shows the reason.
  Widget _listingBadge(String status) {
    final badge = _pill(status, _listingColor, solid: true, info: _hasReason);
    if (!_hasReason) return badge;
    return Builder(
      builder:
          (ctx) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onReason?.call(ctx, 'status'),
            child: badge,
          ),
    );
  }

  // "Out of Stock" / "New Product" → status text; otherwise "2 combos".
  String _stockBadgeText() {
    final status = (combo.stockStatus ?? '').trim();
    final s = status.toLowerCase();
    if (s.contains('out') || s == 'new product') return status;
    final n = combo.currentStock;
    if (n == null) return status;
    return '$n ${n == 1 ? 'combo' : 'combos'}';
  }

  Color _stockColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('out')) return _cDanger;
    if (s.contains('good')) return _cSuccess;
    if (s.contains('moving') || s.contains('low')) return _cWarning;
    if (s.contains('new')) return _cInfo;
    return _cGray;
  }

  /// One pill style for EVERY badge on the card (same height, same font).
  /// solid = white text on a solid colour · otherwise soft tint + dark text.
  Widget _pill(
    String label,
    Color color, {
    bool solid = false,
    bool info = false, // tiny ⓘ = "tap for the reason"
  }) {
    final Color bg =
        solid ? color : Color.alphaBlend(color.withOpacity(0.16), Colors.white);
    final Color fg =
        solid
            ? Colors.white
            : Color.alphaBlend(Colors.black.withOpacity(0.40), color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: fg,
              height: 1.0,
            ),
          ),
          if (info) ...[
            const SizedBox(width: 3),
            Icon(Icons.info_outline_rounded, size: 11, color: fg),
          ],
        ],
      ),
    );
  }

  /// Footer: tinted rounded strip →  ⏱ 12 days left            till 29 Nov 2026
  Widget _validityFooter() {
    final days = combo.priceDaysRemaining;
    if (days == null) return const SizedBox(height: 28);

    final Color color =
        days <= 0 ? _cDanger : (days <= 15 ? _cWarning : _cSuccess);
    final Color textColor = Color.alphaBlend(
      Colors.black.withOpacity(0.35),
      color,
    );
    final String label =
        days <= 0
            ? 'Ends today'
            : (days == 1 ? '1 day left' : '$days days left');

    String? till;
    if (days > 0 && combo.priceValidTill != null) {
      final dt = DateTime.tryParse(combo.priceValidTill!);
      till =
          dt == null
              ? combo.priceValidTill
              : DateFormat('dd MMM yyyy').format(dt);
    }

    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.schedule_rounded, size: 13, color: textColor),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: textColor,
            ),
          ),
          if (till != null)
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    till,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: textColor.withOpacity(0.85),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// "₹ 460" — the ₹ is smaller than the amount, with a space after it.
  InlineSpan _rupeeSpan(String amount, double size) => TextSpan(
    children: [
      TextSpan(text: '₹ ', style: TextStyle(fontSize: size * 0.72)),
      TextSpan(text: amount),
    ],
  );

  Widget _priceRow() {
    final cp = combo.currentPrice;
    if (!combo.hasCurrentPrice || cp == null) {
      return const Text(
        'No price',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: _cSub,
        ),
      );
    }
    final price = cp.nativerPrice;
    final strike = cp.marketPrice;

    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text.rich(
          _rupeeSpan(_fmtPrice(price), 16),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _cInk,
          ),
        ),
        if (strike > price) ...[
          const SizedBox(width: 6),
          Text.rich(
            _rupeeSpan(_fmtPrice(strike), 11),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _cSub,
              decoration: TextDecoration.lineThrough,
              decorationColor: _cSub,
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO ICON COMPONENT
// ─────────────────────────────────────────────────────────────────────────────

class ComboIcon extends StatefulWidget {
  final String comboId;
  final double width;
  final double height;
  final BoxFit fit;

  /// Saved icon file names (`product_image`). When given, ONLY a file in this
  /// list is requested (none = placeholder, no request). null = unknown ->
  /// old behaviour (try png, then jpg).
  final List<String>? imageFiles;

  const ComboIcon({
    super.key,
    required this.comboId,
    this.width = 44,
    this.height = 44,
    this.fit = BoxFit.cover,
    this.imageFiles,
  });

  // Per-combo version stamp. The icon URL is always the same for a combo
  // (…/<id>.png), so after an upload Flutter's ImageCache (and any proxy/CDN)
  // keeps serving the OLD bytes or the earlier "not found". Bumping this
  // version adds a unique ?v= to the URL so the new image is really fetched.
  static final Map<String, int> _versions = {};
  static final ValueNotifier<int> _changes = ValueNotifier<int>(0);

  /// Call this right after a successful uploadProductIcon(comboId, ...).
  static void refresh(String comboId) {
    _versions[comboId] = DateTime.now().millisecondsSinceEpoch;
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    _changes.value++; // every visible ComboIcon (list, dialog, edit) reloads
  }

  @override
  State<ComboIcon> createState() => _ComboIconState();
}

class _ComboIconState extends State<ComboIcon> {
  int _stage = 0;

  @override
  void initState() {
    super.initState();
    ComboIcon._changes.addListener(_onIconChanged);
  }

  @override
  void dispose() {
    ComboIcon._changes.removeListener(_onIconChanged);
    super.dispose();
  }

  void _onIconChanged() {
    if (!mounted) return;
    // restart from png → jpg again (an earlier failure left _stage at 2)
    setState(() => _stage = 0);
  }

  @override
  void didUpdateWidget(covariant ComboIcon old) {
    super.didUpdateWidget(old);
    if (old.comboId != widget.comboId) _stage = 0;
  }

  String get _currentUrl {
    final ext = _stage == 0 ? 'png' : 'jpg';
    final base = ApiService.productIconProxyUrl(widget.comboId, extension: ext);
    final v = ComboIcon._versions[widget.comboId];
    if (v == null) return base;
    return base.contains('?') ? '$base&v=$v' : '$base?v=$v';
  }

  String _versioned(String base) {
    final v = ComboIcon._versions[widget.comboId];
    if (v == null) return base;
    return base.contains('?') ? '$base&v=$v' : '$base?v=$v';
  }

  void _onError(Object error) {
    debugPrint('ComboIcon load failed [$_currentUrl]: $error');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _stage++);
    });
  }

  @override
  Widget build(BuildContext context) {
    // width / height may be double.infinity (fill the parent) → resolve to
    // the real size so the loader / placeholder icon never get infinite size.
    return LayoutBuilder(
      builder: (context, c) {
        double resolve(double want, double max) {
          if (want.isFinite) return want;
          return max.isFinite ? max : 120.0;
        }

        final w = resolve(widget.width, c.maxWidth);
        final h = resolve(widget.height, c.maxHeight);

        final files = widget.imageFiles;
        final known =
            files == null ? null : productImageFileFor(files, widget.comboId);
        // File list known and this icon is not in it -> nothing to request.
        if (files != null && known == null) return _placeholder(w, h);
        if (files == null && _stage >= 2) return _placeholder(w, h);
        final url =
            known != null ? _versioned(productIconFileUrl(known)) : _currentUrl;

        return Image.network(
          url,
          key: ValueKey(url),
          width: w,
          height: h,
          fit: widget.fit,
          errorBuilder: (context, error, stackTrace) {
            if (files == null)
              _onError(error); // png -> jpg guess only if unknown
            return _placeholder(w, h);
          },
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            final side = (w < h ? w : h) * 0.35;
            return SizedBox(
              width: w,
              height: h,
              child: Center(
                child: SizedBox(
                  width: side,
                  height: side,
                  child: const CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: _cPrimary,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _placeholder(double w, double h) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: const Color(0xFFF0F2F7),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Icon(
      Icons.inventory_2_outlined,
      size: (w < h ? w : h) * 0.45,
      color: const Color(0xFF9CA3AF),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO DETAILS PAGE · PRICE HISTORY · PRICE GRAPH
// ─────────────────────────────────────────────────────────────────────────────

/// Thin dashed divider used inside the price cards.
class _CDashedLine extends StatelessWidget {
  final bool vertical;
  final Color color;
  const _CDashedLine({this.vertical = false, this.color = _cBorder});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: vertical ? 1 : double.infinity,
      height: vertical ? null : 1,
      child: CustomPaint(painter: _CDashedLinePainter(vertical, color)),
    );
  }
}

class _CDashedLinePainter extends CustomPainter {
  final bool vertical;
  final Color color;
  _CDashedLinePainter(this.vertical, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = color
          ..strokeWidth = 1.2;
    const dash = 4.0, gap = 3.0;
    final length = vertical ? size.height : size.width;
    for (double d = 0; d < length; d += dash + gap) {
      final end = (d + dash).clamp(0.0, length);
      if (vertical) {
        canvas.drawLine(Offset(0.5, d), Offset(0.5, end), paint);
      } else {
        canvas.drawLine(Offset(d, 0.5), Offset(end, 0.5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CDashedLinePainter old) =>
      old.vertical != vertical || old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO DETAILS PAGE  (full screen — same layout as ProductDetailsPage)
//   Tabs : Price Details · Combo Info · Products
//   Price Details → hero card, price cards, pricing limits, purchase cost,
//                   price history (get_combo_price_history → graph + tables)
// ─────────────────────────────────────────────────────────────────────────────
class _CInfoField {
  final String label;
  final String value;
  final Color? color;
  final bool full;
  const _CInfoField(this.label, this.value, {this.color, this.full = false});
}

/// "22 Nov 2026 - 12:55 PM" (accepts yyyy-MM-dd HH:mm:ss or dd/MM/yyyy HH:mm:ss)
String _comboStamp(String raw, {bool shortYear = false}) {
  final s = raw.trim();
  if (s.isEmpty || s == 'null') return '';
  DateTime? d = DateTime.tryParse(s);
  if (d == null) {
    for (final f in const [
      'dd/MM/yyyy hh:mm:ss a', // 28/02/2026 03:08:13 PM
      'dd/MM/yyyy HH:mm:ss', // 21/01/2026 03:09:20
      'dd/MM/yyyy hh:mm a',
    ]) {
      try {
        d = DateFormat(f).parse(s);
        break;
      } catch (_) {}
    }
  }
  if (d == null) return s;
  return DateFormat(
    shortYear ? 'dd MMM yy - hh:mm a' : 'dd MMM yyyy - hh:mm a',
  ).format(d);
}

/// Read-only price cards, identical to the ones on the combo details page
/// (Price Details tab). Used by the edit screen when a combo already has a
/// price, so prices are shown instead of being edited on their own.
class ComboSpuPriceCards extends StatelessWidget {
  final Combo combo;
  final ApiService api;

  /// Edit screen only. When set, every saved price card gets a delete button
  /// that calls this with the price's spu_id (same idea as the product edit
  /// form). The details page leaves it null → read-only cards.
  final void Function(String spuId)? onDelete;

  /// spu_ids deleted in this session (hidden from the list).
  final Set<String> hiddenSpuIds;

  /// spu_ids whose delete call is running (button shows a spinner).
  final Set<String> busySpuIds;

  const ComboSpuPriceCards({
    super.key,
    required this.combo,
    required this.api,
    this.onDelete,
    this.hiddenSpuIds = const {},
    this.busySpuIds = const {},
  });

  /// All saved prices of the combo (newest API shape first).
  static List<ComboPrice> pricesOf(Combo c) =>
      c.spuPrices.isNotEmpty
          ? c.spuPrices
          : (c.currentPrice != null ? [c.currentPrice!] : <ComboPrice>[]);

  static bool hasPrice(Combo c) => pricesOf(c).isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final prices =
        pricesOf(combo).where((p) => !hiddenSpuIds.contains(p.spuId)).toList();
    final page = _ComboDetailsPage(combo: combo, api: api, onViewIcon: () {});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < prices.length; i++)
          page._spuPriceCard(
            prices[i],
            i,
            onDelete:
                (onDelete != null && prices[i].spuId.isNotEmpty)
                    ? () => onDelete!(prices[i].spuId)
                    : null,
            deleteBusy: busySpuIds.contains(prices[i].spuId),
          ),
      ],
    );
  }
}

/// Opens the combo details page (Price Details · Combo Info · Products)
/// for [comboId] from any screen. [initialTab]: 0 = Price Details.
Future<void> openComboInfoScreen(
  BuildContext context,
  String comboId, {
  int initialTab = 0,
}) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final api = ApiService();

  final loader = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder:
        (_) => const PopScope(
          canPop: false,
          child: Center(child: CircularProgressIndicator(color: _cPrimary)),
        ),
  );
  navigator.push(loader);

  Combo? combo;
  String error = 'Failed to load combo details';
  try {
    final data = await api.callApi(
      requestTag: 'get_combo_details',
      vcon: {'combo_id': comboId},
    );
    final content = data['content'];
    if (content is Map && content['error'] != true && content['combo'] is Map) {
      combo = Combo.fromDetailsJson(
        Map<String, dynamic>.from(content['combo'] as Map),
      );
    } else if (content is Map && content['message'] != null) {
      error = content['message'].toString();
    }
  } catch (e) {
    error = e.toString().replaceFirst('Exception: ', '');
  }

  if (loader.isActive) navigator.removeRoute(loader);
  if (!context.mounted) return;

  final loaded = combo;
  if (loaded == null) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: _cDanger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    return;
  }

  navigator.push(
    MaterialPageRoute(
      builder:
          (_) => _ComboDetailsPage(
            combo: loaded,
            api: api,
            initialTab: initialTab,
            onViewIcon:
                () => showDialog(
                  context: navigator.context,
                  builder:
                      (_) => ProductIconPreviewDialog(
                        productId: loaded.apiProductId,
                        productName: loaded.comboName,
                        imageFiles: loaded.imageFiles,
                        onChanged: () => ComboIcon.refresh(loaded.apiProductId),
                      ),
                ),
          ),
    ),
  );
}

class _ComboDetailsPage extends StatelessWidget {
  final Combo combo;
  final ApiService api;
  final VoidCallback onViewIcon;
  final int initialTab;

  const _ComboDetailsPage({
    required this.combo,
    required this.api,
    required this.onViewIcon,
    this.initialTab = 0,
  });

  // ── formatting helpers ────────────────────────────────────────────────
  String _fmtDateTime(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '-';
    final parsed = DateTime.tryParse(s);
    if (parsed == null) return s;
    return DateFormat('dd MMM yyyy, hh:mm a').format(parsed);
  }

  String _fmtDay(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '-';
    final parsed = DateTime.tryParse(s);
    if (parsed == null) return s;
    return DateFormat('dd MMM yyyy').format(parsed);
  }

  String _num(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  String _money(double? v) => (v == null || v == 0) ? '—' : '₹${_num(v)}';

  String _qty(double v) =>
      v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

  Color _stockColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('out')) return _cDanger;
    if (s.contains('good')) return _cSuccess;
    if (s.contains('moving') || s.contains('low')) return _cWarning;
    if (s.contains('new')) return _cInfo;
    return _cGray;
  }

  Color get _approvalColor =>
      combo.isRejected ? _cDanger : (combo.isPending ? _cWarning : _cSuccess);

  @override
  Widget build(BuildContext context) {
    final c = combo;
    final label =
        c.comboDisplayName.isNotEmpty ? c.comboDisplayName : c.comboName;
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          titleSpacing: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _cInk),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Row(
            children: [
              GestureDetector(
                onTap: onViewIcon,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: ComboIcon(
                    comboId: c.apiProductId,
                    imageFiles: c.imageFiles,
                    width: 38,
                    height: 38,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _cInk,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      'ID: ${c.comboProductId}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: _cSub,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(49),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const TabBar(
                  labelColor: _cPrimary,
                  unselectedLabelColor: _cSub,
                  indicatorColor: _cPrimary,
                  indicatorWeight: 2.4,
                  labelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                  unselectedLabelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  tabs: [
                    Tab(text: 'Price Details'),
                    Tab(text: 'Combo Info'),
                    Tab(text: 'Products'),
                  ],
                ),
                Container(height: 1, color: _cBorder),
              ],
            ),
          ),
        ),
        body: Builder(
          builder:
              (ctx) => TabBarView(
                children: [
                  _buildPriceDetailsTab(ctx),
                  _buildComboInfoTab(ctx),
                  _buildProductsTab(ctx),
                ],
              ),
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // HERO CARD (name + chips + stock)
  // ───────────────────────────────────────────────────────────────────────
  Widget _infoHero() {
    final c = combo;
    final sub = [
      c.categoryName,
      c.area.trim(),
    ].where((e) => e.isNotEmpty).join(' · ');
    final stockStatus = (c.stockStatus ?? '').trim();
    final out = stockStatus.toLowerCase().contains('out');

    Widget stat(String t, String v, Color col) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _cSub,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            v,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: col,
            ),
          ),
        ],
      ),
    );

    return Container(
      decoration: _infoCardDeco,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onViewIcon,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: ComboIcon(
                      comboId: c.apiProductId,
                      imageFiles: c.imageFiles,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.comboName,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: _cInk,
                          height: 1.25,
                        ),
                      ),
                      if (sub.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          sub,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _cSub,
                          ),
                        ),
                      ],
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _infoChip(
                            c.active ? 'Active' : 'Inactive',
                            c.active ? _cSuccess : _cDanger,
                          ),
                          if (c.hidden) _infoChip('Hidden', _cWarning),
                          _infoChip(
                            c.isRejected
                                ? 'Rejected'
                                : (c.isPending
                                    ? 'Approval pending'
                                    : 'Approved'),
                            _approvalColor,
                          ),
                          _infoChip('Combo', _cGray),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const _CDashedLine(),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: stat(
                    'Combos in stock',
                    c.currentStock == null
                        ? 'Not available'
                        : '${c.currentStock}',
                    c.currentStock == null ? _cSub : (out ? _cDanger : _cInk),
                  ),
                ),
                if (stockStatus.isNotEmpty) ...[
                  const _CDashedLine(vertical: true),
                  Expanded(
                    child: stat(
                      'Stock status',
                      stockStatus,
                      _stockColor(stockStatus),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // PRICE DETAILS TAB
  // ───────────────────────────────────────────────────────────────────────
  Widget _spuPriceCard(
    ComboPrice s,
    int i, {
    VoidCallback? onDelete,
    bool deleteBusy = false,
  }) {
    return _priceCardShell(
      productType: 'Combo',
      number: i + 1,
      toDate: s.toDate,
      priceLabel: 'Nativer price',
      priceColor: _cSuccess,
      price: s.nativerPrice,
      mrp: s.marketPrice,
      validity: _fmtValidity(s.fromDate, s.toDate),
      typeBadge: 'Regular',
      typeColor: _cSuccess,
      typeIcon: Icons.sell_outlined,
      isApp: s.isAppListing,
      isInternal: s.isInternalListing,
      isCurrent: s.isCurrent,
      status: s.status,
      staffName: s.staffName,
      createdAt: s.priceCreatedAt,
      approvedByName: s.approvedByName,
      approvedAt: s.approvedAt,
      rejectionReason: s.rejectionReason,
      onDelete: onDelete,
      deleteBusy: deleteBusy,
    );
  }

  Widget _buildPriceDetailsTab(BuildContext ctx) {
    final c = combo;
    final index = c.comboIndex;
    final prices =
        c.spuPrices.isNotEmpty
            ? c.spuPrices
            : (c.currentPrice != null ? [c.currentPrice!] : <ComboPrice>[]);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        40 + MediaQuery.of(ctx).padding.bottom + 40,
      ),
      children: [
        _infoHero(),
        const SizedBox(height: 16),
        if (c.warning)
          _infoBanner(
            Icons.warning_amber_rounded,
            'Price validity warning',
            c.warningText,
            _cWarning,
          ),
        for (var i = 0; i < prices.length; i++) _spuPriceCard(prices[i], i),
        if (prices.isEmpty) ...[
          _detailCard([_detailRow('Price', 'Not set', valueColor: _cSub)]),
          const SizedBox(height: 16),
        ],
        if (index != null) ...[
          _detailSectionLabel('Pricing & Limits'),
          _twoStatCard(
            'Product price limit',
            _money(index.productPriceLimit),
            _cInfo,
            'Buffer price',
            _money(index.bufferPrice),
            _cWarning,
          ),
          const SizedBox(height: 16),
        ],
        ..._purchaseCostSection(),
        _detailSectionLabel('Price History'),
        _ComboPriceHistory(api: api, comboId: c.comboProductId),
      ],
    );
  }

  /// Purchase cost (sum of the latest purchase bill of every child product)
  /// and the recommended sales price derived from it.
  List<Widget> _purchaseCostSection() {
    final pc = combo.purchaseCost;
    if (pc == null) return const [];
    final missing = pc.missingNames;

    return [
      _detailSectionLabel('Purchase Cost & Recommended Price'),
      _twoStatCard(
        'Purchase cost',
        _money(pc.purchasePrice),
        _cInk,
        'Recommended price',
        _money(pc.recommendedSalesPrice),
        _cSuccess,
      ),
      if (!pc.isComplete && missing.isNotEmpty) ...[
        const SizedBox(height: 10),
        _infoBanner(
          Icons.warning_amber_rounded,
          'Recommended price unavailable',
          'No purchase bill for: ${missing.join(', ')}',
          _cWarning,
        ),
      ],
      if (pc.children.isNotEmpty) ...[
        const SizedBox(height: 10),
        _detailSectionLabel('Cost breakdown (${pc.children.length} products)'),
        _detailCard([for (final ch in pc.children) _costRow(ch)]),
      ],
      const SizedBox(height: 16),
    ];
  }

  /// Two label-over-value stats side by side in ONE card, split by a dashed
  /// divider (same look as the hero card's stock row).
  Widget _twoStatCard(
    String l1,
    String v1,
    Color c1,
    String l2,
    String v2,
    Color c2,
  ) {
    Widget stat(String t, String v, Color col) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _cSub,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              v,
              maxLines: 1,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: col,
              ),
            ),
          ),
        ],
      ),
    );

    return Container(
      decoration: _infoCardDeco,
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: stat(l1, v1, c1)),
            const _CDashedLine(vertical: true),
            Expanded(child: stat(l2, v2, c2)),
          ],
        ),
      ),
    );
  }

  Widget _costRow(ComboPurchaseChild ch) {
    final date = ch.billDate.trim().isEmpty ? '' : _fmtDay(ch.billDate);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ch.productName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _cInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  ch.hasPurchase
                      ? '${_qty(ch.qsQty)} × ₹${(ch.unitPrice ?? 0).toStringAsFixed(2)}'
                          '${date.isNotEmpty ? ' · $date' : ''}'
                      : 'No purchase bill found',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: ch.hasPurchase ? _cSub : _cWarning,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            ch.hasPurchase ? '₹${ch.purchasePrice!.toStringAsFixed(2)}' : '—',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _cInk,
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // PRODUCTS TAB
  // ───────────────────────────────────────────────────────────────────────
  Widget _buildProductsTab(BuildContext ctx) {
    final index = combo.comboIndex;
    final items = combo.mergedProducts;

    return ColoredBox(
      color: const Color(0xFFF4F6F6),
      child:
          items.isEmpty
              ? const Center(
                child: Text(
                  'No products found in this combo',
                  style: TextStyle(color: _cSub, fontSize: 12.5),
                ),
              )
              : ListView.separated(
                padding: EdgeInsets.fromLTRB(
                  12,
                  12,
                  12,
                  40 + MediaQuery.of(ctx).padding.bottom + 40,
                ),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final p = items[i];
                  final maxWt =
                      (index != null && i < index.maxWeightLimit.length)
                          ? '${_num(index.maxWeightLimit[i])} Kg'
                          : '-';
                  final stockText =
                      p.stockAvailable == null
                          ? '-'
                          : '${_qty(p.stockAvailable!)} ${p.qsUnit}'.trim();
                  final status = (p.stockStatus ?? '').trim();
                  return _infoCard(
                    icon: Icons.inventory_2_outlined,
                    title: '${i + 1}. ${p.productName}',
                    child: _fieldGrid([
                      _CInfoField(
                        'Display name',
                        p.displayName.trim().isEmpty ? '-' : p.displayName,
                        full: true,
                      ),
                      // Alias + Tamil name share one row (alias goes full
                      // width when there is no Tamil name).
                      _CInfoField(
                        'Alias name',
                        p.aliasName.trim().isEmpty ? '-' : p.aliasName,
                        full: p.tamilName.isEmpty,
                      ),
                      if (p.tamilName.isNotEmpty)
                        _CInfoField('Tamil name', p.tamilName),
                      _CInfoField(
                        'Qty / Unit',
                        '${_num(p.productQty)} ${p.unit}',
                      ),
                      _CInfoField('Max weight', maxWt, color: _cInfo),
                      if (p.stockAvailable != null || status.isNotEmpty) ...[
                        _CInfoField(
                          'Available stock',
                          stockText,
                          color: p.inStock == false ? _cDanger : null,
                        ),
                        _CInfoField(
                          'Sets possible',
                          p.setsPossible == null ? '-' : '${p.setsPossible}',
                        ),
                        if (status.isNotEmpty)
                          _CInfoField(
                            'Stock status',
                            status,
                            color: _stockColor(status),
                          ),
                      ],
                      // Stock status + Last purchase share one row (last
                      // purchase goes full width when there is no status).
                      if (p.purchasePrice != null)
                        _CInfoField(
                          'Last purchase',
                          '₹${_num(p.purchasePrice!)}'
                              '${(p.purchaseBillDate ?? '').isNotEmpty ? '  ·  ${_fmtDay(p.purchaseBillDate)}' : ''}',
                          full: status.isEmpty,
                        )
                      else
                        _CInfoField(
                          'Last purchase',
                          'No purchase bill found',
                          color: _cWarning,
                          full: status.isEmpty,
                        ),
                    ]),
                  );
                },
              ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────
  // COMBO INFO TAB
  // ───────────────────────────────────────────────────────────────────────
  Widget _buildComboInfoTab(BuildContext ctx) {
    final c = combo;
    final sameName =
        c.comboDisplayName.trim().isEmpty ||
        c.comboDisplayName.trim() == c.comboName.trim();
    final listing = (c.listingStatus ?? '').trim();
    final listingColor =
        c.isDelisted
            ? _cDanger
            : (c.isPreorderListing
                ? _cPrimary
                : (c.warning ? _cWarning : _cSuccess));
    final price = c.currentPrice;

    return ColoredBox(
      color: const Color(0xFFF4F6F6),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          12,
          12,
          12,
          40 + MediaQuery.of(ctx).padding.bottom + 40,
        ),
        children: [
          if (c.isRejected)
            _infoBanner(
              Icons.flag_rounded,
              'Combo Rejected',
              c.rejectionReason ?? 'No reason provided',
              _cDanger,
            ),
          if (c.warning)
            _infoBanner(
              Icons.warning_amber_rounded,
              'Warning',
              c.warningText,
              _cWarning,
            ),
          _infoCard(
            icon: Icons.info_outline_rounded,
            title: 'Combo details',
            child: _fieldGrid([
              _CInfoField(
                'Display name',
                sameName ? 'Same as combo name' : c.comboDisplayName,
                color: sameName ? _cSub : null,
                full: true,
              ),
              if ((c.comboTamilName ?? '').isNotEmpty)
                _CInfoField('Tamil name', c.comboTamilName!),
              if ((c.comboAliasName ?? '').isNotEmpty)
                _CInfoField('Alias name', c.comboAliasName!),
              _CInfoField('Category', c.categoryName),
              _CInfoField('Qty / Unit', c.qtyLabel),
              _CInfoField('Products', '${c.itemCount}'),
              _CInfoField('Area', c.area.trim()),
              _CInfoField(
                'Description',
                c.description.isNotEmpty
                    ? c.description
                    : 'No description added',
                color: c.description.isNotEmpty ? null : _cSub,
                full: true,
              ),
            ]),
          ),
          const SizedBox(height: 10),
          _infoCard(
            icon: Icons.storefront_outlined,
            title: 'Listing',
            child: _fieldGrid([
              if (listing.isNotEmpty)
                _CInfoField('Listing status', listing, color: listingColor),
              _CInfoField(
                'Preorder',
                c.preorder == 1
                    ? 'Stock dependent'
                    : c.preorder == 2
                    ? 'Stock independent'
                    : 'Not available',
              ),
              if ((c.orderType ?? '').isNotEmpty)
                _CInfoField('Order type', c.orderType!),
              if ((c.priceValidTill ?? '').isNotEmpty)
                _CInfoField('Price valid till', _fmtDay(c.priceValidTill)),
              if (price != null) ...[
                _CInfoField(
                  'App listing',
                  price.isAppListing ? 'Yes' : 'No',
                  color: price.isAppListing ? _cSuccess : _cSub,
                ),
                _CInfoField(
                  'Internal listing',
                  price.isInternalListing ? 'Yes' : 'No',
                  color: price.isInternalListing ? _cSuccess : _cSub,
                ),
              ],
              if (c.isDelisted)
                _CInfoField(
                  'Delist reason',
                  c.delistReasonText,
                  color: _cDanger,
                  full: true,
                ),
            ]),
          ),
          const SizedBox(height: 10),
          _infoCard(
            icon: Icons.toggle_on_outlined,
            title: 'Status & approval',
            child: _fieldGrid([
              _CInfoField(
                'Active',
                c.active ? 'Yes' : 'No',
                color: c.active ? _cSuccess : _cDanger,
              ),
              _CInfoField(
                'Hidden',
                c.hidden ? 'Yes' : 'No',
                color: c.hidden ? _cWarning : _cSub,
              ),
              _CInfoField(
                'Approval status',
                c.approvalLabel,
                color: _approvalColor,
              ),
              if ((c.updatedByName ?? '').isNotEmpty)
                _CInfoField('Updated by', c.updatedByName!),
              if (c.createdAt.isNotEmpty)
                _CInfoField('Created at', _fmtDateTime(c.createdAt)),
              if (c.updatedAt.isNotEmpty)
                _CInfoField('Updated at', _fmtDateTime(c.updatedAt)),
              if ((c.approvedByName ?? '').isNotEmpty)
                _CInfoField('Reviewed by', c.approvedByName!),
              if ((c.approvedAt ?? '').isNotEmpty)
                _CInfoField('Reviewed at', _fmtDateTime(c.approvedAt)),
            ]),
          ),
        ],
      ),
    );
  }

  // ── Building blocks copied from ProductDetailsPage ────────────────────
  BoxDecoration get _infoCardDeco => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: const Color(0xFFE6EAF0)),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.05),
        blurRadius: 10,
        offset: const Offset(0, 3),
      ),
    ],
  );

  Widget _infoCard({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    return Container(
      decoration: _infoCardDeco,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 0),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: _cSuccess.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 14, color: const Color(0xFF0A7A55)),
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _cInk,
                  ),
                ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }

  Widget _infoChip(String text, Color c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: c.withOpacity(0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: c,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoBanner(IconData icon, String title, String text, Color c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.withOpacity(0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: c),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: c,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    text,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: _cInk,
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

  /// Two label-over-value fields per row; `full` fields take the whole row.
  Widget _fieldGrid(List<_CInfoField> fields) {
    final rows = <Widget>[];
    var i = 0;
    while (i < fields.length) {
      final f = fields[i];
      if (f.full) {
        rows.add(_fieldCell(f));
        i++;
      } else {
        final next =
            (i + 1 < fields.length && !fields[i + 1].full)
                ? fields[i + 1]
                : null;
        rows.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _fieldCell(f)),
              const SizedBox(width: 12),
              Expanded(
                child: next == null ? const SizedBox() : _fieldCell(next),
              ),
            ],
          ),
        );
        i += next == null ? 1 : 2;
      }
      rows.add(const SizedBox(height: 11));
    }
    if (rows.isNotEmpty) rows.removeLast();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows,
      ),
    );
  }

  Widget _fieldCell(_CInfoField f) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          f.label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: _cSub,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          f.value.isEmpty ? '-' : f.value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            height: 1.3,
            color: f.color ?? _cInk,
          ),
        ),
      ],
    );
  }

  String _fmtValidity(
    String fromDate,
    String toDate, {
    String? fromTime,
    String? toTime,
  }) {
    String one(String date, String? time) {
      final d = date.trim();
      if (d.isEmpty) return '-';
      final parsed = DateTime.tryParse(
        (time == null || time.isEmpty) ? d : '$d $time',
      );
      if (parsed == null) return d;
      return (time == null || time.isEmpty)
          ? DateFormat('dd MMM yyyy').format(parsed)
          : DateFormat('dd MMM yyyy, hh:mm a').format(parsed);
    }

    return '${one(fromDate, fromTime)} → ${one(toDate, toTime)}';
  }

  /// Solid corner ribbon (top-right): Regular (spu_prices) / Offer (offer_prices).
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

  /// Small pill next to the "Nativer price" title = product.type
  /// (Regular / Live / Nativer …) from the response.
  Widget _priceTypeBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  /// Small round serial-number badge (1, 2, 3 …) on top of each price card.
  Widget _priceNumberBadge(int n) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _cPrimary.withOpacity(0.12),
        shape: BoxShape.circle,
        border: Border.all(color: _cPrimary.withOpacity(0.35)),
      ),
      child: Text(
        '$n',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: _cPrimary,
          height: 1.0,
        ),
      ),
    );
  }

  /// Days left until the price's end date → coloured badge at the row end.
  /// Expired / not current → grey "Expired".
  Widget _daysLeftBadge(String toDate, {required bool isCurrent}) {
    final end = DateTime.tryParse(toDate.trim());
    if (end == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final endDay = DateTime.utc(end.year, end.month, end.day);
    final days = endDay.difference(today).inDays;

    late final String label;
    late final Color color;
    late final IconData icon;
    if (!isCurrent || days < 0) {
      label = 'Expired';
      color = _cGray;
      icon = Icons.history_rounded;
    } else if (days == 0) {
      label = 'Ends today';
      color = _cDanger;
      icon = Icons.schedule_rounded;
    } else {
      label = days == 1 ? '1 day left' : '$days days left';
      color = days <= 15 ? _cWarning : _cSuccess;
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

  /// Rounded info chip (validity / listing / expired).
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

  /// One half of the footer: status / "Submitted" + name + date-time.
  Widget _priceStamp({
    required IconData icon,
    required String title,
    required Color color,
    required Color titleColor,
    required Color nameColor,
    required String name,
    required String when,
  }) {
    final who = name.trim();
    final at =
        when.trim().isEmpty
            ? ''
            : _comboStamp(when, shortYear: true).replaceFirst(' - ', ' · ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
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
                      text: '$title : ',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: titleColor,
                      ),
                    ),
                    TextSpan(
                      text: who.isEmpty ? '—' : who,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: nameColor,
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
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: _cSub,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _priceCardShell({
    required int number,
    required String toDate,
    required String productType, // product.type → badge next to the title
    required String priceLabel,
    required Color priceColor,
    required double price,
    required double mrp,
    required String validity,
    required String typeBadge,
    required Color typeColor,
    required IconData typeIcon,
    required bool isApp,
    required bool isInternal,
    required bool isCurrent,
    required String status, // '' | approved | pending | rejected
    required String staffName,
    required String createdAt,
    required String approvedByName,
    required String approvedAt,
    String? rejectionReason,
    VoidCallback? onDelete, // edit screen only → shows a delete button
    bool deleteBusy = false,
  }) {
    final isRejected = status == 'rejected';
    final isPending = status == 'pending';
    final statusColor =
        isRejected ? _cDanger : (isPending ? _cWarning : _cSuccess);
    final statusShort = isRejected ? 'Rej' : (isPending ? 'Pend' : 'Appr');
    final statusIcon =
        isRejected
            ? Icons.close_rounded
            : (isPending ? Icons.hourglass_top_rounded : Icons.check_rounded);
    final listing = <String>[if (isApp) 'App', if (isInternal) 'Internal'];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFCBD2DF), width: 1.3),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.10),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── TOP : number · price · title+type · listing · validity+days ──
            Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Row 1 : serial number circle + price + MRP (same row)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _priceNumberBadge(number),
                          const SizedBox(width: 10),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '₹${_priceNum(price)}',
                                style: TextStyle(
                                  fontSize: 30,
                                  fontWeight: FontWeight.w900,
                                  color: priceColor,
                                  height: 1.05,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text.rich(
                                TextSpan(
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _cGray,
                                  ),
                                  children: [
                                    const TextSpan(
                                      text: 'MRP',
                                      style: TextStyle(
                                        decoration: TextDecoration.lineThrough,
                                        decorationColor: _cGray,
                                      ),
                                    ),
                                    TextSpan(text: ' ₹${_priceNum(mrp)}'),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // Row 2 : title + type badge (product.type) + list badge
                      // starts right under the ₹ symbol (22 circle + 10 gap = 32)
                      Padding(
                        padding: const EdgeInsets.only(left: 32),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              priceLabel,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _cSub,
                              ),
                            ),
                            if (productType.trim().isNotEmpty)
                              _priceTypeBadge(productType.trim(), _cPrimary),
                            listing.isEmpty
                                ? _priceChip(
                                  Icons.inventory_2_outlined,
                                  'List: None',
                                  bg: const Color(0xFFF0F3F3),
                                  fg: _cSub,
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
                      // Row 3 : validity badge + days-left badge right next to it
                      // starts right under the ₹ symbol, like the title row
                      Padding(
                        padding: const EdgeInsets.only(left: 32),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _priceChip(
                              Icons.calendar_today_outlined,
                              validity,
                              bg: const Color(0xFFF0F3F3),
                              fg: _cInk,
                            ),
                            _daysLeftBadge(toDate, isCurrent: isCurrent),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (onDelete != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3, right: 8),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: deleteBusy ? null : onDelete,
                            child: Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _cDanger.withOpacity(0.08),
                              ),
                              child:
                                  deleteBusy
                                      ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: _cDanger,
                                        ),
                                      )
                                      : const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 17,
                                        color: _cDanger,
                                      ),
                            ),
                          ),
                        ),
                      _priceCornerRibbon(typeBadge, typeColor, typeIcon),
                    ],
                  ),
                ),
              ],
            ),
            const _CDashedLine(),
            // ── FOOTER : approval | submitted (same shade, 1 : 1) ──
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Container(
                      color: _kPriceFooterShade,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      child: _priceStamp(
                        icon: statusIcon,
                        title: statusShort,
                        color: statusColor,
                        titleColor: _cSub, // light black label
                        nameColor: statusColor, // green when approved
                        name: isPending ? '' : approvedByName,
                        when: isPending ? '' : approvedAt,
                      ),
                    ),
                  ),
                  Container(width: 1.5, color: Colors.white),
                  Expanded(
                    child: Container(
                      color: _kPriceFooterShade,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      child: _priceStamp(
                        icon: Icons.person_rounded,
                        title: 'Sub',
                        color: _cGray,
                        titleColor: _cSub, // light black label
                        nameColor: _cInk, // black name
                        name: staffName,
                        when: createdAt,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // ── REJECTION DETAILS ──
            if (isRejected)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                color: _cDanger.withOpacity(0.07),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 17,
                      color: _cDanger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Rejection Details',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: _cDanger,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            (rejectionReason ?? '').trim().isEmpty
                                ? 'No reason provided'
                                : rejectionReason!.trim(),
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: _cInk,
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
      ),
    );
  }

  /// 123.0 -> "123", 123.5 -> "123.50"
  String _priceNum(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  Widget _detailSectionLabel(String title) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 7),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: _cSub,
        letterSpacing: 0.2,
      ),
    ),
  );

  Widget _detailCard(List<Widget> rows) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(children: rows),
    );
  }

  Widget _detailRow(
    String label,
    String value, {
    Color? valueColor,
    bool bold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: _cSub,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.left,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                color: valueColor ?? _cInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO PRICE HISTORY  (get_combo_price_history → graph + Purchase / Regular)
// ─────────────────────────────────────────────────────────────────────────────
class _ComboPurchaseComp {
  final String billDate, name;
  final double? price;
  const _ComboPurchaseComp({
    required this.billDate,
    required this.name,
    required this.price,
  });
}

class _ComboPurchaseRec {
  final String date;
  final double? price;
  final bool complete;
  final List<String> boughtNames; // components bought on `date`
  final List<_ComboPurchaseComp> components; // all components of this record
  const _ComboPurchaseRec({
    required this.date,
    required this.price,
    required this.complete,
    required this.boughtNames,
    this.components = const [],
  });
}

class _ComboSpuRec {
  final String fromDate, toDate, staffName, createdAt;
  final double nativer, market;
  const _ComboSpuRec({
    required this.fromDate,
    required this.toDate,
    required this.nativer,
    required this.market,
    required this.staffName,
    required this.createdAt,
  });
}

class _ComboPriceHistory extends StatefulWidget {
  final ApiService api;
  final String comboId;
  const _ComboPriceHistory({required this.api, required this.comboId});

  @override
  State<_ComboPriceHistory> createState() => _ComboPriceHistoryState();
}

class _ComboPriceHistoryState extends State<_ComboPriceHistory>
    with AutomaticKeepAliveClientMixin<_ComboPriceHistory> {
  @override
  bool get wantKeepAlive => true;

  int _seg = 0; // 0 purchase · 1 regular
  bool _loading = true;
  String? _error;
  List<_CGraphSeries> _graphSeries = [];
  List<_CGraphPoint> _graphPoints = [];
  List<_ComboPurchaseRec> _purchases = [];
  List<_ComboSpuRec> _regular = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  double? _d(dynamic v) => double.tryParse(v?.toString() ?? '');
  bool _b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.callApi(
        requestTag: 'get_combo_price_history',
        vcon: {'combo_id': widget.comboId, 'limit': 10},
      );
      final content = data['content'];
      if (content != null && content['error'] != true) {
        final purchases = <_ComboPurchaseRec>[];
        for (final e
            in (content['purchase_history']?['records'] as List? ?? const [])) {
          if (e is! Map) continue;
          final names = <String>[];
          final comps = <_ComboPurchaseComp>[];
          for (final comp in (e['components'] as List? ?? const [])) {
            if (comp is! Map) continue;
            final n = comp['product_name']?.toString() ?? '';
            if (_b(comp['bought_on_date']) && n.isNotEmpty) names.add(n);
            comps.add(
              _ComboPurchaseComp(
                billDate: (comp['bill_date'] ?? e['date'])?.toString() ?? '',
                name: n,
                price: _d(comp['purchase_price']),
              ),
            );
          }
          purchases.add(
            _ComboPurchaseRec(
              date: e['date']?.toString() ?? '',
              price: _d(e['purchase_price']),
              complete:
                  e.containsKey('is_complete') ? _b(e['is_complete']) : true,
              boughtNames: names,
              components: comps,
            ),
          );
        }

        final spu = <_ComboSpuRec>[];
        for (final e
            in (content['spu_history']?['records'] as List? ?? const [])) {
          if (e is! Map) continue;
          spu.add(
            _ComboSpuRec(
              fromDate: e['spu_from_date']?.toString() ?? '',
              toDate: e['spu_to_date']?.toString() ?? '',
              nativer: _d(e['nativer_price']) ?? 0,
              market: _d(e['market_price']) ?? 0,
              staffName: e['added_staff_name']?.toString() ?? '',
              createdAt: e['created_at']?.toString() ?? '',
            ),
          );
        }

        final gSeries = <_CGraphSeries>[];
        final gPoints = <_CGraphPoint>[];
        final graph = content['graph'];
        if (graph is Map) {
          for (final e in (graph['series'] as List? ?? const [])) {
            if (e is Map) {
              gSeries.add(
                _CGraphSeries(
                  key: e['key']?.toString() ?? '',
                  label: e['label']?.toString() ?? '',
                ),
              );
            }
          }
          for (final e in (graph['points'] as List? ?? const [])) {
            if (e is Map) {
              final vals = <String, double?>{};
              for (final sr in gSeries) {
                vals[sr.key] = _d(e[sr.key]);
              }
              gPoints.add(
                _CGraphPoint(
                  date: e['date']?.toString() ?? '',
                  values: vals,
                  margin: _d(e['margin_percent']),
                ),
              );
            }
          }
        }

        if (mounted) {
          setState(() {
            _purchases = purchases;
            _regular = spu;
            _graphSeries = gSeries;
            _graphPoints = gPoints;
          });
        }
      } else {
        throw Exception(content?['message'] ?? 'Failed to load price history');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmtDate(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '-';
    final parsed = DateTime.tryParse(s);
    if (parsed == null) return s;
    return DateFormat('dd MMM yy').format(parsed);
  }

  Widget _emptyState(String label) => Padding(
    padding: const EdgeInsets.all(24),
    child: Center(
      child: Text(
        'No $label records found',
        style: const TextStyle(
          fontSize: 13,
          color: _cSub,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );

  Widget _purchaseTable() {
    if (_purchases.isEmpty) return _emptyState('purchase');
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: _historyTable(
        columns: const ['Purchase Date', 'Purchase Price'],
        widths: const [140, 140],
        onRowTap: (i) => _showComponentsPopup(_purchases[i]),
        rows: [
          for (final r in _purchases)
            [
              _fmtDate(r.date),
              r.price == null
                  ? '-'
                  : '₹${r.price!.toStringAsFixed(2)}${r.complete ? '' : '\nIncomplete'}',
            ],
        ],
      ),
    );
  }

  void _showComponentsPopup(_ComboPurchaseRec rec) {
    showDialog(
      context: context,
      builder:
          (ctx) => Dialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Components · ${_fmtDate(rec.date)}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _cInk,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.pop(ctx),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: _cSub,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (rec.components.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'No component details available',
                        style: TextStyle(fontSize: 12.5, color: _cSub),
                      ),
                    )
                  else
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            for (int i = 0; i < rec.components.length; i++) ...[
                              if (i > 0) Container(height: 1, color: _cBorder),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 9,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: 70,
                                      child: Text(
                                        _fmtDate(rec.components[i].billDate),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: _cSub,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        rec.components[i].name.isEmpty
                                            ? '-'
                                            : rec.components[i].name,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: _cInk,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      rec.components[i].price == null
                                          ? '-'
                                          : '₹${rec.components[i].price!.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: _cInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _regularTable() {
    if (_regular.isEmpty) return _emptyState('regular price');
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: _historyTable(
        columns: const [
          'From Date',
          'To Date',
          'Nat Price',
          'MRP',
          'Submitted By',
        ],
        widths: const [84, 84, 76, 74, 110],
        rows: [
          for (final r in _regular)
            [
              _fmtDate(r.fromDate),
              _fmtDate(r.toDate),
              '₹${r.nativer.toStringAsFixed(2)}',
              '₹${r.market.toStringAsFixed(2)}',
              r.staffName.isEmpty
                  ? '-'
                  : '${r.staffName}\n${_fmtDate(r.createdAt)}',
            ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // keep-alive
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 30),
        child: Center(child: CircularProgressIndicator(color: _cPrimary)),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _cDanger),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    const names = ['Purchase', 'Regular'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_graphPoints.isNotEmpty)
          _CPriceGraph(series: _graphSeries, points: _graphPoints),
        const SizedBox(height: 14),
        Container(
          height: 38,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFEEF0F6),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: List.generate(names.length, (i) {
              final on = _seg == i;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _seg = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: on ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow:
                          on
                              ? [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.07),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                              : [],
                    ),
                    child: Text(
                      names[i],
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                        color: on ? _cInk : _cSub,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        _seg == 0 ? _purchaseTable() : _regularTable(),
      ],
    );
  }

  Widget _historyCellLine(String line, TextStyle style) {
    if (!line.startsWith('₹')) {
      return Text(line, maxLines: 1, softWrap: false, style: style);
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '₹\u00A0',
            style: style.copyWith(
              fontWeight: FontWeight.w500,
              color: style.color?.withOpacity(0.55),
            ),
          ),
          TextSpan(text: line.substring(1).trim(), style: style),
        ],
      ),
      maxLines: 1,
      softWrap: false,
    );
  }

  // Every '\n' segment is its own line; a line that is too wide for the
  // column shrinks instead of wrapping, so ₹ and the amount never split.
  Widget _historyCellText(String text, {required TextStyle style}) {
    final lines = text.split('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final line in lines)
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: _historyCellLine(line, style),
          ),
      ],
    );
  }

  Widget _historyTable({
    required List<String> columns,
    required List<double> widths,
    required List<List<String>> rows,
    void Function(int index)? onRowTap,
  }) {
    const borderWidth = 1.0;
    final rawSum = widths.fold<double>(0, (a, b) => a + b);
    final minBoxWidth = rawSum + borderWidth * 2;

    Widget buildTable(List<double> colWidths, double boxWidth) {
      return Container(
        width: boxWidth,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _cBorder, width: borderWidth),
        ),
        child: Column(
          children: [
            Container(
              color: _cBg,
              child: Row(
                children: List.generate(
                  columns.length,
                  (i) => SizedBox(
                    width: colWidths[i],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      child: Text(
                        columns[i],
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _cSub,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            for (int r = 0; r < rows.length; r++) ...[
              Container(height: 1, color: _cBorder),
              InkWell(
                onTap: onRowTap == null ? null : () => onRowTap(r),
                child: Row(
                  children: List.generate(
                    rows[r].length,
                    (i) => SizedBox(
                      width: colWidths[i],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        child: _historyCellText(
                          rows[r][i],
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _cInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        if (available.isFinite && available >= minBoxWidth) {
          final inner = available - borderWidth * 2;
          final scale = inner / rawSum;
          final colWidths = widths.map((w) => w * scale).toList();
          return buildTable(colWidths, available);
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: buildTable(widths, minBoxWidth),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRICE GRAPH  (get_combo_price_history → graph.series / graph.points)
// ─────────────────────────────────────────────────────────────────────────────
class _CGraphSeries {
  final String key, label;
  const _CGraphSeries({required this.key, required this.label});

  Color get color {
    switch (key) {
      case 'purchase_price':
        return _cWarning;
      case 'nativer_price':
        return _cPrimary;
      case 'market_price':
        return const Color(0xFF8B5CF6);
      case 'offer_price':
        return _cSuccess;
      default:
        return _cGray;
    }
  }
}

class _CGraphPoint {
  final String date; // yyyy-MM-dd
  final Map<String, double?> values;
  final double? margin; // margin_percent (when the API sends it)
  const _CGraphPoint({required this.date, required this.values, this.margin});

  String get shortDate {
    final d = DateTime.tryParse(date);
    return d == null ? date : DateFormat('dd MMM').format(d);
  }

  String get longDate {
    final d = DateTime.tryParse(date);
    return d == null ? date : DateFormat('dd MMM yyyy').format(d);
  }
}

class _CPriceGraph extends StatefulWidget {
  final List<_CGraphSeries> series;
  final List<_CGraphPoint> points;
  const _CPriceGraph({required this.series, required this.points});

  @override
  State<_CPriceGraph> createState() => _CPriceGraphState();
}

class _CPriceGraphState extends State<_CPriceGraph> {
  static const double _h = 210;
  int? _sel; // tapped point (defaults to the latest)

  String _money(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  void _pick(double dx, double width) {
    final n = widget.points.length;
    if (n == 0) return;
    final plot = width - _CGraphPainter.left - _CGraphPainter.right;
    if (n == 1 || plot <= 0) {
      setState(() => _sel = 0);
      return;
    }
    final i = ((dx - _CGraphPainter.left) / plot * (n - 1)).round();
    setState(() => _sel = i.clamp(0, n - 1));
  }

  @override
  Widget build(BuildContext context) {
    final pts = widget.points;
    final sel = (_sel ?? pts.length - 1).clamp(0, pts.length - 1);
    final point = pts[sel];

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _cBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.show_chart_rounded, size: 16, color: _cPrimary),
              SizedBox(width: 6),
              Text(
                'Price trend',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _cInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: _h,
            child: LayoutBuilder(
              builder: (context, c) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _pick(d.localPosition.dx, c.maxWidth),
                  onHorizontalDragUpdate:
                      (d) => _pick(d.localPosition.dx, c.maxWidth),
                  child: CustomPaint(
                    size: Size(c.maxWidth, _h),
                    painter: _CGraphPainter(
                      series: widget.series,
                      points: pts,
                      selected: sel,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          // readout of the selected date
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _cBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  point.longDate,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: _cInk,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    for (final sr in widget.series)
                      if (point.values[sr.key] != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: sr.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${sr.label}: ',
                              style: const TextStyle(
                                fontSize: 11,
                                color: _cSub,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '₹ ${_money(point.values[sr.key]!)}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _cInk,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                    if (point.margin != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.trending_up_rounded,
                            size: 11,
                            color: _cSuccess,
                          ),
                          const SizedBox(width: 5),
                          const Text(
                            'Margin: ',
                            style: TextStyle(
                              fontSize: 11,
                              color: _cSub,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            '${_money(point.margin!)}%',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _cInk,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // legend
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final sr in widget.series)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 14,
                      height: 3,
                      decoration: BoxDecoration(
                        color: sr.color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      sr.label,
                      style: const TextStyle(fontSize: 10.5, color: _cSub),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CGraphPainter extends CustomPainter {
  static const double left = 40, right = 12, top = 8, bottom = 22;

  final List<_CGraphSeries> series;
  final List<_CGraphPoint> points;
  final int selected;
  _CGraphPainter({
    required this.series,
    required this.points,
    required this.selected,
  });

  void _text(
    Canvas canvas,
    String t,
    Offset at, {
    TextAlign align = TextAlign.left,
    Color color = _cSub,
    double size = 9.5,
    FontWeight weight = FontWeight.w500,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(fontSize: size, color: color, fontWeight: weight),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    final dx =
        align == TextAlign.right
            ? at.dx - tp.width
            : (align == TextAlign.center ? at.dx - tp.width / 2 : at.dx);
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = points.length;
    if (n == 0) return;
    final w = size.width - left - right;
    final h = size.height - top - bottom;

    // y range (always starts at 0)
    double maxV = 0;
    for (final p in points) {
      for (final v in p.values.values) {
        if (v != null && v > maxV) maxV = v;
      }
    }
    if (maxV <= 0) maxV = 1;
    maxV *= 1.1;

    double xAt(int i) => n == 1 ? left + w / 2 : left + w * i / (n - 1);
    double yAt(double v) => top + h - (v / maxV) * h;

    // grid + y labels
    final grid =
        Paint()
          ..color = _cBorder
          ..strokeWidth = 1;
    for (var g = 0; g <= 4; g++) {
      final v = maxV * g / 4;
      final y = yAt(v);
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), grid);
      _text(
        canvas,
        v.round().toString(),
        Offset(left - 6, y),
        align: TextAlign.right,
      );
    }

    // x labels (max ~5)
    final step = (n / 5).ceil().clamp(1, n);
    for (var i = 0; i < n; i += step) {
      _text(
        canvas,
        points[i].shortDate,
        Offset(xAt(i), size.height - 8),
        align: TextAlign.center,
      );
    }
    if ((n - 1) % step != 0 && n > 1) {
      _text(
        canvas,
        points[n - 1].shortDate,
        Offset(xAt(n - 1), size.height - 8),
        align: TextAlign.center,
      );
    }

    // selected guide
    canvas.drawLine(
      Offset(xAt(selected), top),
      Offset(xAt(selected), top + h),
      Paint()
        ..color = _cPrimary.withOpacity(0.25)
        ..strokeWidth = 1.2,
    );

    // lines + dots
    for (final sr in series) {
      final line =
          Paint()
            ..color = sr.color
            ..strokeWidth = 2.2
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round;
      final path = Path();
      var started = false;
      for (var i = 0; i < n; i++) {
        final v = points[i].values[sr.key];
        if (v == null) continue;
        final o = Offset(xAt(i), yAt(v));
        if (!started) {
          path.moveTo(o.dx, o.dy);
          started = true;
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      canvas.drawPath(path, line);
      for (var i = 0; i < n; i++) {
        final v = points[i].values[sr.key];
        if (v == null) continue;
        final o = Offset(xAt(i), yAt(v));
        final isSel = i == selected;
        canvas.drawCircle(o, isSel ? 5.5 : 4, Paint()..color = Colors.white);
        canvas.drawCircle(o, isSel ? 4 : 2.8, Paint()..color = sr.color);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CGraphPainter old) =>
      old.selected != selected || old.points != points || old.series != series;
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO PRICE DETAILS MODAL (kept from original)
// ─────────────────────────────────────────────────────────────────────────────

class _ComboPriceDetailsModal extends StatefulWidget {
  final Combo combo;
  final VoidCallback onUpdate;

  const _ComboPriceDetailsModal({required this.combo, required this.onUpdate});

  @override
  State<_ComboPriceDetailsModal> createState() =>
      _ComboPriceDetailsModalState();
}

class _ComboPriceDetailsModalState extends State<_ComboPriceDetailsModal> {
  final _api = ApiService();
  bool _editing = false;
  bool _submitting = false;
  String? _error;

  // Edit form controllers
  final _maxWeightCtrl = TextEditingController();
  final _priceLimitCtrl = TextEditingController();
  final _bufferPriceCtrl = TextEditingController();

  // Add price form controllers
  final _spuFromDateCtrl = TextEditingController();
  final _spuToDateCtrl = TextEditingController();
  final _marketPriceCtrl = TextEditingController();
  final _pmnPriceCtrl = TextEditingController();
  final _nativerPriceCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _populateForm();
  }

  @override
  void dispose() {
    _maxWeightCtrl.dispose();
    _priceLimitCtrl.dispose();
    _bufferPriceCtrl.dispose();
    _spuFromDateCtrl.dispose();
    _spuToDateCtrl.dispose();
    _marketPriceCtrl.dispose();
    _pmnPriceCtrl.dispose();
    _nativerPriceCtrl.dispose();
    super.dispose();
  }

  void _populateForm() {
    final index = widget.combo.comboIndex;
    final price = widget.combo.currentPrice;

    if (index != null) {
      _maxWeightCtrl.text = index.maxWeightLimit.join(', ');
      _priceLimitCtrl.text = index.productPriceLimit.toString();
      _bufferPriceCtrl.text = index.bufferPrice.toString();
    }

    if (price != null) {
      _spuFromDateCtrl.text = price.fromDate;
      _spuToDateCtrl.text = price.toDate;
      _marketPriceCtrl.text = price.marketPrice.toString();
      _pmnPriceCtrl.text = price.pmnPrice.toString();
      _nativerPriceCtrl.text = price.nativerPrice.toString();
    }
  }

  Future<void> _submitEditLimits() async {
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final weightList =
          _maxWeightCtrl.text
              .split(',')
              .map((e) => double.tryParse(e.trim()))
              .where((e) => e != null && e > 0)
              .cast<double>()
              .toList();

      final priceLimit = double.tryParse(_priceLimitCtrl.text) ?? 0;
      final bufferPrice = double.tryParse(_bufferPriceCtrl.text) ?? 0;

      if (priceLimit <= 0 || bufferPrice <= 0) {
        throw Exception(
          'Price limit and buffer price must be positive numbers',
        );
      }

      final response = await _api.callApi(
        requestTag: 'update_combo_index',
        vcon: {
          'combo_id':
              widget.combo.comboIndex?.comboId ?? widget.combo.comboProductId,
          'max_weight_limit': weightList,
          'product_price_limit': priceLimit,
          'buffer_price': bufferPrice,
        },
      );

      final content = response is Map ? response['content'] : null;
      if (content is Map && content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Failed to update combo limits',
        );
      }

      if (mounted) {
        widget.onUpdate();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Combo limits updated successfully'),
            backgroundColor: _cSuccess,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitAddPrice() async {
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final fromDate = _spuFromDateCtrl.text;
      final toDate = _spuToDateCtrl.text;
      final marketPrice = double.tryParse(_marketPriceCtrl.text) ?? 0;
      final pmnPrice = double.tryParse(_pmnPriceCtrl.text) ?? 0;
      final nativerPrice = double.tryParse(_nativerPriceCtrl.text) ?? 0;

      if (fromDate.isEmpty || toDate.isEmpty) {
        throw Exception('SPU dates are required');
      }

      if (marketPrice <= 0 || pmnPrice <= 0 || nativerPrice <= 0) {
        throw Exception('All prices must be positive numbers');
      }

      final response = await _api.callApi(
        requestTag: 'update_sales_price',
        vcon: {
          'product_id': widget.combo.comboProductId,
          'market_price': marketPrice,
          'pmn_price': pmnPrice,
          'nativer_price': nativerPrice,
          'spu_from_date': fromDate,
          'spu_to_date': toDate,
        },
      );

      final content = response is Map ? response['content'] : null;
      if (content is Map && content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Failed to update price',
        );
      }

      if (mounted) {
        widget.onUpdate();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Price added successfully'),
            backgroundColor: _cSuccess,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPrice = widget.combo.hasCurrentPrice;
    final price = widget.combo.currentPrice;
    final index = widget.combo.comboIndex;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _cCard,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _cGrayLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.price_change_rounded,
                          color: _cPrimary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Price Details',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _cInk,
                            ),
                          ),
                        ),
                        if (!_editing) ...[
                          if (hasPrice)
                            TextButton(
                              onPressed: () => setState(() => _editing = true),
                              child: const Text('Edit Limits'),
                            ),
                          if (!hasPrice)
                            TextButton(
                              onPressed: () => setState(() => _editing = true),
                              child: const Text('Add Price'),
                            ),
                        ],
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: _cSub,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (_error != null)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _cDanger.withOpacity(0.07),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _cDanger.withOpacity(0.35)),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: _cDanger, fontSize: 12),
                        ),
                      ),
                    if (_error != null) const SizedBox(height: 12),

                    // ── Current Price Display ────────────────────────────────
                    if (!_editing) ...[
                      _InfoRow(
                        'Combo Price',
                        price?.nativerPrice != null
                            ? '₹${price!.nativerPrice.toStringAsFixed(2)}'
                            : '—',
                      ),
                      _InfoRow(
                        'Product Price Limit',
                        index?.productPriceLimit != null
                            ? '₹${index!.productPriceLimit.toStringAsFixed(2)}'
                            : '—',
                      ),
                      _InfoRow(
                        'Buffer Price',
                        index?.bufferPrice != null
                            ? '₹${index!.bufferPrice.toStringAsFixed(2)}'
                            : '—',
                      ),
                      if (hasPrice && price != null) ...[
                        const Divider(height: 24),
                        _InfoRow('SPU ID', price.spuId),
                        _InfoRow(
                          'Market Price',
                          '₹${price.marketPrice.toStringAsFixed(2)}',
                        ),
                        _InfoRow(
                          'PMN Price',
                          '₹${price.pmnPrice.toStringAsFixed(2)}',
                        ),
                        _InfoRow(
                          'Nativer Price',
                          '₹${price.nativerPrice.toStringAsFixed(2)}',
                        ),
                        _InfoRow('Valid From', _fmtDate(price.fromDate)),
                        _InfoRow('Valid To', _fmtDate(price.toDate)),
                        if (price.staffName.isNotEmpty)
                          _InfoRow('Created By', price.staffName),
                      ],
                      if (!hasPrice)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                            child: Text(
                              'No price set for this combo',
                              style: TextStyle(color: _cSub, fontSize: 13),
                            ),
                          ),
                        ),
                    ],

                    // ── Edit Form ─────────────────────────────────────────────
                    if (_editing) ...[
                      if (hasPrice) ...[
                        const Text(
                          'Edit Combo Limits',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _cInk,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _maxWeightCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Max Weight Limit (comma separated)',
                            hintText: 'e.g., 2.0, 1.5, 1.0',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _priceLimitCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Product Price Limit',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _bufferPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Buffer Price',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed:
                                    _submitting
                                        ? null
                                        : () =>
                                            setState(() => _editing = false),
                                child: const Text('Cancel'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton(
                                onPressed:
                                    _submitting ? null : _submitEditLimits,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _cPrimary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child:
                                    _submitting
                                        ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                        : const Text('Save Changes'),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        const Text(
                          'Add Combo Price',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _cInk,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _spuFromDateCtrl,
                          decoration: const InputDecoration(
                            labelText: 'SPU From Date',
                            hintText: 'yyyy-mm-dd',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _spuToDateCtrl,
                          decoration: const InputDecoration(
                            labelText: 'SPU To Date',
                            hintText: 'yyyy-mm-dd',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _marketPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Market Price',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _pmnPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'PMN Price',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _nativerPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Nativer Price',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed:
                                    _submitting
                                        ? null
                                        : () =>
                                            setState(() => _editing = false),
                                child: const Text('Cancel'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: _submitting ? null : _submitAddPrice,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _cPrimary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child:
                                    _submitting
                                        ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                        : const Text('Add Price'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _fmtDate(String s) {
    if (s.isEmpty) return '—';
    try {
      final d = DateTime.parse(s);
      return DateFormat('d MMM yyyy').format(d);
    } catch (_) {
      return s;
    }
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: _cSub,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              color: _cInk,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO BANNER UPLOAD DIALOG (kept from original)
// ─────────────────────────────────────────────────────────────────────────────

/// Banner upload UI for a combo. Used two ways:
///  - As a popup dialog (default, `embedded: false`) — e.g. via [showDialog].
///  - Embedded inline (`embedded: true`) — e.g. inside a tab on the edit
///    screen, with no Dialog chrome / close button of its own.
class ComboBannerUploadDialog extends StatefulWidget {
  final Combo combo;
  final VoidCallback onSuccess;
  final bool embedded;

  const ComboBannerUploadDialog({
    super.key,
    required this.combo,
    required this.onSuccess,
    this.embedded = false,
  });

  @override
  State<ComboBannerUploadDialog> createState() =>
      _ComboBannerUploadDialogState();
}

class _ComboBannerUploadDialogState extends State<ComboBannerUploadDialog> {
  final _api = ApiService();
  bool _uploading = false;
  String? _feedbackError;
  String? _feedbackSuccess;
  XFile? _pickedFile;
  Uint8List? _pickedBytes;
  String? _pickedName;
  String? _pickedSize;

  Future<void> _pickImage() async {
    setState(() {
      _feedbackError = null;
      _feedbackSuccess = null;
    });

    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    final kb = bytes.length / 1024;
    final size =
        kb > 1024
            ? '${(kb / 1024).toStringAsFixed(2)} MB'
            : '${kb.toStringAsFixed(1)} KB';

    setState(() {
      _pickedFile = file;
      _pickedBytes = bytes;
      _pickedName =
          file.name.length > 26
              ? '${file.name.substring(0, 23)}...'
              : file.name;
      _pickedSize = size;
    });
  }

  void _clearPick() {
    setState(() {
      _pickedFile = null;
      _pickedBytes = null;
      _pickedName = null;
      _pickedSize = null;
    });
  }

  Future<void> _upload() async {
    final spuId = widget.combo.currentPrice?.spuId;
    if (spuId == null || spuId.isEmpty) {
      setState(() => _feedbackError = 'No active SPU available for this combo');
      return;
    }

    if (_pickedFile == null || _pickedBytes == null) {
      setState(() => _feedbackError = 'Please select an image to upload');
      return;
    }

    setState(() {
      _uploading = true;
      _feedbackError = null;
      _feedbackSuccess = null;
    });

    try {
      final fileName =
          _pickedFile!.name.isNotEmpty ? _pickedFile!.name : 'banner.jpg';

      await _api.uploadProductBanner(
        productId: widget.combo.comboProductId,
        type: 'spu',
        id: spuId,
        imageBytes: _pickedBytes!,
        fileName: fileName,
      );

      setState(() => _feedbackSuccess = 'Banner uploaded successfully!');
      await Future.delayed(const Duration(milliseconds: 900));

      if (mounted) {
        if (!widget.embedded) {
          Navigator.pop(context);
        }
        widget.onSuccess();
      }
    } catch (e) {
      setState(
        () => _feedbackError = e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spuId = widget.combo.currentPrice?.spuId;
    final hasSpu = spuId != null && spuId.isNotEmpty;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.image_outlined, color: _cPrimary, size: 20),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Upload Combo Banner',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _cInk,
                ),
              ),
            ),
            if (!widget.embedded)
              IconButton(
                onPressed: _uploading ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, size: 20, color: _cSub),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          widget.combo.comboName,
          style: const TextStyle(
            fontSize: 12,
            color: _cSub,
            fontWeight: FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 14),

        if (hasSpu) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _cPrimary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _cPrimary.withOpacity(0.25)),
            ),
            child: RichText(
              text: TextSpan(
                children: [
                  const TextSpan(
                    text: 'SPU  ',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _cPrimary,
                    ),
                  ),
                  TextSpan(
                    text: 'ID: $spuId',
                    style: const TextStyle(fontSize: 11, color: _cPrimary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ] else ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _cDanger.withOpacity(0.06),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _cDanger.withOpacity(0.25)),
            ),
            child: const Text(
              'No active SPU available for this combo',
              style: TextStyle(
                fontSize: 11,
                color: _cDanger,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        const Text(
          'Choose Banner Image',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _cInk,
          ),
        ),
        const SizedBox(height: 8),

        if (_pickedBytes == null)
          GestureDetector(
            onTap: _uploading ? null : _pickImage,
            child: Container(
              height: 100,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F6FA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _cBorder),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 32,
                    color: _cSub,
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Tap to select image',
                    style: TextStyle(
                      fontSize: 12,
                      color: _cSub,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6FA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _cBorder),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 0, 0),
                      child: const Text(
                        'Preview',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _cSub,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _uploading ? null : _clearPick,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: _cSub,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                    ),
                  ],
                ),
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(12),
                  ),
                  child: Image.memory(
                    _pickedBytes!,
                    height: 150,
                    width: double.infinity,
                    fit: BoxFit.contain,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _pickedName ?? '',
                          style: const TextStyle(
                            fontSize: 11,
                            color: _cInk,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        _pickedSize ?? '',
                        style: const TextStyle(fontSize: 10, color: _cSub),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),

        if (_feedbackError != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: _cDanger.withOpacity(0.07),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _cDanger.withOpacity(0.35)),
            ),
            child: Text(
              _feedbackError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _cDanger, fontSize: 11.5),
            ),
          ),
        if (_feedbackSuccess != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: _cSuccess.withOpacity(0.07),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _cSuccess.withOpacity(0.35)),
            ),
            child: Text(
              _feedbackSuccess!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _cSuccess, fontSize: 11.5),
            ),
          ),
        if (_feedbackError != null || _feedbackSuccess != null)
          const SizedBox(height: 10),

        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            onPressed:
                (_uploading || !hasSpu || _pickedBytes == null)
                    ? null
                    : _upload,
            style: ElevatedButton.styleFrom(
              backgroundColor: _cPrimary,
              disabledBackgroundColor: _cPrimary.withOpacity(0.4),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
            icon:
                _uploading
                    ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                    : const Icon(Icons.upload_rounded, size: 18),
            label: Text(
              _uploading ? 'Uploading…' : 'Upload Banner',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: content,
      );
    }

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: content,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO FILTER SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _ComboFilterSheet extends StatefulWidget {
  final String statusFilter;
  final String approvalFilter;
  final void Function(String status, String approval) onApply;

  const _ComboFilterSheet({
    required this.statusFilter,
    required this.approvalFilter,
    required this.onApply,
  });

  @override
  State<_ComboFilterSheet> createState() => _ComboFilterSheetState();
}

class _ComboFilterSheetState extends State<_ComboFilterSheet> {
  late String _status;
  late String _approval;

  @override
  void initState() {
    super.initState();
    _status = widget.statusFilter;
    _approval = widget.approvalFilter;
  }

  bool get _hasAny => _status.isNotEmpty || _approval.isNotEmpty;

  void _reset() => setState(() {
    _status = '';
    _approval = '';
  });

  void _apply() {
    widget.onApply(_status, _approval);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: _cBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                const Icon(Icons.tune_rounded, size: 18, color: _cPrimary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Filters',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _cInk,
                    ),
                  ),
                ),
                if (_hasAny)
                  GestureDetector(
                    onTap: _reset,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                      child: Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _cDanger,
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20, color: _cSub),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _FilterPillGroup(
              label: 'Status',
              options: const ['All', 'active', 'inactive'],
              selected: _status.isEmpty ? 'All' : _status,
              onSelected: (v) => setState(() => _status = v == 'All' ? '' : v),
            ),
            const SizedBox(height: 16),
            _FilterPillGroup(
              label: 'Approval Status',
              options: const ['All', 'Pending', 'Approved', 'Rejected'],
              selected: _approval.isEmpty ? 'All' : _approval,
              onSelected:
                  (v) => setState(() => _approval = v == 'All' ? '' : v),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: _apply,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _cPrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Apply Filters',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPillGroup extends StatelessWidget {
  final String label;
  final List<String> options;
  final String selected;
  final void Function(String) onSelected;

  const _FilterPillGroup({
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _cInk,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children:
              options.map((opt) {
                final active = opt == selected;
                return GestureDetector(
                  onTap: () => onSelected(opt),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: active ? _cPrimary : _cBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: active ? _cPrimary : _cBorder),
                    ),
                    child: Text(
                      opt,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? Colors.white : _cInk,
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
