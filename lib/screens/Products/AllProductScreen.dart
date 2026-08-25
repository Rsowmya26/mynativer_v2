// lib/screens/Products/AllProductsScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// ALL PRODUCTS SCREEN  (whole master products list — NOT scoped to one
// qs_product_id, unlike SubProductsScreen.dart).
//
// Functionalities in this screen:
//   1. Listing        → get_product_with_price   (paginated, 25 / page)
//   2. Edit Product   → Opens fullscreen edit form
//   3. Toggle Active  → enable_disable_product
//   4. Icon view      → product_icon_proxy.php
//   5. Price History  → get_product_price_history
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:gal/gal.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import 'AddProductScreen.dart';
import 'add_product_models.dart';
import 'add_product_form.dart';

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
const int _aPerPage = 26;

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

class _Product {
  final String productId, productName, displayName;
  final String? tamilName, aliasName, description;
  final String categoryId, categoryName;
  final String unitId, unit;
  final String areaId, area;
  final double productQty;
  final String type;
  final bool isActive, isHidden, preorder;
  final String createdAt, updatedAt;
  final _SpuPrice? spuPrice;
  final _OfferPrice? offerPrice;
  final double? latestPurchasePrice;
  final double? latestUnitPrice;
  final String qsProductId, qsProductName, qsUnit;
  final double qsQty;

  _Product({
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
    required this.isActive,
    required this.isHidden,
    this.preorder = false,
    this.createdAt = '',
    this.updatedAt = '',
    this.spuPrice,
    this.offerPrice,
    this.latestPurchasePrice,
    this.latestUnitPrice,
    this.qsProductId = '',
    this.qsProductName = '',
    this.qsUnit = '',
    this.qsQty = 0,
  });

  factory _Product.fromJson(Map<String, dynamic> j) {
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
    double? unitPrice;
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
    }

    return _Product(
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
      isActive: b(j['active']),
      isHidden: b(j['hide']),
      preorder: b(j['preorder']),
      createdAt: j['created_at']?.toString().trim() ?? '',
      updatedAt: j['updated_at']?.toString().trim() ?? '',
      spuPrice: spu,
      offerPrice: offer,
      latestPurchasePrice: purchasePrice,
      latestUnitPrice: unitPrice,
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      qsUnit: j['qs_unit']?.toString() ?? '',
      qsQty: d(j['qs_qty']),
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
    return '$qtyStr$abbrev';
  }

  double? get displayPrice {
    if (offerPrice != null && offerPrice!.offerId.isNotEmpty) {
      return offerPrice!.offerPriceVal;
    }
    if (spuPrice != null && spuPrice!.spuId.isNotEmpty) {
      return spuPrice!.nativerPrice;
    }
    return null;
  }

  double? get strikePrice {
    if (offerPrice != null && offerPrice!.offerId.isNotEmpty) {
      return offerPrice!.mrpPrice;
    }
    if (spuPrice != null && spuPrice!.spuId.isNotEmpty) {
      return spuPrice!.marketPrice;
    }
    return null;
  }

