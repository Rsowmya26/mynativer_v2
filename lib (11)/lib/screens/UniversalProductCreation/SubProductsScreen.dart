// lib/screens/SubProducts/SubProductsScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// SECONDARY PRODUCTS SCREEN  (mirrors ProductSubProducts.php exactly)
//
// APIs used:
//   • get_product_with_price          → list secondary products (paginated)
//   • get_product_category_list       → category dropdown
//   • get_units_list                  → unit dropdown
//   • get_areas_list                  → area dropdown
//   • create_product_with_price       → add new secondary product
//   • update_product_with_price       → edit secondary product
//   • enable_disable_product          → toggle active/inactive (admin)
//
// Navigation: push from UniversalProductCreationScreen with:
//   Navigator.push(context, MaterialPageRoute(builder: (_) =>
//     SubProductsScreen(
//       qsProductId:   product.productId,
//       qsProductName: product.productName,
//       qsUnit:        product.unit,
//       qsUnitId:      product.unitId,
//       isAdmin:       _isAdmin,
//     )));
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:gal/gal.dart';
import '../../services/api_service.dart';

// ─── Design tokens (same palette as parent screen) ────────────────────────────
const Color _sBg = Color(0xFFF5F6FA);
const Color _sWhite = Color(0xFFFFFFFF);
const Color _sCard = Color(0xFFFFFFFF);
const Color _sBorder = Color(0xFFE8ECF2);
const Color _sInk = Color(0xFF0F1724);
const Color _sSub = Color(0xFF7A849A);
const Color _sPrimary = Color(0xFF7C3AED);
const Color _sSuccess = Color(0xFF10B981);
const Color _sDanger = Color(0xFFEF4444);
const Color _sWarning = Color(0xFFF59E0B);
const Color _sInfo = Color(0xFF3B82F6);
const Color _sGray = Color(0xFF6B7280);
const Color _sGrayLight = Color(0xFFE5E7EB);
const double _sRadius = 12.0;
const int _sPerPage = 20;

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class _Cat {
  final String id, name;
  _Cat({required this.id, required this.name});
  factory _Cat.fromJson(Map<String, dynamic> j) =>
      _Cat(id: j['category_id'].toString(), name: j['category_name'] ?? '');
}

class _Unit {
  final String id, name;
  _Unit({required this.id, required this.name});
  factory _Unit.fromJson(Map<String, dynamic> j) =>
      _Unit(id: j['unit_id'].toString(), name: j['unit_name'] ?? '');
}

class _Area {
  final String id, name;
  _Area({required this.id, required this.name});
  factory _Area.fromJson(Map<String, dynamic> j) =>
      _Area(id: j['area_id'].toString(), name: j['area_name'] ?? '');
}

class _SpuPrice {
  final String spuId;
  final double marketPrice, pmnPrice, nativerPrice;
  final String fromDate, toDate;
  _SpuPrice({
    required this.spuId,
    required this.marketPrice,
    required this.pmnPrice,
    required this.nativerPrice,
    required this.fromDate,
    required this.toDate,
  });
  factory _SpuPrice.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    return _SpuPrice(
      spuId: j['spu_id']?.toString() ?? '',
      marketPrice: d(j['market_price']),
      pmnPrice: d(j['pmn_price']),
      nativerPrice: d(j['nativer_price']),
      fromDate: j['spu_from_date']?.toString() ?? '',
      toDate: j['spu_to_date']?.toString() ?? '',
    );
  }
}

class _OfferPrice {
  final String offerId;
  final double mrpPrice, offerPriceVal, discountPrice, discountPct;
  final String fromDate, toDate, fromTime, toTime;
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
  });
  factory _OfferPrice.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    return _OfferPrice(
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
    );
  }
}

class _SubProduct {
  final String productId, productName, displayName;
  final String? tamilName, aliasName, description;
  final String categoryId, categoryName;
  final String unitId, unit;
  final String areaId, area;
  final double productQty, qsQty;
  final String qsProductId, qsProductName, qsUnit;
  final String type;
  final bool isActive, isHidden, preorder;
  final String createdAt, updatedAt;
  final _SpuPrice? spuPrice;
  final _OfferPrice? offerPrice;
  final double? latestPurchasePrice;

  _SubProduct({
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
    required this.qsQty,
    required this.qsProductId,
    required this.qsProductName,
    required this.qsUnit,
    required this.type,
    required this.isActive,
    required this.isHidden,
    required this.preorder,
    this.createdAt = '',
    this.updatedAt = '',
    this.spuPrice,
    this.offerPrice,
    this.latestPurchasePrice,
  });

