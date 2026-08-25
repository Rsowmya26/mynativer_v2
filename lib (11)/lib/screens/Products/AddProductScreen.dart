//
// ─────────────────────────────────────────────────────────────────────────────
// ADD PRODUCT SCREEN (Two-step flow)
//   Step 1: Select a QS Product from the list
//   Step 2: View existing products under that QS product, then add new
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:typed_data';
import 'dart:ui' show instantiateImageCodec;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import 'AllProductScreen.dart'; // also gives us the ProductIcon widget

// ─── Design tokens ──────────────────────────────────────────────────────────────
const Color _aBg = Color(0xFFF5F6FA);
const Color _aWhite = Color(0xFFFFFFFF);
const Color _aCard = Color(0xFFFFFFFF);
const Color _aBorder = Color(0xFFE8ECF2);
const Color _aInk = Color(0xFF0F1724);
const Color _aSub = Color(0xFF7A849A);
const Color _aPrimary = Color(
  0xFF2563EB,
); // Blue-600 — matches UserListScreen theme
const Color _aPrimaryDark = Color(0xFF1D4ED8); // Blue-700
const Color _aSuccess = Color(0xFF10B981);
const Color _aDanger = Color(0xFFEF4444);
const Color _aWarning = Color(0xFFF59E0B);
const Color _aInfo = Color(0xFF3B82F6);
const Color _aGray = Color(0xFF6B7280);
const Color _aGrayLight = Color(0xFFE5E7EB);
const double _aRadius = 12.0;

// Shared short-date formatter — every date shown anywhere in this screen
// (Product Info, Price Details, Price History) renders as "04 Jul 2026"
// so the format is consistent no matter which API field it came from.
// Accepts plain dates ("2026-07-04") as well as date-times, and falls
// back to the raw string if it can't be parsed rather than throwing.
String _fmtDate(String? raw) {
  final s = raw?.trim() ?? '';
  if (s.isEmpty) return '-';
  final parsed = DateTime.tryParse(s);
  if (parsed == null) return s;
  return DateFormat('dd MMM yyyy').format(parsed);
}

// Formats a 24-hour "HH:mm" / "HH:mm:ss" time string (as returned by the
// offer/deal price-history API) into 12-hour clock with AM/PM, e.g.
// "09:30 AM". Falls back to the raw string if it can't be parsed.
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

class _CatVisual {
  final IconData icon;
  final Color color;
  const _CatVisual(this.icon, this.color);
}

// Simple flat category icon: a solid-color circle with a white icon.
// No network fetch — purely local, so it always renders instantly.
class _CategoryIconAvatar extends StatelessWidget {
  final String categoryId;
  final double size;
  final double iconSize;
  const _CategoryIconAvatar({
    required this.categoryId,
    required this.size,
    required this.iconSize,
  });

  @override
  Widget build(BuildContext context) {
    final visual = _AddProductScreenState._categoryVisuals[categoryId];

    // No mapped category → fall back to the default.png asset instead of a
    // generic icon.
    if (visual == null) {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: _aPrimary,
        ),
        clipBehavior: Clip.antiAlias,
        padding: EdgeInsets.all(size * 0.16),
        child: Image.asset('assets/default.png', fit: BoxFit.contain),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: visual.color),
      child: Icon(visual.icon, size: iconSize, color: Colors.white),
    );
  }
}

// Pastel variant: light tinted circle background with a colored icon
// (matches the reference list-card design — solid-color badges from
// _CategoryIconAvatar read as too heavy in a compact list row).
class _CategoryIconAvatarPastel extends StatelessWidget {
  final String categoryId;
  final double size;
  final double iconSize;
  const _CategoryIconAvatarPastel({
    required this.categoryId,
    required this.size,
    required this.iconSize,
  });

  @override
  Widget build(BuildContext context) {
    final visual = _AddProductScreenState._categoryVisuals[categoryId];

    // No mapped category → fall back to the default.png asset instead of a
    // generic icon.
    if (visual == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _aPrimary.withOpacity(0.08),
        ),
        clipBehavior: Clip.antiAlias,
        padding: EdgeInsets.all(size * 0.16),
        child: Image.asset('assets/default.png', fit: BoxFit.contain),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: visual.color.withOpacity(0.12),
      ),
      child: Icon(visual.icon, size: iconSize, color: visual.color),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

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

  // "45" -> "45 days" · null / "" / "null" -> "-"
  String get shelfLifeLabel {
    final s = shelfLife?.trim();
    if (s == null || s.isEmpty || s.toLowerCase() == 'null') {
      return '-';
    }
    return '$s days';
  }

  // The API has returned created_at in a few different shapes over time
  // (e.g. "19/03/2025 09:16:48", "21/03/2026 04:22:29 PM",
  // "2026-04-06 12:55:53"). Try the common ones and fall back to null
  // rather than throwing, so a bad/empty date never breaks the list.
  static DateTime? _parseCreatedAt(String? raw) {
    if (raw == null) return null;
    final s = raw.replaceAll('\n', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty) return null;

    // ISO-ish: "2026-04-06 12:55:53" / "2026-04-06T12:55:53"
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
      } catch (_) {
        // try next format
      }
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

// One row of purchase history from get_product_price_history — used for
// the "Purchase" table in the price-history sheet.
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

