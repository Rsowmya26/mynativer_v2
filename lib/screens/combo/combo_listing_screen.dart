// lib/screens/combo/combo_listing_screen.dart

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
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import 'add_combo_screen.dart';
import 'edit_combo_screen.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────
const Color _cBg = Color(0xFFF5F7FA);
const Color _cWhite = Color(0xFFFFFFFF);
const Color _cCard = Color(0xFFFFFFFF);
const Color _cBorder = Color(0xFFE8ECF2);
const Color _cInk = Color(0xFF0F1724);
const Color _cSub = Color(0xFF7A849A);
const Color _cPrimary = Color(0xFF4F46E5);
const Color _cPrimaryLight = Color(0xFF818CF8);
const Color _cPrimaryDark = Color(0xFF4338CA);
const Color _cSuccess = Color(0xFF10B981);
const Color _cDanger = Color(0xFFEF4444);
const Color _cWarning = Color(0xFFF59E0B);
const Color _cInfo = Color(0xFF3B82F6);
const Color _cGray = Color(0xFF6B7280);
const Color _cGrayLight = Color(0xFFE5E7EB);
const double _cRadius = 12.0;
const int _cPerPage = 20;

// ─── Data Models ──────────────────────────────────────────────────────────────

class ComboPrice {
  final String spuId;
  final double marketPrice;
  final double pmnPrice;
  final double nativerPrice;
  final String fromDate;
  final String toDate;
  final String staffId;
  final String staffName;
  final String source;
  final int priority;
  final String priceCreatedAt;
  final String priceUpdatedAt;

  ComboPrice({
    required this.spuId,
    required this.marketPrice,
    required this.pmnPrice,
    required this.nativerPrice,
    required this.fromDate,
    required this.toDate,
    this.staffId = '',
    this.staffName = '',
    this.source = '',
    this.priority = 0,
    this.priceCreatedAt = '',
    this.priceUpdatedAt = '',
  });

  factory ComboPrice.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    int i(dynamic v) => int.tryParse(v?.toString() ?? '0') ?? 0;
    return ComboPrice(
      spuId: j['spu_id']?.toString() ?? '',
      marketPrice: d(j['market_price']),
      pmnPrice: d(j['pmn_price']),
      nativerPrice: d(j['nativer_price']),
      fromDate: j['spu_from_date']?.toString() ?? '',
      toDate: j['spu_to_date']?.toString() ?? '',
      staffId: j['staff_id']?.toString() ?? '',
      staffName: j['staff_name']?.toString() ?? '',
      source: j['source']?.toString() ?? '',
      priority: i(j['priority']),
      priceCreatedAt: j['price_created_at']?.toString() ?? '',
      priceUpdatedAt: j['price_updated_at']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'spu_id': spuId,
    'market_price': marketPrice,
    'pmn_price': pmnPrice,
    'nativer_price': nativerPrice,
    'spu_from_date': fromDate,
    'spu_to_date': toDate,
    'staff_id': staffId,
    'staff_name': staffName,
    'source': source,
    'priority': priority,
    'price_created_at': priceCreatedAt,
    'price_updated_at': priceUpdatedAt,
  };
}

class ComboIndex {
  final String comboId;
  final List<double> maxWeightLimit;
  final double productPriceLimit;
  final double bufferPrice;
  final double comboPrice;
  final List<ComboProductDetail> productDetails;

  ComboIndex({
    required this.comboId,
    this.maxWeightLimit = const [],
    this.productPriceLimit = 0.0,
    this.bufferPrice = 0.0,
    this.comboPrice = 0.0,
    this.productDetails = const [],
  });

  factory ComboIndex.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;

    List<double> weights = [];
    if (j['max_weight_limit'] is List) {
      weights =
          (j['max_weight_limit'] as List)
              .map((e) => double.tryParse(e?.toString() ?? '0') ?? 0.0)
              .toList();
    }

    List<ComboProductDetail> details = [];
    if (j['product_details'] is List) {
      details =
          (j['product_details'] as List)
              .map(
                (e) => ComboProductDetail.fromJson(e as Map<String, dynamic>),
              )
              .toList();
    }

    return ComboIndex(
      comboId: j['combo_id']?.toString() ?? '',
      maxWeightLimit: weights,
      productPriceLimit: d(j['product_price_limit']),
      bufferPrice: d(j['buffer_price']),
      comboPrice: d(j['combo_price']),
      productDetails: details,
    );
  }
}

class ComboProductDetail {
  final String productId;
  final String productName;
  final double productQty;
  final String unit;
  final double qsQty;
  final String qsUnit;
  // Extra editable fields. Not always present on the combo listing/index
  // response (which only guarantees the fields above), so these come
  // through as optional/defaulted and are refined once the product is
  // opened for editing. Mirrors SelectedProduct (add_combo_screen.dart) so
  // this record can prefill the same product modal used on Add Combo.
  final String displayName;
  final String tamilName;
  final String aliasName;
  final String description;
  final bool active;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String qsProductId;
  final String qsProductName;
  final String qsUnitId;
  final String areaId;
  final String area;
  final double marketPrice;
  final double pmnPrice;
  final double nativerPrice;
  final String spuFromDate;
  final String spuToDate;

  ComboProductDetail({
    required this.productId,
    required this.productName,
    required this.productQty,
    required this.unit,
    required this.qsQty,
    required this.qsUnit,
    this.displayName = '',
    this.tamilName = '',
    this.aliasName = '',
    this.description = '',
    this.active = true,
    this.categoryId = '',
    this.categoryName = '',
    this.unitId = '',
    this.qsProductId = '',
    this.qsProductName = '',
    this.qsUnitId = '',
    this.areaId = '',
    this.area = '',
    this.marketPrice = 0,
    this.pmnPrice = 0,
    this.nativerPrice = 0,
    this.spuFromDate = '',
    this.spuToDate = '',
  });