  String? get priceBadgeLabel {
    if (offerPrice != null && offerPrice!.offerId.isNotEmpty) return 'Deal';
    if (spuPrice != null && spuPrice!.spuId.isNotEmpty) return 'Regular';
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class AllProductsScreen extends StatefulWidget {
  final bool isAdmin; // ← Add this

  const AllProductsScreen({super.key, required this.isAdmin}); // ← Add required

  @override
  State<AllProductsScreen> createState() => _AllProductsScreenState();
}

class _AllProductsScreenState extends State<AllProductsScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Admin';

  @override
  String getAnalyticsPageName() => 'ProductManager';
  final _api = ApiService();

  // ── List state ──────────────────────────────────────────────────────────
  List<_Product> _products = [];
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
  String _statusFilter = 'all';
  String _hideFilter = 'all';
  List<String> _categoryFilter = [];

  List<Cat> _categories = [];
  List<Unit> _units = [];
  List<Area> _areas = [];
  bool _openingAddProduct = false;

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
          'status': _statusFilter,
          'hide': _hideFilter,
          'category_id': _categoryFilter,
          'page': _currentPage,
          'per_page': _aPerPage,
        },
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final c = data['content'] as Map<String, dynamic>;
        final list =
            (c['products'] as List? ?? [])
                .map((e) => _Product.fromJson(e as Map<String, dynamic>))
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
        if (mounted) setState(() => _products = list);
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
              categories: _categories,
              units: _units,
              areas: _areas,
              onProductAdded: () => _loadProducts(silent: true),
              isAdmin: widget.isAdmin, // ← ADD THIS!
            ),
      ),
    );
  }

  // ─── Convert _Product to ExistingProduct ──────────────────────────────
  ExistingProduct _convertToExistingProduct(_Product p) {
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
      latestUnitPrice: p.latestUnitPrice,
      latestPurchasePrice: p.latestPurchasePrice,
    );
  }

  // ─── Create QSProduct from _Product ──────────────────────────────────
  QSProduct _createQSProduct(_Product p) {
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

  // ─── Open Edit Form (Full Screen) ──────────────────────────────────────────
  void _openEditProduct(_Product product) {
    final existingProduct = _convertToExistingProduct(product);
    final qsProduct = _createQSProduct(product);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddProductForm(
              qsProduct: qsProduct,
              existingProduct: existingProduct,
              categories: _categories,
              units: _units,
              areas: _areas,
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
  }

  // ─── Toggle Active ──────────────────────────────────────────────────────
  Future<void> _toggleActive(_Product p, bool newActive) async {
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

  // ─── Price History ──────────────────────────────────────────────────────
  void _showPriceHistorySheet(_Product p) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return _PriceHistorySheet(
          api: _api,
          productId: p.productId,
          productLabel:
              p.displayName.isNotEmpty ? p.displayName : p.productName,
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _aBg,
      appBar: _buildAppBar(),
      body: SafeArea(
        top: false,
        child: Column(
          children: [_buildSearchBar(), Expanded(child: _buildBody())],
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
          'All Products',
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
      Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: _aPrimary,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: _openingAddProduct ? null : _openAddProduct,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _openingAddProduct
                      ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                      : const Icon(
                        Icons.add_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                  const SizedBox(width: 4),
                  const Text(
                    'Add',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _buildSearchBar() {
    final hasActiveFilters =
        !(_typeFilter.isEmpty ||
            (_typeFilter.length == 3 &&
                _typeFilter.contains('Regular') &&
                _typeFilter.contains('Nativer') &&
                _typeFilter.contains('Live'))) ||
        _statusFilter != 'all' ||
        _hideFilter != 'all' ||
        _categoryFilter.isNotEmpty;

    return Container(
      color: _aWhite,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              style: const TextStyle(fontSize: 13.5),
              decoration: InputDecoration(
                hintText: 'Search products…',
                hintStyle: const TextStyle(fontSize: 13, color: _aSub),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: _aSub,
                ),
                suffixIcon:
                    _searchCtrl.text.isNotEmpty
                        ? IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: _aSub,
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
              onSubmitted: (_) {
                _currentPage = 1;
                _loadProducts();
              },
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _openFilterSheet,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: hasActiveFilters ? _aPrimary.withOpacity(0.08) : _aBg,
                borderRadius: BorderRadius.circular(_aRadius),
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
                      top: 7,
                      right: 8,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: _aDanger,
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
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 60),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.64,
          ),
          itemCount: _products.length,
          itemBuilder:
              (_, i) => _ProductCard(
                product: _products[i],
                isAdmin: widget.isAdmin, // ← Pass it here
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
            statusFilter: _statusFilter,
            hideFilter: _hideFilter,
            categoryFilter: _categoryFilter,
            categories: _categories,
            onApply: (type, status, hide, catIds) {
              setState(() {
                _typeFilter = type;
                _statusFilter = status;
                _hideFilter = hide;
                _categoryFilter = catIds;
                _currentPage = 1;
              });
              _loadProducts();
            },
          ),
    );
  }

  void _openDetails(BuildContext context, _Product product) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _ProductDetailsModal(
            product: product,
            onViewIcon: () => _openIconPreview(context, product),
            onViewPriceHistory: () {
              Navigator.of(context).pop();
              _showPriceHistorySheet(product);
            },
          ),
    );
  }

  void _openIconPreview(BuildContext context, _Product product) {
    showDialog(
      context: context,
      builder:
          (_) => _ProductIconPreviewDialog(
            productId: product.productId,
            productName: product.productName,
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT CARD (Matches AddProductScreen's _existingProductCard)
// ─────────────────────────────────────────────────────────────────────────────
class _ProductCard extends StatelessWidget {
  final _Product product;
  final bool isAdmin; // ← Add this
  final VoidCallback onTap;
  final VoidCallback onIconTap;
  final void Function(bool) onToggle;
  final VoidCallback onInfoTap;

  const _ProductCard({
    required this.product,
    required this.isAdmin, // ← Add required
    required this.onTap,
    required this.onIconTap,
    required this.onToggle,
    required this.onInfoTap,
  });

  static String _fmtPrice(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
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
          border: Border.all(color: _aBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Image zone ─────────────────────────────────────────────────
            Expanded(
              child: Stack(
                children: [
                  GestureDetector(
                    onTap: onIconTap,
                    child: Container(
                      width: double.infinity,
                      height: double.infinity,
                      color: _aBg,
                      alignment: Alignment.center,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: ProductIcon(
                          productId: product.productId,
                          width: 132,
                          height: 132,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  if (product.priceBadgeLabel != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: _overlapBadge(
                        product.priceBadgeLabel!,
                        color: _aWarning,
                      ),
                    ),
                  Positioned(
                    bottom: 6,
                    right: 6,
                    child: _overlapBadge(
                      product.qtyLabel,
                      color: _aPrimary,
                      bold: true,
                    ),
                  ),
                ],
              ),
            ),
            // ── Details zone ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _priceRow(product),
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
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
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
                      fontSize: 10,
                      color: _aSub,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: _aBorder),
            // ── Action strip: Info button + Toggle ────────────────────────
            // ── Action strip: Info button + Toggle ────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              color: _aBg.withOpacity(0.5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // Info button
                  Material(
                    color: _aPrimary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: onInfoTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(
                              Icons.remove_red_eye_outlined,
                              size: 13,
                              color: _aPrimary,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Info',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _aPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Toggle switch - Only admins can interact
                  SizedBox(
                    width: 34,
                    height: 24,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: IgnorePointer(
                        // ← Add this wrapper
                        ignoring: !isAdmin, // ← Blocks taps for non-admins
                        child: Switch(
                          value: product.isActive,
                          onChanged:
                              onToggle, // ← Always has callback (not null)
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
          ],
        ),
      ),
    );
  }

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
        color: color,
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

  Widget _priceRow(_Product p) {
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
          '₹${_fmtPrice(price)}',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _aInk,
          ),
        ),
        if (strike != null && strike > price) ...[
          const SizedBox(width: 6),
          Text(
            '₹${_fmtPrice(strike)}',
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
// PRODUCT DETAILS MODAL (Matches AddProductScreen's _showProductDetailsSheet:
// same header + "Product Info" / "Price Details" tabs + boxed detail cards)
// ─────────────────────────────────────────────────────────────────────────────
class _ProductDetailsModal extends StatelessWidget {
  final _Product product;
  final VoidCallback onViewIcon;
  final VoidCallback onViewPriceHistory;

  const _ProductDetailsModal({
    required this.product,
    required this.onViewIcon,
    required this.onViewPriceHistory,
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

  @override
  Widget build(BuildContext context) {
    final p = product;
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
                      GestureDetector(
                        onTap: onViewIcon,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: ProductIcon(
                            productId: p.productId,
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
                              p.displayName.isNotEmpty
                                  ? p.displayName
                                  : p.productName,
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
                              'ID: ${p.productId}',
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
                  child: DefaultTabController(
                    length: 2,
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
                              Tab(text: 'Product Info'),
                              Tab(text: 'Price Details'),
                            ],
                          ),
                        ),
                        Container(height: 1, color: _aBorder),
                        Expanded(
                          child: TabBarView(
                            children: [
                              _buildProductInfoTab(p, ctx),
                              _buildPriceDetailsTab(p, ctx),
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
  }

  Widget _buildProductInfoTab(_Product p, BuildContext ctx) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        40 + MediaQuery.of(ctx).padding.bottom + 40,
      ),
      children: [
        _detailSectionLabel('Product Info'),
        _detailCard([
          _detailRow('Product Name', p.productName),
          _detailRow('Display Name', p.displayName),
          if ((p.tamilName ?? '').isNotEmpty)
            _detailRow('Tamil Name', p.tamilName!),
          if ((p.aliasName ?? '').isNotEmpty)
            _detailRow('Alias Name', p.aliasName!),
          _detailRow('Category', p.categoryName),
          _detailRow('Qty / Unit', p.qtyLabel),
          _detailRow('Type', p.type),
          _detailRow('Area', p.area.trim()),
          _detailRow(
            'Description',
            (p.description ?? '').isNotEmpty
                ? p.description!
                : 'No description added',
          ),
        ]),
        const SizedBox(height: 16),
        _detailSectionLabel('QS Mapping'),
        _detailCard([
          _detailRow(
            'QS Product',
            p.qsProductName.isNotEmpty ? p.qsProductName : '-',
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
            valueColor: p.isActive ? _aSuccess : _aDanger,
            bold: true,
          ),
          _detailRow(
            'Hidden',
            p.isHidden ? 'Yes' : 'No',
            valueColor: p.isHidden ? _aWarning : _aSub,
          ),
          _detailRow('Pre-order', p.preorder ? 'Yes' : 'No'),
          if (p.createdAt.isNotEmpty)
            _detailRow('Created At', _fmtDateTime(p.createdAt)),
          if (p.updatedAt.isNotEmpty)
            _detailRow('Updated At', _fmtDateTime(p.updatedAt)),
        ]),
      ],
    );
  }

  Widget _buildPriceDetailsTab(_Product p, BuildContext ctx) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        40 + MediaQuery.of(ctx).padding.bottom + 40,
      ),
      children: [
        _detailSectionLabel('Pricing'),
        if (p.offerPrice != null) ...[
          _detailSectionLabel('Offer Price'),
          _detailCard([
            _detailRow(
              'Offer Price',
              '₹${p.offerPrice!.offerPriceVal.toStringAsFixed(2)}',
              valueColor: _aSuccess,
              bold: true,
            ),
            _detailRow('MRP', '₹${p.offerPrice!.mrpPrice.toStringAsFixed(2)}'),
            _detailRow(
              'Discount',
              '₹${p.offerPrice!.discountPrice.toStringAsFixed(2)} (${p.offerPrice!.discountPct.toStringAsFixed(1)}%)',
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
        if (p.offerPrice == null && p.spuPrice == null) ...[
          _detailCard([_detailRow('Price', 'Not set', valueColor: _aSub)]),
          const SizedBox(height: 16),
        ],
        if (p.latestUnitPrice != null || p.latestPurchasePrice != null) ...[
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
          const SizedBox(height: 16),
        ],
        // ─── Price History Button ──────────────────────────────────────────
        GestureDetector(
          onTap: onViewPriceHistory,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: _aPrimary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _aPrimary.withOpacity(0.25)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(Icons.history_rounded, size: 16, color: _aPrimary),
                SizedBox(width: 6),
                Text(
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
// FILTER SHEET (same as before)
// ─────────────────────────────────────────────────────────────────────────────
class _FilterSheet extends StatefulWidget {
  final List<String> typeFilter;
  final String statusFilter;
  final String hideFilter;
  final List<String> categoryFilter;
  final List<Cat> categories;
  final void Function(
    List<String> type,
    String status,
    String hide,
    List<String> categoryIds,
  )
  onApply;

  const _FilterSheet({
    required this.typeFilter,
    required this.statusFilter,
    required this.hideFilter,
    required this.categoryFilter,
    required this.categories,
    required this.onApply,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late List<String> _type;
  late String _status;
  late String _hide;
  late List<String> _catIds;

  static const _allTypes = ['Regular', 'Nativer', 'Live'];

  @override
  void initState() {
    super.initState();
    _type =
        widget.typeFilter.isEmpty
            ? List.of(_allTypes)
            : List.of(widget.typeFilter);
    _status = widget.statusFilter;
    _hide = widget.hideFilter;
    _catIds = List.of(widget.categoryFilter);
  }

  bool get _hasAny =>
      !(_type.isEmpty ||
          (_type.length == 3 && _allTypes.every(_type.contains))) ||
      _status != 'all' ||
      _hide != 'all' ||
      _catIds.isNotEmpty;

  void _reset() => setState(() {
    _type = List.of(_allTypes);
    _status = 'all';
    _hide = 'all';
    _catIds = [];
  });

  void _apply() {
    widget.onApply(_type, _status, _hide, _catIds);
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

  void _toggleCategory(String id) {
    setState(() {
      if (_catIds.contains(id)) {
        _catIds.remove(id);
      } else {
        _catIds.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: _aBorder,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          const Icon(
                            Icons.tune_rounded,
                            size: 18,
                            color: _aPrimary,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Filters',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _aInk,
                              ),
                            ),
                          ),
                          if (_hasAny)
                            GestureDetector(
                              onTap: _reset,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: 4,
                                  horizontal: 2,
                                ),
                                child: Text(
                                  'Reset',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: _aDanger,
                                  ),
                                ),
                              ),
                            ),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 20,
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
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      const Text(
                        'Type',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _aInk,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children:
                            _allTypes.map((t) {
                              final active = _type.contains(t);
                              return GestureDetector(
                                onTap: () => _toggleType(t),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active ? _aPrimary : _aBg,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: active ? _aPrimary : _aBorder,
                                    ),
                                  ),
                                  child: Text(
                                    t,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight:
                                          active
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                      color: active ? Colors.white : _aInk,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                      ),
                      const SizedBox(height: 16),

                      _FilterPillGroup(
                        label: 'Status',
                        options: const ['all', 'active', 'inactive'],
                        selected: _status,
                        onSelected: (v) => setState(() => _status = v),
                      ),
                      const SizedBox(height: 16),

                      _FilterPillGroup(
                        label: 'Visibility',
                        options: const ['all', 'hidden', 'visible'],
                        selected: _hide,
                        onSelected: (v) => setState(() => _hide = v),
                      ),
                      const SizedBox(height: 16),

                      if (widget.categories.isNotEmpty) ...[
                        const Text(
                          'Category',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _aInk,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children:
                              widget.categories.map((c) {
                                final active = _catIds.contains(c.id);
                                return GestureDetector(
                                  onTap: () => _toggleCategory(c.id),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: active ? _aPrimary : _aBg,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: active ? _aPrimary : _aBorder,
                                      ),
                                    ),
                                    child: Text(
                                      c.name,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight:
                                            active
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                        color: active ? Colors.white : _aInk,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                        ),
                        const SizedBox(height: 20),
                      ],

                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton(
                          onPressed: _apply,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _aPrimary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
                          ),
                          child: const Text(
                            'Apply Filters',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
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
      },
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
            color: _aInk,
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
                      color: active ? _aPrimary : _aBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: active ? _aPrimary : _aBorder),
                    ),
                    child: Text(
                      opt,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? Colors.white : _aInk,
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
// PRODUCT ICON PREVIEW DIALOG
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
// PRODUCT ICON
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
                color: _aPrimary,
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
    clipBehavior: Clip.antiAlias,
    padding: EdgeInsets.all(widget.width * 0.14),
    child: Image.asset('default.png', fit: BoxFit.contain),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// PRICE HISTORY SHEET
// ─────────────────────────────────────────────────────────────────────────────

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

  String _fmtDate(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '-';
    final parsed = DateTime.tryParse(s);
    if (parsed == null) return s;
    return DateFormat('dd MMM yyyy').format(parsed);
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
        columns: const ['From Date', 'To Date', 'Nat Price', 'MRP'],
        widths: const [82, 82, 70, 62],
        rows:
            _regular
                .map(
                  (r) => [
                    _fmtDate(r.fromDate),
                    _fmtDate(r.toDate),
                    '₹${r.nativerPrice.toStringAsFixed(2)}',
                    '₹${r.marketPrice.toStringAsFixed(2)}',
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
        columns: const ['Start', 'End', 'Offer', 'MRP'],
        widths: const [78, 78, 62, 58],
        rows:
            _deals
                .map(
                  (r) => [
                    '${_fmtDate(r.fromDate)}\n${_fmtTime12(r.fromTime)}',
                    '${_fmtDate(r.toDate)}\n${_fmtTime12(r.toTime)}',
                    '₹${r.offerPrice.toStringAsFixed(2)}',
                    '₹${r.mrpPrice.toStringAsFixed(2)}',
                  ],
                )
                .toList(),
      ),
    );
  }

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
