// lib/screens/add_product_models.dart

import 'package:intl/intl.dart';
import 'product_icon_slots.dart';

class QSProduct {
  final String id;
  final String name;
  final String displayName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unit;
  final String? description;
  final String? tamilName;
  final String? aliasName;
  final String? shelfLife;
  final int itemsCount;
  final DateTime? createdAt;

  QSProduct({
    required this.id,
    required this.name,
    required this.displayName,
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unit,
    this.description,
    this.tamilName,
    this.aliasName,
    this.shelfLife,
    this.itemsCount = 0,
    this.createdAt,
  });

  factory QSProduct.fromJson(Map<String, dynamic> j) {
    return QSProduct(
      id: j['product_id']?.toString() ?? '',
      name: j['product_name']?.toString() ?? '',
      displayName: j['display_name']?.toString() ?? '',
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unit: j['unit']?.toString() ?? '',
      description: j['description']?.toString(),
      tamilName: j['tamil_name']?.toString(),
      aliasName: j['alias_name']?.toString(),
      shelfLife: j['shelf_life']?.toString(),
      itemsCount: int.tryParse(j['items_count']?.toString() ?? '') ?? 0,
      createdAt: _parseCreatedAt(j['created_at']?.toString()),
    );
  }

  String get shelfLifeLabel {
    final s = shelfLife?.trim();
    if (s == null || s.isEmpty || s.toLowerCase() == 'null') return '-';
    return '$s days';
  }

  static DateTime? _parseCreatedAt(String? raw) {
    if (raw == null) return null;
    final s = raw.replaceAll('\n', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty) return null;

    final iso = DateTime.tryParse(s);
    if (iso != null) return iso;

    const formats = [
      'dd/MM/yyyy hh:mm:ss a',
      'dd/MM/yyyy HH:mm:ss',
      'dd/MM/yyyy',
    ];
    for (final f in formats) {
      try {
        return DateFormat(f).parse(s);
      } catch (_) {}
    }
    return null;
  }
}

/// staff_name from the API → trimmed text ('' when null / empty / "null").
String _cleanStaff(dynamic v) {
  final t = v?.toString().trim() ?? '';
  return t == 'null' ? '' : t;
}

/// First non-empty value among [keys] ('' when none / "null").
String _pickField(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k]?.toString().trim() ?? '';
    if (v.isNotEmpty && v != 'null') return v;
  }
  return '';
}

class SpuPrice {
  final String spuId;
  final String type; // Regular | Live | Nativer ('' = not sent)
  final double marketPrice;
  final double pmnPrice;
  final double nativerPrice;
  final String fromDate;
  final String toDate;
  final String source;
  final bool isAppListing;
  final bool isInternalListing;

  /// approved | pending | rejected  ('' = older API without approval info)
  final String status;

  /// API flag: the price window covers today
  final bool isCurrent;
  final String? rejectionReason;

  /// Staff who submitted this price (API: staff_name)
  final String staffName;

  /// When the staff submitted this price (API: created_at)
  final String createdAt;

  /// Who approved / rejected it and when (API: approved_by_name / approved_at)
  final String approvedByName;
  final String approvedAt;
  const SpuPrice({
    this.spuId = '',
    this.type = '',
    required this.marketPrice,
    this.pmnPrice = 0,
    required this.nativerPrice,
    this.fromDate = '',
    this.toDate = '',
    this.source = '',
    this.isAppListing = false,
    this.isInternalListing = false,
    this.status = '',
    this.isCurrent = true,
    this.rejectionReason,
    this.staffName = '',
    this.createdAt = '',
    this.approvedByName = '',
    this.approvedAt = '',
  });

  bool get isRejected => status == 'rejected';
  bool get isPending => status == 'pending';

  /// Running today and approved.
  bool get isLive => isCurrent && (status.isEmpty || status == 'approved');

  /// The only prices shown on the product card.
  bool get showsInApp => isAppListing && isLive;

  String get statusLabel =>
      status.isEmpty
          ? 'Approved'
          : status[0].toUpperCase() + status.substring(1);