  factory ComboProductDetail.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    return ComboProductDetail(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name']?.toString() ?? '',
      productQty: d(j['product_qty']),
      unit: j['unit']?.toString() ?? '',
      qsQty: d(j['qs_qty']),
      qsUnit: j['qs_unit']?.toString() ?? '',
      displayName:
          j['display_name']?.toString() ?? j['product_name']?.toString() ?? '',
      tamilName: j['tamil_name']?.toString() ?? '',
      aliasName: j['alias_name']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      active: j.containsKey('active') ? b(j['active']) : true,
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      qsProductId: j['qs_product_id']?.toString() ?? '',
      qsProductName: j['qs_product_name']?.toString() ?? '',
      qsUnitId: j['qs_unit_id']?.toString() ?? '',
      areaId: j['area_id']?.toString() ?? '',
      area: j['area']?.toString() ?? '',
      marketPrice: d(j['market_price']),
      pmnPrice: d(j['pmn_price']),
      nativerPrice: d(j['nativer_price']),
      spuFromDate: j['spu_from_date']?.toString() ?? '',
      spuToDate: j['spu_to_date']?.toString() ?? '',
    );
  }

  ComboProductDetail copyWith({
    String? productName,
    double? productQty,
    String? unit,
    String? displayName,
    String? tamilName,
    String? aliasName,
    String? description,
    bool? active,
    String? categoryId,
    String? categoryName,
    String? unitId,
    String? qsProductId,
    String? qsProductName,
    double? qsQty,
    String? qsUnit,
    String? qsUnitId,
    String? areaId,
    String? area,
    double? marketPrice,
    double? pmnPrice,
    double? nativerPrice,
    String? spuFromDate,
    String? spuToDate,
  }) {
    return ComboProductDetail(
      productId: productId,
      productName: productName ?? this.productName,
      productQty: productQty ?? this.productQty,
      unit: unit ?? this.unit,
      qsQty: qsQty ?? this.qsQty,
      qsUnit: qsUnit ?? this.qsUnit,
      displayName: displayName ?? this.displayName,
      tamilName: tamilName ?? this.tamilName,
      aliasName: aliasName ?? this.aliasName,
      description: description ?? this.description,
      active: active ?? this.active,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      unitId: unitId ?? this.unitId,
      qsProductId: qsProductId ?? this.qsProductId,
      qsProductName: qsProductName ?? this.qsProductName,
      qsUnitId: qsUnitId ?? this.qsUnitId,
      areaId: areaId ?? this.areaId,
      area: area ?? this.area,
      marketPrice: marketPrice ?? this.marketPrice,
      pmnPrice: pmnPrice ?? this.pmnPrice,
      nativerPrice: nativerPrice ?? this.nativerPrice,
      spuFromDate: spuFromDate ?? this.spuFromDate,
      spuToDate: spuToDate ?? this.spuToDate,
    );
  }
}

class Combo {
  final String comboProductId;
  final String comboName;
  final String comboDisplayName;
  final String? comboTamilName;
  final String? comboAliasName;
  final String categoryId;
  final String categoryName;
  final String description;
  final int preorder;
  final bool active;
  final bool hasCurrentPrice;
  final ComboPrice? currentPrice;
  final ComboIndex? comboIndex;
  final String areaId;
  final String area;
  final List<ComboProductDetail> products;
  final String createdAt;
  final String updatedAt;

  Combo({
    required this.comboProductId,
    required this.comboName,
    required this.comboDisplayName,
    this.comboTamilName,
    this.comboAliasName,
    required this.categoryId,
    required this.categoryName,
    this.description = '',
    this.preorder = 0,
    required this.active,
    required this.hasCurrentPrice,
    this.currentPrice,
    this.comboIndex,
    this.areaId = '',
    this.area = '',
    this.products = const [],
    this.createdAt = '',
    this.updatedAt = '',
  });

  factory Combo.fromJson(Map<String, dynamic> j) {
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    int i(dynamic v) => int.tryParse(v?.toString() ?? '0') ?? 0;

    ComboPrice? price;
    if (j['current_price'] is Map) {
      price = ComboPrice.fromJson(j['current_price'] as Map<String, dynamic>);
    }

    ComboIndex? index;
    if (j['combo_index'] is Map) {
      index = ComboIndex.fromJson(j['combo_index'] as Map<String, dynamic>);
    }

    List<ComboProductDetail> products = [];
    if (j['products'] is List) {
      products =
          (j['products'] as List)
              .map(
                (e) => ComboProductDetail.fromJson(e as Map<String, dynamic>),
              )
              .toList();
    }

    return Combo(
      comboProductId:
          j['combo_product_id']?.toString() ?? j['combo_id']?.toString() ?? '',
      comboName:
          j['combo_name']?.toString() ?? j['product_name']?.toString() ?? '',
      comboDisplayName:
          j['combo_display_name']?.toString() ??
          j['display_name']?.toString() ??
          '',
      comboTamilName: j['combo_tamil_name']?.toString(),
      comboAliasName: j['combo_alias_name']?.toString(),
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      preorder: i(j['preorder']),
      active: b(j['active']),
      hasCurrentPrice: b(j['has_current_price']),
      currentPrice: price,
      comboIndex: index,
      areaId: j['area_id']?.toString() ?? '',
      area: j['area']?.toString() ?? '',
      products: products,
      createdAt: j['created_at']?.toString().trim() ?? '',
      updatedAt: j['updated_at']?.toString().trim() ?? '',
    );
  }

  String get shortId =>
      comboProductId.length > 4 ? comboProductId.substring(4) : comboProductId;
}

// ─── Category Model ──────────────────────────────────────────────────────────

class ComboCategory {
  final String id;
  final String name;

  ComboCategory({required this.id, required this.name});

  factory ComboCategory.fromJson(Map<String, dynamic> j) => ComboCategory(
    id: j['category_id']?.toString() ?? '',
    name: j['category_name']?.toString() ?? '',
  );
}

// ─── Main Screen ─────────────────────────────────────────────────────────────

class ComboListingScreen extends StatefulWidget {
  // Same isAdmin flag pattern as SubProductsScreen — passed down from
  // whichever screen determines the logged-in user's role. Non-admins can
  // still see whether a combo is active/inactive, but can't flip it.
  final bool isAdmin;

  const ComboListingScreen({super.key, this.isAdmin = false});

