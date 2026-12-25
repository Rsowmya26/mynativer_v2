// lib/screens/Products/AllProductsScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// ALL PRODUCTS SCREEN  (whole master products list — NOT scoped to one
// qs_product_id, unlike SubProductsScreen.dart).
//
// Functionalities in this screen:
//   1. Listing        → get_product_with_price   (paginated, 25 / page)
//   2. Edit Product   → get_product_details (by product_id) → fullscreen form
//      Product Info   → get_product_details (by product_id) → details sheet
//   3. Toggle Active  → enable_disable_product   (admin-only in this screen)
//   4. Icon view      → product_icon_proxy.php
//   5. Price History  → get_product_price_history (shown under Last Purchase in the Price Details tab)
//   6. Approval filter → vcon.approval_status (all|pending|approved|rejected);
//                        rejected products show a red flag + rejection reason
//   7. Business filter → vcon.business_type (["hyviun", "velon"] — multi-select)
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'dart:ui' as ui show TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:gal/gal.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import 'AddProductScreen.dart';
import 'add_product_models.dart';
import 'add_product_form.dart';
import 'product_audio_player.dart';
import 'png_upload_guard.dart';
import 'product_icon_slots.dart';
import '../UniversalProductCreation/ProductCategoryManagementScreen.dart';
import '../UniversalProductCreation/BannerManagementScreen.dart';
import '../combo/combo_listing_screen.dart';
import '../Package/package_listing_screen.dart';

// ─── Design tokens ──────────────────────────────────────────────────────────────
const Color _aBg = Color(0xFFF5F6FA);
const Color _aWhite = Color(0xFFFFFFFF);
const Color _aCard = Color(0xFFFFFFFF);
const Color _aBorder = Color(0xFFE8ECF2);
const Color _aInk = Color(0xFF0F1724);
const Color _aSub = Color(0xFF7A849A);
const Color _aPrimary = Color(0xFF2563EB);
const Color _aSuccess = Color(0xFF10B981);
const Color _aDanger = Color(0xFFEF4444);
const Color _aWarning = Color(0xFFF59E0B);
const Color _aInfo = Color(0xFF3B82F6);
const Color _aGray = Color(0xFF6B7280);
const Color _aGrayLight = Color(0xFFE5E7EB);
const double _aRadius = 12.0;
// price-card footer (approved | submitted) – both halves share this shade
const Color _kPriceFooterShade = Color(0xFFF2F5FA);
const int _aPerPage = 26;

// ─── Business types (same logos as UniversalProductCreationScreen) ──────────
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
    color: Color(0xFF7C3AED),
  ),
];

_BusinessTypeOption? _businessOption(String? value) {
  final v = (value ?? '').trim().toLowerCase();
  for (final o in _kBusinessTypes) {
    if (o.value == v) return o;
  }
  return null;
}

/// Small round logo avatar for a business type (hyviun.png / velon.jpeg).
/// Falls back to a store icon when the logo asset fails to load.
class _BusinessAvatar extends StatelessWidget {
  final String? businessType;
  final double size;
  const _BusinessAvatar({required this.businessType, this.size = 28});

  @override
  Widget build(BuildContext context) {
    final opt = _businessOption(businessType);
    if (opt == null) return const SizedBox.shrink();
    final fallback = Container(
      color: _aBg,
      alignment: Alignment.center,
      child: Icon(Icons.storefront_outlined, size: size * 0.5, color: _aSub),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _aWhite,
        border: Border.all(color: opt.color.withOpacity(0.45), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.12),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipOval(
        child: Image.asset(
          opt.asset,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class Cat {
  final String id, name;
  Cat({required this.id, required this.name});
  factory Cat.fromJson(Map<String, dynamic> j) =>
      Cat(id: j['category_id'].toString(), name: j['category_name'] ?? '');
}

class Unit {
  final String id, name;
  Unit({required this.id, required this.name});
  factory Unit.fromJson(Map<String, dynamic> j) =>
      Unit(id: j['unit_id'].toString(), name: j['unit_name'] ?? '');
}

class Area {
  final String id, name;
  Area({required this.id, required this.name});
  factory Area.fromJson(Map<String, dynamic> j) =>
      Area(id: j['area_id'].toString(), name: j['area_name'] ?? '');
}

class _SpuPrice {
  final String spuId;
  final String type;
  final double marketPrice, pmnPrice, nativerPrice;
  final String fromDate, toDate;
  final String source;
  final bool isAppListing, isInternalListing, isCurrent;
  final String status; // approved | pending | rejected | ''
  final String? rejectionReason;
  final String staffName;
  final String createdAt; // when the staff submitted this price
  final String approvedByName; // who approved / rejected this price
  final String approvedAt; // when it was approved / rejected
  _SpuPrice({
    required this.spuId,
    this.type = '',
    required this.marketPrice,
    required this.pmnPrice,
    required this.nativerPrice,
    required this.fromDate,
    required this.toDate,
    this.source = '',
    this.isAppListing = false,
    this.isInternalListing = false,
    this.isCurrent = true,
    this.status = '',
    this.rejectionReason,
    this.staffName = '',
    this.createdAt = '',
    this.approvedByName = '',
    this.approvedAt = '',
  });
  bool get isRejected => status == 'rejected';
  bool get isLive => isCurrent && (status.isEmpty || status == 'approved');
  bool get showsInApp => isAppListing && isLive;
  String get statusLabel =>
      status.isEmpty
          ? 'Approved'
          : status[0].toUpperCase() + status.substring(1);
  factory _SpuPrice.fromJson(
    Map<String, dynamic> j, {
    bool defaultApp = false,
    bool defaultInternal = false,
  }) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    final rej = j['rejection_reason']?.toString().trim();
    final staff = j['staff_name']?.toString().trim() ?? '';
    final created = j['created_at']?.toString().trim() ?? '';
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = j[k]?.toString().trim() ?? '';
        if (v.isNotEmpty && v != 'null') return v;
      }
      return '';
    }

    return _SpuPrice(
      staffName: staff == 'null' ? '' : staff,
      createdAt: created == 'null' ? '' : created,
      approvedByName: pick(['approved_by_name', 'reviewed_by_name']),
      approvedAt: pick(['approved_at', 'reviewed_at']),
      spuId: j['spu_id']?.toString() ?? '',
      type: j['type']?.toString() ?? '',
      marketPrice: d(j['market_price']),
      pmnPrice: d(j['pmn_price']),
      nativerPrice: d(j['nativer_price']),
      fromDate: j['spu_from_date']?.toString() ?? '',
      toDate: j['spu_to_date']?.toString() ?? '',
      source: j['source']?.toString() ?? '',
      isAppListing:
          j.containsKey('is_app_listing') ? b(j['is_app_listing']) : defaultApp,
      isInternalListing:
          j.containsKey('is_internal_listing')
              ? b(j['is_internal_listing'])
              : defaultInternal,
      isCurrent: j.containsKey('is_current') ? b(j['is_current']) : true,
      status: (j['status']?.toString() ?? '').trim().toLowerCase(),
      rejectionReason:
          (rej == null || rej.isEmpty || rej == 'null') ? null : rej,
    );
  }
}

class _OfferPrice {
  final String offerId;
  final double mrpPrice, offerPriceVal, discountPrice, discountPct;
  final String fromDate, toDate, fromTime, toTime;
  final bool isAppListing, isInternalListing, isCurrent;
  final String status;
  final String? rejectionReason;
  final String staffName;
  final String createdAt; // when the staff submitted this price
  final String approvedByName; // who approved / rejected this price
  final String approvedAt; // when it was approved / rejected
  _OfferPrice({
    required this.offerId,
    required this.mrpPrice,
    required this.offerPriceVal,
    required this.discountPrice,
    required this.discountPct,
    required this.fromDate,
    required this.toDate,
    required this.fromTime,
    required this.toTime,
    this.isAppListing = false,
    this.isInternalListing = false,
    this.isCurrent = true,
    this.status = '',
    this.rejectionReason,
    this.staffName = '',
    this.createdAt = '',
    this.approvedByName = '',
    this.approvedAt = '',
  });
  bool get isRejected => status == 'rejected';
  bool get isLive => isCurrent && (status.isEmpty || status == 'approved');
  bool get showsInApp => isAppListing && isLive;
  String get statusLabel =>
      status.isEmpty
          ? 'Approved'
          : status[0].toUpperCase() + status.substring(1);
  factory _OfferPrice.fromJson(
    Map<String, dynamic> j, {
    bool defaultApp = false,
    bool defaultInternal = false,
  }) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    final rej = j['rejection_reason']?.toString().trim();
    final staff = j['staff_name']?.toString().trim() ?? '';
    final created = j['created_at']?.toString().trim() ?? '';
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = j[k]?.toString().trim() ?? '';
        if (v.isNotEmpty && v != 'null') return v;
      }
      return '';
    }

    return _OfferPrice(
      staffName: staff == 'null' ? '' : staff,
      createdAt: created == 'null' ? '' : created,
      approvedByName: pick(['approved_by_name', 'reviewed_by_name']),
      approvedAt: pick(['approved_at', 'reviewed_at']),
      offerId: j['offer_id']?.toString() ?? '',
      mrpPrice: d(j['mrp_price']),
      offerPriceVal: d(j['offer_price']),
      discountPrice: d(j['discount_price']),
      discountPct: d(j['discount_percentage']),
      fromDate:
          j['offer_from_date']?.toString() ?? j['start_date']?.toString() ?? '',
      toDate: j['offer_to_date']?.toString() ?? j['end_date']?.toString() ?? '',
      fromTime:
          j['offer_from_time']?.toString() ??
          j['start_time']?.toString() ??
          '00:00:00',
      toTime:
          j['offer_to_time']?.toString() ??
          j['end_time']?.toString() ??
          '23:59:59',
      isAppListing:
          j.containsKey('is_app_listing') ? b(j['is_app_listing']) : defaultApp,
      isInternalListing:
          j.containsKey('is_internal_listing')
              ? b(j['is_internal_listing'])
              : defaultInternal,
      isCurrent: j.containsKey('is_current') ? b(j['is_current']) : true,
      status: (j['status']?.toString() ?? '').trim().toLowerCase(),
      rejectionReason:
          (rej == null || rej.isEmpty || rej == 'null') ? null : rej,
    );
  }
}

class ListProduct {
  final String productId, productName, displayName;
  final String? tamilName, aliasName, description;
  final String categoryId, categoryName;
  final String unitId, unit;
  final String areaId, area;
  final double productQty;
  final String type;
  final String businessType; // hyviun | velon | ''
  final bool isActive, isHidden;

  /// 0 = none, 1 = stock dependent listing, 2 = stock independent listing
  final int preorder;
  final double? minPrice, maxPrice;
  final bool isInternalListing, isAppListing;
  final String createdAt, updatedAt;
  final _SpuPrice? spuPrice;
  final _OfferPrice? offerPrice;
  // Every price of the product, each with its own app / internal flags
  final List<_SpuPrice> spuPrices;
  final List<_OfferPrice> offerPrices;
  final double? latestPurchasePrice;
  final double? latestUnitPrice;
  final double? recommendedSalesPrice, marginPercent;
  final String qsProductId, qsProductName, qsUnit;
  final double qsQty;
  // Approval workflow
  final String approvalStatus; // pending | approved | rejected
  final String? rejectionReason, approvedByName, approvedAt, updatedByName;
  // Stock + price validity (from get_product_with_price)
  final String? stockStatus; // e.g. Out of Stock, Good Stock, Moving Fast
  final int? priceDaysRemaining; // null when no active price
  final String? priceValidTill; // yyyy-MM-dd
  final String? listingStatus; // Listed | Delisted | Preorder
  final String? delistReason; // no_price | app_listing_off | no_slots | …
  // Extra details from get_product_with_price
  final String? currentStock; // raw, e.g. "1.240" (in QS unit)
  final bool warning; // price validity ends within 15 days
  final String? warningMessage;
  final List<String> audioUrls, videoUrls;
  // Saved icon file names from `product_image` (both list + details API).
  // null = key not sent -> icons fall back to trying png / jpg.
  final List<String>? imageFiles;
  final double? preorderMin, preorderMax; // from preorder_price
  // Top-level `app_price` from the list API:
  //   fixed → {nativer_price, mrp_price} · range → {min_price, max_price}
  final String? appPriceType;
  final double? appNativerPrice, appMrpPrice, appMinPrice, appMaxPrice;

  ListProduct({
    required this.productId,
    required this.productName,
    required this.displayName,
    this.tamilName,
    this.aliasName,
    this.description,
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unit,
    required this.areaId,
    required this.area,
    required this.productQty,
    required this.type,
    this.businessType = '',
    required this.isActive,
    required this.isHidden,
    this.preorder = 0,
    this.minPrice,
    this.maxPrice,
    this.isInternalListing = false,
    this.isAppListing = false,
    this.createdAt = '',
    this.updatedAt = '',
    this.spuPrice,
    this.offerPrice,
    this.spuPrices = const [],
    this.offerPrices = const [],
    this.latestPurchasePrice,
    this.latestUnitPrice,
    this.recommendedSalesPrice,
    this.marginPercent,
    this.qsProductId = '',
    this.qsProductName = '',
    this.qsUnit = '',
    this.qsQty = 0,
    this.approvalStatus = 'approved',
    this.rejectionReason,
    this.approvedByName,
    this.approvedAt,
    this.updatedByName,
    this.stockStatus,
    this.priceDaysRemaining,
    this.priceValidTill,
    this.listingStatus,
    this.delistReason,
    this.currentStock,
    this.warning = false,
    this.warningMessage,
    this.audioUrls = const [],
    this.videoUrls = const [],
    this.imageFiles,
    this.preorderMin,
    this.preorderMax,
    this.appPriceType,
    this.appNativerPrice,
    this.appMrpPrice,
    this.appMinPrice,
    this.appMaxPrice,
  });

  bool get isRejected => approvalStatus == 'rejected';
  bool get isPending => approvalStatus == 'pending';

