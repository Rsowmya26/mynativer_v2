// lib/screens/package/edit_package_screen.dart
//
// Edit Package Screen — mirrors edit_package.php
// Diff-based update: only changed fields are sent to the API.
// Loads CategoryAvailableDays.json directly from assets (Method 1).
//
// UI is identical to add_package_screen.dart (cards, 3-column day boxes,
// searchable selects, modal, footer). A second tab "Icon & Banners" shows the
// package icon / banner using the SAME proxies as SubProductsScreen:
//   • icons  → up to 4 PNG slots; saved names come from `product_image`,
//              each pick is uploaded immediately (same as Edit Combo)
//   • banner → the package's SPU (product.pricing.spu_id, where the product
//              category is "Package", e.g. "SPU_008415") is used DIRECTLY as
//              the banner_name in ApiService.packageBannerImageProxyUrl(...) — no
//              GetBannerById.php round-trip.
// New images are picked here and uploaded when "Update Package" is tapped.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import '../Products/product_icon_slots.dart';
import '../Products/png_upload_guard.dart';
import 'add_package_screen.dart'
    show
        PkgProductDraft,
        getDaysForCategory,
        loadCategoryAvailableDaysOnce,
        validateDeliveryCount;

// ─────────────────────────────────────────────────────────────────────────────
// THEME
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
}

// One height for every single-line input / dropdown / date box
const double _kFieldH = 44;

const List<String> _kAllDays = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

// NOTE: `getDaysForCategory` and `loadCategoryAvailableDaysOnce` are imported
// from add_package_screen.dart (module-level functions there).