  SpuPrice withAppListing(bool value) => SpuPrice(
    spuId: spuId,
    type: type,
    marketPrice: marketPrice,
    pmnPrice: pmnPrice,
    nativerPrice: nativerPrice,
    fromDate: fromDate,
    toDate: toDate,
    source: source,
    isInternalListing: isInternalListing,
    status: status,
    isCurrent: isCurrent,
    rejectionReason: rejectionReason,
    staffName: staffName,
    createdAt: createdAt,
    approvedByName: approvedByName,
    approvedAt: approvedAt,
    isAppListing: value,
  );

  factory SpuPrice.fromJson(
    Map<String, dynamic> j, {
    bool defaultApp = false,
    bool defaultInternal = false,
  }) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    final rej = j['rejection_reason']?.toString().trim();
    return SpuPrice(
      spuId: j['spu_id']?.toString() ?? '',
      type: j['type']?.toString() ?? '',
      staffName: _cleanStaff(j['staff_name']),
      createdAt: _pickField(j, ['created_at']),
      approvedByName: _pickField(j, ['approved_by_name', 'reviewed_by_name']),
      approvedAt: _pickField(j, ['approved_at', 'reviewed_at']),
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
      status: (j['status']?.toString() ?? '').trim().toLowerCase(),
      isCurrent: j.containsKey('is_current') ? b(j['is_current']) : true,
      rejectionReason:
          (rej == null || rej.isEmpty || rej == 'null') ? null : rej,
    );
  }
}

class OfferPrice {
  final String offerId;
  final double mrpPrice;
  final double offerPrice;
  final double discountPrice;
  final double discountPercentage;
  final String fromDate;
  final String toDate;
  final String fromTime;
  final String toTime;
  final bool isAppListing;
  final bool isInternalListing;
  final String status;
  final bool isCurrent;
  final String? rejectionReason;

  /// Staff who submitted this price (API: staff_name)
  final String staffName;

  /// When the staff submitted this price (API: created_at)
  final String createdAt;

  /// Who approved / rejected it and when (API: approved_by_name / approved_at)
  final String approvedByName;
  final String approvedAt;
  const OfferPrice({
    this.offerId = '',
    required this.mrpPrice,
    required this.offerPrice,
    this.discountPrice = 0,
    required this.discountPercentage,
    this.fromDate = '',
    this.toDate = '',
    this.fromTime = '00:00:00',
    this.toTime = '23:59:59',
    this.isAppListing = false,
    this.isInternalListing = false,
    this.status = '',
    this.isCurrent = true,
    this.rejectionReason,
    this.staffName = '',
    this.createdAt = '',
    this.approvedByName = '',
    this.approvedAt = '',
  });

  bool get isRejected => status == 'rejected';
  bool get isPending => status == 'pending';
  bool get isLive => isCurrent && (status.isEmpty || status == 'approved');
  bool get showsInApp => isAppListing && isLive;
  String get statusLabel =>
      status.isEmpty
          ? 'Approved'
          : status[0].toUpperCase() + status.substring(1);

  OfferPrice withAppListing(bool value) => OfferPrice(
    offerId: offerId,
    mrpPrice: mrpPrice,
    offerPrice: offerPrice,
    discountPrice: discountPrice,
    discountPercentage: discountPercentage,
    fromDate: fromDate,
    toDate: toDate,
    fromTime: fromTime,
    toTime: toTime,
    isAppListing: value,
    isInternalListing: isInternalListing,
    status: status,
    isCurrent: isCurrent,
    rejectionReason: rejectionReason,
    staffName: staffName,
    createdAt: createdAt,
    approvedByName: approvedByName,
    approvedAt: approvedAt,
  );