  // ── Stock ─────────────────────────────────────────────────────────────
  /// "1.24 Kg" / "6 Count" (stock is held in the QS unit). null if unknown.
  String? get currentStockLabel {
    final raw = currentStock;
    if (raw == null) return null;
    final v = double.tryParse(raw);
    if (v == null) return raw;
    final n = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
    return qsUnit.trim().isEmpty ? n : '$n ${qsUnit.trim()}';
  }

  // ── Warning ───────────────────────────────────────────────────────────
  bool get hasWarning => warning;
  String get warningText =>
      (warningMessage ?? '').isNotEmpty
          ? warningMessage!
          : (priceDaysRemaining != null
              ? 'Price validity ends in $priceDaysRemaining day(s)'
              : 'Price validity ends soon');

  // ── Preorder price range (preorder_price, falling back to price_range) ─
  double? get rangeMin => appMinPrice ?? preorderMin ?? minPrice;
  double? get rangeMax => appMaxPrice ?? preorderMax ?? maxPrice;
  bool get hasPriceRange => rangeMin != null || rangeMax != null;
  String get priceRangeLabel {
    String f(double v) =>
        v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    final lo = rangeMin, hi = rangeMax;
    if (lo != null && hi != null) {
      return lo == hi ? '₹${f(lo)}' : '₹${f(lo)} - ₹${f(hi)}';
    }
    return '₹${f((lo ?? hi)!)}';
  }

  String get approvalLabel =>
      approvalStatus.isEmpty
          ? 'Approved'
          : approvalStatus[0].toUpperCase() + approvalStatus.substring(1);

  factory ListProduct.fromJson(Map<String, dynamic> j) {
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    String? nz(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty || s.toLowerCase() == 'null') ? null : s;
    }

    final legacyApp = b(j['is_app_listing']);
    final legacyInternal = b(j['is_internal_listing']);

    // spu_prices / offer_prices = every price of the product
    final spuList =
        (j['spu_prices'] is List ? j['spu_prices'] as List : const [])
            .whereType<Map>()
            .where((e) => e['hide'] != true) // deleted (hidden) prices
            .map(
              (e) => _SpuPrice.fromJson(
                Map<String, dynamic>.from(e),
                defaultApp: legacyApp,
                defaultInternal: legacyInternal,
              ),
            )
            .toList();
    final offerList =
        (j['offer_prices'] is List ? j['offer_prices'] as List : const [])
            .whereType<Map>()
            .map(
              (e) => _OfferPrice.fromJson(
                Map<String, dynamic>.from(e),
                defaultApp: legacyApp,
                defaultInternal: legacyInternal,
              ),
            )
            .toList();

    _SpuPrice? spu;
    if (j['spu_price'] is Map) {
      spu = _SpuPrice.fromJson(
        Map<String, dynamic>.from(j['spu_price'] as Map),
        defaultApp: legacyApp,
        defaultInternal: legacyInternal,
      );
    } else {
      for (final p in spuList) {
        if (p.isLive) {
          spu = p;
          break;
        }
      }
      spu ??= spuList.cast<_SpuPrice?>().firstWhere(
        (p) => !p!.isRejected,
        orElse: () => null,
      );
    }

    _OfferPrice? offer;
    if (j['offer_price'] is Map) {
      offer = _OfferPrice.fromJson(
        Map<String, dynamic>.from(j['offer_price'] as Map),
        defaultApp: legacyApp,
        defaultInternal: legacyInternal,
      );
    } else {
      for (final p in offerList) {
        if (p.isLive) {
          offer = p;
          break;
        }
      }
      offer ??= offerList.cast<_OfferPrice?>().firstWhere(
        (p) => !p!.isRejected,
        orElse: () => null,
      );
    }

    // Flags now live on each price - derive product-level ones for old screens
    final anyApp =
        spuList.any((p) => !p.isRejected && p.isAppListing) ||
        offerList.any((p) => !p.isRejected && p.isAppListing);
    final anyInternal =
        spuList.any((p) => !p.isRejected && p.isInternalListing) ||
        offerList.any((p) => !p.isRejected && p.isInternalListing);

    double? purchasePrice;
    double? unitPrice;
    double? recommendedPrice;
    double? marginPct;
    if (j['latest_purchase_price'] is Map) {
      final lpp = j['latest_purchase_price'] as Map;
      if (lpp.containsKey('purchase_price')) {
        purchasePrice = double.tryParse(
          lpp['purchase_price']?.toString() ?? '',
        );
      }
      if (lpp.containsKey('unit_price')) {
        unitPrice = double.tryParse(lpp['unit_price']?.toString() ?? '');
      }
      recommendedPrice = double.tryParse(
        lpp['recommended_sales_price']?.toString() ?? '',
      );
      marginPct = double.tryParse(lpp['margin_percent']?.toString() ?? '');
    }

    // audio / video → list of urls (items may be plain strings or maps)
    List<String> media(dynamic v) {
      if (v is! List) return const [];
      return v
          .map((e) {
            if (e is Map) {
              return (e['url'] ??
                      e['file_url'] ??
                      e['path'] ??
                      e['file'] ??
                      e['name'] ??
                      '')
                  .toString();
            }
            return e?.toString() ?? '';
          })
          .where((x) => x.trim().isNotEmpty)
          .toList();
    }

    // preorder_price → {min_price,max_price} map, or a single number
    double? pMin, pMax;
    final pp = j['preorder_price'];
    if (pp is Map) {
      pMin = double.tryParse(
        (pp['min_price'] ?? pp['min'] ?? pp['from'])?.toString() ?? '',
      );
      pMax = double.tryParse(
        (pp['max_price'] ?? pp['max'] ?? pp['to'])?.toString() ?? '',
      );
    } else if (pp != null) {
      pMin = pMax = double.tryParse(pp.toString());
    }

    // app_price → fixed {nativer_price, mrp_price} or range {min_price, max_price}
    String? apType;
    double? apNativer, apMrp, apMin, apMax;
    final ap = j['app_price'];
    if (ap is Map) {
      apType = ap['price_type']?.toString();
      apNativer = double.tryParse(ap['nativer_price']?.toString() ?? '');
      apMrp = double.tryParse(ap['mrp_price']?.toString() ?? '');
      apMin = double.tryParse(ap['min_price']?.toString() ?? '');
      apMax = double.tryParse(ap['max_price']?.toString() ?? '');
    }

    // API can return business_type = null (legacy products) → no avatar.
    final rawBusiness =
        (j['business_type']?.toString() ?? '').trim().toLowerCase();
    final businessType = rawBusiness == 'null' ? '' : rawBusiness;

