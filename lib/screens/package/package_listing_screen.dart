// lib/screens/package/package_listing_screen.dart
//
// Package Listing Screen — mirrors package_listing.php
// ─────────────────────────────────────────────────────────────────────────────
// Features:
//   - List all packages with filters (Duration,
//     Category, Status, Search)
//   - Pagination (20 per page) — in the AppBar
//   - Add Package — floating action button (Super Admin only)
//   - Card tap → EditPackageScreen (Super Admin) / details modal (others)
//   - Eye icon → view details modal
//   - Toggle status (Super Admin only)
//   - Icon upload
//   - Banner view/upload
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../Products/product_icon_slots.dart';
import 'add_package_screen.dart';
import 'edit_package_screen.dart';
import 'category_available_days_screen.dart';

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
  static const info = Color(0xFF3B82F6);
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class ListingPackage {
  final String packageId;
  final String packageName;
  final int packageDuration;
  final double packagePrice;
  final double marketPrice;
  final double nativerPrice;
  final double productPriceLimit;
  final double buffer;
  final bool isActive;
  final String productId;
  final String displayName;
  final String tamilName;
  final String aliasName;
  final String categoryId;
  final String categoryName;
  final String area;
  final String areaId;
  final String description;
  final String iconUrl;
  /// Saved icon file names from `product.product_image` (null = key missing).
  final List<String>? imageFiles;
  final String spuId;
  final String spuFromDate;
  final String spuToDate;
  final bool isInternalListing;
  final bool isAppListing;
  final String createdByName;
  final String updatedByName;
  final String indexUpdatedAt;
  final List<ListingPackageProduct> packageProducts;
  final bool hasActivePrice;
  final String approvalStatus; // pending | approved | rejected | ''
  final String rejectionReason;

  const ListingPackage({
    this.imageFiles,
    required this.packageId,
    required this.packageName,
    required this.packageDuration,
    required this.packagePrice,
    required this.marketPrice,
    required this.nativerPrice,
    required this.productPriceLimit,
    required this.buffer,
    required this.isActive,
    required this.productId,
    required this.displayName,
    required this.tamilName,
    required this.aliasName,
    required this.categoryId,
    required this.categoryName,
    required this.area,
    this.areaId = '',
    required this.description,
    this.iconUrl = '',
    required this.spuId,
    required this.spuFromDate,
    required this.spuToDate,
    required this.isInternalListing,
    required this.isAppListing,
    required this.createdByName,
    required this.updatedByName,
    required this.indexUpdatedAt,
    required this.packageProducts,
    required this.hasActivePrice,
    this.approvalStatus = '',
    this.rejectionReason = '',
  });

  factory ListingPackage.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
    final product = (j['product'] as Map?)?.cast<String, dynamic>() ?? {};
    final pricing = (product['pricing'] as Map?)?.cast<String, dynamic>() ?? {};
    final rawProducts = (j['package_products'] as List?) ?? const [];
    final products =
        rawProducts
            .whereType<Map>()
            .map(
              (e) => ListingPackageProduct.fromJson(e.cast<String, dynamic>()),
            )
            .toList();
    // The package's own product can have `pricing: null` (no active price),
    // so fall back to package_price and to the first child's SPU dates.
    final firstChildPricing =
        rawProducts.isNotEmpty && rawProducts.first is Map
            ? ((rawProducts.first as Map)['pricing'] as Map?)
                    ?.cast<String, dynamic>() ??
                <String, dynamic>{}
            : <String, dynamic>{};
    final createdBy = (j['created_by'] as Map?)?.cast<String, dynamic>() ?? {};
    final updatedBy = (j['updated_by'] as Map?)?.cast<String, dynamic>() ?? {};

    final approval = (j['approval'] as Map?)?.cast<String, dynamic>() ?? {};
    final approvalStatus =
        (j['approval_status'] ?? approval['approval_status'] ?? '')
            .toString()
            .trim()
            .toLowerCase();

    // ── Active-price gate ──────────────────────────────────────────
    // true  → show nativer as package price, market struck-out as MRP
    // false → show "Price not updated"
    final rawFlag = product['has_active_price'];
    final flagTrue = rawFlag == true || rawFlag == 1 || rawFlag == 'true';
    final nativePrice = d(pricing['nativer_price']);
    final hasActivePrice = flagTrue && nativePrice > 0;

    return ListingPackage(
      packageId: j['package_id']?.toString() ?? '',
      packageName:
          j['package_name']?.toString() ??
          product['product_name']?.toString() ??
          '-',
      packageDuration:
          int.tryParse(j['package_duration']?.toString() ?? '') ?? 0,
      packagePrice: hasActivePrice ? nativePrice : 0,
      marketPrice: hasActivePrice ? d(pricing['market_price']) : 0,
      nativerPrice: hasActivePrice ? nativePrice : 0,
      productPriceLimit: d(j['product_price_limit']),
      buffer: d(j['buffer']),
      isActive: product['active'] == 'true' || product['active'] == true,
      productId: product['product_id']?.toString() ?? '',
      displayName: product['display_name']?.toString() ?? '-',
      tamilName: product['tamil_name']?.toString() ?? '',
      aliasName: product['alias_name']?.toString() ?? '',
      categoryId: product['category_id']?.toString() ?? '',
      categoryName: product['category_name']?.toString() ?? '',
      area: product['area']?.toString() ?? '',
      areaId: product['area_id']?.toString() ?? '',
      description: product['description']?.toString() ?? '',
      // TODO: adjust the key if your API names the icon differently
      iconUrl:
          (product['icon_url'] ?? product['icon'] ?? j['icon_url'] ?? '')
              .toString(),
      imageFiles: parseProductImageFiles(product['product_image']),
      spuId: pricing['spu_id']?.toString() ?? '',
      spuFromDate:
          (pricing['spu_from_date'] ?? firstChildPricing['spu_from_date'] ?? '')
              .toString(),
      spuToDate:
          (pricing['spu_to_date'] ?? firstChildPricing['spu_to_date'] ?? '')
              .toString(),
      isInternalListing:
          product['is_internal_listing'] == 1 ||
          product['is_internal_listing'] == true,
      isAppListing:
          product['is_app_listing'] == 1 || product['is_app_listing'] == true,
      createdByName: createdBy['name']?.toString() ?? '',
      updatedByName: updatedBy['name']?.toString() ?? '',
      indexUpdatedAt: j['index_updated_at']?.toString() ?? '',
      packageProducts: products,
      hasActivePrice: hasActivePrice,
      approvalStatus: approvalStatus,
      rejectionReason: (approval['rejection_reason'] ?? '').toString(),
    );
  }
}