  @override
  State<ComboListingScreen> createState() => _ComboListingScreenState();
}

class _ComboListingScreenState extends State<ComboListingScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Admin';

  @override
  String getAnalyticsPageName() => 'ComboListing';
  final _api = ApiService();
  final _searchCtrl = TextEditingController();

  // ── List state ──────────────────────────────────────────────────────────────
  List<Combo> _combos = [];
  bool _loading = false;
  bool _refreshing = false;
  String? _loadError;

  // ── Pagination ──────────────────────────────────────────────────────────────
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalItems = 0;

  // ── Filters ─────────────────────────────────────────────────────────────────
  String _statusFilter = ''; // 'active' | 'inactive' | ''

  // ── Employee ────────────────────────────────────────────────────────────────
  String _employeeId = '';

  // ── Form state ──────────────────────────────────────────────────────────────
  bool _openingForm = false;

  @override
  void initState() {
    super.initState();
    _loadEmployeeProfile();
    _loadCombos();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API Methods
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadEmployeeProfile() async {
    try {
      final p = await _api.getEmployeeProfile();
      if (mounted)
        setState(() => _employeeId = p['employee_id']?.toString() ?? '');
    } catch (_) {}
  }

  Future<void> _loadCombos({bool silent = false}) async {
    setState(() {
      if (silent)
        _refreshing = true;
      else
        _loading = true;
      _loadError = null;
    });

    try {
      final data = await _api.callApi(
        requestTag: 'get_combo_list',
        vcon: {
          'page': _currentPage,
          'per_page': _cPerPage,
          'search_term':
              _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim(),
          'status': _statusFilter.isEmpty ? 'all' : _statusFilter,
        }..removeWhere((_, v) => v == null),
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final c = data['content'] as Map<String, dynamic>;
        final list =
            (c['combo_products'] as List? ?? [])
                .map((e) => Combo.fromJson(e as Map<String, dynamic>))
                .toList();

        if (c['pagination'] is Map) {
          final p = c['pagination'] as Map<String, dynamic>;
          _currentPage =
              int.tryParse(p['current_page']?.toString() ?? '1') ?? 1;
          _totalPages = int.tryParse(p['total_pages']?.toString() ?? '1') ?? 1;
          _totalItems =
              int.tryParse(p['total_records']?.toString() ?? '0') ?? 0;
        } else {
          _totalItems = list.length;
          _totalPages = (_totalItems / _cPerPage).ceil().clamp(1, 9999);
        }

        if (mounted) setState(() => _combos = list);
      } else {
        throw Exception(data['content']?['message'] ?? 'Failed to load combos');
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

  Future<void> _toggleComboStatus(Combo combo, bool newActive) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(newActive ? 'Enable Combo?' : 'Disable Combo?'),
            content: Text(
              '${newActive ? 'Enable' : 'Disable'} "${combo.comboName}"?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: newActive ? _cSuccess : _cDanger,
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
        vcon: {'product_id': combo.comboProductId, 'active': newActive ? 1 : 0},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        _loadCombos(silent: true);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                data['content']?['message'] ?? 'Failed to update status',
              ),
              backgroundColor: _cDanger,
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
            backgroundColor: _cDanger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Navigation
  // ─────────────────────────────────────────────────────────────────────────

  void _navigateToAddCombo() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddComboScreen(isAdmin: widget.isAdmin),
      ),
    ).then((_) => _loadCombos(silent: true));
  }

  void _navigateToEditCombo(Combo combo) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditComboScreen(combo: combo, isAdmin: widget.isAdmin),
      ),
    ).then((_) => _loadCombos(silent: true));
  }

  void _showComboDetails(Combo combo) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ComboDetailsModal(combo: combo),
    );
  }

  void _showPriceDetails(Combo combo) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _ComboPriceDetailsModal(
            combo: combo,
            onUpdate: () => _loadCombos(silent: true),
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _cBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [_buildSearchBar(), Expanded(child: _buildBody())],
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: _cWhite,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: _cBorder,
      surfaceTintColor: Colors.transparent,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _cInk),
        onPressed: () => Navigator.pop(context),
      ),
      title: const Text(
        'Combo Management',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: _cInk,
          letterSpacing: -0.3,
        ),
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
              color: _currentPage > 1 ? _cPrimary : _cSub,
            ),
            onPressed:
                _currentPage > 1 && !_loading
                    ? () {
                      setState(() => _currentPage--);
                      _loadCombos();
                    }
                    : null,
          ),
          Text(
            '$_currentPage/$_totalPages',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _cInk,
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28),
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 28,
              color: _currentPage < _totalPages ? _cPrimary : _cSub,
            ),
            onPressed:
                _currentPage < _totalPages && !_loading
                    ? () {
                      setState(() => _currentPage++);
                      _loadCombos();
                    }
                    : null,
          ),
        ],
        IconButton(
          icon: const Icon(Icons.add_rounded, color: _cPrimary),
          tooltip: 'Add Combo',
          onPressed: _navigateToAddCombo,
        ),
        const SizedBox(width: 4),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _cBorder),
      ),
    );
  }

  Widget _buildSearchBar() {
    final hasActiveFilters = _statusFilter.isNotEmpty;

    return Container(
      color: _cWhite,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SizedBox(
        height: 42,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                style: const TextStyle(fontSize: 14, color: _cInk),
                decoration: InputDecoration(
                  hintText: 'Search combos…',
                  hintStyle: const TextStyle(fontSize: 13, color: _cSub),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: _cSub,
                  ),
                  suffixIcon:
                      _searchCtrl.text.isNotEmpty
                          ? IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: _cSub,
                            ),
                            onPressed: () {
                              _searchCtrl.clear();
                              _currentPage = 1;
                              _loadCombos();
                              setState(() {});
                            },
                          )
                          : null,
                  filled: true,
                  fillColor: _cBg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_cRadius),
                    borderSide: const BorderSide(color: _cBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_cRadius),
                    borderSide: const BorderSide(color: _cBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(_cRadius),
                    borderSide: const BorderSide(color: _cPrimary, width: 1.5),
                  ),
                ),
                onSubmitted: (_) {
                  _currentPage = 1;
                  _loadCombos();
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
                  color: hasActiveFilters ? _cPrimary.withOpacity(0.08) : _cBg,
                  borderRadius: BorderRadius.circular(_cRadius),
                  border: Border.all(
                    color:
                        hasActiveFilters
                            ? _cPrimary.withOpacity(0.4)
                            : _cBorder,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 19,
                      color: hasActiveFilters ? _cPrimary : _cSub,
                    ),
                    if (hasActiveFilters)
                      Positioned(
                        top: 7,
                        right: 8,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: _cDanger,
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

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (_) => _ComboFilterSheet(
            statusFilter: _statusFilter,
            onApply: (status) {
              setState(() {
                _statusFilter = status;
                _currentPage = 1;
              });
              _loadCombos();
            },
          ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _cPrimary));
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
                  color: _cDanger.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  color: _cDanger,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _cSub, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loadCombos,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _cPrimary,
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

    if (_combos.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _cBorder,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.inbox_rounded, color: _cSub, size: 32),
            ),
            const SizedBox(height: 12),
            const Text(
              'No combos found',
              style: TextStyle(
                color: _cSub,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tap + to create your first combo',
              style: TextStyle(color: _cSub, fontSize: 12),
            ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 100),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.66,
          ),
          itemCount: _combos.length,
          itemBuilder:
              (_, i) => _ComboCard(
                combo: _combos[i],
                isAdmin: widget.isAdmin,
                onTap: () => _navigateToEditCombo(_combos[i]),
                onView: () => _showComboDetails(_combos[i]),
                onEdit: () => _navigateToEditCombo(_combos[i]),
                onToggle: (v) => _toggleComboStatus(_combos[i], v),
                onPriceClick: () => _showPriceDetails(_combos[i]),
              ),
        ),
        if (_refreshing)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: _cPrimary.withOpacity(0.1),
              valueColor: const AlwaysStoppedAnimation<Color>(_cPrimary),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO CARD