  factory _SubProduct.fromJson(Map<String, dynamic> j) {
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;

    _SpuPrice? spu;
    if (j['spu_price'] is Map) {
      spu = _SpuPrice.fromJson(j['spu_price'] as Map<String, dynamic>);
    }

    _OfferPrice? offer;
    if (j['offer_price'] is Map) {
      offer = _OfferPrice.fromJson(j['offer_price'] as Map<String, dynamic>);
    }

    double? purchasePrice;
    if (j['latest_purchase_price'] is Map &&
        (j['latest_purchase_price'] as Map).containsKey('purchase_price')) {
      purchasePrice = double.tryParse(
        j['latest_purchase_price']['purchase_price']?.toString() ?? '',
      );
    }

    return _SubProduct(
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
      qsQty: d(j['qs_qty']),
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      qsUnit: j['qs_unit']?.toString() ?? '',
      type: j['type']?.toString() ?? '',
      isActive: b(j['active']),
      isHidden: b(j['hide']),
      preorder: b(j['preorder']),
      createdAt: j['created_at']?.toString().trim() ?? '',
      updatedAt: j['updated_at']?.toString().trim() ?? '',
      spuPrice: spu,
      offerPrice: offer,
      latestPurchasePrice: purchasePrice,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// UNIT-COMPATIBILITY LOGIC  (mirrors validateUnitCompatibility in PHP)
// ─────────────────────────────────────────────────────────────────────────────
const Map<String, List<String>> _kCompatible = {
  'UID_00001': ['UID_00001', 'UID_00005'], // KG ↔ GM
  'UID_00002': ['UID_00002', 'UID_00003'], // L  ↔ ML
  'UID_00003': ['UID_00002', 'UID_00003'], // ML ↔ L
  'UID_00004': ['UID_00004'], // PCS only
  'UID_00005': ['UID_00001', 'UID_00005'], // GM ↔ KG
};

bool _isCompatible(String unitId, String qsUnitId) {
  final allowed = _kCompatible[qsUnitId];
  return allowed != null && allowed.contains(unitId);
}

// Convert qty from product unit to QS base unit
double? _calcQsQty(double productQty, String productUnitId, String qsUnitId) {
  if (productQty <= 0) return null;
  switch (qsUnitId) {
    case 'UID_00001': // KG
      if (productUnitId == 'UID_00001') return productQty;
      if (productUnitId == 'UID_00005') return productQty / 1000;
      break;
    case 'UID_00002': // L
      if (productUnitId == 'UID_00002') return productQty;
      if (productUnitId == 'UID_00003') return productQty / 1000;
      break;
    case 'UID_00003': // ML
      if (productUnitId == 'UID_00003') return productQty;
      if (productUnitId == 'UID_00002') return productQty * 1000;
      break;
    case 'UID_00004': // PCS
      if (productUnitId == 'UID_00004') return productQty;
      break;
    case 'UID_00005': // GM
      if (productUnitId == 'UID_00005') return productQty;
      if (productUnitId == 'UID_00001') return productQty * 1000;
      break;
  }
  return null;
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class SubProductsScreen extends StatefulWidget {
  final String qsProductId;
  final String qsProductName;
  final String qsUnit;
  final String qsUnitId;
  final String qsCategoryId;
  final String qsCategoryName;
  final bool isAdmin;

  const SubProductsScreen({
    super.key,
    required this.qsProductId,
    required this.qsProductName,
    required this.qsUnit,
    required this.qsUnitId,
    required this.qsCategoryId,
    required this.qsCategoryName,
    required this.isAdmin,
  });

  @override
  State<SubProductsScreen> createState() => _SubProductsScreenState();
}

class _SubProductsScreenState extends State<SubProductsScreen> {
  final _api = ApiService();

  // ── List state ──────────────────────────────────────────────────────────────
  List<_SubProduct> _products = [];
  bool _loading = false;
  bool _refreshing = false;
  String? _loadError;

  // ── Pagination ──────────────────────────────────────────────────────────────
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalItems = 0;

  // ── Filters ─────────────────────────────────────────────────────────────────
  final _searchCtrl = TextEditingController();
  String _typeFilter = ''; // 'Nativer' | 'QS' | ''
  String _statusFilter = ''; // 'active' | 'inactive' | ''
  String _hideFilter = ''; // 'hidden' | 'visible' | ''

  // ── Dropdown data ────────────────────────────────────────────────────────────
  List<_Cat> _categories = [];
  List<_Unit> _units = [];
  List<_Area> _areas = [];

  // ── Form state (shared add & edit) ──────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _displayCtrl = TextEditingController();
  final _tamilCtrl = TextEditingController();
  final _aliasCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController();
  final _qsQtyCtrl = TextEditingController(); // calculated display
  String _selCatId = '', _selCatName = '';
  String _selUnitId = '', _selUnitName = '';
  String _selAreaId = '', _selAreaName = '';
  String _selType = '';
  bool _selPreorder = false;
  String _editingId = '';

  // ── Price type  (No / spu / offer) ──────────────────────────────────────────
  String _priceType = 'No';
  double _qsQtyHidden = 0;

  // SPU fields
  final _mktPriceCtrl = TextEditingController();
  final _pmnPriceCtrl = TextEditingController();
  final _natPriceCtrl = TextEditingController();
  final _spuFromCtrl = TextEditingController();
  final _spuToCtrl = TextEditingController();

  // Offer fields
  final _mrpCtrl = TextEditingController();
  final _offerCtrl = TextEditingController();
  final _discCtrl = TextEditingController();
  final _discPctCtrl = TextEditingController();
  final _offerFromCtrl = TextEditingController();
  final _offerToCtrl = TextEditingController();
  final _offerFromTimeCtrl = TextEditingController();
  final _offerToTimeCtrl = TextEditingController();

  bool _isSubmitting = false;
  String? _formError;

  // ── Employee ─────────────────────────────────────────────────────────────────
  String _employeeId = '';

  @override
  void initState() {
    super.initState();
    _loadEmployeeProfile();
    _loadProducts();
    _loadDropdowns();
    // set today & next-year defaults
    final today = DateFormat('dd-MM-yyyy').format(DateTime.now());
    final nextYear = DateFormat(
      'dd-MM-yyyy',
    ).format(DateTime.now().add(const Duration(days: 365)));
    _spuFromCtrl.text = today;
    _spuToCtrl.text = nextYear;
    _offerFromCtrl.text = today;
    _offerToCtrl.text = nextYear;
    _offerFromTimeCtrl.text = '00:00:00';
    _offerToTimeCtrl.text = '23:59:59';
  }

  @override
  void dispose() {
    for (final c in [
      _searchCtrl,
      _nameCtrl,
      _displayCtrl,
      _tamilCtrl,
      _aliasCtrl,
      _descCtrl,
      _qtyCtrl,
      _qsQtyCtrl,
      _mktPriceCtrl,
      _pmnPriceCtrl,
      _natPriceCtrl,
      _spuFromCtrl,
      _spuToCtrl,
      _mrpCtrl,
      _offerCtrl,
      _discCtrl,
      _discPctCtrl,
      _offerFromCtrl,
      _offerToCtrl,
      _offerFromTimeCtrl,
      _offerToTimeCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadEmployeeProfile() async {
    try {
      final p = await _api.getEmployeeProfile();
      if (mounted)
        setState(() => _employeeId = p['employee_id']?.toString() ?? '');
    } catch (_) {}
  }

  Future<void> _loadProducts({bool silent = false}) async {
    setState(() {
      if (silent)
        _refreshing = true;
      else
        _loading = true;
      _loadError = null;
    });
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_with_price',
        vcon: {
          'qs_product_id': widget.qsProductId,
          'search':
              _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim(),
          'type': _typeFilter.isEmpty ? null : _typeFilter,
          'status': _statusFilter.isEmpty ? null : _statusFilter,
          'hide': _hideFilter.isEmpty ? null : _hideFilter,
          'page': _currentPage,
          'per_page': _sPerPage,
        }..removeWhere((_, v) => v == null),
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final c = data['content'] as Map<String, dynamic>;
        final list =
            (c['products'] as List? ?? [])
                .map((e) => _SubProduct.fromJson(e as Map<String, dynamic>))
                .toList();
        if (c['pagination'] is Map) {
          final p = c['pagination'] as Map<String, dynamic>;
          _currentPage =
              int.tryParse(p['current_page']?.toString() ?? '1') ?? 1;
          _totalPages = int.tryParse(p['total_pages']?.toString() ?? '1') ?? 1;
          _totalItems = int.tryParse(p['total_items']?.toString() ?? '0') ?? 0;
        } else {
          _totalItems =
              int.tryParse(c['total_products']?.toString() ?? '0') ?? 0;
          _totalPages = (_totalItems / _sPerPage).ceil().clamp(1, 9999);
        }
        if (mounted)
          setState(() {
            _products = list;
          });
      } else {
        throw Exception(data['content']?['message'] ?? 'Failed to load');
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

  Future<void> _loadDropdowns() async {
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
                      .map((e) => _Cat.fromJson(e))
                      .toList(),
        );
      }
    } catch (_) {}
    try {
      final unitData = await _api.callApi(
        requestTag: 'get_units_list',
        vcon: {},
      );
      if (unitData['content']?['units'] is List) {
        setState(
          () =>
              _units =
                  (unitData['content']['units'] as List)
                      .map((e) => _Unit.fromJson(e))
                      .toList(),
        );
      }
    } catch (_) {}
    try {
      final areaData = await _api.callApi(
        requestTag: 'get_areas_list',
        vcon: {},
      );
      if (areaData['content']?['areas'] is List) {
        setState(
          () =>
              _areas =
                  (areaData['content']['areas'] as List)
                      .map((e) => _Area.fromJson(e))
                      .toList(),
        );
      }
    } catch (_) {}
  }

  /// Converts display format dd-MM-yyyy → API format yyyy-MM-dd
  String _toApiDate(String displayDate) {
    try {
      final d = DateFormat('dd-MM-yyyy').parseStrict(displayDate);
      return DateFormat('yyyy-MM-dd').format(d);
    } catch (_) {
      return displayDate;
    }
  }

  /// Converts API format yyyy-MM-dd → display format dd-MM-yyyy
  String _toDisplayDate(String apiDate) {
    try {
      final d = DateFormat('yyyy-MM-dd').parseStrict(apiDate);
      return DateFormat('dd-MM-yyyy').format(d);
    } catch (_) {
      return apiDate;
    }
  }

  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selUnitId.isEmpty) {
      setState(() => _formError = 'Select a unit');
      return;
    }
    if (_selAreaId.isEmpty) {
      setState(() => _formError = 'Select an area');
      return;
    }
    if (_qsQtyHidden <= 0) {
      setState(
        () => _formError = 'Enter product quantity to calculate QS quantity',
      );
      return;
    }
    if (_priceType == 'spu') {
      if (_mktPriceCtrl.text.isEmpty ||
          _natPriceCtrl.text.isEmpty ||
          _spuFromCtrl.text.isEmpty ||
          _spuToCtrl.text.isEmpty) {
        setState(() => _formError = 'Fill all SPU price fields');
        return;
      }
    } else if (_priceType == 'offer') {
      final mrp = double.tryParse(_mrpCtrl.text) ?? 0;
      final offer = double.tryParse(_offerCtrl.text) ?? 0;
      if (_mrpCtrl.text.isEmpty ||
          _offerCtrl.text.isEmpty ||
          _offerFromCtrl.text.isEmpty ||
          _offerToCtrl.text.isEmpty) {
        setState(() => _formError = 'Fill all Offer price fields');
        return;
      }
      if (offer >= mrp) {
        setState(() => _formError = 'Offer price must be less than MRP');
        return;
      }
    }

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    try {
      final isEdit = _editingId.isNotEmpty;
      final tag =
          isEdit ? 'update_product_with_price' : 'create_product_with_price';

      final vcon = <String, dynamic>{
        'product_name': _nameCtrl.text.trim(),
        'display_name': _displayCtrl.text.trim(),
        'tamil_name': _tamilCtrl.text.trim(),
        'alias_name': _aliasCtrl.text.trim(),
        'category_id': _selCatId,
        'category_name': _selCatName,
        'unit_id': _selUnitId,
        'unit': _selUnitName,
        'product_qty': double.tryParse(_qtyCtrl.text.trim()) ?? 0,
        'description': _descCtrl.text.trim(),
        'area_id': _selAreaId,
        'area': _selAreaName,
        'qs_product_id': widget.qsProductId,
        'qs_product_name': widget.qsProductName,
        'qs_unit': widget.qsUnit,
        'qs_qty': _qsQtyHidden.toStringAsFixed(3),
        'type': _selType,
        'preorder': _selPreorder ? 1 : 0,
        'source_type': _priceType,
        'staff_id': _employeeId,
        'staff_name': 'Staff',
        'source': 'mobile',
      };

      if (isEdit) {
        vcon['product_id'] = _editingId;
        vcon['update_type'] = 'both';
      }

      if (_priceType == 'spu') {
        vcon['market_price'] = double.tryParse(_mktPriceCtrl.text) ?? 0;
        vcon['pmn_price'] = double.tryParse(_pmnPriceCtrl.text) ?? 0;
        vcon['nativer_price'] = double.tryParse(_natPriceCtrl.text) ?? 0;
        vcon['spu_from_date'] = _toApiDate(_spuFromCtrl.text);
        vcon['spu_to_date'] = _toApiDate(_spuToCtrl.text);
      } else if (_priceType == 'offer') {
        vcon['mrp_price'] = double.tryParse(_mrpCtrl.text) ?? 0;
        vcon['offer_price'] = double.tryParse(_offerCtrl.text) ?? 0;
        vcon['discount_price'] = double.tryParse(_discCtrl.text) ?? 0;
        vcon['discount_percentage'] = double.tryParse(_discPctCtrl.text) ?? 0;
        vcon['start_date'] = _toApiDate(_offerFromCtrl.text);
        vcon['start_time'] = _offerFromTimeCtrl.text;
        vcon['end_date'] = _toApiDate(_offerToCtrl.text);
        vcon['end_time'] = _offerToTimeCtrl.text;
      }

      final data = await _api.callApi(requestTag: tag, vcon: vcon);

      if (data['content'] != null && data['content']['error'] != true) {
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isEdit
                    ? 'Product updated successfully!'
                    : 'Product added successfully!',
              ),
              backgroundColor: _sSuccess,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          );
          _loadProducts(silent: true);
        }
      } else {
        setState(
          () => _formError = data['content']?['message'] ?? 'Failed to save',
        );
      }
    } catch (e) {
      setState(() => _formError = 'Error: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _toggleActive(_SubProduct p, bool newActive) async {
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
                  backgroundColor: newActive ? _sSuccess : _sDanger,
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
              backgroundColor: _sDanger,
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
            backgroundColor: _sDanger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _openBannerUpload(BuildContext context, _SubProduct product) {
    showDialog(
      context: context,
      builder:
          (_) => _BannerUploadDialog(
            product: product,
            onSuccess: () => _loadProducts(silent: true),
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // MODAL
  // ─────────────────────────────────────────────────────────────────────────
  void _openAdd() {
    _editingId = '';
    _nameCtrl.clear();
    _displayCtrl.clear();
    _tamilCtrl.clear();
    _aliasCtrl.clear();
    _descCtrl.clear();
    _qtyCtrl.clear();
    _qsQtyCtrl.clear();
    _qsQtyHidden = 0;
    _selCatId = widget.qsCategoryId;
    _selCatName = widget.qsCategoryName;
    _selUnitId = '';
    _selUnitName = '';
    _selAreaId = '';
    _selAreaName = '';
    _selType = '';
    _selPreorder = false;
    _priceType = 'No';
    _mktPriceCtrl.clear();
    _pmnPriceCtrl.clear();
    _natPriceCtrl.clear();
    _mrpCtrl.clear();
    _offerCtrl.clear();
    _discCtrl.clear();
    _discPctCtrl.clear();
    final today = DateFormat('dd-MM-yyyy').format(DateTime.now());
    final nextYear = DateFormat(
      'dd-MM-yyyy',
    ).format(DateTime.now().add(const Duration(days: 365)));
    _spuFromCtrl.text = today;
    _spuToCtrl.text = nextYear;
    _offerFromCtrl.text = today;
    _offerToCtrl.text = nextYear;
    _offerFromTimeCtrl.text = '00:00:00';
    _offerToTimeCtrl.text = '23:59:59';
    _formError = null;
    _showFormSheet(title: 'Add Secondary Product');
  }

  void _openEdit(_SubProduct p) {
    _editingId = p.productId;
    _nameCtrl.text = p.productName;
    _displayCtrl.text = p.displayName;
    _tamilCtrl.text = p.tamilName ?? '';
    _aliasCtrl.text = p.aliasName ?? '';
    _descCtrl.text = p.description ?? '';
    _qtyCtrl.text = p.productQty.toStringAsFixed(
      p.productQty == p.productQty.truncateToDouble() ? 0 : 3,
    );
    _qsQtyCtrl.text = p.qsQty.toStringAsFixed(3);
    _qsQtyHidden = p.qsQty;
    _selCatId = p.categoryId;
    _selCatName = p.categoryName;
    _selUnitId = p.unitId;
    _selUnitName = p.unit;
    _selAreaId = p.areaId;
    _selAreaName = p.area;
    _selType = p.type;
    _selPreorder = p.preorder;
    _formError = null;

    if (p.spuPrice != null) {
      _priceType = 'spu';
      _mktPriceCtrl.text = p.spuPrice!.marketPrice.toStringAsFixed(2);
      _pmnPriceCtrl.text = p.spuPrice!.pmnPrice.toStringAsFixed(2);
      _natPriceCtrl.text = p.spuPrice!.nativerPrice.toStringAsFixed(2);
      _spuFromCtrl.text = _toDisplayDate(p.spuPrice!.fromDate);
      _spuToCtrl.text = _toDisplayDate(p.spuPrice!.toDate);
    } else if (p.offerPrice != null) {
      _priceType = 'offer';
      _mrpCtrl.text = p.offerPrice!.mrpPrice.toStringAsFixed(2);
      _offerCtrl.text = p.offerPrice!.offerPriceVal.toStringAsFixed(2);
      _discCtrl.text = p.offerPrice!.discountPrice.toStringAsFixed(2);
      _discPctCtrl.text = p.offerPrice!.discountPct.toStringAsFixed(2);
      _offerFromCtrl.text = _toDisplayDate(p.offerPrice!.fromDate);
      _offerToCtrl.text = _toDisplayDate(p.offerPrice!.toDate);
      _offerFromTimeCtrl.text = p.offerPrice!.fromTime;
      _offerToTimeCtrl.text = p.offerPrice!.toTime;
    } else {
      _priceType = 'No';
    }

    _showFormSheet(title: 'Edit Secondary Product');
  }

  void _showFormSheet({required String title}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => _SubProductFormSheet(
            title: title,
            formKey: _formKey,
            nameCtrl: _nameCtrl,
            displayCtrl: _displayCtrl,
            tamilCtrl: _tamilCtrl,
            aliasCtrl: _aliasCtrl,
            descCtrl: _descCtrl,
            qtyCtrl: _qtyCtrl,
            qsQtyCtrl: _qsQtyCtrl,
            categories: _categories,
            units: _units,
            areas: _areas,
            selCatId: _selCatId,
            selUnitId: _selUnitId,
            selAreaId: _selAreaId,
            selType: _selType,
            selPreorder: _selPreorder,
            priceType: _priceType,
            mktCtrl: _mktPriceCtrl,
            pmnCtrl: _pmnPriceCtrl,
            natCtrl: _natPriceCtrl,
            spuFromCtrl: _spuFromCtrl,
            spuToCtrl: _spuToCtrl,
            mrpCtrl: _mrpCtrl,
            offerCtrl: _offerCtrl,
            discCtrl: _discCtrl,
            discPctCtrl: _discPctCtrl,
            offerFromCtrl: _offerFromCtrl,
            offerToCtrl: _offerToCtrl,
            offerFromTimeCtrl: _offerFromTimeCtrl,
            offerToTimeCtrl: _offerToTimeCtrl,
            qsUnitId: widget.qsUnitId,
            qsUnitName: widget.qsUnit,
            isAdmin: widget.isAdmin,
            formError: _formError,
            isSubmitting: _isSubmitting,
            onCatSelected:
                (id, name) => setState(() {
                  _selCatId = id;
                  _selCatName = name;
                }),
            onUnitSelected: (id, name) {
              setState(() {
                _selUnitId = id;
                _selUnitName = name;
              });
              _recalcQsQty();
            },
            onAreaSelected:
                (id, name) => setState(() {
                  _selAreaId = id;
                  _selAreaName = name;
                }),
            onTypeChanged: (v) => setState(() => _selType = v),
            onPreorderChanged: (v) => setState(() => _selPreorder = v),
            onPriceTypeChanged: (v) => setState(() => _priceType = v),
            onQtyChanged: (_) => _recalcQsQty(),
            onOfferPriceChanged: () => _recalcDiscount(),
            onSave: _saveProduct,
            onCancel: () => Navigator.pop(ctx),
            getQsQtyHidden: () => _qsQtyHidden,
            setQsQtyHidden: (v) => setState(() => _qsQtyHidden = v),
          ),
    );
  }

  void _recalcQsQty() {
    final qty = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final result = _calcQsQty(qty, _selUnitId, widget.qsUnitId);
    setState(() {
      if (result != null) {
        _qsQtyHidden = result;
        _qsQtyCtrl.text = result.toStringAsFixed(3);
      } else {
        _qsQtyHidden = 0;
        _qsQtyCtrl.text = '';
      }
    });
  }

  void _recalcDiscount() {
    final mrp = double.tryParse(_mrpCtrl.text) ?? 0;
    final offer = double.tryParse(_offerCtrl.text) ?? 0;
    if (mrp > 0 && offer > 0 && offer < mrp) {
      final disc = mrp - offer;
      final pct = (disc / mrp) * 100;
      _discCtrl.text = disc.toStringAsFixed(2);
      _discPctCtrl.text = pct.toStringAsFixed(2);
    } else {
      _discCtrl.clear();
      _discPctCtrl.clear();
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _sBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildParentBanner(),
          _buildSearchBar(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  AppBar _buildAppBar() => AppBar(
    backgroundColor: _sWhite,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _sBorder,
    surfaceTintColor: Colors.transparent,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _sInk),
      onPressed: () => Navigator.pop(context),
    ),
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Secondary Products',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _sInk,
            letterSpacing: -0.3,
          ),
        ),
        Text(
          widget.qsProductName,
          style: const TextStyle(
            fontSize: 11,
            color: _sSub,
            fontWeight: FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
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
            color: _currentPage > 1 ? _sPrimary : _sSub,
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
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _sInk,
          ),
        ),
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28),
          icon: Icon(
            Icons.chevron_right_rounded,
            size: 28,
            color: _currentPage < _totalPages ? _sPrimary : _sSub,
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
      TextButton.icon(
        onPressed: _openAdd,
        icon: const Icon(Icons.add_circle_rounded, color: _sPrimary, size: 20),
        label: const Text(
          'Add',
          style: TextStyle(
            color: _sPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      const SizedBox(width: 4),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _sBorder),
    ),
  );

  // Purple gradient parent product banner
  Widget _buildParentBanner() => Container(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ),
    ),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.inventory_2_outlined,
            color: Colors.white,
            size: 18,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.qsProductName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                'Unit: ${widget.qsUnit}  •  ${_totalItems} sub-product${_totalItems != 1 ? 's' : ''}',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.8),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _buildSearchBar() {
    final hasActiveFilters =
        _typeFilter.isNotEmpty ||
        _statusFilter.isNotEmpty ||
        _hideFilter.isNotEmpty;

    return Container(
      color: _sWhite,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SizedBox(
        height: 42,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                style: const TextStyle(fontSize: 14, color: _sInk),
                decoration: InputDecoration(
                  hintText: 'Search products…',
                  hintStyle: const TextStyle(fontSize: 13, color: _sSub),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: _sSub,
                  ),
                  suffixIcon:
                      _searchCtrl.text.isNotEmpty
                          ? IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: _sSub,
                            ),
                            onPressed: () {
                              _searchCtrl.clear();
                              _currentPage = 1;
                              _loadProducts();
                              setState(() {});
                            },
                          )
                          : null,
                  filled: true,
                  fillColor: _sBg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_sRadius),
                    borderSide: const BorderSide(color: _sBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_sRadius),
                    borderSide: const BorderSide(color: _sBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_sRadius),
                    borderSide: const BorderSide(color: _sPrimary, width: 1.5),
                  ),
                ),
                onSubmitted: (_) {
                  _currentPage = 1;
                  _loadProducts();
                },
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            // ── Filter icon — opens the combined filter sheet ───────────────
            GestureDetector(
              onTap: _openFilterSheet,
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: hasActiveFilters ? _sPrimary.withOpacity(0.08) : _sBg,
                  borderRadius: BorderRadius.circular(_sRadius),
                  border: Border.all(
                    color:
                        hasActiveFilters
                            ? _sPrimary.withOpacity(0.4)
                            : _sBorder,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 19,
                      color: hasActiveFilters ? _sPrimary : _sSub,
                    ),
                    if (hasActiveFilters)
                      Positioned(
                        top: 7,
                        right: 8,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: _sDanger,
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

  // ── Combined filter sheet — Type / Status / Visibility as pill strips ─────
  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (_) => _FilterSheet(
            typeFilter: _typeFilter,
            statusFilter: _statusFilter,
            hideFilter: _hideFilter,
            onApply: (type, status, hide) {
              setState(() {
                _typeFilter = type;
                _statusFilter = status;
                _hideFilter = hide;
                _currentPage = 1;
              });
              _loadProducts();
            },
          ),
    );
  }

  Widget _buildBody() {
    if (_loading)
      return const Center(child: CircularProgressIndicator(color: _sPrimary));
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
                  color: _sDanger.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  color: _sDanger,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _sSub, fontSize: 13),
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
                  backgroundColor: _sPrimary,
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
                color: _sBorder,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.search_off_rounded,
                color: _sSub,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No secondary products found',
              style: TextStyle(
                color: _sSub,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tap Add to create the first one',
              style: TextStyle(color: _sSub, fontSize: 12),
            ),
          ],
        ),
      );
    }
    return Stack(
      children: [
        ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 80),
          itemCount: _products.length,
          itemBuilder:
              (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _SubProductCard(
                  product: _products[i],
                  isAdmin: widget.isAdmin,
                  onEdit: () => _openEdit(_products[i]),
                  onToggle:
                      widget.isAdmin
                          ? (v) => _toggleActive(_products[i], v)
                          : null,
                  onBannerUpload:
                      () => _openBannerUpload(context, _products[i]),
                ),
              ),
        ),
        if (_refreshing)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: _sPrimary.withOpacity(0.1),
              valueColor: const AlwaysStoppedAnimation<Color>(_sPrimary),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SUB PRODUCT CARD