class ListingPackageProduct {
  final String productId;
  final String productName;
  final String displayName;
  final String tamilName;
  final String aliasName;
  final String description;
  final String categoryId;
  final String categoryName;
  final String qsProductId;
  final String qsProductName;
  final double qsQty;
  final String qsUnit;
  final double productQty;
  final String unit;
  final String unitId;
  final String deliveryRule;
  final List<String> allowedWeekdays;
  final double totalQty;
  final double fixedPerDeliveryQty;
  final double minDeliveryQty;
  final double maxWeightLimit;
  final double roundingUnit;
  final double marketPrice;
  final double nativerPrice;
  final String spuFromDate;
  final String spuToDate;

  const ListingPackageProduct({
    required this.productId,
    required this.productName,
    required this.displayName,
    this.tamilName = '',
    this.aliasName = '',
    this.description = '',
    this.categoryId = '',
    this.categoryName = '',
    this.qsProductId = '',
    this.qsProductName = '',
    this.qsQty = 0,
    this.qsUnit = '',
    required this.productQty,
    required this.unit,
    this.unitId = '',
    required this.deliveryRule,
    required this.allowedWeekdays,
    required this.totalQty,
    required this.fixedPerDeliveryQty,
    required this.minDeliveryQty,
    required this.maxWeightLimit,
    this.roundingUnit = 0,
    required this.marketPrice,
    required this.nativerPrice,
    this.spuFromDate = '',
    this.spuToDate = '',
  });