  factory OfferPrice.fromJson(
    Map<String, dynamic> j, {
    bool defaultApp = false,
    bool defaultInternal = false,
  }) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    final rej = j['rejection_reason']?.toString().trim();
    return OfferPrice(
      offerId: j['offer_id']?.toString() ?? '',
      staffName: _cleanStaff(j['staff_name']),
      createdAt: _pickField(j, ['created_at']),
      approvedByName: _pickField(j, ['approved_by_name', 'reviewed_by_name']),
      approvedAt: _pickField(j, ['approved_at', 'reviewed_at']),
      mrpPrice: d(j['mrp_price']),
      offerPrice: d(j['offer_price']),
      discountPrice: d(j['discount_price']),
      discountPercentage: d(j['discount_percentage']),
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
      status: (j['status']?.toString() ?? '').trim().toLowerCase(),
      isCurrent: j.containsKey('is_current') ? b(j['is_current']) : true,
      rejectionReason:
          (rej == null || rej.isEmpty || rej == 'null') ? null : rej,
    );
  }
}

class ExistingProduct {
  final String id;
  final String name;
  final String displayName;
  final String? tamilName;
  final String? aliasName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unit;
  final double qty;
  final double qsQty;
  final String qsUnit;
  final String qsProductId;
  final String qsProductName;
  final String areaId;
  final String area;
  final String type;
  final String businessType; // 'hyviun' | 'velon' | ''
  final bool isActive;
  final bool isHidden;

  /// 0 = none, 1 = stock dependent listing, 2 = stock independent listing
  final int preorder;
  final double? minPrice;
  final double? maxPrice;
  final bool isInternalListing;
  final bool isAppListing;
  final String description;

  /// Saved audio file URL (empty when none)
  final String audioUrl;

  /// All saved audio files (API key `product_audio`; a product can have many)
  final List<String> audioUrls;

  /// Saved video URLs (can be many)
  final List<String> videoUrls;

  /// Saved icon file names (API key `product_image`), e.g.
  /// ["PID_01245.png", "PID_01245_2.png"]. null = API did not send the key.
  final List<String>? imageFiles;

  /// Representative price (legacy `spu_price`, else first live, else first
  /// non-rejected one from `spu_prices`).
  final SpuPrice? spuPrice;
  final OfferPrice? offerPrice;

  /// Every price of the product (listing API: `spu_prices` / `offer_prices`),
  /// each with its own app / internal listing flags.
  final List<SpuPrice> spuPrices;
  final List<OfferPrice> offerPrices;
  final double? latestUnitPrice;
  final double? latestPurchasePrice;
  final double? recommendedSalesPrice; // null when no bill / incomplete combo
  final double? marginPercent;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  ExistingProduct({
    required this.id,
    required this.name,
    required this.displayName,
    this.tamilName,
    this.aliasName,
    this.categoryId = '',
    this.categoryName = '',
    this.unitId = '',
    required this.unit,
    required this.qty,
    this.qsQty = 0,
    this.qsUnit = '',
    this.qsProductId = '',
    this.qsProductName = '',
    this.areaId = '',
    this.area = '',
    required this.type,
    this.businessType = '',
    required this.isActive,
    this.isHidden = false,
    this.preorder = 0,
    this.minPrice,
    this.maxPrice,
    this.isInternalListing = false,
    this.isAppListing = false,
    required this.description,
    this.audioUrl = '',
    this.audioUrls = const [],
    this.videoUrls = const [],
    this.imageFiles,
    this.spuPrice,
    this.offerPrice,
    this.spuPrices = const [],
    this.offerPrices = const [],
    this.latestUnitPrice,
    this.latestPurchasePrice,
    this.recommendedSalesPrice,
    this.marginPercent,
    this.createdAt,
    this.updatedAt,
  });

  String get qtyLabel {
    final qtyStr =
        qty == qty.roundToDouble() ? qty.toStringAsFixed(0) : qty.toString();
    final u = unit.trim().toLowerCase();
    String abbrev;
    if (u.startsWith('kg'))
      abbrev = 'kg';
    else if (u.startsWith('gram'))
      abbrev = 'g';
    else if (u.startsWith('litre') || u.startsWith('liter'))
      abbrev = 'l';
    else if (u.startsWith('ml'))
      abbrev = 'ml';
    else if (u.startsWith('piece') || u.startsWith('pcs'))
      abbrev = 'pcs';
    else
      abbrev = unit;
    return '$qtyStr$abbrev';
  }

