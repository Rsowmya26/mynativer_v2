// lib/screens/package/add_package_screen.dart
//
// Add Package Screen — mirrors add_package.php
// Loads CategoryAvailableDays.json directly from assets (Method 1).
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import '../Products/product_icon_slots.dart';
import '../Products/png_upload_guard.dart';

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

// ─────────────────────────────────────────────────────────────────────────────
// JSON DATA (loaded once globally)
// ─────────────────────────────────────────────────────────────────────────────

/// Map: category_id -> List of available weekday names
Map<String, List<String>> gCategoryAvailDays = {};
bool gCategoryAvailDaysLoaded = false;

Future<void> loadCategoryAvailableDaysOnce() async {
  if (gCategoryAvailDaysLoaded) return;
  try {
    final raw = await rootBundle.loadString(
      'assets/data/CategoryAvailableDays.json',
    );
    final List<dynamic> arr = json.decode(raw);
    gCategoryAvailDays = {};
    for (final item in arr) {
      final m = (item as Map).cast<String, dynamic>();
      final id = m['category_id']?.toString() ?? '';
      final days =
          (m['available_days'] as List?)?.map((e) => e.toString()).toList() ??
          const <String>[];
      if (id.isNotEmpty) gCategoryAvailDays[id] = days;
    }
  } catch (e) {
    debugPrint('CategoryAvailableDays.json load failed: $e');
    gCategoryAvailDays = {};
  }
  gCategoryAvailDaysLoaded = true;
}

List<String> getDaysForCategory(String categoryId) {
  final days = gCategoryAvailDays[categoryId];
  if (days != null && days.isNotEmpty) return days;
  return _kAllDays;
}

bool canUseDailyForCategory(String categoryId) {
  return getDaysForCategory(categoryId).length == 7;
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class PkgProductDraft {
  final String tempId;
  final String productId;
  final String productName;
  final String displayName;
  final String tamilName;
  final String aliasName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unit;
  final double productQty;
  final String description;
  final String areaId;
  final String areaName;
  final String qsProductId;
  final String qsProductName;
  final double qsQty;
  final String qsUnit;
  final String qsUnitId;
  final double marketPrice;
  final double nativerPrice;
  final String spuFromDate;
  final String spuToDate;
  final String deliveryRule;
  final List<String> allowedWeekdays;
  final int numberOfDeliveries;
  final double totalQty;
  final double fixedPerDeliveryQty;
  final double roundingUnit;
  final double minDeliveryQty;
  final double maxWeightLimit;

  PkgProductDraft({
    required this.tempId,
    this.productId = '',
    required this.productName,
    required this.displayName,
    this.tamilName = '',
    this.aliasName = '',
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unit,
    required this.productQty,
    this.description = '',
    this.areaId = '',
    this.areaName = '',
    required this.qsProductId,
    required this.qsProductName,
    required this.qsQty,
    required this.qsUnit,
    required this.qsUnitId,
    required this.marketPrice,
    required this.nativerPrice,
    required this.spuFromDate,
    required this.spuToDate,
    required this.deliveryRule,
    required this.allowedWeekdays,
    required this.numberOfDeliveries,
    required this.totalQty,
    required this.fixedPerDeliveryQty,
    this.roundingUnit = 0.25,
    required this.minDeliveryQty,
    required this.maxWeightLimit,
  });

  PkgProductDraft copyWith({
    String? productName,
    String? displayName,
    String? tamilName,
    String? aliasName,
    String? categoryId,
    String? categoryName,
    String? unitId,
    String? unit,
    double? productQty,
    String? description,
    String? areaId,
    String? areaName,
    String? qsProductId,
    String? qsProductName,
    double? qsQty,
    String? qsUnit,
    String? qsUnitId,
    double? marketPrice,
    double? nativerPrice,
    String? spuFromDate,
    String? spuToDate,
    String? deliveryRule,
    List<String>? allowedWeekdays,
    int? numberOfDeliveries,
    double? totalQty,
    double? fixedPerDeliveryQty,
    double? roundingUnit,
    double? minDeliveryQty,
    double? maxWeightLimit,
  }) {
    return PkgProductDraft(
      tempId: tempId,
      productId: productId,
      productName: productName ?? this.productName,
      displayName: displayName ?? this.displayName,
      tamilName: tamilName ?? this.tamilName,
      aliasName: aliasName ?? this.aliasName,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      unitId: unitId ?? this.unitId,
      unit: unit ?? this.unit,
      productQty: productQty ?? this.productQty,
      description: description ?? this.description,
      areaId: areaId ?? this.areaId,
      areaName: areaName ?? this.areaName,
      qsProductId: qsProductId ?? this.qsProductId,
      qsProductName: qsProductName ?? this.qsProductName,
      qsQty: qsQty ?? this.qsQty,
      qsUnit: qsUnit ?? this.qsUnit,
      qsUnitId: qsUnitId ?? this.qsUnitId,
      marketPrice: marketPrice ?? this.marketPrice,
      nativerPrice: nativerPrice ?? this.nativerPrice,
      spuFromDate: spuFromDate ?? this.spuFromDate,
      spuToDate: spuToDate ?? this.spuToDate,
      deliveryRule: deliveryRule ?? this.deliveryRule,
      allowedWeekdays: allowedWeekdays ?? this.allowedWeekdays,
      numberOfDeliveries: numberOfDeliveries ?? this.numberOfDeliveries,
      totalQty: totalQty ?? this.totalQty,
      fixedPerDeliveryQty: fixedPerDeliveryQty ?? this.fixedPerDeliveryQty,
      roundingUnit: roundingUnit ?? this.roundingUnit,
      minDeliveryQty: minDeliveryQty ?? this.minDeliveryQty,
      maxWeightLimit: maxWeightLimit ?? this.maxWeightLimit,
    );
  }
}

class _CategoryItem {
  final String id;
  final String name;
  const _CategoryItem({required this.id, required this.name});
}

class _UnitItem {
  final String id;
  final String name;
  const _UnitItem({required this.id, required this.name});
}

class _AreaItem {
  final String id;
  final String name;
  const _AreaItem({required this.id, required this.name});
}

class _QsProductItem {
  final String id;
  final String name;
  final String unit;
  final String unitId;
  const _QsProductItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.unitId,
  });
}

