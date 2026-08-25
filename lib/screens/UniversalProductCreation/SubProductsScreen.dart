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
//   • enable_disable_product          → toggle active/inactive (admin)
//
// Navigation: push from UniversalProductCreationScreen with:
//   Navigator.push(context, MaterialPageRoute(builder: (_) =>
//     SubProductsScreen(
//       qsProductId:   product.productId,
//       qsProductName: product.productName,
//       qsUnit:        product.unit,
//       qsUnitId:      product.unitId,
//       qsCategoryId:  product.categoryId,
//       qsCategoryName: product.categoryName,
//       isAdmin:       _isAdmin,
//     )));
// ─────────────────────────────────────────────────────────────────────────────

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

// ─── Import the Add/Edit Form and Models ──────────────────────────────────
import '../Products/add_product_form.dart';
import '../Products/add_product_models.dart';
import '../Products/AllProductScreen.dart'; // For Cat, Unit, Area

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

  // ── Employee ─────────────────────────────────────────────────────────────────
  String _employeeId = '';

  // ── Form state ──────────────────────────────────────────────────────────────
  bool _openingForm = false;

  @override
  void initState() {
    super.initState();
    _loadEmployeeProfile();
    _loadProducts();
    _loadDropdowns();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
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
  // OPEN ADD/EDIT USING THE SHARED AddProductForm
  // ─────────────────────────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────
  // OPEN ADD/EDIT USING THE SHARED AddProductForm
  // ─────────────────────────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────────────
  // OPEN ADD/EDIT USING THE SHARED AddProductForm
  // ─────────────────────────────────────────────────────────────────────────

  /// Converts internal _SubProduct to ExistingProduct for the form
  ExistingProduct _convertToExistingProduct(_SubProduct p) {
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
      isActive: p.isActive,
      isHidden: p.isHidden,
      preorder: p.preorder,
      description: p.description ?? '',
      spuPrice:
          p.spuPrice != null
              ? SpuPrice(
                spuId: p.spuPrice!.spuId,
                marketPrice: p.spuPrice!.marketPrice,
                pmnPrice: p.spuPrice!.pmnPrice,
                nativerPrice: p.spuPrice!.nativerPrice,
                fromDate: p.spuPrice!.fromDate,
                toDate: p.spuPrice!.toDate,
              )
              : null,
      offerPrice:
          p.offerPrice != null
              ? OfferPrice(
                offerId: p.offerPrice!.offerId,
                mrpPrice: p.offerPrice!.mrpPrice,
                offerPrice: p.offerPrice!.offerPriceVal,
                discountPrice: p.offerPrice!.discountPrice,
                discountPercentage: p.offerPrice!.discountPct,
                fromDate: p.offerPrice!.fromDate,
                toDate: p.offerPrice!.toDate,
                fromTime: p.offerPrice!.fromTime,
                toTime: p.offerPrice!.toTime,
              )
              : null,
      latestUnitPrice: p.latestPurchasePrice,
      latestPurchasePrice: p.latestPurchasePrice,
    );
  }

  /// Creates a QSProduct object from the widget params
  QSProduct _createQSProduct() {
    return QSProduct(
      id: widget.qsProductId,
      name: widget.qsProductName,
      displayName: widget.qsProductName,
      categoryId: widget.qsCategoryId,
      categoryName: widget.qsCategoryName,
      unitId: widget.qsUnitId,
      unit: widget.qsUnit,
    );
  }

  /// Opens the Add Product form (Bottom Sheet)
  void _openAddForm() {
    if (_openingForm) return;
    setState(() => _openingForm = true);

    _ensureDropdownsLoaded().then((_) {
      if (!mounted) return;
      setState(() => _openingForm = false);

      final categories =
          _categories.map((c) => Cat(id: c.id, name: c.name)).toList();
      final units = _units.map((u) => Unit(id: u.id, name: u.name)).toList();
      final areas = _areas.map((a) => Area(id: a.id, name: a.name)).toList();

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder:
            (ctx) => AddProductForm(
              qsProduct: _createQSProduct(),
              existingProduct: null,
              categories: categories,
              units: units,
              areas: areas,
              mode: 'bottomsheet',
              isAdmin: widget.isAdmin,
              onSuccess: () {
                _loadProducts(silent: true);
                Navigator.of(ctx).pop();
              },
              onCancel: () => Navigator.of(ctx).pop(),
            ),
      );
    });
  }

  /// Opens the Edit Product form (Full Screen)
  void _openEditForm(_SubProduct product) {
    if (_openingForm) return;
    setState(() => _openingForm = true);

    _ensureDropdownsLoaded().then((_) {
      if (!mounted) return;
      setState(() => _openingForm = false);

      final categories =
          _categories.map((c) => Cat(id: c.id, name: c.name)).toList();
      final units = _units.map((u) => Unit(id: u.id, name: u.name)).toList();
      final areas = _areas.map((a) => Area(id: a.id, name: a.name)).toList();

      final existingProduct = _convertToExistingProduct(product);

      Navigator.push(
        context,
        MaterialPageRoute(
          builder:
              (_) => AddProductForm(
                qsProduct: _createQSProduct(),
                existingProduct: existingProduct,
                categories: categories,
                units: units,
                areas: areas,
                mode: 'fullscreen',
                isAdmin: widget.isAdmin,
                onSuccess: () {
                  _loadProducts(silent: true);
                  Navigator.pop(context);
                },
                onCancel: () => Navigator.pop(context),
              ),
        ),
      );
    });
  }

  Future<void> _ensureDropdownsLoaded() async {
    final futures = <Future>[];
    if (_categories.isEmpty) futures.add(_loadDropdowns());
    if (_units.isEmpty) futures.add(_loadDropdowns());
    if (_areas.isEmpty) futures.add(_loadDropdowns());
    if (futures.isNotEmpty) await Future.wait(futures);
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
        onPressed: _openingForm ? null : _openAddForm,
        icon:
            _openingForm
                ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _sPrimary,
                  ),
                )
                : const Icon(
                  Icons.add_circle_rounded,
                  color: _sPrimary,
                  size: 20,
                ),
        label: Text(
          _openingForm ? '' : 'Add',
          style: const TextStyle(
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
            // ── Filter icon ───────────────────────────────────────────────────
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

  // ── Combined filter sheet ──────────────────────────────────────────────────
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
                  onEdit: () => _openEditForm(_products[i]),
                  onToggle: (v) => _toggleActive(_products[i], v),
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
// SUB PRODUCT CARD  (unchanged from original)
// ─────────────────────────────────────────────────────────────────────────────
class _SubProductCard extends StatelessWidget {
  final _SubProduct product;
  final bool isAdmin;
  final VoidCallback onEdit;
  final void Function(bool)? onToggle;

  const _SubProductCard({
    required this.product,
    required this.isAdmin,
    required this.onEdit,
    this.onToggle,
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
                    // ── Product Icon ─────────────────────────────────────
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

                              if (onToggle != null) ...[
                                const SizedBox(width: 6),
                                // Non-admins still see the normal
                                // enabled/disabled colors — just can't tap
                                // it. IgnorePointer (not onChanged: null)
                                // so the switch never falls back to its
                                // faded "disabled" color scheme.
                                IgnorePointer(
                                  ignoring: !isAdmin,
                                  child: _EnableToggle(
                                    value: product.isActive,
                                    onChanged: onToggle!,
                                    compact: true,
                                  ),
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

              // ── Price grid ─────────────────────────────────────────────────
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

// ─── Small colored pill badge ──────────────────────────────────────────────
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

// ─── Price grid cell ────────────────────────────────────────────────────────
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

// ─── Enable / disable toggle switch ─────────────────────────────────────────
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
// SUB PRODUCT — FULL DETAILS MODAL  (unchanged)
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
                    // ── Header ────────────────────────────────────────────────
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
// PRODUCT ICON PREVIEW DIALOG  (unchanged)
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
  int _iconRefreshKey = 0;

  Future<void> _downloadIcon() async {
    setState(() {
      _feedbackError = null;
      _feedbackSuccess = null;
      _downloading = true;
    });
    try {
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
    if (file == null) return;

    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final fileName = file.name.isNotEmpty ? file.name : 'icon.jpg';

      await ApiService().uploadProductIcon(widget.productId, bytes, fileName);

      setState(() {
        _feedbackSuccess = 'Icon updated successfully!';
        _iconRefreshKey++;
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

// ─────────────────────────────────────────────────────────────────────────────
// FILTER SHEET  (unchanged)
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

            _FilterPillGroup(
              label: 'Type',
              options: const ['All', 'Regular', 'Nativer', 'Live'],
              selected: _type.isEmpty ? 'All' : _type,
              onSelected: (v) => setState(() => _type = v == 'All' ? '' : v),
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
              label: 'Visibility',
              options: const ['All', 'hidden', 'visible'],
              selected: _hide.isEmpty ? 'All' : _hide,
              onSelected: (v) => setState(() => _hide = v == 'All' ? '' : v),
            ),
            const SizedBox(height: 20),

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
// BANNER UPLOAD DIALOG (unchanged - kept from original)
// ─────────────────────────────────────────────────────────────────────────────

class _BannerUploadDialog extends StatefulWidget {
  final _SubProduct product;
  final VoidCallback onSuccess;

  const _BannerUploadDialog({required this.product, required this.onSuccess});

  @override
  State<_BannerUploadDialog> createState() => _BannerUploadDialogState();
}

class _BannerUploadDialogState extends State<_BannerUploadDialog> {
  late String _bannerType;
  bool _slideForward = true;
  XFile? _pickedFile;
  Uint8List? _pickedBytes;
  String? _pickedName;
  String? _pickedSize;
  String? _pickedDims;
  bool _uploading = false;
  String? _feedbackError;
  String? _feedbackSuccess;
  bool _viewingExisting = false;

  @override
  void initState() {
    super.initState();
    final hasSpu =
        widget.product.spuPrice != null &&
        widget.product.spuPrice!.spuId.isNotEmpty;
    _bannerType = hasSpu ? 'spu' : 'offer';
  }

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
    if (d.length < 10) return d;
    return '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
  }

  void _switchBannerType(String newType) {
    if (newType == _bannerType) return;
    setState(() {
      _slideForward = newType == 'offer';
      _bannerType = newType;
    });
  }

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

  void _backToUpload() {
    setState(() => _viewingExisting = false);
  }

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
                      _ActivePriceInfo(
                        type: _bannerType,
                        spu: widget.product.spuPrice,
                        offer: widget.product.offerPrice,
                        fmt: _fmt,
                      ),
                      const SizedBox(height: 14),

                      if (_viewingExisting) ...[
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
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F6FA),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _sBorder),
                            ),
                            child: Column(
                              children: [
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

              if (_feedbackError != null)
                _FeedbackBanner(message: _feedbackError!, isError: true),
              if (_feedbackSuccess != null)
                _FeedbackBanner(message: _feedbackSuccess!, isError: false),
              if (_feedbackError != null || _feedbackSuccess != null)
                const SizedBox(height: 10),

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

// ── Active price info ──────────────────────────────────────────────────────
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

// ── Info box ──────────────────────────────────────────────────────────────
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

// ── Feedback banner ──────────────────────────────────────────────────────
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

// ── Banner Page ──────────────────────────────────────────────────────────
class _BannerPage extends StatefulWidget {
  final String type;
  final String rawId;

  const _BannerPage({
    required this.type,
    required this.rawId,
    required ValueKey<String> key,
  }) : super(key: key);

  @override
  State<_BannerPage> createState() => _BannerPageState();
}

class _BannerPageState extends State<_BannerPage> {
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

// ── Banner Image ─────────────────────────────────────────────────────────
class _BannerImage extends StatefulWidget {
  final String filename;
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
    _buildUrl();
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
      errorBuilder: (_, __, ___) => _placeholder('Failed to load banner'),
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
// PRODUCT ICON  (unchanged)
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