  factory ListingPackageProduct.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
    final pricing = (j['pricing'] as Map?)?.cast<String, dynamic>() ?? {};
    return ListingPackageProduct(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      displayName: j['display_name']?.toString() ?? '',
      tamilName: j['tamil_name']?.toString() ?? '',
      aliasName: j['alias_name']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      qsQty: d(j['qs_qty']),
      qsUnit: j['qs_unit']?.toString() ?? '',
      productQty: d(j['product_qty']),
      unit: j['unit']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      deliveryRule: j['delivery_rule']?.toString() ?? '',
      allowedWeekdays:
          (j['allowed_weekdays'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      totalQty: d(j['total_qty']),
      fixedPerDeliveryQty: d(j['fixed_per_delivery_qty']),
      minDeliveryQty: d(j['min_delivery_qty']),
      maxWeightLimit: d(j['max_weight_limit']),
      roundingUnit: d(j['rounding_unit']), // null -> 0 = "not set"
      marketPrice: d(pricing['market_price']),
      nativerPrice: d(pricing['nativer_price']),
      spuFromDate: pricing['spu_from_date']?.toString() ?? '',
      spuToDate: pricing['spu_to_date']?.toString() ?? '',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class PackageListingScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  final bool isSuperAdmin;
  const PackageListingScreen({
    super.key,
    required this.employee,
    required this.isSuperAdmin,
  });

  @override
  State<PackageListingScreen> createState() => _PackageListingScreenState();
}

class _PackageListingScreenState extends State<PackageListingScreen> {
  final ApiService _api = ApiService();
  final _searchCtrl = TextEditingController();
  final _customDurCtrl = TextEditingController();

  String _employeeId = '';
  String _employeeName = '';

  // Data
  List<ListingPackage> _packages = [];

  bool _loading = true;
  String _error = '';

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 20;

  // Filters
  String _search = '';
  String _durationFilter = '';
  String _customDuration = '';
  String _categoryFilter = 'all';
  String _statusFilter = 'all';
  String _approvalFilter = 'all'; // all | pending | approved | rejected

  @override
  void initState() {
    super.initState();
    _employeeId = widget.employee['employee_id']?.toString() ?? '';
    _employeeName = widget.employee['employee_name']?.toString() ?? 'Staff';
    _loadPackages();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _customDurCtrl.dispose();
    super.dispose();
  }

  // ── Load Packages ───────────────────────────────────────────────────────
  Future<void> _loadPackages({int? page}) async {
    if (!mounted) return;
    final p = page ?? _currentPage;
    setState(() {
      _loading = true;
      _error = '';
    });

    try {
      final vcon = <String, dynamic>{
        'search': _search,
        'page': p,
        'per_page': _perPage,
        'active': _statusFilter,
        'approval_status': _approvalFilter,
        'app': 'base_access',
        'is_web_console': true,
      };
      final dur =
          _durationFilter == 'custom' ? _customDuration : _durationFilter;
      if (dur.isNotEmpty) vcon['package_duration'] = dur;
      if (_categoryFilter != 'all') vcon['milk_category'] = _categoryFilter;

      final resp = await _api.callApi(
        requestTag: 'get_package',
        vcon: vcon,
        requireAuth: true,
      );
      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};

      if (content['error'] == false) {
        final raw = (content['packages'] as List?) ?? const [];
        final list =
            raw
                .whereType<Map>()
                .map((e) => ListingPackage.fromJson(e.cast<String, dynamic>()))
                .toList();
        final pag =
            (content['pagination'] as Map?)?.cast<String, dynamic>() ?? {};

        if (!mounted) return;
        setState(() {
          _packages = list;
          _currentPage =
              int.tryParse(pag['current_page']?.toString() ?? '') ?? p;
          _totalPages = int.tryParse(pag['total_pages']?.toString() ?? '') ?? 1;
          _totalRecords =
              int.tryParse(pag['total_records']?.toString() ?? '') ??
              list.length;
          _loading = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          _error = content['message']?.toString() ?? 'Failed to load';
          _packages = [];
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _packages = [];
        _loading = false;
      });
    }
  }

  // ── Filters ─────────────────────────────────────────────────────────────
  void _applyFilters() {
    _currentPage = 1;
    _loadPackages(page: 1);
  }

  void _applyCustomDuration() {
    final v = _customDurCtrl.text.trim();
    final n = int.tryParse(v);
    if (n == null || n <= 0) {
      _snack('Enter a valid number of days', _C.warning);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _customDuration = n.toString());
    _applyFilters();
  }

  void _clearFilters() {
    _searchCtrl.clear();
    _customDurCtrl.clear();
    setState(() {
      _search = '';
      _durationFilter = '';
      _customDuration = '';
      _categoryFilter = 'all';
      _statusFilter = 'all';
      _approvalFilter = 'all';
      _currentPage = 1;
    });
    _loadPackages(page: 1);
  }

  // ── Actions ─────────────────────────────────────────────────────────────
  void _openAddPackage() async {
    if (!widget.isSuperAdmin) {
      _snack('Access denied. Super Admin only.', _C.warning);
      return;
    }
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddPackageScreen(employee: widget.employee),
      ),
    );
    if (result == true) _loadPackages();
  }

  void _openEditPackage(ListingPackage pkg) async {
    if (!widget.isSuperAdmin) {
      _snack('Access Denied. Only Super Admin can edit packages.', _C.warning);
      return;
    }

    // Build a compatible packageData map for EditPackageScreen
    final pkgData = <String, dynamic>{
      'package_id': pkg.packageId,
      'package_name': pkg.packageName,
      'package_duration': pkg.packageDuration,
      'product_price_limit': pkg.productPriceLimit,
      'buffer': pkg.buffer,
      'is_internal_listing': pkg.isInternalListing ? 1 : 0,
      'is_app_listing': pkg.isAppListing ? 1 : 0,
      'product': {
        'product_id': pkg.productId,
        'product_image': pkg.imageFiles,
        'product_name': pkg.packageName,
        'display_name': pkg.displayName,
        'tamil_name': pkg.tamilName,
        'alias_name': pkg.aliasName,
        'category_id': pkg.categoryId,
        'category_name': pkg.categoryName,
        'area_id': pkg.areaId,
        'area': pkg.area,
        'description': pkg.description,
        'pricing': {
          'market_price': pkg.marketPrice,
          'nativer_price': pkg.nativerPrice,
          'spu_id': pkg.spuId,
          'spu_from_date': pkg.spuFromDate,
          'spu_to_date': pkg.spuToDate,
        },
      },
      'package_products':
          pkg.packageProducts
              .map(
                (p) => {
                  'product_id': p.productId,
                  'product_name': p.productName,
                  'display_name': p.displayName,
                  'tamil_name': p.tamilName,
                  'alias_name': p.aliasName,
                  'description': p.description,
                  'category_id': p.categoryId,
                  'category_name': p.categoryName,
                  'product_qty': p.productQty,
                  'unit': p.unit,
                  'unit_id': p.unitId,
                  // package products carry no area of their own → inherit
                  'area_id': pkg.areaId,
                  'area': pkg.area,
                  'qs_product_id': p.qsProductId,
                  'qs_product_name': p.qsProductName,
                  'qs_qty': p.qsQty,
                  'qs_unit': p.qsUnit,
                  'delivery_rule': p.deliveryRule,
                  'allowed_weekdays': p.allowedWeekdays,
                  'total_qty': p.totalQty,
                  'fixed_per_delivery_qty': p.fixedPerDeliveryQty,
                  'min_delivery_qty': p.minDeliveryQty,
                  'max_weight_limit': p.maxWeightLimit,
                  'rounding_unit': p.roundingUnit,
                  'pricing': {
                    'market_price': p.marketPrice,
                    'nativer_price': p.nativerPrice,
                    'spu_from_date': p.spuFromDate,
                    'spu_to_date': p.spuToDate,
                  },
                },
              )
              .toList(),
    };

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder:
            (_) => EditPackageScreen(
              packageData: pkgData,
              employee: widget.employee,
            ),
      ),
    );
    if (result == true) {
      markProductIconsChanged(); // icons may have changed → reload from server
      _loadPackages();
    }
  }

  Future<void> _toggleStatus(ListingPackage pkg) async {
    if (!widget.isSuperAdmin) {
      _snack('Access denied.', _C.warning);
      return;
    }
    final newStatus = !pkg.isActive;
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: _C.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(newStatus ? 'Enable Package?' : 'Disable Package?'),
            content: Text(
              'Are you sure you want to ${newStatus ? 'enable' : 'disable'} '
              '"${pkg.packageName}"?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: _C.primary),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(newStatus ? 'Enable' : 'Disable'),
              ),
            ],
          ),
    );
    if (confirm != true) return;

    try {
      final resp = await _api.callApi(
        requestTag: 'enable_disable_product',
        vcon: {'product_id': pkg.productId, 'active': newStatus ? 1 : 0},
        requireAuth: true,
      );
      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};
      if (content['error'] == false) {
        _snack(
          content['message']?.toString() ??
              'Package ${newStatus ? 'enabled' : 'disabled'}',
          _C.success,
        );
        await Future.delayed(const Duration(milliseconds: 800));
        _loadPackages();
      } else {
        _snack(content['message']?.toString() ?? 'Failed', _C.danger);
      }
    } catch (e) {
      _snack('Error: $e', _C.danger);
    }
  }

  void _showDetails(ListingPackage pkg) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PackageDetailsSheet(pkg: pkg),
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

  // ── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.surface,
      appBar: _buildAppBar(),
      body: Column(
        children: [_buildFilterBar(), Expanded(child: _buildBody())],
      ),
      floatingActionButton:
          widget.isSuperAdmin
              ? FloatingActionButton(
                onPressed: _openAddPackage,
                tooltip: 'Add Package',
                backgroundColor: _C.primary,
                foregroundColor: _C.white,
                elevation: 4,
                child: const Icon(Icons.add_rounded, size: 26),
              )
              : null,
    );
  }

  // ── AppBar (with pagination) ────────────────────────────────────────────
  AppBar _buildAppBar() => AppBar(
    backgroundColor: _C.white,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _C.border,
    surfaceTintColor: Colors.transparent,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _C.ink),
      onPressed: () => Navigator.pop(context),
    ),
    title: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_C.primary, _C.primaryDeep],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(
            Icons.inventory_2_rounded,
            size: 17,
            color: _C.white,
          ),
        ),
        const SizedBox(width: 10),
        const Flexible(
          child: Text(
            'Package Management',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _C.ink,
              letterSpacing: -0.3,
            ),
          ),
        ),
      ],
    ),
    actions: [
      if (_totalPages > 1) ...[
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_left_rounded,
            size: 30,
            color: _currentPage > 1 ? _C.primary : _C.inkLighter,
          ),
          onPressed:
              _currentPage > 1 && !_loading
                  ? () => _loadPackages(page: _currentPage - 1)
                  : null,
        ),
        Text(
          '$_currentPage/$_totalPages',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _C.ink,
          ),
        ),
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_right_rounded,
            size: 30,
            color: _currentPage < _totalPages ? _C.primary : _C.inkLighter,
          ),
          onPressed:
              _currentPage < _totalPages && !_loading
                  ? () => _loadPackages(page: _currentPage + 1)
                  : null,
        ),
        const SizedBox(width: 4),
      ],
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _C.border),
    ),
  );

  Widget _buildFilterBar() {
    return Container(
      color: _C.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        children: [
          // Search row
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _C.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _C.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 19, color: _C.inkLight),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      hintText: 'Search packages...',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    style: const TextStyle(fontSize: 13, color: _C.ink),
                    onChanged: (v) => _search = v.trim(),
                    onSubmitted: (_) => _applyFilters(),
                  ),
                ),
                if (_searchCtrl.text.isNotEmpty)
                  GestureDetector(
                    onTap: _clearFilters,
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _C.inkLight,
                    ),
                  )
                else
                  GestureDetector(
                    onTap: _applyFilters,
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: _C.primary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Filter chips row
          Row(
            children: [
              Expanded(child: _durationDropdown()),
              const SizedBox(width: 8),
              Expanded(child: _categoryDropdown()),
              const SizedBox(width: 8),
              Expanded(child: _statusDropdown()),
              const SizedBox(width: 8),
              Expanded(child: _approvalDropdown()),
            ],
          ),
        ],
      ),
    );
  }

  Widget _durationDropdown() {
    final isCustom = _durationFilter == 'custom';
    final menu = PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      onSelected: (v) {
        setState(() {
          _durationFilter = v;
          if (v != 'custom') {
            _customDuration = '';
            _customDurCtrl.clear();
          }
        });
        if (v != 'custom') _applyFilters();
      },
      color: _C.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _C.border),
      ),
      itemBuilder:
          (_) => [
            _popupItem('', 'Any Duration'),
            _popupItem('7', '7 Days'),
            _popupItem('14', '14 Days'),
            _popupItem('30', '30 Days'),
            _popupItem('custom', 'Custom...'),
          ],
      child: const Icon(
        Icons.expand_more_rounded,
        size: 16,
        color: _C.inkLight,
      ),
    );

    // Custom selected -> the chip itself turns into a small days input
    if (isCustom) {
      return Container(
        height: 36,
        padding: const EdgeInsets.only(left: 8, right: 4),
        decoration: BoxDecoration(
          color: _C.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _C.primary),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customDurCtrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 3,
                decoration: const InputDecoration(
                  hintText: 'Days',
                  counterText: '',
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _C.ink,
                ),
                onSubmitted: (_) => _applyCustomDuration(),
              ),
            ),
            GestureDetector(
              onTap: _applyCustomDuration,
              child: const Icon(
                Icons.check_rounded,
                size: 16,
                color: _C.primary,
              ),
            ),
            menu,
          ],
        ),
      );
    }

    return PopupMenuButton<String>(
      onSelected: (v) {
        setState(() {
          _durationFilter = v;
          if (v != 'custom') {
            _customDuration = '';
            _customDurCtrl.clear();
          }
        });
        if (v != 'custom') _applyFilters();
      },
      color: _C.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _C.border),
      ),
      itemBuilder:
          (_) => [
            _popupItem('', 'Any Duration'),
            _popupItem('7', '7 Days'),
            _popupItem('14', '14 Days'),
            _popupItem('30', '30 Days'),
            _popupItem('custom', 'Custom...'),
          ],
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: _C.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _C.border),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.schedule_rounded, size: 13, color: _C.inkLight),
              const SizedBox(width: 5),
              Text(
                _durationFilter.isEmpty
                    ? 'Any Duration'
                    : '$_durationFilter days',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _C.inkLight,
                ),
              ),
              const Icon(
                Icons.expand_more_rounded,
                size: 15,
                color: _C.inkLight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _categoryDropdown() {
    return PopupMenuButton<String>(
      onSelected: (v) {
        setState(() => _categoryFilter = v);
        _applyFilters();
      },
      color: _C.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _C.border),
      ),
      itemBuilder:
          (_) => [
            _popupItem('all', 'All Categories'),
            _popupItem('milk', 'Milk'),
            _popupItem('non_milk', 'Non Milk'),
          ],
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: _C.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _C.border),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.category_rounded, size: 13, color: _C.inkLight),
              const SizedBox(width: 5),
              Text(
                _categoryFilter == 'all'
                    ? 'All'
                    : _categoryFilter == 'milk'
                    ? 'Milk'
                    : 'Non Milk',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _C.inkLight,
                ),
              ),
              const Icon(
                Icons.expand_more_rounded,
                size: 15,
                color: _C.inkLight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusDropdown() {
    return PopupMenuButton<String>(
      onSelected: (v) {
        setState(() => _statusFilter = v);
        _applyFilters();
      },
      color: _C.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _C.border),
      ),
      itemBuilder:
          (_) => [
            _popupItem('all', 'All Status'),
            _popupItem('true', 'Active'),
            _popupItem('false', 'Inactive'),
          ],
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: _C.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _C.border),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.circle_rounded, size: 10, color: _C.inkLight),
              const SizedBox(width: 5),
              Text(
                _statusFilter == 'all'
                    ? 'All'
                    : _statusFilter == 'true'
                    ? 'Active'
                    : 'Inactive',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _C.inkLight,
                ),
              ),
              const Icon(
                Icons.expand_more_rounded,
                size: 15,
                color: _C.inkLight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _approvalDropdown() {
    String label(String v) {
      switch (v) {
        case 'pending':
          return 'Pending';
        case 'approved':
          return 'Approved';
        case 'rejected':
          return 'Rejected';
        default:
          return 'All';
      }
    }

    return PopupMenuButton<String>(
      onSelected: (v) {
        setState(() => _approvalFilter = v);
        _applyFilters();
      },
      color: _C.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _C.border),
      ),
      itemBuilder:
          (_) => [
            _popupItem('all', 'All Approvals'),
            _popupItem('pending', 'Pending'),
            _popupItem('approved', 'Approved'),
            _popupItem('rejected', 'Rejected'),
          ],
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: _C.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _C.border),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.verified_rounded, size: 13, color: _C.inkLight),
              const SizedBox(width: 5),
              Text(
                label(_approvalFilter),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _C.inkLight,
                ),
              ),
              const Icon(
                Icons.expand_more_rounded,
                size: 15,
                color: _C.inkLight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _popupItem(String v, String label) => PopupMenuItem(
    value: v,
    child: Text(label, style: const TextStyle(fontSize: 13, color: _C.ink)),
  );

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 44, color: _C.danger),
            const SizedBox(height: 12),
            Text(_error, style: const TextStyle(color: _C.inkLight)),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () => _loadPackages(),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: _C.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('Retry', style: TextStyle(color: _C.white)),
              ),
            ),
          ],
        ),
      );
    }
    if (_packages.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_rounded, size: 44, color: _C.inkLight),
            SizedBox(height: 12),
            Text('No packages found', style: TextStyle(color: _C.inkLight)),
          ],
        ),
      );
    }

    final list = _packages;
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder:
                (_, i) => _PackageCard(
                  pkg: list[i],
                  isSuperAdmin: widget.isSuperAdmin,
                  onTap:
                      () =>
                          widget.isSuperAdmin
                              ? _openEditPackage(list[i])
                              : _showDetails(list[i]),
                  onView: () => _showDetails(list[i]),
                  onToggle: () => _toggleStatus(list[i]),
                ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PACKAGE CARD
// ─────────────────────────────────────────────────────────────────────────────

class _PackageCard extends StatelessWidget {
  final ListingPackage pkg;
  final bool isSuperAdmin;
  final VoidCallback onTap;
  final VoidCallback onView;
  final VoidCallback onToggle;

  const _PackageCard({
    required this.pkg,
    required this.isSuperAdmin,
    required this.onTap,
    required this.onView,
    required this.onToggle,
  });

  // ── Palette — derived from the screen's own blue (_C.primary / primaryDeep)
  static const _navy = Color(0xFF14246B);
  static const _subText = Color(0xFF6B7280);
  static const _saveGreen = Color(0xFF1B7F3B);

  /// Soft price-box gradient: the screen's blue tint fading into mint.
  static const _priceGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFE9EEFF), Color(0xFFE6F6EE)],
  );

  /// 3599 -> "₹3,599"   |   130100 -> "₹1,30,100"   (Indian grouping)
  String _inr(double v) {
    final isWhole = v == v.roundToDouble();
    final fixed = isWhole ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    final parts = fixed.split('.');
    final s = parts[0];
    String grouped;
    if (s.length <= 3) {
      grouped = s;
    } else {
      final last3 = s.substring(s.length - 3);
      var rest = s.substring(0, s.length - 3);
      final buf = <String>[];
      while (rest.length > 2) {
        buf.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) buf.insert(0, rest);
      grouped = '${buf.join(',')},$last3';
    }
    return '₹$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  String _qty(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  /// "Regular Milk" (qs_product_name) — falls back to display / product name.
  String _prodName(ListingPackageProduct p) =>
      p.qsProductName.isNotEmpty
          ? p.qsProductName
          : (p.displayName.isNotEmpty ? p.displayName : p.productName);

  String _prodQty(ListingPackageProduct p) =>
      '${p.productQty > 0 ? '${_qty(p.productQty)} ' : ''}${p.unit}'.trim();

  String get _description {
    if (pkg.description.trim().isNotEmpty) return pkg.description.trim();
    final names =
        pkg.packageProducts
            .map(
              (p) => p.displayName.isNotEmpty ? p.displayName : p.productName,
            )
            .where((n) => n.isNotEmpty)
            .toList();
    if (names.isEmpty) return pkg.displayName;
    return 'Package packed with ${names.take(3).join(', ')}'
        '${names.length > 3 ? ' & more' : ''}.';
  }

  /// "valid till 23 Oct 2026" (end date only).
  String get _dateRange {
    final to = pkg.spuToDate;
    if (to.isEmpty) return '';
    return 'valid till ${_fmtDate(to)}';
  }

  @override
  Widget build(BuildContext context) {
    final save = pkg.hasActivePrice ? pkg.marketPrice - pkg.nativerPrice : 0.0;
    final hasSave = pkg.hasActivePrice && save > 0 && pkg.marketPrice > 0;

    final badge = _approvalBadge();
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Container(
            // extra top room so the corner badge never covers the title
            padding: EdgeInsets.fromLTRB(14, badge != null ? 36 : 14, 14, 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: _navy.withOpacity(0.10),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Icon + title / description ──
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _iconWithEye(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pkg.packageName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              color: Colors.black,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.25,
                              color: _subText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // ── Package price box ──
                _priceBox(save, hasSave),
                const SizedBox(height: 10),

                // ── What's included ──
                if (pkg.packageProducts.isNotEmpty) _included(),

                // ── Footer: dates + toggle ──
                _footer(),
              ],
            ),
          ),
          if (badge != null) Positioned(top: 0, right: 0, child: badge),
        ],
      ),
    );
  }

  /// Top-right corner badge: Approved / Pending Approval / Rejected.
  /// Unknown (empty) status shows no badge.
  Widget? _approvalBadge() {
    final st = pkg.approvalStatus;
    if (st != 'pending' && st != 'rejected' && st != 'approved') return null;

    final Color color;
    final IconData icon;
    final String label;
    switch (st) {
      case 'approved':
        color = _C.success;
        icon = Icons.check_circle_rounded;
        label = 'Approved';
        break;
      case 'rejected':
        color = _C.danger;
        icon = Icons.cancel_rounded;
        label = 'Rejected';
        break;
      default:
        color = _C.warning;
        icon = Icons.hourglass_top_rounded;
        label = 'Pending Approval';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        // top-right radius matches the card's 22 corner
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(22),
          bottomLeft: Radius.circular(12),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ── Round package icon with the small "eye" (view details) badge ──
  Widget _iconWithEye() {
    const size = 50.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _PackageIconAvatar(
            productId: pkg.productId,
            imageFiles: pkg.imageFiles,
            size: size,
            accent: _C.primary,
          ),
          Positioned(
            right: -3,
            bottom: -3,
            child: GestureDetector(
              onTap: onView,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: _C.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(
                  Icons.visibility_outlined,
                  size: 12,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── "PACKAGE PRICE  ₹3,599 ₹4,900        [Save ₹1,301]" ──
  Widget _priceBox(double save, bool hasSave) {
    // ── Case A: no active price → "Price not updated" ──
    if (!pkg.hasActivePrice) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7E6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _C.warning.withOpacity(0.35)),
        ),
        child: const Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: _C.warning),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Price not updated',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _C.warning,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // ── Case B: active price → nativer = package price, market = struck MRP ──
    final hasMrp = pkg.marketPrice > pkg.nativerPrice;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        gradient: _priceGradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.primary.withOpacity(0.10)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'PACKAGE PRICE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: _C.primary,
                  ),
                ),
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        _inr(pkg.nativerPrice),
                        style: const TextStyle(
                          fontSize: 24,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: Colors.black,
                        ),
                      ),
                      if (hasMrp) ...[
                        const SizedBox(width: 8),
                        Text(
                          _inr(pkg.marketPrice),
                          style: const TextStyle(
                            fontSize: 13,
                            color: _subText,
                            decoration: TextDecoration.lineThrough,
                            decorationThickness: 1.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (hasSave) ...[const SizedBox(width: 8), _saveBadge(save)],
        ],
      ),
    );
  }

  // ── Green "Save ₹1,301" pill ──
  Widget _saveBadge(double save) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _saveGreen,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.sell_outlined, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            'Save ${_inr(save)}',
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

  // ── WHAT'S INCLUDED  [N items] + product rows ──
  Widget _included() {
    final count = pkg.packageProducts.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                "WHAT'S INCLUDED",
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: _subText,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                color: _C.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count ${count == 1 ? 'item' : 'items'}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: _C.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        for (final p in pkg.packageProducts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2.5),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _prodName(p),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  _prodQty(p),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _subText,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Divider(height: 1, color: _C.border),
      ],
    );
  }

  // ── Footer: calendar + "30 days · valid till 23 Oct 2026"  |  toggle ──
  Widget _footer() {
    final range = _dateRange;
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          const Icon(Icons.calendar_month_outlined, size: 16, color: _navy),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              range.isEmpty
                  ? '${pkg.packageDuration} days'
                  : '${pkg.packageDuration} days  ·  $range',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _navy,
              ),
            ),
          ),
          if (isSuperAdmin)
            Transform.scale(
              scale: 0.78,
              // Admin only (this branch is under `if (isSuperAdmin)`):
              // tapping opens the enable / disable confirmation. The switch
              // is controlled by pkg.isActive, so it flips after the list
              // reloads from the server.
              child: Switch(
                value: pkg.isActive,
                onChanged: (_) => onToggle(),
                activeColor: Colors.white,
                activeTrackColor: _saveGreen,
                inactiveThumbColor: Colors.white,
                inactiveTrackColor: const Color(0xFFC7CDE6),
                trackOutlineColor: MaterialStateProperty.all(
                  Colors.transparent,
                ),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: (pkg.isActive ? _saveGreen : _C.inkLighter).withOpacity(
                  0.12,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                pkg.isActive ? 'Active' : 'Inactive',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: pkg.isActive ? _saveGreen : _C.inkLight,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PACKAGE ICON AVATAR — display only; loaded from `product_image`
// ─────────────────────────────────────────────────────────────────────────────

class _PackageIconAvatar extends StatelessWidget {
  final String productId;

  /// Saved file names from `product_image`. Icon 1 is shown on the card.
  final List<String>? imageFiles;
  final double size;
  final Color accent;

  const _PackageIconAvatar({
    required this.productId,
    required this.imageFiles,
    required this.size,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(
      Icons.inventory_2_rounded,
      size: size * 0.41,
      color: accent.withOpacity(0.7),
    );
    final px = (size * MediaQuery.of(context).devicePixelRatio).round();
    // File list known -> request only a file that exists; none otherwise.
    final file =
        imageFiles == null || productId.isEmpty
            ? null
            : productImageFileFor(imageFiles!, productIconSlotId(productId, 1));
    final url = file == null ? null : productIconFileUrl(file);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: [
          BoxShadow(
            color: accent.withOpacity(0.18),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipOval(
        child:
            url != null
                ? Image.network(
                  url,
                  key: ValueKey(url),
                  fit: BoxFit.cover,
                  width: size,
                  height: size,
                  cacheWidth: px, // decode at display size, not full size
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => Center(child: fallback),
                  loadingBuilder:
                      (context, child, progress) =>
                          progress == null
                              ? child
                              : const Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                )
                : Center(child: fallback),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PACKAGE DETAILS SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _PackageDetailsSheet extends StatelessWidget {
  final ListingPackage pkg;
  const _PackageDetailsSheet({required this.pkg});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder:
          (_, controller) => Container(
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
                          Icons.inventory_2_rounded,
                          color: _C.white,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          pkg.packageName,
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
                    controller: controller,
                    padding: const EdgeInsets.all(16),
                    children: [
                      _section('Package Information', [
                        _row('Package Name', pkg.packageName),
                        _row('Display Name', pkg.displayName),
                        _row(
                          'Tamil Name',
                          pkg.tamilName.isEmpty ? '-' : pkg.tamilName,
                        ),
                        _row(
                          'Alias Name',
                          pkg.aliasName.isEmpty ? '-' : pkg.aliasName,
                        ),
                        _row('Area', pkg.area.isEmpty ? 'N/A' : pkg.area),
                        _row('Duration', '${pkg.packageDuration} days'),
                        _row('Valid Till', _fmtDate(pkg.spuToDate)),
                        _row(
                          'Description',
                          pkg.description.isEmpty ? '-' : pkg.description,
                        ),
                      ]),
                      const SizedBox(height: 14),
                      _section('Pricing', [
                        _row('SPU ID', pkg.spuId.isEmpty ? 'N/A' : pkg.spuId),
                        _row(
                          'Market Price',
                          pkg.hasActivePrice
                              ? '₹${pkg.marketPrice.toStringAsFixed(2)}'
                              : 'Not updated',
                        ),
                        _row(
                          'Package Price',
                          pkg.hasActivePrice
                              ? '₹${pkg.nativerPrice.toStringAsFixed(2)}'
                              : 'Not updated',
                          highlight: pkg.hasActivePrice,
                        ),
                        _row(
                          'Product Price Limit',
                          '₹${pkg.productPriceLimit.toStringAsFixed(2)}',
                        ),
                        _row('Buffer', '₹${pkg.buffer.toStringAsFixed(2)}'),
                      ]),
                      const SizedBox(height: 14),
                      _section(
                        'Package Products (${pkg.packageProducts.length})',
                        pkg.packageProducts.isEmpty
                            ? [
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Text(
                                  'No product details available',
                                  style: TextStyle(color: _C.inkLight),
                                ),
                              ),
                            ]
                            : pkg.packageProducts
                                .map((p) => _productRow(p))
                                .toList(),
                      ),
                      if (pkg.createdByName.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          'Created by ${pkg.createdByName}'
                          '${pkg.updatedByName.isNotEmpty ? ' • Updated by ${pkg.updatedByName}' : ''}'
                          '${pkg.indexUpdatedAt.isNotEmpty ? ' • ${_fmtDate(pkg.indexUpdatedAt)}' : ''}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: _C.inkLight,
                          ),
                        ),
                      ],
                      const SizedBox(height: 60),
                    ],
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: _C.primary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _C.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _C.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _row(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _C.inkLight,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                color: highlight ? _C.success : _C.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _productRow(ListingPackageProduct p) {
    final daysStr =
        p.deliveryRule == 'DAILY'
            ? 'All 7 days'
            : p.allowedWeekdays.map((d) => d.substring(0, 3)).join(', ');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _C.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  p.displayName.isNotEmpty ? p.displayName : p.productName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _C.ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color:
                      p.deliveryRule == 'DAILY'
                          ? _C.success.withOpacity(0.12)
                          : _C.warning.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  p.deliveryRule,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: p.deliveryRule == 'DAILY' ? _C.success : _C.warning,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Qty: ${_fmtQty(p.productQty)} ${p.unit}  •  Total: ${_fmtQty(p.totalQty)} ${p.unit}  •  Fixed/del: ${_fmtQty(p.fixedPerDeliveryQty)}',
            style: const TextStyle(fontSize: 11, color: _C.inkLight),
          ),
          const SizedBox(height: 2),
          Text(
            'Days: $daysStr  •  Max: ${_fmtQty(p.maxWeightLimit)}',
            style: const TextStyle(fontSize: 11, color: _C.inkLight),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                'MRP: ₹${p.marketPrice.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 11, color: _C.inkLight),
              ),
              const SizedBox(width: 10),
              Text(
                'Package: ₹${p.nativerPrice.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _C.success,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────────────────

String _p2(int n) => n.toString().padLeft(2, '0');

String _fmtQty(double q) {
  if (q == q.roundToDouble()) return q.toInt().toString();
  return q
      .toStringAsFixed(2)
      .replaceAll(RegExp(r'0+$'), '')
      .replaceAll(RegExp(r'\.$'), '');
}

const _kMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _fmtDate(String ymd) {
  if (ymd.isEmpty) return 'N/A';
  try {
    final parts = ymd.split('-');
    if (parts.length < 3) return ymd;
    final y = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final d = int.parse(parts[2]);
    return '${_p2(d)} ${_kMonths[m - 1]} $y';
  } catch (_) {
    return ymd;
  }
}