  // Compact badge label, e.g. "1kg", "250g" — mirrors the qty/unit
  // pairing shown on the mockup card (no space, abbreviated unit).
  String get qtyLabel {
    final qtyStr =
        qty == qty.roundToDouble() ? qty.toStringAsFixed(0) : qty.toString();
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

  // Price priority: offer price wins whenever it exists (even alongside a
  // spu price) — nativer/spu price is only used when there's no offer.
  double? get displayPrice {
    if (offerPrice != null) return offerPrice!.offerPrice;
    if (spuPrice != null) return spuPrice!.nativerPrice;
    return null;
  }

  // The strike-through reference price paired with displayPrice above.
  double? get strikePrice {
    if (offerPrice != null) return offerPrice!.mrpPrice;
    if (spuPrice != null) return spuPrice!.marketPrice;
    return null;
  }

  // 'Deal' badge for offer pricing, 'Regular' for plain spu pricing, null
  // when there's no price to show at all.
  String? get priceBadgeLabel {
    if (offerPrice != null) return 'Deal';
    if (spuPrice != null) return 'Regular';
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class AddProductScreen extends StatefulWidget {
  final List<Cat> categories;
  final List<Unit> units;
  final List<Area> areas;
  final VoidCallback onProductAdded;

  const AddProductScreen({
    super.key,
    required this.categories,
    required this.units,
    required this.areas,
    required this.onProductAdded,
  });

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();

  // ── Step 1: QS Product List ────────────────────────────────────────────
  List<QSProduct> _qsProducts = [];
  bool _loadingQS = false;
  String? _qsError;
  final _qsSearchCtrl = TextEditingController();
  final _qsSearchFocus = FocusNode();
  bool _qsDropdownOpen = false;

  // ── Selected QS Product ─────────────────────────────────────────────────
  QSProduct? _selectedQSProduct;

  // ── Step 2: Existing products under selected QS ──────────────────────
  List<ExistingProduct> _existingProducts = [];
  bool _loadingExisting = false;

  // ── Add form state ──────────────────────────────────────────────────────
  bool _showingForm = false;

  // Empty string = "Add" mode. Non-empty = editing that product's id.
  String _editingProductId = '';
  bool get _isEditing => _editingProductId.isNotEmpty;
  // Snapshot of the product as it was when the edit form was opened, so we
  // can diff against it at submit time to work out which "update_type" to
  // send ('product', 'price', or 'both').
  ExistingProduct? _editingOriginal;

  // ── Step navigation ──────────────────────────────────────────────────────
  int _formStep = 0;
  static const _formSteps = ['Product', 'Pricing'];
  late final AnimationController _anim;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  final ScrollController _scrollCtrl = ScrollController();

  // Form controllers
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _tamilNameCtrl;
  late final TextEditingController _aliasNameCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _qsQtyCtrl; // read-only, auto-calculated

  // Price field controllers — kept persistent (not rebuilt on every
  // keystroke) so typing doesn't reset the cursor to position 0, which
  // is what was causing digits to appear typed in reverse.
  late final TextEditingController _marketPriceCtrl; // SPU "MRP"
  late final TextEditingController _pmnPriceCtrl;
  late final TextEditingController _nativerPriceCtrl;
  late final TextEditingController _offerPriceCtrl;
  late final TextEditingController _mrpPriceCtrl; // Offer "MRP"
  late final TextEditingController _discountPriceCtrl; // read-only
  late final TextEditingController _discountPercentageCtrl; // read-only

  String? _categoryId;
  String? _categoryName;
  String? _unitId;
  String? _unitName;
  String? _areaId;
  String? _areaName;
  String _type = 'Regular';
  bool _preorder = false;

  // Price fields (admin only)
  String _priceUpdateType = 'spu'; // 'No' | 'spu' | 'offer'

  // SPU fields
  String _spuFromDate = '';
  String _spuToDate = '';
  String _marketPrice = '';
  String _pmnPrice = '';
  String _nativerPrice = '';

  // Offer fields
  String _startDate = '';
  String _startTime = '00:00:00';
  String _endDate = '';
  String _endTime = '23:59:59';
  String _mrpPrice = '';
  String _offerPriceVal = '';
  String _discountPrice = '';
  String _discountPercentage = '';

  bool _submitting = false;
  String? _formError;

  // ── Icon (frontend-only staging) ────────────────────────────────────────
  // Picked here in Tab 1, but never uploaded immediately. In "Add" mode it
  // is uploaded only after create succeeds and we get back a product_id.
  // In "Edit" mode it is uploaded alongside the product update call.
  Uint8List? _iconBytes;
  String? _iconFileName;

  // ── Unit conversion mapping ─────────────────────────────────────────────
  static const Map<String, List<String>> _unitConversions = {
    'UID_00001': ['UID_00001', 'UID_00005'], // KG ↔ GM
    'UID_00002': ['UID_00002', 'UID_00003'], // L ↔ ML
    'UID_00003': ['UID_00002', 'UID_00003'], // ML ↔ L
    'UID_00004': ['UID_00004'], // PCS only
    'UID_00005': ['UID_00001', 'UID_00005'], // GM ↔ KG
  };

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _displayNameCtrl = TextEditingController();
    _tamilNameCtrl = TextEditingController();
    _aliasNameCtrl = TextEditingController();
    _descriptionCtrl = TextEditingController();
    _qtyCtrl = TextEditingController();
    _qsQtyCtrl = TextEditingController();

    _marketPriceCtrl = TextEditingController(text: _marketPrice);
    _pmnPriceCtrl = TextEditingController(text: _pmnPrice);
    _nativerPriceCtrl = TextEditingController(text: _nativerPrice);
    _offerPriceCtrl = TextEditingController(text: _offerPriceVal);
    _mrpPriceCtrl = TextEditingController(text: _mrpPrice);
    _discountPriceCtrl = TextEditingController(text: _discountPrice);
    _discountPercentageCtrl = TextEditingController(text: _discountPercentage);

    _marketPriceCtrl.addListener(() => _marketPrice = _marketPriceCtrl.text);
    _pmnPriceCtrl.addListener(() => _pmnPrice = _pmnPriceCtrl.text);
    _nativerPriceCtrl.addListener(() => _nativerPrice = _nativerPriceCtrl.text);
    _offerPriceCtrl.addListener(() {
      _offerPriceVal = _offerPriceCtrl.text;
      _calculateOfferDiscount();
    });
    _mrpPriceCtrl.addListener(() {
      _mrpPrice = _mrpPriceCtrl.text;
      _calculateOfferDiscount();
    });

    // Live-update the preview card as the user types.
    _displayNameCtrl.addListener(() => setState(() {}));

    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _fade = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0.04, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward();

    // Set default dates
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final nextYear = DateTime.now().add(const Duration(days: 365));
    _spuFromDate = today;
    _spuToDate = DateFormat('yyyy-MM-dd').format(nextYear);
    _startDate = today;
    _endDate = DateFormat('yyyy-MM-dd').format(nextYear);

    _loadQSProducts();
  }

  @override
  void dispose() {
    _qsSearchCtrl.dispose();
    _qsSearchFocus.dispose();
    _nameCtrl.dispose();
    _displayNameCtrl.dispose();
    _tamilNameCtrl.dispose();
    _aliasNameCtrl.dispose();
    _descriptionCtrl.dispose();
    _qtyCtrl.dispose();
    _qsQtyCtrl.dispose();
    _marketPriceCtrl.dispose();
    _pmnPriceCtrl.dispose();
    _nativerPriceCtrl.dispose();
    _offerPriceCtrl.dispose();
    _mrpPriceCtrl.dispose();
    _discountPriceCtrl.dispose();
    _discountPercentageCtrl.dispose();
    _anim.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _goFormStep(int step) {
    if (step == _formStep) return;
    _anim.reset();
    setState(() => _formStep = step);
    _anim.forward();
    _scrollCtrl.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: Load QS Products
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _loadQSProducts() async {
    setState(() {
      _loadingQS = true;
      _qsError = null;
    });
    try {
      final data = await _api.callApi(
        requestTag: 'get_quick_store_product_list',
        vcon: {},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final list =
            (data['content']['products'] as List? ?? [])
                .map((e) => QSProduct.fromJson(e as Map<String, dynamic>))
                .toList();
        if (mounted) setState(() => _qsProducts = list);
      } else {
        throw Exception(data['content']?['message'] ?? 'Failed to load');
      }
    } catch (e) {
      if (mounted) setState(() => _qsError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingQS = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: Load Existing Products under selected QS
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _loadExistingProducts(
    String qsProductId, {
    bool silent = false,
  }) async {
    setState(() {
      _loadingExisting = true;
      if (!silent) _existingProducts = [];
    });
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_with_price',
        vcon: {'qs_product_id': qsProductId, 'page': 1, 'per_page': 100},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final list =
            (data['content']['products'] as List? ?? [])
                .map((e) => ExistingProduct.fromJson(e as Map<String, dynamic>))
                .toList();
        if (mounted) setState(() => _existingProducts = list);
      }
    } catch (e) {
      // Silent fail for existing products
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Select QS Product
  // ─────────────────────────────────────────────────────────────────────────
  void _selectQSProduct(QSProduct product) {
    _qsSearchCtrl.text = product.name;
    _qsSearchFocus.unfocus();
    setState(() {
      _selectedQSProduct = product;
      _showingForm = false;
      _qsDropdownOpen = false;
      _formStep = 0;

      // Pre-fill form with QS product data
      _nameCtrl.text = product.name;
      _displayNameCtrl.text = product.displayName;
      _tamilNameCtrl.text = product.tamilName ?? '';
      _aliasNameCtrl.text = product.aliasName ?? '';
      _descriptionCtrl.text = product.description ?? '';

      // Take category directly from the selected QS product
      _categoryId = product.categoryId.isNotEmpty ? product.categoryId : null;
      _categoryName =
          product.categoryId.isNotEmpty ? product.categoryName : null;

      // Find matching unit
      final unit = widget.units.firstWhere(
        (u) => u.id == product.unitId,
        orElse: () => Unit(id: '', name: ''),
      );
      _unitId = unit.id.isNotEmpty ? unit.id : null;
      _unitName = unit.id.isNotEmpty ? unit.name : null;

      // Reset area
      _areaId = null;
      _areaName = null;

      // Reset quantity
      _qtyCtrl.text = '';
      _qsQtyCtrl.text = '';
    });

    // Load existing products under this QS
    _loadExistingProducts(product.id);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Clear QS Product selection (to pick a different one)
  // ─────────────────────────────────────────────────────────────────────────
  void _clearQSSelection() {
    setState(() {
      _selectedQSProduct = null;
      _showingForm = false;
      _existingProducts = [];
      _qsSearchCtrl.clear();
      _qsDropdownOpen = true;
    });
    _qsSearchFocus.requestFocus();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Unit Conversion Calculation
  // ─────────────────────────────────────────────────────────────────────────
  void _calculateQsQty() {
    final productQty = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (_unitId == null || _selectedQSProduct == null || productQty <= 0) {
      setState(() => _qsQtyCtrl.text = '');
      return;
    }

    final compatible =
        _unitConversions[_selectedQSProduct!.unitId]?.contains(_unitId!) ??
        false;

    if (!compatible) {
      setState(() => _qsQtyCtrl.text = '⚠️ Incompatible units');
      return;
    }

    double qsQty = 0;
    final productUnitId = _unitId!;
    final qsUnitId = _selectedQSProduct!.unitId;

    if (qsUnitId == 'UID_00001') {
      if (productUnitId == 'UID_00001')
        qsQty = productQty;
      else if (productUnitId == 'UID_00005')
        qsQty = productQty / 1000;
    } else if (qsUnitId == 'UID_00002') {
      if (productUnitId == 'UID_00002')
        qsQty = productQty;
      else if (productUnitId == 'UID_00003')
        qsQty = productQty / 1000;
    } else if (qsUnitId == 'UID_00003') {
      if (productUnitId == 'UID_00003')
        qsQty = productQty;
      else if (productUnitId == 'UID_00002')
        qsQty = productQty * 1000;
    } else if (qsUnitId == 'UID_00004') {
      if (productUnitId == 'UID_00004') qsQty = productQty;
    } else if (qsUnitId == 'UID_00005') {
      if (productUnitId == 'UID_00005')
        qsQty = productQty;
      else if (productUnitId == 'UID_00001')
        qsQty = productQty * 1000;
    }

    setState(() => _qsQtyCtrl.text = qsQty > 0 ? qsQty.toStringAsFixed(3) : '');
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Show Add Form
  // ─────────────────────────────────────────────────────────────────────────
  void _showAddForm() {
    setState(() {
      _editingProductId = '';
      _editingOriginal = null;
      _showingForm = true;
      _formStep = 0;
      _formError = null;

      // Leave the name fields empty for the user to fill in themselves —
      // they should not be pre-filled with the QS product's own name/
      // display name/tamil name/alias name.
      _nameCtrl.clear();
      _displayNameCtrl.clear();
      _tamilNameCtrl.clear();
      _aliasNameCtrl.clear();

      _iconBytes = null;
      _iconFileName = null;
    });
    _anim.forward();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Open Edit Form — prefills every field from the existing product
  // (mirrors SubProductsScreen._openEdit), reusing this screen's Add-form UI.
  // ─────────────────────────────────────────────────────────────────────────
  void _openEditProduct(ExistingProduct p) {
    setState(() {
      _editingProductId = p.id;
      _editingOriginal = p;
      _formError = null;

      _nameCtrl.text = p.name;
      _displayNameCtrl.text = p.displayName;
      _tamilNameCtrl.text = p.tamilName ?? '';
      _aliasNameCtrl.text = p.aliasName ?? '';
      _descriptionCtrl.text = p.description;

      _qtyCtrl.text =
          p.qty == p.qty.truncateToDouble()
              ? p.qty.toStringAsFixed(0)
              : p.qty.toStringAsFixed(3);
      _qsQtyCtrl.text = p.qsQty.toStringAsFixed(3);

      // Category is inherited from the selected QS product, falling back
      // to whatever the existing product already had.
      _categoryId =
          p.categoryId.isNotEmpty
              ? p.categoryId
              : _selectedQSProduct?.categoryId;
      _categoryName =
          p.categoryName.isNotEmpty
              ? p.categoryName
              : _selectedQSProduct?.categoryName;

      final unit = widget.units.firstWhere(
        (u) => u.id == p.unitId,
        orElse: () => Unit(id: p.unitId, name: p.unit),
      );
      _unitId = unit.id.isNotEmpty ? unit.id : null;
      _unitName =
          unit.id.isNotEmpty ? unit.name : (p.unit.isNotEmpty ? p.unit : null);

      _areaId = p.areaId.isNotEmpty ? p.areaId : null;
      _areaName = p.area.isNotEmpty ? p.area : null;

      _type = p.type.isNotEmpty ? p.type : 'Regular';
      _preorder = p.preorder;

      if (p.spuPrice != null) {
        _priceUpdateType = 'spu';
        _marketPrice = p.spuPrice!.marketPrice.toStringAsFixed(2);
        _pmnPrice = p.spuPrice!.pmnPrice.toStringAsFixed(2);
        _nativerPrice = p.spuPrice!.nativerPrice.toStringAsFixed(2);
        _spuFromDate = _safeDateOrDefault(p.spuPrice!.fromDate, _spuFromDate);
        _spuToDate = _safeDateOrDefault(p.spuPrice!.toDate, _spuToDate);
      } else if (p.offerPrice != null) {
        _priceUpdateType = 'offer';
        _mrpPrice = p.offerPrice!.mrpPrice.toStringAsFixed(2);
        _offerPriceVal = p.offerPrice!.offerPrice.toStringAsFixed(2);
        _discountPrice = p.offerPrice!.discountPrice.toStringAsFixed(2);
        _discountPercentage = p.offerPrice!.discountPercentage.toStringAsFixed(
          2,
        );
        _startDate = _safeDateOrDefault(p.offerPrice!.fromDate, _startDate);
        _endDate = _safeDateOrDefault(p.offerPrice!.toDate, _endDate);
        _startTime = p.offerPrice!.fromTime;
        _endTime = p.offerPrice!.toTime;
      } else {
        _priceUpdateType = 'No';
      }

      // Push the plain string state into their persistent controllers.
      _marketPriceCtrl.text = _marketPrice;
      _pmnPriceCtrl.text = _pmnPrice;
      _nativerPriceCtrl.text = _nativerPrice;
      _offerPriceCtrl.text = _offerPriceVal;
      _mrpPriceCtrl.text = _mrpPrice;
      _discountPriceCtrl.text = _discountPrice;
      _discountPercentageCtrl.text = _discountPercentage;

      _iconBytes = null;
      _iconFileName = null;

      _showingForm = true;
      _formStep = 0;
    });
    _anim.forward();
  }

  // yyyy-MM-dd is the format the API returns and this screen stores
  // internally, so this is mostly a safety parse — falls back to the
  // existing default (e.g. today) if the API sends something unexpected.
  String _safeDateOrDefault(String apiDate, String fallback) {
    if (apiDate.isEmpty) return fallback;
    try {
      DateFormat('yyyy-MM-dd').parseStrict(apiDate);
      return apiDate;
    } catch (_) {
      return fallback;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Diff the current form against the snapshot taken when the edit form was
  // opened, to decide what to tell the API changed:
  //   'both'    → product details AND price were changed
  //   'price'   → only the price was changed
  //   'product' → only product details were changed (or nothing at all)
  // ─────────────────────────────────────────────────────────────────────────
  bool _numChanged(String currentText, double original) {
    final current = double.tryParse(currentText.trim()) ?? 0;
    return (current - original).abs() > 0.001;
  }

  bool _productFieldsChanged() {
    final o = _editingOriginal;
    if (o == null) return true;

    if (_nameCtrl.text.trim() != o.name) return true;
    if (_displayNameCtrl.text.trim() != o.displayName) return true;
    if (_tamilNameCtrl.text.trim() != (o.tamilName ?? '')) return true;
    if (_aliasNameCtrl.text.trim() != (o.aliasName ?? '')) return true;
    if (_descriptionCtrl.text.trim() != o.description) return true;
    if (_numChanged(_qtyCtrl.text, o.qty)) return true;
    if ((_unitId ?? '') != o.unitId) return true;
    if ((_areaId ?? '') != o.areaId) return true;
    if (_preorder != o.preorder) return true;

    return false;
  }

  bool _priceFieldsChanged() {
    final o = _editingOriginal;
    if (o == null) return true;

    // Type lives on the Pricing tab now (Regular/Nativer/Live), so it
    // counts toward price changes rather than product changes.
    if (_type != o.type) return true;

    final originalType =
        o.spuPrice != null ? 'spu' : (o.offerPrice != null ? 'offer' : 'No');
    if (_priceUpdateType != originalType) return true;

    if (_priceUpdateType == 'spu') {
      final spu = o.spuPrice!;
      if (_numChanged(_marketPriceCtrl.text, spu.marketPrice)) return true;
      if (_numChanged(_pmnPriceCtrl.text, spu.pmnPrice)) return true;
      if (_numChanged(_nativerPriceCtrl.text, spu.nativerPrice)) return true;
      if (_spuFromDate != spu.fromDate) return true;
      if (_spuToDate != spu.toDate) return true;
      return false;
    }

    if (_priceUpdateType == 'offer') {
      final offer = o.offerPrice!;
      if (_numChanged(_mrpPriceCtrl.text, offer.mrpPrice)) return true;
      if (_numChanged(_offerPriceCtrl.text, offer.offerPrice)) return true;
      if (_startDate != offer.fromDate) return true;
      if (_startTime != offer.fromTime) return true;
      if (_endDate != offer.toDate) return true;
      if (_endTime != offer.toTime) return true;
      return false;
    }

    // Both 'No' — nothing to compare.
    return false;
  }

  String? _computeUpdateType() {
    final productChanged = _productFieldsChanged();
    final priceChanged = _priceFieldsChanged();
    if (productChanged && priceChanged) return 'both';
    if (priceChanged) return 'price';
    // Product-only changes (or no changes at all) → don't send update_type.
    return null;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Enable / Disable existing product — exact same API call as
  // SubProductsScreen._toggleActive, just triggered from this card's switch.
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _toggleActive(ExistingProduct p, bool newActive) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(newActive ? 'Enable Product?' : 'Disable Product?'),
            content: Text('${newActive ? "Enable" : "Disable"} "${p.name}"?'),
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
        vcon: {'product_id': p.id, 'active': newActive ? 1 : 0},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        if (_selectedQSProduct != null) {
          _loadExistingProducts(_selectedQSProduct!.id, silent: true);
        }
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
  // Submit Form
  // ─────────────────────────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────
  // Icon: pick from gallery (frontend-only — nothing is uploaded here)
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _pickIcon() async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _iconBytes = bytes;
      _iconFileName = file.name.isNotEmpty ? file.name : 'icon.jpg';
    });
  }

  void _clearPickedIcon() {
    setState(() {
      _iconBytes = null;
      _iconFileName = null;
    });
  }

  // Uploads the staged icon for [productId]. Wrapped in try/catch so a
  // failure here never blocks or fails the product add/update flow — it
  // just reports back whether it worked, and the caller decides what to
  // tell the user.
  Future<bool> _safeUploadIcon(String productId) async {
    if (_iconBytes == null) return true;
    try {
      await _api.uploadProductIcon(
        productId,
        _iconBytes!,
        _iconFileName ?? 'icon.jpg',
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null) {
      setState(() => _formError = 'Please select a category');
      return;
    }
    if (_unitId == null) {
      setState(() => _formError = 'Please select a unit');
      return;
    }
    if (_areaId == null) {
      setState(() => _formError = 'Please select an area');
      return;
    }
    if (_selectedQSProduct == null) {
      setState(() => _formError = 'No QS product selected');
      return;
    }

    final qty = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (qty <= 0) {
      setState(() => _formError = 'Please enter a valid quantity');
      return;
    }

    final qsQty = double.tryParse(_qsQtyCtrl.text.trim()) ?? 0;
    if (qsQty <= 0) {
      setState(() => _formError = 'Please calculate QS quantity');
      return;
    }

    if (_priceUpdateType == 'spu') {
      if (_spuFromDate.isEmpty ||
          _spuToDate.isEmpty ||
          _marketPrice.isEmpty ||
          _nativerPrice.isEmpty) {
        setState(() => _formError = 'Please fill all SPU fields');
        return;
      }
    } else if (_priceUpdateType == 'offer') {
      if (_startDate.isEmpty ||
          _startTime.isEmpty ||
          _endDate.isEmpty ||
          _endTime.isEmpty ||
          _mrpPrice.isEmpty ||
          _offerPriceVal.isEmpty) {
        setState(() => _formError = 'Please fill all Offer fields');
        return;
      }
      final mrp = double.tryParse(_mrpPrice) ?? 0;
      final offer = double.tryParse(_offerPriceVal) ?? 0;
      if (offer >= mrp) {
        setState(() => _formError = 'Offer price must be less than MRP');
        return;
      }
      final startDT = _combineDateTime(_startDate, _startTime);
      final endDT = _combineDateTime(_endDate, _endTime);
      if (startDT == null || endDT == null || !endDT.isAfter(startDT)) {
        setState(
          () =>
              _formError =
                  'Offer end date/time must be after the start date/time',
        );
        return;
      }
    }

    setState(() {
      _submitting = true;
      _formError = null;
    });

    try {
      // Price-side fields — also includes 'type' (Regular/Nativer/Live)
      // since that now lives on the Pricing tab.
      final priceParams = <String, dynamic>{
        'source_type': _priceUpdateType,
        'type': _type,
      };

      if (_priceUpdateType == 'spu') {
        priceParams['market_price'] = double.tryParse(_marketPrice) ?? 0;
        // PMN Price field removed from the UI — always send 0 by default.
        priceParams['pmn_price'] = 0;
        priceParams['nativer_price'] = double.tryParse(_nativerPrice) ?? 0;
        priceParams['spu_from_date'] = _spuFromDate;
        priceParams['spu_to_date'] = _spuToDate;
      } else if (_priceUpdateType == 'offer') {
        priceParams['mrp_price'] = double.tryParse(_mrpPrice) ?? 0;
        priceParams['offer_price'] = double.tryParse(_offerPriceVal) ?? 0;
        priceParams['discount_price'] = double.tryParse(_discountPrice) ?? 0;
        priceParams['discount_percentage'] =
            double.tryParse(_discountPercentage) ?? 0;
        priceParams['start_date'] = _startDate;
        priceParams['start_time'] = _startTime;
        priceParams['end_date'] = _endDate;
        priceParams['end_time'] = _endTime;
      }

      // Product-side fields (everything except Type/price, which live on
      // the Pricing tab now).
      final productParams = <String, dynamic>{
        'product_name': _nameCtrl.text.trim(),
        'display_name': _displayNameCtrl.text.trim(),
        'tamil_name': _tamilNameCtrl.text.trim(),
        'alias_name': _aliasNameCtrl.text.trim(),
        'description': _descriptionCtrl.text.trim(),
        'category_id': _categoryId,
        'category_name': _categoryName ?? '',
        'unit_id': _unitId,
        'unit': _unitName ?? '',
        'product_qty': qty,
        'area_id': _areaId,
        'area': _areaName ?? '',
        'qs_product_id': _selectedQSProduct!.id,
        'qs_product_name': _selectedQSProduct!.name,
        'qs_unit': _selectedQSProduct!.unit,
        'qs_qty': qsQty.toStringAsFixed(3),
        'preorder': _preorder ? 1 : 0,
      };

      final Map<String, dynamic> params;
      String? updateType;

      if (_isEditing) {
        updateType = _computeUpdateType();
        if (updateType == 'price') {
          // Only send product_id + update_type + the price-side fields —
          // nothing product-related is touched.
          params = {
            'product_id': _editingProductId,
            'update_type': 'price',
            ...priceParams,
          };
        } else if (updateType == 'both') {
          params = {
            'product_id': _editingProductId,
            'update_type': 'both',
            ...productParams,
            ...priceParams,
          };
        } else {
          // Product-only edit — no update_type sent at all.
          params = {'product_id': _editingProductId, ...productParams};
        }
      } else {
        params = {...productParams, ...priceParams};
      }

      Map<String, dynamic> data;
      // null = no icon was staged / nothing to report. true/false = whether
      // the icon upload succeeded.
      bool? iconUploadOk;

      if (_isEditing) {
        // Edit mode: product_id already exists, so fire the product update
        // and the icon upload (if a new icon was picked) at the same time.
        final futures = <Future>[
          _api.callApi(requestTag: 'update_product_with_price', vcon: params),
        ];
        if (_iconBytes != null) {
          futures.add(_safeUploadIcon(_editingProductId));
        }
        final results = await Future.wait(futures);
        data = results[0] as Map<String, dynamic>;
        if (_iconBytes != null) iconUploadOk = results[1] as bool;
      } else {
        // Add mode: we don't have a product_id until the product is
        // actually created, so the icon upload has to happen right after,
        // using the product_id that comes back in the response.
        data = await _api.callApi(
          requestTag: 'create_product_with_price',
          vcon: params,
        );

        if (data['content'] != null &&
            data['content']['error'] != true &&
            _iconBytes != null) {
          final newProductId =
              data['content']?['product']?['product_id']?.toString();
          if (newProductId != null && newProductId.isNotEmpty) {
            iconUploadOk = await _safeUploadIcon(newProductId);
          }
        }
      }

      if (data['content'] != null && data['content']['error'] != true) {
        if (mounted) {
          final String successMsg =
              _isEditing
                  ? 'Product updated successfully!'
                  : 'Product created successfully!';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                iconUploadOk == false
                    ? '$successMsg (icon upload failed — you can retry it from the products list)'
                    : successMsg,
              ),
              backgroundColor: iconUploadOk == false ? _aWarning : _aSuccess,
              behavior: SnackBarBehavior.floating,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
          );
        }
        widget.onProductAdded();
        if (_isEditing) {
          // Stay on this screen so the person can keep browsing/editing
          // other products under the same QS product; just close the
          // form and refresh the grid.
          if (mounted) {
            setState(() {
              _showingForm = false;
              _editingProductId = '';
              _editingOriginal = null;
              _formStep = 0;
              _iconBytes = null;
              _iconFileName = null;
            });
          }
          if (_selectedQSProduct != null) {
            _loadExistingProducts(_selectedQSProduct!.id, silent: true);
          }
        } else {
          if (mounted) Navigator.pop(context);
        }
      } else {
        setState(() {
          _formError =
              data['content']?['message']?.toString() ??
              (_isEditing
                  ? 'Failed to update product'
                  : 'Failed to create product');
        });
      }
    } catch (e) {
      setState(() => _formError = 'An error occurred: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Picker Helpers
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _showPicker({
    required String title,
    required List<MapEntry<String, String>> items,
    required String? selectedId,
    required void Function(String id, String name) onSelect,
  }) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (_) => DraggableScrollableSheet(
            initialChildSize: 0.6,
            minChildSize: 0.3,
            maxChildSize: 0.9,
            expand: false,
            builder:
                (context, controller) => Container(
                  decoration: const BoxDecoration(
                    color: _aCard,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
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
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 10, 10),
                        child: Row(
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: _aInk,
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: _aSub,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child:
                            items.isEmpty
                                ? const Center(
                                  child: Text(
                                    'No options available',
                                    style: TextStyle(
                                      color: _aSub,
                                      fontSize: 13,
                                    ),
                                  ),
                                )
                                : ListView.separated(
                                  controller: controller,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  itemCount: items.length,
                                  separatorBuilder:
                                      (_, __) => const Divider(
                                        height: 1,
                                        color: _aBorder,
                                      ),
                                  itemBuilder: (_, i) {
                                    final item = items[i];
                                    final selected = item.key == selectedId;
                                    return ListTile(
                                      title: Text(
                                        item.value,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight:
                                              selected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                          color: selected ? _aPrimary : _aInk,
                                        ),
                                      ),
                                      trailing:
                                          selected
                                              ? const Icon(
                                                Icons.check_circle_rounded,
                                                color: _aPrimary,
                                                size: 20,
                                              )
                                              : null,
                                      onTap: () {
                                        onSelect(item.key, item.value);
                                        Navigator.pop(context);
                                      },
                                    );
                                  },
                                ),
                      ),
                    ],
                  ),
                ),
          ),
    );
  }

  void _pickUnit() => _showPicker(
    title: 'Select Unit',
    items: widget.units.map((u) => MapEntry(u.id, u.name)).toList(),
    selectedId: _unitId,
    onSelect:
        (id, name) => setState(() {
          _unitId = id;
          _unitName = name;
          _calculateQsQty();
        }),
  );

  void _pickArea() => _showPicker(
    title: 'Select Area',
    items: widget.areas.map((a) => MapEntry(a.id, a.name)).toList(),
    selectedId: _areaId,
    onSelect:
        (id, name) => setState(() {
          _areaId = id;
          _areaName = name;
        }),
  );

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _aWhite,
      appBar: _buildAppBar(),
      body: _showingForm ? _buildAddForm() : _buildMainScreen(),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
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
            'Add Product',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _aInk,
              letterSpacing: -0.3,
            ),
          ),
          if (_selectedQSProduct != null)
            Text(
              _selectedQSProduct!.name,
              style: const TextStyle(
                fontSize: 11,
                color: _aSub,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _aBorder),
      ),
      actions: [
        if (_selectedQSProduct != null && _showingForm)
          TextButton(
            onPressed:
                () => setState(() {
                  _showingForm = false;
                  _formError = null;
                  _formStep = 0;
                }),
            child: const Text(
              'Cancel',
              style: TextStyle(color: _aSub, fontSize: 13),
            ),
          ),
      ],
    );
  }

  // ─── Merged Screen: Product selector (dropdown) + Existing + Add ────────
  Widget _buildMainScreen() {
    return Stack(
      children: [
        // Invisible barrier behind the content — only receives taps that
        // aren't absorbed by the field/list/buttons on top of it, so it
        // can't steal a tap that's meant for those widgets.
        if (_qsDropdownOpen)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() => _qsDropdownOpen = false);
                _qsSearchFocus.unfocus();
              },
              child: const SizedBox.expand(),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Builder(
            builder: (context) {
              final showingSearchResults =
                  _qsDropdownOpen && _qsSearchCtrl.text.trim().isNotEmpty;
              // Only hide quick actions once a product is actually
              // confirmed-selected and we're not mid re-selection.
              final showingExistingSection =
                  _selectedQSProduct != null && !_qsDropdownOpen;

              // Fixed height for the search field so the dropdown can be
              // positioned as a floating overlay right under it, instead
              // of being a layout sibling. That way the quick-actions /
              // existing-section content below never shifts position —
              // the dropdown just hovers on top of it when it appears.
              const fieldHeight = 52.0;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Search bar is only shown while no product is picked
                      // yet (or while actively re-selecting). Once a master
                      // product is selected, it's hidden — the selected
                      // card below takes its place.
                      if (_selectedQSProduct == null) ...[
                        SizedBox(
                          height: fieldHeight,
                          child: _buildQSProductField(),
                        ),
                      ],
                      if (showingExistingSection) ...[
                        Expanded(child: _buildExistingAndAddSection()),
                      ] else
                        Expanded(child: _buildQuickActionsSection()),
                    ],
                  ),
                  if (showingSearchResults)
                    Positioned(
                      top: fieldHeight + 6,
                      left: 0,
                      right: 0,
                      child: _buildQSDropdownList(),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  // ─── QS Product search / selector field ──────────────────────────────────
  Widget _buildQSProductField() {
    return TextField(
      controller: _qsSearchCtrl,
      focusNode: _qsSearchFocus,
      style: const TextStyle(fontSize: 13.5),
      decoration: InputDecoration(
        hintText: 'Select the master product',
        hintStyle: const TextStyle(fontSize: 13, color: _aSub),
        prefixIcon: const Icon(Icons.search_rounded, size: 18, color: _aSub),
        suffixIcon:
            _selectedQSProduct != null
                ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16, color: _aSub),
                  tooltip: 'Change product',
                  onPressed: _clearQSSelection,
                )
                : _qsSearchCtrl.text.isNotEmpty
                ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 16, color: _aSub),
                  onPressed: () {
                    _qsSearchCtrl.clear();
                    setState(() {});
                  },
                )
                : null,
        filled: true,
        fillColor: _aBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_aRadius),
          borderSide: const BorderSide(color: _aBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_aRadius),
          borderSide: const BorderSide(color: _aBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_aRadius),
          borderSide: const BorderSide(color: _aPrimary, width: 1.5),
        ),
      ),
      onTap: () {
        // Tapping the field again lets the user pick a different product
        if (_selectedQSProduct != null) {
          _qsSearchCtrl.clear();
        }
        setState(() => _qsDropdownOpen = true);
      },
      onChanged: (_) => setState(() {}),
    );
  }

