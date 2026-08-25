// lib/screens/add_product_models.dart

import 'package:intl/intl.dart';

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

class SpuPrice {
  final String spuId;
  final double marketPrice;
  final double pmnPrice;
  final double nativerPrice;
  final String fromDate;
  final String toDate;
  const SpuPrice({
    this.spuId = '',
    required this.marketPrice,
    this.pmnPrice = 0,
    required this.nativerPrice,
    this.fromDate = '',
    this.toDate = '',
  });

  factory SpuPrice.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    return SpuPrice(
      spuId: j['spu_id']?.toString() ?? '',
      marketPrice: d(j['market_price']),
      pmnPrice: d(j['pmn_price']),
      nativerPrice: d(j['nativer_price']),
      fromDate: j['spu_from_date']?.toString() ?? '',
      toDate: j['spu_to_date']?.toString() ?? '',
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
  });

  factory OfferPrice.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    return OfferPrice(
      offerId: j['offer_id']?.toString() ?? '',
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
  final bool isActive;
  final bool isHidden;
  final bool preorder;
  final String description;
  final SpuPrice? spuPrice;
  final OfferPrice? offerPrice;
  final double? latestUnitPrice;
  final double? latestPurchasePrice;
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
    required this.isActive,
    this.isHidden = false,
    this.preorder = false,
    required this.description,
    this.spuPrice,
    this.offerPrice,
    this.latestUnitPrice,
    this.latestPurchasePrice,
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
    final spuJson = j['spu_price'];
    final offerJson = j['offer_price'];
    final purchaseJson = j['latest_purchase_price'];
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
      isActive: b(j['active']),
      isHidden: b(j['hide']),
      preorder: b(j['preorder']),
      description: j['description']?.toString() ?? '',
      spuPrice:
          spuJson is Map<String, dynamic> ? SpuPrice.fromJson(spuJson) : null,
      offerPrice:
          offerJson is Map<String, dynamic>
              ? OfferPrice.fromJson(offerJson)
              : null,
      latestUnitPrice:
          purchaseJson is Map<String, dynamic>
              ? d(purchaseJson['unit_price'])
              : null,
      latestPurchasePrice:
          purchaseJson is Map<String, dynamic>
              ? d(purchaseJson['purchase_price'])
              : null,
      createdAt: QSProduct._parseCreatedAt(j['created_at']?.toString()),
      updatedAt: QSProduct._parseCreatedAt(j['updated_at']?.toString()),
    );
  }

  double? get displayPrice {
    if (offerPrice != null) return offerPrice!.offerPrice;
    if (spuPrice != null) return spuPrice!.nativerPrice;
    return null;
  }

  double? get strikePrice {
    if (offerPrice != null) return offerPrice!.mrpPrice;
    if (spuPrice != null) return spuPrice!.marketPrice;
    return null;
  }

  String? get priceBadgeLabel {
    if (offerPrice != null) return 'Deal';
    if (spuPrice != null) return 'Regular';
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