// A locally picked image waiting to be uploaded after the package is updated.
class _PickedImage {
  final Uint8List bytes;
  final String name;
  final String size;
  final String dims;
  const _PickedImage({
    required this.bytes,
    required this.name,
    required this.size,
    required this.dims,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class EditPackageScreen extends StatefulWidget {
  final Map<String, dynamic> packageData;
  final Map<String, dynamic> employee;
  const EditPackageScreen({
    super.key,
    required this.packageData,
    required this.employee,
  });

  @override
  State<EditPackageScreen> createState() => _EditPackageScreenState();
}

class _EditPackageScreenState extends State<EditPackageScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService();
  late final TabController _tabCtrl;

  String _employeeId = '';
  String _staffName = '';

  late String _packageId;
  late String _productId;
  String _spuId = '';

  final _pkgNameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _tamilNameCtrl = TextEditingController();
  final _aliasNameCtrl = TextEditingController();
  final _durationCtrl = TextEditingController();
  final _marketPriceCtrl = TextEditingController();
  final _nativerPriceCtrl = TextEditingController();
  final _productPriceLimitCtrl = TextEditingController();
  final _bufferCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();

  String _areaId = '';
  late DateTime _spuFromDate;
  late DateTime _spuToDate;
  bool _isInternalListing = false;
  bool _isAppListing = false;

  final List<PkgProductDraft> _products = [];
  final Map<String, Map<String, dynamic>> _originalProductsMap = {};
  Map<String, dynamic> _originalMainPkg = {};

  bool _saving = false;

  // Snapshot of the form taken right after it is populated. _save() compares
  // against it to know whether only an icon / banner was changed.
  String _initialSignature = '';
  bool _loading = true;

  // ── Server-side update errors ─────────────────────────────────────────
  // Per-product errors returned by update_package, keyed by product_id so
  // editing that product again automatically clears its error.
  final Map<String, String> _productErrors = {};
  // Error for the package's own row (e.g. "pending Admin approval").
  String? _packageError;

  List<Map<String, String>> _categories = [];
  List<Map<String, String>> _units = [];
  List<Map<String, String>> _areas = [];
  List<Map<String, String>> _qsProducts = [];

  // ── Icon & Banner ──────────────────────────────────────────────────────
  // Icons (up to 4): saved names come from the package product's
  // `product_image` list. Picking an image uploads it immediately with the
  // plain product_id; when the slot already has an icon its current name from
  // the list is sent as `productImageName`.
  List<String>? _imageFiles;
  bool _pickingIcon = false;
  final List<Uint8List?> _noPicked = List<Uint8List?>.filled(
    kMaxProductIcons,
    null,
  );
  _PickedImage? _bannerPick;

  Uint8List? _bannerBytes; // ← NEW: actual fetched bytes
  bool _bannerLoading = true;
  String? _bannerName;
  int _bannerRefresh = 0;

  /// id used for the banner — ALWAYS the package_id (e.g. "PCKG_00028"),
  /// for both upload and display. No SPU / product-id fallback.
  String get _bannerId => _packageId;

  @override
  void initState() {
    super.initState();
    _employeeId = widget.employee['employee_id']?.toString() ?? '';
    _staffName =
        (widget.employee['employee_name'] ?? widget.employee['name'] ?? '')
            .toString();
    _tabCtrl = TabController(length: 2, vsync: this);
    _tabCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _boot();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _pkgNameCtrl.dispose();
    _displayNameCtrl.dispose();
    _tamilNameCtrl.dispose();
    _aliasNameCtrl.dispose();
    _durationCtrl.dispose();
    _marketPriceCtrl.dispose();
    _nativerPriceCtrl.dispose();
    _productPriceLimitCtrl.dispose();
    _bufferCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    await loadCategoryAvailableDaysOnce();
    _populateFromPackageData();
    await _loadDropdowns();
    if (!mounted) return;
    _initialSignature = _formSignature(); // baseline for change detection
    setState(() => _loading = false);
    _loadBanner(); // not awaited — the Icon & Banners tab shows its own loader
  }

  // The listing screen turns null into 0, so "0" also means "not set".
  double _posOr(dynamic v, double fallback) {
    final n = double.tryParse(v?.toString() ?? '');
    return (n == null || n <= 0) ? fallback : n;
  }

  void _populateFromPackageData() {
    final pd = widget.packageData;
    final product = (pd['product'] as Map?)?.cast<String, dynamic>() ?? {};
    final pricing = (product['pricing'] as Map?)?.cast<String, dynamic>() ?? {};

    _packageId = pd['package_id']?.toString() ?? '';
    _productId = product['product_id']?.toString() ?? '';
    _imageFiles = parseProductImageFiles(product['product_image']);

    // ── Banner name ───────────────────────────────────────────────────
    // The package's SPU lives inside product.pricing.spu_id in the listing
    // response (e.g. "SPU_008415"). This is the package product itself
    // (its category_name is "Package"), and that SPU is what we send
    // straight to banner_image_proxy.php as `banner_name` — no
    // GetBannerById.php lookup.
    _spuId = (pricing['spu_id'] ?? '').toString().trim();

    _pkgNameCtrl.text =
        product['product_name']?.toString() ??
        pd['package_name']?.toString() ??
        '';
    _displayNameCtrl.text = product['display_name']?.toString() ?? '';
    _tamilNameCtrl.text = product['tamil_name']?.toString() ?? '';
    _aliasNameCtrl.text = product['alias_name']?.toString() ?? '';
    _durationCtrl.text = (pd['package_duration'] ?? 30).toString();
    _marketPriceCtrl.text = (pricing['market_price'] ?? 0).toString();
    _nativerPriceCtrl.text = (pricing['nativer_price'] ?? 0).toString();
    _productPriceLimitCtrl.text = (pd['product_price_limit'] ?? 0).toString();
    _bufferCtrl.text = (pd['buffer'] ?? 0).toString();
    _descriptionCtrl.text = product['description']?.toString() ?? '';
    _areaId = product['area_id']?.toString() ?? '';
    _spuFromDate =
        DateTime.tryParse(pricing['spu_from_date']?.toString() ?? '') ??
        DateTime.now();
    _spuToDate =
        DateTime.tryParse(pricing['spu_to_date']?.toString() ?? '') ??
        DateTime.now().add(const Duration(days: 365));
    _isInternalListing =
        (pd['is_internal_listing'] == 1 || pd['is_internal_listing'] == true);
    _isAppListing = (pd['is_app_listing'] == 1 || pd['is_app_listing'] == true);

    _originalMainPkg = {
      'display_name': _displayNameCtrl.text,
      'description': _descriptionCtrl.text,
      'package_duration': int.tryParse(_durationCtrl.text) ?? 30,
      'product_price_limit': double.tryParse(_productPriceLimitCtrl.text) ?? 0,
      'buffer': double.tryParse(_bufferCtrl.text) ?? 0,
      'market_price': double.tryParse(_marketPriceCtrl.text) ?? 0,
      'nativer_price': double.tryParse(_nativerPriceCtrl.text) ?? 0,
      'spu_from_date': _fmtYmd(_spuFromDate),
      'spu_to_date': _fmtYmd(_spuToDate),
      'is_internal_listing': _isInternalListing ? 1 : 0,
      'is_app_listing': _isAppListing ? 1 : 0,
    };

    final rawProducts = (pd['package_products'] as List?) ?? const [];
    for (final rp in rawProducts) {
      final p = (rp as Map).cast<String, dynamic>();
      final pPricing = (p['pricing'] as Map?)?.cast<String, dynamic>() ?? {};
      final draft = PkgProductDraft(
        tempId:
            p['product_id']?.toString() ??
            'TEMP_${DateTime.now().microsecondsSinceEpoch}',
        productId: p['product_id']?.toString() ?? '',
        productName: p['product_name']?.toString() ?? '',
        displayName: p['display_name']?.toString() ?? '',
        tamilName: p['tamil_name']?.toString() ?? '',
        aliasName: p['alias_name']?.toString() ?? '',
        categoryId: p['category_id']?.toString() ?? '',
        categoryName: p['category_name']?.toString() ?? '',
        unitId: p['unit_id']?.toString() ?? '',
        unit: p['unit']?.toString() ?? '',
        productQty: double.tryParse(p['product_qty']?.toString() ?? '') ?? 0,
        description: p['description']?.toString() ?? '',
        areaId: p['area_id']?.toString() ?? '',
        areaName: p['area']?.toString() ?? '',
        qsProductId: p['qs_product_id']?.toString() ?? '',
        qsProductName: p['qs_product_name']?.toString() ?? '',
        qsQty: double.tryParse(p['qs_qty']?.toString() ?? '') ?? 0,
        qsUnit: p['qs_unit']?.toString() ?? '',
        qsUnitId: p['qs_unit_id']?.toString() ?? '',
        marketPrice:
            double.tryParse(pPricing['market_price']?.toString() ?? '') ?? 0,
        nativerPrice:
            double.tryParse(pPricing['nativer_price']?.toString() ?? '') ?? 0,
        spuFromDate:
            pPricing['spu_from_date']?.toString() ?? _fmtYmd(_spuFromDate),
        spuToDate: pPricing['spu_to_date']?.toString() ?? _fmtYmd(_spuToDate),
        deliveryRule: p['delivery_rule']?.toString() ?? 'DAILY',
        allowedWeekdays:
            (p['allowed_weekdays'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        numberOfDeliveries: 0,
        totalQty: double.tryParse(p['total_qty']?.toString() ?? '') ?? 0,
        fixedPerDeliveryQty:
            double.tryParse(p['fixed_per_delivery_qty']?.toString() ?? '') ?? 0,
        roundingUnit: _posOr(p['rounding_unit'], 0.25),
        minDeliveryQty: _posOr(
          p['min_delivery_qty'],
          double.tryParse(p['qs_qty']?.toString() ?? '') ?? 1,
        ),
        maxWeightLimit:
            double.tryParse(p['max_weight_limit']?.toString() ?? '') ?? 0,
      );

      final fixed = draft.fixedPerDeliveryQty;
      final total = draft.totalQty;
      final numDel = fixed > 0 ? (total / fixed).round() : 0;

      _products.add(draft.copyWith(numberOfDeliveries: numDel));

      _originalProductsMap[draft.productId] = {
        'display_name': draft.displayName,
        'description': draft.description,
        'category_id': draft.categoryId,
        'area_id': draft.areaId,
        'max_weight_limit': draft.maxWeightLimit,
        'total_qty': draft.totalQty,
        'fixed_per_delivery_qty': draft.fixedPerDeliveryQty,
        'min_delivery_qty': draft.minDeliveryQty,
        'delivery_rule': draft.deliveryRule,
        'allowed_weekdays': jsonEncode(draft.allowedWeekdays),
        'product_qty': draft.productQty,
        'unit': draft.unit,
        'unit_id': draft.unitId,
        'qs_product_id': draft.qsProductId,
        'qs_qty': draft.qsQty,
        'qs_unit': draft.qsUnit,
        'market_price': draft.marketPrice,
        'nativer_price': draft.nativerPrice,
        'spu_from_date': draft.spuFromDate,
        'spu_to_date': draft.spuToDate,
      };
    }
  }

  Future<void> _loadDropdowns() async {
    try {
      final catRes = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: const {},
        requireAuth: true,
      );
      final cContent =
          (catRes['content'] as Map?)?.cast<String, dynamic>() ?? {};
      final cRaw = (cContent['product_category'] as List?) ?? const [];
      _categories =
          cRaw
              .whereType<Map>()
              .map(
                (e) => {
                  'id': e['category_id']?.toString() ?? '',
                  'name': e['category_name']?.toString() ?? '',
                },
              )
              .toList();

      final unitRes = await _api.callApi(
        requestTag: 'get_units_list',
        vcon: const {},
        requireAuth: true,
      );
      final uContent =
          (unitRes['content'] as Map?)?.cast<String, dynamic>() ?? {};
      final uRaw = (uContent['units'] as List?) ?? const [];
      _units =
          uRaw
              .whereType<Map>()
              .map(
                (e) => {
                  'id': e['unit_id']?.toString() ?? '',
                  'name': e['unit_name']?.toString() ?? '',
                },
              )
              .toList();

      final areaRes = await _api.callApi(
        requestTag: 'get_areas_list',
        vcon: const {},
        requireAuth: true,
      );
      final aContent =
          (areaRes['content'] as Map?)?.cast<String, dynamic>() ?? {};
      final aRaw = (aContent['areas'] as List?) ?? const [];
      _areas =
          aRaw
              .whereType<Map>()
              .map(
                (e) => {
                  'id': e['area_id']?.toString() ?? '',
                  'name': e['area_name']?.toString() ?? '',
                },
              )
              .toList();
    } catch (_) {}

    // QS products (same API the Add Package screen uses)
    try {
      final qsRes = await _api.callApi(
        requestTag: 'get_quick_store_product_list',
        vcon: const {},
        requireAuth: true,
      );
      final qContent =
          (qsRes['content'] as Map?)?.cast<String, dynamic>() ?? {};
      final qRaw = (qContent['products'] as List?) ?? const [];
      _qsProducts =
          qRaw
              .whereType<Map>()
              .map(
                (e) => {
                  'id': e['product_id']?.toString() ?? '',
                  'name': e['product_name']?.toString() ?? '',
                  'unit': e['unit']?.toString() ?? '',
                  'unitId': e['unit_id']?.toString() ?? '',
                },
              )
              .toList();
    } catch (_) {}
  }

  void _calcAutoFields() {
    final nativer = double.tryParse(_nativerPriceCtrl.text) ?? 0;
    if (nativer > 0) {
      final ppl = (nativer * 0.85 * 100).round() / 100;
      final buf = (nativer * 0.05 * 100).round() / 100;
      _productPriceLimitCtrl.text = ppl.toStringAsFixed(2);
      _bufferCtrl.text = buf.toStringAsFixed(2);
    } else {
      _productPriceLimitCtrl.clear();
      _bufferCtrl.clear();
    }
    setState(() {});
  }

  bool _openingModal = false;

  Future<void> _openProductModal({required int editIndex}) async {
    if (_openingModal) return;
    _openingModal = true;
    try {
      final result = await showModalBottomSheet<PkgProductDraft>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        builder:
            (_) => _EditProductModal(
              units: _units,
              areas: _areas,
              categories: _categories,
              qsProducts: _qsProducts,
              packageDuration: int.tryParse(_durationCtrl.text) ?? 0,
              initial: _products[editIndex],
            ),
      );
      if (result == null || !mounted) return;
      setState(() {
        _productErrors.remove(_products[editIndex].productId);
        _products[editIndex] = result;
      });
    } finally {
      _openingModal = false;
    }
  }

  Map<String, List<PkgProductDraft>> _buildSchedule() {
    final map = <String, List<PkgProductDraft>>{};
    for (final d in _kAllDays) {
      map[d] = [];
    }
    for (final p in _products) {
      if (p.deliveryRule == 'DAILY') {
        for (final d in _kAllDays) {
          map[d]!.add(p);
        }
      } else if (p.deliveryRule == 'WEEKDAY') {
        for (final d in p.allowedWeekdays) {
          if (map.containsKey(d)) map[d]!.add(p);
        }
      }
    }
    return map;
  }

  void _moveProductToDay(String tempId, String fromDay, String toDay) {
    if (fromDay == toDay) return;
    final idx = _products.indexWhere((p) => p.tempId == tempId);
    if (idx < 0) return;
    final prod = _products[idx];
    if (prod.deliveryRule == 'DAILY') {
      _snack('DAILY products cannot be moved.', _C.warning);
      return;
    }
    setState(() {
      final days = [...prod.allowedWeekdays];
      days.remove(fromDay);
      if (!days.contains(toDay)) days.add(toDay);
      _products[idx] = prod.copyWith(allowedWeekdays: days);
    });
  }

  /// Everything on the "Package Info" tab that update_package would send,
  /// flattened into one string. Icon / banner picks are NOT part of it.
  String _formSignature() {
    return jsonEncode({
      'pkg_name': _pkgNameCtrl.text.trim(),
      'display_name': _displayNameCtrl.text.trim(),
      'tamil_name': _tamilNameCtrl.text.trim(),
      'alias_name': _aliasNameCtrl.text.trim(),
      'duration': _durationCtrl.text.trim(),
      'market_price': _marketPriceCtrl.text.trim(),
      'nativer_price': _nativerPriceCtrl.text.trim(),
      'price_limit': _productPriceLimitCtrl.text.trim(),
      'buffer': _bufferCtrl.text.trim(),
      'description': _descriptionCtrl.text.trim(),
      'area_id': _areaId,
      'spu_from': _fmtYmd(_spuFromDate),
      'spu_to': _fmtYmd(_spuToDate),
      'internal': _isInternalListing,
      'app': _isAppListing,
      'products': [
        for (final p in _products)
          {
            'id': p.productId.isNotEmpty ? p.productId : p.tempId,
            'name': p.productName,
            'display_name': p.displayName,
            'description': p.description,
            'category_id': p.categoryId,
            'area_id': p.areaId,
            'unit_id': p.unitId,
            'unit': p.unit,
            'product_qty': p.productQty,
            'qs_product_id': p.qsProductId,
            'qs_qty': p.qsQty,
            'qs_unit': p.qsUnit,
            'market_price': p.marketPrice,
            'nativer_price': p.nativerPrice,
            'spu_from': p.spuFromDate,
            'spu_to': p.spuToDate,
            'rule': p.deliveryRule,
            'weekdays': p.allowedWeekdays,
            'total_qty': p.totalQty,
            'fixed_qty': p.fixedPerDeliveryQty,
            'min_qty': p.minDeliveryQty,
            'rounding': p.roundingUnit,
            'max_weight': p.maxWeightLimit,
          },
      ],
    });
  }

  bool get _hasFormChanges => _formSignature() != _initialSignature;

  Future<void> _save() async {
    // ── Image-only change: skip validation + update_package entirely ──────
    // Only a banner was picked and nothing on the Package Info
    // tab was touched, so there is nothing for update_package to save.
    final hasPickedImage = _bannerPick != null;
    if (hasPickedImage && !_hasFormChanges) {
      setState(() => _saving = true);
      try {
        final ok = await _uploadPickedMedia(afterUpdate: false);
        if (ok) {
          _snack('Image uploaded successfully', _C.success);
          await Future.delayed(const Duration(milliseconds: 1200));
          if (mounted) Navigator.pop(context, true);
        }
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      return;
    }

    final errors = <String>[];
    if (_pkgNameCtrl.text.trim().isEmpty) errors.add('Package Name');
    if (_displayNameCtrl.text.trim().isEmpty) errors.add('Display Name');
    final duration = int.tryParse(_durationCtrl.text) ?? 0;
    if (duration <= 0) errors.add('Duration (> 0)');
    final nativer = double.tryParse(_nativerPriceCtrl.text) ?? 0;
    // Price is handled only when the package has a price: either it already
    // had an active price (the listing passes 0 when has_active_price is
    // false) or the user is entering one now. An unpriced package can still
    // be saved without a price; pricing is then left out of the request.
    final hadPrice = ((_originalMainPkg['nativer_price'] as num?) ?? 0) > 0;
    final enteredPrice =
        nativer > 0 || (double.tryParse(_marketPriceCtrl.text) ?? 0) > 0;
    if ((hadPrice || enteredPrice) && nativer <= 0) {
      errors.add('Package Price');
    }

    if (errors.isNotEmpty) {
      _snack('Please fill: ${errors.join(', ')}', _C.danger);
      return;
    }

    final deliveryErrors = <String>[];
    for (final p in _products) {
      final err = validateDeliveryCount(
        numDeliveries: p.numberOfDeliveries,
        packageDuration: duration,
        deliveryRule: p.deliveryRule,
        allowedWeekdays: p.allowedWeekdays,
      );
      if (err != null) {
        deliveryErrors.add(
          '${p.displayName.isNotEmpty ? p.displayName : p.productName}: $err',
        );
      }
    }
    if (deliveryErrors.isNotEmpty) {
      _snack(deliveryErrors.join('\n'), _C.danger);
      return;
    }

    setState(() {
      _saving = true;
      _productErrors.clear();
      _packageError = null;
    });

    try {
      final productsToUpdate = <Map<String, dynamic>>[];

      for (final p in _products) {
        if (p.productId.isEmpty) continue;
        final orig = _originalProductsMap[p.productId] ?? {};
        final diff = <String, dynamic>{
          'type': 'Package_Product',
          'product_id': p.productId,
        };

        final cur = <String, dynamic>{
          'display_name': p.displayName,
          'description': p.description,
          'category_id': p.categoryId,
          'area_id': p.areaId,
          'max_weight_limit': p.maxWeightLimit,
          'total_qty': p.totalQty,
          'fixed_per_delivery_qty': p.fixedPerDeliveryQty,
          'min_delivery_qty': p.minDeliveryQty,
          'delivery_rule': p.deliveryRule,
          'allowed_weekdays': jsonEncode(p.allowedWeekdays),
          'product_qty': p.productQty,
          'unit': p.unit,
          'unit_id': p.unitId,
          'qs_product_id': p.qsProductId,
          'qs_qty': p.qsQty,
          'qs_unit': p.qsUnit,
          'market_price': p.marketPrice,
          'nativer_price': p.nativerPrice,
          'spu_from_date': p.spuFromDate,
          'spu_to_date': p.spuToDate,
        };

        final pricingKeys = {
          'market_price',
          'nativer_price',
          'spu_from_date',
          'spu_to_date',
        };
        var hasPricingChange = false;

        for (final entry in cur.entries) {
          final origVal = orig[entry.key];
          final changed =
              origVal == null || entry.value.toString() != origVal.toString();
          if (changed) {
            if (pricingKeys.contains(entry.key)) {
              hasPricingChange = true;
            } else {
              diff[entry.key] =
                  entry.key == 'allowed_weekdays'
                      ? p.allowedWeekdays
                      : entry.value;
            }
          }
        }

        if (hasPricingChange) {
          diff['market_price'] = p.marketPrice;
          diff['nativer_price'] = p.nativerPrice;
          diff['spu_from_date'] = p.spuFromDate;
          diff['spu_to_date'] = p.spuToDate;
          diff['staff_id'] = _employeeId;
          if (_staffName.isNotEmpty) diff['staff_name'] = _staffName;
        }

        // Always send the core fields (even when unchanged) so the backend
        // gets the full Package_Product payload.
        // fixed_per_delivery_qty / rounding_unit / min_delivery_qty come back
        // as null from the API for some products (e.g. PID_00017). A value of
        // 0 means "not set", so those are skipped instead of sending a made-up
        // value that would overwrite the stored data.
        if (p.deliveryRule.isNotEmpty) diff['delivery_rule'] = p.deliveryRule;
        diff['allowed_weekdays'] = p.allowedWeekdays;
        diff['total_qty'] = p.totalQty;
        if (p.fixedPerDeliveryQty > 0) {
          diff['fixed_per_delivery_qty'] = p.fixedPerDeliveryQty;
        }
        if (p.roundingUnit > 0) diff['rounding_unit'] = p.roundingUnit;
        if (p.minDeliveryQty > 0) diff['min_delivery_qty'] = p.minDeliveryQty;
        diff['max_weight_limit'] = p.maxWeightLimit;
        diff['staff_id'] = _employeeId;
        if (_staffName.isNotEmpty) diff['staff_name'] = _staffName;

        productsToUpdate.add(diff);
      }

      final marketPrice = double.tryParse(_marketPriceCtrl.text) ?? 0;
      final spuFrom = _fmtYmd(_spuFromDate);
      final spuTo = _fmtYmd(_spuToDate);
      final pplVal = double.tryParse(_productPriceLimitCtrl.text) ?? 0;
      final bufVal = double.tryParse(_bufferCtrl.text) ?? 0;
      final internalVal = _isInternalListing ? 1 : 0;
      final appVal = _isAppListing ? 1 : 0;

      final mainDiff = <String, dynamic>{
        'type': 'Package',
        'product_id': _productId,
      };

      final mainCur = <String, dynamic>{
        'display_name': _displayNameCtrl.text.trim(),
        'description': _descriptionCtrl.text.trim(),
        'package_duration': duration,
        'product_price_limit': pplVal,
        'buffer': bufVal,
        'is_internal_listing': internalVal,
        'is_app_listing': appVal,
      };

      for (final entry in mainCur.entries) {
        if (entry.value.toString() !=
            (_originalMainPkg[entry.key] ?? '').toString()) {
          mainDiff[entry.key] = entry.value;
        }
      }

      final mainPricingChanged =
          marketPrice != (_originalMainPkg['market_price'] ?? 0) ||
          nativer != (_originalMainPkg['nativer_price'] ?? 0) ||
          spuFrom != _originalMainPkg['spu_from_date'] ||
          spuTo != _originalMainPkg['spu_to_date'];

      if (mainPricingChanged && (marketPrice > 0 || nativer > 0)) {
        mainDiff['market_price'] = marketPrice;
        mainDiff['nativer_price'] = nativer;
        mainDiff['spu_from_date'] = spuFrom;
        mainDiff['spu_to_date'] = spuTo;
        mainDiff['staff_id'] = _employeeId;
        if (_staffName.isNotEmpty) mainDiff['staff_name'] = _staffName;
      }

      // Always send the core Package fields (even when unchanged).
      mainDiff['product_price_limit'] = pplVal;
      mainDiff['buffer'] = bufVal;
      if (nativer > 0) mainDiff['package_price'] = nativer;
      mainDiff['package_duration'] = duration;
      mainDiff['staff_id'] = _employeeId;
      if (_staffName.isNotEmpty) mainDiff['staff_name'] = _staffName;

      final sched = _buildSchedule();
      final packageDetails = <String, dynamic>{};
      for (final entry in sched.entries) {
        if (entry.value.isEmpty) continue;
        packageDetails[entry.key] =
            entry.value
                .map(
                  (p) => {
                    'product_id':
                        p.productId.isNotEmpty ? p.productId : p.tempId,
                    'product_name': p.productName,
                    'product_qty': p.productQty.toString(),
                    'unit': p.unit,
                    'max_weight_limit': p.maxWeightLimit,
                    'qs_product_id': p.qsProductId,
                    'qs_qty': p.qsQty.toString(),
                    'qs_unit': p.qsUnit,
                  },
                )
                .toList();
      }
      if (packageDetails.isNotEmpty) {
        mainDiff['package_details'] = packageDetails;
      }

      productsToUpdate.add(mainDiff);

      final resp = await _api.callApi(
        requestTag: 'update_package',
        vcon: {
          'products': productsToUpdate,
          'app': 'base_access',
          'is_web_console': true,
        },
        requireAuth: true,
      );

      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};
      if (content['error'] == true) {
        // The backend may return HTTP 200 with { error: true, ... } and a
        // list of failed products. Show exactly which one failed and why.
        _handleUpdateFailure(content);
      } else {
        _snack(
          'Package updated! ${content['success_count'] ?? ''} products processed.',
          _C.success,
        );
        await _uploadPickedMedia();
        await Future.delayed(const Duration(milliseconds: 1200));
        if (mounted) Navigator.pop(context, true);
      }
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), _C.danger);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Shows exactly WHICH product failed and WHY, both in a dialog and inline
  // on the failed product card / package name field.
  void _handleUpdateFailure(Map content) {
    final message = content['message']?.toString() ?? 'Package update failed';

    final failures = <MapEntry<String, String>>[]; // label -> error
    final failureIds = <String, String>{}; // product_id -> error
    dynamic raw = content['failed_products'];
    raw ??= content['failed_updates'];
    raw ??= content['errors'];
    if (raw is List) {
      for (final f in raw) {
        if (f is Map) {
          final name = f['product_name']?.toString().trim() ?? '';
          final id = f['product_id']?.toString().trim() ?? '';
          final err =
              f['error']?.toString() ??
              f['message']?.toString() ??
              'Unknown error';
          // Prefer a friendly name from the screen over the raw id.
          String label = name;
          if (label.isEmpty && id.isNotEmpty) {
            if (id == _productId) {
              label =
                  _pkgNameCtrl.text.trim().isNotEmpty
                      ? _pkgNameCtrl.text.trim()
                      : id;
            } else {
              final match = _products.where((p) => p.productId == id);
              label = match.isNotEmpty ? match.first.productName : id;
            }
          }
          failures.add(
            MapEntry(label.isNotEmpty ? label : 'Unknown product', err),
          );
          if (id.isNotEmpty) failureIds[id] = err;
        }
      }
    }

    // Nothing structured to show -> fall back to the plain message.
    if (failures.isEmpty) {
      _snack(message, _C.danger);
      return;
    }

    String norm(String s) => s.trim().toLowerCase();
    final productErrors = <String, String>{};
    String? pkgErr;

    for (final f in failures) {
      final key = norm(f.key);
      if (key == norm(_pkgNameCtrl.text)) pkgErr = f.value;
      for (final p in _products) {
        if (norm(p.productName) == key) productErrors[p.productId] = f.value;
      }
    }
    failureIds.forEach((id, err) {
      if (id == _productId) {
        pkgErr = err;
      } else if (_products.any((p) => p.productId == id)) {
        productErrors[id] = err;
      }
    });

    if (!mounted) return;
    setState(() {
      _productErrors
        ..clear()
        ..addAll(productErrors);
      _packageError = pkgErr;
    });

    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.error_outline_rounded, color: _C.danger),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Couldn\'t update package',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _C.ink,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      style: const TextStyle(fontSize: 13, color: _C.inkLight),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${failures.length} item${failures.length > 1 ? 's' : ''} failed:',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _C.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...failures.map(
                      (f) => Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _C.danger.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _C.danger.withOpacity(0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f.key,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _C.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              f.value,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _C.danger,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK', style: TextStyle(color: _C.primary)),
              ),
            ],
          ),
    );
  }

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // ICON & BANNER
  // ═══════════════════════════════════════════════════════════════════════

  /// Banner — fetched with a real http.get, status check,
  /// byte check, and ui.instantiateImageCodec validation. The package_id
  /// (e.g. "PCKG_00028") is passed as banner_name straight to the proxy —
  /// no SPU lookup and no GetBannerById.php round-trip.
  Future<void> _loadBanner() async {
    if (mounted) setState(() => _bannerLoading = true);
    Uint8List? found;
    final id = _bannerId; // package_id, e.g. PCKG_00028

    if (id.isNotEmpty) {
      // Same candidate-name walk the old _ServerImage used, but now with a
      // real GET + validation, exactly like the icon loop.
      final candidates = <String>[
        id,
        '$id.jpeg',
        '$id.jpg',
        '$id.png',
        '${id}_1.jpeg',
        '${id}_1.jpg',
        '${id}_1.png',
      ];

      for (final name in candidates) {
        try {
          final url = ApiService.packageBannerImageProxyUrl(name);
          debugPrint('🖼️ package banner → GET $url');
          final res = await http
              .get(Uri.parse(url))
              .timeout(const Duration(seconds: 15));
          debugPrint(
            '🖼️ package banner → HTTP ${res.statusCode} (${res.bodyBytes.length} bytes)',
          );
          if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
            // make sure the body really is an image (proxy may send HTML/JSON)
            await ui.instantiateImageCodec(res.bodyBytes);
            found = res.bodyBytes;
            break;
          }
        } catch (e) {
          debugPrint('🖼️ package banner ($name) → $e');
        }
      }
    } else {
      debugPrint('🖼️ package banner → package_id is EMPTY, nothing to load');
    }

    if (!mounted) return;
    setState(() {
      _bannerBytes = found;
      _bannerName = id.isNotEmpty ? id : null;
      _bannerLoading = false;
      _bannerRefresh++;
    });
  }

  /// True when [b] starts with the 8-byte PNG signature.
  bool _isPng(Uint8List b) {
    const sig = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    if (b.length < sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (b[i] != sig[i]) return false;
    }
    return true;
  }

  /// Picks the banner (PNG only). Icons use [_pickAndUploadIcon] instead.
  Future<void> _pickBanner() async {
    // No imageQuality here: the picker could re-encode the file.
    final XFile? file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();

    // Banner: PNG only. Checked by the file's signature bytes, not the name.
    if (!_isPng(bytes)) {
      _snack('Banner must be a PNG image (.png) only.', _C.danger);
      return;
    }
    final kb = bytes.length / 1024;
    final size =
        kb > 1024
            ? '${(kb / 1024).toStringAsFixed(2)} MB'
            : '${kb.toStringAsFixed(1)} KB';
    String dims = '';
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      dims = '${frame.image.width} × ${frame.image.height} px';
    } catch (_) {}

    var name = file.name.isNotEmpty ? file.name : 'banner.png';
    // The bytes are PNG, so make sure the uploaded file name says so too.
    if (!name.toLowerCase().endsWith('.png')) {
      final dot = name.lastIndexOf('.');
      name = '${dot > 0 ? name.substring(0, dot) : name}.png';
    }
    final pick = _PickedImage(bytes: bytes, name: name, size: size, dims: dims);
    if (!mounted) return;
    setState(() => _bannerPick = pick);
  }

  /// Icon slot (1..4): pick a PNG and upload it right away with the plain
  /// product_id. When the slot already has an icon, its current name from
  /// `product_image` is sent as `productImageName` so the server replaces it.
  Future<void> _pickAndUploadIcon(int slot) async {
    if (_pickingIcon) return;
    if (_productId.isEmpty) {
      _snack('Package id is missing — cannot upload icon.', _C.warning);
      return;
    }

    // No imageQuality here: it would re-encode the PNG as a JPEG.
    final XFile? file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    final err = validatePngUpload(fileName: file.name, bytes: bytes);
    if (err != null) {
      _snack(err, _C.danger);
      return;
    }

    setState(() => _pickingIcon = true);
    try {
      await _api.uploadProductIcon(
        _productId, // plain product id only
        bytes,
        file.name, // original file name; backend handles the number
        // slot already has an icon -> send its current name from the list
        productImageName: existingIconName(_imageFiles, _productId, slot),
      );
      markProductIconsChanged();
      if (!mounted) return;
      setState(
        () => _imageFiles = withUploadedIcon(_imageFiles, _productId, slot),
      );
      _snack('Icon $slot updated successfully!', _C.success);
    } catch (e) {
      _snack(
        'Failed to update icon: ${e.toString().replaceFirst('Exception: ', '')}',
        _C.danger,
      );
    } finally {
      if (mounted) setState(() => _pickingIcon = false);
    }
  }

  /// Uploads the banner chosen in the second tab. Runs after the package has
  /// been updated; failures are reported but never undo the save. Returns true
  /// when everything picked was uploaded. [afterUpdate] only changes the
  /// wording of the error messages. (Icons upload immediately when picked.)
  Future<bool> _uploadPickedMedia({bool afterUpdate = true}) async {
    if (_bannerPick == null) return true;
    final prefix = afterUpdate ? 'Package updated, but ' : '';
    if (_packageId.isEmpty) {
      _snack(
        '${prefix}package id is missing — banner not uploaded.',
        _C.warning,
      );
      return false;
    }

    try {
      await _api.uploadPackageBanner(
        productId: _packageId, // ← package_id (e.g. PCKG_00028) for banner only
        type: 'spu',
        id: _bannerId, // ← package_id (same id the loader uses)
        imageBytes: _bannerPick!.bytes,
        fileName: _bannerPick!.name,
      );
      if (mounted) setState(() => _bannerPick = null);
      await _loadBanner();
      return true;
    } catch (e) {
      _snack(
        '${prefix}upload failed — Banner: ${e.toString().replaceFirst('Exception: ', '')}',
        _C.warning,
      );
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.surface,
      body: SafeArea(
        child:
            _loading
                ? const Center(child: CircularProgressIndicator())
                : Column(
                  children: [
                    _buildHeader(),
                    _buildTabBar(),
                    Expanded(
                      child: TabBarView(
                        controller: _tabCtrl,
                        children: [_buildPackageInfoTab(), _buildMediaTab()],
                      ),
                    ),
                    _buildFooter(),
                  ],
                ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // TABS — "Package Info" | "Icon & Banners"
  // ═══════════════════════════════════════════════════════════════════════

  Widget _buildTabBar() {
    return Container(
      color: _C.white,
      child: TabBar(
        controller: _tabCtrl,
        labelColor: _C.primary,
        unselectedLabelColor: _C.inkLight,
        indicatorColor: _C.primary,
        indicatorWeight: 3,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        unselectedLabelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        tabs: [
          const Tab(
            height: 44,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.info_outline_rounded, size: 16),
                SizedBox(width: 6),
                Text('Package Info'),
              ],
            ),
          ),
          Tab(
            height: 44,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.image_outlined, size: 16),
                const SizedBox(width: 6),
                const Text('Icon & Banners'),
                if (_bannerPick != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: _C.success,
                      shape: BoxShape.circle,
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

  // ── Tab 1: package details ─────────────────────────────────────────────
  Widget _buildPackageInfoTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPackageInfoCard(),
          const SizedBox(height: 14),
          _buildPricingCard(),
          const SizedBox(height: 14),
          _buildOtherDetailsCard(),
          const SizedBox(height: 14),
          _buildProductsSection(),
          const SizedBox(height: 14),
          _buildScheduleSection(),
          const SizedBox(height: 14),
          if (_products.isNotEmpty) _buildSummaryPanel(),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  // ── Tab 2: package icon + banner ────────────────────────────────────────
  Widget _buildMediaTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _card(
            icon: Icons.photo_size_select_actual_outlined,
            title: 'Package Icons',
            children: [
              ProductIconSlotsPicker(
                picked: _noPicked,
                existingProductId: _productId,
                existingImages: _imageFiles,
                readOnly: _pickingIcon,
                onPick: _pickAndUploadIcon,
                onClear: (_) {},
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (_pickingIcon) ...[
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      _pickingIcon
                          ? 'Uploading icon…'
                          : 'Tap an icon to upload or replace it — saved immediately',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: _C.inkLight,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          _card(
            icon: Icons.view_carousel_outlined,
            title: 'Package Banner',
            children: [_bannerBox()],
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  /// Banner — rendered from fetched bytes.
  Widget _bannerBox() {
    Widget server;
    if (_bannerLoading) {
      server = Container(
        height: 150,
        width: double.infinity,
        decoration: BoxDecoration(
          color: _C.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _C.border),
        ),
        child: const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    } else if (_bannerBytes == null) {
      server = _emptyPlaceholder(
        height: 150,
        label: 'Tap to select package banner',
      );
    } else {
      server = Image.memory(
        _bannerBytes!,
        key: ValueKey('banner-$_bannerRefresh'),
        fit: BoxFit.contain,
        width: double.infinity,
        height: double.infinity,
      );
    }
    return _mediaBox(
      pick: _bannerPick,
      height: 150,
      emptyLabel: 'Tap to select package banner',
      onPick: _pickBanner,
      onClear: () => setState(() => _bannerPick = null),
      server: server,
    );
  }

  Widget _emptyPlaceholder({required double height, required String label}) {
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: _C.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: _C.primarySoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.add_photo_alternate_rounded,
              size: 26,
              color: _C.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _C.inkLight,
            ),
          ),
        ],
      ),
    );
  }

  /// Shows the NEW pick when there is one (✕ discards it), otherwise the
  /// image currently on the server. Tapping either opens the gallery.
  Widget _mediaBox({
    required _PickedImage? pick,
    required double height,
    required String emptyLabel,
    required VoidCallback onPick,
    required VoidCallback onClear,
    required Widget server,
  }) {
    if (pick == null) {
      return GestureDetector(
        onTap: onPick,
        child: Stack(
          children: [
            Container(
              height: height,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F6FA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _C.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: server,
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: _C.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _C.border),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.12),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.edit_rounded, size: 12, color: _C.primary),
                    SizedBox(width: 4),
                    Text(
                      'Change',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _C.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          children: [
            GestureDetector(
              onTap: onPick,
              child: Container(
                height: height,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F6FA),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _C.border),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    pick.bytes,
                    fit: BoxFit.contain,
                    width: double.infinity,
                    height: double.infinity,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: GestureDetector(
                onTap: onClear,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: _C.danger,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    size: 17,
                    color: _C.white,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(
              Icons.cloud_upload_outlined,
              size: 14,
              color: _C.success,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                'New image — uploads when you tap Update Package'
                '${pick.dims.isNotEmpty ? '  •  ${pick.dims}' : ''}'
                '  •  ${pick.size}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _C.inkLight,
                ),
              ),
            ),
          ],
        ),
      ],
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
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.edit_rounded, color: _C.white, size: 18),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Edit Package',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _C.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Card 1: Package Information ────────────────────────────────────────
  Widget _buildPackageInfoCard() {
    return _card(
      icon: Icons.info_outline_rounded,
      title: 'Package Information',
      children: [
        _textField(
          'Package Name *',
          _pkgNameCtrl,
          hint: 'e.g., morning_dairy_pack',
          onChanged: (_) {
            if (_packageError != null) setState(() => _packageError = null);
          },
        ),
        if (_packageError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 13,
                  color: _C.danger,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    _packageError!,
                    style: const TextStyle(fontSize: 11, color: _C.danger),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        _textField(
          'Display Name *',
          _displayNameCtrl,
          hint: 'Enter display name',
        ),
        const SizedBox(height: 10),
        _textField(
          'Description',
          _descriptionCtrl,
          hint: 'Enter package description',
          maxLines: 2,
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              flex: 4,
              child: _textField(
                'Duration *',
                _durationCtrl,
                hint: 'e.g., 30',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 7,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Listing Type'),
                  const SizedBox(height: 5),
                  SizedBox(
                    height: _kFieldH,
                    child: Row(
                      children: [
                        Expanded(
                          child: _listingCheck(
                            'App Listing',
                            _isAppListing,
                            (v) => setState(() => _isAppListing = v),
                          ),
                        ),
                        Expanded(
                          child: _listingCheck(
                            'Internal Listing',
                            _isInternalListing,
                            (v) => setState(() => _isInternalListing = v),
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
      ],
    );
  }

  // ── Card 2: Pricing ────────────────────────────────────────────────────
  Widget _buildPricingCard() {
    return _card(
      icon: Icons.currency_rupee_rounded,
      title: 'Pricing',
      children: [
        Row(
          children: [
            Expanded(child: _dateField('SPU From *', _spuFromDate, true)),
            const SizedBox(width: 10),
            Expanded(child: _dateField('SPU To *', _spuToDate, false)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _textField(
                'Package Price *',
                _nativerPriceCtrl,
                hint: '0.00',
                keyboardType: TextInputType.number,
                onChanged: (_) => _calcAutoFields(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _textField(
                'Nativer Retail Price *',
                _marketPriceCtrl,
                hint: '0.00',
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _textField(
                'Product Price Limit (Auto)',
                _productPriceLimitCtrl,
                hint: '15% off Package Price',
                readOnly: true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _textField(
                'Buffer (Auto)',
                _bufferCtrl,
                hint: '5% of Package Price',
                readOnly: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Card 3: Other Details ──────────────────────────────────────────────
  Widget _buildOtherDetailsCard() {
    return _card(
      icon: Icons.more_horiz_rounded,
      title: 'Other Details',
      children: [
        Row(
          children: [
            Expanded(
              child: _textField('Tamil Name', _tamilNameCtrl, hint: 'Optional'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _textField('Alias Name', _aliasNameCtrl, hint: 'Optional'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _areaDropdown(),
      ],
    );
  }

  // Plain checkbox (rounded square, no outer box)
  Widget _listingCheck(String label, bool value, ValueChanged<bool> onChanged) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: value ? _C.primary : _C.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: value ? _C.primary : _C.inkLighter,
                width: 1.5,
              ),
            ),
            child:
                value
                    ? const Icon(Icons.check_rounded, size: 15, color: _C.white)
                    : null,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.15,
                fontWeight: FontWeight.w600,
                color: value ? _C.primary : _C.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Package Products',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _C.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${_products.length} product${_products.length != 1 ? 's' : ''} (edit only — cannot add or remove)',
          style: const TextStyle(fontSize: 11.5, color: _C.inkLight),
        ),
        const SizedBox(height: 10),
        if (_products.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: _C.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _C.border),
            ),
            child: const Row(
              children: [
                Icon(Icons.layers_outlined, size: 28, color: _C.inkLighter),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'No products available',
                    style: TextStyle(
                      fontSize: 13,
                      color: _C.inkLight,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ...List.generate(_products.length, (i) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _productRow(_products[i], i),
            );
          }),
      ],
    );
  }

  Widget _productRow(PkgProductDraft p, int index) {
    final isDaily = p.deliveryRule == 'DAILY';
    final daysStr =
        isDaily
            ? 'All Days'
            : p.allowedWeekdays.map((d) => d.substring(0, 3)).join(', ');

    final rowError = _productErrors[p.productId];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: rowError != null ? _C.danger : _C.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        p.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _C.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color:
                            isDaily
                                ? _C.success.withOpacity(0.15)
                                : _C.warning.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        p.deliveryRule,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: isDaily ? _C.success : _C.warning,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Qty: ${_fmtQty(p.productQty)} ${p.unit}  •  Days: $daysStr',
                  style: const TextStyle(fontSize: 11, color: _C.inkLight),
                ),
                Text(
                  'Total: ${_fmtQty(p.totalQty)} ${p.qsUnit}  •  ${p.numberOfDeliveries} deliveries',
                  style: const TextStyle(fontSize: 11, color: _C.inkLight),
                ),
                if (rowError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 13,
                          color: _C.danger,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            rowError,
                            style: const TextStyle(
                              fontSize: 11,
                              color: _C.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.edit_rounded, size: 18, color: _C.primary),
            onPressed: () => _openProductModal(editIndex: index),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // DAY-WISE DELIVERY SCHEDULE — 7 square day boxes (3 per row)
  // ═══════════════════════════════════════════════════════════════════════

  /// How many product chips a day box shows before "View more (+N)".
  static const int _kMaxVisibleChips = 2;

  Widget _buildScheduleSection() {
    final sched = _buildSchedule();
    const gap = 8.0;
    const cols = 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.calendar_view_week_rounded, size: 16, color: _C.primary),
            SizedBox(width: 6),
            Text(
              'Day-wise Delivery Schedule',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: _C.ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Fixed 7-day week: Sunday to Saturday',
          style: TextStyle(fontSize: 11, color: _C.inkLight),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            // Square: every box is at least as tall as it is wide.
            final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;
            final rows = <Widget>[];
            for (int start = 0; start < _kAllDays.length; start += cols) {
              rows.add(
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int c = 0; c < cols; c++) ...[
                        if (c > 0) const SizedBox(width: gap),
                        Expanded(
                          child:
                              start + c < _kAllDays.length
                                  ? _dayBox(
                                    start + c,
                                    _kAllDays[start + c],
                                    sched[_kAllDays[start + c]] ?? [],
                                    cardW,
                                  )
                                  : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              );
              if (start + cols < _kAllDays.length) {
                rows.add(const SizedBox(height: gap));
              }
            }
            return Column(children: rows);
          },
        ),
      ],
    );
  }

  Widget _dayBox(
    int index,
    String day,
    List<PkgProductDraft> items,
    double minSide,
  ) {
    return DragTarget<Map<String, String>>(
      onWillAcceptWithDetails: (details) {
        final prod =
            _products
                .where((p) => p.tempId == details.data['tempId'])
                .firstOrNull;
        if (prod == null) return false;
        if (prod.deliveryRule == 'DAILY') return false;
        if (details.data['fromDay'] == day) return false;
        return true;
      },
      onAcceptWithDetails: (details) {
        _moveProductToDay(
          details.data['tempId'] ?? '',
          details.data['fromDay'] ?? '',
          day,
        );
      },
      builder: (context, candidate, rejected) {
        final hovering = candidate.isNotEmpty;
        final denied = rejected.isNotEmpty;
        final visible = items.take(_kMaxVisibleChips).toList();
        final extra = items.length - visible.length;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: BoxConstraints(minHeight: minSide),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color:
                denied
                    ? const Color(0xFFFFEBEE)
                    : hovering
                    ? _C.primarySoft
                    : _C.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color:
                  denied
                      ? _C.danger
                      : hovering
                      ? _C.primary
                      : _C.border,
              width: hovering || denied ? 1.6 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Day X | Sun
              Row(
                children: [
                  Text(
                    'Day ${index + 1}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      color: _C.primary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    day.substring(0, 3),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: _C.inkLight,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Center(
                    child: Text(
                      'No delivery',
                      style: TextStyle(
                        fontSize: 9.5,
                        color: _C.inkLighter,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                )
              else ...[
                for (final p in visible) _chip(p, day),
                if (extra > 0) _viewMoreButton(day, items, extra),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _viewMoreButton(String day, List<PkgProductDraft> items, int extra) {
    return GestureDetector(
      onTap: () => _showDayProductsPopup(day, items),
      child: Container(
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _C.primarySoft,
          borderRadius: BorderRadius.circular(9),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'View more (+$extra)',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: _C.primary,
            ),
          ),
        ),
      ),
    );
  }

  void _showDayProductsPopup(String day, List<PkgProductDraft> items) {
    final dayNum = _kAllDays.indexOf(day) + 1;
    showDialog(
      context: context,
      builder:
          (dialogCtx) => Dialog(
            backgroundColor: _C.white,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 28,
              vertical: 40,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360, maxHeight: 460),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Day $dayNum',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: _C.primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            day,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _C.inkLight,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.pop(dialogCtx),
                          child: const Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: _C.inkLight,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final p = items[i];
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: _C.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _C.border),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.productName,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: _C.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${_fmtQty(p.productQty)} ${p.unit}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: _C.inkLight,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                _ruleBadge(p.deliveryRule == 'DAILY'),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  Widget _ruleBadge(bool isDaily) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: _C.primarySoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        isDaily ? 'DAILY' : 'WEEKDAY',
        style: const TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
          color: _C.primary,
        ),
      ),
    );
  }

  Widget _chip(PkgProductDraft p, String day) {
    final isDaily = p.deliveryRule == 'DAILY';
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Draggable<Map<String, String>>(
        data: {'tempId': p.tempId, 'fromDay': day},
        feedback: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _C.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _C.primary, width: 1.5),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 10),
              ],
            ),
            child: Text(
              p.productName,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _C.primary,
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: _chipBody(p, isDaily)),
        child: _chipBody(p, isDaily),
      ),
    );
  }

  Widget _chipBody(PkgProductDraft p, bool isDaily) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: _C.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            p.productName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: _C.ink,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            '${_fmtQty(p.productQty)} ${p.unit}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: _C.inkLight,
            ),
          ),
          const SizedBox(height: 4),
          _ruleBadge(isDaily),
        ],
      ),
    );
  }

  Widget _buildSummaryPanel() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF0F4FF), Color(0xFFE8ECFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFC7D2FE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_rounded, size: 15, color: _C.primaryDeep),
              SizedBox(width: 6),
              Text(
                'Package Product Summary',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _C.primaryDeep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ..._products.map((p) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          p.displayName.isNotEmpty
                              ? p.displayName
                              : p.productName,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _C.ink,
                          ),
                        ),
                      ),
                      Text(
                        '${_fmtQty(p.totalQty)} ${p.qsUnit}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _C.success,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  const ClipRRect(
                    borderRadius: BorderRadius.all(Radius.circular(3)),
                    child: LinearProgressIndicator(
                      value: 1.0,
                      minHeight: 4,
                      backgroundColor: Color(0xFFE5E7EB),
                      valueColor: AlwaysStoppedAnimation<Color>(_C.success),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${p.deliveryRule} · ${p.numberOfDeliveries} deliveries',
                    style: const TextStyle(fontSize: 10, color: _C.inkLight),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: const BoxDecoration(
        color: _C.white,
        border: Border(top: BorderSide(color: _C.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _C.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _C.border),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _C.ink,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: GestureDetector(
                onTap: _saving ? null : _save,
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient:
                        _saving
                            ? null
                            : const LinearGradient(
                              colors: [_C.primary, _C.primaryDeep],
                            ),
                    color: _saving ? _C.border : null,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child:
                      _saving
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                _C.white,
                              ),
                            ),
                          )
                          : const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.save_rounded,
                                size: 15,
                                color: _C.white,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Update Package',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _C.white,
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
    );
  }

  Widget _card({
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _C.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: _C.primary),
              const SizedBox(width: 6),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _C.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _textField(
    String label,
    TextEditingController ctrl, {
    String hint = '',
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    bool readOnly = false,
    int maxLines = 1,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        const SizedBox(height: 5),
        SizedBox(
          height: maxLines == 1 ? _kFieldH : null,
          child: TextField(
            controller: ctrl,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            readOnly: readOnly,
            expands: maxLines == 1,
            maxLines: maxLines == 1 ? null : maxLines,
            onChanged: onChanged,
            textAlignVertical:
                maxLines == 1
                    ? TextAlignVertical.center
                    : TextAlignVertical.top,
            style: const TextStyle(fontSize: 13, color: _C.ink),
            decoration: _inputDeco(hint, tight: maxLines == 1),
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDeco(String hint, {bool tight = false}) =>
      InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 12, color: _C.inkLighter),
        filled: true,
        fillColor: _C.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _C.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _C.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _C.primary),
        ),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: tight ? 0 : 12,
        ),
      );

  Widget _areaDropdown() => _SearchSelect(
    label: 'Area',
    hint: 'Search / select area (optional)',
    items: _areas.map((a) => _SelItem(a['id'] ?? '', a['name'] ?? '')).toList(),
    selectedId: _areaId,
    onChanged: (id) => setState(() => _areaId = id),
  );

  Widget _dateField(String label, DateTime date, bool isFrom) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        const SizedBox(height: 5),
        GestureDetector(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: date,
              firstDate: DateTime.now().subtract(const Duration(days: 30)),
              lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
            );
            if (picked != null) {
              setState(() {
                if (isFrom) {
                  _spuFromDate = picked;
                } else {
                  _spuToDate = picked;
                }
              });
            }
          },
          child: Container(
            height: _kFieldH,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _C.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _C.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _fmtDmy(date),
                    style: const TextStyle(fontSize: 13, color: _C.ink),
                  ),
                ),
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 14,
                  color: _C.primary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SERVER IMAGE — loads through the proxy URL(s); tries each URL in order and
// shows [empty] when none of them returns a decodable image.
// ─────────────────────────────────────────────────────────────────────────────

class _ServerImage extends StatefulWidget {
  final List<String> urls;
  final WidgetBuilder empty;
  const _ServerImage({super.key, required this.urls, required this.empty});

  @override
  State<_ServerImage> createState() => _ServerImageState();
}

class _ServerImageState extends State<_ServerImage> {
  int _i = 0;

  @override
  void didUpdateWidget(covariant _ServerImage old) {
    super.didUpdateWidget(old);
    if (old.urls.join('|') != widget.urls.join('|')) _i = 0;
  }

  @override
  Widget build(BuildContext context) {
    if (_i >= widget.urls.length) return widget.empty(context);
    final idx = _i;
    final url = widget.urls[idx];
    return Image.network(
      url,
      key: ValueKey(url),
      width: double.infinity,
      height: double.infinity,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) {
        // this URL failed → try the next one (png after jpg)
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _i == idx) setState(() => _i++);
        });
        return const SizedBox.shrink();
      },
      loadingBuilder: (_, child, event) {
        if (event == null) return child;
        return const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EDIT PRODUCT MODAL — same look as the Add screen's product modal
// ─────────────────────────────────────────────────────────────────────────────

class _EditProductModal extends StatefulWidget {
  final List<Map<String, String>> units;
  final List<Map<String, String>> areas;
  final List<Map<String, String>> categories;
  final List<Map<String, String>> qsProducts;
  final int packageDuration;
  final PkgProductDraft initial;

  const _EditProductModal({
    required this.units,
    required this.areas,
    required this.categories,
    required this.qsProducts,
    required this.packageDuration,
    required this.initial,
  });

  @override
  State<_EditProductModal> createState() => _EditProductModalState();
}

class _EditProductModalState extends State<_EditProductModal> {
  late TextEditingController _productNameCtrl;
  late TextEditingController _displayNameCtrl;
  late TextEditingController _tamilNameCtrl;
  late TextEditingController _aliasNameCtrl;
  late TextEditingController _productQtyCtrl;
  late TextEditingController _marketPriceCtrl;
  late TextEditingController _nativerPriceCtrl;
  late TextEditingController _qsQtyCtrl;
  late TextEditingController _qsUnitCtrl;
  late TextEditingController _numDeliveriesCtrl;
  late TextEditingController _totalQtyCtrl;
  late TextEditingController _fixedPerDeliveryCtrl;
  late TextEditingController _minDeliveryCtrl;
  late TextEditingController _maxWeightCtrl;
  late TextEditingController _descCtrl;

  late String _categoryId;
  late String _areaId;
  late String _unitId;
  late String _qsProductId;
  late String _qsProductName;
  late String _qsUnit;
  late String _qsUnitId;
  late String _deliveryRule;
  late List<String> _allowedWeekdays;
  late DateTime _spuFrom;
  late DateTime _spuTo;

  String _errorMsg = '';
  Color _errorColor = _C.danger;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    _productNameCtrl = TextEditingController(text: p.productName);
    _displayNameCtrl = TextEditingController(text: p.displayName);
    _tamilNameCtrl = TextEditingController(text: p.tamilName);
    _aliasNameCtrl = TextEditingController(text: p.aliasName);
    _productQtyCtrl = TextEditingController(text: p.productQty.toString());
    _marketPriceCtrl = TextEditingController(text: p.marketPrice.toString());
    _nativerPriceCtrl = TextEditingController(text: p.nativerPrice.toString());
    _qsQtyCtrl = TextEditingController(text: p.qsQty.toString());
    _numDeliveriesCtrl = TextEditingController(
      text: p.numberOfDeliveries.toString(),
    );
    _totalQtyCtrl = TextEditingController(text: p.totalQty.toString());
    _fixedPerDeliveryCtrl = TextEditingController(
      text: p.fixedPerDeliveryQty.toString(),
    );
    _minDeliveryCtrl = TextEditingController(text: p.minDeliveryQty.toString());
    _maxWeightCtrl = TextEditingController(text: p.maxWeightLimit.toString());
    _descCtrl = TextEditingController(text: p.description);

    _categoryId = p.categoryId;
    _areaId = p.areaId;
    _unitId = p.unitId;
    _qsProductId = p.qsProductId;
    _qsProductName = p.qsProductName;
    _qsUnit = p.qsUnit;
    _qsUnitId = p.qsUnitId;

    // The listing API only returns `qs_unit` (name), never `qs_unit_id`, and
    // sometimes no qs_product_name — resolve both so QS Qty can recalculate.
    if (_qsUnitId.isEmpty) {
      final q = widget.qsProducts.firstWhere(
        (e) => e['id'] == p.qsProductId,
        orElse: () => const <String, String>{},
      );
      _qsUnitId = q['unitId'] ?? '';
      if (_qsProductName.isEmpty) _qsProductName = q['name'] ?? '';
      if (_qsUnitId.isEmpty) {
        final u = widget.units.firstWhere(
          (e) => (e['name'] ?? '').toLowerCase() == p.qsUnit.toLowerCase(),
          orElse: () => const <String, String>{},
        );
        _qsUnitId = u['id'] ?? '';
      }
    }
    _qsUnitCtrl = TextEditingController(text: _qsUnit);

    _deliveryRule = p.deliveryRule;
    _allowedWeekdays = List.from(p.allowedWeekdays);
    _spuFrom = DateTime.tryParse(p.spuFromDate) ?? DateTime.now();
    _spuTo =
        DateTime.tryParse(p.spuToDate) ??
        DateTime.now().add(const Duration(days: 365));
  }

  @override
  void dispose() {
    _productNameCtrl.dispose();
    _displayNameCtrl.dispose();
    _tamilNameCtrl.dispose();
    _aliasNameCtrl.dispose();
    _productQtyCtrl.dispose();
    _marketPriceCtrl.dispose();
    _nativerPriceCtrl.dispose();
    _qsQtyCtrl.dispose();
    _qsUnitCtrl.dispose();
    _numDeliveriesCtrl.dispose();
    _totalQtyCtrl.dispose();
    _fixedPerDeliveryCtrl.dispose();
    _minDeliveryCtrl.dispose();
    _maxWeightCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  // Same unit conversion table as the Add Package modal.
  double? _calcQsQty(double productQty, String productUnitId, String qsUnitId) {
    switch (qsUnitId) {
      case 'UID_00001': // Ltr
        if (productUnitId == 'UID_00001') return productQty;
        if (productUnitId == 'UID_00005') return productQty / 1000;
        return null;
      case 'UID_00002': // Kg
        if (productUnitId == 'UID_00002') return productQty;
        if (productUnitId == 'UID_00003') return productQty / 1000;
        return null;
      case 'UID_00003': // Grams
        if (productUnitId == 'UID_00003') return productQty;
        return null;
      case 'UID_00004': // Count
        if (productUnitId == 'UID_00004') return productQty;
        return null;
      case 'UID_00005': // Ml
        if (productUnitId == 'UID_00005') return productQty;
        return null;
    }
    return null;
  }

  void _recalcQsQty() {
    final prodQty = double.tryParse(_productQtyCtrl.text) ?? 0;
    if (prodQty <= 0 || _qsUnitId.isEmpty || _unitId.isEmpty) {
      _qsQtyCtrl.clear();
      setState(() {});
      return;
    }
    final qsQty = _calcQsQty(prodQty, _unitId, _qsUnitId);
    if (qsQty == null) {
      _qsQtyCtrl.clear();
      _snack('Product Unit & QS Unit not matchable!', _C.warning);
      return;
    }
    final rounded = (qsQty * 10000).round() / 10000;
    _qsQtyCtrl.text = rounded.toString();
    if (_minDeliveryCtrl.text.isEmpty) {
      _minDeliveryCtrl.text = rounded.toString();
    }
    if (_maxWeightCtrl.text.isEmpty) {
      _maxWeightCtrl.text = rounded.toString();
    }
    _recalcDeliveryFields();
  }

  void _recalcDeliveryFields() {
    final numDel = int.tryParse(_numDeliveriesCtrl.text) ?? 0;
    final qsQty = double.tryParse(_qsQtyCtrl.text) ?? 0;
    final limitError = validateDeliveryCount(
      numDeliveries: numDel,
      packageDuration: widget.packageDuration,
      deliveryRule: _deliveryRule,
      allowedWeekdays: _allowedWeekdays,
    );
    if (limitError != null) {
      _totalQtyCtrl.clear();
      _fixedPerDeliveryCtrl.clear();
      _snack(limitError, _C.danger); // also rebuilds
      return;
    }
    if (_errorMsg.startsWith('No. of Deliveries')) _errorMsg = '';

    if (numDel <= 0 || qsQty <= 0) {
      _totalQtyCtrl.clear();
      _fixedPerDeliveryCtrl.clear();
      setState(() {});
      return;
    }
    final total = (numDel * qsQty * 10000).round() / 10000;
    _totalQtyCtrl.text = total.toString();
    _fixedPerDeliveryCtrl.text = qsQty.toString();
    setState(() {});
  }

  void _onCategoryChanged(String? catId) {
    if (catId == null) return;
    setState(() {
      _categoryId = catId;
      final days = getDaysForCategory(catId);
      final canDaily = days.length == 7;
      if (_deliveryRule == 'DAILY' && !canDaily) {
        _deliveryRule = 'WEEKDAY';
      }
      _allowedWeekdays =
          _allowedWeekdays.where((d) => days.contains(d)).toList();
    });
  }

  void _onQsProductChanged(String? qsId) {
    final item = widget.qsProducts.firstWhere(
      (e) => e['id'] == qsId,
      orElse: () => const <String, String>{},
    );
    setState(() {
      _qsProductId = item['id'] ?? '';
      _qsProductName = item['name'] ?? '';
      _qsUnit = item['unit'] ?? '';
      _qsUnitId = item['unitId'] ?? '';
      _qsUnitCtrl.text = _qsUnit;
    });
    _recalcQsQty();
  }

  void _submit() {
    if (_errorMsg.isNotEmpty) setState(() => _errorMsg = '');
    final errors = <String>[];
    if (_displayNameCtrl.text.trim().isEmpty) errors.add('Display Name');
    if (_categoryId.isEmpty) errors.add('Category');
    if (_unitId.isEmpty) errors.add('Unit');
    final prodQty = double.tryParse(_productQtyCtrl.text) ?? 0;
    if (prodQty <= 0) errors.add('Product Quantity (> 0)');
    if (_qsProductId.isEmpty) errors.add('QS Product');
    final qsQty = double.tryParse(_qsQtyCtrl.text) ?? 0;
    if (qsQty <= 0) errors.add('QS Quantity');
    if (_deliveryRule.isEmpty) errors.add('Delivery Rule');
    final numDel = int.tryParse(_numDeliveriesCtrl.text) ?? 0;
    if (numDel <= 0) errors.add('No. of Deliveries (> 0)');
    final totalQty = double.tryParse(_totalQtyCtrl.text) ?? 0;
    if (totalQty <= 0) errors.add('Total Qty');
    if (_deliveryRule == 'WEEKDAY' && _allowedWeekdays.isEmpty) {
      errors.add('At least one Allowed Weekday');
    }
    if (_deliveryRule == 'DAILY') {
      final days = getDaysForCategory(_categoryId);
      if (days.length != 7) {
        errors.add('DAILY requires category with all 7 days');
      }
    }
    if (errors.isNotEmpty) {
      _snack('Please fill: ${errors.join(', ')}', _C.danger);
      return;
    }

    final limitError = validateDeliveryCount(
      numDeliveries: numDel,
      packageDuration: widget.packageDuration,
      deliveryRule: _deliveryRule,
      allowedWeekdays: _allowedWeekdays,
    );
    if (limitError != null) {
      _snack(limitError, _C.danger);
      return;
    }

    final cat = widget.categories.firstWhere(
      (c) => c['id'] == _categoryId,
      orElse: () => {'name': widget.initial.categoryName},
    );
    final unit = widget.units.firstWhere(
      (u) => u['id'] == _unitId,
      orElse: () => {'name': widget.initial.unit},
    );
    final area = widget.areas.firstWhere(
      (a) => a['id'] == _areaId,
      orElse: () => {'name': widget.initial.areaName},
    );

    final updated = widget.initial.copyWith(
      displayName: _displayNameCtrl.text.trim(),
      tamilName: _tamilNameCtrl.text.trim(),
      aliasName: _aliasNameCtrl.text.trim(),
      categoryId: _categoryId,
      categoryName: cat['name'] ?? '',
      areaId: _areaId,
      areaName: area['name'] ?? '',
      unitId: _unitId,
      unit: unit['name'] ?? '',
      productQty: prodQty,
      description: _descCtrl.text.trim(),
      qsProductId: _qsProductId,
      qsProductName: _qsProductName,
      qsQty: qsQty,
      qsUnit: _qsUnit,
      qsUnitId: _qsUnitId,
      marketPrice: double.tryParse(_marketPriceCtrl.text) ?? 0,
      nativerPrice: double.tryParse(_nativerPriceCtrl.text) ?? 0,
      spuFromDate: _fmtYmd(_spuFrom),
      spuToDate: _fmtYmd(_spuTo),
      deliveryRule: _deliveryRule,
      allowedWeekdays: List.from(_allowedWeekdays),
      numberOfDeliveries: numDel,
      totalQty: totalQty,
      fixedPerDeliveryQty: double.tryParse(_fixedPerDeliveryCtrl.text) ?? qsQty,
      roundingUnit:
          widget.initial.roundingUnit > 0 ? widget.initial.roundingUnit : 0.25,
      minDeliveryQty: double.tryParse(_minDeliveryCtrl.text) ?? qsQty,
      maxWeightLimit: double.tryParse(_maxWeightCtrl.text) ?? qsQty,
    );
    Navigator.pop(context, updated);
  }

  // Shown INSIDE the sheet. A normal SnackBar would appear on the screen
  // behind the bottom sheet, so validation errors were never visible.
  void _snack(String msg, Color color) {
    if (!mounted) return;
    setState(() {
      _errorMsg = msg;
      _errorColor = color;
    });
  }

  @override
  Widget build(BuildContext context) {
    final availDays = getDaysForCategory(_categoryId);
    final canDaily = availDays.length == 7;

    final mq = MediaQuery.of(context);
    return Padding(
      // lifts the sheet above the keyboard
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SizedBox(
        height: mq.size.height * 0.9,
        child: Container(
          decoration: const BoxDecoration(
            color: _C.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 10),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _C.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_C.primary, _C.primaryDeep],
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.edit_rounded,
                        color: _C.white,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Edit Package Product',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _C.ink,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _C.surface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: _C.inkLight,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: _C.border),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Row 1 — Product Name (locked) | Display Name
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _textField(
                            'Product Name',
                            _productNameCtrl,
                            readOnly: true,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _textField(
                            'Display Name *',
                            _displayNameCtrl,
                            hint: 'Display name',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Row 2 — Category | Area
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _categoryDropdown()),
                        const SizedBox(width: 10),
                        Expanded(child: _areaDropdown()),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Row 3 — Description (full width)
                    _textField(
                      'Description',
                      _descCtrl,
                      hint: 'Optional',
                      maxLines: 2,
                      minLines: 2,
                    ),
                    const SizedBox(height: 12),
                    // Row A — QS Product | Product Quantity | Unit
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: _qsDropdown()),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: _textField(
                            'Product Qty *',
                            _productQtyCtrl,
                            hint: '0.00',
                            keyboardType: TextInputType.number,
                            onChanged: (_) => _recalcQsQty(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(flex: 3, child: _unitDropdown()),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Row B — QS Quantity | QS Unit
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _textField(
                            'QS Quantity *',
                            _qsQtyCtrl,
                            hint: 'Auto',
                            readOnly: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _textField(
                            'QS Unit',
                            _qsUnitCtrl,
                            readOnly: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Row C — SPU From | SPU To
                    Row(
                      children: [
                        Expanded(
                          child: _dateField('SPU From *', _spuFrom, true),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: _dateField('SPU To *', _spuTo, false)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Row D — Nativer Price | Market Price
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _textField(
                            'Nativer Price *',
                            _nativerPriceCtrl,
                            hint: '0.00',
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _textField(
                            'Market Price *',
                            _marketPriceCtrl,
                            hint: '0.00',
                            keyboardType: TextInputType.number,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Row 4 — Delivery Rule | No. of Deliveries | Total Qty
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _deliveryRuleDropdown(canDaily, availDays),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _textField(
                            'No. of Deliveries *',
                            _numDeliveriesCtrl,
                            hint: 'e.g., 26',
                            keyboardType: TextInputType.number,
                            onChanged: (_) => _recalcDeliveryFields(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _textField(
                            'Total Qty *',
                            _totalQtyCtrl,
                            hint: 'Auto',
                            readOnly: true,
                          ),
                        ),
                      ],
                    ),
                    if (_categoryId.isNotEmpty && !canDaily) ...[
                      const SizedBox(height: 6),
                      const Text(
                        'DAILY is disabled: this category does not deliver all 7 days.',
                        style: TextStyle(fontSize: 10.5, color: _C.danger),
                      ),
                    ],
                    if (_deliveryRule == 'WEEKDAY') ...[
                      const SizedBox(height: 10),
                      _weekdaySection(availDays),
                    ],
                    const SizedBox(height: 12),
                    // Row 5 — Fixed Per Delivery | Min Delivery Qty | Max Weight Limit
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _textField(
                            'Fixed Per Delivery',
                            _fixedPerDeliveryCtrl,
                            hint: 'Auto',
                            readOnly: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _textField(
                            'Min Delivery Qty',
                            _minDeliveryCtrl,
                            hint: 'e.g., 1',
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _textField(
                            'Max Weight Limit',
                            _maxWeightCtrl,
                            hint: 'e.g., 10',
                            keyboardType: TextInputType.number,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Last — Tamil Name | Alias Name
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _textField('Tamil Name', _tamilNameCtrl),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _textField('Alias Name', _aliasNameCtrl),
                        ),
                      ],
                    ),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
              if (_errorMsg.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _errorColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _errorColor.withOpacity(0.5)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: _errorColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMsg,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _errorColor,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _errorMsg = ''),
                        child: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: _errorColor,
                        ),
                      ),
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: const BoxDecoration(
                  color: _C.white,
                  border: Border(top: BorderSide(color: _C.border)),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _C.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _C.border),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _C.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: GestureDetector(
                          onTap: _submit,
                          child: Container(
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [_C.primary, _C.primaryDeep],
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'Update Product',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: _C.white,
                              ),
                            ),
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
      ),
    );
  }

  Widget _categoryDropdown() => _SearchSelect(
    label: 'Category *',
    hint: 'Search / select category',
    items:
        widget.categories
            .map((c) => _SelItem(c['id'] ?? '', c['name'] ?? ''))
            .toList(),
    selectedId: _categoryId,
    clearable: false,
    onChanged: (id) => _onCategoryChanged(id),
  );

  Widget _areaDropdown() => _SearchSelect(
    label: 'Area',
    hint: 'Search / select area',
    items:
        widget.areas
            .map((a) => _SelItem(a['id'] ?? '', a['name'] ?? ''))
            .toList(),
    selectedId: _areaId,
    onChanged: (id) => setState(() => _areaId = id),
  );

  Widget _unitDropdown() => _SearchSelect(
    label: 'Unit *',
    hint: 'Search unit',
    items:
        widget.units
            .map((u) => _SelItem(u['id'] ?? '', u['name'] ?? ''))
            .toList(),
    selectedId: _unitId,
    clearable: false,
    onChanged: (id) {
      setState(() => _unitId = id);
      _recalcQsQty();
    },
  );

  Widget _qsDropdown() => _SearchSelect(
    label: 'QS Product *',
    hint: 'Search QS product',
    items:
        widget.qsProducts
            .map((q) => _SelItem(q['id'] ?? '', q['name'] ?? ''))
            .toList(),
    selectedId: _qsProductId,
    clearable: false,
    onChanged: (id) => _onQsProductChanged(id),
  );

  // Plain dropdown (only 2 choices, so no search needed)
  Widget _deliveryRuleDropdown(bool canDaily, List<String> availDays) {
    return _fieldWrapper(
      'Delivery Rule *',
      Container(
        height: _kFieldH,
        alignment: Alignment.center,
        padding: const EdgeInsets.only(left: 12, right: 8),
        decoration: BoxDecoration(
          color: _C.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _C.border),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: _deliveryRule.isEmpty ? null : _deliveryRule,
            hint: const Text(
              'Select',
              style: TextStyle(fontSize: 12, color: _C.inkLighter),
            ),
            isExpanded: true,
            isDense: true,
            icon: const Icon(
              Icons.expand_more_rounded,
              size: 18,
              color: _C.inkLight,
            ),
            items: [
              DropdownMenuItem(
                value: 'DAILY',
                enabled: canDaily,
                child: Text(
                  'DAILY',
                  style: TextStyle(
                    fontSize: 12,
                    color: canDaily ? _C.ink : _C.inkLighter,
                  ),
                ),
              ),
              const DropdownMenuItem(
                value: 'WEEKDAY',
                child: Text(
                  'WEEKDAY',
                  style: TextStyle(fontSize: 12, color: _C.ink),
                ),
              ),
            ],
            onChanged: (v) {
              if (v == 'DAILY' && !canDaily) {
                _snack('DAILY requires 7-day delivery', _C.warning);
                return;
              }
              setState(() => _deliveryRule = v ?? '');
              _recalcDeliveryFields();
            },
          ),
        ),
      ),
    );
  }

  Widget _weekdaySection(List<String> availDays) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _C.primarySoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _C.primary.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text.rich(
            TextSpan(
              text: 'Allowed Weekdays',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: _C.primary,
              ),
              children: [
                TextSpan(text: ' *', style: TextStyle(color: _C.danger)),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            availDays.length < 7
                ? '⚠️ Only ${availDays.join(', ')} available'
                : '✅ All 7 days available',
            style: const TextStyle(fontSize: 10.5, color: _C.inkLight),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children:
                _kAllDays.map((day) {
                  final isAvail = availDays.contains(day);
                  final isSel = _allowedWeekdays.contains(day);
                  return GestureDetector(
                    onTap:
                        isAvail
                            ? () {
                              setState(() {
                                if (isSel) {
                                  _allowedWeekdays.remove(day);
                                } else {
                                  _allowedWeekdays.add(day);
                                }
                              });
                              _recalcDeliveryFields();
                            }
                            : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color:
                            isSel
                                ? _C.primary
                                : isAvail
                                ? _C.white
                                : _C.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSel ? _C.primary : _C.border,
                        ),
                      ),
                      child: Text(
                        day.substring(0, 3),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color:
                              isSel
                                  ? _C.white
                                  : isAvail
                                  ? _C.ink
                                  : _C.inkLighter,
                        ),
                      ),
                    ),
                  );
                }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _textField(
    String label,
    TextEditingController ctrl, {
    String hint = '',
    TextInputType? keyboardType,
    bool readOnly = false,
    int maxLines = 1,
    int? minLines,
    ValueChanged<String>? onChanged,
  }) {
    final multiline = maxLines != 1;
    final field = TextField(
      controller: ctrl,
      keyboardType: keyboardType,
      readOnly: readOnly,
      // single-line boxes must EXPAND to fill the fixed-height SizedBox,
      // otherwise only the text line (~20px) is drawn, not the whole box
      expands: !multiline,
      maxLines: multiline ? maxLines : null,
      minLines: multiline ? minLines : null,
      onChanged: onChanged,
      textAlignVertical:
          multiline ? TextAlignVertical.top : TextAlignVertical.center,
      style: const TextStyle(fontSize: 13, color: _C.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 12, color: _C.inkLighter),
        filled: true,
        fillColor: readOnly ? const Color(0xFFF3F4F6) : _C.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _C.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _C.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _C.primary),
        ),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: multiline ? 12 : 0,
        ),
      ),
    );
    return _fieldWrapper(
      label,
      multiline ? field : SizedBox(height: _kFieldH, child: field),
    );
  }

  Widget _fieldWrapper(String label, Widget child) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_fieldLabel(label), const SizedBox(height: 5), child],
    );
  }

  Widget _dateField(String label, DateTime date, bool isFrom) {
    return _fieldWrapper(
      label,
      GestureDetector(
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: date,
            firstDate:
                date.isBefore(DateTime.now().subtract(const Duration(days: 30)))
                    ? date
                    : DateTime.now().subtract(const Duration(days: 30)),
            lastDate:
                date.isAfter(DateTime.now().add(const Duration(days: 365 * 2)))
                    ? date
                    : DateTime.now().add(const Duration(days: 365 * 2)),
          );
          if (picked != null) {
            setState(() {
              if (isFrom) {
                _spuFrom = picked;
              } else {
                _spuTo = picked;
              }
            });
          }
        },
        child: Container(
          height: _kFieldH,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: _C.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _C.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _fmtDmy(date),
                  style: const TextStyle(fontSize: 13, color: _C.ink),
                ),
              ),
              const Icon(
                Icons.calendar_today_rounded,
                size: 14,
                color: _C.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SEARCHABLE SELECT — identical to the one in add_package_screen.dart
// (type to filter, tap to pick)
// ─────────────────────────────────────────────────────────────────────────────

class _SelItem {
  final String id;
  final String label;
  final bool enabled;
  const _SelItem(this.id, this.label, {this.enabled = true});
}

class _SearchSelect extends StatefulWidget {
  final String label;
  final String hint;
  final List<_SelItem> items;
  final String selectedId;
  final ValueChanged<String> onChanged;
  final void Function(_SelItem item)? onDisabledTap;
  final bool clearable;
  final bool compact;

  const _SearchSelect({
    required this.label,
    required this.hint,
    required this.items,
    required this.selectedId,
    required this.onChanged,
    this.onDisabledTap,
    this.clearable = true,
    this.compact = false,
  });

  @override
  State<_SearchSelect> createState() => _SearchSelectState();
}

class _SearchSelectState extends State<_SearchSelect> {
  TextEditingController? _ctrl;
  FocusNode? _focus;
  bool _internal = false; // change came from the user typing / picking

  String _labelFor(String id) {
    for (final i in widget.items) {
      if (i.id == id) return i.label;
    }
    return '';
  }

  void _emit(String id) {
    _internal = true;
    widget.onChanged(id);
    WidgetsBinding.instance.addPostFrameCallback((_) => _internal = false);
  }

  // when focus leaves, show exactly what is selected (no half-typed text)
  void _onFocusChange() {
    final f = _focus;
    final c = _ctrl;
    if (f == null || c == null || f.hasFocus) return;
    final name = _labelFor(widget.selectedId);
    if (c.text != name) c.text = name;
  }

  @override
  void didUpdateWidget(covariant _SearchSelect old) {
    super.didUpdateWidget(old);
    // value changed from OUTSIDE → refresh text
    if (old.selectedId != widget.selectedId && !_internal) {
      final name = _labelFor(widget.selectedId);
      final c = _ctrl;
      if (c != null && c.text != name) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) c.text = name;
        });
      }
    }
  }

  @override
  void dispose() {
    _focus?.removeListener(_onFocusChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hPad = widget.compact ? 8.0 : 12.0;
    final sufW = widget.compact ? 24.0 : 36.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(widget.label),
        const SizedBox(height: 5),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Autocomplete<_SelItem>(
              initialValue: TextEditingValue(
                text: _labelFor(widget.selectedId),
              ),
              displayStringForOption: (o) => o.label,
              optionsBuilder: (value) {
                final q = value.text.trim().toLowerCase();
                // empty, or showing the current pick → list everything
                if (q.isEmpty ||
                    (widget.selectedId.isNotEmpty &&
                        value.text == _labelFor(widget.selectedId))) {
                  return widget.items;
                }
                return widget.items.where(
                  (i) => i.label.toLowerCase().contains(q),
                );
              },
              onSelected: (o) => _emit(o.id),
              fieldViewBuilder: (context, ctrl, focus, onSubmit) {
                _ctrl = ctrl;
                if (_focus != focus) {
                  _focus?.removeListener(_onFocusChange);
                  _focus = focus;
                  focus.addListener(_onFocusChange);
                }
                return SizedBox(
                  height: _kFieldH,
                  child: Stack(
                    children: [
                      TextField(
                        controller: ctrl,
                        focusNode: focus,
                        expands: true,
                        maxLines: null,
                        textAlignVertical: TextAlignVertical.center,
                        style: TextStyle(
                          fontSize: widget.compact ? 12 : 13,
                          color: _C.ink,
                        ),
                        onChanged: (t) {
                          // typing again after a pick invalidates that pick
                          if (widget.selectedId.isNotEmpty &&
                              t != _labelFor(widget.selectedId)) {
                            _emit('');
                          }
                        },
                        onSubmitted: (_) => onSubmit(),
                        decoration: InputDecoration(
                          hintText: widget.hint,
                          hintStyle: TextStyle(
                            fontSize: widget.compact ? 11.5 : 12,
                            color: _C.inkLighter,
                          ),
                          filled: true,
                          fillColor: _C.surface,
                          isDense: true,
                          contentPadding: EdgeInsets.only(
                            left: hPad,
                            right: sufW,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _C.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _C.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(color: _C.primary),
                          ),
                        ),
                      ),
                      // arrow / clear icon, centred vertically on its own
                      Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        width: sufW,
                        child: ValueListenableBuilder<TextEditingValue>(
                          valueListenable: ctrl,
                          builder: (_, v, __) {
                            if (!widget.clearable || v.text.isEmpty) {
                              return IgnorePointer(
                                child: Center(
                                  child: Icon(
                                    Icons.expand_more_rounded,
                                    size: widget.compact ? 16 : 18,
                                    color: _C.inkLight,
                                  ),
                                ),
                              );
                            }
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                ctrl.clear();
                                _emit('');
                              },
                              child: const Center(
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: _C.inkLight,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
              optionsViewBuilder: (context, onSel, options) {
                final list = options.toList();
                return Align(
                  alignment: Alignment.topLeft,
                  child: Material(
                    elevation: 4,
                    color: _C.white,
                    borderRadius: BorderRadius.circular(10),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: 220,
                        minWidth: width,
                        maxWidth: width,
                      ),
                      child:
                          list.isEmpty
                              ? const Padding(
                                padding: EdgeInsets.all(14),
                                child: Text(
                                  'No matches',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _C.inkLighter,
                                  ),
                                ),
                              )
                              : ListView.builder(
                                padding: EdgeInsets.zero,
                                shrinkWrap: true,
                                itemCount: list.length,
                                itemBuilder: (_, i) {
                                  final o = list[i];
                                  return InkWell(
                                    onTap: () {
                                      if (o.enabled) {
                                        onSel(o);
                                      } else {
                                        widget.onDisabledTap?.call(o);
                                      }
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 11,
                                      ),
                                      child: Text(
                                        o.label,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color:
                                              o.enabled
                                                  ? _C.ink
                                                  : _C.inkLighter,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────────────────

String _p2(int n) => n.toString().padLeft(2, '0');

// Field label — a trailing '*' is drawn in red
Widget _fieldLabel(String label) {
  const style = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w700,
    color: _C.ink,
  );
  final t = label.trimRight();
  if (t.endsWith('*')) {
    final base = t.substring(0, t.length - 1).trimRight();
    return Text.rich(
      TextSpan(
        text: base,
        style: style,
        children: const [
          TextSpan(text: ' *', style: TextStyle(color: _C.danger)),
        ],
      ),
    );
  }
  return Text(label, style: style);
}

// API format (yyyy-MM-dd) — used when sending data to the server
String _fmtYmd(DateTime d) => '${d.year}-${_p2(d.month)}-${_p2(d.day)}';

// Display format (dd-MM-yyyy) — used on screen
String _fmtDmy(DateTime d) => '${_p2(d.day)}-${_p2(d.month)}-${d.year}';

String _fmtQty(double q) {
  if (q == q.roundToDouble()) return q.toInt().toString();
  return q
      .toStringAsFixed(2)
      .replaceAll(RegExp(r'0+$'), '')
      .replaceAll(RegExp(r'\.$'), '');
}

extension _IterExt<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