    return ListProduct(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      displayName: j['display_name']?.toString() ?? '',
      tamilName: j['tamil_name']?.toString(),
      aliasName: j['alias_name']?.toString(),
      description: j['description']?.toString(),
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unit: j['unit']?.toString() ?? '',
      areaId: j['area_id']?.toString() ?? '',
      area: j['area']?.toString() ?? '',
      productQty: d(j['product_qty']),
      type: j['type']?.toString() ?? '',
      businessType: businessType,
      isActive: b(j['active']),
      isHidden: b(j['hide']),
      preorder:
          int.tryParse(j['preorder']?.toString() ?? '') ??
          (b(j['preorder']) ? 1 : 0),
      minPrice:
          j['price_range'] is Map
              ? double.tryParse(
                (j['price_range'] as Map)['min_price']?.toString() ?? '',
              )
              : null,
      maxPrice:
          j['price_range'] is Map
              ? double.tryParse(
                (j['price_range'] as Map)['max_price']?.toString() ?? '',
              )
              : null,
      isInternalListing:
          j.containsKey('is_internal_listing') ? legacyInternal : anyInternal,
      isAppListing: j.containsKey('is_app_listing') ? legacyApp : anyApp,
      createdAt: j['created_at']?.toString().trim() ?? '',
      updatedAt: j['updated_at']?.toString().trim() ?? '',
      spuPrice: spu,
      offerPrice: offer,
      spuPrices: spuList,
      offerPrices: offerList,
      latestPurchasePrice: purchasePrice,
      latestUnitPrice: unitPrice,
      recommendedSalesPrice: recommendedPrice,
      marginPercent: marginPct,
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      qsUnit: j['qs_unit']?.toString() ?? '',
      qsQty: d(j['qs_qty']),
      approvalStatus: (nz(j['approval_status']) ?? 'approved').toLowerCase(),
      rejectionReason: nz(j['rejection_reason']),
      approvedByName: nz(j['approved_by_name']),
      approvedAt: nz(j['approved_at']),
      updatedByName: nz(j['updated_by_name']),
      stockStatus: nz(j['stock_status']),
      priceDaysRemaining: int.tryParse(
        j['price_days_remaining']?.toString() ?? '',
      ),
      priceValidTill: nz(j['price_valid_till']),
      listingStatus: nz(j['listing_status']),
      delistReason: nz(j['listing_status_reason'] ?? j['delist_reason']),
      currentStock: nz(j['current_stock']),
      warning: b(j['warning']),
      warningMessage: nz(j['warning_message']),
      audioUrls: media(j['product_audio']),
      videoUrls: media(j['product_video']),
      imageFiles: parseProductImageFiles(j['product_image']),
      preorderMin: pMin,
      preorderMax: pMax,
      appPriceType: apType,
      appNativerPrice: apNativer,
      appMrpPrice: apMrp,
      appMinPrice: apMin,
      appMaxPrice: apMax,
    );
  }

  // ── Card-display helpers ──────────────────────────────────────────────

  String get qtyLabel {
    final qtyStr =
        productQty == productQty.roundToDouble()
            ? productQty.toStringAsFixed(0)
            : productQty.toString();
    final u = unit.trim().toLowerCase();
    String abbrev;
    if (u.startsWith('kg')) {
      abbrev = 'kg';
    } else if (u.startsWith('gram')) {
      abbrev = 'g';
    } else if (u.startsWith('litre') || u.startsWith('liter')) {
      abbrev = 'l';
    } else if (u.startsWith('ml')) {
      abbrev = 'ml';
    } else if (u.startsWith('piece') || u.startsWith('pcs')) {
      abbrev = 'pcs';
    } else {
      abbrev = unit;
    }
    return '$qtyStr $abbrev';
  }

  // ── Prices ────────────────────────────────────────────────────────────
  List<_SpuPrice> get allSpuPrices =>
      spuPrices.isNotEmpty ? spuPrices : (spuPrice != null ? [spuPrice!] : []);
  List<_OfferPrice> get allOfferPrices =>
      offerPrices.isNotEmpty
          ? offerPrices
          : (offerPrice != null ? [offerPrice!] : []);

  // The card only shows a price whose App Listing is ON (and is live today).
  _OfferPrice? get appOfferPrice {
    for (final p in allOfferPrices) {
      if (p.showsInApp) return p;
    }
    return null;
  }

  _SpuPrice? get appSpuPrice {
    for (final p in allSpuPrices) {
      if (p.showsInApp) return p;
    }
    return null;
  }

  /// Preorder products show a min–max range instead of a fixed price.
  bool get isPreorderListing =>
      (listingStatus ?? '').trim().toLowerCase() == 'preorder';

  double? get displayPrice {
    if (isPreorderListing) return null; // → range (min - max)
    // Regular: app_price → Nativer price
    if (appNativerPrice != null && appNativerPrice! > 0) {
      return appNativerPrice;
    }
    if (appOfferPrice != null) return appOfferPrice!.offerPriceVal;
    if (appSpuPrice != null) return appSpuPrice!.nativerPrice;
    return null;
  }

  double? get strikePrice {
    if (isPreorderListing) return null;
    if (appNativerPrice != null && appNativerPrice! > 0) return appMrpPrice;
    if (appOfferPrice != null) return appOfferPrice!.mrpPrice;
    if (appSpuPrice != null) return appSpuPrice!.marketPrice;
    return null;
  }

  String? get priceBadgeLabel {
    if (appOfferPrice != null) return 'Deal';
    if (appSpuPrice != null) return 'Regular';
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class AllProductsScreen extends StatefulWidget {
  final bool isAdmin;

  /// Logged-in employee map (needed by the Package screen).
  final Map<String, dynamic>? employee;

  const AllProductsScreen({super.key, required this.isAdmin, this.employee});

  @override
  State<AllProductsScreen> createState() => _AllProductsScreenState();
}

class _AllProductsScreenState extends State<AllProductsScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Admin';

  @override
  String getAnalyticsPageName() => 'ProductManager';
  final _api = ApiService();

  // ── List state ──────────────────────────────────────────────────────────
  List<ListProduct> _products = [];
  bool _loading = false;
  bool _refreshing = false;
  String? _loadError;

  // ── Pagination ──────────────────────────────────────────────────────────
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;

  // ── Filters ─────────────────────────────────────────────────────────────
  final _searchCtrl = TextEditingController();
  List<String> _typeFilter = ['Regular', 'Nativer', 'Live'];
  List<String> _businessTypeFilter = ['hyviun']; // default: Hyviun
  String _statusFilter = 'all';
  String _hideFilter = 'all';
  String _approvalFilter = 'all'; // all | pending | approved | rejected
  List<String> _categoryFilter = [];

  // Listing summary cards: all | listed | delisted | warning | preorder
  String _listingStatusFilter = 'all';
  Map<String, int> _listingSummary = const {};

  List<Cat> _categories = [];
  List<Unit> _units = [];
  List<Area> _areas = [];
  bool _openingAddProduct = false;
  bool _refreshingStock = false; // live opening stock refresh running

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _loadUnits();
    _loadAreas();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadProducts({bool silent = false}) async {
    setState(() {
      if (silent) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _loadError = null;
    });
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_with_price',
        vcon: {
          'search': _searchCtrl.text.trim(),
          'type': _typeFilter,
          'business_type': _businessTypeFilter,
          'status': _statusFilter,
          'hide': _hideFilter,
          'approval_status': _approvalFilter,
          'category_id': _categoryFilter,
          'listing_status': _listingStatusFilter,
          'page': _currentPage,
          'per_page': _aPerPage,
        },
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final c = data['content'] as Map<String, dynamic>;
        final list =
            (c['products'] as List? ?? [])
                .map((e) => ListProduct.fromJson(e as Map<String, dynamic>))
                .toList();
        if (c['pagination'] is Map) {
          final p = c['pagination'] as Map<String, dynamic>;
          _currentPage =
              int.tryParse(p['current_page']?.toString() ?? '1') ?? 1;
          _totalPages = int.tryParse(p['total_pages']?.toString() ?? '1') ?? 1;
          _totalRecords =
              int.tryParse(p['total_records']?.toString() ?? '0') ?? 0;
        } else {
          _totalRecords =
              int.tryParse(c['total_products']?.toString() ?? '0') ?? 0;
          _totalPages = (_totalRecords / _aPerPage).ceil().clamp(1, 9999);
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
            _products = list;
            if (summary.isNotEmpty) _listingSummary = summary;
          });
        }
      } else {
        throw Exception(data['content']?['message'] ?? 'Failed to load');
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _loadCategories() async {
    try {
      final catData = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: {},
      );
      if (catData['content']?['product_category'] is List) {
        setState(
          () =>
              _categories =
                  (catData['content']['product_category'] as List)
                      .map((e) => Cat.fromJson(e))
                      .toList(),
        );
      }
    } catch (_) {}
  }

  Future<void> _loadUnits() async {
    try {
      final data = await _api.callApi(requestTag: 'get_units_list', vcon: {});
      if (data['content']?['units'] is List) {
        setState(
          () =>
              _units =
                  (data['content']['units'] as List)
                      .map((e) => Unit.fromJson(e))
                      .toList(),
        );
      }
    } catch (_) {}
  }

  Future<void> _loadAreas() async {
    try {
      final data = await _api.callApi(requestTag: 'get_areas_list', vcon: {});
      if (data['content']?['areas'] is List) {
        setState(
          () =>
              _areas =
                  (data['content']['areas'] as List)
                      .map((e) => Area.fromJson(e))
                      .toList(),
        );
      }
    } catch (_) {}
  }

  // ─── Refresh live stock ────────────────────────────────────────────────
  // 1) UpdateLiveOpeningStock.php?calculation_date=<today>  (awaited)
  // 2) then, in the background (not awaited), the pinned `stock_calculation`
  //    request goes through the normal ApiService (acon + endpoint as usual).
  Future<void> _refreshLiveStock() async {
    if (_refreshingStock) return;
    setState(() => _refreshingStock = true);

    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final uri = Uri.parse(
      'https://ni.nativer.in/ac/gamma/crista/api/DBManagement/UpdateLiveOpeningStock.php',
    ).replace(queryParameters: {'calculation_date': today});

    String? error;
    String okMsg = 'Live stock updated';
    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 120));
      if (res.statusCode != 200) {
        error = 'Stock update failed (HTTP ${res.statusCode})';
      } else {
        try {
          final body = jsonDecode(res.body);
          if (body is Map) {
            if (body['error'] == true || body['success'] == false) {
              error = body['message']?.toString() ?? 'Stock update failed';
            } else if ((body['message']?.toString() ?? '').isNotEmpty) {
              okMsg = body['message'].toString();
            }
          }
        } catch (_) {
          // non-JSON body with HTTP 200 → treat as success
        }
      }
    } catch (e) {
      error = 'Stock update failed: $e';
    }

    if (!mounted) return;
    setState(() => _refreshingStock = false);
    _snack(error ?? okMsg, error != null);

    if (error == null) {
      // Background call – UI is NOT blocked, runs on its own.
      unawaited(_runStockCalculation());
      _loadProducts(silent: true);
    }
  }

  /// Pinned request:
  /// {"redir":{"for":"web","request":"stock_calculation"},
  ///  "acon":{employee_id, session_id},"vcon":{}}
  Future<void> _runStockCalculation() async {
    try {
      final data = await _api.callApi(
        requestTag: 'stock_calculation',
        vcon: {},
      );
      // Response is {error, message, data:{...}} – may or may not be wrapped
      // in `content` depending on ApiService.
      final c = data['content'] is Map ? data['content'] : data;
      final failed = c['error'] == true;
      final msg = c['message']?.toString() ?? '';
      if (!mounted) return;
      _snack(
        failed
            ? (msg.isEmpty ? 'Stock calculation failed' : msg)
            : (msg.isEmpty ? 'Stock calculation completed' : msg),
        failed,
      );
      if (!failed) _loadProducts(silent: true);
    } catch (e) {
      if (mounted) _snack('Stock calculation failed: $e', true);
    }
  }

  void _snack(String msg, bool isError) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: isError ? _aDanger : _aSuccess,
          behavior: SnackBarBehavior.floating,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      );
  }

  Future<void> _openAddProduct() async {
    if (_openingAddProduct) return;
    setState(() => _openingAddProduct = true);

    final futures = <Future>[];
    if (_categories.isEmpty) futures.add(_loadCategories());
    if (_units.isEmpty) futures.add(_loadUnits());
    if (_areas.isEmpty) futures.add(_loadAreas());
    if (futures.isNotEmpty) await Future.wait(futures);

    if (!mounted) return;
    setState(() => _openingAddProduct = false);

    if (_units.isEmpty || _areas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not load units/areas. Check your connection and try again.',
          ),
          backgroundColor: _aDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddProductScreen(
              employee: widget.employee,
              categories: _categories,
              units: _units,
              areas: _areas,
              isAdmin: widget.isAdmin,
              onProductAdded: () => _loadProducts(silent: true),
            ),
      ),
    );
  }

  // ─── Product details (get_product_details) ────────────────────────────────
  // The listing (get_product_with_price) only carries what the cards need.
  // Product Info and Edit load the FULL product from get_product_details,
  // using just the product_id.
  bool _openingDetails = false; // blocks double-taps while a fetch is running

  Future<ListProduct?> _fetchProductDetails(String productId) async {
    if (_openingDetails) return null;
    _openingDetails = true;
    // blocking loader
    showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder:
          (_) => const PopScope(
            canPop: false,
            child: Center(child: CircularProgressIndicator(color: _aPrimary)),
          ),
    );
    ListProduct? result;
    String? error;
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_details',
        vcon: {'product_id': productId},
      );
      final content = data['content'];
      if (content != null &&
          content['error'] != true &&
          content['product'] is Map) {
        result = ListProduct.fromJson(
          Map<String, dynamic>.from(content['product'] as Map),
        );
      } else {
        error = content?['message']?.toString() ?? 'Failed to load product';
      }
    } catch (e) {
      error = 'Error: $e';
    } finally {
      _openingDetails = false;
      if (mounted) Navigator.of(context, rootNavigator: true).pop(); // loader
    }
    if (result == null && error != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: _aDanger,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
    return result;
  }

  // ─── Open Edit Form (Full Screen) ──────────────────────────────────────────
  Future<void> _openEditProduct(ListProduct listed) async {
    final product = await _fetchProductDetails(listed.productId);
    if (product == null || !mounted) return;
    final existingProduct = listProductToExisting(product);
    final qsProduct = listProductToQS(product);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddProductForm(
              onPriceChanged: () => _loadProducts(silent: true),
              employee: widget.employee,
              qsProduct: qsProduct,
              existingProduct: existingProduct,
              categories: _categories,
              units: _units,
              areas: _areas,
              mode: 'fullscreen',
              onSuccess: () {
                _loadProducts(silent: true);
                Navigator.pop(context);
              },
              onCancel: () => Navigator.pop(context),
            ),
      ),
    );
  }

  // ─── Toggle Active (admin-only via UI gate in ProductListCard) ─────────────
  Future<void> _toggleActive(ListProduct p, bool newActive) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(newActive ? 'Enable Product?' : 'Disable Product?'),
            content: Text(
              '${newActive ? "Enable" : "Disable"} "${p.productName}"?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: newActive ? _aSuccess : _aDanger,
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
        vcon: {'product_id': p.productId, 'active': newActive ? 1 : 0},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        _loadProducts(silent: true);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['content']?['message'] ?? 'Failed to update'),
              backgroundColor: _aDanger,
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
            backgroundColor: _aDanger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _aBg,
      appBar: _buildAppBar(),
      floatingActionButton: FloatingActionButton(
        onPressed: _openingAddProduct ? null : _openAddProduct,
        backgroundColor: _aPrimary,
        foregroundColor: Colors.white,
        elevation: 3,
        child:
            _openingAddProduct
                ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Colors.white,
                  ),
                )
                : const Icon(Icons.add_rounded, size: 28),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _buildQuickLinks(),
            _buildSearchBar(),
            _buildListingSummaryCards(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  AppBar _buildAppBar() => AppBar(
    backgroundColor: _aWhite,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _aBorder,
    surfaceTintColor: Colors.transparent,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _aInk),
      onPressed: () => Navigator.pop(context),
    ),
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Product Manager',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _aInk,
            letterSpacing: -0.3,
          ),
        ),
        Text(
          '$_totalRecords product${_totalRecords != 1 ? 's' : ''}',
          style: const TextStyle(
            fontSize: 11,
            color: _aSub,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _aBorder),
    ),
    actions: [
      if (_totalPages > 1) ...[
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_left_rounded,
            size: 26,
            color: _currentPage > 1 ? _aPrimary : _aSub,
          ),
          onPressed:
              _currentPage > 1 && !_loading
                  ? () {
                    setState(() => _currentPage--);
                    _loadProducts();
                  }
                  : null,
        ),
        Text(
          '$_currentPage/$_totalPages',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _aInk,
          ),
        ),
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_right_rounded,
            size: 26,
            color: _currentPage < _totalPages ? _aPrimary : _aSub,
          ),
          onPressed:
              _currentPage < _totalPages && !_loading
                  ? () {
                    setState(() => _currentPage++);
                    _loadProducts();
                  }
                  : null,
        ),
      ],
      IconButton(
        tooltip: 'Refresh live stock',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        icon:
            _refreshingStock
                ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _aPrimary,
                  ),
                )
                : const Icon(Icons.refresh_rounded, size: 20, color: _aPrimary),
        onPressed: _refreshingStock ? null : _refreshLiveStock,
      ),
      const SizedBox(width: 4),
    ],
  );

  // ─────────────────────────────────────────────────────────────────────────
  // QUICK LINKS  (Category · Banner · Combo · Package)
  // ─────────────────────────────────────────────────────────────────────────
  void _openPage(Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  Widget _buildQuickLinks() {
    final items = <_QuickLink>[
      _QuickLink(
        label: 'Category',
        icon: Icons.grid_view_rounded,
        colors: const [Color(0xFF8B5CF6), Color(0xFF7C3AED)],
        onTap: () => _openPage(const ProductCategoryManagementScreen()),
      ),
      _QuickLink(
        label: 'Banner',
        icon: Icons.image_rounded,
        colors: const [Color(0xFFF43F5E), Color(0xFFEC4899)],
        onTap: () => _openPage(const BannerManagementScreen()),
      ),
      _QuickLink(
        label: 'Combo',
        icon: Icons.layers_rounded,
        colors: const [Color(0xFFFB923C), Color(0xFFF97316)],
        onTap: () => _openPage(ComboListingScreen(isAdmin: widget.isAdmin)),
      ),
      _QuickLink(
        label: 'Package',
        icon: Icons.inventory_2_rounded,
        colors: const [Color(0xFF10B981), Color(0xFF059669)],
        onTap:
            () => _openPage(
              PackageListingScreen(
                employee: widget.employee ?? const <String, dynamic>{},
                isSuperAdmin: widget.isAdmin,
              ),
            ),
      ),
    ];

    return Container(
      color: _aWhite,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _QuickLinkButton(link: items[i])),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    final hasActiveFilters =
        !(_typeFilter.isEmpty ||
            (_typeFilter.length == 3 &&
                _typeFilter.contains('Regular') &&
                _typeFilter.contains('Nativer') &&
                _typeFilter.contains('Live'))) ||
        !(_businessTypeFilter.length == 1 &&
            _businessTypeFilter.contains('hyviun')) ||
        _statusFilter != 'all' ||
        _hideFilter != 'all' ||
        _approvalFilter != 'all' ||
        _categoryFilter.isNotEmpty;

    const double h = 36; // one compact height for every control in the row
    final borderRadius = BorderRadius.circular(12);
    OutlineInputBorder searchBorder(Color c, [double w = 1]) =>
        OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: BorderSide(color: c, width: w),
        );

    return Container(
      color: _aWhite,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          // ── Search (takes remaining width) ──
          Expanded(
            child: SizedBox(
              height: h,
              child: TextField(
                controller: _searchCtrl,
                textAlignVertical: TextAlignVertical.center,
                style: const TextStyle(fontSize: 13, color: _aInk),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search products…',
                  hintStyle: const TextStyle(fontSize: 13, color: _aSub),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: _aSub,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: h,
                  ),
                  suffixIcon:
                      _searchCtrl.text.isNotEmpty
                          ? GestureDetector(
                            onTap: () {
                              _searchCtrl.clear();
                              _currentPage = 1;
                              _loadProducts();
                              setState(() {});
                            },
                            child: const Icon(
                              Icons.close_rounded,
                              size: 17,
                              color: _aSub,
                            ),
                          )
                          : null,
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: h,
                  ),
                  filled: true,
                  fillColor: _aBg,
                  contentPadding: EdgeInsets.zero,
                  border: searchBorder(_aBorder),
                  enabledBorder: searchBorder(_aBorder),
                  focusedBorder: searchBorder(_aPrimary, 1.4),
                ),
                onSubmitted: (_) {
                  _currentPage = 1;
                  _loadProducts();
                },
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // ── Filter button + Hyviun / Velon toggle, same row ──
          GestureDetector(
            onTap: _openFilterSheet,
            child: Container(
              width: h,
              height: h,
              decoration: BoxDecoration(
                color: hasActiveFilters ? _aPrimary.withOpacity(0.08) : _aBg,
                borderRadius: borderRadius,
                border: Border.all(
                  color:
                      hasActiveFilters ? _aPrimary.withOpacity(0.4) : _aBorder,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    Icons.tune_rounded,
                    size: 19,
                    color: hasActiveFilters ? _aPrimary : _aSub,
                  ),
                  if (hasActiveFilters)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: _aDanger,
                          shape: BoxShape.circle,
                          border: Border.all(color: _aWhite, width: 1),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 84, child: _buildBusinessToggle()),
        ],
      ),
    );
  }

  // ── Listing summary cards (Listed / Delisted / Warning / Preorder) ──────
  // Tap a card to filter the list by that listing status; tap it again to
  // clear the filter.
  void _setListingFilter(String key) {
    setState(() {
      _listingStatusFilter = _listingStatusFilter == key ? 'all' : key;
      _currentPage = 1;
    });
    _loadProducts();
  }

  Widget _buildListingSummaryCards() {
    final items = <({String key, String label, IconData icon, Color color})>[
      (
        key: 'listed',
        label: 'Listed',
        icon: Icons.check_circle_outline_rounded,
        color: _aSuccess,
      ),
      (
        key: 'warning',
        label: 'Warning',
        icon: Icons.warning_amber_rounded,
        color: _aWarning,
      ),
      (
        key: 'preorder',
        label: 'Preorder',
        icon: Icons.schedule_rounded,
        color: _aPrimary,
      ),
      (
        key: 'delisted',
        label: 'Delisted',
        icon: Icons.block_rounded,
        color: _aDanger,
      ),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: _aWhite,
        border: Border(bottom: BorderSide(color: _aBorder)),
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

  // ── Hyviun / Velon logo toggle (same look as Departments app bar) ──────
  bool _isBusinessOn(String v) => _businessTypeFilter.contains(v);

  void _toggleBusiness(String v) {
    // Switch between Hyviun / Velon (one at a time).
    if (_businessTypeFilter.length == 1 && _businessTypeFilter.first == v) {
      return;
    }
    setState(() {
      _businessTypeFilter = [v];
      _currentPage = 1;
    });
    _loadProducts();
  }

  Widget _buildBusinessToggle() {
    // Logo-only Hyviun / Velon switch, same look as the Departments bar,
    // stretched over the remaining width with room around each logo.
    return Container(
      height: 36,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _aBorder),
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
                        _isBusinessOn(o.value)
                            ? Colors.white
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color:
                          _isBusinessOn(o.value)
                              ? o.color.withOpacity(0.55)
                              : Colors.transparent,
                      width: 1.2,
                    ),
                    boxShadow:
                        _isBusinessOn(o.value)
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
                    opacity: _isBusinessOn(o.value) ? 1.0 : 0.55,
                    child: Container(
                      width: 22,
                      height: 22,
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

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _aPrimary));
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
                  color: _aDanger.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  color: _aDanger,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _aSub, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loadProducts,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _aPrimary,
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
    if (_products.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _aBorder,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.search_off_rounded,
                color: _aSub,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No products found',
              style: TextStyle(
                color: _aSub,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }
    return Stack(
      children: [
        GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 90),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: 292, // fixed height: all cards identical
          ),
          itemCount: _products.length,
          itemBuilder:
              (_, i) => ProductListCard(
                product: _products[i],
                isAdmin: widget.isAdmin, // ← grid toggle is admin-only
                onTap: () => _openEditProduct(_products[i]),
                onIconTap: () => _openIconPreview(context, _products[i]),
                onToggle: (v) => _toggleActive(_products[i], v),
                onInfoTap: () => _openDetails(context, _products[i]),
              ),
        ),
        if (_refreshing)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: _aPrimary.withOpacity(0.1),
              valueColor: const AlwaysStoppedAnimation<Color>(_aPrimary),
            ),
          ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DIALOG / MODAL OPENERS
  // ─────────────────────────────────────────────────────────────────────────

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (_) => _FilterSheet(
            typeFilter: _typeFilter,
            businessTypeFilter: _businessTypeFilter,
            statusFilter: _statusFilter,
            hideFilter: _hideFilter,
            approvalFilter: _approvalFilter,
            categoryFilter: _categoryFilter,
            categories: _categories,
            onApply: (type, businessType, status, hide, approval, catIds) {
              setState(() {
                _typeFilter = type;
                _businessTypeFilter = businessType;
                _statusFilter = status;
                _hideFilter = hide;
                _approvalFilter = approval;
                _categoryFilter = catIds;
                _currentPage = 1;
              });
              _loadProducts();
            },
          ),
    );
  }

  Future<void> _openDetails(BuildContext context, ListProduct listed) async {
    final product = await _fetchProductDetails(listed.productId);
    if (product == null || !context.mounted) return;
    // Separate full page (tabs: Price Details · Product Info)
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => ProductDetailsPage(
              product: product,
              api: _api,
              onViewIcon: () => _openIconPreview(context, product),
            ),
      ),
    );
  }

  void _openIconPreview(BuildContext context, ListProduct product) {
    showDialog(
      context: context,
      builder:
          (_) => ProductIconPreviewDialog(
            productId: product.productId,
            productName: product.productName,
            imageFiles: product.imageFiles,
            onChanged: () => _loadProducts(silent: true),
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED HELPERS (also used by AddProductScreen → Existing Products)
// ─────────────────────────────────────────────────────────────────────────────
SpuPrice _toSpu(_SpuPrice s) => SpuPrice(
  spuId: s.spuId,
  type: s.type,
  marketPrice: s.marketPrice,
  pmnPrice: s.pmnPrice,
  nativerPrice: s.nativerPrice,
  fromDate: s.fromDate,
  toDate: s.toDate,
  source: s.source,
  isAppListing: s.isAppListing,
  isInternalListing: s.isInternalListing,
  status: s.status,
  isCurrent: s.isCurrent,
  rejectionReason: s.rejectionReason,
  staffName: s.staffName,
  createdAt: s.createdAt,
  approvedByName: s.approvedByName,
  approvedAt: s.approvedAt,
);

OfferPrice _toOffer(_OfferPrice o) => OfferPrice(
  offerId: o.offerId,
  mrpPrice: o.mrpPrice,
  offerPrice: o.offerPriceVal,
  discountPrice: o.discountPrice,
  discountPercentage: o.discountPct,
  fromDate: o.fromDate,
  toDate: o.toDate,
  fromTime: o.fromTime,
  toTime: o.toTime,
  isAppListing: o.isAppListing,
  isInternalListing: o.isInternalListing,
  status: o.status,
  isCurrent: o.isCurrent,
  rejectionReason: o.rejectionReason,
  staffName: o.staffName,
  createdAt: o.createdAt,
  approvedByName: o.approvedByName,
  approvedAt: o.approvedAt,
);

// ─── Convert ListProduct to ExistingProduct ──────────────────────────────
ExistingProduct listProductToExisting(ListProduct p) {
  return ExistingProduct(
    id: p.productId,
    name: p.productName,
    displayName: p.displayName,
    tamilName: p.tamilName,
    aliasName: p.aliasName,
    categoryId: p.categoryId,
    categoryName: p.categoryName,
    unitId: p.unitId,
    unit: p.unit,
    qty: p.productQty,
    qsQty: p.qsQty,
    qsUnit: p.qsUnit,
    qsProductId: p.qsProductId,
    qsProductName: p.qsProductName,
    areaId: p.areaId,
    area: p.area,
    type: p.type,
    businessType: p.businessType,
    isActive: p.isActive,
    isHidden: p.isHidden,
    preorder: p.preorder,
    minPrice: p.minPrice,
    maxPrice: p.maxPrice,
    isInternalListing: p.isInternalListing,
    isAppListing: p.isAppListing,
    description: p.description ?? '',
    audioUrls: p.audioUrls,
    audioUrl: p.audioUrls.isNotEmpty ? p.audioUrls.last : '',
    videoUrls: p.videoUrls,
    imageFiles: p.imageFiles,
    spuPrice: p.spuPrice != null ? _toSpu(p.spuPrice!) : null,
    offerPrice: p.offerPrice != null ? _toOffer(p.offerPrice!) : null,
    spuPrices: p.spuPrices.map(_toSpu).toList(),
    offerPrices: p.offerPrices.map(_toOffer).toList(),
    latestUnitPrice: p.latestUnitPrice,
    latestPurchasePrice: p.latestPurchasePrice,
    recommendedSalesPrice: p.recommendedSalesPrice,
    marginPercent: p.marginPercent,
  );
}

// ─── Create QSProduct from ListProduct ──────────────────────────────────
QSProduct listProductToQS(ListProduct p) {
  return QSProduct(
    id: p.qsProductId.isNotEmpty ? p.qsProductId : p.productId,
    name: p.qsProductName.isNotEmpty ? p.qsProductName : p.productName,
    displayName: p.displayName,
    categoryId: p.categoryId,
    categoryName: p.categoryName,
    unitId: p.unitId,
    unit: p.qsUnit.isNotEmpty ? p.qsUnit : p.unit,
    description: p.description,
    tamilName: p.tamilName,
    aliasName: p.aliasName,
    itemsCount: 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT CARD (Matches AddProductScreen's _existingProductCard)
// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// QUICK LINK BUTTON
// ─────────────────────────────────────────────────────────────────────────────
class _QuickLink {
  final String label;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;
  const _QuickLink({
    required this.label,
    required this.icon,
    required this.colors,
    required this.onTap,
  });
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
          // Light tint of the card's own colour; a bit stronger when selected.
          color: color.withOpacity(selected ? 0.18 : 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? color : color.withOpacity(0.22),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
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
                    textAlign: TextAlign.center,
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
              textAlign: TextAlign.center,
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

class _QuickLinkButton extends StatefulWidget {
  final _QuickLink link;
  const _QuickLinkButton({required this.link});

  @override
  State<_QuickLinkButton> createState() => _QuickLinkButtonState();
}

class _QuickLinkButtonState extends State<_QuickLinkButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    final accent = link.colors.first;
    final tintTop = Color.lerp(Colors.white, accent, 0.10)!;
    final tintBottom = Color.lerp(Colors.white, accent, 0.22)!;
    const radius = BorderRadius.all(Radius.circular(12));

    return AnimatedScale(
      scale: _pressed ? 0.95 : 1.0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            colors: [tintTop, tintBottom],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: accent.withOpacity(0.16),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: link.onTap,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            splashColor: accent.withOpacity(0.12),
            highlightColor: accent.withOpacity(0.06),
            child: SizedBox(
              height: 38,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(link.icon, size: 14, color: accent),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        link.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _aInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProductListCard extends StatelessWidget {
  final ListProduct product;
  final bool isAdmin; // ← grid toggle is admin-only
  final VoidCallback onTap;
  final VoidCallback onIconTap;
  final void Function(bool) onToggle;
  final VoidCallback onInfoTap;

  const ProductListCard({
    required this.product,
    required this.isAdmin,
    required this.onTap,
    required this.onIconTap,
    required this.onToggle,
    required this.onInfoTap,
  });

  static String _fmtPrice(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  // Fixed height of the details zone so the image zone is the same size on
  // every card (no big / small cards side by side).
  static const double _detailsHeight = 142;

  @override
  Widget build(BuildContext context) {
    final listing = product.listingStatus;
    final stock = product.stockStatus;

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
              product.isRejected
                  ? Border.all(color: _aDanger.withOpacity(0.7), width: 1.5)
                  : Border.all(color: _aBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Image zone (tinted by listing status) ──────────────────
            Expanded(
              child: Stack(
                children: [
                  // Image / placeholder covers the whole zone edge to edge.
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: onIconTap,
                      child: ProductIcon(
                        productId: product.productId,
                        imageFiles: product.imageFiles,
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  // Top-left: listing status
                  if (listing != null)
                    Positioned(top: 6, left: 6, child: _listingBadge(product)),
                  // Top-right: business logo — tap to open details
                  if (_businessOption(product.businessType) != null)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onInfoTap,
                        child: _BusinessAvatar(
                          businessType: product.businessType,
                          size: 28,
                        ),
                      ),
                    ),
                  // Bottom-right: quantity
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: _pill(product.qtyLabel, _aPrimary, solid: true),
                  ),
                ],
              ),
            ),
            // ── Details zone (fixed height) ──────────────────────────────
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
                          Expanded(child: _priceRow(product)),
                          SizedBox(
                            width: 38,
                            height: 24,
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: IgnorePointer(
                                ignoring: !isAdmin, // admin-only
                                child: Switch(
                                  value: product.isActive,
                                  onChanged: onToggle,
                                  activeColor: _aSuccess,
                                  activeTrackColor: _aSuccess.withOpacity(0.35),
                                  inactiveThumbColor: _aDanger,
                                  inactiveTrackColor: _aDanger.withOpacity(0.3),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      product.displayName.isNotEmpty
                          ? product.displayName
                          : (product.productName.trim().isEmpty
                              ? '(Untitled product)'
                              : product.productName),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _aInk,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      product.categoryName.isNotEmpty
                          ? product.categoryName
                          : (product.description?.isNotEmpty == true
                              ? product.description!
                              : 'No category'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: _aSub,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Badges BELOW the category — always ONE row
                    // (scales down a little if the card is narrow).
                    SizedBox(
                      height: 18,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (product.priceBadgeLabel != null)
                              _pill(product.priceBadgeLabel!, _aWarning),
                            if (product.isRejected || product.isPending) ...[
                              const SizedBox(width: 4),
                              _approvalFlag(product),
                            ],
                            if (stock != null) ...[
                              const SizedBox(width: 4),
                              _pill(
                                _stockBadgeText(product),
                                _stockColor(stock),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    // Price validity footer pinned to the bottom
                    _validityFooter(product),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _approvalFlag(ListProduct p) {
    if (p.isRejected) {
      return _tapReason(
        title: 'Rejection reason',
        message: p.rejectionReason ?? 'No reason was provided.',
        color: _aDanger,
        child: _pill('Rejected', _aDanger, solid: true, info: true),
      );
    }
    return _pill('Pending', _aWarning, solid: true);
  }

  /// Listing status badge. "Delisted" is tappable → shows why it is delisted.
  Widget _listingBadge(ListProduct p) {
    final status = p.listingStatus!;
    final color = _listingColor(status);
    if (status.toLowerCase() == 'delisted') {
      return _tapReason(
        title: 'Delist reason',
        message: _delistReasonText(p.delistReason),
        color: color,
        child: _pill(status, color, solid: true, info: true),
      );
    }
    return _pill(status, color, solid: true);
  }

  String _delistReasonText(String? code) {
    switch ((code ?? '').toLowerCase()) {
      case 'no_price':
        return 'No price is valid today.';
      case 'app_listing_off':
        return 'App listing is turned off for this product.';
      case 'no_slots':
        return 'No delivery slots are available.';
      case 'out_of_stock':
        return 'Product is out of stock.';
      case 'product_inactive':
        return 'Product is inactive.';
      case 'no_sales_no_purchase':
        return 'No sales or purchase history to set a preorder price.';
      case '':
        return 'No reason was provided.';
      default:
        // Fallback: make an unknown code readable (e.g. "out_of_range")
        final t = code!.replaceAll('_', ' ');
        return t[0].toUpperCase() + t.substring(1) + '.';
    }
  }

  /// Wraps a badge so tapping it opens a small popup anchored under it.
  Widget _tapReason({
    required Widget child,
    required String title,
    required String message,
    required Color color,
  }) {
    return Builder(
      builder:
          (ctx) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap:
                () => _showReasonPopup(
                  ctx,
                  title: title,
                  message: message,
                  color: color,
                ),
            child: child,
          ),
    );
  }

  void _showReasonPopup(
    BuildContext ctx, {
    required String title,
    required String message,
    required Color color,
  }) {
    final box = ctx.findRenderObject() as RenderBox;
    final overlay = Overlay.of(ctx).context.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero, ancestor: overlay);
    // Anchor the popup just below the tapped badge.
    final position = RelativeRect.fromRect(
      Rect.fromLTWH(origin.dx, origin.dy + box.size.height + 4, 0, 0),
      Offset.zero & overlay.size,
    );

    showMenu<void>(
      context: ctx,
      position: position,
      color: Colors.white,
      elevation: 8,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withOpacity(0.35)),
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
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 14, color: color),
                    const SizedBox(width: 6),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: _aInk,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Color _listingColor(String status) {
    switch (status.toLowerCase()) {
      case 'listed':
        return _aSuccess;
      case 'delisted':
        return _aDanger;
      case 'preorder':
        return _aPrimary;
      case 'warning':
        return _aWarning;
      default:
        return _aGray;
    }
  }

  // Badge text: "Out of Stock" / "New Product" -> show that status text;
  // any other status -> current stock with the QS unit (e.g. "20 Kg").
  String _stockBadgeText(ListProduct p) {
    final status = (p.stockStatus ?? '').trim();
    final s = status.toLowerCase();
    if (s == 'out of stock' || s == 'new product') return status;
    return p.currentStockLabel ?? status;
  }

  // ── Stock status chip + price remaining days + valid-till ───────────────
  Color _stockColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('out')) return _aDanger;
    if (s.contains('good')) return _aSuccess;
    if (s.contains('moving') || s.contains('low')) return _aWarning;
    if (s.contains('new')) return _aInfo;
    return _aGray;
  }

  /// One pill style for EVERY badge on the card (same height, same font),
  /// so nothing looks bigger or smaller than its neighbour.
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
  Widget _validityFooter(ListProduct p) {
    final days = p.priceDaysRemaining;
    if (days == null) return const SizedBox(height: 28);

    final Color color =
        days <= 0 ? _aDanger : (days <= 15 ? _aWarning : _aSuccess);
    final Color textColor = Color.alphaBlend(
      Colors.black.withOpacity(0.35),
      color,
    );
    final String label =
        days <= 0
            ? 'Ends today'
            : (days == 1 ? '1 day left' : '$days days left');

    String? till;
    if (days > 0 && p.priceValidTill != null) {
      final dt = DateTime.tryParse(p.priceValidTill!);
      till =
          dt == null ? p.priceValidTill : DateFormat('dd MMM yyyy').format(dt);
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
            // Takes ALL the remaining width (Spacer + Flexible split it in
            // half and cut the date). FittedBox shrinks only if truly needed.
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

  /// "₹ 460.00" — the ₹ is smaller than the amount, with a space after it.
  InlineSpan _rupeeSpan(String amount, double size) => TextSpan(
    children: [
      TextSpan(text: '₹ ', style: TextStyle(fontSize: size * 0.72)),
      TextSpan(text: amount),
    ],
  );

  String _fmtRangeValue(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  Widget _priceRow(ListProduct p) {
    final price = p.displayPrice;
    final strike = p.strikePrice;

    if (price == null && p.hasPriceRange) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  _rupeeSpan(_fmtRangeValue(p.rangeMin ?? p.rangeMax!), 14),
                  if (p.rangeMin != null &&
                      p.rangeMax != null &&
                      p.rangeMin != p.rangeMax) ...[
                    const TextSpan(text: '  -  '),
                    _rupeeSpan(_fmtRangeValue(p.rangeMax!), 14),
                  ],
                ],
              ),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: _aInk,
              ),
            ),
          ],
        ),
      );
    }

    if (price == null) {
      return const Text(
        'No price',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: _aSub,
        ),
      );
    }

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
            color: _aInk,
          ),
        ),
        if (strike != null && strike > price) ...[
          const SizedBox(width: 6),
          Text.rich(
            _rupeeSpan(_fmtPrice(strike), 11),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _aSub,
              decoration: TextDecoration.lineThrough,
              decorationColor: _aSub,
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT DETAILS PAGE
// ─────────────────────────────────────────────────────────────────────────────
/// Thin dashed divider used inside the price cards.
class _DashedLine extends StatelessWidget {
  final bool vertical;
  final Color color;
  const _DashedLine({this.vertical = false, this.color = _aBorder});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: vertical ? 1 : double.infinity,
      height: vertical ? null : 1,
      child: CustomPaint(painter: _DashedLinePainter(vertical, color)),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  final bool vertical;
  final Color color;
  _DashedLinePainter(this.vertical, this.color);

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
  bool shouldRepaint(covariant _DashedLinePainter old) =>
      old.vertical != vertical || old.color != color;
}

/// One label/value field in the Product Info tab grid.
class _InfoField {
  final String label;
  final String value;
  final Color? color;
  final bool full;
  const _InfoField(this.label, this.value, {this.color, this.full = false});
}

/// Opens the product details page for [productId] from any screen.
/// [initialTab]: 0 = Price Details, 1 = Product Info.
Future<void> openProductInfoScreen(
  BuildContext context,
  String productId, {
  int initialTab = 0,
}) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final api = ApiService();

  // Loader as its own route, so we remove exactly this and nothing else.
  final loader = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder:
        (_) => const PopScope(
          canPop: false,
          child: Center(child: CircularProgressIndicator(color: _aPrimary)),
        ),
  );
  navigator.push(loader);

  ListProduct? product;
  String error = 'Failed to load product';
  try {
    final data = await api.callApi(
      requestTag: 'get_product_details',
      vcon: {'product_id': productId},
    );
    final content = data['content'];
    if (content != null &&
        content['error'] != true &&
        content['product'] is Map) {
      product = ListProduct.fromJson(
        Map<String, dynamic>.from(content['product'] as Map),
      );
    } else {
      error = content?['message']?.toString() ?? error;
    }
  } catch (e) {
    error = 'Error: $e';
  }

  if (loader.isActive) navigator.removeRoute(loader);
  if (!context.mounted) return;

  final loaded = product;
  if (loaded == null) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: _aDanger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    return;
  }

  navigator.push(
    MaterialPageRoute(
      builder:
          (pageCtx) => ProductDetailsPage(
            product: loaded,
            api: api,
            initialTab: initialTab,
            onViewIcon:
                () => showDialog(
                  context: navigator.context,
                  builder:
                      (_) => ProductIconPreviewDialog(
                        productId: loaded.productId,
                        productName: loaded.productName,
                        imageFiles: loaded.imageFiles,
                      ),
                ),
          ),
    ),
  );
}

class ProductDetailsPage extends StatelessWidget {
  final ListProduct product;
  final int initialTab;
  final ApiService api;
  final VoidCallback onViewIcon;

  const ProductDetailsPage({
    required this.product,
    required this.api,
    required this.onViewIcon,
    this.initialTab = 0,
  });

  String _fmtDate(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '-';
    final parsed = DateTime.tryParse(s);
    if (parsed == null) return s;
    return DateFormat('dd MMM yyyy').format(parsed);
  }

  String _fmtDateTime(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '-';
    final parsed = DateTime.tryParse(s);
    if (parsed == null) return s;
    return DateFormat('dd MMM yyyy, hh:mm a').format(parsed);
  }

  /// "22 Nov 2026 - 12:55 PM" (accepts yyyy-MM-dd HH:mm:ss or dd/MM/yyyy HH:mm:ss)
  String _fmtSubmittedAt(String raw) => _fmtSubmittedStamp(raw);

  /// Submitted by : Sowmya R  ( 22 Nov 2026 - 12:55 PM )
  Widget _submittedByRow(String staffName, String createdAt) {
    final name = staffName.trim();
    final when = _fmtSubmittedAt(createdAt);
    if (name.isEmpty && when.isEmpty) return const SizedBox.shrink();
    final value =
        name.isEmpty ? '( $when )' : (when.isEmpty ? name : '$name  ( $when )');
    return _detailRow('Submitted by', value);
  }

  @override
  Widget build(BuildContext context) {
    final p = product;
    final label = p.displayName.isNotEmpty ? p.displayName : p.productName;
    return DefaultTabController(
      length: 2,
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
            icon: const Icon(Icons.arrow_back_rounded, color: _aInk),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Row(
            children: [
              GestureDetector(
                onTap: onViewIcon,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: ProductIcon(
                    productId: p.productId,
                    imageFiles: p.imageFiles,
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
                        color: _aInk,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      'ID: ${p.productId}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: _aSub,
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
                  labelColor: _aPrimary,
                  unselectedLabelColor: _aSub,
                  indicatorColor: _aPrimary,
                  indicatorWeight: 2.4,
                  labelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                  unselectedLabelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  tabs: [Tab(text: 'Price Details'), Tab(text: 'Product Info')],
                ),
                Container(height: 1, color: _aBorder),
              ],
            ),
          ),
        ),
        body: Builder(
          // context below the DefaultTabController (for the "history" button)
          builder:
              (ctx) => TabBarView(
                children: [
                  _buildPriceDetailsTab(p, ctx),
                  _buildProductInfoTab(p, ctx),
                ],
              ),
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // PRODUCT INFO TAB  (compact card layout)
  //   Hero card (name + chips + stock) → Product details → QS mapping →
  //   Media → Status & approval
  // ───────────────────────────────────────────────────────────────────────────
  Widget _buildProductInfoTab(ListProduct p, BuildContext ctx) {
    final approvalColor =
        p.isRejected ? _aDanger : (p.isPending ? _aWarning : _aSuccess);
    final sameName =
        p.displayName.trim().isEmpty ||
        p.displayName.trim() == p.productName.trim();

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
          if (p.isRejected)
            _infoBanner(
              Icons.flag_rounded,
              'Product Rejected',
              p.rejectionReason ?? 'No reason provided',
              _aDanger,
            ),
          if (p.hasWarning)
            _infoBanner(
              Icons.warning_amber_rounded,
              'Warning',
              p.warningText,
              _aWarning,
            ),
          _infoCard(
            icon: Icons.info_outline_rounded,
            title: 'Product details',
            child: _fieldGrid([
              _InfoField(
                'Display name',
                sameName ? 'Same as product name' : p.displayName,
                color: sameName ? _aSub : null,
                full: true,
              ),
              if ((p.tamilName ?? '').isNotEmpty)
                _InfoField('Tamil name', p.tamilName!),
              if ((p.aliasName ?? '').isNotEmpty)
                _InfoField('Alias name', p.aliasName!),
              _InfoField('Category', p.categoryName),
              _InfoField('Qty / Unit', p.qtyLabel),
              _InfoField('Type', p.type),
              _InfoField('Area', p.area.trim()),
              _InfoField(
                'Description',
                (p.description ?? '').isNotEmpty
                    ? p.description!
                    : 'No description added',
                color: (p.description ?? '').isNotEmpty ? null : _aSub,
                full: true,
              ),
            ]),
          ),
          const SizedBox(height: 10),
          _infoCard(
            icon: Icons.link_rounded,
            title: 'QS mapping',
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: _qsBox(
                      'QS product',
                      p.qsProductName.isNotEmpty ? p.qsProductName : '-',
                    ),
                  ),
                  Container(
                    width: 26,
                    height: 26,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: _aSuccess.withOpacity(0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: _aSuccess,
                    ),
                  ),
                  Expanded(
                    child: _qsBox(
                      'QS qty / unit',
                      '${p.qsQty.toStringAsFixed(3)} ${p.qsUnit}',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          _infoCard(
            icon: Icons.perm_media_outlined,
            title: 'Media',
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _mediaTile(
                          Icons.mic_rounded,
                          'Audio',
                          p.audioUrls.isEmpty
                              ? 'Not added'
                              : '${p.audioUrls.length} added',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _mediaTile(
                          Icons.videocam_rounded,
                          'Video',
                          p.videoUrls.isEmpty
                              ? 'Not added'
                              : '${p.videoUrls.length} added',
                        ),
                      ),
                    ],
                  ),
                  if (p.audioUrls.isNotEmpty) _audioPlayerRow(p.audioUrls),
                  if (p.videoUrls.isNotEmpty)
                    _mediaRow(
                      ctx,
                      'Video',
                      Icons.videocam_rounded,
                      p.videoUrls,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          _infoCard(
            icon: Icons.toggle_on_outlined,
            title: 'Status & approval',
            child: _fieldGrid([
              _InfoField(
                'Active',
                p.isActive ? 'Yes' : 'No',
                color: p.isActive ? _aSuccess : _aDanger,
              ),
              _InfoField(
                'Hidden',
                p.isHidden ? 'Yes' : 'No',
                color: p.isHidden ? _aWarning : _aSub,
              ),
              _InfoField(
                'Approval status',
                p.approvalLabel,
                color: approvalColor,
              ),
              if ((p.updatedByName ?? '').isNotEmpty)
                _InfoField('Updated by', p.updatedByName!),
              if (p.createdAt.isNotEmpty)
                _InfoField('Created at', _fmtDateTime(p.createdAt)),
              if (p.updatedAt.isNotEmpty)
                _InfoField('Updated at', _fmtDateTime(p.updatedAt)),
              if ((p.approvedByName ?? '').isNotEmpty)
                _InfoField('Reviewed by', p.approvedByName!),
              if ((p.approvedAt ?? '').isNotEmpty)
                _InfoField('Reviewed at', _fmtDateTime(p.approvedAt)),
            ]),
          ),
        ],
      ),
    );
  }

  // ── Info-tab building blocks ──────────────────────────────────────────────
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
                    color: _aSuccess.withOpacity(0.14),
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
                    color: _aInk,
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

  Widget _infoHero(ListProduct p, Color approvalColor) {
    final label = p.displayName.isNotEmpty ? p.displayName : p.productName;
    final sub = [
      p.categoryName,
      p.area.trim(),
    ].where((e) => e.isNotEmpty).join(' · ');
    final stockText = p.currentStockLabel ?? 'Not available';
    final stockStatus = (p.stockStatus ?? '').trim();

    Widget stat(String t, String v, Color c) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _aSub,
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
              color: c,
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
                    child: ProductIcon(
                      productId: product.productId,
                      imageFiles: product.imageFiles,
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
                        p.productName,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: _aInk,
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
                            color: _aSub,
                          ),
                        ),
                      ],
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _infoChip(
                            p.isActive ? 'Active' : 'Inactive',
                            p.isActive ? _aSuccess : _aDanger,
                          ),
                          if (p.isHidden) _infoChip('Hidden', _aWarning),
                          _infoChip(
                            p.isRejected
                                ? 'Rejected'
                                : (p.isPending
                                    ? 'Approval pending'
                                    : 'Approved'),
                            approvalColor,
                          ),
                          if (p.type.isNotEmpty) _infoChip(p.type, _aGray),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const _DashedLine(),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: stat(
                    'Current stock',
                    stockText,
                    p.currentStockLabel == null
                        ? _aSub
                        : (stockStatus.toLowerCase().contains('out')
                            ? _aDanger
                            : _aInk),
                  ),
                ),
                if (stockStatus.isNotEmpty) ...[
                  const _DashedLine(vertical: true),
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
                      color: _aInk,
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
  Widget _fieldGrid(List<_InfoField> fields) {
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

  Widget _fieldCell(_InfoField f) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          f.label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: _aSub,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          f.value.isEmpty ? '-' : f.value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            height: 1.3,
            color: f.color ?? _aInk,
          ),
        ),
      ],
    );
  }

  Widget _qsBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F3F3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _aSub,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              height: 1.3,
              color: _aInk,
            ),
          ),
        ],
      ),
    );
  }

  Widget _mediaTile(IconData icon, String label, String value) {
    final added = !value.startsWith('Not');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE3E7EF)),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color:
                  added ? _aSuccess.withOpacity(0.14) : const Color(0xFFF0F3F3),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 14, color: added ? _aSuccess : _aSub),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _aSub,
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: added ? _aInk : _aSub,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _listingRows(
    bool isApp,
    bool isInternal,
    String status,
    String? rejection,
    bool shownInApp,
  ) {
    return Column(
      children: [
        _detailRow(
          'App Listing',
          isApp ? 'Yes' : 'No',
          valueColor: isApp ? _aSuccess : _aSub,
        ),
        _detailRow(
          'Internal Listing',
          isInternal ? 'Yes' : 'No',
          valueColor: isInternal ? _aSuccess : _aSub,
        ),
        _detailRow(
          'Status',
          status,
          valueColor: status == 'Rejected' ? _aDanger : null,
        ),
        if ((rejection ?? '').isNotEmpty) _detailRow('Reason', rejection!),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // PRICE CARD (shared by Regular / SPU prices and Offer prices)
  //   Row 1  : small numbered circle (1, 2, 3 …)
  //   Row 2  : price  +  MRP
  //   Corner : ribbon  Regular (spu_prices) / Offer (offer_prices)
  //   Row 3  : "Nativer price" title  +  product.type badge (Regular/Live/Nativer…)
  //   Row 4  : listing badge
  //   Row 5  : validity badge  +  days-left badge (at the row end)
  //   Row 6  : approval | submitted  (same shade, 1 : 1)
  //   Row 7  : rejection reason (only when rejected)
  //
  // TYPE SOURCE : product.type  (content.product.type, e.g. "Regular") → title row.
  // ───────────────────────────────────────────────────────────────────────────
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
        color: _aPrimary.withOpacity(0.12),
        shape: BoxShape.circle,
        border: Border.all(color: _aPrimary.withOpacity(0.35)),
      ),
      child: Text(
        '$n',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: _aPrimary,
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
      color = _aGray;
      icon = Icons.history_rounded;
    } else if (days == 0) {
      label = 'Ends today';
      color = _aDanger;
      icon = Icons.schedule_rounded;
    } else {
      label = days == 1 ? '1 day left' : '$days days left';
      color = days <= 15 ? _aWarning : _aSuccess;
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
            : _fmtSubmittedStamp(
              when,
              shortYear: true,
            ).replaceFirst(' - ', ' · ');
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
                    color: _aSub,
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
  }) {
    final isRejected = status == 'rejected';
    final isPending = status == 'pending';
    final statusColor =
        isRejected ? _aDanger : (isPending ? _aWarning : _aSuccess);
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
                                    color: _aGray,
                                  ),
                                  children: [
                                    const TextSpan(
                                      text: 'MRP',
                                      style: TextStyle(
                                        decoration: TextDecoration.lineThrough,
                                        decorationColor: _aGray,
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
                                color: _aSub,
                              ),
                            ),
                            if (productType.trim().isNotEmpty)
                              _priceTypeBadge(productType.trim(), _aPrimary),
                            listing.isEmpty
                                ? _priceChip(
                                  Icons.inventory_2_outlined,
                                  'List: None',
                                  bg: const Color(0xFFF0F3F3),
                                  fg: _aSub,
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
                              fg: _aInk,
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
                  child: _priceCornerRibbon(typeBadge, typeColor, typeIcon),
                ),
              ],
            ),
            const _DashedLine(),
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
                        titleColor: _aSub, // light black label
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
                        color: _aGray,
                        titleColor: _aSub, // light black label
                        nameColor: _aInk, // black name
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
                color: _aDanger.withOpacity(0.07),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 17,
                      color: _aDanger,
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
                              color: _aDanger,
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
                              color: _aInk,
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

  Widget _spuPriceCard(_SpuPrice s, int i, int total, String productType) {
    return _priceCardShell(
      productType: s.type.isNotEmpty ? s.type : productType,
      number: i + 1,
      toDate: s.toDate,
      priceLabel: 'Nativer price',
      priceColor: _aSuccess,
      price: s.nativerPrice,
      mrp: s.marketPrice,
      validity: _fmtValidity(s.fromDate, s.toDate),
      typeBadge: 'Regular', // came from spu_prices
      typeColor: _aSuccess,
      typeIcon: Icons.sell_outlined,
      isApp: s.isAppListing,
      isInternal: s.isInternalListing,
      isCurrent: s.isCurrent,
      status: s.status,
      staffName: s.staffName,
      createdAt: s.createdAt,
      approvedByName: s.approvedByName,
      approvedAt: s.approvedAt,
      rejectionReason: s.rejectionReason,
    );
  }

  Widget _offerPriceCard(_OfferPrice o, int i, int total, String productType) {
    return _priceCardShell(
      productType: productType,
      number: i + 1,
      toDate: o.toDate,
      priceLabel: 'Nativer price',
      priceColor: _aDanger,
      price: o.offerPriceVal,
      mrp: o.mrpPrice,
      validity: _fmtValidity(
        o.fromDate,
        o.toDate,
        fromTime: o.fromTime,
        toTime: o.toTime,
      ),
      typeBadge: 'Offer',
      typeColor: _aDanger,
      typeIcon: Icons.local_fire_department_rounded,
      isApp: o.isAppListing,
      isInternal: o.isInternalListing,
      isCurrent: o.isCurrent,
      status: o.status,
      staffName: o.staffName,
      createdAt: o.createdAt,
      approvedByName: o.approvedByName,
      approvedAt: o.approvedAt,
      rejectionReason: o.rejectionReason,
    );
  }

  // 850.0 -> "850", 85.5 -> "85.50"
  String _lpAmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  Widget _buildPriceDetailsTab(ListProduct p, BuildContext ctx) {
    final approvalColor =
        p.isRejected ? _aDanger : (p.isPending ? _aWarning : _aSuccess);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        40 + MediaQuery.of(ctx).padding.bottom + 40,
      ),
      children: [
        // product card (name + chips + stock details) — first card
        _infoHero(p, approvalColor),
        const SizedBox(height: 16),
        for (var i = 0; i < p.allOfferPrices.length; i++)
          _offerPriceCard(
            p.allOfferPrices[i],
            i,
            p.allOfferPrices.length + p.allSpuPrices.length,
            p.type,
          ),
        for (var i = 0; i < p.allSpuPrices.length; i++)
          _spuPriceCard(
            p.allSpuPrices[i],
            p.allOfferPrices.length + i, // numbering continues after offers
            p.allOfferPrices.length + p.allSpuPrices.length,
            p.type, // ← type comes from product.type in the response
          ),
        if (p.allOfferPrices.isEmpty && p.allSpuPrices.isEmpty) ...[
          _detailCard([_detailRow('Price', 'Not set', valueColor: _aSub)]),
          const SizedBox(height: 16),
        ],
        if (p.latestUnitPrice != null || p.latestPurchasePrice != null) ...[
          _detailSectionLabel('Last Purchase'),
          _detailCard([
            // one line:  ₹850 / Kg  ·  ₹85 / 100 g
            _detailRow(
              'Last Purchase',
              [
                if (p.latestUnitPrice != null)
                  '₹${_lpAmt(p.latestUnitPrice!)}'
                      '${p.qsUnit.trim().isNotEmpty ? ' / ${p.qsUnit.trim()}' : ''}',
                if (p.latestPurchasePrice != null)
                  '₹${_lpAmt(p.latestPurchasePrice!)}'
                      '${p.qtyLabel.trim().isNotEmpty ? ' / ${p.qtyLabel.trim()}' : ''}',
              ].join('  ·  '),
            ),
          ]),
          const SizedBox(height: 16),
        ],
        // price history (graph + Purchase / Regular / Deal tables)
        _detailSectionLabel('Price History'),
        _PriceHistorySheet(
          api: api,
          productId: p.productId,
          productLabel:
              p.displayName.isNotEmpty ? p.displayName : p.productName,
          embedded: true,
          inline: true,
        ),
      ],
    );
  }

  Color _stockColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('out')) return _aDanger;
    if (s.contains('good')) return _aSuccess;
    if (s.contains('moving') || s.contains('low')) return _aWarning;
    if (s.contains('new')) return _aInfo;
    return _aGray;
  }

  /// Playable audio list (same player as the Edit modal → Media tab).
  Widget _audioPlayerRow(List<String> urls) {
    if (urls.isEmpty) {
      return _detailRow('Audio', 'Not added', valueColor: _aSub);
    }
    String tail(String url) {
      final u = Uri.tryParse(url);
      if (u == null || u.pathSegments.isEmpty) return url;
      final last = u.pathSegments.last;
      return last.isEmpty ? url : last;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Audio (${urls.length}) · tap ▶ to listen',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: _aSub,
            ),
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < urls.length; i++)
            ProductAudioTile(
              key: ValueKey('audio_${urls[i]}_$i'),
              url: urls[i],
              label: 'Audio ${i + 1} · ${tail(urls[i])}',
              color: _aPrimary,
              background: _aBg,
              textColor: _aInk,
            ),
        ],
      ),
    );
  }

  /// Opens a video link in YouTube / the browser (same behaviour as the
  /// edit form's Media tab).
  Future<void> _openVideoLink(BuildContext ctx, String url) async {
    HapticFeedback.selectionClick();
    final uri = Uri.tryParse(url.trim());
    var ok = false;
    if (uri != null) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
    if (!ok && ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text("Couldn't open this video link"),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _mediaRow(
    BuildContext ctx,
    String label,
    IconData icon,
    List<String> urls,
  ) {
    if (urls.isEmpty) {
      return _detailRow(label, 'Not added', valueColor: _aSub);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label (${urls.length}) · tap to open',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _aSub,
            ),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < urls.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: _aBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _aBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _openVideoLink(ctx, urls[i]),
                onLongPress: () {
                  Clipboard.setData(ClipboardData(text: urls[i]));
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text('$label link copied'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _aDanger.withOpacity(0.10),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _aDanger,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          urls[i],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _aPrimary,
                            decoration: TextDecoration.underline,
                            decorationColor: _aPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(
                          Icons.play_circle_fill_rounded,
                          size: 22,
                          color: _aDanger,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _detailSectionLabel(String title) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 7),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: _aSub,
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
                color: _aSub,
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
                color: valueColor ?? _aInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER SHEET
// ─────────────────────────────────────────────────────────────────────────────
enum _FilterSection {
  approval,
  type,
  businessType,
  status,
  visibility,
  category,
}

class _FilterSheet extends StatefulWidget {
  final List<String> typeFilter;
  final List<String> businessTypeFilter;
  final String statusFilter;
  final String hideFilter;
  final String approvalFilter;
  final List<String> categoryFilter;
  final List<Cat> categories;
  final void Function(
    List<String> type,
    List<String> businessType,
    String status,
    String hide,
    String approval,
    List<String> categoryIds,
  )
  onApply;

  const _FilterSheet({
    required this.typeFilter,
    required this.businessTypeFilter,
    required this.statusFilter,
    required this.hideFilter,
    required this.approvalFilter,
    required this.categoryFilter,
    required this.categories,
    required this.onApply,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late List<String> _type;
  late List<String> _businessType;
  late String _status;
  late String _hide;
  late String _approval;
  late List<String> _catIds;
  _FilterSection _section = _FilterSection.approval;

  static const _allTypes = ['Regular', 'Nativer', 'Live'];
  static const _allBusinessTypes = ['hyviun', 'velon'];
  static const _defaultBusinessType = ['hyviun'];
  static const _gradA = Color(0xFF2563EB);
  static const _gradB = Color(0xFF7C3AED);
  static const _railBg = Color(0xFFF8F9FB);

  static const _sectionLabels = {
    _FilterSection.approval: 'Approval Status',
    _FilterSection.type: 'Type',
    _FilterSection.businessType: 'Business Type',
    _FilterSection.status: 'Status',
    _FilterSection.visibility: 'Visibility',
    _FilterSection.category: 'Category',
  };

  @override
  void initState() {
    super.initState();
    _type =
        widget.typeFilter.isEmpty
            ? List.of(_allTypes)
            : List.of(widget.typeFilter);
    _businessType =
        widget.businessTypeFilter.isEmpty
            ? List.of(_defaultBusinessType)
            : List.of(widget.businessTypeFilter);
    _status = widget.statusFilter;
    _hide = widget.hideFilter;
    _approval = widget.approvalFilter;
    _catIds = List.of(widget.categoryFilter);
  }

  bool _isModified(_FilterSection s) {
    switch (s) {
      case _FilterSection.approval:
        return _approval != 'all';
      case _FilterSection.type:
        return !(_type.length == _allTypes.length &&
            _allTypes.every(_type.contains));
      case _FilterSection.businessType:
        return !(_businessType.length == 1 && _businessType.contains('hyviun'));
      case _FilterSection.status:
        return _status != 'all';
      case _FilterSection.visibility:
        return _hide != 'all';
      case _FilterSection.category:
        return _catIds.isNotEmpty;
    }
  }

  bool get _hasAny => _FilterSection.values.any(_isModified);

  void _reset() => setState(() {
    _type = List.of(_allTypes);
    _businessType = List.of(_defaultBusinessType);
    _status = 'all';
    _hide = 'all';
    _approval = 'all';
    _catIds = [];
  });

  void _apply() {
    widget.onApply(_type, _businessType, _status, _hide, _approval, _catIds);
    Navigator.of(context).pop();
  }

  void _toggleType(String t) {
    setState(() {
      if (_type.contains(t)) {
        if (_type.length > 1) _type.remove(t);
      } else {
        _type.add(t);
      }
    });
  }

  void _toggleBusinessType(String t) {
    setState(() {
      if (_businessType.contains(t)) {
        // keep at least one selected
        if (_businessType.length > 1) _businessType.remove(t);
      } else {
        _businessType.add(t);
      }
    });
  }

  void _toggleCategory(String id) {
    setState(() {
      if (_catIds.contains(id)) {
        _catIds.remove(id);
      } else {
        _catIds.add(id);
      }
    });
  }

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // ── Left rail ─────────────────────────────────────────────────────────
  Widget _railItem(_FilterSection s) {
    final selected = _section == s;
    final modified = _isModified(s);
    return InkWell(
      onTap: () => setState(() => _section = s),
      child: Container(
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? _aPrimary : Colors.transparent,
          border: const Border(bottom: BorderSide(color: _aBorder, width: 0.6)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _sectionLabels[s]!,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : _aInk,
                ),
              ),
            ),
            if (modified)
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: selected ? Colors.white : _aPrimary,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── Right panel ───────────────────────────────────────────────────────
  Widget _optionTile(
    String label,
    bool selected,
    VoidCallback onTap, {
    Color? dot,
    IconData? icon,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEFF5FF) : Colors.white,
          border: const Border(bottom: BorderSide(color: _aBorder, width: 0.6)),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: dot ?? _aSub),
              const SizedBox(width: 8),
            ] else if (dot != null) ...[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: _aInk,
                ),
              ),
            ),
            if (selected)
              Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: _aPrimary,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, size: 14, color: Colors.white),
              ),
          ],
        ),
      ),
    );
  }

  Widget _singleSelect(
    List<String> values,
    String current,
    void Function(String) onPick, {
    Color? Function(String)? dotFor,
    IconData? Function(String)? iconFor,
  }) {
    return ListView(
      children:
          values
              .map(
                (v) => _optionTile(
                  _cap(v),
                  current == v,
                  () => setState(() => onPick(v)),
                  dot: dotFor?.call(v),
                  icon: iconFor?.call(v),
                ),
              )
              .toList(),
    );
  }

  Widget _rightPanel() {
    switch (_section) {
      case _FilterSection.approval:
        return _singleSelect(
          const ['all', 'pending', 'approved', 'rejected'],
          _approval,
          (v) => _approval = v,
          dotFor:
              (v) =>
                  v == 'pending'
                      ? _aWarning
                      : v == 'approved'
                      ? _aSuccess
                      : v == 'rejected'
                      ? _aDanger
                      : null,
          iconFor: (v) => v == 'rejected' ? Icons.flag_rounded : null,
        );
      case _FilterSection.type:
        return ListView(
          children:
              _allTypes
                  .map(
                    (t) =>
                        _optionTile(t, _type.contains(t), () => _toggleType(t)),
                  )
                  .toList(),
        );
      case _FilterSection.businessType:
        return ListView(
          children:
              _allBusinessTypes
                  .map(
                    (t) => _optionTile(
                      _cap(t),
                      _businessType.contains(t),
                      () => _toggleBusinessType(t),
                    ),
                  )
                  .toList(),
        );
      case _FilterSection.status:
        return _singleSelect(
          const ['all', 'active', 'inactive'],
          _status,
          (v) => _status = v,
        );
      case _FilterSection.visibility:
        return _singleSelect(
          const ['all', 'hidden', 'visible'],
          _hide,
          (v) => _hide = v,
        );
      case _FilterSection.category:
        return ListView(
          children: [
            _optionTile(
              'All',
              _catIds.isEmpty,
              () => setState(() => _catIds = []),
            ),
            ...widget.categories.map(
              (c) => _optionTile(
                c.name,
                _catIds.contains(c.id),
                () => _toggleCategory(c.id),
              ),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheetH = MediaQuery.of(context).size.height * 0.8;
    return Container(
      height: sheetH,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Handle
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 12),
                decoration: BoxDecoration(
                  color: _aBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_gradA, _gradB],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.tune_rounded,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Filter Products',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: _aInk,
                      ),
                    ),
                  ),
                  if (_hasAny)
                    GestureDetector(
                      onTap: _reset,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          'Reset',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _aDanger,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: _aBorder),
            // Vertical split: rail | options
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 132,
                    color: _railBg,
                    child: ListView(
                      children: _FilterSection.values.map(_railItem).toList(),
                    ),
                  ),
                  const VerticalDivider(width: 1, color: _aBorder),
                  Expanded(child: _rightPanel()),
                ],
              ),
            ),
            const Divider(height: 1, color: _aBorder),
            // Footer
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: GestureDetector(
                      onTap: _apply,
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_gradA, _gradB],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.check, size: 16, color: Colors.white),
                            SizedBox(width: 6),
                            Text(
                              'Apply Filters',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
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
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT ICON PREVIEW DIALOG
// ─────────────────────────────────────────────────────────────────────────────
class ProductIconPreviewDialog extends StatefulWidget {
  final String productId;
  final String productName;

  /// Saved icon file names (`product_image`). null = unknown.
  final List<String>? imageFiles;

  /// Called after an icon upload so the list behind can reload.
  final VoidCallback? onChanged;

  const ProductIconPreviewDialog({
    required this.productId,
    required this.productName,
    this.imageFiles,
    this.onChanged,
  });

  @override
  State<ProductIconPreviewDialog> createState() =>
      _ProductIconPreviewDialogState();
}

class _ProductIconPreviewDialogState extends State<ProductIconPreviewDialog> {
  bool _uploading = false;
  bool _downloading = false;
  String? _feedbackError;
  String? _feedbackSuccess;
  int _iconRefreshKey = 0;
  int _slot = 1; // selected icon slot (1..4)
  List<String>? _files; // saved icon files; kept up to date after uploads

  @override
  void initState() {
    super.initState();
    _files =
        widget.imageFiles == null ? null : List<String>.of(widget.imageFiles!);
  }

  String get _slotId => productIconSlotId(widget.productId, _slot);

  Future<void> _downloadIcon() async {
    setState(() {
      _feedbackError = null;
      _feedbackSuccess = null;
      _downloading = true;
    });
    try {
      Uint8List? bytes;
      String ext = 'png';
      // Known file list -> only that file; otherwise try png then jpg.
      final candidates = <MapEntry<String, String>>[];
      if (_files != null) {
        final known = productImageFileFor(_files!, _slotId);
        if (known == null) throw Exception('No icon saved in this slot');
        candidates.add(
          MapEntry(productIconFileUrl(known), productImageExt(known)),
        );
      } else {
        for (final e in ['png', 'jpg']) {
          candidates.add(MapEntry(productIconUrl(_slotId, extension: e), e));
        }
      }
      for (final cand in candidates) {
        final response = await http.get(Uri.parse(cand.key));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          bytes = response.bodyBytes;
          ext = cand.value;
          break;
        }
      }
      if (bytes == null) throw Exception('Image not found on server');

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$_slotId.$ext');
      await file.writeAsBytes(bytes);
      await Gal.putImage(file.path, album: 'Product Icons');

      setState(() => _feedbackSuccess = 'Saved to gallery!');
    } catch (e) {
      setState(
        () => _feedbackError = e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _pickAndUpload() async {
    setState(() {
      _feedbackError = null;
      _feedbackSuccess = null;
    });

    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;

    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final pngErr = validatePngUpload(fileName: file.name, bytes: bytes);
      if (pngErr != null) {
        if (mounted) setState(() => _feedbackError = pngErr);
        return;
      }
      // Slot 1 -> PID_00023.png, slot 2 -> PID_00023_2.png ...
      await ApiService().uploadProductIcon(
        widget.productId, // plain product id only (no _2 / _3)
        bytes,
        file.name, // original picked file name; backend handles the number
        // slot already has an icon -> send its current name from the list
        productImageName: existingIconName(_files, widget.productId, _slot),
      );

      markProductIconsChanged(); // new URL + clear cached image
      setState(() {
        _files = withUploadedIcon(_files, widget.productId, _slot);
        _feedbackSuccess = 'Icon $_slot updated successfully!';
        _iconRefreshKey++;
      });
      widget.onChanged?.call();
    } catch (e) {
      setState(
        () => _feedbackError = e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Widget _slotThumb(int slot, bool busy) {
    final selected = slot == _slot;
    return GestureDetector(
      onTap:
          busy
              ? null
              : () => setState(() {
                _slot = slot;
                _feedbackError = null;
                _feedbackSuccess = null;
              }),
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder:
                  (context, c) => Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F6FA),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected ? _aPrimary : _aBorder,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: ProductIconSlotImage(
                      productId: widget.productId,
                      slot: slot,
                      size: c.maxWidth,
                      refreshKey: _iconRefreshKey,
                      imageFiles: _files,
                    ),
                  ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Icon $slot',
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? _aPrimary : _aSub,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool busy = _uploading || _downloading;

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.productName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _aInk,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 20, color: _aSub),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 260,
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6FA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _aBorder),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: InteractiveViewer(
                child: ProductIcon(
                  key: ValueKey('$_slotId-$_iconRefreshKey'),
                  productId: _slotId,
                  imageFiles: _files,
                  width: double.infinity,
                  height: double.infinity,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < kMaxProductIcons; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _slotThumb(i + 1, busy)),
                ],
              ],
            ),
          ),
          if (_feedbackError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: _aDanger.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _aDanger.withOpacity(0.35)),
                ),
                child: Text(
                  _feedbackError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _aDanger, fontSize: 11.5),
                ),
              ),
            ),
          if (_feedbackSuccess != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: _aSuccess.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _aSuccess.withOpacity(0.35)),
                ),
                child: Text(
                  _feedbackSuccess!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _aSuccess, fontSize: 11.5),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: ElevatedButton.icon(
                      onPressed: busy ? null : _downloadIcon,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _aPrimary,
                        disabledBackgroundColor: _aPrimary.withOpacity(0.4),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        elevation: 0,
                        padding: EdgeInsets.zero,
                      ),
                      icon:
                          _downloading
                              ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                              : const Icon(Icons.download_rounded, size: 17),
                      label: Text(
                        _downloading ? 'Saving…' : 'Download',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: ElevatedButton.icon(
                      onPressed: busy ? null : _pickAndUpload,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _aPrimary,
                        disabledBackgroundColor: _aPrimary.withOpacity(0.4),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        elevation: 0,
                        padding: EdgeInsets.zero,
                      ),
                      icon:
                          _uploading
                              ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                              : const Icon(Icons.upload_rounded, size: 17),
                      label: Text(
                        _uploading ? 'Uploading…' : 'Update Icon $_slot',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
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
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT ICON
// ─────────────────────────────────────────────────────────────────────────────
class ProductIcon extends StatefulWidget {
  final String productId;
  final double width;
  final double height;
  final BoxFit fit;

  /// Saved icon file names (`product_image`). When given, ONLY a file that
  /// is in this list is requested; no list entry = placeholder, no request.
  /// null = unknown -> old behaviour (try png, then jpg).
  final List<String>? imageFiles;

  const ProductIcon({
    super.key,
    required this.productId,
    this.width = 44,
    this.height = 44,
    this.fit = BoxFit.cover,
    this.imageFiles,
  });

  @override
  State<ProductIcon> createState() => _ProductIconState();
}

class _ProductIconState extends State<ProductIcon> {
  int _stage = 0;
  int _seenVersion = productIconVersion;

  bool get _filesKnown => widget.imageFiles != null;

  String? get _knownFile =>
      _filesKnown
          ? productImageFileFor(widget.imageFiles!, widget.productId)
          : null;

  String get _currentUrl {
    final known = _knownFile;
    if (known != null) return productIconFileUrl(known);
    if (_stage == 0) {
      return productIconUrl(widget.productId, extension: 'png');
    }
    return productIconUrl(widget.productId, extension: 'jpg');
  }

  void _onError() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _stage++);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_seenVersion != productIconVersion) {
      _seenVersion = productIconVersion;
      _stage = 0; // retry after a new upload
    }
    // File list known and this icon is not in it -> nothing to request.
    if (_filesKnown && _knownFile == null) return _placeholder();
    if (!_filesKnown && _stage >= 2) return _placeholder();

    return Image.network(
      _currentUrl,
      key: ValueKey(_currentUrl),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (context, error, stackTrace) {
        if (!_filesKnown) _onError(); // png -> jpg guess only when unknown
        return _placeholder();
      },
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        final base = widget.width.isFinite ? widget.width : 44.0;
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: Center(
            child: SizedBox(
              width: base * 0.35,
              height: base * 0.35,
              child: const CircularProgressIndicator(
                strokeWidth: 1.5,
                color: _aPrimary,
              ),
            ),
          ),
        );
      },
    );
  }

  // Grocery look: light grey tile + grey basket with a little leaf.
  // Drawn with icons only - no default image is loaded.
  Widget _placeholder() => Container(
    width: widget.width,
    height: widget.height,
    decoration: BoxDecoration(
      color: const Color(0xFFF0F2F7),
      // edge-to-edge (card) → square corners; small tiles keep a soft radius
      borderRadius: BorderRadius.circular(widget.width.isFinite ? 6 : 0),
    ),
    clipBehavior: Clip.antiAlias,
    child: LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth.isFinite ? c.maxWidth : 44.0;
        final h = c.maxHeight.isFinite ? c.maxHeight : 44.0;
        final side = w < h ? w : h;
        final iconSize = side * 0.5;
        const grey = Color(0xFFC5CAD6);
        return Center(
          child: SizedBox(
            width: iconSize * 1.2,
            height: iconSize * 1.2,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.shopping_basket_rounded,
                  size: iconSize,
                  color: grey,
                ),
                Align(
                  alignment: Alignment.topRight,
                  child: Icon(
                    Icons.eco_rounded,
                    size: iconSize * 0.4,
                    color: const Color(0xFFD5D9E3),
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

// ─────────────────────────────────────────────────────────────────────────────
// "Submitted by" helpers (staff name + created_at → "23 Nov 2026 - 11:55 PM")
// ─────────────────────────────────────────────────────────────────────────────
String _fmtSubmittedStamp(String raw, {bool shortYear = false}) {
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

class _SubmittedBy {
  final String name, createdAt;
  const _SubmittedBy(this.name, this.createdAt);

  factory _SubmittedBy.fromJson(Map<String, dynamic> j) {
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = j[k]?.toString().trim() ?? '';
        if (v.isNotEmpty && v != 'null') return v;
      }
      return '';
    }

    return _SubmittedBy(
      pick(['added_staff_name', 'staff_name', 'created_by_name']),
      pick(['created_at']),
    );
  }

  /// "Sowmya R\n23 Nov 2026\n11:55 PM"  (name, date, time on 3 lines;
  /// '-' when nothing is known)
  String get label {
    final when = _fmtSubmittedStamp(
      createdAt,
      shortYear: true,
    ); // "23 Nov 26 - 11:55 PM"
    final parts = when.split(' - ');
    final date = parts.first.trim();
    final time = parts.length > 1 ? parts.sublist(1).join(' - ').trim() : '';
    final lines = <String>[
      if (name.isNotEmpty) name,
      if (date.isNotEmpty) date,
      if (time.isNotEmpty) time,
    ];
    return lines.isEmpty ? '-' : lines.join('\n');
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRICE HISTORY SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _PriceHistorySheet extends StatefulWidget {
  final ApiService api;
  final String productId;
  final String productLabel;

  /// true → shown as a tab body (no sheet chrome) with the price graph.
  final bool embedded;

  /// true (with embedded) → lives inside another scroll view: no own
  /// ListView and no extra side padding.
  final bool inline;

  const _PriceHistorySheet({
    required this.api,
    required this.productId,
    required this.productLabel,
    this.embedded = false,
    this.inline = false,
  });

  @override
  State<_PriceHistorySheet> createState() => _PriceHistorySheetState();
}

class _PriceHistorySheetState extends State<_PriceHistorySheet>
    with AutomaticKeepAliveClientMixin<_PriceHistorySheet> {
  @override
  bool get wantKeepAlive => true;

  int _seg = 0; // embedded: 0 purchase · 1 regular · 2 deal
  List<_GraphSeries> _graphSeries = [];
  List<_GraphPoint> _graphPoints = [];
  bool _loading = true;
  String? _error;
  List<PurchaseHistoryEntry> _purchases = [];
  List<SpuPrice> _regular = [];
  List<OfferPrice> _deals = [];
  List<_SubmittedBy> _regularBy = []; // same order as _regular
  List<_SubmittedBy> _dealsBy = []; // same order as _deals

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.callApi(
        requestTag: 'get_product_price_history',
        vcon: {'product_id': widget.productId, 'limit': 10},
      );
      final content = data['content'];
      if (content != null && content['error'] != true) {
        final purchaseRecords =
            (content['purchase_history']?['records'] as List? ?? [])
                .map(
                  (e) =>
                      PurchaseHistoryEntry.fromJson(e as Map<String, dynamic>),
                )
                .toList();
        final spuRecords =
            (content['spu_history']?['records'] as List? ?? [])
                .map((e) => SpuPrice.fromJson(e as Map<String, dynamic>))
                .toList();
        final offerRecords =
            (content['offer_history']?['records'] as List? ?? [])
                .map((e) => OfferPrice.fromJson(e as Map<String, dynamic>))
                .toList();
        _SubmittedBy by(dynamic e) => _SubmittedBy.fromJson(
          e is Map ? Map<String, dynamic>.from(e) : <String, dynamic>{},
        );
        final spuBy =
            (content['spu_history']?['records'] as List? ?? [])
                .map(by)
                .toList();
        final offerBy =
            (content['offer_history']?['records'] as List? ?? [])
                .map(by)
                .toList();
        final graph = content['graph'];
        final gSeries = <_GraphSeries>[];
        final gPoints = <_GraphPoint>[];
        if (graph is Map) {
          for (final e in (graph['series'] as List? ?? const [])) {
            if (e is Map) {
              gSeries.add(
                _GraphSeries(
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
                vals[sr.key] = double.tryParse(e[sr.key]?.toString() ?? '');
              }
              gPoints.add(
                _GraphPoint(date: e['date']?.toString() ?? '', values: vals),
              );
            }
          }
        }
        if (mounted) {
          setState(() {
            _purchases = purchaseRecords;
            _regular = spuRecords;
            _deals = offerRecords;
            _regularBy = spuBy;
            _dealsBy = offerBy;
            _graphSeries = gSeries;
            _graphPoints = gPoints;
          });
        }
      } else {
        throw Exception(content?['message'] ?? 'Failed to load price history');
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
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

  String _fmtTime12(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '-';
    try {
      final parts = s.split(':');
      final h = int.parse(parts[0]);
      final m = parts.length > 1 ? int.parse(parts[1]) : 0;
      return DateFormat('hh:mm a').format(DateTime(2000, 1, 1, h, m));
    } catch (_) {
      return s;
    }
  }

  // Tab body: graph on top, then Purchase / Regular / Deal tables.
  EdgeInsets get _tablePad =>
      widget.inline ? const EdgeInsets.only(top: 14) : const EdgeInsets.all(16);

  Widget _embeddedBody() {
    final hp = widget.inline ? 0.0 : 16.0;
    if (_loading) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: widget.inline ? 30 : 0),
        child: const Center(child: CircularProgressIndicator(color: _aPrimary)),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _aDanger),
          ),
        ),
      );
    }
    const names = ['Purchase', 'Regular', 'Deal'];
    final tables = [_purchaseTable(), _regularTable(), _dealTable()];
    final children = <Widget>[
      if (_graphPoints.isNotEmpty)
        Padding(
          padding: EdgeInsets.symmetric(horizontal: hp),
          child: _PriceGraph(series: _graphSeries, points: _graphPoints),
        ),
      const SizedBox(height: 14),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: hp),
        child: Container(
          height: 38,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFEEF0F6),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: List.generate(3, (i) {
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
                        color: on ? _aInk : _aSub,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
      tables[_seg],
    ];
    if (widget.inline) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(
        0,
        14,
        0,
        24 + MediaQuery.of(context).padding.bottom,
      ),
      children: children,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // keep-alive
    if (widget.embedded) return _embeddedBody();
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _aGrayLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Price History',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: _aInk,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.productLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _aSub,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                          color: _aBg,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: _aSub,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(height: 1, color: _aBorder),
              Expanded(
                child:
                    _loading
                        ? const Center(
                          child: CircularProgressIndicator(color: _aPrimary),
                        )
                        : _error != null
                        ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                color: _aDanger,
                              ),
                            ),
                          ),
                        )
                        : DefaultTabController(
                          length: 3,
                          child: Column(
                            children: [
                              Container(
                                color: Colors.white,
                                child: const TabBar(
                                  labelColor: _aPrimary,
                                  unselectedLabelColor: _aSub,
                                  indicatorColor: _aPrimary,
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
                                    Tab(text: 'Purchase'),
                                    Tab(text: 'Regular'),
                                    Tab(text: 'Deal'),
                                  ],
                                ),
                              ),
                              Container(height: 1, color: _aBorder),
                              Expanded(
                                child: TabBarView(
                                  children: [
                                    _purchaseTable(),
                                    _regularTable(),
                                    _dealTable(),
                                  ],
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
    );
  }

  Widget _emptyState(String label) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        'No $label records found',
        style: const TextStyle(
          fontSize: 13,
          color: _aSub,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );

  Widget _purchaseTable() {
    if (_purchases.isEmpty) return _emptyState('purchase');
    return SingleChildScrollView(
      padding: _tablePad,
      child: _historyTable(
        columns: const ['Pur Date', 'Qty', 'Rate', 'Price'],
        widths: const [82, 48, 62, 70],
        rows:
            _purchases
                .map(
                  (r) => [
                    _fmtDate(r.billDate),
                    r.billQty == r.billQty.roundToDouble()
                        ? r.billQty.toStringAsFixed(0)
                        : r.billQty.toStringAsFixed(2),
                    '₹${r.billRate.toStringAsFixed(2)}',
                    '₹${r.billPrice.toStringAsFixed(2)}',
                  ],
                )
                .toList(),
      ),
    );
  }

  Widget _regularTable() {
    if (_regular.isEmpty) return _emptyState('regular price');
    return SingleChildScrollView(
      padding: _tablePad,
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
          for (var i = 0; i < _regular.length; i++)
            [
              _fmtDate(_regular[i].fromDate),
              _fmtDate(_regular[i].toDate),
              '₹${_regular[i].nativerPrice.toStringAsFixed(2)}',
              '₹${_regular[i].marketPrice.toStringAsFixed(2)}',
              i < _regularBy.length ? _regularBy[i].label : '-',
            ],
        ],
      ),
    );
  }

  Widget _dealTable() {
    if (_deals.isEmpty) return _emptyState('deal');
    return SingleChildScrollView(
      padding: _tablePad,
      child: _historyTable(
        columns: const ['Start', 'End', 'Offer', 'MRP', 'Submitted By'],
        widths: const [84, 84, 76, 74, 110],
        rows: [
          for (var i = 0; i < _deals.length; i++)
            [
              '${_fmtDate(_deals[i].fromDate)}\n${_fmtTime12(_deals[i].fromTime)}',
              '${_fmtDate(_deals[i].toDate)}\n${_fmtTime12(_deals[i].toTime)}',
              '₹${_deals[i].offerPrice.toStringAsFixed(2)}',
              '₹${_deals[i].mrpPrice.toStringAsFixed(2)}',
              i < _dealsBy.length ? _dealsBy[i].label : '-',
            ],
        ],
      ),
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
          border: Border.all(color: _aBorder, width: borderWidth),
        ),
        child: Column(
          children: [
            Container(
              color: _aBg,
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
                          color: _aSub,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            for (int r = 0; r < rows.length; r++) ...[
              Container(height: 1, color: _aBorder),
              Row(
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
                          color: _aInk,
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
// PRICE GRAPH  (get_product_price_history → graph.series / graph.points)
// ─────────────────────────────────────────────────────────────────────────────
class _GraphSeries {
  final String key, label;
  const _GraphSeries({required this.key, required this.label});

  Color get color {
    switch (key) {
      case 'purchase_price':
        return _aWarning;
      case 'nativer_price':
        return _aPrimary;
      case 'market_price':
        return const Color(0xFF8B5CF6);
      case 'offer_price':
        return _aSuccess;
      default:
        return _aGray;
    }
  }
}

class _GraphPoint {
  final String date; // yyyy-MM-dd
  final Map<String, double?> values;
  const _GraphPoint({required this.date, required this.values});

  String get shortDate {
    final d = DateTime.tryParse(date);
    return d == null ? date : DateFormat('dd MMM').format(d);
  }

  String get longDate {
    final d = DateTime.tryParse(date);
    return d == null ? date : DateFormat('dd MMM yyyy').format(d);
  }
}

class _PriceGraph extends StatefulWidget {
  final List<_GraphSeries> series;
  final List<_GraphPoint> points;
  const _PriceGraph({required this.series, required this.points});

  @override
  State<_PriceGraph> createState() => _PriceGraphState();
}

class _PriceGraphState extends State<_PriceGraph> {
  static const double _h = 210;
  int? _sel; // tapped point (defaults to the latest)

  String _money(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  void _pick(double dx, double width) {
    final n = widget.points.length;
    if (n == 0) return;
    final plot = width - _GraphPainter.left - _GraphPainter.right;
    if (n == 1 || plot <= 0) {
      setState(() => _sel = 0);
      return;
    }
    final i = ((dx - _GraphPainter.left) / plot * (n - 1)).round();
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
        border: Border.all(color: _aBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.show_chart_rounded, size: 16, color: _aPrimary),
              SizedBox(width: 6),
              Text(
                'Price trend',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _aInk,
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
                    painter: _GraphPainter(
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
              color: _aBg,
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
                    color: _aInk,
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
                                color: _aSub,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '₹ ${_money(point.values[sr.key]!)}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _aInk,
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
                      style: const TextStyle(fontSize: 10.5, color: _aSub),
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

class _GraphPainter extends CustomPainter {
  static const double left = 40, right = 12, top = 8, bottom = 22;

  final List<_GraphSeries> series;
  final List<_GraphPoint> points;
  final int selected;
  _GraphPainter({
    required this.series,
    required this.points,
    required this.selected,
  });

  void _text(
    Canvas canvas,
    String t,
    Offset at, {
    TextAlign align = TextAlign.left,
    Color color = _aSub,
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
          ..color = _aBorder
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
        ..color = _aPrimary.withOpacity(0.25)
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
  bool shouldRepaint(covariant _GraphPainter old) =>
      old.selected != selected || old.points != points || old.series != series;
}
