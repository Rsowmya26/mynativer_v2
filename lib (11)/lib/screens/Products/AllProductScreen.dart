// lib/screens/Products/AllProductsScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// ALL PRODUCTS SCREEN  (whole master products list — NOT scoped to one
// qs_product_id, unlike SubProductsScreen.dart).
//
// Functionalities in this screen (only these — no add/edit/enable-disable):
//   1. Listing        → get_product_with_price   (paginated, 25 / page)
//   2. Banner view     → GetBannerById.php + banner_image_proxy.php
//      Banner upload   → UploadBanner.php
//   3. Icon view        → product_icon_proxy.php
//      Icon upload      → UploadIcon.php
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
import '../../services/api_service.dart';
import 'AddProductScreen.dart'; // Import the new add product screen

// ─── Design tokens ──────────────────────────────────────────────────────────────
const Color _aBg = Color(0xFFF5F6FA);
const Color _aWhite = Color(0xFFFFFFFF);
const Color _aCard = Color(0xFFFFFFFF);
const Color _aBorder = Color(0xFFE8ECF2);
const Color _aInk = Color(0xFF0F1724);
const Color _aSub = Color(0xFF7A849A);
const Color _aPrimary = Color(0xFF7C3AED);
const Color _aSuccess = Color(0xFF10B981);
const Color _aDanger = Color(0xFFEF4444);
const Color _aWarning = Color(0xFFF59E0B);
const Color _aInfo = Color(0xFF3B82F6);
const Color _aGray = Color(0xFF6B7280);
const Color _aGrayLight = Color(0xFFE5E7EB);
const double _aRadius = 12.0;
const int _aPerPage = 25;

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS (same as before)
// ─────────────────────────────────────────────────────────────────────────────
// To this:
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
  final bool isActive, isHidden;
  final String createdAt, updatedAt;
  final _SpuPrice? spuPrice;
  final _OfferPrice? offerPrice;
  final double? latestPurchasePrice;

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
    this.createdAt = '',
    this.updatedAt = '',
    this.spuPrice,
    this.offerPrice,
    this.latestPurchasePrice,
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
    if (j['latest_purchase_price'] is Map &&
        (j['latest_purchase_price'] as Map).containsKey('purchase_price')) {
      purchasePrice = double.tryParse(
        j['latest_purchase_price']['purchase_price']?.toString() ?? '',
      );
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
      createdAt: j['created_at']?.toString().trim() ?? '',
      updatedAt: j['updated_at']?.toString().trim() ?? '',
      spuPrice: spu,
      offerPrice: offer,
      latestPurchasePrice: purchasePrice,
    );
  }

  // ── Card-display helpers (mirrors ExistingProduct in AddProductScreen) ──

  // Compact badge label, e.g. "1kg", "250g" — abbreviated unit, no space.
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

  // Price priority: offer price wins whenever it exists — nativer/spu
  // price is only used when there's no offer.
  double? get displayPrice {
    if (offerPrice != null && offerPrice!.offerId.isNotEmpty) {
      return offerPrice!.offerPriceVal;
    }
    if (spuPrice != null && spuPrice!.spuId.isNotEmpty) {
      return spuPrice!.nativerPrice;
    }
    return null;
  }

  // The strike-through reference price paired with displayPrice above.
  double? get strikePrice {
    if (offerPrice != null && offerPrice!.offerId.isNotEmpty) {
      return offerPrice!.mrpPrice;
    }
    if (spuPrice != null && spuPrice!.spuId.isNotEmpty) {
      return spuPrice!.marketPrice;
    }
    return null;
  }

  // 'Deal' badge for offer pricing, 'Regular' for plain spu pricing, null
  // when there's no price to show at all.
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
  const AllProductsScreen({super.key});

  @override
  State<AllProductsScreen> createState() => _AllProductsScreenState();
}

class _AllProductsScreenState extends State<AllProductsScreen> {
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