// A locally picked image waiting to be uploaded after the package is saved.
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

class AddPackageScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  const AddPackageScreen({super.key, required this.employee});

  @override
  State<AddPackageScreen> createState() => _AddPackageScreenState();
}

class _AddPackageScreenState extends State<AddPackageScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService();
  late final TabController _tabCtrl;

  // ── Icons (up to 4) & Banner ────────────────────────────────────────────
  // Picked here and held in memory; uploaded right after create_package
  // succeeds, using the new package's plain product_id. Each icon is sent with
  // its own file name; the backend decides the icon number.
  final List<Uint8List?> _iconSlots = List<Uint8List?>.filled(
    kMaxProductIcons,
    null,
  );
  final List<String> _iconNames = List<String>.filled(kMaxProductIcons, '');
  bool get _hasPickedIcon => _iconSlots.any((b) => b != null);
  _PickedImage? _bannerPick;

  String _employeeId = '';
  String _staffName = '';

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
  DateTime _spuFromDate = DateTime.now();
  DateTime _spuToDate = DateTime.now().add(const Duration(days: 7));
  bool _isInternalListing = false;
  bool _isAppListing = false;

  List<_CategoryItem> _categories = [];
  List<_UnitItem> _units = [];
  List<_AreaItem> _areas = [];
  List<_QsProductItem> _qsProducts = [];

  final List<PkgProductDraft> _products = [];
  bool _saving = false;
  bool _loading = true;

  // ── Server-side create errors ─────────────────────────────────────────────
  // Per-product errors returned by create_package, keyed by the normalised
  // product name. Cleared when the product is edited or on the next save.
  final Map<String, String> _productErrors = {};
  // Error for the package's own name (e.g. "already exists").
  String? _pkgNameError;

  String _norm(String s) => s.trim().toLowerCase();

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
    await _loadDropdowns();
    if (!mounted) return;
    setState(() => _loading = false);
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
                (e) => _CategoryItem(
                  id: e['category_id']?.toString() ?? '',
                  name: e['category_name']?.toString() ?? '',
                ),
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
                (e) => _UnitItem(
                  id: e['unit_id']?.toString() ?? '',
                  name: e['unit_name']?.toString() ?? '',
                ),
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
                (e) => _AreaItem(
                  id: e['area_id']?.toString() ?? '',
                  name: e['area_name']?.toString() ?? '',
                ),
              )
              .toList();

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
                (e) => _QsProductItem(
                  id: e['product_id']?.toString() ?? '',
                  name: e['product_name']?.toString() ?? '',
                  unit: e['unit']?.toString() ?? '',
                  unitId: e['unit_id']?.toString() ?? '',
                ),
              )
              .toList();

      if (mounted) setState(() {});
    } catch (e) {
      _snack('Failed to load dropdowns: $e', _C.danger);
    }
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

  Future<void> _openProductModal({int? editIndex}) async {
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
            (_) => _ProductModal(
              categories: _categories,
              units: _units,
              areas: _areas,
              qsProducts: _qsProducts,
              packageDuration: int.tryParse(_durationCtrl.text) ?? 0,
              initial: editIndex != null ? _products[editIndex] : null,
            ),
      );
      if (result == null || !mounted) return;
      setState(() {
        if (editIndex != null) {
          _productErrors.remove(_norm(_products[editIndex].productName));
          _products[editIndex] = result;
        } else {
          _products.add(result);
        }
      });
    } catch (e, st) {
      debugPrint('Open product modal failed: $e\n$st');
      _snack('Could not open Add Product: $e', _C.danger);
    } finally {
      _openingModal = false;
    }
  }

  void _removeProduct(int index) {
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: _C.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text('Remove Product?'),
            content: Text(
              'Remove "${_products[index].productName}" from the package?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  setState(() => _products.removeAt(index));
                },
                child: const Text('Remove', style: TextStyle(color: _C.danger)),
              ),
            ],
          ),
    );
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
      _snack(
        'DAILY products deliver every day and cannot be moved.',
        _C.warning,
      );
      return;
    }
    setState(() {
      final days = [...prod.allowedWeekdays];
      days.remove(fromDay);
      if (!days.contains(toDay)) days.add(toDay);
      _products[idx] = prod.copyWith(allowedWeekdays: days);
    });
  }

  Future<void> _save() async {
    final errors = <String>[];
    if (_pkgNameCtrl.text.trim().isEmpty) errors.add('Package Name');
    if (_displayNameCtrl.text.trim().isEmpty) errors.add('Display Name');
    if (_descriptionCtrl.text.trim().isEmpty) errors.add('Description');
    final duration = int.tryParse(_durationCtrl.text) ?? 0;
    if (duration <= 0) errors.add('Package Duration (> 0)');
    final nativer = double.tryParse(_nativerPriceCtrl.text) ?? 0;
    if (nativer <= 0) errors.add('Package Price');
    if (_products.isEmpty) errors.add('At least one Package Product');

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
      _pkgNameError = null;
    });

    try {
      final packageDetails = <String, List<Map<String, dynamic>>>{};
      final sched = _buildSchedule();
      for (final entry in sched.entries) {
        if (entry.value.isEmpty) continue;
        packageDetails[entry.key] =
            entry.value
                .map(
                  (p) => {
                    'product_id': p.tempId,
                    'product_name':
                        p.displayName.isNotEmpty
                            ? p.displayName
                            : p.productName,
                    'product_qty': p.productQty.toString(),
                    'qs_qty': p.qsQty.toString(),
                    'qs_unit': p.qsUnit,
                    'unit': p.unit,
                    'delivery_rule': p.deliveryRule,
                  },
                )
                .toList();
      }

      final pkgProductsList =
          _products
              .map(
                (p) => {
                  'type': 'Package_Product',
                  'product_name': p.productName,
                  'display_name': p.displayName,
                  'tamil_name': p.tamilName,
                  'alias_name': p.aliasName,
                  'category_id': p.categoryId,
                  'category_name': p.categoryName,
                  'unit_id': p.unitId,
                  'unit': p.unit,
                  'product_qty': p.productQty.toString(),
                  'description': p.description,
                  'area_id': p.areaId,
                  'area': p.areaName,
                  'qs_product_id': p.qsProductId,
                  'qs_product_name': p.qsProductName,
                  'qs_unit': p.qsUnit,
                  'qs_qty': p.qsQty.toString(),
                  'market_price': p.marketPrice,
                  'pmn_price': 0,
                  'nativer_price': p.nativerPrice,
                  'spu_from_date': p.spuFromDate,
                  'spu_to_date': p.spuToDate,
                  'staff_id': _employeeId,
                  if (_staffName.isNotEmpty) 'staff_name': _staffName,
                  'delivery_rule': p.deliveryRule,
                  'allowed_weekdays': p.allowedWeekdays,
                  'total_qty': p.totalQty,
                  'fixed_per_delivery_qty': p.fixedPerDeliveryQty,
                  'rounding_unit': p.roundingUnit,
                  'min_delivery_qty': p.minDeliveryQty,
                  'max_weight_limit': p.maxWeightLimit,
                },
              )
              .toList();

      final area = _areas.firstWhere(
        (a) => a.id == _areaId,
        orElse: () => const _AreaItem(id: '', name: ''),
      );
      final mainPkg = {
        'type': 'Package',
        'product_name': _pkgNameCtrl.text.trim(),
        'display_name': _displayNameCtrl.text.trim(),
        'tamil_name': _tamilNameCtrl.text.trim(),
        'alias_name': _aliasNameCtrl.text.trim(),
        'category_id': 'PCID_00025',
        'category_name': 'Package',
        'unit_id': 'PKG',
        'unit': 'Package',
        'product_qty': '1',
        'description': _descriptionCtrl.text.trim(),
        'area_id': _areaId,
        'area': area.name,
        'qs_product_id': 'QPID_01406',
        'qs_product_name': 'Package',
        'qs_unit': 'Count',
        'qs_unit_id': 'UID_00004',
        'qs_qty': '1',
        'market_price': double.tryParse(_marketPriceCtrl.text) ?? 0,
        'nativer_price': nativer,
        'spu_from_date': _fmtYmd(_spuFromDate),
        'spu_to_date': _fmtYmd(_spuToDate),
        'staff_id': _employeeId,
        if (_staffName.isNotEmpty) 'staff_name': _staffName,
        'package_duration': duration,
        'product_price_limit':
            double.tryParse(_productPriceLimitCtrl.text) ?? 0,
        'buffer': double.tryParse(_bufferCtrl.text) ?? 0,
        'is_internal_listing': _isInternalListing ? 1 : 0,
        'is_app_listing': _isAppListing ? 1 : 0,
        'package_details': packageDetails,
      };

      final resp = await _api.callApi(
        requestTag: 'create_package',
        vcon: {
          'products': [...pkgProductsList, mainPkg],
          'app': 'base_access',
          'is_web_console': true,
        },
        requireAuth: true,
      );

      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};
      if (content['error'] == true) {
        _handleCreateFailure(content);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Package created! ${content['success_count'] ?? ''} products processed.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: _C.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
        await _uploadPickedMedia(content);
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
  // on the failed product row / package name field.
  void _handleCreateFailure(Map content) {
    final message =
        content['message']?.toString() ?? 'Failed to create package';

    // Collect (productName -> error) pairs from failed_products.
    final failures = <MapEntry<String, String>>[];
    final raw = content['failed_products'];
    if (raw is List) {
      for (final f in raw) {
        if (f is Map) {
          final name = f['product_name']?.toString().trim() ?? '';
          failures.add(
            MapEntry(
              name.isNotEmpty ? name : 'Unknown product',
              f['error']?.toString() ?? 'Unknown error',
            ),
          );
        }
      }
    }

    // Nothing structured to show -> fall back to the plain message.
    if (failures.isEmpty) {
      _snack(message, _C.danger);
      return;
    }

    final pkgKey = _norm(_pkgNameCtrl.text);
    final productErrors = <String, String>{};
    String? pkgErr;

    for (final f in failures) {
      final key = _norm(f.key);
      if (key == pkgKey) pkgErr = f.value;
      for (final p in _products) {
        if (_norm(p.productName) == key) {
          productErrors[key] = f.value;
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _productErrors
        ..clear()
        ..addAll(productErrors);
      _pkgNameError = pkgErr;
    });

    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: _C.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.error_outline_rounded, color: _C.danger),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Couldn\'t create package',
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
                      '${failures.length} product${failures.length > 1 ? 's' : ''} failed:',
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
                if (_hasPickedIcon || _bannerPick != null) ...[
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

  // ── Tab 1: everything that was on the old single page ──────────────────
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
                picked: _iconSlots,
                onPick: _pickIcon,
                onClear: _clearIcon,
              ),
              const SizedBox(height: 8),
              const Text(
                'Uploaded automatically after the package is created',
                style: TextStyle(fontSize: 11.5, color: _C.inkLight),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _card(
            icon: Icons.view_carousel_outlined,
            title: 'Package Banner',
            children: [
              _imagePickerBox(
                pick: _bannerPick,
                height: 150,
                square: false,
                emptyLabel: 'Tap to select package banner',
                onPick: _pickBanner,
                onClear: () => setState(() => _bannerPick = null),
              ),
            ],
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _imagePickerBox({
    required _PickedImage? pick,
    required double height,
    required bool square,
    required String emptyLabel,
    required VoidCallback onPick,
    required VoidCallback onClear,
  }) {
    if (pick == null) {
      return GestureDetector(
        onTap: onPick,
        child: Container(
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
                emptyLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _C.inkLight,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Picked: tap the preview to change it, ✕ (top-right) deletes it.
    return Stack(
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
    );
  }

  /// Icon slot (1..4): pick a PNG and keep it in memory until the package
  /// has been created.
  Future<void> _pickIcon(int slot) async {
    try {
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
      if (!mounted) return;
      setState(() {
        _iconSlots[slot - 1] = bytes;
        _iconNames[slot - 1] = file.name;
      });
    } catch (e) {
      _snack('Failed to pick image: ${e.toString()}', _C.danger);
    }
  }

  void _clearIcon(int slot) {
    setState(() {
      _iconSlots[slot - 1] = null;
      _iconNames[slot - 1] = '';
    });
  }

  Future<void> _pickBanner() async {
    final XFile? file = await ImagePicker().pickImage(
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
    String dims = '';
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      dims = '${frame.image.width} × ${frame.image.height} px';
    } catch (_) {}

    final name = file.name.isNotEmpty ? file.name : 'banner.jpg';
    final pick = _PickedImage(bytes: bytes, name: name, size: size, dims: dims);
    if (!mounted) return;
    setState(() => _bannerPick = pick);
  }

  /// Returns the product_id of the `created_products` entry whose `type` is
  /// exactly 'Package'. Entries of any other type (e.g. 'Package_Product')
  /// are skipped completely. Empty string if there is none.
  String _extractPackageProductId(Map<String, dynamic> content) {
    final created = content['created_products'];
    if (created is List) {
      for (final e in created) {
        if (e is Map && e['type']?.toString() == 'Package') {
          return e['product_id']?.toString() ?? '';
        }
      }
    }
    return '';
  }

  /// Uploads the icons / banner chosen in the second tab. Runs after the
  /// package has been created; failures are reported but never undo the save.
  Future<void> _uploadPickedMedia(Map<String, dynamic> content) async {
    if (!_hasPickedIcon && _bannerPick == null) return;

    final productId = _extractPackageProductId(content);
    if (productId.isEmpty) {
      _snack(
        'Package saved, but its id was not returned — upload the icon / '
        'banner from the package list.',
        _C.warning,
      );
      return;
    }

    final failed = <String>[];
    if (_hasPickedIcon) {
      final failedIcons = <int>[];
      for (int i = 0; i < _iconSlots.length; i++) {
        final bytes = _iconSlots[i];
        if (bytes == null) continue;
        try {
          await _api.uploadProductIcon(
            productId, // plain package product id
            bytes,
            _iconNames[i], // original file name; backend sets the number
          );
        } catch (_) {
          failedIcons.add(i + 1);
        }
      }
      markProductIconsChanged();
      if (failedIcons.isNotEmpty) {
        failed.add('Icon ${failedIcons.join(', ')} failed to upload');
      }
    }
    if (_bannerPick != null) {
      try {
        await _api.uploadPackageBanner(
          productId: productId,
          type: 'spu',
          id: productId,
          imageBytes: _bannerPick!.bytes,
          fileName: _bannerPick!.name,
        );
      } catch (e) {
        failed.add('Banner: ${e.toString().replaceFirst('Exception: ', '')}');
      }
    }
    if (failed.isNotEmpty) {
      _snack(
        'Package saved, but upload failed — ${failed.join(' | ')}',
        _C.warning,
      );
    }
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
            child: const Icon(Icons.add_box_rounded, color: _C.white, size: 18),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Add New Package',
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
          errorText: _pkgNameError,
          onChanged: (_) {
            if (_pkgNameError != null) setState(() => _pkgNameError = null);
          },
        ),
        const SizedBox(height: 10),
        _textField(
          'Display Name *',
          _displayNameCtrl,
          hint: 'Enter display name',
        ),
        const SizedBox(height: 10),
        _textField(
          'Description *',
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
        Row(
          children: [
            const Expanded(
              child: Text(
                'Package Products',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _C.ink,
                ),
              ),
            ),
            GestureDetector(
              onTap: () => _openProductModal(),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_C.primary, _C.primaryDeep],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 14, color: _C.white),
                    SizedBox(width: 4),
                    Text(
                      'Package Product',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _C.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${_products.length} product${_products.length != 1 ? 's' : ''} added',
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No products added yet',
                        style: TextStyle(
                          fontSize: 13,
                          color: _C.inkLight,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Tap "Add Product" to get started',
                        style: TextStyle(fontSize: 11, color: _C.inkLighter),
                      ),
                    ],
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
    final rowError = _productErrors[_norm(p.productName)];
    final isDaily = p.deliveryRule == 'DAILY';
    final daysStr =
        isDaily
            ? 'All Days'
            : p.allowedWeekdays.map((d) => d.substring(0, 3)).join(', ');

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
          IconButton(
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: _C.danger,
            ),
            onPressed: () => _removeProduct(index),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // DAY-WISE DELIVERY SCHEDULE — 7 square day boxes (3 per row), same look
  // as the day cards in the Package Order screen.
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
                                'Save Package',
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
    String? errorText,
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
            decoration: _inputDeco(
              hint,
              tight: maxLines == 1,
              error: errorText != null,
            ),
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 2),
            child: Text(
              errorText,
              style: const TextStyle(fontSize: 11, color: _C.danger),
            ),
          ),
      ],
    );
  }

  InputDecoration _inputDeco(
    String hint, {
    bool tight = false,
    bool error = false,
  }) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontSize: 12, color: _C.inkLighter),
    filled: true,
    fillColor: _C.surface,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: error ? _C.danger : _C.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: error ? _C.danger : _C.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: error ? _C.danger : _C.primary),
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
    items: _areas.map((a) => _SelItem(a.id, a.name)).toList(),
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
// PRODUCT MODAL
// ─────────────────────────────────────────────────────────────────────────────

class _ProductModal extends StatefulWidget {
  final List<_CategoryItem> categories;
  final List<_UnitItem> units;
  final List<_AreaItem> areas;
  final List<_QsProductItem> qsProducts;
  final int packageDuration;
  final PkgProductDraft? initial;

  const _ProductModal({
    required this.categories,
    required this.units,
    required this.areas,
    required this.qsProducts,
    required this.packageDuration,
    this.initial,
  });

  @override
  State<_ProductModal> createState() => _ProductModalState();
}

class _ProductModalState extends State<_ProductModal> {
  final _productNameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _tamilNameCtrl = TextEditingController();
  final _aliasNameCtrl = TextEditingController();
  final _productQtyCtrl = TextEditingController();
  final _marketPriceCtrl = TextEditingController();
  final _nativerPriceCtrl = TextEditingController();
  final _qsQtyCtrl = TextEditingController();
  final _numDeliveriesCtrl = TextEditingController();
  final _totalQtyCtrl = TextEditingController();
  final _fixedPerDeliveryCtrl = TextEditingController();
  final _minDeliveryCtrl = TextEditingController();
  final _maxWeightCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  String _categoryId = '';
  String _areaId = '';
  String _unitId = '';
  String _qsProductId = '';
  String _qsProductName = '';
  String _qsUnit = '';
  String _qsUnitId = '';
  String _deliveryRule = '';
  List<String> _allowedWeekdays = [];
  DateTime _spuFrom = DateTime.now();
  DateTime _spuTo = DateTime.now().add(const Duration(days: 365));
  final _qsUnitCtrl = TextEditingController();
  String _errorMsg = '';
  Color _errorColor = _C.danger;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      final p = widget.initial!;
      _productNameCtrl.text = p.productName;
      _displayNameCtrl.text = p.displayName;
      _tamilNameCtrl.text = p.tamilName;
      _aliasNameCtrl.text = p.aliasName;
      _productQtyCtrl.text = p.productQty.toString();
      _marketPriceCtrl.text = p.marketPrice.toString();
      _nativerPriceCtrl.text = p.nativerPrice.toString();
      _qsQtyCtrl.text = p.qsQty.toString();
      _numDeliveriesCtrl.text = p.numberOfDeliveries.toString();
      _totalQtyCtrl.text = p.totalQty.toString();
      _fixedPerDeliveryCtrl.text = p.fixedPerDeliveryQty.toString();
      _minDeliveryCtrl.text = p.minDeliveryQty.toString();
      _maxWeightCtrl.text = p.maxWeightLimit.toString();
      _descCtrl.text = p.description;
      _categoryId = p.categoryId;
      _areaId = p.areaId;
      _unitId = p.unitId;
      _qsProductId = p.qsProductId;
      _qsProductName = p.qsProductName;
      _qsUnit = p.qsUnit;
      _qsUnitCtrl.text = p.qsUnit;
      _qsUnitId = p.qsUnitId;
      _deliveryRule = p.deliveryRule;
      _allowedWeekdays = List.from(p.allowedWeekdays);
      _spuFrom = DateTime.tryParse(p.spuFromDate) ?? _spuFrom;
      _spuTo = DateTime.tryParse(p.spuToDate) ?? _spuTo;
    }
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
    _numDeliveriesCtrl.dispose();
    _totalQtyCtrl.dispose();
    _fixedPerDeliveryCtrl.dispose();
    _minDeliveryCtrl.dispose();
    _maxWeightCtrl.dispose();
    _descCtrl.dispose();
    _qsUnitCtrl.dispose();
    super.dispose();
  }

  double? _calcQsQty(double productQty, String productUnitId, String qsUnitId) {
    switch (qsUnitId) {
      case 'UID_00001':
        if (productUnitId == 'UID_00001') return productQty;
        if (productUnitId == 'UID_00005') return productQty / 1000;
        return null;
      case 'UID_00002':
        if (productUnitId == 'UID_00002') return productQty;
        if (productUnitId == 'UID_00003') return productQty / 1000;
        return null;
      case 'UID_00003':
        if (productUnitId == 'UID_00003') return productQty;
        return null;
      case 'UID_00004':
        if (productUnitId == 'UID_00004') return productQty;
        return null;
      case 'UID_00005':
        if (productUnitId == 'UID_00005') return productQty;
        return null;
    }
    return null;
  }

  void _recalcQsQty() {
    final prodQty = double.tryParse(_productQtyCtrl.text) ?? 0;
    if (prodQty <= 0 || _qsUnitId.isEmpty || _unitId.isEmpty) {
      _qsQtyCtrl.clear();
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
      (e) => e.id == qsId,
      orElse:
          () => const _QsProductItem(id: '', name: '', unit: '', unitId: ''),
    );
    setState(() {
      _qsProductId = item.id;
      _qsProductName = item.name;
      _qsUnit = item.unit;
      _qsUnitId = item.unitId;
      _qsUnitCtrl.text = item.unit;
    });
    _recalcQsQty();
  }

  void _submit() {
    if (_errorMsg.isNotEmpty) setState(() => _errorMsg = '');
    final errors = <String>[];
    if (_productNameCtrl.text.trim().isEmpty) errors.add('Product Name');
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
      numDeliveries: int.tryParse(_numDeliveriesCtrl.text) ?? 0,
      packageDuration: widget.packageDuration,
      deliveryRule: _deliveryRule,
      allowedWeekdays: _allowedWeekdays,
    );
    if (limitError != null) {
      _snack(limitError, _C.danger);
      return;
    }

    final cat = widget.categories.firstWhere(
      (c) => c.id == _categoryId,
      orElse: () => const _CategoryItem(id: '', name: ''),
    );
    final unit = widget.units.firstWhere(
      (u) => u.id == _unitId,
      orElse: () => const _UnitItem(id: '', name: ''),
    );
    final area = widget.areas.firstWhere(
      (a) => a.id == _areaId,
      orElse: () => const _AreaItem(id: '', name: ''),
    );

    final draft = PkgProductDraft(
      tempId:
          widget.initial?.tempId ??
          'TEMP_${DateTime.now().millisecondsSinceEpoch}',
      productId: widget.initial?.productId ?? '',
      productName: _productNameCtrl.text.trim(),
      displayName: _displayNameCtrl.text.trim(),
      tamilName: _tamilNameCtrl.text.trim(),
      aliasName: _aliasNameCtrl.text.trim(),
      categoryId: _categoryId,
      categoryName: cat.name,
      unitId: _unitId,
      unit: unit.name,
      productQty: prodQty,
      description: _descCtrl.text.trim(),
      areaId: _areaId,
      areaName: area.name,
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
      roundingUnit: 0.25,
      minDeliveryQty: double.tryParse(_minDeliveryCtrl.text) ?? qsQty,
      maxWeightLimit: double.tryParse(_maxWeightCtrl.text) ?? qsQty,
    );

    Navigator.pop(context, draft);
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
                        Icons.add_circle_outline_rounded,
                        color: _C.white,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Package Product',
                        style: const TextStyle(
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
                    // Row 1 — Product Name | Display Name
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _textField(
                            'Product Name *',
                            _productNameCtrl,
                            hint: 'e.g., fresh_milk',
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
                            child: Text(
                              widget.initial != null
                                  ? 'Update Product'
                                  : 'Add Product',
                              style: const TextStyle(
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
    items: widget.categories.map((c) => _SelItem(c.id, c.name)).toList(),
    selectedId: _categoryId,
    onChanged: (id) => _onCategoryChanged(id),
  );

  Widget _areaDropdown() => _SearchSelect(
    label: 'Area',
    hint: 'Search / select area',
    items: widget.areas.map((a) => _SelItem(a.id, a.name)).toList(),
    selectedId: _areaId,
    onChanged: (id) => setState(() => _areaId = id),
  );

  Widget _unitDropdown() => _SearchSelect(
    label: 'Unit *',
    hint: 'Search unit',
    items: widget.units.map((u) => _SelItem(u.id, u.name)).toList(),
    selectedId: _unitId,
    onChanged: (id) {
      setState(() => _unitId = id);
      _recalcQsQty();
    },
  );

  Widget _qsDropdown() => _SearchSelect(
    label: 'QS Product *',
    hint: 'Search QS product',
    items: widget.qsProducts.map((q) => _SelItem(q.id, q.name)).toList(),
    selectedId: _qsProductId,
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
                _snack(
                  'DAILY is only available for categories that deliver all 7 days.',
                  _C.warning,
                );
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
            firstDate: DateTime.now().subtract(const Duration(days: 30)),
            lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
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
// SEARCHABLE SELECT — replaces every dropdown (type to filter, tap to pick)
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
    // value changed from OUTSIDE (e.g. DAILY reset to WEEKDAY) → refresh text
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
                          // same vertical padding (0) as the plain text fields,
                          // right padding leaves room for the icon overlay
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
// ── Delivery-count validation ───────────────────────────────────────────
// delivery_count (max) = CEILING(package_duration / 7) * allowed_weekday_count
// DAILY delivers on all 7 days; WEEKDAY uses the selected weekdays.
int deliveryDayCount(String deliveryRule, List<String> allowedWeekdays) =>
    deliveryRule == 'DAILY' ? 7 : allowedWeekdays.length;

int maxDeliveriesFor(
  int packageDuration,
  String deliveryRule,
  List<String> allowedWeekdays,
) {
  if (packageDuration <= 0) return 0;
  final weeks = (packageDuration + 6) ~/ 7; // integer ceil(duration / 7)
  return weeks * deliveryDayCount(deliveryRule, allowedWeekdays);
}

/// Returns an error message when numDeliveries > max deliveries, else null.
/// Returns null while the rule / weekdays are not chosen yet (those are
/// reported by the normal required-field checks).
String? validateDeliveryCount({
  required int numDeliveries,
  required int packageDuration,
  required String deliveryRule,
  required List<String> allowedWeekdays,
}) {
  if (packageDuration <= 0 || deliveryRule.isEmpty) return null;
  final days = deliveryDayCount(deliveryRule, allowedWeekdays);
  if (days == 0) return null;
  final maxDel = maxDeliveriesFor(
    packageDuration,
    deliveryRule,
    allowedWeekdays,
  );
  if (numDeliveries > maxDel) {
    final weeks = (packageDuration + 6) ~/ 7;
    return 'No. of Deliveries ($numDeliveries) must be <= $maxDel '
        '(ceil($packageDuration / 7) = $weeks weeks x $days days)';
  }
  return null;
}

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