  // ─── Dropdown suggestion list, rendered directly under the field ─────────
  Widget _buildQSDropdownList() {
    final filtered =
        _qsProducts.where((p) {
          final query = _qsSearchCtrl.text.toLowerCase().trim();
          if (query.isEmpty) return true;
          return p.name.toLowerCase().contains(query) ||
              p.id.toLowerCase().contains(query) ||
              p.categoryName.toLowerCase().contains(query);
        }).toList();

    return Container(
      constraints: const BoxConstraints(maxHeight: 300),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(_aRadius),
        border: Border.all(color: _aBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child:
          _loadingQS
              ? const Padding(
                padding: EdgeInsets.all(20),
                child: Center(
                  child: CircularProgressIndicator(color: _aPrimary),
                ),
              )
              : _qsError != null
              ? Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      _qsError!,
                      style: const TextStyle(color: _aSub, fontSize: 12.5),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _loadQSProducts,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              )
              : filtered.isEmpty
              ? Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Contact admin for the master product creation',
                  style: const TextStyle(color: _aSub, fontSize: 12.5),
                  textAlign: TextAlign.center,
                ),
              )
              : ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: filtered.length,
                separatorBuilder:
                    (_, __) => const Divider(height: 1, color: _aBorder),
                itemBuilder: (_, i) {
                  final p = filtered[i];
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 2,
                    ),
                    leading: Builder(
                      builder: (context) {
                        final visual = _categoryVisuals[p.categoryId];

                        // No mapped category → fall back to the default.png
                        // asset instead of the generic storefront icon.
                        if (visual == null) {
                          return Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: _aPrimary.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            clipBehavior: Clip.antiAlias,
                            padding: const EdgeInsets.all(8),
                            child: Image.asset(
                              'assets/default.png',
                              fit: BoxFit.contain,
                            ),
                          );
                        }

                        return Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: visual.color.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            visual.icon,
                            color: visual.color,
                            size: 20,
                          ),
                        );
                      },
                    ),
                    title: Text(
                      p.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        color: _aInk,
                      ),
                    ),
                    subtitle: Text(
                      '${p.id}  •  ${p.categoryName}  •  ${p.unit}',
                      style: const TextStyle(fontSize: 11.5, color: _aSub),
                    ),
                    onTap: () => _selectQSProduct(p),
                  );
                },
              ),
    );
  }

  // ─── Quick actions: recently added products per key category ────────────
  // Shown below the search field on first load, before a product is picked,
  // so there's something useful to tap instead of empty space.
  static const List<Map<String, String>> _quickActionCategories = [
    {'id': 'PCID_00006', 'label': 'Fruits'},
    {'id': 'PCID_00004', 'label': 'Oils'},
    {'id': 'PCID_00005', 'label': 'Dry Fruits and Nuts'},
    {'id': 'PCID_00002', 'label': 'Vegetables'},
    {'id': 'PCID_00003', 'label': 'Pulses and Spices'},
  ];

  // Distinct emoji + accent color per category, so the icon badge on each
  // quick-action tile is immediately recognizable instead of one repeated
  // generic storefront icon. Falls back to a neutral badge for any
  // category not listed here.
  static const Map<String, _CatVisual> _categoryVisuals = {
    'PCID_00006': _CatVisual(
      Icons.eco_rounded,
      Color(0xFFEC4899),
    ), // Fruits — coral/pink, not the alert-red danger color
    'PCID_00004': _CatVisual(Icons.opacity_rounded, Color(0xFFF59E0B)), // Oils
    'PCID_00005': _CatVisual(
      Icons.grain_rounded,
      Color(0xFFA16207),
    ), // Dry Fruits and Nuts
    'PCID_00002': _CatVisual(
      Icons.grass_rounded,
      Color(0xFF16A34A),
    ), // Vegetables
    'PCID_00003': _CatVisual(
      Icons.scatter_plot_rounded,
      Color(0xFFEA580C),
    ), // Pulses and Spices
  };
  static const _CatVisual _defaultCatVisual = _CatVisual(
    Icons.storefront_rounded,
    _aPrimary,
  );

  Widget _buildQuickActionsSection() {
    if (_loadingQS) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.only(top: 32),
          child: CircularProgressIndicator(color: _aPrimary),
        ),
      );
    }

    final groups =
        _quickActionCategories
            .map(
              (c) => MapEntry(c['label']!, _recentProductsInCategory(c['id']!)),
            )
            .where((e) => e.value.isNotEmpty)
            .toList();

    if (groups.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.bolt_rounded, size: 15, color: _aPrimary),
              SizedBox(width: 6),
              Text(
                'RECENTLY ADDED',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: _aSub,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < groups.length; i++)
            Padding(
              padding: EdgeInsets.only(
                bottom: i == groups.length - 1 ? 28 : 10,
              ),
              child: _quickActionCategoryGroup(groups[i].key, groups[i].value),
            ),
        ],
      ),
    );
  }

  // Newest-first within a category (falls back to whatever's left if some
  // items don't have a parseable date), capped at `limit`.
  List<QSProduct> _recentProductsInCategory(
    String categoryId, {
    int limit = 5,
  }) {
    final inCategory =
        _qsProducts.where((p) => p.categoryId == categoryId).toList();
    if (inCategory.isEmpty) return [];

    final withDates =
        inCategory.where((p) => p.createdAt != null).toList()
          ..sort((a, b) => b.createdAt!.compareTo(a.createdAt!));
    final withoutDates = inCategory.where((p) => p.createdAt == null).toList();

    return [...withDates, ...withoutDates].take(limit).toList();
  }

  // One horizontal scroll strip per category, using the new card design
  // (icon + name + chevron on top, divider, unit/category footer).
  static const double _quickActionGap = 10.0;
  static const double _quickActionCardHeight = 90.0;

  Widget _quickActionCategoryGroup(
    String categoryLabel,
    List<QSProduct> products,
  ) {
    final visual =
        _categoryVisuals[products.first.categoryId] ?? _defaultCatVisual;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: visual.color.withOpacity(0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(visual.icon, size: 13, color: visual.color),
                  const SizedBox(width: 6),
                  Text(
                    categoryLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: visual.color,
                      letterSpacing: 0.1,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            // Fills the leftover space to the right of the pill so the
            // line doesn't trail off into empty white space.
            Expanded(child: Container(height: 1, color: _aBorder)),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            // Wider cards than before: ~1.5 fit in view instead of ~2, so
            // each one has real room for the full product name. There are
            // up to 5 products per category, so a scroll hint is still
            // needed and still shows — it's just not as cramped per card.
            final cardWidth =
                (constraints.maxWidth - (_quickActionGap * 2)) / 1.55;
            return SizedBox(
              height: _quickActionCardHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: products.length,
                separatorBuilder:
                    (_, __) => const SizedBox(width: _quickActionGap),
                itemBuilder: (_, i) {
                  return SizedBox(
                    width: cardWidth,
                    child: _quickActionProductTile(products[i]),
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _quickActionProductTile(QSProduct p) {
    // Simplified card: no per-card icon badge anymore — the category chip
    // header above the row already shows that icon/color once for the
    // whole group, so repeating it on every single card was the main
    // source of visual clutter. Removing it frees up width for the name,
    // and the wider cardWidth above means fewer 2-line wraps too.
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _selectQSProduct(p),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _aBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: SizedBox(
                  // Reserve space for exactly 2 lines regardless of how many
                  // the name actually needs, so short names (e.g. "kiwi 3")
                  // and long ones (e.g. "Walnut Without Shell (kernels)")
                  // produce the same card height in a row.
                  height: 34,
                  child: Text(
                    p.displayName.isNotEmpty ? p.displayName : p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    strutStyle: const StrutStyle(
                      fontSize: 13.5,
                      height: 1.25,
                      forceStrutHeight: true,
                    ),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _aInk,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
              Container(height: 1, color: _aBorder),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.inventory_2_rounded,
                            size: 10,
                            color: _aInfo,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              p.unit,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: _aInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(width: 1, height: 11, color: _aBorder),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 10,
                            color: _aInfo,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              p.shelfLifeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: _aInk,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(width: 1, height: 11, color: _aBorder),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.inventory_rounded,
                            size: 10,
                            color: _aInfo,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              '${p.itemsCount} items',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: _aInk,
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
        ),
      ),
    );
  }

  // ─── Selected product card + Existing Products + Add Button ─────────────
  Widget _buildExistingAndAddSection() {
    final selected = _selectedQSProduct!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Selected QS Product Info — appears right below the field
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _aPrimary.withOpacity(0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _aPrimary.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selected.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _aPrimary,
                      ),
                    ),
                    Text(
                      '${selected.unit}  •  ${selected.categoryName}',
                      style: const TextStyle(fontSize: 12, color: _aSub),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _clearQSSelection,
                icon: const Icon(Icons.close_rounded, color: _aPrimary),
                tooltip: 'Clear selection',
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Existing products
        Row(
          children: [
            const Text(
              'Existing Products',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _aInk,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _aBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_existingProducts.length}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _aSub,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        Expanded(
          child:
              _loadingExisting
                  ? const Center(
                    child: CircularProgressIndicator(color: _aPrimary),
                  )
                  : GridView.builder(
                    padding: const EdgeInsets.only(bottom: 4),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.64,
                        ),
                    // +1 for the trailing "Add Product" card.
                    itemCount: _existingProducts.length + 1,
                    itemBuilder: (_, i) {
                      if (i == _existingProducts.length) {
                        return _addProductCard();
                      }
                      final p = _existingProducts[i];
                      return _existingProductCard(p);
                    },
                  ),
        ),
      ],
    );
  }

  // Dashed-style placeholder card at the end of the existing-products
  // grid — same footprint as a real product card, tapping it opens the
  // add-product form.
  Widget _addProductCard() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _showAddForm,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            color: _aPrimary.withOpacity(0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _aPrimary.withOpacity(0.35), width: 1.4),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _aPrimary.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: _aPrimary,
                  size: 24,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Add Product',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _aPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Grid card for existing products, split top-to-bottom as:
  //  · flex 3 — image zone: a small, centered product icon (not a
  //    full-bleed crop) sitting on a soft tinted backdrop, with the
  //    Deal/Regular badge and the qty+unit badge overlapping its top
  //    corners.
  //  · flex 1 — details zone: price, display name, single-line
  //    description (price leads).
  //  · a fixed-height strip below both — Edit / View / active-toggle
  //    action icons.
  Widget _existingProductCard(ExistingProduct p) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showProductDetailsSheet(p),
      child: Container(
        width: double.infinity,
        height: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _aBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Image zone — the only flexible child, so it fills
            // whatever height the details zone and action strip below
            // don't need. ───────────────────────────────────────────────
            Expanded(
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    height: double.infinity,
                    color: _aBg,
                    alignment: Alignment.center,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: ProductIcon(
                        productId: p.id,
                        width: 132,
                        height: 132,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  if (p.priceBadgeLabel != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: _overlapBadge(
                        p.priceBadgeLabel!,
                        color: _aWarning,
                      ),
                    ),
                  // Qty + unit badge, overlapping the image zone's
                  // bottom-right corner. Solid dark fill + white text makes
                  // it the clear stand-out badge on the card, since qty &
                  // unit are the detail shoppers scan first.
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: _overlapBadge(p.qtyLabel, color: _aInk, bold: true),
                  ),
                ],
              ),
            ),
            // ── Details zone: price → name → description (order changed
            // per request — price now leads since that's what shoppers
            // scan for first). Sized to its content (no Expanded) so
            // there's never leftover blank space above the divider — the
            // image zone above absorbs whatever height remains.
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _priceRow(p),
                  const SizedBox(height: 4),
                  Text(
                    p.displayName.isNotEmpty ? p.displayName : p.name,
                    textAlign: TextAlign.left,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _aInk,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    p.description.isNotEmpty
                        ? p.description
                        : 'No description added',
                    textAlign: TextAlign.left,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: _aSub,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            // ── Action strip: Price History / Banner / Edit / active
            // toggle — 4 items now fit a narrow card width. Edit opens
            // this screen's Add-form UI prefilled with the product's
            // data. Toggle calls enable_disable_product directly — same
            // API SubProductsScreen uses — no other fields touched.
            // History opens the purchase / regular / deal price tables.
            // Banner opens the banner-manage dialog.
            //
            // Note on the toggle: Transform.scale only shrinks how the
            // Switch *paints*, not the layout box it reserves, so a
            // scaled Switch used to silently keep its full ~59px width
            // and overflow the row once a 4th button was added. Wrapping
            // it in a SizedBox + FittedBox instead shrinks its actual
            // layout footprint to match, which is what fixes the
            // overflow.
            Container(height: 1, color: _aBorder),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              color: _aBg.withOpacity(0.5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _cardIconAction(
                    Icons.history_rounded,
                    color: _aInfo,
                    onTap: () => _showPriceHistorySheet(p),
                    size: 27,
                    iconSize: 14,
                  ),
                  const SizedBox(width: 5),
                  _cardIconAction(
                    Icons.image_outlined,
                    color: _aWarning,
                    onTap: () => _openBannerUpload(p),
                    size: 27,
                    iconSize: 14,
                  ),
                  const SizedBox(width: 5),
                  _cardIconAction(
                    Icons.edit_outlined,
                    color: _aPrimary,
                    onTap: () => _openEditProduct(p),
                    size: 27,
                    iconSize: 14,
                  ),
                  const SizedBox(width: 5),
                  SizedBox(
                    width: 34,
                    height: 24,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: Switch(
                        value: p.isActive,
                        onChanged: (v) => _toggleActive(p, v),
                        activeColor: _aSuccess,
                        activeTrackColor: _aSuccess.withOpacity(0.35),
                        inactiveThumbColor: _aDanger,
                        inactiveTrackColor: _aDanger.withOpacity(0.3),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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

  // Opens a bottom sheet with the full detail set for one existing
  // product — every field the list API returns for it (names, category,
  // qty/unit, area, QS mapping, pricing, purchase price, status flags,
  // timestamps) — since the card itself only has room for a few of them.
  void _showProductDetailsSheet(ExistingProduct p) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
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
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    // Drag handle
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _aGrayLight,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Header: icon thumb + name + close
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: ProductIcon(
                              productId: p.id,
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.displayName.isNotEmpty
                                      ? p.displayName
                                      : p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: _aInk,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'ID: ${p.id}',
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
                            onTap: () => Navigator.of(ctx).pop(),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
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
                      child: DefaultTabController(
                        length: 2,
                        child: Column(
                          children: [
                            Container(
                              color: Colors.white,
                              child: TabBar(
                                labelColor: _aPrimary,
                                unselectedLabelColor: _aSub,
                                indicatorColor: _aPrimary,
                                indicatorWeight: 2.4,
                                labelStyle: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                                unselectedLabelStyle: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                tabs: const [
                                  Tab(text: 'Product Info'),
                                  Tab(text: 'Price Details'),
                                ],
                              ),
                            ),
                            Container(height: 1, color: _aBorder),
                            Expanded(
                              child: TabBarView(
                                children: [
                                  // ── Tab 1: Product Info ─────────────────
                                  ListView(
                                    padding: EdgeInsets.fromLTRB(
                                      16,
                                      14,
                                      16,
                                      24 +
                                          MediaQuery.of(ctx).padding.bottom +
                                          24,
                                    ),
                                    children: [
                                      _detailSectionLabel('Product Info'),
                                      _detailCard([
                                        _detailRow('Product Name', p.name),
                                        _detailRow(
                                          'Display Name',
                                          p.displayName,
                                        ),
                                        if ((p.tamilName ?? '').isNotEmpty)
                                          _detailRow(
                                            'Tamil Name',
                                            p.tamilName!,
                                          ),
                                        if ((p.aliasName ?? '').isNotEmpty)
                                          _detailRow(
                                            'Alias Name',
                                            p.aliasName!,
                                          ),
                                        _detailRow('Category', p.categoryName),
                                        _detailRow(
                                          'Qty / Unit',
                                          '${p.qtyLabel}',
                                        ),
                                        _detailRow('Type', p.type),
                                        _detailRow('Area', p.area.trim()),
                                        _detailRow(
                                          'Description',
                                          p.description.isNotEmpty
                                              ? p.description
                                              : 'No description added',
                                        ),
                                      ]),
                                      const SizedBox(height: 16),
                                      _detailSectionLabel('QS Mapping'),
                                      _detailCard([
                                        _detailRow(
                                          'QS Product',
                                          p.qsProductName,
                                        ),
                                        _detailRow(
                                          'QS Qty / Unit',
                                          '${p.qsQty.toStringAsFixed(3)} ${p.qsUnit}',
                                        ),
                                      ]),
                                      const SizedBox(height: 16),
                                      _detailSectionLabel('Status'),
                                      _detailCard([
                                        _detailRow(
                                          'Active',
                                          p.isActive ? 'Yes' : 'No',
                                          valueColor:
                                              p.isActive ? _aSuccess : _aDanger,
                                          bold: true,
                                        ),
                                        _detailRow(
                                          'Hidden',
                                          p.isHidden ? 'Yes' : 'No',
                                          valueColor:
                                              p.isHidden ? _aWarning : _aSub,
                                        ),
                                        _detailRow(
                                          'Pre-order',
                                          p.preorder ? 'Yes' : 'No',
                                        ),
                                        if (p.createdAt != null)
                                          _detailRow(
                                            'Created At',
                                            DateFormat(
                                              'dd MMM yyyy, hh:mm a',
                                            ).format(p.createdAt!),
                                          ),
                                        if (p.updatedAt != null)
                                          _detailRow(
                                            'Updated At',
                                            DateFormat(
                                              'dd MMM yyyy, hh:mm a',
                                            ).format(p.updatedAt!),
                                          ),
                                      ]),
                                    ],
                                  ),
                                  // ── Tab 2: Price Details ────────────────
                                  ListView(
                                    padding: EdgeInsets.fromLTRB(
                                      16,
                                      14,
                                      16,
                                      24 +
                                          MediaQuery.of(ctx).padding.bottom +
                                          24,
                                    ),
                                    children: [
                                      _detailSectionLabel('Pricing'),
                                      // Offer and regular (SPU) pricing are
                                      // independent — a product can have an
                                      // active deal *and* a standing regular
                                      // price at the same time, so both cards
                                      // render whenever their data exists
                                      // instead of the offer hiding the
                                      // regular price.
                                      if (p.offerPrice != null) ...[
                                        _detailSectionLabel('Offer Price'),
                                        _detailCard([
                                          _detailRow(
                                            'Offer Price',
                                            '₹${p.offerPrice!.offerPrice.toStringAsFixed(2)}',
                                            valueColor: _aSuccess,
                                            bold: true,
                                          ),
                                          _detailRow(
                                            'MRP',
                                            '₹${p.offerPrice!.mrpPrice.toStringAsFixed(2)}',
                                          ),
                                          _detailRow(
                                            'Discount',
                                            '₹${p.offerPrice!.discountPrice.toStringAsFixed(2)} (${p.offerPrice!.discountPercentage.toStringAsFixed(1)}%)',
                                          ),
                                          _detailRow(
                                            'Offer Period',
                                            '${_fmtDate(p.offerPrice!.fromDate)} → ${_fmtDate(p.offerPrice!.toDate)}',
                                          ),
                                        ]),
                                        const SizedBox(height: 16),
                                      ],
                                      if (p.spuPrice != null) ...[
                                        _detailSectionLabel('Regular Price'),
                                        _detailCard([
                                          _detailRow(
                                            'Nativer Price',
                                            '₹${p.spuPrice!.nativerPrice.toStringAsFixed(2)}',
                                            valueColor: _aPrimary,
                                            bold: true,
                                          ),
                                          _detailRow(
                                            'Market Price (MRP)',
                                            '₹${p.spuPrice!.marketPrice.toStringAsFixed(2)}',
                                          ),
                                          _detailRow(
                                            'Price Period',
                                            '${_fmtDate(p.spuPrice!.fromDate)} → ${_fmtDate(p.spuPrice!.toDate)}',
                                          ),
                                        ]),
                                        const SizedBox(height: 16),
                                      ],
                                      if (p.offerPrice == null &&
                                          p.spuPrice == null) ...[
                                        _detailCard([
                                          _detailRow(
                                            'Price',
                                            'Not set',
                                            valueColor: _aSub,
                                          ),
                                        ]),
                                        const SizedBox(height: 16),
                                      ],
                                      if (p.latestUnitPrice != null ||
                                          p.latestPurchasePrice != null) ...[
                                        _detailSectionLabel('Last Purchase'),
                                        _detailCard([
                                          if (p.latestUnitPrice != null)
                                            _detailRow(
                                              'Last Purchase (Unit)',
                                              '₹${p.latestUnitPrice!.toStringAsFixed(2)}',
                                            ),
                                          if (p.latestPurchasePrice != null)
                                            _detailRow(
                                              'Last Purchase (Total)',
                                              '₹${p.latestPurchasePrice!.toStringAsFixed(2)}',
                                            ),
                                        ]),
                                      ],
                                      const SizedBox(height: 12),
                                      // Quick jump to the full price-history
                                      // sheet (purchase / regular / deal
                                      // tables) straight from this tab.
                                      GestureDetector(
                                        onTap: () {
                                          Navigator.of(ctx).pop();
                                          _showPriceHistorySheet(p);
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _aPrimary.withOpacity(0.06),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color: _aPrimary.withOpacity(
                                                0.25,
                                              ),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              const Icon(
                                                Icons.history_rounded,
                                                size: 16,
                                                color: _aPrimary,
                                              ),
                                              const SizedBox(width: 6),
                                              const Text(
                                                'View full price history',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: _aPrimary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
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
          },
        );
      },
    );
  }

  // Small caption above a detail-section card, matching the reduced
  // intensity style used for form field labels elsewhere in this screen.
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

  // Bordered card wrapping a group of key/value detail rows — same box
  // treatment as the rest of the form's cards (white fill, 14px radius,
  // light gray border).
  Widget _detailCard(List<Widget> rows) {
    final visible = rows.toList();
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(children: visible),
    );
  }

  // One label/value row inside a _detailCard.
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

  // Opens the price-history bottom sheet for one product — fetches
  // get_product_price_history and shows Purchase / Regular / Deal tables
  // as tabs inside a dedicated StatefulWidget (so the fetch happens once,
  // not on every drag rebuild of the sheet).
  void _showPriceHistorySheet(ExistingProduct p) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return _PriceHistorySheet(
          api: _api,
          productId: p.id,
          productLabel: p.displayName.isNotEmpty ? p.displayName : p.name,
        );
      },
    );
  }

  // Opens the banner-manage dialog for one product — lets the admin view
  // the currently-active Regular/Offer banner or upload a new one. Ported
  // from SubProductsScreen's _openBannerUpload / _BannerUploadDialog.
  void _openBannerUpload(ExistingProduct p) {
    showDialog(
      context: context,
      builder:
          (_) => _BannerUploadDialog(
            product: p,
            onSuccess: () {
              if (_selectedQSProduct != null) {
                _loadExistingProducts(_selectedQSProduct!.id, silent: true);
              }
            },
          ),
    );
  }

  // Badge that overlaps the top corners of the product image. The price
  // badge uses a solid orange fill with white text so it pops clearly
  // over any photo; the qty/unit badge (`bold: true`) gets a solid dark
  // fill with white text, making both badges equally prominent on the
  // card.
  Widget _overlapBadge(
    String label, {
    required Color color,
    bool bold = false,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: bold ? 8 : 7,
        vertical: bold ? 4 : 3,
      ),
      decoration: BoxDecoration(
        color: bold ? _aInk : color,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: bold ? 11 : 9.5,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          letterSpacing: -0.1,
        ),
      ),
    );
  }

  // Small tap target used in the Edit/View action row. Each action gets
  // a soft tinted rounded-square background in its own accent color,
  // making the pair read as distinct, deliberate actions rather than
  // plain gray icons.
  Widget _cardIconAction(
    IconData icon, {
    required Color color,
    required VoidCallback onTap,
    double size = 30,
    double iconSize = 16,
  }) {
    return Material(
      color: color.withOpacity(0.10),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          child: Icon(icon, size: iconSize, color: color),
        ),
      ),
    );
  }

  // "110" for whole numbers, "110.50" otherwise.
  String _formatPrice(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  // Price + strike-through reference price, or a muted "No price" label
  // when the product has neither an offer price nor a spu price.
  Widget _priceRow(ExistingProduct p) {
    final price = p.displayPrice;
    final strike = p.strikePrice;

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
        Text(
          '₹${_formatPrice(price)}',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _aInk,
          ),
        ),
        if (strike != null && strike > price) ...[
          const SizedBox(width: 6),
          Text(
            '₹${_formatPrice(strike)}',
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

  // ─── Add Form ───────────────────────────────────────────────────────────────
  Widget _buildAddForm() {
    final bool isAdmin = true; // TODO: Get from auth state

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // Handle
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDDE1EA),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 20, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEditing ? 'Edit Product' : 'Add New Product',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _aInk,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Step ${_formStep + 1} of ${_formSteps.length} · '
                            '${_formStep == 0 ? 'Fill in product details' : 'Set the price'}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: _aSub,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap:
                          () => setState(() {
                            _showingForm = false;
                            _editingProductId = '';
                            _editingOriginal = null;
                            _formError = null;
                            _formStep = 0;
                          }),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF0F5),
                          borderRadius: BorderRadius.circular(10),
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
              // Live preview of the product being created
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: _buildPreviewCard(),
              ),
              const SizedBox(height: 14),
              // Step tabs
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF0F6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: List.generate(_formSteps.length, (i) {
                      final active = _formStep == i;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => _goFormStep(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            decoration: BoxDecoration(
                              color: active ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                              boxShadow:
                                  active
                                      ? [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.07),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                      : [],
                            ),
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    i == 0
                                        ? Icons.inventory_2_outlined
                                        : Icons.payments_outlined,
                                    size: 14,
                                    color: active ? _aPrimary : _aSub,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _formSteps[i],
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight:
                                          active
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                      color: active ? _aInk : _aSub,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Body
              Expanded(
                child: FadeTransition(
                  opacity: _fade,
                  child: SlideTransition(
                    position: _slide,
                    child: SingleChildScrollView(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      child:
                          _formStep == 0
                              ? _buildProductStep()
                              : _buildPricingStep(isAdmin),
                    ),
                  ),
                ),
              ),
              // Error
              if (_formError != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _aDanger.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _aDanger.withOpacity(0.2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: _aDanger,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _formError!,
                          style: const TextStyle(
                            color: _aDanger,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              // Bottom bar
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FC),
                  border: Border(top: BorderSide(color: Color(0xFFEBEDF4))),
                ),
                child: Row(
                  children: [
                    if (_formStep > 0)
                      Expanded(
                        child: _OBtn(
                          label: 'Back',
                          icon: Icons.arrow_back_rounded,
                          onTap: () => _goFormStep(_formStep - 1),
                        ),
                      )
                    else
                      Expanded(
                        child: _OBtn(
                          label: 'Cancel',
                          icon: Icons.close_rounded,
                          onTap:
                              () => setState(() {
                                _showingForm = false;
                                _editingProductId = '';
                                _editingOriginal = null;
                                _formError = null;
                                _formStep = 0;
                              }),
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child:
                          _formStep < _formSteps.length - 1
                              ? _PBtn(
                                label: 'Continue',
                                icon: Icons.arrow_forward_rounded,
                                isLoading: false,
                                onTap: () => _goFormStep(_formStep + 1),
                              )
                              : _PBtn(
                                label:
                                    _isEditing
                                        ? 'Update Product'
                                        : 'Save Product',
                                icon: Icons.check_rounded,
                                isLoading: _submitting,
                                onTap: _submitting ? null : _submitForm,
                              ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Live Preview Card ───────────────────────────────────────────────────────
  // Shows a quick preview of the product being created — display name, qty &
  // unit, and price — updating live as the person fills in the fields below.
  // Small rounded pill used to surface a fact (qty, area, type…) inside the
  // preview card so the person can scan what's filled in at a glance.
  Widget _buildPreviewCard() {
    final displayName = _displayNameCtrl.text.trim();
    final productName = _nameCtrl.text.trim();
    final name =
        displayName.isNotEmpty
            ? displayName
            : (productName.isNotEmpty ? productName : 'Your product name');
    final hasName = displayName.isNotEmpty || productName.isNotEmpty;

    final qty = _qtyCtrl.text.trim();
    final unit = _unitName ?? '';
    final hasQty = qty.isNotEmpty && unit.isNotEmpty;

    // Price · Regular (spu) = Nativer price with MRP struck through.
    // Deal (offer) = Offer price with MRP struck through. Anything else
    // (no price set yet) just shows a muted placeholder.
    double? price;
    double? struckPrice;
    Color priceColor = _aSub;
    if (_priceUpdateType == 'spu') {
      price = double.tryParse(_nativerPrice);
      struckPrice = double.tryParse(_marketPrice);
      priceColor = _aPrimary;
    } else if (_priceUpdateType == 'offer') {
      price = double.tryParse(_offerPriceVal);
      struckPrice = double.tryParse(_mrpPrice);
      priceColor = _aSuccess;
    }
    final hasPrice = price != null && price > 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: _aPrimary.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _aPrimary.withOpacity(0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Name + qty/unit
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: hasName ? _aInk : _aSub.withOpacity(0.6),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hasQty ? '$qty $unit' : 'Qty · Unit',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: hasQty ? _aSub : _aSub.withOpacity(0.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Price
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                hasPrice ? '₹${price!.toStringAsFixed(2)}' : '₹ —',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: hasPrice ? priceColor : _aSub.withOpacity(0.6),
                  letterSpacing: -0.3,
                  height: 1,
                ),
              ),
              if (struckPrice != null && struckPrice > 0) ...[
                const SizedBox(height: 2),
                Text(
                  '₹${struckPrice.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: _aSub,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ─── Step 0: Product Info ──────────────────────────────────────────────────
  Widget _buildProductStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Group 1 — Product Name + Display Name
        _fCard(
          important: true,
          children: [
            _sField(
              ctrl: _nameCtrl,
              label: 'Product Name',
              required: true,
              icon: Icons.inventory_2_outlined,
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
            _fDiv(),
            _sField(
              ctrl: _displayNameCtrl,
              label: 'Display Name',
              required: true,
              icon: Icons.label_outline_rounded,
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Group 2 — Product Qty + Product Unit
        _fCard(
          important: true,
          children: [
            // Row: Product Qty + Product Unit
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _sField(
                    ctrl: _qtyCtrl,
                    label: 'Product Qty',
                    required: true,
                    icon: Icons.scale_outlined,
                    emphasize: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    onChanged: (_) => _calculateQsQty(),
                    validator: (v) {
                      final val = double.tryParse(v?.trim() ?? '');
                      if (val == null || val <= 0) return 'Invalid qty';
                      return null;
                    },
                  ),
                ),
                SizedBox(width: 14),
                Expanded(
                  flex: 2,
                  child: GestureDetector(
                    onTap: _pickUnit,
                    child: AbsorbPointer(
                      child: _sField(
                        ctrl: TextEditingController(text: _unitName ?? ''),
                        label: 'Product Unit',
                        required: true,
                        icon: Icons.straighten_rounded,
                        suffix: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: _aSub,
                        ),
                        validator: (_) => _unitId == null ? 'Select' : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            _fDiv(),
            // Row: QS Qty + QS Product Unit (both auto-filled, read-only)
            // Uses the same 3:2 flex split as the Product Qty / Product Unit
            // row above so both boxes line up in one clean column instead of
            // drifting out of alignment (this row previously split 1:1).
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _sField(
                    ctrl: _qsQtyCtrl,
                    label: 'QS Qty (auto)',
                    readOnly: true,
                    icon: Icons.calculate_outlined,
                  ),
                ),
                SizedBox(width: 14),
                Expanded(
                  flex: 2,
                  child: _sField(
                    ctrl: TextEditingController(
                      text: _selectedQSProduct?.unit ?? '',
                    ),
                    label: 'QS Unit',
                    readOnly: true,
                    icon: Icons.straighten_rounded,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Group 3 — Area & Pre-order
        _fCard(
          important: true,
          children: [
            // Area — full list picker, no typing/autocomplete
            GestureDetector(
              onTap: _pickArea,
              child: AbsorbPointer(
                child: _sField(
                  ctrl: TextEditingController(text: _areaName ?? ''),
                  label: 'Area',
                  required: true,
                  icon: Icons.place_outlined,
                  suffix: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: _aSub,
                  ),
                  validator: (_) => _areaId == null ? 'Select an area' : null,
                ),
              ),
            ),
            _fDiv(),
            // Preorder toggle — given its own bordered card (same border
            // treatment as the "Type" card in the Pricing tab) so it reads
            // as a distinct field instead of a plain row floating under Area.
            _toggleCard(
              icon: Icons.timer_outlined,
              title: 'Pre-order',
              value: _preorder,
              onChanged: (v) => setState(() => _preorder = v),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Group 4 — Tamil Name, then Alias Name (each on its own full-width
        // row, stacked, instead of squeezed side by side).
        _sField(
          ctrl: _tamilNameCtrl,
          label: 'Tamil Name',
          icon: Icons.translate_rounded,
        ),
        const SizedBox(height: 12),
        _sField(
          ctrl: _aliasNameCtrl,
          label: 'Alias Name',
          icon: Icons.short_text_rounded,
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Row(
            children: [
              const Text(
                'Description',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _aInk,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '(optional)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _aSub.withOpacity(0.8),
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
          ),
          child: TextFormField(
            controller: _descriptionCtrl,
            maxLines: 3,
            style: const TextStyle(
              fontSize: 15,
              color: _aGray,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText: 'Add any additional notes…',
              hintStyle: TextStyle(fontSize: 14, color: _aSub.withOpacity(0.6)),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildIconPicker(),
      ],
    );
  }

  // ─── Product Icon picker (Tab 1) ────────────────────────────────────────
  // Frontend-only: picking an image here just stages the bytes in
  // _iconBytes. The actual upload happens in _submitForm() — right after
  // create succeeds (using the new product_id) or in parallel with the
  // update call when editing.
  Widget _buildIconPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Row(
            children: [
              const Text(
                'Product Icon',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _aInk,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '(optional)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _aSub.withOpacity(0.8),
                ),
              ),
            ],
          ),
        ),
        GestureDetector(
          onTap: _pickIcon,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F6FA),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _aBorder),
                  ),
                  child:
                      _iconBytes != null
                          ? Image.memory(_iconBytes!, fit: BoxFit.cover)
                          : (_isEditing
                              ? ProductIcon(
                                productId: _editingProductId,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                              )
                              : Icon(
                                Icons.image_outlined,
                                color: _aSub,
                                size: 26,
                              )),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _iconBytes != null
                            ? 'New icon selected'
                            : (_isEditing
                                ? 'Tap to change icon'
                                : 'Tap to add an icon'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _aInk,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _iconBytes != null
                            ? (_isEditing
                                ? 'Will be updated when you save changes'
                                : 'Will be uploaded once the product is added')
                            : 'PNG or JPG, square image works best',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _aSub.withOpacity(0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_iconBytes != null)
                  IconButton(
                    onPressed: _clearPickedIcon,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _aSub,
                    ),
                    tooltip: 'Remove selected icon',
                  )
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    color: _aSub.withOpacity(0.6),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ─── Step 1: Pricing ────────────────────────────────────────────────────────
  Widget _buildPricingStep(bool isAdmin) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Type — Regular / Live / Nativer, default Regular.
        _radioGroupLabel('Type'),
        _radioGroupCard(
          title: 'Type',
          options: const [
            MapEntry('Regular', 'Regular'),
            MapEntry('Live', 'Live'),
            MapEntry('Nativer', 'Nativer'),
          ],
          groupValue: _type,
          onChanged: (v) => setState(() => _type = v),
        ),
        const SizedBox(height: 16),

        // Price type selector — Regular / Deal / No Price, default Regular.
        if (isAdmin) ...[
          _radioGroupLabel('Price Type'),
          _radioGroupCard(
            title: 'Price Type',
            options: const [
              MapEntry('spu', 'Regular'),
              MapEntry('offer', 'Deal'),
              MapEntry('No', 'No Price'),
            ],
            groupValue: _priceUpdateType,
            colors: const {'spu': _aPrimary, 'offer': _aSuccess, 'No': _aInk},
            onChanged: (v) => setState(() => _priceUpdateType = v),
          ),
          const SizedBox(height: 16),
        ],

        // SPU fields
        if (_priceUpdateType == 'spu') ...[
          _fCard(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _sField(
                      ctrl: _nativerPriceCtrl,
                      label: 'Nativer Price',
                      required: true,
                      icon: Icons.local_offer_outlined,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator:
                          (v) =>
                              (double.tryParse(v ?? '') ?? 0) <= 0
                                  ? 'Required'
                                  : null,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _sField(
                      ctrl: _marketPriceCtrl,
                      label: 'MRP',
                      required: true,
                      icon: Icons.trending_up_rounded,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator:
                          (v) =>
                              (double.tryParse(v ?? '') ?? 0) <= 0
                                  ? 'Required'
                                  : null,
                    ),
                  ),
                ],
              ),
              _fDiv(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _dateField(
                      _spuFromDate,
                      (v) => _spuFromDate = v,
                      'Valid From',
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _spuToDate,
                      (v) => _spuToDate = v,
                      'Valid To',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],

        // Offer fields
        if (_priceUpdateType == 'offer') ...[
          _fCard(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _sField(
                      ctrl: _offerPriceCtrl,
                      label: 'Offer Price',
                      required: true,
                      icon: Icons.local_offer_outlined,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (v) {
                        final val = double.tryParse(v ?? '') ?? 0;
                        if (val <= 0) return 'Required';
                        final mrp = double.tryParse(_mrpPrice) ?? 0;
                        if (val >= mrp) return 'Must be < MRP';
                        return null;
                      },
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _sField(
                      ctrl: _mrpPriceCtrl,
                      label: 'MRP',
                      required: true,
                      icon: Icons.receipt_long_outlined,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator:
                          (v) =>
                              (double.tryParse(v ?? '') ?? 0) <= 0
                                  ? 'Required'
                                  : null,
                    ),
                  ),
                ],
              ),
              _fDiv(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _sField(
                      ctrl: _discountPriceCtrl,
                      label: 'Discount',
                      readOnly: true,
                      icon: Icons.discount_outlined,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _sField(
                      ctrl: _discountPercentageCtrl,
                      label: 'Discount %',
                      readOnly: true,
                      icon: Icons.percent_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── Offer validity window ────────────────────────────────────────
          _fCard(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _timeField(
                      _startTime,
                      (v) => setState(() => _startTime = v),
                      'Offer Start Time',
                      required: true,
                      accentColor: _aSuccess,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _startDate,
                      (v) => setState(() => _startDate = v),
                      'Offer Start Date',
                      accentColor: _aSuccess,
                    ),
                  ),
                ],
              ),
              _fDiv(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _timeField(
                      _endTime,
                      (v) => setState(() => _endTime = v),
                      'Offer End Time',
                      required: true,
                      accentColor: _aDanger,
                    ),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: _dateField(
                      _endDate,
                      (v) => setState(() => _endDate = v),
                      'Offer End Date',
                      accentColor: _aDanger,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],

        if (_priceUpdateType == 'No')
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _aSub.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Center(
              child: Text(
                'No price will be set. You can update pricing later.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _aSub,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ─── Form Helpers ────────────────────────────────────────────────────────────

  void _calculateOfferDiscount() {
    final mrp = double.tryParse(_mrpPrice) ?? 0;
    final offer = double.tryParse(_offerPriceVal) ?? 0;
    if (mrp > 0 && offer > 0 && offer < mrp) {
      final discount = mrp - offer;
      final pct = (discount / mrp) * 100;
      setState(() {
        _discountPrice = discount.toStringAsFixed(2);
        _discountPercentage = pct.toStringAsFixed(2);
      });
    } else {
      setState(() {
        _discountPrice = '';
        _discountPercentage = '';
      });
    }
    _discountPriceCtrl.text = _discountPrice;
    _discountPercentageCtrl.text = _discountPercentage;
  }

  // ── Offer validity summary (live, human-readable readout) ────────────────
  DateTime? _combineDateTime(String date, String time) {
    try {
      final d = DateFormat('yyyy-MM-dd').parseStrict(date);
      final parts = time.split(':');
      final h = int.tryParse(parts.isNotEmpty ? parts[0] : '0') ?? 0;
      final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
      final s = int.tryParse(parts.length > 2 ? parts[2] : '0') ?? 0;
      return DateTime(d.year, d.month, d.day, h, m, s);
    } catch (_) {
      return null;
    }
  }

  // ── Date / Time picker helpers ────────────────────────────────────────────
  Future<void> _pickDate(
    String current,
    void Function(String) onChanged,
  ) async {
    DateTime initial;
    try {
      initial = DateFormat('yyyy-MM-dd').parseStrict(current);
    } catch (_) {
      initial = DateTime.now();
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _aPrimary),
            ),
            child: child!,
          ),
    );
    if (picked != null) {
      onChanged(DateFormat('yyyy-MM-dd').format(picked));
    }
  }

  Future<void> _pickTime(
    String current,
    void Function(String) onChanged,
  ) async {
    final parts = current.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.isNotEmpty ? parts[0] : '0') ?? 0,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _aPrimary),
            ),
            child: child!,
          ),
    );
    if (picked != null) {
      final h = picked.hour.toString().padLeft(2, '0');
      final m = picked.minute.toString().padLeft(2, '0');
      onChanged('$h:$m:00');
    }
  }

  // Stored value stays 'yyyy-MM-dd' (used for API calls and internal
  // parsing), but shown to the user as 'dd-MM-yyyy'.
  String _displayDate(String stored) {
    if (stored.isEmpty) return '';
    try {
      final d = DateFormat('yyyy-MM-dd').parseStrict(stored);
      return DateFormat('dd-MM-yyyy').format(d);
    } catch (_) {
      return stored;
    }
  }

  Widget _dateField(
    String value,
    void Function(String) onChanged,
    String label, {
    Color accentColor = _aPrimary,
  }) {
    return GestureDetector(
      onTap: () => _pickDate(value, onChanged),
      child: AbsorbPointer(
        child: _sField(
          ctrl: TextEditingController(text: _displayDate(value)),
          label: label,
          required: true,
          icon: Icons.calendar_today_outlined,
          suffix: Icon(
            Icons.calendar_month_rounded,
            size: 18,
            color: accentColor,
          ),
          keyboardType: TextInputType.datetime,
        ),
      ),
    );
  }

  Widget _timeField(
    String value,
    void Function(String) onChanged,
    String label, {
    bool required = false,
    Color accentColor = _aPrimary,
  }) {
    return GestureDetector(
      onTap: () => _pickTime(value, onChanged),
      child: AbsorbPointer(
        child: _sField(
          ctrl: TextEditingController(text: value),
          label: label,
          required: required,
          icon: Icons.access_time_rounded,
          suffix: Icon(Icons.access_time_rounded, size: 18, color: accentColor),
          keyboardType: TextInputType.datetime,
        ),
      ),
    );
  }

  // ── Field builder helpers ─────────────────────────────────────────────────
  // Compact radio button + label, used for the Type and Source Type
  // fields (replaces the old dropdowns with real radio buttons).
  Widget _radioOption({
    required String value,
    required String label,
    required String groupValue,
    required void Function(String) onChanged,
    Color activeColor = _aPrimary,
  }) {
    final selected = value == groupValue;
    return GestureDetector(
      onTap: () => onChanged(value),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(right: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 30,
              height: 30,
              child: Radio<String>(
                value: value,
                groupValue: groupValue,
                onChanged: (v) => onChanged(v!),
                activeColor: activeColor,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? activeColor : _aInk,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Bordered radio-group card: small uppercase gray title top-left, then a
  // row of radio options underneath — matches the reference "PRICE TYPE"
  // card look (bordered white box, options spread evenly in one row).
  Widget _radioGroupCard({
    required String title,
    required List<MapEntry<String, String>> options,
    required String groupValue,
    required void Function(String) onChanged,
    Map<String, Color>? colors,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      child: Row(
        children:
            options
                .map(
                  (e) => Expanded(
                    child: _radioOption(
                      value: e.key,
                      label: e.value,
                      groupValue: groupValue,
                      activeColor: colors?[e.key] ?? _aPrimary,
                      onChanged: onChanged,
                    ),
                  ),
                )
                .toList(),
      ),
    );
  }

  // Bordered card for a single title + toggle field (e.g. "Pre-order").
  // Uses the exact same box treatment as _radioGroupCard (white fill,
  // 14px radius, 1.2px border in _aBorder-ish gray) so it reads as the
  // same family of "field card" as the Type / Price Type selectors —
  // but here the title and the Switch both live inside the one card
  // instead of the title sitting outside as a separate label.
  Widget _toggleCard({
    required IconData icon,
    required String title,
    required bool value,
    required void Function(bool) onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3E7EF), width: 1.2),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: _aSub),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                color: _aInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Switch(value: value, onChanged: onChanged, activeColor: _aPrimary),
        ],
      ),
    );
  }

  // Label that sits above a radio-group card (outside the bordered box),
  // styled the same as a regular field label so it reads consistently
  // with the rest of the form. Defaults to required=true since both call
  // sites (Type, Price Type) are mandatory selections — always has a value,
  // never skippable — so they get the same red "*" as required text fields.
  Widget _radioGroupLabel(String title, {bool required = true}) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 7),
    child: Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: _aInk,
            letterSpacing: -0.1,
          ),
        ),
        if (required) ...[
          const SizedBox(width: 2),
          const Text(
            '*',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _aDanger,
            ),
          ),
        ],
      ],
    ),
  );

  // Plain field group — no box, no border, no highlight. Fields just sit
  // in a column with breathing room between them so the form reads as one
  // open, spacious sheet rather than a stack of separate cards.
  // `important` is kept as a no-op parameter so existing call sites don't
  // need to change, but it no longer changes the visual style.
  Widget _fCard({required List<Widget> children, bool important = false}) =>
      Column(children: children);

  // Spacing between two fields that used to be separated by a hairline
  // divider inside a card. Now that fields aren't grouped in a box, this is
  // just breathing room.
  Widget _fDiv() => const SizedBox(height: 10);

  Widget _sField({
    required TextEditingController ctrl,
    required String label,
    bool required = false,
    required IconData icon,
    Widget? suffix,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    bool readOnly = false,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
    // Kept for call-site compatibility; no longer changes size — every
    // field now renders at the same uniform size, per the reference design.
    bool emphasize = false,
  }) {
    // Required fields get darker, bolder typed text so the eye can tell
    // at a glance which fields are mandatory just from how the value
    // looks once filled in. Optional fields use a visibly lighter tone.
    final Color typedColor = readOnly ? _aSub : (required ? _aInk : _aGray);
    final FontWeight typedWeight = required ? FontWeight.w600 : FontWeight.w500;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Label sits above the box (not floating inside it), matching the
        // reference design. Required fields get a small red "*" right after
        // the label; optional fields get a small gray "(optional)" tag
        // instead — so required-ness is visible above the box, at a glance.
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _aInk,
                  letterSpacing: -0.1,
                ),
              ),
              if (required) ...[
                const SizedBox(width: 2),
                const Text(
                  '*',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _aDanger,
                  ),
                ),
              ],
              if (!required && !readOnly) ...[
                const SizedBox(width: 4),
                Text(
                  '(optional)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _aSub.withOpacity(0.8),
                  ),
                ),
              ],
            ],
          ),
        ),
        TextFormField(
          controller: ctrl,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          readOnly: readOnly,
          onChanged: onChanged,
          style: TextStyle(
            fontSize: 15,
            color: typedColor,
            fontWeight: typedWeight,
          ),
          validator: validator,
          decoration: InputDecoration(
            hintText: label,
            hintStyle: TextStyle(
              fontSize: 14,
              color: _aSub.withOpacity(0.6),
              fontWeight: FontWeight.w500,
            ),
            // No leading icon — every field is a clean, uniform box like
            // the reference (Title / Email / Password / Website...).
            suffixIcon:
                suffix != null
                    ? Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: suffix,
                    )
                    : null,
            suffixIconConstraints: const BoxConstraints(
              minWidth: 0,
              minHeight: 0,
            ),
            // Every field carries the exact same box: same fill, border,
            // radius, and padding, so nothing looks bigger or smaller than
            // anything else on the form.
            filled: true,
            fillColor: readOnly ? const Color(0xFFF5F6FA) : Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: Color(0xFFE3E7EF),
                width: 1.2,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: Color(0xFFE3E7EF),
                width: 1.2,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _aPrimary, width: 1.6),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _aDanger, width: 1.4),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _aDanger, width: 1.6),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            errorStyle: const TextStyle(fontSize: 10.5, height: 0.9),
          ),
        ),
      ],
    );
  }
}

// ─── Price History Sheet ────────────────────────────────────────────────────
// Bottom sheet for get_product_price_history — three tabs (Purchase /
// Regular / Deal), each a bordered, horizontally-scrollable table. Fetches
// once in initState so dragging the sheet never re-triggers the API call.
class _PriceHistorySheet extends StatefulWidget {
  final ApiService api;
  final String productId;
  final String productLabel;

  const _PriceHistorySheet({
    required this.api,
    required this.productId,
    required this.productLabel,
  });

  @override
  State<_PriceHistorySheet> createState() => _PriceHistorySheetState();
}

class _PriceHistorySheetState extends State<_PriceHistorySheet> {
  bool _loading = true;
  String? _error;
  List<PurchaseHistoryEntry> _purchases = [];
  List<SpuPrice> _regular = [];
  List<OfferPrice> _deals = [];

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
        if (mounted) {
          setState(() {
            _purchases = purchaseRecords;
            _regular = spuRecords;
            _deals = offerRecords;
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

  @override
  Widget build(BuildContext context) {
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

  // ── Empty / date helpers ─────────────────────────────────────────────────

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

  // ── Table builders — one per tab, per the exact columns requested ──────

  Widget _purchaseTable() {
    if (_purchases.isEmpty) return _emptyState('purchase');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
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
      padding: const EdgeInsets.all(16),
      child: _historyTable(
        columns: const ['From Date', 'To Date', 'MRP', 'Nat Price'],
        widths: const [82, 82, 62, 70],
        rows:
            _regular
                .map(
                  (r) => [
                    _fmtDate(r.fromDate),
                    _fmtDate(r.toDate),
                    '₹${r.marketPrice.toStringAsFixed(2)}',
                    '₹${r.nativerPrice.toStringAsFixed(2)}',
                  ],
                )
                .toList(),
      ),
    );
  }

  Widget _dealTable() {
    if (_deals.isEmpty) return _emptyState('deal');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: _historyTable(
        columns: const ['Start', 'End', 'MRP', 'Offer'],
        widths: const [100, 100, 75, 85],
        rows:
            _deals
                .map(
                  (r) => [
                    '${_fmtDate(r.fromDate)}\n${_fmtTime12(r.fromTime)}',
                    '${_fmtDate(r.toDate)}\n${_fmtTime12(r.toTime)}',
                    '₹${r.mrpPrice.toStringAsFixed(2)}',
                    '₹${r.offerPrice.toStringAsFixed(2)}',
                  ],
                )
                .toList(),
      ),
    );
  }

  // Renders a table cell's text, same as a plain Text() would, except that
  // if the value starts with the rupee sign ("₹123.00"), the symbol is
  // rendered smaller and lighter than the amount next to it so the number
  // reads as the primary value and the currency mark stays a quiet prefix.
  Widget _historyCellText(String text, {required TextStyle style}) {
    if (!text.startsWith('₹')) {
      return Text(
        text,
        maxLines: 2,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '₹ ',
            style: style.copyWith(
              fontWeight: FontWeight.w500,
              color: style.color?.withOpacity(0.55),
            ),
          ),
          TextSpan(text: text.substring(1), style: style),
        ],
      ),
      maxLines: 2,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
  }

  // Shared table look: light gray header row, bordered box, hairline row
  // dividers — matches this screen's card/border styling instead of
  // Flutter's default Material DataTable chrome.
  //
  // Sizing: `widths` are the *minimum* per-column widths. If the sheet is
  // wide enough to fit them all, columns are scaled up proportionally to
  // fill the available width (so Purchase's 4 narrow columns don't leave
  // a dead gap on the right). Only on a screen too narrow for the minimum
  // widths does the table fall back to fixed widths inside a horizontal
  // scroll. Cell text uses softWrap: false so explicit "\n" (used by the
  // Deal tab for date + time) still breaks onto two lines, but a single
  // date like "04 Jun 2026" never auto-wraps into an uneven second line —
  // it ellipsizes instead if it truly doesn't fit.
  Widget _historyTable({
    required List<String> columns,
    required List<double> widths,
    required List<List<String>> rows,
  }) {
    const borderWidth = 1.0;
    final rawSum = widths.fold<double>(0, (a, b) => a + b);
    // Border.all() defaults to a 1px side, and Container auto-applies
    // that border width as inner padding to keep children clear of the
    // border — so a Row sized to exactly the box width gets squeezed by
    // 2px (1px per side) and overflows. Account for it here.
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

// ─── Button helpers ───────────────────────────────────────────────────────────
class _OBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  const _OBtn({required this.label, required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE0E4EF), width: 1.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: _aSub),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _aInk,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isLoading;
  final VoidCallback? onTap;
  const _PBtn({
    required this.label,
    required this.icon,
    required this.isLoading,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 48,
      decoration: BoxDecoration(
        gradient:
            onTap == null
                ? null
                : const LinearGradient(
                  colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
        color: onTap == null ? _aGrayLight : null,
        borderRadius: BorderRadius.circular(14),
        boxShadow:
            onTap == null
                ? []
                : [
                  BoxShadow(
                    color: _aPrimary.withOpacity(0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
      ),
      child:
          isLoading
              ? const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              )
              : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: onTap == null ? _aSub : Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    icon,
                    size: 16,
                    color: onTap == null ? _aSub : Colors.white,
                  ),
                ],
              ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BANNER MANAGEMENT — ported from SubProductsScreen.dart (same UI/behavior).
// Triggered from the "Banner Manage" icon button on each existing-product
// card. Lets the admin view the currently-active Regular/Offer banner for
// that product, or upload a new one for whichever price type is active.
// ─────────────────────────────────────────────────────────────────────────────

// BANNER IMAGE WIDGET — mirrors _PackingImage / BannerManagementScreen
// pattern. The filename is always passed in by the caller (_BannerPage).
// _buildUrl() is synchronous — sets _url immediately in initState so
// Image.network fires on the very first build. Only _failed state exists,
// set from errorBuilder when the proxy 404s.
class _BannerImage extends StatefulWidget {
  final String
  filename; // e.g. "SPU_008305_3.png" — from getBannerById response
  final double? width;
  final double? height;
  final BoxFit fit;

  const _BannerImage({
    required this.filename,
    this.width,
    this.height = 180,
    this.fit = BoxFit.contain,
  });

  @override
  State<_BannerImage> createState() => _BannerImageState();
}

class _BannerImageState extends State<_BannerImage> {
  bool _failed = false;
  late String _url;

  @override
  void initState() {
    super.initState();
    _buildUrl(); // synchronous — no async, no setState needed
  }

  @override
  void didUpdateWidget(_BannerImage old) {
    super.didUpdateWidget(old);
    if (old.filename != widget.filename) {
      _failed = false;
      _buildUrl();
    }
  }

  void _buildUrl() {
    _url = ApiService.bannerImageProxyUrl(widget.filename);
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _placeholder('Failed to load banner');

    return Image.network(
      _url,
      key: ValueKey(_url),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _failed = true);
        });
        return _placeholder('Failed to load banner');
      },
      loadingBuilder: (_, child, event) {
        if (event == null) return child;
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: const Center(
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: _aPrimary,
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder(String msg) => Container(
    width: widget.width,
    height: widget.height,
    decoration: BoxDecoration(
      color: _aBg,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _aBorder),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.image_not_supported_outlined, size: 32, color: _aSub),
        const SizedBox(height: 6),
        Text(msg, style: const TextStyle(fontSize: 12, color: _aSub)),
      ],
    ),
  );
}

// Single banner-fetching page (used inline in the upload dialog) —
// independently fetches/loads the banner for its own type ('spu' or
// 'offer').
class _BannerPage extends StatefulWidget {
  final String type; // 'spu' or 'offer'
  final String rawId; // spu_id or offer_id (may be empty)

  const _BannerPage({
    required this.type,
    required this.rawId,
    required ValueKey<String> key,
  });

  @override
  State<_BannerPage> createState() => _BannerPageState();
}

class _BannerPageState extends State<_BannerPage> {
  // null = loading, true = found, false = not found / error
  bool? _found;
  String? _errorMsg;
  String? _filename;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (widget.rawId.isEmpty) {
      if (mounted) setState(() => _found = false);
      return;
    }
    try {
      final result = await ApiService().getBannerById(
        type: widget.type,
        id: widget.rawId,
      );
      if (mounted) {
        final fn = (result?['filename'] as String? ?? '').trim();
        setState(() {
          _found = fn.isNotEmpty;
          _filename = fn.isNotEmpty ? fn : null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _found = false;
          _errorMsg = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.type == 'spu' ? 'Regular' : 'Offer';

    if (_found == null) {
      // Loading
      return const SizedBox(
        height: 220,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(strokeWidth: 2, color: _aPrimary),
              SizedBox(height: 12),
              Text(
                'Loading banner…',
                style: TextStyle(fontSize: 12, color: _aSub),
              ),
            ],
          ),
        ),
      );
    }

    if (_found == false) {
      // Not found / error / no active id for this type
      return Container(
        height: 220,
        width: double.infinity,
        decoration: BoxDecoration(
          color: _aBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _aBorder),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: 36,
              color: _aSub.withOpacity(0.5),
            ),
            const SizedBox(height: 8),
            Text(
              widget.rawId.isEmpty
                  ? 'No active $label banner for this product'
                  : (_errorMsg ?? 'No $label banner uploaded yet'),
              style: const TextStyle(fontSize: 12, color: _aSub),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    // Found — _filename is guaranteed non-null here.
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: _BannerImage(
        filename: _filename!,
        height: 220,
        fit: BoxFit.contain,
      ),
    );
  }
}

// BANNER UPLOAD DIALOG — mirrors SubProductsScreen's _BannerUploadDialog
// exactly. Shows:
//   • SPU / Offer type selector (radio — disabled if only one type exists)
//   • Active price info row (date range + price + id)
//   • Image picker with inline preview (name / size / dimensions)
//   • Upload button with spinner
class _BannerUploadDialog extends StatefulWidget {
  final ExistingProduct product;
  final VoidCallback onSuccess;

  const _BannerUploadDialog({required this.product, required this.onSuccess});

  @override
  State<_BannerUploadDialog> createState() => _BannerUploadDialogState();
}

class _BannerUploadDialogState extends State<_BannerUploadDialog> {
  // 'spu' or 'offer'
  late String _bannerType;

  // Direction for the slide transition when switching banner type.
  // true  = new content slides in from the right (Regular → Offer)
  // false = new content slides in from the left  (Offer → Regular)
  bool _slideForward = true;

  // Picked file
  XFile? _pickedFile;
  Uint8List? _pickedBytes;
  String? _pickedName;
  String? _pickedSize;
  String? _pickedDims;

  bool _uploading = false;
  String? _feedbackError;
  String? _feedbackSuccess;

  // When true, the picker area shows the existing/current banner for the
  // selected type instead of the "choose image" / preview UI.
  bool _viewingExisting = false;

  // ── Switch banner type with a directional slide ──────────────────────
  void _switchBannerType(String newType) {
    if (newType == _bannerType) return;
    setState(() {
      // 'spu' (Regular) is the left-hand chip, 'offer' is the right-hand chip.
      _slideForward = newType == 'offer';
      _bannerType = newType;
    });
  }

  @override
  void initState() {
    super.initState();
    // default to whichever type is available; SPU takes priority
    final hasSpu =
        widget.product.spuPrice != null &&
        widget.product.spuPrice!.spuId.isNotEmpty;
    _bannerType = hasSpu ? 'spu' : 'offer';
  }

  // ── Helpers ───────────────────────────────────────────────────────────
  bool get _hasSpu =>
      widget.product.spuPrice != null &&
      widget.product.spuPrice!.spuId.isNotEmpty;
  bool get _hasOffer =>
      widget.product.offerPrice != null &&
      widget.product.offerPrice!.offerId.isNotEmpty;

  String get _activeId {
    if (_bannerType == 'spu') return widget.product.spuPrice?.spuId ?? '';
    return widget.product.offerPrice?.offerId ?? '';
  }

  String _fmt(String d) {
    // YYYY-MM-DD → DD/MM/YYYY
    if (d.length < 10) return d;
    return '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
  }

  // ── Image picker ─────────────────────────────────────────────────────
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

    // Decode image to get dimensions
    String dims = '';
    try {
      final codec = await instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      dims = '${frame.image.width} × ${frame.image.height} px';
    } catch (_) {}

    setState(() {
      _pickedFile = file;
      _pickedBytes = bytes;
      _pickedName =
          file.name.length > 26
              ? '${file.name.substring(0, 23)}...'
              : file.name;
      _pickedSize = size;
      _pickedDims = dims;
    });
  }

  void _clearPick() {
    setState(() {
      _pickedFile = null;
      _pickedBytes = null;
      _pickedName = null;
      _pickedSize = null;
      _pickedDims = null;
    });
  }

  // ── View existing banner — shown inline in this same dialog ──────────
  void _viewExistingBanner() {
    if (_activeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No active ${_bannerType.toUpperCase()} available'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _viewingExisting = true);
  }

  // ── Back to upload mode from the existing-banner view ────────────────
  void _backToUpload() {
    setState(() => _viewingExisting = false);
  }

  // ── Upload ────────────────────────────────────────────────────────────
  Future<void> _upload() async {
    if (_pickedFile == null || _pickedBytes == null) {
      setState(() => _feedbackError = 'Please select an image to upload');
      return;
    }
    if (_activeId.isEmpty) {
      setState(
        () =>
            _feedbackError =
                'No active ${_bannerType.toUpperCase()} available for this product',
      );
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

      await ApiService().uploadProductBanner(
        productId: widget.product.id,
        type: _bannerType,
        id: _activeId,
        imageBytes: _pickedBytes!,
        fileName: fileName,
      );

      setState(() => _feedbackSuccess = 'Banner uploaded successfully!');
      await Future.delayed(const Duration(milliseconds: 900));

      if (mounted) {
        Navigator.pop(context);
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

  // ── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ───────────────────────────────────────────────
              Row(
                children: [
                  const Icon(Icons.image_outlined, color: _aPrimary, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Upload Banner',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _aInk,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _uploading ? null : () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: _aSub,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                widget.product.displayName.isNotEmpty
                    ? widget.product.displayName
                    : widget.product.name,
                style: const TextStyle(
                  fontSize: 12,
                  color: _aSub,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 14),

              // ── Banner type selector ──────────────────────────────────
              const Text(
                'Select Banner Type',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _aInk,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _TypeRadio(
                    label: 'Regular',
                    icon: Icons.local_offer_outlined,
                    iconColor: _aPrimary,
                    value: 'spu',
                    groupValue: _bannerType,
                    enabled: _hasSpu,
                    onChanged: _uploading ? null : (v) => _switchBannerType(v),
                  ),
                  const SizedBox(width: 10),
                  _TypeRadio(
                    label: 'Offer',
                    icon: Icons.local_fire_department_outlined,
                    iconColor: _aDanger,
                    value: 'offer',
                    groupValue: _bannerType,
                    enabled: _hasOffer,
                    onChanged: _uploading ? null : (v) => _switchBannerType(v),
                  ),
                  const SizedBox(width: 10),
                  // ── View existing banner for the selected type ─────────
                  Tooltip(
                    message: 'View',
                    child: GestureDetector(
                      onTap: _uploading ? null : _viewExistingBanner,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: _aInfo.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _aInfo.withOpacity(0.30)),
                        ),
                        child: Icon(
                          Icons.visibility_outlined,
                          size: 17,
                          color: _uploading ? _aSub : _aInfo,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ── Sliding content: active price info + image picker ─────
              // Switching between Regular/Offer slides this whole block
              // horizontally instead of snapping instantly.
              ClipRect(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    final offsetAnim = Tween<Offset>(
                      begin: Offset(_slideForward ? 1.0 : -1.0, 0),
                      end: Offset.zero,
                    ).animate(animation);
                    return ClipRect(
                      child: SlideTransition(
                        position: offsetAnim,
                        child: child,
                      ),
                    );
                  },
                  layoutBuilder:
                      (currentChild, previousChildren) => Stack(
                        alignment: Alignment.topLeft,
                        children: [
                          ...previousChildren,
                          if (currentChild != null) currentChild,
                        ],
                      ),
                  child: Column(
                    key: ValueKey('$_bannerType-$_viewingExisting'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Active price info ─────────────────────────────
                      _ActivePriceInfo(
                        type: _bannerType,
                        spu: widget.product.spuPrice,
                        offer: widget.product.offerPrice,
                        fmt: _fmt,
                      ),
                      const SizedBox(height: 14),

                      if (_viewingExisting) ...[
                        // ── Current banner (inline view) ────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Current Banner',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _aInk,
                              ),
                            ),
                            GestureDetector(
                              onTap: _backToUpload,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(vertical: 2),
                                child: Text(
                                  'Upload new',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _aPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: _BannerPage(
                            key: ValueKey(_bannerType),
                            type: _bannerType,
                            rawId: _activeId,
                          ),
                        ),
                      ] else ...[
                        // ── Image picker area ─────────────────────────────
                        const Text(
                          'Choose Banner Image',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _aInk,
                          ),
                        ),
                        const SizedBox(height: 8),

                        if (_pickedBytes == null)
                          // Tap to pick
                          GestureDetector(
                            onTap: _uploading ? null : _pickImage,
                            child: Container(
                              height: 100,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5F6FA),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _aBorder,
                                  style: BorderStyle.solid,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: const [
                                  Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 32,
                                    color: _aSub,
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'Tap to select image',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: _aSub,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          // Inline preview box
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F6FA),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _aBorder),
                            ),
                            child: Column(
                              children: [
                                // Close button row
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        10,
                                        8,
                                        0,
                                        0,
                                      ),
                                      child: Text(
                                        'Preview',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: _aSub,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: _uploading ? null : _clearPick,
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: _aSub,
                                      ),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                    ),
                                  ],
                                ),
                                // Image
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
                                // Meta
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    10,
                                    6,
                                    10,
                                    10,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _pickedName ?? '',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: _aInk,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Text(
                                        _pickedSize ?? '',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: _aSub,
                                        ),
                                      ),
                                      if (_pickedDims != null &&
                                          _pickedDims!.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Text(
                                          _pickedDims!,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: _aSub,
                                          ),
                                        ),
                                      ],
                                    ],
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
              const SizedBox(height: 12),

              // ── Feedback ────────────────────────────────────────────
              if (_feedbackError != null)
                _BannerFeedbackBanner(message: _feedbackError!, isError: true),
              if (_feedbackSuccess != null)
                _BannerFeedbackBanner(
                  message: _feedbackSuccess!,
                  isError: false,
                ),
              if (_feedbackError != null || _feedbackSuccess != null)
                const SizedBox(height: 10),

              // ── Upload button ───────────────────────────────────────
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: _uploading ? null : _upload,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _aPrimary,
                    disabledBackgroundColor: _aPrimary.withOpacity(0.4),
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
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Type radio chip — used by the SPU/Offer selector in _BannerUploadDialog.
class _TypeRadio extends StatelessWidget {
  final String label, value, groupValue;
  final IconData icon;
  final Color iconColor;
  final bool enabled;
  final void Function(String)? onChanged;

  const _TypeRadio({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.groupValue,
    required this.enabled,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value == groupValue;
    final active = enabled && onChanged != null;
    return Expanded(
      child: GestureDetector(
        onTap: active ? () => onChanged!(value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color:
                !enabled
                    ? const Color(0xFFF5F6FA)
                    : selected
                    ? _aPrimary.withOpacity(0.08)
                    : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color:
                  !enabled
                      ? _aBorder
                      : selected
                      ? _aPrimary
                      : _aBorder,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 14, color: !enabled ? _aSub : iconColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: !enabled ? _aSub : _aInk,
                  ),
                ),
              ),
              if (!enabled)
                const Text('N/A', style: TextStyle(fontSize: 10, color: _aSub)),
            ],
          ),
        ),
      ),
    );
  }
}

// Active price info row — shown above the picker/preview in
// _BannerUploadDialog, summarizing the currently active Regular or Offer
// price for whichever type is selected.
class _ActivePriceInfo extends StatelessWidget {
  final String type;
  final SpuPrice? spu;
  final OfferPrice? offer;
  final String Function(String) fmt;

  const _ActivePriceInfo({
    required this.type,
    required this.spu,
    required this.offer,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    final hasSpu = spu != null && spu!.spuId.isNotEmpty;
    final hasOffer = offer != null && offer!.offerId.isNotEmpty;

    if (type == 'spu') {
      if (!hasSpu) {
        return _BannerInfoBox(
          label: 'SPU',
          text: 'No active SPU',
          color: _aSub,
          bgColor: const Color(0xFFF5F6FA),
        );
      }
      return _BannerInfoBox(
        label: 'SPU',
        text:
            '${fmt(spu!.fromDate)} → ${fmt(spu!.toDate)}  ·  ₹${spu!.nativerPrice.toStringAsFixed(2)}  (ID: ${spu!.spuId})',
        color: _aPrimary,
        bgColor: _aPrimary.withOpacity(0.06),
      );
    } else {
      if (!hasOffer) {
        return _BannerInfoBox(
          label: 'Offer',
          text: 'No active Offer',
          color: _aSub,
          bgColor: const Color(0xFFF5F6FA),
        );
      }
      return _BannerInfoBox(
        label: 'Offer',
        text:
            '${fmt(offer!.fromDate)} → ${fmt(offer!.toDate)}  ·  ₹${offer!.offerPrice.toStringAsFixed(2)}  (ID: ${offer!.offerId})',
        color: _aSuccess,
        bgColor: _aSuccess.withOpacity(0.06),
      );
    }
  }
}

class _BannerInfoBox extends StatelessWidget {
  final String label, text;
  final Color color, bgColor;
  const _BannerInfoBox({
    required this.label,
    required this.text,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withOpacity(0.25)),
    ),
    child: RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: '$label  ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          TextSpan(text: text, style: TextStyle(fontSize: 11, color: color)),
        ],
      ),
    ),
  );
}

// Feedback message banner — success/error strip shown inside
// _BannerUploadDialog after an upload attempt.
class _BannerFeedbackBanner extends StatelessWidget {
  final String message;
  final bool isError;
  const _BannerFeedbackBanner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final color = isError ? _aDanger : _aSuccess;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: color, fontSize: 11.5),
      ),
    );
  }
}