// ─────────────────────────────────────────────────────────────────────────────

class _ComboCard extends StatelessWidget {
  final Combo combo;
  final bool isAdmin;
  final VoidCallback onTap;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final void Function(bool) onToggle;
  final VoidCallback? onPriceClick;

  const _ComboCard({
    required this.combo,
    required this.isAdmin,
    required this.onTap,
    required this.onView,
    required this.onEdit,
    required this.onToggle,
    this.onPriceClick,
  });

  static String _formatPrice(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  int get _itemCount => combo.comboIndex?.productDetails.length ?? 0;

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

  Widget _priceRow() {
    final hasPrice = combo.hasCurrentPrice && combo.currentPrice != null;

    if (!hasPrice) {
      return const Text(
        'Price not updated',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: _cGrayLight,
        ),
      );
    }

    final nativer = combo.currentPrice!.nativerPrice;
    final market = combo.currentPrice!.marketPrice;

    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          '₹${_formatPrice(nativer)}',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _cInk,
          ),
        ),
        if (market > nativer) ...[
          const SizedBox(width: 6),
          Text(
            '₹${_formatPrice(market)}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _cSub,
              decoration: TextDecoration.lineThrough,
              decorationColor: _cSub,
            ),
          ),
        ],
      ],
    );
  }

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
          border: Border.all(color: _cBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Image tile ─────────────────────────────────────────────
            Expanded(
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    height: double.infinity,
                    color: _cBg,
                    alignment: Alignment.center,
                    child: ComboIcon(
                      comboId: combo.comboProductId,
                      width: 132,
                      height: 132,
                      fit: BoxFit.cover,
                    ),
                  ),
                  if (_itemCount > 0)
                    Positioned(
                      bottom: 6,
                      right: 6,
                      child: _overlapBadge(
                        '$_itemCount items',
                        color: _cPrimary,
                        bold: true,
                      ),
                    ),
                ],
              ),
            ),
            // ── Info block ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _priceRow(),
                  const SizedBox(height: 4),
                  Text(
                    combo.comboName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _cInk,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    combo.description.isNotEmpty
                        ? combo.description
                        : 'No description added',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      color: _cSub,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: _cBorder),
            // ── Action bar ────────────────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              color: _cBg.withOpacity(0.5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Material(
                    color: _cPrimary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: onView,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.remove_red_eye_outlined,
                              size: 13,
                              color: _cPrimary,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Info',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _cPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 34,
                    height: 24,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      // Non-admins still see the normal green/red colors —
                      // just can't tap it. IgnorePointer (not onChanged:
                      // null) so Switch never falls back to its faded
                      // "disabled" color scheme.
                      child: IgnorePointer(
                        ignoring: !isAdmin,
                        child: Switch(
                          value: combo.active,
                          onChanged: onToggle,
                          activeColor: _cSuccess,
                          activeTrackColor: _cSuccess.withOpacity(0.35),
                          inactiveThumbColor: _cDanger,
                          inactiveTrackColor: _cDanger.withOpacity(0.3),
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
              border: Border(right: BorderSide(color: _cBorder, width: 1)),
            ),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: _cSub,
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

// ─── Combo Toggle Switch ───────────────────────────────────────────────────

class _ComboToggle extends StatelessWidget {
  final bool value;
  final void Function(bool) onChanged;

  const _ComboToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value ? 'On' : 'Off',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: value ? _cSuccess : _cGray,
            ),
          ),
          const SizedBox(width: 4),
          Transform.scale(
            scale: 0.7,
            child: Switch(
              value: value,
              onChanged: onChanged,
              activeColor: _cSuccess,
              inactiveThumbColor: _cGray,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO ICON COMPONENT
// ─────────────────────────────────────────────────────────────────────────────

class ComboIcon extends StatefulWidget {
  final String comboId;
  final double width;
  final double height;
  final BoxFit fit;

  const ComboIcon({
    super.key,
    required this.comboId,
    this.width = 44,
    this.height = 44,
    this.fit = BoxFit.cover,
  });

  @override
  State<ComboIcon> createState() => _ComboIconState();
}

class _ComboIconState extends State<ComboIcon> {
  int _stage = 0;

  String get _currentUrl {
    if (_stage == 0) {
      return ApiService.productIconProxyUrl(widget.comboId, extension: 'png');
    }
    return ApiService.productIconProxyUrl(widget.comboId, extension: 'jpg');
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
                color: _cPrimary,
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
      Icons.inventory_2_outlined,
      size: widget.width * 0.45,
      color: const Color(0xFF9CA3AF),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO ICON PREVIEW DIALOG
// ─────────────────────────────────────────────────────────────────────────────

class _ComboIconPreviewDialog extends StatefulWidget {
  final String comboId;
  final String comboName;

  const _ComboIconPreviewDialog({
    required this.comboId,
    required this.comboName,
  });

  @override
  State<_ComboIconPreviewDialog> createState() =>
      _ComboIconPreviewDialogState();
}

class _ComboIconPreviewDialogState extends State<_ComboIconPreviewDialog> {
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
          widget.comboId,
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
      final file = File('${dir.path}/${widget.comboId}.$ext');
      await file.writeAsBytes(bytes);
      await Gal.putImage(file.path, album: 'Combo Icons');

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

      await ApiService().uploadProductIcon(widget.comboId, bytes, fileName);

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
                    widget.comboName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _cInk,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 20, color: _cSub),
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
              border: Border.all(color: _cBorder),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: InteractiveViewer(
                child: ComboIcon(
                  key: ValueKey(_iconRefreshKey),
                  comboId: widget.comboId,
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
                  color: _cDanger.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _cDanger.withOpacity(0.35)),
                ),
                child: Text(
                  _feedbackError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _cDanger, fontSize: 11.5),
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
                  color: _cSuccess.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _cSuccess.withOpacity(0.35)),
                ),
                child: Text(
                  _feedbackSuccess!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _cSuccess, fontSize: 11.5),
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
                        backgroundColor: _cPrimary,
                        disabledBackgroundColor: _cPrimary.withOpacity(0.4),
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
                        backgroundColor: _cPrimary,
                        disabledBackgroundColor: _cPrimary.withOpacity(0.4),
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
// COMBO DETAILS MODAL
// ─────────────────────────────────────────────────────────────────────────────

class _ComboDetailsModal extends StatefulWidget {
  final Combo combo;

  const _ComboDetailsModal({required this.combo});

  @override
  State<_ComboDetailsModal> createState() => _ComboDetailsModalState();
}

class _ComboDetailsModalState extends State<_ComboDetailsModal>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _fmtNum(double v) =>
      v.toStringAsFixed(v == v.truncateToDouble() ? 0 : 2);

  String _money(double? v) =>
      (v == null || v == 0) ? '—' : '₹${v.toStringAsFixed(2)}';

  String _fmtDate(String s) {
    if (s.trim().isEmpty) return '—';
    try {
      final d = DateTime.parse(s.trim());
      return DateFormat('d MMM yyyy, h:mm a').format(d);
    } catch (_) {
      return s.trim();
    }
  }

  @override
  Widget build(BuildContext context) {
    final combo = widget.combo;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _cCard,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _cGrayLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 14),

              // ── Header ────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: ComboIcon(
                        comboId: combo.comboProductId,
                        width: 52,
                        height: 52,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            combo.comboName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: _cInk,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            combo.comboDisplayName.isNotEmpty
                                ? combo.comboDisplayName
                                : 'No display name',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: _cSub),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: _cSub,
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
              const SizedBox(height: 12),

              // ── Tabs ──────────────────────────────────────────────────
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: _cBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: TabBar(
                  controller: _tabController,
                  labelColor: Colors.white,
                  unselectedLabelColor: _cSub,
                  labelStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: _cPrimary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  dividerColor: Colors.transparent,
                  padding: const EdgeInsets.all(3),
                  tabs: const [
                    Tab(text: 'Info'),
                    Tab(text: 'Combo Products'),
                    Tab(text: 'Price Details'),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // ── Tab content ───────────────────────────────────────────
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _infoTab(combo),
                    _productsTab(combo),
                    _priceTab(combo),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // INFO TAB
  // ─────────────────────────────────────────────────────────────────────
  Widget _infoTab(Combo combo) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
      children: [
        _SectionTitle('General'),
        const SizedBox(height: 8),
        _DetailRow('Combo Name', combo.comboName),
        _DetailRow('Display Name', combo.comboDisplayName),
        _DetailRow('Tamil Name', combo.comboTamilName ?? ''),
        _DetailRow('Alias Name', combo.comboAliasName ?? ''),
        _DetailRow('Category', combo.categoryName),
        _DetailRow('Area', combo.area),
        _DetailRow('Active Status', combo.active ? 'Active' : 'Inactive'),
        _DetailRow(
          'Preorder Availability',
          combo.preorder == 1 ? 'Available' : 'Not Available',
        ),
        const SizedBox(height: 16),

        if (combo.description.isNotEmpty) ...[
          _SectionTitle('Description'),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _cBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _cBorder),
            ),
            child: Text(
              combo.description,
              style: const TextStyle(fontSize: 12, color: _cInk, height: 1.5),
            ),
          ),
          const SizedBox(height: 16),
        ],

        _SectionTitle('Timestamps'),
        const SizedBox(height: 8),
        _DetailRow(
          'Created At',
          combo.createdAt.isNotEmpty ? combo.createdAt : '—',
        ),
        _DetailRow(
          'Updated At',
          combo.updatedAt.isNotEmpty ? combo.updatedAt : '—',
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // COMBO PRODUCTS TAB
  // ─────────────────────────────────────────────────────────────────────
  Widget _productsTab(Combo combo) {
    final index = combo.comboIndex;
    final details = index?.productDetails ?? [];

    if (details.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No products found in this combo',
            style: TextStyle(color: _cSub, fontSize: 12.5),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
      itemCount: details.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final p = details[i];
        final maxWt =
            (index != null && i < index.maxWeightLimit.length)
                ? '${_fmtNum(index.maxWeightLimit[i])} Kg'
                : '—';
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _cBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _cBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.productName,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _cInk,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _DetailStat(
                      label: 'Qty',
                      value: _fmtNum(p.productQty),
                    ),
                  ),
                  Expanded(child: _DetailStat(label: 'Unit', value: p.unit)),
                  Expanded(
                    child: _DetailStat(
                      label: 'Max Weight',
                      value: maxWt,
                      valueColor: _cInfo,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // PRICE DETAILS TAB
  // ─────────────────────────────────────────────────────────────────────
  Widget _priceTab(Combo combo) {
    final price = combo.currentPrice;
    final index = combo.comboIndex;
    final hasPrice = combo.hasCurrentPrice && price != null;

    final pricingLimitsCard = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _cBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _DetailStat(
              label: 'Product Price Limit',
              value: _money(index?.productPriceLimit),
              valueColor: _cInfo,
            ),
          ),
          Expanded(
            child: _DetailStat(
              label: 'Buffer Price',
              value: _money(index?.bufferPrice),
              valueColor: _cWarning,
            ),
          ),
          Expanded(
            child: _DetailStat(
              label: 'Combo Price',
              value: _money(index?.comboPrice),
              valueColor: _cPrimary,
            ),
          ),
        ],
      ),
    );

    if (!hasPrice) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
        children: [
          _SectionTitle('Last Updated Pricing & Limits'),
          const SizedBox(height: 8),
          pricingLimitsCard,
          const SizedBox(height: 20),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'No current price updated',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _cGrayLight,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
      children: [
        _SectionTitle('Current Price'),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _cBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _cBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Nativer Price',
                style: TextStyle(
                  fontSize: 10.5,
                  color: _cSub,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '₹${_fmtNum(price.nativerPrice)}',
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: _cPrimary,
                    ),
                  ),
                  if (price.marketPrice > price.nativerPrice) ...[
                    const SizedBox(width: 10),
                    Text(
                      '₹${_fmtNum(price.marketPrice)}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _cSub,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: _cSub,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionTitle('Last Updated Pricing & Limits'),
        const SizedBox(height: 8),
        pricingLimitsCard,
        const SizedBox(height: 16),
        _SectionTitle('Price Item Details'),
        const SizedBox(height: 8),
        _DetailRow('Source', price.source),
        _DetailRow('Valid From', _fmtDate(price.fromDate)),
        _DetailRow('Valid To', _fmtDate(price.toDate)),
        _DetailRow('Staff ID', price.staffId),
        _DetailRow('Staff Name', price.staffName),
        _DetailRow('Price Created At', _fmtDate(price.priceCreatedAt)),
        _DetailRow('Price Updated At', _fmtDate(price.priceUpdatedAt)),
      ],
    );
  }
}

// ─── Section Title ─────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w800,
      color: _cInk,
      letterSpacing: 0.2,
    ),
  );
}