  factory ExistingProduct.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    double? dn(dynamic v) => v == null ? null : double.tryParse(v.toString());
    final spuJson = j['spu_price'];
    final offerJson = j['offer_price'];
    final legacyApp = b(j['is_app_listing']);
    final legacyInternal = b(j['is_internal_listing']);

    final spuList =
        (j['spu_prices'] is List ? j['spu_prices'] as List : const [])
            .whereType<Map>()
            .map(
              (e) => SpuPrice.fromJson(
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
              (e) => OfferPrice.fromJson(
                Map<String, dynamic>.from(e),
                defaultApp: legacyApp,
                defaultInternal: legacyInternal,
              ),
            )
            .toList();
    SpuPrice? pickSpu() {
      if (spuJson is Map) {
        return SpuPrice.fromJson(
          Map<String, dynamic>.from(spuJson),
          defaultApp: legacyApp,
          defaultInternal: legacyInternal,
        );
      }
      for (final p in spuList) {
        if (p.isLive) return p;
      }
      for (final p in spuList) {
        if (!p.isRejected) return p;
      }
      return null;
    }

    OfferPrice? pickOffer() {
      if (offerJson is Map) {
        return OfferPrice.fromJson(
          Map<String, dynamic>.from(offerJson),
          defaultApp: legacyApp,
          defaultInternal: legacyInternal,
        );
      }
      for (final p in offerList) {
        if (p.isLive) return p;
      }
      for (final p in offerList) {
        if (!p.isRejected) return p;
      }
      return null;
    }

    // The listing API has no product-level flags any more - they live on each
    // price. Derive them so older single-price screens keep working.
    final anyApp =
        spuList.any((p) => !p.isRejected && p.isAppListing) ||
        offerList.any((p) => !p.isRejected && p.isAppListing);
    final anyInternal =
        spuList.any((p) => !p.isRejected && p.isInternalListing) ||
        offerList.any((p) => !p.isRejected && p.isInternalListing);
    final purchaseJson = j['latest_purchase_price'];
    final priceRangeJson = j['price_range'];
    final rawBusiness =
        (j['business_type']?.toString() ?? '').trim().toLowerCase();
    return ExistingProduct(
      id: j['product_id']?.toString() ?? '',
      name: j['product_name']?.toString() ?? '',
      displayName: j['display_name']?.toString() ?? '',
      tamilName: j['tamil_name']?.toString(),
      aliasName: j['alias_name']?.toString(),
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unit: j['unit']?.toString() ?? '',
      qty: d(j['product_qty']),
      qsQty: d(j['qs_qty']),
      qsUnit: j['qs_unit']?.toString() ?? '',
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      areaId: j['area_id']?.toString() ?? '',
      area: j['area']?.toString() ?? '',
      type: j['type']?.toString() ?? '',
      businessType: rawBusiness == 'null' ? '' : rawBusiness,
      isActive: b(j['active']),
      isHidden: b(j['hide']),
      preorder:
          int.tryParse(j['preorder']?.toString() ?? '') ??
          (b(j['preorder']) ? 1 : 0),
      minPrice: dn(priceRangeJson is Map ? priceRangeJson['min_price'] : null),
      maxPrice: dn(priceRangeJson is Map ? priceRangeJson['max_price'] : null),
      isInternalListing:
          j.containsKey('is_internal_listing') ? legacyInternal : anyInternal,
      isAppListing: j.containsKey('is_app_listing') ? legacyApp : anyApp,
      description: j['description']?.toString() ?? '',
      audioUrl: _parseAudioUrl(j),
      audioUrls: _parseAudioUrls(j),
      videoUrls: _parseVideoUrls(j),
      imageFiles: parseProductImageFiles(j['product_image']),
      spuPrice: pickSpu(),
      offerPrice: pickOffer(),
      spuPrices: spuList,
      offerPrices: offerList,
      latestUnitPrice:
          purchaseJson is Map<String, dynamic>
              ? d(purchaseJson['unit_price'])
              : null,
      latestPurchasePrice:
          purchaseJson is Map<String, dynamic>
              ? d(purchaseJson['purchase_price'])
              : null,
      recommendedSalesPrice:
          purchaseJson is Map<String, dynamic>
              ? dn(purchaseJson['recommended_sales_price'])
              : null,
      marginPercent:
          purchaseJson is Map<String, dynamic>
              ? dn(purchaseJson['margin_percent'])
              : null,
      createdAt: QSProduct._parseCreatedAt(j['created_at']?.toString()),
      updatedAt: QSProduct._parseCreatedAt(j['updated_at']?.toString()),
    );
  }