  // ── Navigation to Add Product Screen ────────────────────────────────────
  Future<void> _openAddProduct() async {
    if (_openingAddProduct) return;
    setState(() => _openingAddProduct = true);

    // Only re-fetch whichever lists are still empty (e.g. if the FAB was
    // tapped before initState's calls finished, or a call failed earlier).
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
            ),
      ),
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
                onTap: () => _openDetails(context, _products[i]),
                onIconTap: () => _openIconPreview(context, _products[i]),
                onBannerTap: () => _openBannerView(context, _products[i]),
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
  // DIALOG / MODAL OPENERS (same as before)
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
            onViewBanner: () => _openBannerView(context, product),
            onViewIcon: () => _openIconPreview(context, product),
          ),
    );
  }

  void _openBannerView(BuildContext context, _Product product) {
    showDialog(
      context: context,
      builder:
          (_) => _BannerViewDialog(
            product: product,
            onUpload: () {
              Navigator.of(context).pop();
              _openBannerUpload(context, product);
            },
          ),
    );
  }

  void _openBannerUpload(BuildContext context, _Product product) {
    showDialog(
      context: context,
      builder:
          (_) => _BannerUploadDialog(
            product: product,
            onSuccess: () => _loadProducts(silent: true),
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
// PRODUCT CARD (without edit button)
// ─────────────────────────────────────────────────────────────────────────────
class _ProductCard extends StatelessWidget {
  final _Product product;
  final VoidCallback onTap;
  final VoidCallback onIconTap;
  final VoidCallback onBannerTap;

  const _ProductCard({
    required this.product,
    required this.onTap,
    required this.onIconTap,
    required this.onBannerTap,
  });

  // "110" for whole numbers, "110.50" otherwise.
  static String _fmtPrice(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: product.isActive ? _aBorder : _aDanger.withOpacity(0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Image zone — the only flexible child, so it fills
              // whatever height the details zone and action strip below
              // don't need. ───────────────────────────────────────────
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
                    // Qty + unit badge, overlapping the image zone's
                    // bottom-right corner.
                    Positioned(
                      bottom: 6,
                      right: 6,
                      child: _overlapBadge(
                        product.qtyLabel,
                        color: _aInk,
                        bold: true,
                      ),
                    ),
                    // Inactive / hidden status, top-right — this screen
                    // has no toggle, so it's shown as a read-only flag.
                    if (!product.isActive || product.isHidden)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: _overlapBadge(
                          !product.isActive ? 'Inactive' : 'Hidden',
                          color: _aDanger,
                        ),
                      ),
                  ],
                ),
              ),
              // ── Details zone: name → category/unit → price ────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      product.displayName.isNotEmpty
                          ? product.displayName
                          : (product.productName.trim().isEmpty
                              ? '(Untitled product)'
                              : product.productName),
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
                      product.categoryName.isNotEmpty
                          ? product.categoryName
                          : (product.description?.isNotEmpty == true
                              ? product.description!
                              : 'No category'),
                      textAlign: TextAlign.left,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        color: _aSub,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _priceRow(product),
                  ],
                ),
              ),
              // ── Action strip: banner upload / view details ───────────
              Container(height: 1, color: _aBorder),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                color: _aBg.withOpacity(0.5),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _cardIconAction(
                      Icons.image_outlined,
                      color: _aWarning,
                      onTap: onBannerTap,
                    ),
                    _cardIconAction(
                      Icons.visibility_outlined,
                      color: _aPrimary,
                      onTap: onTap,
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

  // Badge that overlaps the top corners of the product image. The price
  // badge uses a solid orange fill with white text so it pops clearly
  // over any photo; the qty/unit badge (`bold: true`) gets a solid dark
  // fill with white text.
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

  // Small tap target used in the action row. Each action gets a soft
  // tinted rounded-square background in its own accent color.
  Widget _cardIconAction(
    IconData icon, {
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withOpacity(0.10),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
  }

  // Price + strike-through reference price, or a muted "No price" label
  // when the product has neither an offer price nor a spu price.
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

// ─── Small colored pill badge ─────────────────────────────────────────────────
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

// ─── Price grid cell ───────────────────────────────────────────────────────────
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
              border: Border(right: BorderSide(color: _aBorder, width: 1)),
            ),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: _aSub,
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

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT DETAILS MODAL (without edit/delete)
// ─────────────────────────────────────────────────────────────────────────────
class _ProductDetailsModal extends StatelessWidget {
  final _Product product;
  final VoidCallback onViewBanner;
  final VoidCallback onViewIcon;

  const _ProductDetailsModal({
    required this.product,
    required this.onViewBanner,
    required this.onViewIcon,
  });

  String _fmtNum(double v) =>
      v.toStringAsFixed(v == v.truncateToDouble() ? 0 : 2);

  String _fmtDate(String s) {
    if (s.trim().isEmpty) return '—';
    try {
      final d = DateTime.parse(s.trim());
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
            color: _aCard,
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
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                  children: [
                    // ── Header: icon + name + active badge ────────────────
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: onViewIcon,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: ProductIcon(
                              productId: product.productId,
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                            ),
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
                                      product.productName.trim().isEmpty
                                          ? '(Untitled product)'
                                          : product.productName,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        color: _aInk,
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
                                              ? _aSuccess
                                              : _aGray)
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
                                                ? _aSuccess
                                                : _aGray,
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
                                  color: _aSub,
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
                                    color: _aInfo,
                                  ),
                                  if (product.categoryName.isNotEmpty)
                                    _Badge(
                                      text: product.categoryName,
                                      color: _aPrimary,
                                    ),
                                  if (product.type.isNotEmpty)
                                    _Badge(text: product.type, color: _aGray),
                                  if (product.isHidden)
                                    _Badge(text: 'Hidden', color: _aGray),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // ── Quick action buttons: Banner / Icon ───────────────
                    Row(
                      children: [
                        const Spacer(),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: onViewBanner,
                            icon: const Icon(
                              Icons.image_outlined,
                              size: 16,
                              color: _aWarning,
                            ),
                            label: const Text(
                              'Banner',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: _aInk,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: _aBorder),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: onViewIcon,
                            icon: const Icon(
                              Icons.photo_outlined,
                              size: 16,
                              color: _aPrimary,
                            ),
                            label: const Text(
                              'Icon',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: _aInk,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: _aBorder),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                        const Spacer(),
                      ],
                    ),
                    const SizedBox(height: 18),

                    _SectionTitle('Pricing'),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _aBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _aBorder),
                      ),
                      child: Row(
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
                          Expanded(
                            child: _DetailStat(
                              label: 'Regular price',
                              value: _money(product.spuPrice?.nativerPrice),
                              valueColor: _aPrimary,
                            ),
                          ),
                          Expanded(
                            child: _DetailStat(
                              label: 'Offer price',
                              value: _money(product.offerPrice?.offerPriceVal),
                              valueColor: _aSuccess,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    _SectionTitle('Details'),
                    const SizedBox(height: 8),
                    _DetailRow('Product ID', product.productId),
                    _DetailRow('Category', product.categoryName),
                    _DetailRow('Area', product.area),
                    _DetailRow('Type', product.type),
                    _DetailRow('Tamil name', product.tamilName ?? ''),
                    _DetailRow('Alias name', product.aliasName ?? ''),
                    _DetailRow('Description', product.description ?? ''),
                    _DetailRow('Created', _fmtDate(product.createdAt)),
                    _DetailRow('Updated', _fmtDate(product.updatedAt)),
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
      color: _aInk,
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
    this.valueColor = _aInk,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 10.5,
          color: _aSub,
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
                color: _aSub,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              display,
              style: const TextStyle(
                fontSize: 12.5,
                color: _aInk,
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
                      // ── Type ─────────────────────────────────────────────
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

                      // ── Status ───────────────────────────────────────────
                      _FilterPillGroup(
                        label: 'Status',
                        options: const ['all', 'active', 'inactive'],
                        selected: _status,
                        onSelected: (v) => setState(() => _status = v),
                      ),
                      const SizedBox(height: 16),

                      // ── Visibility ────────────────────────────────────────
                      _FilterPillGroup(
                        label: 'Visibility',
                        options: const ['all', 'hidden', 'visible'],
                        selected: _hide,
                        onSelected: (v) => setState(() => _hide = v),
                      ),
                      const SizedBox(height: 16),

                      // ── Category ─────────────────────────────────────────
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

                      // ── Apply button ──────────────────────────────────────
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

// ── Single-select pill strip ──────────────────────────────────────────────────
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
// PRODUCT ICON PREVIEW DIALOG (same as before)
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
// PRODUCT ICON (same as before)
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
    clipBehavior: Clip.antiAlias,
    padding: EdgeInsets.all(widget.width * 0.14),
    child: Image.asset('default.png', fit: BoxFit.contain),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BANNER IMAGE (same as before)
// ─────────────────────────────────────────────────────────────────────────────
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

// ─────────────────────────────────────────────────────────────────────────────
// BANNER VIEW DIALOG (same as before)
// ─────────────────────────────────────────────────────────────────────────────
class _BannerViewDialog extends StatefulWidget {
  final _Product product;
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
            Container(
              color: Colors.white,
              child: TabBar(
                controller: _tabs,
                labelColor: _aPrimary,
                unselectedLabelColor: _aSub,
                indicatorColor: _aPrimary,
                indicatorWeight: 2.5,
                labelStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                tabs: const [
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.local_offer_outlined, size: 14),
                        SizedBox(width: 5),
                        Text('Regular'),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.local_fire_department_outlined, size: 14),
                        SizedBox(width: 5),
                        Text('Offer'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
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
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: _aBorder)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close', style: TextStyle(color: _aSub)),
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
                        backgroundColor: _aPrimary,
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

// ── Banner tab content ─────────────────────────────────────────────────────────
class _BannerTabContent extends StatefulWidget {
  final bool hasPriceData;
  final String type;
  final String rawId;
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
  String? _filename;
  bool _fetchDone = false;

  @override
  void initState() {
    super.initState();
    if (widget.hasPriceData && widget.rawId.isNotEmpty) {
      _fetchFilename();
    } else {
      _fetchDone = true;
    }
  }

  Future<void> _fetchFilename() async {
    try {
      final result = await ApiService().getBannerById(
        type: widget.type,
        id: widget.rawId,
      );
      final fn = (result?['filename'] as String? ?? '').trim();
      if (mounted) {
        setState(() {
          _filename = fn.isNotEmpty ? fn : null;
          _fetchDone = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _filename = null;
          _fetchDone = true;
        });
      }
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
            Icon(Icons.info_outline, size: 32, color: _aSub.withOpacity(0.5)),
            const SizedBox(height: 8),
            Text(
              'No active ${type.toUpperCase()} for this product',
              style: const TextStyle(fontSize: 13, color: _aSub),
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
                color: (type == 'spu' ? _aPrimary : _aSuccess).withOpacity(
                  0.07,
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: (type == 'spu' ? _aPrimary : _aSuccess).withOpacity(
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
                    color: type == 'spu' ? _aPrimary : _aSuccess,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.validityLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: type == 'spu' ? _aPrimary : _aSuccess,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (!_fetchDone)
            const SizedBox(
              height: 180,
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: _aPrimary,
                ),
              ),
            )
          else if (_filename == null)
            Container(
              height: 180,
              width: double.infinity,
              decoration: BoxDecoration(
                color: _aBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _aBorder),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.image_not_supported_outlined,
                    size: 32,
                    color: _aSub,
                  ),
                  SizedBox(height: 6),
                  Text(
                    'No banner uploaded yet',
                    style: TextStyle(fontSize: 12, color: _aSub),
                  ),
                ],
              ),
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: _BannerImage(filename: _filename!, height: 180),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// BANNER UPLOAD DIALOG (same as before)
// ─────────────────────────────────────────────────────────────────────────────
class _BannerUploadDialog extends StatefulWidget {
  final _Product product;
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

  void _switchBannerType(String newType) {
    if (newType == _bannerType) return;
    setState(() {
      _slideForward = newType == 'offer';
      _bannerType = newType;
    });
  }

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
                widget.product.productName,
                style: const TextStyle(
                  fontSize: 12,
                  color: _aSub,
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
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F6FA),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _aBorder),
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
                                      child: const Text(
                                        'Preview',
                                        style: TextStyle(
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

// ── Type radio chip ────────────────────────────────────────────────────────────
class _TypeRadio extends StatelessWidget {
  final String label, value, groupValue;
  final IconData icon;
  final Color iconColor;
  final bool enabled;
  final void Function(String)? onChanged;

  const _TypeRadio({
    required this.label,
    required this.value,
    required this.groupValue,
    required this.icon,
    required this.iconColor,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value == groupValue;
    return Expanded(
      child: GestureDetector(
        onTap: enabled && onChanged != null ? () => onChanged!(value) : null,
        child: Container(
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

// ── Active price info ─────────────────────────────────────────────────────────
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
          color: _aSub,
          bgColor: const Color(0xFFF5F6FA),
        );
      }
      return _InfoBox(
        label: 'SPU',
        text:
            '${fmt(spu!.fromDate)} → ${fmt(spu!.toDate)}  ·  ₹${spu!.nativerPrice.toStringAsFixed(2)}  (ID: ${spu!.spuId})',
        color: _aPrimary,
        bgColor: _aPrimary.withOpacity(0.06),
      );
    } else {
      if (!hasOffer) {
        return _InfoBox(
          label: 'Offer',
          text: 'No active Offer',
          color: _aSub,
          bgColor: const Color(0xFFF5F6FA),
        );
      }
      return _InfoBox(
        label: 'Offer',
        text:
            '${fmt(offer!.fromDate)} → ${fmt(offer!.toDate)}  ·  ₹${offer!.offerPriceVal.toStringAsFixed(2)}  (ID: ${offer!.offerId})',
        color: _aSuccess,
        bgColor: _aSuccess.withOpacity(0.06),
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

// ── Feedback banner ────────────────────────────────────────────────────────────
class _FeedbackBanner extends StatelessWidget {
  final String message;
  final bool isError;
  const _FeedbackBanner({required this.message, required this.isError});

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

// ─────────────────────────────────────────────────────────────────────────────
// BANNER PAGE (single banner fetch) used in upload dialog
// ─────────────────────────────────────────────────────────────────────────────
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
              CircularProgressIndicator(strokeWidth: 2, color: _aPrimary),
              const SizedBox(height: 12),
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