// ─── Detail Stat ───────────────────────────────────────────────────────────

class _DetailStat extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _DetailStat({
    required this.label,
    required this.value,
    this.valueColor = _cInk,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 10.5,
          color: _cSub,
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

// ─── Detail Row ────────────────────────────────────────────────────────────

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
                color: _cSub,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              display,
              style: const TextStyle(
                fontSize: 12.5,
                color: _cInk,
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
// COMBO PRICE DETAILS MODAL (kept from original)
// ─────────────────────────────────────────────────────────────────────────────

class _ComboPriceDetailsModal extends StatefulWidget {
  final Combo combo;
  final VoidCallback onUpdate;

  const _ComboPriceDetailsModal({required this.combo, required this.onUpdate});

  @override
  State<_ComboPriceDetailsModal> createState() =>
      _ComboPriceDetailsModalState();
}

class _ComboPriceDetailsModalState extends State<_ComboPriceDetailsModal> {
  final _api = ApiService();
  bool _editing = false;
  bool _submitting = false;
  String? _error;

  // Edit form controllers
  final _maxWeightCtrl = TextEditingController();
  final _priceLimitCtrl = TextEditingController();
  final _bufferPriceCtrl = TextEditingController();

  // Add price form controllers
  final _spuFromDateCtrl = TextEditingController();
  final _spuToDateCtrl = TextEditingController();
  final _marketPriceCtrl = TextEditingController();
  final _pmnPriceCtrl = TextEditingController();
  final _nativerPriceCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _populateForm();
  }

  @override
  void dispose() {
    _maxWeightCtrl.dispose();
    _priceLimitCtrl.dispose();
    _bufferPriceCtrl.dispose();
    _spuFromDateCtrl.dispose();
    _spuToDateCtrl.dispose();
    _marketPriceCtrl.dispose();
    _pmnPriceCtrl.dispose();
    _nativerPriceCtrl.dispose();
    super.dispose();
  }

  void _populateForm() {
    final index = widget.combo.comboIndex;
    final price = widget.combo.currentPrice;

    if (index != null) {
      _maxWeightCtrl.text = index.maxWeightLimit.join(', ');
      _priceLimitCtrl.text = index.productPriceLimit.toString();
      _bufferPriceCtrl.text = index.bufferPrice.toString();
    }

    if (price != null) {
      _spuFromDateCtrl.text = price.fromDate;
      _spuToDateCtrl.text = price.toDate;
      _marketPriceCtrl.text = price.marketPrice.toString();
      _pmnPriceCtrl.text = price.pmnPrice.toString();
      _nativerPriceCtrl.text = price.nativerPrice.toString();
    }
  }

  Future<void> _submitEditLimits() async {
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final weightList =
          _maxWeightCtrl.text
              .split(',')
              .map((e) => double.tryParse(e.trim()))
              .where((e) => e != null && e > 0)
              .cast<double>()
              .toList();

      final priceLimit = double.tryParse(_priceLimitCtrl.text) ?? 0;
      final bufferPrice = double.tryParse(_bufferPriceCtrl.text) ?? 0;

      if (priceLimit <= 0 || bufferPrice <= 0) {
        throw Exception(
          'Price limit and buffer price must be positive numbers',
        );
      }

      final response = await _api.callApi(
        requestTag: 'update_combo_index',
        vcon: {
          'combo_id':
              widget.combo.comboIndex?.comboId ?? widget.combo.comboProductId,
          'max_weight_limit': weightList,
          'product_price_limit': priceLimit,
          'buffer_price': bufferPrice,
        },
      );

      final content = response is Map ? response['content'] : null;
      if (content is Map && content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Failed to update combo limits',
        );
      }

      if (mounted) {
        widget.onUpdate();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Combo limits updated successfully'),
            backgroundColor: _cSuccess,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitAddPrice() async {
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final fromDate = _spuFromDateCtrl.text;
      final toDate = _spuToDateCtrl.text;
      final marketPrice = double.tryParse(_marketPriceCtrl.text) ?? 0;
      final pmnPrice = double.tryParse(_pmnPriceCtrl.text) ?? 0;
      final nativerPrice = double.tryParse(_nativerPriceCtrl.text) ?? 0;

      if (fromDate.isEmpty || toDate.isEmpty) {
        throw Exception('SPU dates are required');
      }

      if (marketPrice <= 0 || pmnPrice <= 0 || nativerPrice <= 0) {
        throw Exception('All prices must be positive numbers');
      }

      final response = await _api.callApi(
        requestTag: 'update_sales_price',
        vcon: {
          'product_id': widget.combo.comboProductId,
          'market_price': marketPrice,
          'pmn_price': pmnPrice,
          'nativer_price': nativerPrice,
          'spu_from_date': fromDate,
          'spu_to_date': toDate,
        },
      );

      final content = response is Map ? response['content'] : null;
      if (content is Map && content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Failed to update price',
        );
      }

      if (mounted) {
        widget.onUpdate();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Price added successfully'),
            backgroundColor: _cSuccess,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPrice = widget.combo.hasCurrentPrice;
    final price = widget.combo.currentPrice;
    final index = widget.combo.comboIndex;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _cCard,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _cGrayLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.price_change_rounded,
                          color: _cPrimary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Price Details',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _cInk,
                            ),
                          ),
                        ),
                        if (!_editing) ...[
                          if (hasPrice)
                            TextButton(
                              onPressed: () => setState(() => _editing = true),
                              child: const Text('Edit Limits'),
                            ),
                          if (!hasPrice)
                            TextButton(
                              onPressed: () => setState(() => _editing = true),
                              child: const Text('Add Price'),
                            ),
                        ],
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: _cSub,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (_error != null)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _cDanger.withOpacity(0.07),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _cDanger.withOpacity(0.35)),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: _cDanger, fontSize: 12),
                        ),
                      ),
                    if (_error != null) const SizedBox(height: 12),

                    // ── Current Price Display ────────────────────────────────
                    if (!_editing) ...[
                      _InfoRow(
                        'Combo Price',
                        price?.nativerPrice != null
                            ? '₹${price!.nativerPrice.toStringAsFixed(2)}'
                            : '—',
                      ),
                      _InfoRow(
                        'Product Price Limit',
                        index?.productPriceLimit != null
                            ? '₹${index!.productPriceLimit.toStringAsFixed(2)}'
                            : '—',
                      ),
                      _InfoRow(
                        'Buffer Price',
                        index?.bufferPrice != null
                            ? '₹${index!.bufferPrice.toStringAsFixed(2)}'
                            : '—',
                      ),
                      if (hasPrice && price != null) ...[
                        const Divider(height: 24),
                        _InfoRow('SPU ID', price.spuId),
                        _InfoRow(
                          'Market Price',
                          '₹${price.marketPrice.toStringAsFixed(2)}',
                        ),
                        _InfoRow(
                          'PMN Price',
                          '₹${price.pmnPrice.toStringAsFixed(2)}',
                        ),
                        _InfoRow(
                          'Nativer Price',
                          '₹${price.nativerPrice.toStringAsFixed(2)}',
                        ),
                        _InfoRow('Valid From', _fmtDate(price.fromDate)),
                        _InfoRow('Valid To', _fmtDate(price.toDate)),
                        if (price.staffName.isNotEmpty)
                          _InfoRow('Created By', price.staffName),
                      ],
                      if (!hasPrice)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                            child: Text(
                              'No price set for this combo',
                              style: TextStyle(color: _cSub, fontSize: 13),
                            ),
                          ),
                        ),
                    ],

                    // ── Edit Form ─────────────────────────────────────────────
                    if (_editing) ...[
                      if (hasPrice) ...[
                        const Text(
                          'Edit Combo Limits',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _cInk,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _maxWeightCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Max Weight Limit (comma separated)',
                            hintText: 'e.g., 2.0, 1.5, 1.0',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _priceLimitCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Product Price Limit',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _bufferPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Buffer Price',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed:
                                    _submitting
                                        ? null
                                        : () =>
                                            setState(() => _editing = false),
                                child: const Text('Cancel'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton(
                                onPressed:
                                    _submitting ? null : _submitEditLimits,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _cPrimary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child:
                                    _submitting
                                        ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                        : const Text('Save Changes'),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        const Text(
                          'Add Combo Price',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _cInk,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _spuFromDateCtrl,
                          decoration: const InputDecoration(
                            labelText: 'SPU From Date',
                            hintText: 'yyyy-mm-dd',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _spuToDateCtrl,
                          decoration: const InputDecoration(
                            labelText: 'SPU To Date',
                            hintText: 'yyyy-mm-dd',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _marketPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Market Price',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _pmnPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'PMN Price',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _nativerPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Nativer Price',
                            prefixText: '₹ ',
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed:
                                    _submitting
                                        ? null
                                        : () =>
                                            setState(() => _editing = false),
                                child: const Text('Cancel'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: _submitting ? null : _submitAddPrice,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _cPrimary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child:
                                    _submitting
                                        ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                        : const Text('Add Price'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _fmtDate(String s) {
    if (s.isEmpty) return '—';
    try {
      final d = DateTime.parse(s);
      return DateFormat('d MMM yyyy').format(d);
    } catch (_) {
      return s;
    }
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: _cSub,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              color: _cInk,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO BANNER UPLOAD DIALOG (kept from original)
// ─────────────────────────────────────────────────────────────────────────────

/// Banner upload UI for a combo. Used two ways:
///  - As a popup dialog (default, `embedded: false`) — e.g. via [showDialog].
///  - Embedded inline (`embedded: true`) — e.g. inside a tab on the edit
///    screen, with no Dialog chrome / close button of its own.
class ComboBannerUploadDialog extends StatefulWidget {
  final Combo combo;
  final VoidCallback onSuccess;
  final bool embedded;

  const ComboBannerUploadDialog({
    super.key,
    required this.combo,
    required this.onSuccess,
    this.embedded = false,
  });

  @override
  State<ComboBannerUploadDialog> createState() =>
      _ComboBannerUploadDialogState();
}

class _ComboBannerUploadDialogState extends State<ComboBannerUploadDialog> {
  final _api = ApiService();
  bool _uploading = false;
  String? _feedbackError;
  String? _feedbackSuccess;
  XFile? _pickedFile;
  Uint8List? _pickedBytes;
  String? _pickedName;
  String? _pickedSize;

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

    setState(() {
      _pickedFile = file;
      _pickedBytes = bytes;
      _pickedName =
          file.name.length > 26
              ? '${file.name.substring(0, 23)}...'
              : file.name;
      _pickedSize = size;
    });
  }

  void _clearPick() {
    setState(() {
      _pickedFile = null;
      _pickedBytes = null;
      _pickedName = null;
      _pickedSize = null;
    });
  }

  Future<void> _upload() async {
    final spuId = widget.combo.currentPrice?.spuId;
    if (spuId == null || spuId.isEmpty) {
      setState(() => _feedbackError = 'No active SPU available for this combo');
      return;
    }

    if (_pickedFile == null || _pickedBytes == null) {
      setState(() => _feedbackError = 'Please select an image to upload');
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

      await _api.uploadProductBanner(
        productId: widget.combo.comboProductId,
        type: 'spu',
        id: spuId,
        imageBytes: _pickedBytes!,
        fileName: fileName,
      );

      setState(() => _feedbackSuccess = 'Banner uploaded successfully!');
      await Future.delayed(const Duration(milliseconds: 900));

      if (mounted) {
        if (!widget.embedded) {
          Navigator.pop(context);
        }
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
    final spuId = widget.combo.currentPrice?.spuId;
    final hasSpu = spuId != null && spuId.isNotEmpty;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.image_outlined, color: _cPrimary, size: 20),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Upload Combo Banner',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _cInk,
                ),
              ),
            ),
            if (!widget.embedded)
              IconButton(
                onPressed: _uploading ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, size: 20, color: _cSub),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          widget.combo.comboName,
          style: const TextStyle(
            fontSize: 12,
            color: _cSub,
            fontWeight: FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 14),

        if (hasSpu) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _cPrimary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _cPrimary.withOpacity(0.25)),
            ),
            child: RichText(
              text: TextSpan(
                children: [
                  const TextSpan(
                    text: 'SPU  ',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _cPrimary,
                    ),
                  ),
                  TextSpan(
                    text: 'ID: $spuId',
                    style: const TextStyle(fontSize: 11, color: _cPrimary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ] else ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _cDanger.withOpacity(0.06),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _cDanger.withOpacity(0.25)),
            ),
            child: const Text(
              'No active SPU available for this combo',
              style: TextStyle(
                fontSize: 11,
                color: _cDanger,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        const Text(
          'Choose Banner Image',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _cInk,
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
                border: Border.all(color: _cBorder),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 32,
                    color: _cSub,
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Tap to select image',
                    style: TextStyle(
                      fontSize: 12,
                      color: _cSub,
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
              border: Border.all(color: _cBorder),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 0, 0),
                      child: const Text(
                        'Preview',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _cSub,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _uploading ? null : _clearPick,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: _cSub,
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
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _pickedName ?? '',
                          style: const TextStyle(
                            fontSize: 11,
                            color: _cInk,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        _pickedSize ?? '',
                        style: const TextStyle(fontSize: 10, color: _cSub),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),

        if (_feedbackError != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: _cDanger.withOpacity(0.07),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _cDanger.withOpacity(0.35)),
            ),
            child: Text(
              _feedbackError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _cDanger, fontSize: 11.5),
            ),
          ),
        if (_feedbackSuccess != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: _cSuccess.withOpacity(0.07),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _cSuccess.withOpacity(0.35)),
            ),
            child: Text(
              _feedbackSuccess!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _cSuccess, fontSize: 11.5),
            ),
          ),
        if (_feedbackError != null || _feedbackSuccess != null)
          const SizedBox(height: 10),

        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            onPressed:
                (_uploading || !hasSpu || _pickedBytes == null)
                    ? null
                    : _upload,
            style: ElevatedButton.styleFrom(
              backgroundColor: _cPrimary,
              disabledBackgroundColor: _cPrimary.withOpacity(0.4),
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
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: content,
      );
    }

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: content,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// COMBO FILTER SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _ComboFilterSheet extends StatefulWidget {
  final String statusFilter;
  final void Function(String status) onApply;

  const _ComboFilterSheet({required this.statusFilter, required this.onApply});

  @override
  State<_ComboFilterSheet> createState() => _ComboFilterSheetState();
}

class _ComboFilterSheetState extends State<_ComboFilterSheet> {
  late String _status;

  @override
  void initState() {
    super.initState();
    _status = widget.statusFilter;
  }

  bool get _hasAny => _status.isNotEmpty;

  void _reset() => setState(() => _status = '');

  void _apply() {
    widget.onApply(_status);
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
                  color: _cBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                const Icon(Icons.tune_rounded, size: 18, color: _cPrimary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Filters',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _cInk,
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
                          color: _cDanger,
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20, color: _cSub),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _FilterPillGroup(
              label: 'Status',
              options: const ['All', 'active', 'inactive'],
              selected: _status.isEmpty ? 'All' : _status,
              onSelected: (v) => setState(() => _status = v == 'All' ? '' : v),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: _apply,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _cPrimary,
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
            color: _cInk,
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
                      color: active ? _cPrimary : _cBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: active ? _cPrimary : _cBorder),
                    ),
                    child: Text(
                      opt,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? Colors.white : _cInk,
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