  // ── Audio / Video helpers ────────────────────────────────────────────────
  // NOTE: JSON keys are 'audio_url' and 'video_urls' — change here if your
  // product list/detail API uses different names.
  static String _parseAudioUrl(Map<String, dynamic> j) {
    final list = _parseAudioUrls(j);
    if (list.isNotEmpty) return list.last;
    final v = (j['audio_url'] ?? j['audio'])?.toString().trim() ?? '';
    return v.toLowerCase() == 'null' ? '' : v;
  }

  /// `product_audio` is a list of URLs (strings or {url: ...} maps).
  static List<String> _parseAudioUrls(Map<String, dynamic> j) {
    final raw = j['product_audio'] ?? j['audio_urls'];
    if (raw is List) {
      return raw
          .map((e) {
            if (e is Map) {
              return (e['url'] ?? e['file_url'] ?? e['path'] ?? '').toString();
            }
            return e?.toString() ?? '';
          })
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    final single = (j['audio_url'] ?? j['audio'])?.toString().trim() ?? '';
    return single.isEmpty || single.toLowerCase() == 'null'
        ? const []
        : [single];
  }

  static List<String> _parseVideoUrls(Map<String, dynamic> j) {
    final raw = j['video_urls'] ?? j['videos'] ?? j['product_video'];
    if (raw == null) return const [];
    if (raw is List) {
      return raw
          .map((e) => (e is Map ? e['url'] : e)?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    }
    final str = raw.toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'null') return const [];
    // Comma / newline separated fallback
    return str
        .split(RegExp(r'[,\n]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  String get preorderLabel {
    switch (preorder) {
      case 1:
        return 'Stock dependent listing';
      case 2:
        return 'Stock independent listing';
      default:
        return 'None';
    }
  }

  // ── Prices ───────────────────────────────────────────────────────────────
  /// All regular prices (falls back to the single legacy price).
  List<SpuPrice> get allSpuPrices =>
      spuPrices.isNotEmpty ? spuPrices : (spuPrice != null ? [spuPrice!] : []);

  List<OfferPrice> get allOfferPrices =>
      offerPrices.isNotEmpty
          ? offerPrices
          : (offerPrice != null ? [offerPrice!] : []);

  /// Deal price that is live today AND listed in the app (card price).
  OfferPrice? get appOfferPrice {
    for (final p in allOfferPrices) {
      if (p.showsInApp) return p;
    }
    return null;
  }

  /// Regular price that is live today AND listed in the app (card price).
  SpuPrice? get appSpuPrice {
    for (final p in allSpuPrices) {
      if (p.showsInApp) return p;
    }
    return null;
  }

  // Card price = deal first, then regular - only when App Listing is on.
  double? get displayPrice {
    if (appOfferPrice != null) return appOfferPrice!.offerPrice;
    if (appSpuPrice != null) return appSpuPrice!.nativerPrice;
    return null;
  }

  double? get strikePrice {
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
// lib/screens/add_product_models.dart

// Add this class after OfferPrice class:

class PurchaseHistoryEntry {
  final String billId;
  final String billDate;
  final double billQty;
  final double billRate;
  final double billPrice;

  const PurchaseHistoryEntry({
    required this.billId,
    required this.billDate,
    required this.billQty,
    required this.billRate,
    required this.billPrice,
  });

  factory PurchaseHistoryEntry.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    return PurchaseHistoryEntry(
      billId: j['bill_id']?.toString() ?? '',
      billDate: j['bill_date']?.toString() ?? '',
      billQty: d(j['bill_qty']),
      billRate: d(j['bill_rate']),
      billPrice: d(j['bill_price']),
    );
  }
}

// Cat, Unit, Area are now imported from AllProductScreen.dart
// To use them, import AllProductScreen.dart where needed