// ─────────────────────────────────────────────────────────────────────────────
class _SubProductCard extends StatelessWidget {
  final _SubProduct product;
  final bool isAdmin;
  final VoidCallback onEdit;
  final void Function(bool)? onToggle;
  final VoidCallback? onBannerUpload;

  const _SubProductCard({
    required this.product,
    required this.isAdmin,
    required this.onEdit,
    this.onToggle,
    this.onBannerUpload,
  });

  static String _fmtNumS(double v) =>
      v.toStringAsFixed(v == v.truncateToDouble() ? 0 : 2);

  static String _money(double? v) =>
      v == null ? '—' : '₹${v.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openDetails(context),
      child: Container(
        decoration: BoxDecoration(
          color: _sCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: product.isActive ? _sSuccess.withOpacity(0.22) : _sBorder,
            width: product.isActive ? 1.4 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: _sInk.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
              spreadRadius: -4,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header: avatar + name/active row + qty/category row ──────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Product Icon (enlarged avatar) ─────────────────────
                    GestureDetector(
                      onTap:
                          () => _openProductIconPreview(
                            context,
                            product.productId,
                            product.productName,
                          ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: ProductIcon(
                          productId: product.productId,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Row 1: scrollable product name + edit icon + toggle
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  child: Text(
                                    product.productName,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: _sInk,
                                    ),
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: onEdit,
                                child: Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: _sPrimary.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.edit_rounded,
                                    size: 15,
                                    color: _sPrimary,
                                  ),
                                ),
                              ),
                              if (onBannerUpload != null) ...[
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: onBannerUpload,
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: _sWarning.withOpacity(0.10),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.image_outlined,
                                      size: 15,
                                      color: _sWarning,
                                    ),
                                  ),
                                ),
                              ],
                              if (isAdmin && onToggle != null) ...[
                                const SizedBox(width: 6),
                                _EnableToggle(
                                  value: product.isActive,
                                  onChanged: onToggle!,
                                  compact: true,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Row 2: qty/unit, category, preorder, hidden badges
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _Badge(
                                text:
                                    '${_fmtNumS(product.productQty)} ${product.unit}',
                                color: _sInfo,
                              ),
                              if (product.categoryName.isNotEmpty)
                                _Badge(
                                  text: product.categoryName,
                                  color: _sPrimary,
                                ),
                              if (product.preorder)
                                _Badge(text: 'Pre-order', color: _sWarning),
                              if (product.isHidden)
                                _Badge(text: 'Hidden', color: _sGray),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── Price grid: titles row + values row ─────────────────────
              Container(
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                decoration: BoxDecoration(
                  color: _sBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _sBorder),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _PriceCell(
                        label: 'Purchase price',
                        value: _money(product.latestPurchasePrice),
                        valueColor: _sInk,
                      ),
                    ),
                    Expanded(
                      child: _PriceCell(
                        label: 'MRP',
                        value: _money(product.spuPrice?.marketPrice),
                        valueColor: _sInk,
                      ),
                    ),
                    Expanded(
                      child: _PriceCell(
                        label: 'Regular price',
                        value: _money(product.spuPrice?.nativerPrice),
                        valueColor: _sPrimary,
                      ),
                    ),
                    Expanded(
                      child: _PriceCell(
                        label: 'Offer price',
                        value: _money(product.offerPrice?.offerPriceVal),
                        valueColor: _sSuccess,
                        isLast: true,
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

  // ── Full details modal ──────────────────────────────────────────────────
  void _openDetails(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SubProductDetailsModal(product: product),
    );
  }

  // ── Product Icon Preview Dialog ────────────────────────────────────────────
  void _openProductIconPreview(
    BuildContext context,
    String productId,
    String productName,
  ) {
    showDialog(
      context: context,
      builder:
          (_) => _ProductIconPreviewDialog(
            productId: productId,
            productName: productName,
          ),
    );
  }
}

// ─── Small colored pill badge (qty/unit, category, type, etc.) ──────────────
class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  const _Badge({required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.08),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withOpacity(0.18)),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: color,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

// ─── Price grid cell: title on top, value below ──────────────────────────────
class _PriceCell extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final bool isLast;
  const _PriceCell({
    required this.label,
    required this.value,
    required this.valueColor,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration:
        isLast
            ? null
            : const BoxDecoration(
              border: Border(right: BorderSide(color: _sBorder, width: 1)),
            ),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: _sSub,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: valueColor,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}

// ─── Enable / disable toggle switch (used in card footer + details modal) ───
class _EnableToggle extends StatelessWidget {
  final bool value;
  final void Function(bool) onChanged;
  final bool compact;
  const _EnableToggle({
    required this.value,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact) ...[
            Text(
              value ? 'Enabled' : 'Disabled',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: value ? _sSuccess : _sGray,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Transform.scale(
            scale: 0.8,
            child: Switch(
              value: value,
              onChanged: onChanged,
              activeColor: _sSuccess,
              inactiveThumbColor: _sGray,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SUB PRODUCT — FULL DETAILS MODAL
// ─────────────────────────────────────────────────────────────────────────────
class _SubProductDetailsModal extends StatelessWidget {
  final _SubProduct product;

  const _SubProductDetailsModal({required this.product});

  String _fmtNum(double v) =>
      v.toStringAsFixed(v == v.truncateToDouble() ? 0 : 2);

  String _fmtDate(String s) {
    if (s.isEmpty) return '—';
    try {
      final d = DateTime.parse(s);
      return DateFormat('d MMM yyyy').format(d);
    } catch (_) {
      return s;
    }
  }

  String _money(double? v) => v == null ? '—' : '₹${v.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _sCard,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _sGrayLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                  children: [
                    // ── Header: icon + name + active badge ────────────────
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: ProductIcon(
                            productId: product.productId,
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      product.productName,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        color: _sInk,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: (product.isActive
                                              ? _sSuccess
                                              : _sGray)
                                          .withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      product.isActive ? 'Active' : 'Inactive',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            product.isActive
                                                ? _sSuccess
                                                : _sGray,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                product.displayName,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: _sSub,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  _Badge(
                                    text:
                                        '${_fmtNum(product.productQty)} ${product.unit}',
                                    color: _sInfo,
                                  ),
                                  if (product.categoryName.isNotEmpty)
                                    _Badge(
                                      text: product.categoryName,
                                      color: _sPrimary,
                                    ),
                                  _Badge(
                                    text: product.type,
                                    color:
                                        product.type == 'Nativer'
                                            ? _sPrimary
                                            : _sInfo,
                                  ),
                                  if (product.preorder)
                                    _Badge(text: 'Pre-order', color: _sWarning),
                                  if (product.isHidden)
                                    _Badge(text: 'Hidden', color: _sGray),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // ── Pricing section ─────────────────────────────────────
                    _SectionTitle('Pricing'),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _sBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _sBorder),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _DetailStat(
                                  label: 'Purchase price',
                                  value: _money(product.latestPurchasePrice),
                                ),
                              ),
                              Expanded(
                                child: _DetailStat(
                                  label: 'MRP',
                                  value: _money(product.spuPrice?.marketPrice),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _DetailStat(
                                  label: 'Regular price',
                                  value: _money(product.spuPrice?.nativerPrice),
                                  valueColor: _sPrimary,
                                ),
                              ),
                              Expanded(
                                child: _DetailStat(
                                  label: 'Offer price',
                                  value: _money(
                                    product.offerPrice?.offerPriceVal,
                                  ),
                                  valueColor: _sSuccess,
                                ),
                              ),
                            ],
                          ),
                          if (product.spuPrice != null) ...[
                            const Divider(height: 22),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Regular price validity',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _sSub,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${_fmtDate(product.spuPrice!.fromDate)} → ${_fmtDate(product.spuPrice!.toDate)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: _sInk,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (product.offerPrice != null) ...[
                            const Divider(height: 22),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Offer validity',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _sSub,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${_fmtDate(product.offerPrice!.fromDate)} → ${_fmtDate(product.offerPrice!.toDate)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: _sInk,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Discount',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _sSub,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${_money(product.offerPrice!.discountPrice)}  •  ${product.offerPrice!.discountPct.toStringAsFixed(1)}%',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: _sInk,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // ── Names section ───────────────────────────────────────
                    _SectionTitle('Names'),
                    const SizedBox(height: 8),
                    _DetailRow('Product name', product.productName),
                    _DetailRow('Display name', product.displayName),
                    _DetailRow('Alias name', product.aliasName ?? ''),
                    _DetailRow('Tamil name', product.tamilName ?? ''),
                    _DetailRow('Description', product.description ?? ''),

                    const SizedBox(height: 18),

                    // ── Classification section ──────────────────────────────
                    _SectionTitle('Classification'),
                    const SizedBox(height: 8),
                    _DetailRow('Category', product.categoryName),
                    _DetailRow('Type', product.type),
                    _DetailRow('Area', product.area),

                    const SizedBox(height: 18),

                    // ── Quantity & unit section ─────────────────────────────
                    _SectionTitle('Quantity & Unit'),
                    const SizedBox(height: 8),
                    _DetailRow(
                      'Quantity',
                      '${_fmtNum(product.productQty)} ${product.unit}',
                    ),
                    _DetailRow(
                      'QS Quantity',
                      '${_fmtNum(product.qsQty)} ${product.qsUnit}',
                    ),
                    _DetailRow('QS Product', product.qsProductName),

                    const SizedBox(height: 18),

                    // ── Identity & metadata section ─────────────────────────
                    _SectionTitle('Identity & Metadata'),
                    const SizedBox(height: 8),
                    _DetailRow(
                      'Status',
                      product.isActive ? 'Active' : 'Inactive',
                    ),
                    _DetailRow('Hidden', product.isHidden ? 'Yes' : 'No'),
                    _DetailRow('Pre-order', product.preorder ? 'Yes' : 'No'),
                    _DetailRow('Created at', product.createdAt),
                    _DetailRow('Updated at', product.updatedAt),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w800,
      color: _sInk,
      letterSpacing: 0.2,
    ),
  );
}

class _DetailStat extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  const _DetailStat({
    required this.label,
    required this.value,
    this.valueColor = _sInk,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 10.5,
          color: _sSub,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        value,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: valueColor,
        ),
      ),
    ],
  );
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final display = value.trim().isEmpty ? '—' : value;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: _sSub,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              display,
              style: const TextStyle(
                fontSize: 12.5,
                color: _sInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT ICON PREVIEW DIALOG  (with inline icon upload)
// ─────────────────────────────────────────────────────────────────────────────
class _ProductIconPreviewDialog extends StatefulWidget {
  final String productId;
  final String productName;

  const _ProductIconPreviewDialog({
    required this.productId,
    required this.productName,
  });

  @override
  State<_ProductIconPreviewDialog> createState() =>
      _ProductIconPreviewDialogState();
}

class _ProductIconPreviewDialogState extends State<_ProductIconPreviewDialog> {
  bool _uploading = false;
  bool _downloading = false;
  String? _feedbackError;
  String? _feedbackSuccess;

  // Incrementing this forces ProductIcon to rebuild with a fresh network
  // request after a successful upload (busts in-memory image cache).
  int _iconRefreshKey = 0;

  // ── Download icon to device gallery ──────────────────────────────────────
  Future<void> _downloadIcon() async {
    setState(() {
      _feedbackError = null;
      _feedbackSuccess = null;
      _downloading = true;
    });
    try {
      // Try PNG first, fall back to JPG (mirrors ProductIcon load order)
      Uint8List? bytes;
      String ext = 'png';
      for (final e in ['png', 'jpg']) {
        final url = ApiService.productIconProxyUrl(
          widget.productId,
          extension: e,
        );
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          bytes = response.bodyBytes;
          ext = e;
          break;
        }
      }
      if (bytes == null) throw Exception('Image not found on server');

      // Save to temp file then hand off to Gal (saves to device gallery)
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${widget.productId}.$ext');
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

  // ── Upload new icon from gallery ──────────────────────────────────────────
  Future<void> _pickAndUpload() async {
    setState(() {
      _feedbackError = null;
      _feedbackSuccess = null;
    });

    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (file == null) return; // user cancelled

    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final fileName = file.name.isNotEmpty ? file.name : 'icon.jpg';

      await ApiService().uploadProductIcon(widget.productId, bytes, fileName);

      setState(() {
        _feedbackSuccess = 'Icon updated successfully!';
        _iconRefreshKey++; // forces ProductIcon to re-fetch from server
      });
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
    final bool busy = _uploading || _downloading;

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Header: product name + close ───────────────────────────────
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
                      color: _sInk,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 20, color: _sSub),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                ),
              ],
            ),
          ),

          // ── Image viewer ───────────────────────────────────────────────
          Container(
            height: 260,
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6FA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _sBorder),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: InteractiveViewer(
                child: ProductIcon(
                  key: ValueKey(_iconRefreshKey),
                  productId: widget.productId,
                  width: double.infinity,
                  height: double.infinity,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),

          // ── Feedback messages ──────────────────────────────────────────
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
                  color: _sDanger.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _sDanger.withOpacity(0.35)),
                ),
                child: Text(
                  _feedbackError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _sDanger, fontSize: 11.5),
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
                  color: _sSuccess.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _sSuccess.withOpacity(0.35)),
                ),
                child: Text(
                  _feedbackSuccess!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _sSuccess, fontSize: 11.5),
                ),
              ),
            ),

          // ── Action buttons row: Download | Update Icon ─────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
            child: Row(
              children: [
                // Download button
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: ElevatedButton.icon(
                      onPressed: busy ? null : _downloadIcon,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _sPrimary,
                        disabledBackgroundColor: _sPrimary.withOpacity(0.4),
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
                // Update Icon button
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: ElevatedButton.icon(
                      onPressed: busy ? null : _pickAndUpload,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _sPrimary,
                        disabledBackgroundColor: _sPrimary.withOpacity(0.4),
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
                        _uploading ? 'Uploading…' : 'Update Icon',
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

class _MiniStat extends StatelessWidget {
  final String label, value;
  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 9.5,
          color: _sSub,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        value,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: _sInk,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBINED FILTER SHEET  (Type / Status / Visibility — pill strips, no dropdown)
//
// Opened from the filter (tune) icon next to the search field.
// All three filters live in one bottom sheet; each option is a small tappable
// pill — tapping immediately updates the local selection. "Apply" commits
// all three at once; "Reset" clears everything back to "All".
// ─────────────────────────────────────────────────────────────────────────────
class _FilterSheet extends StatefulWidget {
  final String typeFilter;
  final String statusFilter;
  final String hideFilter;
  final void Function(String type, String status, String hide) onApply;

  const _FilterSheet({
    required this.typeFilter,
    required this.statusFilter,
    required this.hideFilter,
    required this.onApply,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String _type;
  late String _status;
  late String _hide;

  @override
  void initState() {
    super.initState();
    _type = widget.typeFilter;
    _status = widget.statusFilter;
    _hide = widget.hideFilter;
  }

  bool get _hasAny =>
      _type.isNotEmpty || _status.isNotEmpty || _hide.isNotEmpty;

  void _reset() => setState(() {
    _type = '';
    _status = '';
    _hide = '';
  });

  void _apply() {
    widget.onApply(_type, _status, _hide);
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
            // ── Drag handle ────────────────────────────────────────────────
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: _sBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // ── Title row ──────────────────────────────────────────────────
            Row(
              children: [
                const Icon(Icons.tune_rounded, size: 18, color: _sPrimary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Filters',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _sInk,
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
                          color: _sDanger,
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20, color: _sSub),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // ── Type ───────────────────────────────────────────────────────
            _FilterPillGroup(
              label: 'Type',
              options: const ['All', 'Regular', 'Nativer', 'Live'],
              selected: _type.isEmpty ? 'All' : _type,
              onSelected: (v) => setState(() => _type = v == 'All' ? '' : v),
            ),
            const SizedBox(height: 16),

            // ── Status ─────────────────────────────────────────────────────
            _FilterPillGroup(
              label: 'Status',
              options: const ['All', 'active', 'inactive'],
              selected: _status.isEmpty ? 'All' : _status,
              onSelected: (v) => setState(() => _status = v == 'All' ? '' : v),
            ),
            const SizedBox(height: 16),

            // ── Visibility ─────────────────────────────────────────────────
            _FilterPillGroup(
              label: 'Visibility',
              options: const ['All', 'hidden', 'visible'],
              selected: _hide.isEmpty ? 'All' : _hide,
              onSelected: (v) => setState(() => _hide = v == 'All' ? '' : v),
            ),
            const SizedBox(height: 20),

            // ── Apply button ───────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: _apply,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _sPrimary,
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

// ── Small tappable pill strip row for one filter's options ─────────────────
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
            color: _sInk,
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
                      color: active ? _sPrimary : _sBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: active ? _sPrimary : _sBorder),
                    ),
                    child: Text(
                      opt,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? Colors.white : _sInk,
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

// ─────────────────────────────────────────────────────────────────────────────
// SUB PRODUCT FORM SHEET  (Add / Edit)
// ─────────────────────────────────────────────────────────────────────────────
class _SubProductFormSheet extends StatefulWidget {
  final String title;
  final GlobalKey<FormState> formKey;
  final TextEditingController nameCtrl,
      displayCtrl,
      tamilCtrl,
      aliasCtrl,
      descCtrl,
      qtyCtrl,
      qsQtyCtrl;
  final TextEditingController mktCtrl, pmnCtrl, natCtrl, spuFromCtrl, spuToCtrl;
  final TextEditingController mrpCtrl,
      offerCtrl,
      discCtrl,
      discPctCtrl,
      offerFromCtrl,
      offerToCtrl,
      offerFromTimeCtrl,
      offerToTimeCtrl;
  final List<_Cat> categories;
  final List<_Unit> units;
  final List<_Area> areas;
  final String selCatId, selUnitId, selAreaId, selType, priceType;
  final String qsUnitId, qsUnitName;
  final bool selPreorder, isAdmin;
  final String? formError;
  final bool isSubmitting;
  final Function(String, String) onCatSelected;
  final Function(String, String) onUnitSelected;
  final Function(String, String) onAreaSelected;
  final Function(String) onTypeChanged;
  final Function(bool) onPreorderChanged;
  final Function(String) onPriceTypeChanged;
  final Function(String) onQtyChanged;
  final VoidCallback onOfferPriceChanged;
  final VoidCallback onSave, onCancel;
  final double Function() getQsQtyHidden;
  final void Function(double) setQsQtyHidden;

  const _SubProductFormSheet({
    required this.title,
    required this.formKey,
    required this.nameCtrl,
    required this.displayCtrl,
    required this.tamilCtrl,
    required this.aliasCtrl,
    required this.descCtrl,
    required this.qtyCtrl,
    required this.qsQtyCtrl,
    required this.mktCtrl,
    required this.pmnCtrl,
    required this.natCtrl,
    required this.spuFromCtrl,
    required this.spuToCtrl,
    required this.mrpCtrl,
    required this.offerCtrl,
    required this.discCtrl,
    required this.discPctCtrl,
    required this.offerFromCtrl,
    required this.offerToCtrl,
    required this.offerFromTimeCtrl,
    required this.offerToTimeCtrl,
    required this.categories,
    required this.units,
    required this.areas,
    required this.selCatId,
    required this.selUnitId,
    required this.selAreaId,
    required this.selType,
    required this.priceType,
    required this.qsUnitId,
    required this.qsUnitName,
    required this.selPreorder,
    required this.isAdmin,
    this.formError,
    required this.isSubmitting,
    required this.onCatSelected,
    required this.onUnitSelected,
    required this.onAreaSelected,
    required this.onTypeChanged,
    required this.onPreorderChanged,
    required this.onPriceTypeChanged,
    required this.onQtyChanged,
    required this.onOfferPriceChanged,
    required this.onSave,
    required this.onCancel,
    required this.getQsQtyHidden,
    required this.setQsQtyHidden,
  });

  @override
  State<_SubProductFormSheet> createState() => _SubProductFormSheetState();
}

class _SubProductFormSheetState extends State<_SubProductFormSheet>
    with TickerProviderStateMixin {
  final _catCtrl = TextEditingController();
  final _unitCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final GlobalKey _catKey = GlobalKey();
  final GlobalKey _unitKey = GlobalKey();
  final GlobalKey _areaKey = GlobalKey();
  OverlayEntry? _catOverlay, _unitOverlay, _areaOverlay;
  List<_Cat> _filteredCats = [];
  List<_Unit> _filteredUnits = [];
  List<_Area> _filteredAreas = [];

  late final AnimationController _anim;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  int _step = 0;
  static const _steps = ['Product', 'Pricing'];
  final _scroll = ScrollController();
  late String _localPriceType;
  late String _localType;
  late bool _localPreorder;

  @override
  void initState() {
    super.initState();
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
    _localPriceType = widget.priceType;
    _localType = widget.selType;
    _localPreorder = widget.selPreorder;

    // pre-fill search fields
    _catCtrl.text =
        widget.categories
            .firstWhere(
              (c) => c.id == widget.selCatId,
              orElse: () => _Cat(id: '', name: ''),
            )
            .name;
    _unitCtrl.text =
        widget.units
            .firstWhere(
              (u) => u.id == widget.selUnitId,
              orElse: () => _Unit(id: '', name: ''),
            )
            .name;
    _areaCtrl.text =
        widget.areas
            .firstWhere(
              (a) => a.id == widget.selAreaId,
              orElse: () => _Area(id: '', name: ''),
            )
            .name;
  }

  @override
  void dispose() {
    _catCtrl.dispose();
    _unitCtrl.dispose();
    _areaCtrl.dispose();
    _anim.dispose();
    _scroll.dispose();
    _catOverlay?.remove();
    _unitOverlay?.remove();
    _areaOverlay?.remove();
    super.dispose();
  }

  void _goStep(int s) {
    if (s == _step) return;
    _anim.reset();
    setState(() => _step = s);
    _anim.forward();
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  // ── Overlay helpers ─────────────────────────────────────────────────────────
  void _showOverlay<T>({
    required GlobalKey key,
    required List<T> items,
    required String Function(T) label,
    required void Function(T) onSelect,
    required OverlayEntry? Function() getter,
    required void Function(OverlayEntry?) setter,
  }) {
    getter()?.remove();
    final rb = key.currentContext?.findRenderObject() as RenderBox?;
    if (rb == null) return;
    final offset = rb.localToGlobal(Offset.zero);
    final entry = OverlayEntry(
      builder:
          (_) => Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: () {
                    getter()?.remove();
                    setter(null);
                  },
                  behavior: HitTestBehavior.translucent,
                ),
              ),
              Positioned(
                left: offset.dx,
                top: offset.dy + rb.size.height,
                width: rb.size.width,
                child: Material(
                  elevation: 8,
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children:
                          items
                              .map(
                                (item) => ListTile(
                                  title: Text(label(item)),
                                  onTap: () {
                                    onSelect(item);
                                    getter()?.remove();
                                    setter(null);
                                    setState(() {});
                                  },
                                ),
                              )
                              .toList(),
                    ),
                  ),
                ),
              ),
            ],
          ),
    );
    setter(entry);
    Overlay.of(context).insert(entry);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Container(
      margin: EdgeInsets.only(top: mq.size.height * 0.06),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        child: Form(
          key: widget.formKey,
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
                            widget.title,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _sInk,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Fill all required fields',
                            style: TextStyle(fontSize: 11, color: _sSub),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: widget.onCancel,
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
                          color: _sSub,
                        ),
                      ),
                    ),
                  ],
                ),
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
                    children: List.generate(_steps.length, (i) {
                      final active = _step == i;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => _goStep(i),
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
                              child: Text(
                                _steps[i],
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight:
                                      active
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                  color: active ? _sInk : _sSub,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              // Dots
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _steps.length,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: _step == i ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: _step == i ? _sPrimary : const Color(0xFFDDE1EA),
                      borderRadius: BorderRadius.circular(3),
                    ),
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
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      child:
                          _step == 0
                              ? _buildProductStep()
                              : _buildPricingStep(),
                    ),
                  ),
                ),
              ),
              // Error
              if (widget.formError != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _sDanger.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _sDanger.withOpacity(0.2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: _sDanger,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.formError!,
                          style: const TextStyle(
                            color: _sDanger,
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
                    if (_step > 0)
                      Expanded(
                        child: _OBtn(
                          label: 'Back',
                          icon: Icons.arrow_back_rounded,
                          onTap: () => _goStep(_step - 1),
                        ),
                      )
                    else
                      Expanded(
                        child: _OBtn(
                          label: 'Cancel',
                          icon: Icons.close_rounded,
                          onTap: widget.onCancel,
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child:
                          _step < _steps.length - 1
                              ? _PBtn(
                                label: 'Continue',
                                icon: Icons.arrow_forward_rounded,
                                isLoading: false,
                                onTap: () => _goStep(_step + 1),
                              )
                              : _PBtn(
                                label: 'Save Product',
                                icon: Icons.check_rounded,
                                isLoading: widget.isSubmitting,
                                onTap:
                                    widget.isSubmitting ? null : widget.onSave,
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

  // ── Step 0: Product Info ──────────────────────────────────────────────────
  Widget _buildProductStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sLabel('Product Names'),
        _fCard(
          children: [
            _sField(
              ctrl: widget.nameCtrl,
              label: 'Product Name',
              required: true,
              icon: Icons.inventory_2_outlined,
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
            _fDiv(),
            _sField(
              ctrl: widget.displayCtrl,
              label: 'Display Name',
              required: true,
              icon: Icons.label_outline_rounded,
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
            _fDiv(),
            _sField(
              ctrl: widget.tamilCtrl,
              label: 'Tamil Name',
              icon: Icons.translate_rounded,
            ),
            _fDiv(),
            _sField(
              ctrl: widget.aliasCtrl,
              label: 'Alias Name',
              icon: Icons.short_text_rounded,
            ),
          ],
        ),
        const SizedBox(height: 14),
        _sLabel('Classification'),
        _fCard(
          children: [
            // Unit
            SizedBox(
              key: _unitKey,
              child: _sField(
                ctrl: _unitCtrl,
                label: 'Unit',
                required: true,
                icon: Icons.straighten_rounded,
                suffix: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: _sSub,
                ),
                onChanged: (v) {
                  _filteredUnits =
                      widget.units
                          .where(
                            (u) =>
                                u.name.toLowerCase().contains(v.toLowerCase()),
                          )
                          .toList();
                  if (_filteredUnits.isNotEmpty) {
                    _showOverlay<_Unit>(
                      key: _unitKey,
                      items: _filteredUnits,
                      label: (u) => u.name,
                      onSelect: (u) {
                        _unitCtrl.text = u.name;
                        widget.onUnitSelected(u.id, u.name);
                      },
                      getter: () => _unitOverlay,
                      setter: (e) => setState(() => _unitOverlay = e),
                    );
                  } else {
                    _unitOverlay?.remove();
                    setState(() => _unitOverlay = null);
                  }
                },
                validator: (v) {
                  if (v?.trim().isEmpty == true) return 'Required';
                  if (widget.selUnitId.isEmpty) return 'Select from list';
                  return null;
                },
              ),
            ),
            _fDiv(),
            // Area
            SizedBox(
              key: _areaKey,
              child: _sField(
                ctrl: _areaCtrl,
                label: 'Area',
                required: true,
                icon: Icons.place_outlined,
                suffix: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: _sSub,
                ),
                onChanged: (v) {
                  _filteredAreas =
                      widget.areas
                          .where(
                            (a) =>
                                a.name.toLowerCase().contains(v.toLowerCase()),
                          )
                          .toList();
                  if (_filteredAreas.isNotEmpty) {
                    _showOverlay<_Area>(
                      key: _areaKey,
                      items: _filteredAreas,
                      label: (a) => a.name,
                      onSelect: (a) {
                        _areaCtrl.text = a.name;
                        widget.onAreaSelected(a.id, a.name);
                      },
                      getter: () => _areaOverlay,
                      setter: (e) => setState(() => _areaOverlay = e),
                    );
                  } else {
                    _areaOverlay?.remove();
                    setState(() => _areaOverlay = null);
                  }
                },
                validator: (v) {
                  if (v?.trim().isEmpty == true) return 'Required';
                  if (widget.selAreaId.isEmpty) return 'Select from list';
                  return null;
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _sLabel('Quantity & Type'),
        _fCard(
          children: [
            // Type dropdown
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
              child: Row(
                children: [
                  const Icon(Icons.sell_outlined, size: 18, color: _sSub),
                  const SizedBox(width: 10),
                  const Text(
                    'Type *',
                    style: TextStyle(fontSize: 13, color: _sSub),
                  ),
                  const Spacer(),
                  DropdownButton<String>(
                    value:
                        ['Regular', 'Nativer', 'Live'].contains(_localType)
                            ? _localType
                            : null,
                    hint: const Text(
                      'Select',
                      style: TextStyle(fontSize: 13, color: _sSub),
                    ),
                    underline: const SizedBox(),
                    items:
                        ['Regular', 'Nativer', 'Live']
                            .map(
                              (t) => DropdownMenuItem(value: t, child: Text(t)),
                            )
                            .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _localType = v);
                        widget.onTypeChanged(v);
                      }
                    },
                  ),
                ],
              ),
            ),
            _fDiv(),
            // Product Qty
            _sField(
              ctrl: widget.qtyCtrl,
              label: 'Product Quantity',
              required: true,
              icon: Icons.scale_outlined,
              suffix: Text(
                widget.selUnitId.isNotEmpty
                    ? widget.units
                        .firstWhere(
                          (u) => u.id == widget.selUnitId,
                          orElse: () => _Unit(id: '', name: ''),
                        )
                        .name
                    : 'unit',
                style: const TextStyle(fontSize: 12, color: _sSub),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
              ],
              onChanged: widget.onQtyChanged,
              validator: (v) {
                final val = double.tryParse(v?.trim() ?? '');
                if (val == null || val <= 0) return 'Enter a valid quantity';
                return null;
              },
            ),
            _fDiv(),
            // QS Qty (calculated, read-only)
            _sField(
              ctrl: widget.qsQtyCtrl,
              label: 'QS Quantity (auto)',
              readOnly: true,
              icon: Icons.calculate_outlined,
              suffix: Text(
                widget.qsUnitName,
                style: const TextStyle(
                  fontSize: 12,
                  color: _sInfo,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _fDiv(),
            // Preorder toggle
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: Row(
                children: [
                  const Icon(Icons.timer_outlined, size: 18, color: _sSub),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Pre-order',
                      style: TextStyle(
                        fontSize: 14,
                        color: _sInk,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Switch(
                    value: _localPreorder,
                    onChanged: (v) {
                      setState(() => _localPreorder = v);
                      widget.onPreorderChanged(v);
                    },
                    activeColor: _sPrimary,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _sLabel('Description'),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE8ECF4)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: TextFormField(
            controller: widget.descCtrl,
            maxLines: 3,
            style: const TextStyle(fontSize: 14, color: _sInk),
            decoration: InputDecoration(
              hintText: 'Optional notes or description…',
              hintStyle: TextStyle(fontSize: 13, color: _sSub.withOpacity(0.6)),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
        ),
      ],
    );
  }

  // ── Step 1: Pricing ────────────────────────────────────────────────────────
  Widget _buildPricingStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Show QS qty summary
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: _sPrimary.withOpacity(0.05),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _sPrimary.withOpacity(0.15)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: _sPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'QS: ${widget.qsQtyCtrl.text.isEmpty ? "—" : widget.qsQtyCtrl.text} ${widget.qsUnitName}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: _sPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Price type selector
        if (widget.isAdmin) ...[
          _sLabel('Price Type'),
          _fCard(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                child: Row(
                  children: [
                    const Icon(
                      Icons.price_change_outlined,
                      size: 18,
                      color: _sSub,
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Source Type *',
                      style: TextStyle(fontSize: 13, color: _sSub),
                    ),
                    const Spacer(),
                    DropdownButton<String>(
                      value: _localPriceType,
                      underline: const SizedBox(),
                      items:
                          ['No', 'spu', 'offer']
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(
                                    t == 'No'
                                        ? 'No Price'
                                        : t == 'spu'
                                        ? 'SPU / Regular'
                                        : 'Offer / Deal',
                                    style: TextStyle(
                                      color:
                                          t == 'spu'
                                              ? _sPrimary
                                              : t == 'offer'
                                              ? _sSuccess
                                              : _sInk,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _localPriceType = v);
                          widget.onPriceTypeChanged(v);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],

        // SPU fields
        if (_localPriceType == 'spu') ...[
          _sLabel('Regular Price (SPU)'),
          _fCard(
            children: [
              _sField(
                ctrl: widget.mktCtrl,
                label: 'Market Price',
                required: true,
                icon: Icons.trending_up_rounded,
                suffix: const Text(
                  '₹',
                  style: TextStyle(
                    fontSize: 14,
                    color: _sSub,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator:
                    (v) =>
                        (double.tryParse(v ?? '') ?? 0) <= 0
                            ? 'Required'
                            : null,
              ),
              _fDiv(),
              _sField(
                ctrl: widget.pmnCtrl,
                label: 'PMN Price',
                icon: Icons.price_check_rounded,
                suffix: const Text(
                  '₹',
                  style: TextStyle(fontSize: 14, color: _sSub),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              _fDiv(),
              _sField(
                ctrl: widget.natCtrl,
                label: 'Nativer Price',
                required: true,
                icon: Icons.local_offer_outlined,
                suffix: const Text(
                  '₹',
                  style: TextStyle(
                    fontSize: 14,
                    color: _sPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator:
                    (v) =>
                        (double.tryParse(v ?? '') ?? 0) <= 0
                            ? 'Required'
                            : null,
              ),
              _fDiv(),
              _dateField(
                widget.spuFromCtrl,
                'Valid From',
                Icons.calendar_today_outlined,
                required: true,
              ),
              _fDiv(),
              _dateField(
                widget.spuToCtrl,
                'Valid To',
                Icons.event_outlined,
                required: true,
              ),
            ],
          ),
        ],

        // Offer fields
        if (_localPriceType == 'offer') ...[
          _sLabel('Offer / Deal Price'),
          _fCard(
            children: [
              _sField(
                ctrl: widget.mrpCtrl,
                label: 'MRP',
                required: true,
                icon: Icons.receipt_long_outlined,
                suffix: const Text(
                  '₹',
                  style: TextStyle(
                    fontSize: 14,
                    color: _sSub,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) {
                  widget.onOfferPriceChanged();
                  setState(() {});
                },
                validator:
                    (v) =>
                        (double.tryParse(v ?? '') ?? 0) <= 0
                            ? 'Required'
                            : null,
              ),
              _fDiv(),
              _sField(
                ctrl: widget.offerCtrl,
                label: 'Offer Price',
                required: true,
                icon: Icons.local_offer_outlined,
                suffix: const Text(
                  '₹',
                  style: TextStyle(
                    fontSize: 14,
                    color: _sSuccess,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) {
                  widget.onOfferPriceChanged();
                  setState(() {});
                },
                validator: (v) {
                  final val = double.tryParse(v ?? '') ?? 0;
                  if (val <= 0) return 'Required';
                  final mrp = double.tryParse(widget.mrpCtrl.text) ?? 0;
                  if (val >= mrp) return 'Must be < MRP';
                  return null;
                },
              ),
              _fDiv(),
              _sField(
                ctrl: widget.discCtrl,
                label: 'Discount',
                readOnly: true,
                icon: Icons.discount_outlined,
              ),
              _fDiv(),
              _sField(
                ctrl: widget.discPctCtrl,
                label: 'Discount %',
                readOnly: true,
                icon: Icons.percent_rounded,
              ),
              _fDiv(),
              _dateField(
                widget.offerFromCtrl,
                'Start Date',
                Icons.calendar_today_outlined,
                required: true,
              ),
              _fDiv(),
              _timeField(
                widget.offerFromTimeCtrl,
                'Start Time',
                Icons.access_time_rounded,
              ),
              _fDiv(),
              _dateField(
                widget.offerToCtrl,
                'End Date',
                Icons.event_outlined,
                required: true,
              ),
              _fDiv(),
              _timeField(
                widget.offerToTimeCtrl,
                'End Time',
                Icons.access_time_outlined,
              ),
            ],
          ),
        ],

        if (_localPriceType == 'No')
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _sSub.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Center(
              child: Text(
                'No price will be set. You can update pricing later.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: _sSub,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ── Date / Time picker helpers ────────────────────────────────────────────
  Future<void> _pickDate(TextEditingController ctrl) async {
    DateTime initial;
    try {
      initial = DateFormat('dd-MM-yyyy').parseStrict(ctrl.text);
    } catch (_) {
      initial = DateTime.tryParse(ctrl.text) ?? DateTime.now();
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _sPrimary),
            ),
            child: child!,
          ),
    );
    if (picked != null) {
      setState(() {
        ctrl.text = DateFormat('dd-MM-yyyy').format(picked);
      });
    }
  }

  Future<void> _pickTime(TextEditingController ctrl) async {
    final parts = ctrl.text.split(':');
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
              colorScheme: const ColorScheme.light(primary: _sPrimary),
            ),
            child: child!,
          ),
    );
    if (picked != null) {
      setState(() {
        final h = picked.hour.toString().padLeft(2, '0');
        final m = picked.minute.toString().padLeft(2, '0');
        ctrl.text = '$h:$m:00';
      });
    }
  }

  Widget _dateField(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    bool required = false,
  }) {
    return GestureDetector(
      onTap: () => _pickDate(ctrl),
      child: AbsorbPointer(
        child: _sField(
          ctrl: ctrl,
          label: label,
          required: required,
          icon: icon,
          suffix: const Icon(
            Icons.calendar_month_rounded,
            size: 18,
            color: _sPrimary,
          ),
          keyboardType: TextInputType.datetime,
        ),
      ),
    );
  }

  Widget _timeField(TextEditingController ctrl, String label, IconData icon) {
    return GestureDetector(
      onTap: () => _pickTime(ctrl),
      child: AbsorbPointer(
        child: _sField(
          ctrl: ctrl,
          label: label,
          icon: icon,
          suffix: const Icon(
            Icons.access_time_rounded,
            size: 18,
            color: _sPrimary,
          ),
          keyboardType: TextInputType.datetime,
        ),
      ),
    );
  }

  // ── Field builder helpers ─────────────────────────────────────────────────
  Widget _sLabel(String t) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      t.toUpperCase(),
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: Color(0xFF9CA3AF),
        letterSpacing: 0.7,
      ),
    ),
  );

  Widget _fCard({required List<Widget> children}) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE8ECF4)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.03),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Column(children: children),
  );

  Widget _fDiv() => Container(
    height: 1,
    margin: const EdgeInsets.only(left: 46),
    color: const Color(0xFFF0F2F7),
  );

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
  }) => TextFormField(
    controller: ctrl,
    keyboardType: keyboardType,
    inputFormatters: inputFormatters,
    readOnly: readOnly,
    onChanged: onChanged,
    style: TextStyle(
      fontSize: 14,
      color: readOnly ? _sSub : _sInk,
      fontWeight: FontWeight.w500,
    ),
    validator: validator,
    decoration: InputDecoration(
      labelText: required ? '$label *' : label,
      labelStyle: const TextStyle(
        fontSize: 13,
        color: _sSub,
        fontWeight: FontWeight.w500,
      ),
      prefixIcon: Icon(icon, size: 18, color: _sSub),
      suffixIcon:
          suffix != null
              ? Padding(
                padding: const EdgeInsets.only(right: 12),
                child: suffix,
              )
              : null,
      suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _sPrimary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _sDanger, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _sDanger, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      filled: readOnly,
      fillColor: readOnly ? const Color(0xFFF5F6FA) : null,
      errorStyle: const TextStyle(fontSize: 10.5, height: 0.9),
    ),
  );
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
          Icon(icon, size: 16, color: _sSub),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _sInk,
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
                  colors: [Color(0xFF7C3AED), Color(0xFF6D28D9)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
        color: onTap == null ? _sGrayLight : null,
        borderRadius: BorderRadius.circular(14),
        boxShadow:
            onTap == null
                ? []
                : [
                  BoxShadow(
                    color: _sPrimary.withOpacity(0.35),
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
                      color: onTap == null ? _sSub : Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    icon,
                    size: 16,
                    color: onTap == null ? _sSub : Colors.white,
                  ),
                ],
              ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// BANNER IMAGE WIDGET  (mirrors _PackingImage pattern from PackingScreen.dart)
// _BannerImage — mirrors BannerManagementScreen._BannerImage exactly.
//
// The filename is ALWAYS passed in by the caller (_BannerPage or
// _BannerTabContent). _buildUrl() is synchronous — sets _url immediately
// in initState so Image.network fires on the very first build, exactly
// like BannerManagementScreen does via item.imageUrl.
//
// No async, no _loading flag, no setState for the URL.
// Only _failed state exists, set from errorBuilder when the proxy 404s.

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

  // Synchronous — identical to BannerManagementScreen._BannerImageState._buildUrl()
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
              color: _sPrimary,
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
      color: _sBg,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _sBorder),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.image_not_supported_outlined, size: 32, color: _sSub),
        const SizedBox(height: 6),
        Text(msg, style: const TextStyle(fontSize: 12, color: _sSub)),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BANNER VIEW DIALOG  (mirrors PHP bannerViewModel exactly)
//
// Shows SPU and Offer banner tabs.
// Each tab uses _BannerImage → ApiService.getBannerById() → proxy URL.
// Footer "Upload Banner" button opens _BannerUploadDialog.
// ─────────────────────────────────────────────────────────────────────────────
class _BannerViewDialog extends StatefulWidget {
  final _SubProduct product;
  final VoidCallback onUpload;

  const _BannerViewDialog({required this.product, required this.onUpload});

  @override
  State<_BannerViewDialog> createState() => _BannerViewDialogState();
}

class _BannerViewDialogState extends State<_BannerViewDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  bool get _hasSpu =>
      widget.product.spuPrice != null &&
      widget.product.spuPrice!.spuId.isNotEmpty;

  bool get _hasOffer =>
      widget.product.offerPrice != null &&
      widget.product.offerPrice!.offerId.isNotEmpty;

  bool get _canUpload => _hasSpu || _hasOffer;

  String _fmtDate(String raw) {
    try {
      final d = DateTime.parse(raw);
      return DateFormat('d MMM y').format(d);
    } catch (_) {
      return raw;
    }
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header ──────────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF7C3AED), Color(0xFF6D28D9)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.image_outlined,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Banners — ${p.productName}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'ID: ${p.productId}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 20,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                  ),
                ],
              ),
            ),

            // ── Tabs ────────────────────────────────────────────────────────
            Container(
              color: Colors.white,
              child: TabBar(
                controller: _tabs,
                labelColor: _sPrimary,
                unselectedLabelColor: _sSub,
                indicatorColor: _sPrimary,
                indicatorWeight: 2.5,
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                tabs: [
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.local_offer_outlined, size: 14),
                        SizedBox(width: 5),
                        Text('Regular'),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.local_fire_department_outlined, size: 14),
                        SizedBox(width: 5),
                        Text('Offer'),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── Tab body ────────────────────────────────────────────────────
            Flexible(
              child: SizedBox(
                height: 300,
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _BannerTabContent(
                      hasPriceData: _hasSpu,
                      type: 'spu',
                      rawId: p.spuPrice?.spuId ?? '',
                      validityLabel:
                          _hasSpu
                              ? '${_fmtDate(p.spuPrice!.fromDate)} → '
                                  '${_fmtDate(p.spuPrice!.toDate)}  ·  '
                                  '₹${p.spuPrice!.nativerPrice.toStringAsFixed(2)}'
                              : '',
                    ),
                    _BannerTabContent(
                      hasPriceData: _hasOffer,
                      type: 'offer',
                      rawId: p.offerPrice?.offerId ?? '',
                      validityLabel:
                          _hasOffer
                              ? '${_fmtDate(p.offerPrice!.fromDate)} → '
                                  '${_fmtDate(p.offerPrice!.toDate)}  ·  '
                                  '₹${p.offerPrice!.offerPriceVal.toStringAsFixed(2)}'
                              : '',
                    ),
                  ],
                ),
              ),
            ),

            // ── Footer ──────────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: _sBorder)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close', style: TextStyle(color: _sSub)),
                  ),
                  if (_canUpload) ...[
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: widget.onUpload,
                      icon: const Icon(Icons.upload_outlined, size: 15),
                      label: const Text(
                        'Upload Banner',
                        style: TextStyle(fontSize: 13),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _sPrimary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── One tab pane inside _BannerViewDialog ─────────────────────────────────────
// Stateful so it can call getBannerById once in initState, store the filename,
// then pass it synchronously to _BannerImage (no second API call).
class _BannerTabContent extends StatefulWidget {
  final bool hasPriceData;
  final String type; // 'spu' or 'offer'
  final String rawId; // spu_id or offer_id
  final String validityLabel;

  const _BannerTabContent({
    required this.hasPriceData,
    required this.type,
    required this.rawId,
    required this.validityLabel,
  });

  @override
  State<_BannerTabContent> createState() => _BannerTabContentState();
}

class _BannerTabContentState extends State<_BannerTabContent> {
  // null = loading, non-null = resolved (empty string = not found)
  String? _filename;
  bool _fetchDone = false;

  @override
  void initState() {
    super.initState();
    if (widget.hasPriceData && widget.rawId.isNotEmpty) {
      _fetchFilename();
    } else {
      _fetchDone = true; // nothing to fetch
    }
  }

  Future<void> _fetchFilename() async {
    try {
      final result = await ApiService().getBannerById(
        type: widget.type,
        id: widget.rawId,
      );
      final fn = (result?['filename'] as String? ?? '').trim();
      if (mounted)
        setState(() {
          _filename = fn.isNotEmpty ? fn : null;
          _fetchDone = true;
        });
    } catch (_) {
      if (mounted)
        setState(() {
          _filename = null;
          _fetchDone = true;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type;

    if (!widget.hasPriceData || widget.rawId.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.info_outline, size: 32, color: _sSub.withOpacity(0.5)),
            const SizedBox(height: 8),
            Text(
              'No active ${type.toUpperCase()} for this product',
              style: const TextStyle(fontSize: 13, color: _sSub),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.validityLabel.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: (type == 'spu' ? _sPrimary : _sSuccess).withOpacity(
                  0.07,
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: (type == 'spu' ? _sPrimary : _sSuccess).withOpacity(
                    0.25,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    type == 'spu'
                        ? Icons.local_offer_outlined
                        : Icons.local_fire_department_outlined,
                    size: 13,
                    color: type == 'spu' ? _sPrimary : _sSuccess,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.validityLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: type == 'spu' ? _sPrimary : _sSuccess,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // ── Image area ────────────────────────────────────────────────────
          if (!_fetchDone)
            // Still loading filename from getBannerById
            const SizedBox(
              height: 180,
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: _sPrimary,
                ),
              ),
            )
          else if (_filename == null)
            // getBannerById returned no banner
            Container(
              height: 180,
              width: double.infinity,
              decoration: BoxDecoration(
                color: _sBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _sBorder),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.image_not_supported_outlined,
                    size: 32,
                    color: _sSub,
                  ),
                  SizedBox(height: 6),
                  Text(
                    'No banner uploaded yet',
                    style: TextStyle(fontSize: 12, color: _sSub),
                  ),
                ],
              ),
            )
          else
            // Filename known — _BannerImage is synchronous from here
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: _BannerImage(filename: _filename!, height: 180),
            ),
        ],
      ),
    );
  }
}

// ── Single banner-fetching page (used inline in the upload dialog) ─────────
// Independently fetches/loads the banner for its own type ('spu' or 'offer').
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
              CircularProgressIndicator(strokeWidth: 2, color: _sPrimary),
              SizedBox(height: 12),
              Text(
                'Loading banner…',
                style: TextStyle(fontSize: 12, color: _sSub),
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
          color: _sBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _sBorder),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: 36,
              color: _sSub.withOpacity(0.5),
            ),
            const SizedBox(height: 8),
            Text(
              widget.rawId.isEmpty
                  ? 'No active $label banner for this product'
                  : (_errorMsg ?? 'No $label banner uploaded yet'),
              style: const TextStyle(fontSize: 12, color: _sSub),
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

// ─────────────────────────────────────────────────────────────────────────────
// BANNER UPLOAD DIALOG  (mirrors PHP bannerUploadModal exactly)
//
// Shows:
//   • SPU / Offer type selector (radio — disabled if only one type exists)
//   • Active price info row (date range + price + id)
//   • Image picker with inline preview (name / size / dimensions)
//   • Upload button with spinner
// ─────────────────────────────────────────────────────────────────────────────
class _BannerUploadDialog extends StatefulWidget {
  final _SubProduct product;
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

  // ── Switch banner type with a directional slide ────────────────────────────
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

  // ── Helpers ───────────────────────────────────────────────────────────────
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

  // ── Image picker ─────────────────────────────────────────────────────────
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

  // ── View existing banner — now shown inline in this same dialog ────────────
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

  // ── Back to upload mode from the existing-banner view ──────────────────────
  void _backToUpload() {
    setState(() => _viewingExisting = false);
  }

  // ── Upload ────────────────────────────────────────────────────────────────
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
        productId: widget.product.productId,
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

  // ── Build ─────────────────────────────────────────────────────────────────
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
              // ── Header ───────────────────────────────────────────────────
              Row(
                children: [
                  const Icon(Icons.image_outlined, color: _sPrimary, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Upload Banner',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _sInk,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _uploading ? null : () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: _sSub,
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
                widget.product.productName,
                style: const TextStyle(
                  fontSize: 12,
                  color: _sSub,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 14),

              // ── Banner type selector ──────────────────────────────────────
              const Text(
                'Select Banner Type',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _sInk,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _TypeRadio(
                    label: 'Regular',
                    icon: Icons.local_offer_outlined,
                    iconColor: _sPrimary,
                    value: 'spu',
                    groupValue: _bannerType,
                    enabled: _hasSpu,
                    onChanged: _uploading ? null : (v) => _switchBannerType(v),
                  ),
                  const SizedBox(width: 10),
                  _TypeRadio(
                    label: 'Offer',
                    icon: Icons.local_fire_department_outlined,
                    iconColor: _sDanger,
                    value: 'offer',
                    groupValue: _bannerType,
                    enabled: _hasOffer,
                    onChanged: _uploading ? null : (v) => _switchBannerType(v),
                  ),
                  const SizedBox(width: 10),
                  // ── View existing banner for the selected type ────────────
                  Tooltip(
                    message: 'View',
                    child: GestureDetector(
                      onTap: _uploading ? null : _viewExistingBanner,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: _sInfo.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _sInfo.withOpacity(0.30)),
                        ),
                        child: Icon(
                          Icons.visibility_outlined,
                          size: 17,
                          color: _uploading ? _sSub : _sInfo,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ── Sliding content: active price info + image picker ─────────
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
                      // ── Active price info ───────────────────────────────
                      _ActivePriceInfo(
                        type: _bannerType,
                        spu: widget.product.spuPrice,
                        offer: widget.product.offerPrice,
                        fmt: _fmt,
                      ),
                      const SizedBox(height: 14),

                      if (_viewingExisting) ...[
                        // ── Current banner (inline view) ──────────────────
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Current Banner',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _sInk,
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
                                    color: _sPrimary,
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
                        // ── Image picker area ───────────────────────────────
                        const Text(
                          'Choose Banner Image',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _sInk,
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
                                  color: _sBorder,
                                  style: BorderStyle.solid,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: const [
                                  Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 32,
                                    color: _sSub,
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'Tap to select image',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: _sSub,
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
                              border: Border.all(color: _sBorder),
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
                                          color: _sSub,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: _uploading ? null : _clearPick,
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: _sSub,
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
                                            color: _sInk,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Text(
                                        _pickedSize ?? '',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: _sSub,
                                        ),
                                      ),
                                      if (_pickedDims != null &&
                                          _pickedDims!.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Text(
                                          _pickedDims!,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: _sSub,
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

              // ── Feedback ──────────────────────────────────────────────────
              if (_feedbackError != null)
                _FeedbackBanner(message: _feedbackError!, isError: true),
              if (_feedbackSuccess != null)
                _FeedbackBanner(message: _feedbackSuccess!, isError: false),
              if (_feedbackError != null || _feedbackSuccess != null)
                const SizedBox(height: 10),

              // ── Upload button ─────────────────────────────────────────────
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: _uploading ? null : _upload,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _sPrimary,
                    disabledBackgroundColor: _sPrimary.withOpacity(0.4),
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

// ── Type radio chip ────────────────────────────────────────────────────────────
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
                    ? _sPrimary.withOpacity(0.08)
                    : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color:
                  !enabled
                      ? _sBorder
                      : selected
                      ? _sPrimary
                      : _sBorder,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 14, color: !enabled ? _sSub : iconColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: !enabled ? _sSub : _sInk,
                  ),
                ),
              ),
              if (!enabled)
                const Text('N/A', style: TextStyle(fontSize: 10, color: _sSub)),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Active price info row ──────────────────────────────────────────────────────
class _ActivePriceInfo extends StatelessWidget {
  final String type;
  final _SpuPrice? spu;
  final _OfferPrice? offer;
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
        return _InfoBox(
          label: 'SPU',
          text: 'No active SPU',
          color: _sSub,
          bgColor: const Color(0xFFF5F6FA),
        );
      }
      return _InfoBox(
        label: 'SPU',
        text:
            '${fmt(spu!.fromDate)} → ${fmt(spu!.toDate)}  ·  ₹${spu!.nativerPrice.toStringAsFixed(2)}  (ID: ${spu!.spuId})',
        color: _sPrimary,
        bgColor: _sPrimary.withOpacity(0.06),
      );
    } else {
      if (!hasOffer) {
        return _InfoBox(
          label: 'Offer',
          text: 'No active Offer',
          color: _sSub,
          bgColor: const Color(0xFFF5F6FA),
        );
      }
      return _InfoBox(
        label: 'Offer',
        text:
            '${fmt(offer!.fromDate)} → ${fmt(offer!.toDate)}  ·  ₹${offer!.offerPriceVal.toStringAsFixed(2)}  (ID: ${offer!.offerId})',
        color: _sSuccess,
        bgColor: _sSuccess.withOpacity(0.06),
      );
    }
  }
}

class _InfoBox extends StatelessWidget {
  final String label, text;
  final Color color, bgColor;
  const _InfoBox({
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

// ── Feedback message banner ────────────────────────────────────────────────────
class _FeedbackBanner extends StatelessWidget {
  final String message;
  final bool isError;
  const _FeedbackBanner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final color = isError ? _sDanger : _sSuccess;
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

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT ICON  (inlined — no separate widgets/ProductIcon.dart needed)
//
// Load order:
//   1. Try PNG  → product_icon_proxy.php?image_path=products/<id>.png
//   2. On error → Try JPG  → product_icon_proxy.php?image_path=products/<id>.jpg
//   3. On error → Show default placeholder icon
// ─────────────────────────────────────────────────────────────────────────────

class ProductIcon extends StatefulWidget {
  final String productId;
  final double width;
  final double height;
  final BoxFit fit;

  const ProductIcon({
    super.key,
    required this.productId,
    this.width = 44,
    this.height = 44,
    this.fit = BoxFit.cover,
  });

  @override
  State<ProductIcon> createState() => _ProductIconState();
}

class _ProductIconState extends State<ProductIcon> {
  // 0 = trying PNG, 1 = trying JPG, 2 = all failed → show placeholder
  int _stage = 0;

  String get _currentUrl {
    if (_stage == 0) {
      return ApiService.productIconProxyUrl(widget.productId, extension: 'png');
    }
    return ApiService.productIconProxyUrl(widget.productId, extension: 'jpg');
  }

  void _onError() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _stage++);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_stage >= 2) return _placeholder();

    return Image.network(
      _currentUrl,
      key: ValueKey(_currentUrl),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (context, error, stackTrace) {
        _onError();
        return _placeholder();
      },
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: Center(
            child: SizedBox(
              width: widget.width * 0.35,
              height: widget.height * 0.35,
              child: const CircularProgressIndicator(
                strokeWidth: 1.5,
                color: Color(0xFF7C3AED),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder() => Container(
    width: widget.width,
    height: widget.height,
    decoration: BoxDecoration(
      color: const Color(0xFFF0F2F7),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Icon(
      Icons.image_not_supported_outlined,
      size: widget.width * 0.45,
      color: const Color(0xFF9CA3AF),
    ),
  );
}
