import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../services/image_processor.dart';
import 'SubProductsScreen.dart';
import 'ProductCategoryManagementScreen.dart';
import 'BannerManagementScreen.dart';

// ─── Design Tokens ─────────────────────────────────────────────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kCard = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB); // Blue-600
const Color _kPrimaryLight = Color(0xFF60A5FA);
const Color _kPrimaryDark = Color(0xFF1D4ED8);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kInfo = Color(0xFF3B82F6);
const Color _kGray = Color(0xFF6B7280);
const Color _kGrayLight = Color(0xFFE5E7EB);

const double _kRadius = 12.0;
const double _kCardRadius = 16.0;
const int _perPage = 20;

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class _Category {
  final String id;
  final String name;
  _Category({required this.id, required this.name});
  factory _Category.fromJson(Map<String, dynamic> j) => _Category(
    id: j['category_id'].toString(),
    name: j['category_name'] ?? '',
  );
}

class _Unit {
  final String id;
  final String name;
  _Unit({required this.id, required this.name});
  factory _Unit.fromJson(Map<String, dynamic> j) =>
      _Unit(id: j['unit_id'].toString(), name: j['unit_name'] ?? '');
}

class _Slot {
  final String id;
  final String name;
  final String startTime;
  final String endTime;
  final String? startTimeFormatted;
  final String? endTimeFormatted;
  _Slot({
    required this.id,
    required this.name,
    required this.startTime,
    required this.endTime,
    this.startTimeFormatted,
    this.endTimeFormatted,
  });
  factory _Slot.fromJson(Map<String, dynamic> j) => _Slot(
    id: j['slot_id'].toString(),
    name: j['slot_name'] ?? '',
    startTime: j['start_time'] ?? '',
    endTime: j['end_time'] ?? '',
    startTimeFormatted: j['start_time_formatted']?.toString(),
    endTimeFormatted: j['end_time_formatted']?.toString(),
  );

  String get displayTime {
    final start = startTimeFormatted ?? startTime;
    final end = endTimeFormatted ?? endTime;
    return '${_formatTimeSimple(start)} - ${_formatTimeSimple(end)}';
  }

  String _formatTimeSimple(String timeStr) {
    if (timeStr.isEmpty) return '';
    // Handle format like "05:00:00 AM"
    final match = RegExp(
      r'^(\d{2}):\d{2}:\d{2}\s+(AM|PM)$',
    ).firstMatch(timeStr);
    if (match != null) {
      int hour = int.parse(match.group(1)!);
      final ampm = match.group(2)!.toLowerCase();
      if (hour > 12)
        hour -= 12;
      else if (hour == 0)
        hour = 12;
      return '$hour $ampm';
    }
    return timeStr;
  }
}

class _Product {
  final String productId;
  final String productName;
  final String displayName;
  final String? tamilName;
  final String? aliasName;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unit;
  final double tolerancePercentage;
  final String? description;
  final int shelfLife;
  final String? availableDays;
  final List<_Slot> slots;
  final bool isActive;
  final double currentStock;
  final String? stockStatus;
  final int? remainingShelfLife;
  final String? shelfLifeEndDate;
  final String? shelfLifeBand;
  final bool isWastageRisk;
  final double? lastMonthSales;
  final String? latestPurchaseDate;
  final String? createdAt;
  final String? updatedAt;

  _Product({
    required this.productId,
    required this.productName,
    required this.displayName,
    this.tamilName,
    this.aliasName,
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unit,
    required this.tolerancePercentage,
    this.description,
    required this.shelfLife,
    this.availableDays,
    this.slots = const [],
    required this.isActive,
    required this.currentStock,
    this.stockStatus,
    this.remainingShelfLife,
    this.shelfLifeEndDate,
    this.shelfLifeBand,
    required this.isWastageRisk,
    this.lastMonthSales,
    this.latestPurchaseDate,
    this.createdAt,
    this.updatedAt,
  });

  factory _Product.fromJson(Map<String, dynamic> j) {
    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';
    int i(dynamic v) => int.tryParse(v?.toString() ?? '0') ?? 0;

    List<_Slot> parseSlots(dynamic slotsData) {
      if (slotsData == null) return [];
      if (slotsData is List) {
        return slotsData.map((s) => _Slot.fromJson(s)).toList();
      }
      return [];
    }

    return _Product(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name'] ?? '',
      displayName: j['display_name'] ?? '',
      tamilName: j['tamil_name']?.toString(),
      aliasName: j['alias_name']?.toString(),
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name'] ?? '',
      unitId: j['unit_id']?.toString() ?? '',
      unit: j['unit'] ?? '',
      tolerancePercentage: d(j['tolerance_percentage']),
      description: j['description']?.toString(),
      shelfLife: i(j['shelf_life']),
      availableDays: j['available_days']?.toString(),
      slots: parseSlots(j['slots']),
      isActive: b(j['active']),
      currentStock: d(j['current_stock']),
      stockStatus: j['stock_status']?.toString(),
      remainingShelfLife:
          j['remaining_shelf_life'] != null
              ? int.tryParse(j['remaining_shelf_life'].toString())
              : null,
      shelfLifeEndDate: j['shelf_life_end_date']?.toString(),
      shelfLifeBand: j['shelf_life_band']?.toString(),
      isWastageRisk: b(j['is_wastage_risk']),
      lastMonthSales:
          j['last_month_sales'] != null
              ? double.tryParse(j['last_month_sales'].toString())
              : null,
      latestPurchaseDate: j['latest_purchase_date']?.toString(),
      createdAt: j['created_at']?.toString(),
      updatedAt: j['updated_at']?.toString(),
    );
  }

  bool get isEditDisabled {
    // Products can be edited if they are active or admin
    return false; // Always editable in admin screen
  }

  String get shelfLifeDisplay {
    if (remainingShelfLife == null) return '-';
    final days = remainingShelfLife!;
    if (days < 0) return 'Expired ${days.abs()} days ago';
    if (days == 0) return 'Expires today';
    return '$days days left';
  }

  Color get shelfLifeColor {
    if (remainingShelfLife == null) return _kSubtext;
    final days = remainingShelfLife!;
    if (days < 0) return _kDanger;
    if (days == 0) return _kDanger;
    if (days <= 7) return _kWarning;
    return _kSuccess;
  }

  String get shelfLifeBandDisplay {
    final band = shelfLifeBand?.toLowerCase() ?? '';
    switch (band) {
      case 'fresh':
        return 'Fresh';
      case 'good':
        return 'Good';
      case 'expiring_soon':
      case 'shelf_life_warning':
        return 'Warning';
      case 'expiring_critical':
      case 'shelf_life_urgency':
        return 'Urgency';
      case 'expired':
      case 'shelf_life_lapsed':
        return 'Lapsed';
      default:
        return band.isNotEmpty ? band : 'Healthy';
    }
  }

  Color get shelfLifeBandColor {
    final band = shelfLifeBand?.toLowerCase() ?? '';
    switch (band) {
      case 'fresh':
      case 'good':
      case 'healthy':
        return _kSuccess;
      case 'expiring_soon':
      case 'shelf_life_warning':
        return _kWarning;
      case 'expiring_critical':
      case 'shelf_life_urgency':
      case 'needs_attention':
        return _kDanger;
      case 'expired':
      case 'shelf_life_lapsed':
        return _kGray;
      default:
        return _kSubtext;
    }
  }

  String get stockStatusDisplay {
    final status = stockStatus?.toLowerCase() ?? '';
    switch (status) {
      case 'in_stock':
        return 'In Stock';
      case 'low_stock':
        return 'Low Stock';
      case 'out_of_stock':
        return 'Out of Stock';
      case 'wastage_risk':
        return 'Wastage Risk';
      default:
        return stockStatus ?? 'Unknown';
    }
  }

  Color get stockStatusColor {
    final status = stockStatus?.toLowerCase() ?? '';
    switch (status) {
      case 'in_stock':
        return _kSuccess;
      case 'low_stock':
        return _kWarning;
      case 'out_of_stock':
        return _kDanger;
      case 'wastage_risk':
        return _kDanger;
      default:
        return _kSubtext;
    }
  }
}

class _PaginationData {
  final int currentPage;
  final int totalPages;
  final int totalItems;
  _PaginationData({
    required this.currentPage,
    required this.totalPages,
    required this.totalItems,
  });
  factory _PaginationData.fromJson(Map<String, dynamic> j) => _PaginationData(
    currentPage: int.tryParse(j['current_page']?.toString() ?? '1') ?? 1,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
    totalItems: int.tryParse(j['total_items']?.toString() ?? '0') ?? 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class UniversalProductCreationScreen extends StatefulWidget {
  const UniversalProductCreationScreen({super.key});

  @override
  State<UniversalProductCreationScreen> createState() =>
      _UniversalProductCreationScreenState();
}

class _UniversalProductCreationScreenState
    extends State<UniversalProductCreationScreen> {
  final _api = ApiService();

  // ── Filter State ──────────────────────────────────────────────────────────
  final _searchController = TextEditingController();
  String _statusFilter = 'active';
  final List<String> _shelfLifeFilters = [];
  final List<String> _stockFilters = [];
  String _categoryFilter = '';
  String _categoryFilterName = '';
  String _stockSortOrder = 'default'; // 'default' | 'asc' | 'desc'

  // ── Category Filter Data (passed into the filter sheet) ──────────────────
  final TextEditingController _categoryFilterController =
      TextEditingController();
  List<_Category> _allCategories = [];

  // ── Modal Data ────────────────────────────────────────────────────────────
  List<_Category> _modalCategories = [];
  List<_Unit> _modalUnits = [];
  List<_Slot> _modalSlots = [];
  final Map<String, bool> _selectedDays = {};
  final Map<String, bool> _selectedSlots = {};

  // ── Product List ──────────────────────────────────────────────────────────
  List<_Product> _products = [];
  bool _loading = false;
  bool _refreshing = false;
  String? _loadError;

  // ── Pagination ────────────────────────────────────────────────────────────
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalItems = 0;

  // ── Manage Menu (Categories / Banners) ─────────────────────────────────────
  final GlobalKey _manageMenuKey = GlobalKey();
  OverlayEntry? _manageMenuOverlay;

  // ── Summary ──────────────────────────────────────────────────────────────
  int get _totalProducts => _totalItems;
  int _activeProducts = 0;
  int _expiringSoon = 0;
  int _lowStock = 0;
  int _outOfStock = 0;
  int _categoriesCount = 0;

  // ── Employee ──────────────────────────────────────────────────────────────
  String _employeeId = '';
  String _employeeName = '';
  bool _isAdmin = false;

  // ── Modal Form State ──────────────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  final _productNameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _tamilNameController = TextEditingController();
  final _aliasNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _toleranceController = TextEditingController();
  final _shelfLifeController = TextEditingController();
  String _selectedCategoryId = '';
  String _selectedCategoryName = '';
  String _selectedUnitId = '';
  String _selectedUnitName = '';
  String _editingProductId = '';
  bool _isSubmitting = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    _loadEmployeeProfile();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _categoryFilterController.dispose();
    _productNameController.dispose();
    _displayNameController.dispose();
    _tamilNameController.dispose();
    _aliasNameController.dispose();
    _descriptionController.dispose();
    _toleranceController.dispose();
    _shelfLifeController.dispose();
    _removeManageMenu();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // INITIAL DATA LOADING
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _loadEmployeeProfile() async {
    try {
      final profile = await _api.getEmployeeProfile();
      print('📊 Profile data: $profile'); // ← ADD THIS
      print('📊 is_super_admin: ${profile['is_super_admin']}'); // ← ADD THIS
      print('📊 is_admin: ${profile['is_admin']}'); // ← ADD THIS

      if (mounted) {
        setState(() {
          _employeeId = profile['employee_id']?.toString() ?? '';
          _employeeName = profile['name']?.toString() ?? '';
          // CHANGE THIS LINE - check both super_admin AND admin
          _isAdmin =
              (profile['is_super_admin'] == true) ||
              (profile['is_admin'] == true);
          print('📊 _isAdmin set to: $_isAdmin'); // ← ADD THIS
        });
      }
    } catch (e) {
      print('❌ Error loading employee profile: $e'); // ← ADD THIS
    }
  }

  Future<void> _loadInitialData() async {
    await _fetchCategories();
    await _fetchUnits();
    await _fetchSlots();
    await _loadProducts();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: FETCH CATEGORIES
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchCategories() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: {},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['product_category'] as List? ?? [];
        final categories = list.map((e) => _Category.fromJson(e)).toList();
        if (mounted) {
          setState(() {
            _allCategories = categories;
            _modalCategories = categories;
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching categories: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: FETCH UNITS
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchUnits() async {
    try {
      final data = await _api.callApi(requestTag: 'get_units_list', vcon: {});
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['units'] as List? ?? [];
        if (mounted) {
          setState(() {
            _modalUnits = list.map((e) => _Unit.fromJson(e)).toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching units: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: FETCH SLOTS
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _fetchSlots() async {
    try {
      final data = await _api.callApi(requestTag: 'get_slots', vcon: {});
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['data'] as List? ?? [];
        if (mounted) {
          setState(() {
            _modalSlots = list.map((e) => _Slot.fromJson(e)).toList();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching slots: $e');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: LOAD PRODUCTS (with filters and pagination)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadProducts({bool silent = false}) async {
    if (!mounted) return;
    setState(() {
      if (silent) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _loadError = null;
    });

    try {
      final requestData = {
        'page': _currentPage,
        'per_page': _perPage,
        'search_term': _searchController.text.trim(),
        'status_filter': _statusFilter == 'all' ? null : _statusFilter,
        'shelf_life_filter':
            _shelfLifeFilters.isNotEmpty ? _shelfLifeFilters : null,
        'stock_filter': _stockFilters.isNotEmpty ? _stockFilters : null,
        'category_id': _categoryFilter.isNotEmpty ? _categoryFilter : null,
        'sort_filter':
            _stockSortOrder == 'default'
                ? 'default'
                : _stockSortOrder == 'asc'
                ? 'stock_asc'
                : 'stock_desc',
      };

      // Remove null values
      final cleanData = Map<String, dynamic>.from(requestData)..removeWhere(
        (key, value) => value == null || (value is List && value.isEmpty),
      );

      final data = await _api.callApi(
        requestTag: 'get_quick_store_product_list_pagination',
        vcon: cleanData,
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final content = data['content'];
        final pagination = content['pagination'];
        if (pagination != null) {
          final p = _PaginationData.fromJson(pagination);
          _currentPage = p.currentPage;
          _totalPages = p.totalPages;
          _totalItems = p.totalItems;
        }

        final products = content['products'] as List? ?? [];
        final productList = products.map((e) => _Product.fromJson(e)).toList();

        // Calculate summary stats
        int active = 0, expiring = 0, lowStock = 0, outOfStock = 0;
        final categories = <String>{};

        for (final p in productList) {
          if (p.isActive) active++;
          if (p.remainingShelfLife != null &&
              p.remainingShelfLife! > 0 &&
              p.remainingShelfLife! <= 7) {
            expiring++;
          }
          if (p.currentStock == 0) {
            outOfStock++;
          } else if (p.currentStock < 10) {
            lowStock++;
          }
          categories.add(p.categoryName);
        }

        if (mounted) {
          setState(() {
            _products = productList;
            _activeProducts = active;
            _expiringSoon = expiring;
            _lowStock = lowStock;
            _outOfStock = outOfStock;
            _categoriesCount = categories.length;
            _loading = false;
            _refreshing = false;
          });
        }
      } else {
        throw Exception(
          data['content']?['message'] ?? 'Failed to load products',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e.toString();
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: ADD/UPDATE PRODUCT
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;

    // Validate days
    final selectedDays = _getSelectedDays();
    if (selectedDays.isEmpty) {
      setState(() => _formError = 'Please select at least one available day');
      return;
    }

    // Validate slots
    final selectedSlots = _getSelectedSlots();
    if (selectedSlots.isEmpty) {
      setState(() => _formError = 'Please select at least one slot');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    try {
      final isEdit = _editingProductId.isNotEmpty;
      final requestTag =
          isEdit ? 'update_quick_store_product' : 'add_quick_store_product';

      final params = {
        'product_name': _productNameController.text.trim(),
        'display_name': _displayNameController.text.trim(),
        'tamil_name': _tamilNameController.text.trim(),
        'alias_name': _aliasNameController.text.trim(),
        'category_id': _selectedCategoryId,
        'category_name': _selectedCategoryName,
        'unit_id': _selectedUnitId,
        'unit': _selectedUnitName,
        'tolerance_percentage':
            double.tryParse(_toleranceController.text.trim()) ?? 0.0,
        'description': _descriptionController.text.trim(),
        'shelf_life': int.tryParse(_shelfLifeController.text.trim()) ?? 1,
        'available_days': selectedDays.join(','),
        'slots':
            selectedSlots
                .map((s) => {'slot_id': s.id, 'slot_name': s.name})
                .toList(),
      };

      if (isEdit) {
        params['product_id'] = _editingProductId;
      }

      final data = await _api.callApi(requestTag: requestTag, vcon: params);

      if (data['content'] != null && data['content']['error'] != true) {
        // Success
        if (mounted) {
          Navigator.pop(context); // Close modal
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isEdit
                    ? 'Product updated successfully!'
                    : 'Product created successfully!',
              ),
              backgroundColor: _kSuccess,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          );
          _loadProducts();
        }
      } else {
        setState(() {
          _formError = data['content']?['message'] ?? 'Failed to save product';
        });
      }
    } catch (e) {
      setState(() {
        _formError = 'An error occurred: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: APPROVE PRODUCT (Admin only)
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _approveProduct(String productId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text('Approve Product?'),
            content: const Text('Do you want to approve this product?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kSuccess,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Approve'),
              ),
            ],
          ),
    );

    if (confirm != true) return;

    try {
      final data = await _api.callApi(
        requestTag: 'approve_quick_store_product',
        vcon: {'product_id': productId},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['content']?['message'] ?? 'Product approved successfully!',
            ),
            backgroundColor: _kSuccess,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
        _loadProducts();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['content']?['message'] ?? 'Failed to approve product',
            ),
            backgroundColor: _kDanger,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: _kDanger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: PURCHASE HISTORY
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _showPurchaseHistory(
    String productId,
    String productName,
  ) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _PurchaseHistorySheet(
            productId: productId,
            productName: productName,
            api: _api,
            employeeId: _employeeId,
            sessionId: '', // Will be fetched from ApiService
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // MODAL OPERATIONS
  // ─────────────────────────────────────────────────────────────────────────

  // ─────────────────────────────────────────────────────────────────────────
  // MANAGE MENU (Add Product / Categories / Banners)
  // ─────────────────────────────────────────────────────────────────────────

  void _toggleManageMenu() {
    if (_manageMenuOverlay != null) {
      _removeManageMenu();
    } else {
      _showManageMenu();
    }
  }

  void _showManageMenu() {
    _removeManageMenu();
    final rb = _manageMenuKey.currentContext?.findRenderObject() as RenderBox?;
    if (rb == null) return;
    final offset = rb.localToGlobal(Offset.zero);
    final btnSize = rb.size;
    final screenWidth = MediaQuery.of(context).size.width;
    const double panelWidth = 252;
    double left = offset.dx + btnSize.width - panelWidth;
    if (left < 12) left = 12;
    if (left + panelWidth > screenWidth - 12) {
      left = screenWidth - 12 - panelWidth;
    }

    _manageMenuOverlay = OverlayEntry(
      builder:
          (_) => Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: _removeManageMenu,
                  behavior: HitTestBehavior.opaque,
                  child: Container(color: Colors.transparent),
                ),
              ),
              Positioned(
                left: left,
                top: offset.dy + btnSize.height + 8,
                width: panelWidth,
                child: Material(
                  elevation: 10,
                  shadowColor: Colors.black38,
                  borderRadius: BorderRadius.circular(16),
                  color: _kWhite,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _kBorder),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                          child: Text(
                            'MANAGE',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _kSubtext.withOpacity(0.8),
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        _ManageMenuItem(
                          icon: Icons.dashboard_customize_rounded,
                          iconColor: _kPrimary,
                          iconBg: _kPrimary.withOpacity(0.12),
                          title: 'Add Product',
                          subtitle: 'Create a new product',
                          onTap: () {
                            _removeManageMenu();
                            _openAddModal();
                          },
                        ),
                        Divider(height: 1, color: _kBorder),
                        _ManageMenuItem(
                          icon: Icons.category_rounded,
                          iconColor: _kPrimary,
                          iconBg: _kPrimary.withOpacity(0.12),
                          title: 'Product Categories',
                          subtitle: 'Add · Edit · Upload icon',
                          onTap: () {
                            _removeManageMenu();
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder:
                                    (_) =>
                                        const ProductCategoryManagementScreen(),
                              ),
                            );
                          },
                        ),
                        Divider(height: 1, color: _kBorder),
                        _ManageMenuItem(
                          icon: Icons.image_rounded,
                          iconColor: _kPrimary,
                          iconBg: _kPrimary.withOpacity(0.12),
                          title: 'Banner Management',
                          subtitle: 'Reorder · Rename · Delete',
                          onTap: () {
                            _removeManageMenu();
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const BannerManagementScreen(),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 6),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
    );
    Overlay.of(context).insert(_manageMenuOverlay!);
  }

  void _removeManageMenu() {
    _manageMenuOverlay?.remove();
    _manageMenuOverlay = null;
  }

  void _openAddModal() {
    _editingProductId = '';
    _productNameController.clear();
    _displayNameController.clear();
    _tamilNameController.clear();
    _aliasNameController.clear();
    _descriptionController.clear();
    _toleranceController.text = '0.00';
    _shelfLifeController.clear();
    _selectedCategoryId = '';
    _selectedCategoryName = '';
    _selectedUnitId = '';
    _selectedUnitName = '';
    _formError = null;
    _selectedDays.clear();
    _selectedSlots.clear();

    // Initialize days
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    for (final day in days) {
      _selectedDays[day] = false;
    }

    _showProductModal(title: 'Add Primary Product');
  }

  void _openEditModal(_Product product) {
    _editingProductId = product.productId;
    _productNameController.text = product.productName;
    _displayNameController.text = product.displayName;
    _tamilNameController.text = product.tamilName ?? '';
    _aliasNameController.text = product.aliasName ?? '';
    _descriptionController.text = product.description ?? '';
    _toleranceController.text = product.tolerancePercentage.toStringAsFixed(2);
    _shelfLifeController.text = product.shelfLife.toString();
    _selectedCategoryId = product.categoryId;
    _selectedCategoryName = product.categoryName;
    _selectedUnitId = product.unitId;
    _selectedUnitName = product.unit;
    _formError = null;

    // Initialize days
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    for (final day in days) {
      _selectedDays[day] = false;
    }
    if (product.availableDays != null) {
      final available = product.availableDays!.split(',');
      for (final day in available) {
        _selectedDays[day.trim()] = true;
      }
    }

    // Initialize slots
    _selectedSlots.clear();
    for (final slot in product.slots) {
      _selectedSlots[slot.id] = true;
    }

    _showProductModal(title: 'Edit Primary Product');
  }

  void _openSecProducts(_Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => SubProductsScreen(
              qsProductId: product.productId,
              qsProductName: product.productName,
              qsUnit: product.unit,
              qsUnitId: product.unitId,
              qsCategoryId: product.categoryId,
              qsCategoryName: product.categoryName,
              isAdmin: _isAdmin,
            ),
      ),
    );
  }

  void _showProductModal({required String title}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => _ProductFormSheet(
            title: title,
            formKey: _formKey,
            productNameController: _productNameController,
            displayNameController: _displayNameController,
            tamilNameController: _tamilNameController,
            aliasNameController: _aliasNameController,
            descriptionController: _descriptionController,
            toleranceController: _toleranceController,
            shelfLifeController: _shelfLifeController,
            categories: _modalCategories,
            units: _modalUnits,
            slots: _modalSlots,
            selectedCategoryId: _selectedCategoryId,
            selectedUnitId: _selectedUnitId,
            selectedDays: _selectedDays,
            selectedSlots: _selectedSlots,
            formError: _formError,
            isSubmitting: _isSubmitting,
            onCategorySelected: (id, name) {
              setState(() {
                _selectedCategoryId = id;
                _selectedCategoryName = name;
              });
            },
            onUnitSelected: (id, name) {
              setState(() {
                _selectedUnitId = id;
                _selectedUnitName = name;
              });
            },
            onSave: _saveProduct,
            onCancel: () => Navigator.pop(context),
          ),
    );
  }

  List<String> _getSelectedDays() {
    final selected = <String>[];
    _selectedDays.forEach((day, isSelected) {
      if (isSelected) selected.add(day);
    });
    return selected;
  }

  List<_Slot> _getSelectedSlots() {
    final selected = <_Slot>[];
    _selectedSlots.forEach((slotId, isSelected) {
      if (isSelected) {
        final slot = _modalSlots.firstWhere((s) => s.id == slotId);
        selected.add(slot);
      }
    });
    return selected;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // VIEW PRODUCT DETAILS
  // ─────────────────────────────────────────────────────────────────────────

  void _showProductDetails(_Product product) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProductDetailSheet(product: product),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // FILTER HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  void _openFilterSheet() {
    showModalBottomSheet<_FilterResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _FilterSheet(
            statusFilter: _statusFilter,
            categoryFilter: _categoryFilter,
            categoryFilterName: _categoryFilterName,
            shelfLifeFilters: List<String>.from(_shelfLifeFilters),
            stockFilters: List<String>.from(_stockFilters),
            stockSortOrder: _stockSortOrder,
            categories: _allCategories,
          ),
    ).then((result) {
      if (result == null) return;
      setState(() {
        _statusFilter = result.statusFilter;
        _categoryFilter = result.categoryFilter;
        _categoryFilterName = result.categoryFilterName;
        _categoryFilterController.text = result.categoryFilterName;
        _shelfLifeFilters
          ..clear()
          ..addAll(result.shelfLifeFilters);
        _stockFilters
          ..clear()
          ..addAll(result.stockFilters);
        _stockSortOrder = result.stockSortOrder;
      });
      _currentPage = 1;
      _loadProducts();
    });
  }

  void _clearAllFilters() {
    _categoryFilterController.clear();
    _categoryFilter = '';
    _categoryFilterName = '';
    _statusFilter = 'active';
    _shelfLifeFilters.clear();
    _stockFilters.clear();
    _stockSortOrder = 'default';
    _currentPage = 1;
    _loadProducts();
    setState(() {});
  }

  bool get _hasActiveFilters =>
      _categoryFilter.isNotEmpty ||
      _statusFilter != 'active' ||
      _shelfLifeFilters.isNotEmpty ||
      _stockFilters.isNotEmpty ||
      _stockSortOrder != 'default';

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildSearchBar(),
          _buildSummaryBar(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────────

  AppBar _buildAppBar() => AppBar(
    backgroundColor: _kWhite,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _kBorder,
    surfaceTintColor: Colors.transparent,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
      onPressed: () => Navigator.pop(context),
    ),
    title: const Text(
      'Primary Product',
      style: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: _kInk,
        letterSpacing: -0.3,
      ),
    ),
    actions: [
      if (_totalPages > 1) ...[
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_left_rounded,
            size: 30,
            color: _currentPage > 1 ? _kPrimary : _kSubtext,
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
            color: _kInk,
          ),
        ),
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_right_rounded,
            size: 30,
            color: _currentPage < _totalPages ? _kPrimary : _kSubtext,
          ),
          onPressed:
              _currentPage < _totalPages && !_loading
                  ? () {
                    setState(() => _currentPage++);
                    _loadProducts();
                  }
                  : null,
        ),
        const SizedBox(width: 4),
      ],
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: GestureDetector(
          key: _manageMenuKey,
          onTap: _toggleManageMenu,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6D5BD0), Color(0xFF5B45C7)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(11),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF5B45C7).withOpacity(0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(
              Icons.apps_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
      ),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Search Bar ─────────────────────────────────────────────────────────────

  Widget _buildSearchBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 42,
            child: TextField(
              controller: _searchController,
              style: const TextStyle(fontSize: 14, color: _kInk),
              decoration: InputDecoration(
                hintText: 'Search by name, ID...',
                hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: _kSubtext,
                ),
                suffixIcon:
                    _searchController.text.isNotEmpty
                        ? IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: _kSubtext,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            _currentPage = 1;
                            _loadProducts();
                            setState(() {});
                          },
                        )
                        : null,
                filled: true,
                fillColor: _kBg,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kPrimary, width: 1.5),
                ),
              ),
              onSubmitted: (_) {
                _currentPage = 1;
                _loadProducts();
              },
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _openFilterSheet,
          child: Container(
            height: 42,
            width: 42,
            decoration: BoxDecoration(
              color: _hasActiveFilters ? _kPrimary : _kBg,
              borderRadius: BorderRadius.circular(_kRadius),
              border: Border.all(
                color: _hasActiveFilters ? _kPrimary : _kBorder,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: _hasActiveFilters ? _kWhite : _kSubtext,
                ),
                if (_hasActiveFilters)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: _kDanger,
                        shape: BoxShape.circle,
                        border: Border.all(color: _kWhite, width: 1),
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

  // ── Summary Bar ────────────────────────────────────────────────────────────

  Widget _buildSummaryBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
    child: Row(
      children: [
        _SummaryTile('Total', _totalProducts, _kPrimary),
        _divider(),
        _SummaryTile('Active', _activeProducts, _kSuccess),
        _divider(),
        _SummaryTile('Expiring', _expiringSoon, _kWarning),
        _divider(),
        _SummaryTile('Low Stock', _lowStock, _kWarning),
        _divider(),
        _SummaryTile('Out of Stock', _outOfStock, _kDanger),
        _divider(),
        _SummaryTile('Categories', _categoriesCount, _kInfo),
      ],
    ),
  );

  Widget _divider() => Container(width: 1, height: 28, color: _kBorder);

  // ── Body ──────────────────────────────────────────────────────────────────

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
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
                  color: _kDanger.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  color: _kDanger,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kSubtext, fontSize: 13),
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
                  backgroundColor: _kPrimary,
                  foregroundColor: _kWhite,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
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
                color: _kBorder,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.search_off_rounded,
                color: _kSubtext,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No products found',
              style: TextStyle(
                color: _kSubtext,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _hasActiveFilters ? _clearAllFilters : null,
              child: Text(
                _hasActiveFilters
                    ? 'Try adjusting your filters'
                    : 'Add a new product',
                style: TextStyle(
                  color: _hasActiveFilters ? _kPrimary : _kSubtext,
                  fontSize: 12,
                  fontWeight:
                      _hasActiveFilters ? FontWeight.w600 : FontWeight.w400,
                  decoration:
                      _hasActiveFilters
                          ? TextDecoration.underline
                          : TextDecoration.none,
                ),
              ),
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
                padding: const EdgeInsets.only(bottom: 12),
                child: _ProductCard(
                  product: _products[i],
                  isAdmin: _isAdmin,
                  onTap: () => _showProductDetails(_products[i]),
                  onEdit: () => _openEditModal(_products[i]),
                  onSecProducts: () => _openSecProducts(_products[i]),
                  onApprove:
                      _isAdmin
                          ? () => _approveProduct(_products[i].productId)
                          : null,
                  onPurchaseHistory:
                      () => _showPurchaseHistory(
                        _products[i].productId,
                        _products[i].productName,
                      ),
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
              backgroundColor: _kPrimary.withOpacity(0.1),
              valueColor: const AlwaysStoppedAnimation<Color>(_kPrimary),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT CARD
// ─────────────────────────────────────────────────────────────────────────────

Color _categoryAccent(String categoryName) {
  final name = categoryName.toLowerCase();
  if (name.contains('veget')) return const Color(0xFF16A34A);
  if (name.contains('fruit')) return const Color(0xFFF97316);
  if (name.contains('rice') || name.contains('millet')) {
    return const Color(0xFFCA8A04);
  }
  if (name.contains('dry fruit') || name.contains('nut')) {
    return const Color(0xFF92400E);
  }
  if (name.contains('feed')) return const Color(0xFF0EA5E9);
  if (name.contains('homemade')) return const Color(0xFFDB2777);
  if (name.contains('packaged') || name.contains('essential')) {
    return const Color(0xFF6366F1);
  }
  if (name.contains('dairy') || name.contains('milk')) {
    return const Color(0xFF2563EB);
  }
  if (name.contains('spice') || name.contains('masala')) {
    return const Color(0xFFDC2626);
  }
  return _kPrimary;
}

class _ProductCard extends StatelessWidget {
  final _Product product;
  final bool isAdmin;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onSecProducts;
  final VoidCallback? onApprove;
  final VoidCallback onPurchaseHistory;

  const _ProductCard({
    required this.product,
    required this.isAdmin,
    required this.onTap,
    required this.onEdit,
    required this.onSecProducts,
    this.onApprove,
    required this.onPurchaseHistory,
  });

  @override
  Widget build(BuildContext context) {
    final accent = _categoryAccent(product.categoryName);
    final bandLower = (product.shelfLifeBand ?? '').toLowerCase();
    final showRiskBanner =
        product.isWastageRisk || bandLower.contains('lapsed');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(_kCardRadius),
        splashColor: _kPrimary.withOpacity(0.05),
        highlightColor: _kPrimary.withOpacity(0.025),
        child: Container(
          decoration: BoxDecoration(
            color: _kCard,
            borderRadius: BorderRadius.circular(_kCardRadius),
            border: Border.all(
              color: product.isActive ? _kSuccess.withOpacity(0.22) : _kBorder,
              width: product.isActive ? 1.4 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: _kInk.withOpacity(0.05),
                blurRadius: 20,
                offset: const Offset(0, 8),
                spreadRadius: -10,
              ),
              BoxShadow(
                color: _kInk.withOpacity(0.04),
                blurRadius: 6,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(_kCardRadius),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header: name, category, status ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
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
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _kInk,
                                height: 1.2,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _StatusPill(isActive: product.isActive),
                        ],
                      ),
                      if ((product.tamilName ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          product.tamilName!.trim(),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: _kSubtext,
                            fontStyle: FontStyle.italic,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                product.categoryName,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: accent,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: product.stockStatusColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              product.stockStatusDisplay,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: product.stockStatusColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '#${product.productId.replaceAll('QPID_', '')}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: _kSubtext,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // ── Risk banner ──
                if (showRiskBanner)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _kDanger.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _kDanger.withOpacity(0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 14,
                          color: _kDanger,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            product.isWastageRisk
                                ? 'Wastage risk — stock on hand past shelf life'
                                : 'Shelf life has lapsed',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: _kDanger,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),

                // ── Stat strip: stock / shelf life / last month sales ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _StatPod(
                          icon: Icons.inventory_2_rounded,
                          label: 'Stock',
                          value: _formatQty(product.currentStock),
                          valueColor:
                              product.currentStock == 0 ? _kDanger : _kInk,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 38,
                        color: _kBorder,
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      Expanded(
                        child: _StatPod(
                          icon: Icons.schedule_rounded,
                          label: 'Shelf life',
                          value: product.shelfLifeDisplay,
                          valueColor: product.shelfLifeColor,
                          valueFontSize: 11.5,
                        ),
                      ),
                      if (product.lastMonthSales != null) ...[
                        Container(
                          width: 1,
                          height: 38,
                          color: _kBorder,
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        Expanded(
                          child: _StatPod(
                            icon: Icons.trending_up_rounded,
                            label: 'Last month',
                            value:
                                '${_formatQty(product.lastMonthSales!)} ${product.unit}',
                            valueColor: _kInk,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // ── Footer: purchase history + actions ──
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                  decoration: const BoxDecoration(
                    color: _kBg,
                    border: Border(top: BorderSide(color: _kBorder)),
                  ),
                  child: Row(
                    children: [
                      if (product.latestPurchaseDate != null)
                        Expanded(
                          child: GestureDetector(
                            onTap: onPurchaseHistory,
                            behavior: HitTestBehavior.opaque,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.history_rounded,
                                  size: 13,
                                  color: _kPrimary,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'Last bought ${_formatDate(product.latestPurchaseDate!)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: _kPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        const Expanded(
                          child: Text(
                            'No purchase recorded yet',
                            style: TextStyle(
                              fontSize: 11,
                              color: _kSubtext,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      _IconAction(
                        icon: Icons.edit_rounded,
                        color: _kPrimary,
                        tooltip: 'Edit product',
                        onTap: onEdit,
                      ),
                      const SizedBox(width: 8),
                      _IconAction(
                        icon: Icons.inventory_2_rounded,
                        color: _kInfo,
                        tooltip: 'Sec products',
                        onTap: onSecProducts,
                      ),
                      if (isAdmin &&
                          !product.isActive &&
                          onApprove != null) ...[
                        const SizedBox(width: 8),
                        _IconAction(
                          icon: Icons.check_rounded,
                          color: _kSuccess,
                          tooltip: 'Approve product',
                          onTap: onApprove!,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatQty(double v) =>
      v.toStringAsFixed(v == v.truncateToDouble() ? 0 : 2);

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return DateFormat('d MMM').format(date);
    } catch (_) {
      return dateString;
    }
  }
}

class _StatusPill extends StatelessWidget {
  final bool isActive;
  const _StatusPill({required this.isActive});

  @override
  Widget build(BuildContext context) {
    final color = isActive ? _kSuccess : _kGray;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            isActive ? 'Active' : 'Inactive',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatPod extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color valueColor;
  final String? chipLabel;
  final Color? chipColor;
  final double valueFontSize;

  const _StatPod({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
    this.chipLabel,
    this.chipColor,
    this.valueFontSize = 13,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 12, color: _kSubtext),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                color: _kSubtext,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: valueFontSize,
            fontWeight: FontWeight.w700,
            color: valueColor,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (chipLabel != null && chipColor != null) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: chipColor!.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              chipLabel!,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                color: chipColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}

class _IconAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _IconAction({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(icon, size: 15, color: color),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _FilterResult {
  final String statusFilter;
  final String categoryFilter;
  final String categoryFilterName;
  final List<String> shelfLifeFilters;
  final List<String> stockFilters;
  final String stockSortOrder;

  _FilterResult({
    required this.statusFilter,
    required this.categoryFilter,
    required this.categoryFilterName,
    required this.shelfLifeFilters,
    required this.stockFilters,
    required this.stockSortOrder,
  });
}

class _FilterSheet extends StatefulWidget {
  final String statusFilter;
  final String categoryFilter;
  final String categoryFilterName;
  final List<String> shelfLifeFilters;
  final List<String> stockFilters;
  final String stockSortOrder;
  final List<_Category> categories;

  const _FilterSheet({
    required this.statusFilter,
    required this.categoryFilter,
    required this.categoryFilterName,
    required this.shelfLifeFilters,
    required this.stockFilters,
    required this.stockSortOrder,
    required this.categories,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  // ── Staged (draft) filter state — only applied on "Apply" ────────────────
  late String _statusFilter;
  late String _categoryFilter;
  late String _categoryFilterName;
  late List<String> _shelfLifeFilters;
  late List<String> _stockFilters;
  late String _stockSortOrder;

  final TextEditingController _categoryController = TextEditingController();
  final GlobalKey _categoryKey = GlobalKey();
  OverlayEntry? _categoryOverlay;
  List<_Category> _filteredCategories = [];

  @override
  void initState() {
    super.initState();
    _statusFilter = widget.statusFilter;
    _categoryFilter = widget.categoryFilter;
    _categoryFilterName = widget.categoryFilterName;
    _shelfLifeFilters = List<String>.from(widget.shelfLifeFilters);
    _stockFilters = List<String>.from(widget.stockFilters);
    _stockSortOrder = widget.stockSortOrder;
    _categoryController.text = widget.categoryFilterName;
  }

  @override
  void dispose() {
    _categoryController.dispose();
    _removeCategoryOverlay();
    super.dispose();
  }

  bool get _hasStagedFilters =>
      _categoryFilter.isNotEmpty ||
      _statusFilter != 'active' ||
      _shelfLifeFilters.isNotEmpty ||
      _stockFilters.isNotEmpty ||
      _stockSortOrder != 'default';

  void _onCategoryInput(String value) {
    if (value.isEmpty) {
      setState(() {
        _categoryFilter = '';
        _categoryFilterName = '';
      });
      _removeCategoryOverlay();
      return;
    }
    _filteredCategories =
        widget.categories
            .where((c) => c.name.toLowerCase().contains(value.toLowerCase()))
            .toList();
    if (_filteredCategories.isEmpty) {
      _removeCategoryOverlay();
      return;
    }
    _showCategoryOverlay();
  }

  void _showCategoryOverlay() {
    _removeCategoryOverlay();
    final rb = _categoryKey.currentContext?.findRenderObject() as RenderBox?;
    if (rb == null) return;
    final offset = rb.localToGlobal(Offset.zero);
    final fieldWidth = rb.size.width;
    final fieldHeight = rb.size.height;

    _categoryOverlay = OverlayEntry(
      builder:
          (_) => Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: _removeCategoryOverlay,
                  behavior: HitTestBehavior.translucent,
                ),
              ),
              Positioned(
                left: offset.dx,
                top: offset.dy + fieldHeight + 4,
                width: fieldWidth,
                child: Material(
                  elevation: 8,
                  shadowColor: Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: _CategoryDropdownList(
                      categories: _filteredCategories,
                      onSelect: (cat) {
                        _categoryController.text = cat.name;
                        setState(() {
                          _categoryFilter = cat.id;
                          _categoryFilterName = cat.name;
                        });
                        _removeCategoryOverlay();
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
    );
    Overlay.of(context).insert(_categoryOverlay!);
  }

  void _removeCategoryOverlay() {
    _categoryOverlay?.remove();
    _categoryOverlay = null;
  }

  void _toggleStockFilter(String value) {
    setState(() {
      if (_stockFilters.contains(value)) {
        _stockFilters.remove(value);
      } else {
        _stockFilters.add(value);
      }
    });
  }

  void _toggleShelfLifeFilter(String value) {
    setState(() {
      if (_shelfLifeFilters.contains(value)) {
        _shelfLifeFilters.remove(value);
      } else {
        _shelfLifeFilters.add(value);
      }
    });
  }

  void _clearAll() {
    _removeCategoryOverlay();
    _categoryController.clear();
    setState(() {
      _categoryFilter = '';
      _categoryFilterName = '';
      _statusFilter = 'active';
      _shelfLifeFilters.clear();
      _stockFilters.clear();
      _stockSortOrder = 'default';
    });
  }

  void _apply() {
    _removeCategoryOverlay();
    Navigator.pop(
      context,
      _FilterResult(
        statusFilter: _statusFilter,
        categoryFilter: _categoryFilter,
        categoryFilterName: _categoryFilterName,
        shelfLifeFilters: _shelfLifeFilters,
        stockFilters: _stockFilters,
        stockSortOrder: _stockSortOrder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return GestureDetector(
          onTap: _removeCategoryOverlay,
          child: Container(
            decoration: const BoxDecoration(
              color: _kWhite,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _kBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 6),

                // ── Header: title + close button ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: Text(
                          'Filter Products',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _kInk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _DetailCloseButton(
                        onTap: () {
                          _removeCategoryOverlay();
                          Navigator.pop(context);
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: _kBorder),

                // ── Scrollable body ──
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomInset),
                    children: [
                      // Status + Category
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildStatusDropdown(),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SizedBox(
                              key: _categoryKey,
                              height: 38,
                              child: TextField(
                                controller: _categoryController,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: _kInk,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Category...',
                                  hintStyle: const TextStyle(
                                    fontSize: 12,
                                    color: _kSubtext,
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.category_outlined,
                                    size: 15,
                                    color: _kSubtext,
                                  ),
                                  suffixIcon:
                                      _categoryController.text.isNotEmpty
                                          ? GestureDetector(
                                            onTap: () {
                                              _categoryController.clear();
                                              setState(() {
                                                _categoryFilter = '';
                                                _categoryFilterName = '';
                                              });
                                              _removeCategoryOverlay();
                                            },
                                            child: const Icon(
                                              Icons.close_rounded,
                                              size: 14,
                                              color: _kSubtext,
                                            ),
                                          )
                                          : null,
                                  filled: true,
                                  fillColor: _kBg,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(
                                      color: _kBorder,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(
                                      color: _kBorder,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(
                                      color: _kPrimary,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                                onChanged: _onCategoryInput,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Stock Status
                      _buildFilterGroupLabel(
                        'Stock Status',
                        Icons.circle_outlined,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildFilterChip(
                            'In Stock',
                            'in_stock',
                            _stockFilters.contains('in_stock'),
                            _kSuccess,
                            _toggleStockFilter,
                          ),
                          _buildFilterChip(
                            'Low Stock',
                            'low_stock',
                            _stockFilters.contains('low_stock'),
                            _kWarning,
                            _toggleStockFilter,
                          ),
                          _buildFilterChip(
                            'Out of Stock',
                            'out_of_stock',
                            _stockFilters.contains('out_of_stock'),
                            _kDanger,
                            _toggleStockFilter,
                          ),
                          _buildFilterChip(
                            'Wastage Risk',
                            'wastage_risk',
                            _stockFilters.contains('wastage_risk'),
                            _kDanger,
                            _toggleStockFilter,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Shelf Life
                      _buildFilterGroupLabel(
                        'Shelf Life',
                        Icons.hourglass_bottom_rounded,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildFilterChip(
                            'Fresh',
                            'fresh',
                            _shelfLifeFilters.contains('fresh'),
                            _kSuccess,
                            _toggleShelfLifeFilter,
                          ),
                          _buildFilterChip(
                            'Warning',
                            'shelf_life_warning',
                            _shelfLifeFilters.contains('shelf_life_warning'),
                            _kWarning,
                            _toggleShelfLifeFilter,
                          ),
                          _buildFilterChip(
                            'Urgency',
                            'shelf_life_urgency',
                            _shelfLifeFilters.contains('shelf_life_urgency'),
                            _kDanger,
                            _toggleShelfLifeFilter,
                          ),
                          _buildFilterChip(
                            'Lapsed',
                            'shelf_life_lapsed',
                            _shelfLifeFilters.contains('shelf_life_lapsed'),
                            _kGray,
                            _toggleShelfLifeFilter,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Stock Sort
                      _buildFilterGroupLabel('Stock Sort', Icons.sort_rounded),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _buildSortChip(
                            'Default',
                            'default',
                            Icons.sort_rounded,
                          ),
                          const SizedBox(width: 6),
                          _buildSortChip(
                            'Low → High',
                            'asc',
                            Icons.arrow_upward_rounded,
                          ),
                          const SizedBox(width: 6),
                          _buildSortChip(
                            'High → Low',
                            'desc',
                            Icons.arrow_downward_rounded,
                          ),
                        ],
                      ),

                      if (_categoryFilterName.isNotEmpty ||
                          _statusFilter != 'active') ...[
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (_categoryFilterName.isNotEmpty)
                              _ActiveChip(
                                label: _categoryFilterName,
                                onRemove: () {
                                  _categoryController.clear();
                                  setState(() {
                                    _categoryFilter = '';
                                    _categoryFilterName = '';
                                  });
                                  _removeCategoryOverlay();
                                },
                              ),
                            if (_statusFilter != 'active')
                              _ActiveChip(
                                label:
                                    _statusFilter == 'inactive'
                                        ? 'Inactive'
                                        : 'All status',
                                onRemove:
                                    () => setState(
                                      () => _statusFilter = 'active',
                                    ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                // ── Footer: Clear all + Apply ──
                Container(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + bottomInset),
                  decoration: const BoxDecoration(
                    color: _kWhite,
                    border: Border(top: BorderSide(color: _kBorder)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _OutlineBtn(
                          label: 'Clear all',
                          icon: Icons.refresh_rounded,
                          onTap: _hasStagedFilters ? _clearAll : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: _PrimaryBtn(
                          label: 'Apply Filters',
                          icon: Icons.check_rounded,
                          isLoading: false,
                          onTap: _apply,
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

  Widget _buildFilterGroupLabel(String label, IconData icon) => Row(
    children: [
      Icon(icon, size: 13, color: _kSubtext),
      const SizedBox(width: 5),
      Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          color: _kSubtext,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      ),
    ],
  );

  Widget _buildFilterChip(
    String label,
    String value,
    bool selected,
    Color color,
    void Function(String) onToggle,
  ) {
    return GestureDetector(
      onTap: () => onToggle(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : _kBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color : _kBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(Icons.check_rounded, size: 12, color: color),
              ),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? color : _kSubtext,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSortChip(String label, String value, IconData icon) {
    final selected = _stockSortOrder == value;
    return GestureDetector(
      onTap: () => setState(() => _stockSortOrder = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? _kPrimary.withOpacity(0.12) : _kBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? _kPrimary : _kBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: selected ? _kPrimary : _kSubtext),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? _kPrimary : _kSubtext,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusDropdown() => SizedBox(
    height: 38,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _statusFilter,
          isExpanded: false,
          isDense: true,
          style: const TextStyle(fontSize: 12, color: _kInk),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: _kSubtext,
          ),
          items: const [
            DropdownMenuItem(value: 'all', child: Text('All Status')),
            DropdownMenuItem(value: 'active', child: Text('Active')),
            DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _statusFilter = v);
          },
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────

class _ProductDetailSheet extends StatelessWidget {
  final _Product product;

  const _ProductDetailSheet({required this.product});

  @override
  Widget build(BuildContext context) {
    final accent = _categoryAccent(product.categoryName);
    final bandLower = (product.shelfLifeBand ?? '').toLowerCase();
    final showRiskBanner =
        product.isWastageRisk || bandLower.contains('lapsed');
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _kWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _kBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 6),

              // ── Sticky header: title + close button ──
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.productName,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _kInk,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _StatusPill(isActive: product.isActive),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  product.categoryName,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: accent,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _kBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _kBorder),
                                ),
                                child: Text(
                                  '#${product.productId.replaceAll('QPID_', '')}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: _kSubtext,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _DetailCloseButton(onTap: () => Navigator.pop(context)),
                  ],
                ),
              ),
              const Divider(height: 1, color: _kBorder),

              // ── Scrollable body ──
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + bottomInset),
                  children: [
                    if (showRiskBanner) ...[
                      _riskBanner(),
                      const SizedBox(height: 16),
                    ],

                    // Quick stats
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: _kBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _kBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _StatPod(
                              icon: Icons.inventory_2_rounded,
                              label: 'Stock',
                              value: _formatQty(product.currentStock),
                              valueColor:
                                  product.currentStock == 0 ? _kDanger : _kInk,
                              chipLabel: product.stockStatusDisplay,
                              chipColor: product.stockStatusColor,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 46,
                            color: _kBorder,
                            margin: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          Expanded(
                            child: _StatPod(
                              icon: Icons.schedule_rounded,
                              label: 'Shelf life',
                              value: product.shelfLifeDisplay,
                              valueColor: product.shelfLifeColor,
                              valueFontSize: 12,
                              chipLabel: product.shelfLifeBandDisplay,
                              chipColor: product.shelfLifeBandColor,
                            ),
                          ),
                          if (product.lastMonthSales != null) ...[
                            Container(
                              width: 1,
                              height: 46,
                              color: _kBorder,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                            Expanded(
                              child: _StatPod(
                                icon: Icons.trending_up_rounded,
                                label: 'Last month',
                                value:
                                    '${_formatQty(product.lastMonthSales!)} ${product.unit}',
                                valueColor: _kInk,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    _detailSection(
                      Icons.info_outline_rounded,
                      'Basic Information',
                      [
                        _detailRow('Product Name', product.productName),
                        _detailRow('Display Name', product.displayName),
                        if ((product.tamilName ?? '').trim().isNotEmpty)
                          _detailRow('Tamil Name', product.tamilName!.trim()),
                        if ((product.aliasName ?? '').trim().isNotEmpty)
                          _detailRow('Alias Name', product.aliasName!.trim()),
                        if ((product.description ?? '').trim().isNotEmpty)
                          _detailRow(
                            'Description',
                            product.description!.trim(),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    _detailSection(Icons.category_rounded, 'Category & Unit', [
                      _detailRow('Category', product.categoryName),
                      _detailRow('Unit', product.unit),
                      _detailRow(
                        'Tolerance',
                        '${product.tolerancePercentage.toStringAsFixed(2)}%',
                      ),
                      _detailRow('Shelf Life', '${product.shelfLife} days'),
                    ]),
                    const SizedBox(height: 14),

                    _detailSection(
                      Icons.inventory_2_rounded,
                      'Stock & Shelf Life',
                      [
                        _detailRow(
                          'Current Stock',
                          _formatQty(product.currentStock),
                        ),
                        _detailRow(
                          'Stock Status',
                          product.stockStatusDisplay,
                          color: product.stockStatusColor,
                        ),
                        _detailRow(
                          'Remaining Days',
                          product.shelfLifeDisplay,
                          color: product.shelfLifeColor,
                        ),
                        if (product.shelfLifeEndDate != null)
                          _detailRow('End Date', product.shelfLifeEndDate!),
                        _detailRow(
                          'Shelf Life Band',
                          product.shelfLifeBandDisplay,
                          color: product.shelfLifeBandColor,
                        ),
                        _detailRow(
                          'Wastage Risk',
                          product.isWastageRisk ? 'Yes' : 'No',
                          color: product.isWastageRisk ? _kDanger : _kSuccess,
                        ),
                        if (product.lastMonthSales != null)
                          _detailRow(
                            'Last Month Sales',
                            product.lastMonthSales!.toStringAsFixed(3),
                          ),
                        if (product.latestPurchaseDate != null)
                          _detailRow(
                            'Latest Purchase',
                            _formatDate(product.latestPurchaseDate!),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if ((product.availableDays ?? '').trim().isNotEmpty ||
                        product.slots.isNotEmpty)
                      ..._availabilitySection(),

                    _detailSection(Icons.history_rounded, 'Timestamps', [
                      if (product.createdAt != null)
                        _detailRow('Created At', product.createdAt!),
                      if (product.updatedAt != null)
                        _detailRow('Last Updated', product.updatedAt!),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _riskBanner() => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: _kDanger.withOpacity(0.08),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _kDanger.withOpacity(0.2)),
    ),
    child: Row(
      children: [
        const Icon(Icons.warning_amber_rounded, size: 16, color: _kDanger),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            product.isWastageRisk
                ? 'Wastage risk — stock on hand past shelf life'
                : 'Shelf life has lapsed for this product',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: _kDanger,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _detailSection(IconData icon, String title, List<Widget> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 14, color: _kPrimary),
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _kPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: _kBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kBorder),
          ),
          child: Column(
            children: [
              for (int i = 0; i < rows.length; i++) ...[
                rows[i],
                if (i != rows.length - 1)
                  const Divider(
                    height: 1,
                    indent: 14,
                    endIndent: 14,
                    color: _kBorder,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _detailRow(String label, String value, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 4,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: _kSubtext,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 6,
          child: Text(
            value,
            textAlign: TextAlign.left,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: color ?? _kInk,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _availabilitySection() {
    const weekOrder = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final days =
        (product.availableDays ?? '')
            .split(',')
            .map((d) => d.trim())
            .where((d) => d.isNotEmpty)
            .toList()
          ..sort(
            (a, b) => weekOrder.indexOf(a).compareTo(weekOrder.indexOf(b)),
          );

    return [
      Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _kPrimary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.event_available_rounded,
              size: 14,
              color: _kPrimary,
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'Availability',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _kPrimary,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (days.isNotEmpty) ...[
              const Text(
                'Available Days',
                style: TextStyle(
                  fontSize: 11,
                  color: _kSubtext,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: days.map((d) => _dayChip(d)).toList(),
              ),
            ],
            if (days.isNotEmpty && product.slots.isNotEmpty)
              const SizedBox(height: 14),
            if (product.slots.isNotEmpty) ...[
              const Text(
                'Delivery Slots',
                style: TextStyle(
                  fontSize: 11,
                  color: _kSubtext,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: product.slots.map((s) => _slotChip(s)).toList(),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 14),
    ];
  }

  Widget _dayChip(String day) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: _kPrimary.withOpacity(0.08),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _kPrimary.withOpacity(0.2)),
    ),
    child: Text(
      day.length > 3 ? day.substring(0, 3) : day,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: _kPrimary,
      ),
    ),
  );

  Widget _slotChip(_Slot slot) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: _kInfo.withOpacity(0.08),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _kInfo.withOpacity(0.2)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.access_time_rounded, size: 11, color: _kInfo),
        const SizedBox(width: 4),
        Text(
          slot.name,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: _kInfo,
          ),
        ),
      ],
    ),
  );

  String _formatQty(double v) =>
      v.toStringAsFixed(v == v.truncateToDouble() ? 0 : 2);

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return DateFormat('d MMM yyyy').format(date);
    } catch (_) {
      return dateString;
    }
  }
}

class _DetailCloseButton extends StatelessWidget {
  final VoidCallback onTap;
  const _DetailCloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _kBg,
            shape: BoxShape.circle,
            border: Border.all(color: _kBorder),
          ),
          child: const Icon(Icons.close_rounded, size: 18, color: _kInk),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PURCHASE HISTORY SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _PurchaseHistorySheet extends StatefulWidget {
  final String productId;
  final String productName;
  final ApiService api;
  final String employeeId;
  final String sessionId;

  const _PurchaseHistorySheet({
    required this.productId,
    required this.productName,
    required this.api,
    required this.employeeId,
    required this.sessionId,
  });

  @override
  State<_PurchaseHistorySheet> createState() => _PurchaseHistorySheetState();
}

class _PurchaseHistorySheetState extends State<_PurchaseHistorySheet> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _records = [];
  int _totalQty = 0;
  double _totalAmount = 0;
  double _avgUnitPrice = 0;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await widget.api.callApi(
        requestTag: 'get_qs_purchase_price',
        vcon: {'qs_product_id': widget.productId, 'limit': 10},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final records = data['content']['records'] as List? ?? [];
        setState(() {
          _records = records.map((e) => Map<String, dynamic>.from(e)).toList();
          _loading = false;

          // Calculate summary
          _totalQty = 0;
          _totalAmount = 0;
          _avgUnitPrice = 0;
          for (final r in _records) {
            _totalQty += (r['bill_qty'] as num?)?.toInt() ?? 0;
            _totalAmount += (r['bill_price'] as num?)?.toDouble() ?? 0;
          }
          if (_records.isNotEmpty) {
            _avgUnitPrice =
                _records.fold<double>(
                  0,
                  (sum, r) =>
                      sum + ((r['unit_price'] as num?)?.toDouble() ?? 0),
                ) /
                _records.length;
          }
        });
      } else {
        setState(() {
          _error =
              data['content']?['message'] ?? 'Failed to load purchase history';
          _loading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'An error occurred: $e';
        _loading = false;
      });
    }
  }

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return DateFormat('d MMM yyyy').format(date);
    } catch (_) {
      return dateString;
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: _kWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              // Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _kBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Purchase History',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _kInk,
                            ),
                          ),
                          Text(
                            widget.productName,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _kSubtext,
                            ),
                          ),
                          if (!_loading && _records.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${_records.length} records',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _kSubtext,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _DetailCloseButton(onTap: () => Navigator.pop(context)),
                  ],
                ),
              ),

              // Summary cards
              if (!_loading && _records.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _kBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      _summaryItem('Total Qty', _totalQty.toString()),
                      _divider(),
                      _summaryItem(
                        'Total Amount',
                        '₹${_totalAmount.toStringAsFixed(2)}',
                      ),
                      _divider(),
                      _summaryItem(
                        'Avg Price',
                        '₹${_avgUnitPrice.toStringAsFixed(2)}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],

              // Records list
              Expanded(
                child:
                    _loading
                        ? const Center(
                          child: CircularProgressIndicator(color: _kPrimary),
                        )
                        : _error != null
                        ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                color: _kDanger,
                                fontSize: 13,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                        : _records.isEmpty
                        ? const Center(
                          child: Text(
                            'No purchase records found',
                            style: TextStyle(color: _kSubtext, fontSize: 13),
                          ),
                        )
                        : ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: _records.length,
                          itemBuilder: (_, i) {
                            final r = _records[i];
                            final isFirst = i == 0;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    isFirst
                                        ? _kPrimary.withOpacity(0.04)
                                        : _kBg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color:
                                      isFirst
                                          ? _kPrimary.withOpacity(0.2)
                                          : _kBorder,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    '${i + 1}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _kSubtext,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 2,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r['bill_id'] ?? '-',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight:
                                                isFirst
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                            color: isFirst ? _kPrimary : _kInk,
                                          ),
                                        ),
                                        if (isFirst)
                                          const Text(
                                            'Latest',
                                            style: TextStyle(
                                              fontSize: 9,
                                              color: _kPrimary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      _formatDate(r['bill_date'] ?? ''),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: _kSubtext,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      (r['bill_qty'] as num?)?.toStringAsFixed(
                                            2,
                                          ) ??
                                          '0',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      textAlign: TextAlign.end,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '₹${(r['bill_price'] as num?)?.toStringAsFixed(2) ?? '0'}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isFirst ? _kPrimary : _kInk,
                                      ),
                                      textAlign: TextAlign.end,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
              ),

              SizedBox(height: 12 + MediaQuery.of(context).padding.bottom),
            ],
          ),
        );
      },
    );
  }

  Widget _summaryItem(String label, String value) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _kInk,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );

  Widget _divider() => Container(width: 1, height: 30, color: _kBorder);
}

// ─────────────────────────────────────────────────────────────────────────────
// PRODUCT FORM SHEET  (Enhanced UI)
// ─────────────────────────────────────────────────────────────────────────────

// Extended design tokens for form sheet
const Color _kFormBg = Color(0xFFF8F9FC);
const Color _kFieldBg = Color(0xFFFFFFFF);
const Color _kSectionLabel = Color(0xFF9CA3AF);
const Color _kDivider = Color(0xFFF0F2F7);
const Color _kFocusRing = Color(0xFF2563EB);

class _ProductFormSheet extends StatefulWidget {
  final String title;
  final GlobalKey<FormState> formKey;
  final TextEditingController productNameController;
  final TextEditingController displayNameController;
  final TextEditingController tamilNameController;
  final TextEditingController aliasNameController;
  final TextEditingController descriptionController;
  final TextEditingController toleranceController;
  final TextEditingController shelfLifeController;
  final List<_Category> categories;
  final List<_Unit> units;
  final List<_Slot> slots;
  final String selectedCategoryId;
  final String selectedUnitId;
  final Map<String, bool> selectedDays;
  final Map<String, bool> selectedSlots;
  final String? formError;
  final bool isSubmitting;
  final Function(String, String) onCategorySelected;
  final Function(String, String) onUnitSelected;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  const _ProductFormSheet({
    required this.title,
    required this.formKey,
    required this.productNameController,
    required this.displayNameController,
    required this.tamilNameController,
    required this.aliasNameController,
    required this.descriptionController,
    required this.toleranceController,
    required this.shelfLifeController,
    required this.categories,
    required this.units,
    required this.slots,
    required this.selectedCategoryId,
    required this.selectedUnitId,
    required this.selectedDays,
    required this.selectedSlots,
    this.formError,
    required this.isSubmitting,
    required this.onCategorySelected,
    required this.onUnitSelected,
    required this.onSave,
    required this.onCancel,
  });

  @override
  State<_ProductFormSheet> createState() => _ProductFormSheetState();
}

class _ProductFormSheetState extends State<_ProductFormSheet>
    with TickerProviderStateMixin {
  final TextEditingController _categoryController = TextEditingController();
  final TextEditingController _unitController = TextEditingController();
  final GlobalKey _categoryKey = GlobalKey();
  final GlobalKey _unitKey = GlobalKey();
  OverlayEntry? _categoryOverlay;
  OverlayEntry? _unitOverlay;
  List<_Category> _filteredCategories = [];
  List<_Unit> _filteredUnits = [];

  // Step / section animation
  late final AnimationController _stepAnim;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;
  int _currentStep = 0; // 0 = Basic Info, 1 = Details, 2 = Schedule
  static const _steps = ['Basics', 'Details', 'Schedule'];
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();

    // Step animation
    _stepAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _fadeAnim = CurvedAnimation(parent: _stepAnim, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0.04, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _stepAnim, curve: Curves.easeOutCubic));
    _stepAnim.forward();

    // Set initial values
    final cat = widget.categories.firstWhere(
      (c) => c.id == widget.selectedCategoryId,
      orElse: () => _Category(id: '', name: ''),
    );
    _categoryController.text = cat.name;

    final unit = widget.units.firstWhere(
      (u) => u.id == widget.selectedUnitId,
      orElse: () => _Unit(id: '', name: ''),
    );
    _unitController.text = unit.name;
  }

  @override
  void dispose() {
    _categoryController.dispose();
    _unitController.dispose();
    _stepAnim.dispose();
    _scrollController.dispose();
    _removeCategoryOverlay();
    _removeUnitOverlay();
    super.dispose();
  }

  void _goToStep(int step) {
    if (step == _currentStep) return;
    _stepAnim.reset();
    setState(() => _currentStep = step);
    _stepAnim.forward();
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  void _onCategoryInput(String value) {
    if (value.isEmpty) {
      _filteredCategories = [];
      _removeCategoryOverlay();
      return;
    }
    _filteredCategories =
        widget.categories
            .where((c) => c.name.toLowerCase().contains(value.toLowerCase()))
            .toList();
    if (_filteredCategories.isEmpty) {
      _removeCategoryOverlay();
      return;
    }
    _showCategoryOverlay();
  }

  void _showCategoryOverlay() {
    _removeCategoryOverlay();
    final rb = _categoryKey.currentContext?.findRenderObject() as RenderBox?;
    if (rb == null) return;
    final offset = rb.localToGlobal(Offset.zero);
    final width = rb.size.width;

    _categoryOverlay = OverlayEntry(
      builder:
          (_) => Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: _removeCategoryOverlay,
                  behavior: HitTestBehavior.translucent,
                ),
              ),
              Positioned(
                left: offset.dx,
                top: offset.dy + 36,
                width: width,
                child: Material(
                  elevation: 8,
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: _filteredCategories.length,
                      itemBuilder:
                          (_, i) => ListTile(
                            title: Text(_filteredCategories[i].name),
                            onTap: () {
                              _categoryController.text =
                                  _filteredCategories[i].name;
                              widget.onCategorySelected(
                                _filteredCategories[i].id,
                                _filteredCategories[i].name,
                              );
                              _removeCategoryOverlay();
                              setState(() {});
                            },
                          ),
                    ),
                  ),
                ),
              ),
            ],
          ),
    );
    Overlay.of(context).insert(_categoryOverlay!);
  }

  void _removeCategoryOverlay() {
    _categoryOverlay?.remove();
    _categoryOverlay = null;
  }

  void _onUnitInput(String value) {
    if (value.isEmpty) {
      _filteredUnits = [];
      _removeUnitOverlay();
      return;
    }
    _filteredUnits =
        widget.units
            .where((u) => u.name.toLowerCase().contains(value.toLowerCase()))
            .toList();
    if (_filteredUnits.isEmpty) {
      _removeUnitOverlay();
      return;
    }
    _showUnitOverlay();
  }

  void _showUnitOverlay() {
    _removeUnitOverlay();
    final rb = _unitKey.currentContext?.findRenderObject() as RenderBox?;
    if (rb == null) return;
    final offset = rb.localToGlobal(Offset.zero);
    final width = rb.size.width;

    _unitOverlay = OverlayEntry(
      builder:
          (_) => Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: _removeUnitOverlay,
                  behavior: HitTestBehavior.translucent,
                ),
              ),
              Positioned(
                left: offset.dx,
                top: offset.dy + 36,
                width: width,
                child: Material(
                  elevation: 8,
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: _filteredUnits.length,
                      itemBuilder:
                          (_, i) => ListTile(
                            title: Text(_filteredUnits[i].name),
                            onTap: () {
                              _unitController.text = _filteredUnits[i].name;
                              widget.onUnitSelected(
                                _filteredUnits[i].id,
                                _filteredUnits[i].name,
                              );
                              _removeUnitOverlay();
                              setState(() {});
                            },
                          ),
                    ),
                  ),
                ),
              ),
            ],
          ),
    );
    Overlay.of(context).insert(_unitOverlay!);
  }

  void _removeUnitOverlay() {
    _unitOverlay?.remove();
    _unitOverlay = null;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Container(
      margin: EdgeInsets.only(left: 0, right: 0, top: mq.size.height * 0.06),
      decoration: const BoxDecoration(
        color: _kFormBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        child: Form(
          key: widget.formKey,
          child: Column(
            children: [
              // ── Drag Handle ──────────────────────────────────────────────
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

              // ── Header ──────────────────────────────────────────────────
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
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: _kInk,
                              letterSpacing: -0.5,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Fill in all required fields to continue',
                            style: TextStyle(
                              fontSize: 12,
                              color: _kSubtext,
                              fontWeight: FontWeight.w400,
                            ),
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
                          color: _kSubtext,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ── Step Tabs ────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF0F6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: List.generate(_steps.length, (i) {
                      final active = _currentStep == i;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => _goToStep(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            decoration: BoxDecoration(
                              color: active ? _kWhite : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                              boxShadow:
                                  active
                                      ? [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.07),
                                          blurRadius: 8,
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
                                  color: active ? _kInk : _kSubtext,
                                  letterSpacing: -0.2,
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

              const SizedBox(height: 14),

              // ── Step Progress Dots ────────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_steps.length, (i) {
                  final active = _currentStep == i;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: active ? 20 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: active ? _kPrimary : const Color(0xFFDDE1EA),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  );
                }),
              ),

              const SizedBox(height: 14),

              // ── Scrollable Form Body ──────────────────────────────────────
              Expanded(
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: SlideTransition(
                    position: _slideAnim,
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      child: _buildCurrentStep(),
                    ),
                  ),
                ),
              ),

              // ── Error Banner ─────────────────────────────────────────────
              if (widget.formError != null)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _kDanger.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _kDanger.withOpacity(0.2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: _kDanger,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.formError!,
                          style: const TextStyle(
                            color: _kDanger,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // ── Bottom Action Bar ─────────────────────────────────────────
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                decoration: const BoxDecoration(
                  color: _kFormBg,
                  border: Border(
                    top: BorderSide(color: Color(0xFFEBEDF4), width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    // Back / Cancel
                    if (_currentStep > 0)
                      Expanded(
                        child: _OutlineBtn(
                          label: 'Back',
                          icon: Icons.arrow_back_rounded,
                          onTap: () => _goToStep(_currentStep - 1),
                        ),
                      )
                    else
                      Expanded(
                        child: _OutlineBtn(
                          label: 'Cancel',
                          icon: Icons.close_rounded,
                          onTap: widget.onCancel,
                        ),
                      ),
                    const SizedBox(width: 12),
                    // Next / Save
                    Expanded(
                      flex: 2,
                      child:
                          _currentStep < _steps.length - 1
                              ? _PrimaryBtn(
                                label: 'Continue',
                                icon: Icons.arrow_forward_rounded,
                                isLoading: false,
                                onTap: () => _goToStep(_currentStep + 1),
                              )
                              : _PrimaryBtn(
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

  // ── Step Content Router ────────────────────────────────────────────────────
  Widget _buildCurrentStep() {
    switch (_currentStep) {
      case 0:
        return _buildBasicsStep();
      case 1:
        return _buildDetailsStep();
      case 2:
        return _buildScheduleStep();
      default:
        return const SizedBox.shrink();
    }
  }

  // ── STEP 0: Basics ─────────────────────────────────────────────────────────
  Widget _buildBasicsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Product Identity'),
        _fieldCard(
          children: [
            _styledField(
              controller: widget.productNameController,
              label: 'Product Name',
              hint: 'Enter internal product name',
              required: true,
              icon: Icons.inventory_2_outlined,
              validator:
                  (v) =>
                      v?.trim().isEmpty == true
                          ? 'Product name is required'
                          : null,
            ),
            _fieldDivider(),
            _styledField(
              controller: widget.displayNameController,
              label: 'Display Name',
              hint: 'Name shown to customers',
              required: true,
              icon: Icons.label_outline_rounded,
              validator:
                  (v) =>
                      v?.trim().isEmpty == true
                          ? 'Display name is required'
                          : null,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Additional Names'),
        _fieldCard(
          children: [
            _styledField(
              controller: widget.tamilNameController,
              label: 'Tamil Name',
              hint: 'தமிழ் பெயர்',
              icon: Icons.translate_rounded,
            ),
            _fieldDivider(),
            _styledField(
              controller: widget.aliasNameController,
              label: 'Alias / Short Name',
              hint: 'Optional alternate name',
              icon: Icons.short_text_rounded,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Classification'),
        _fieldCard(
          children: [
            SizedBox(
              key: _categoryKey,
              child: _styledField(
                controller: _categoryController,
                label: 'Category',
                hint: 'Search and select a category',
                required: true,
                icon: Icons.category_outlined,
                suffix: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: _kSubtext,
                ),
                onChanged: _onCategoryInput,
                validator: (v) {
                  if (v?.trim().isEmpty == true) return 'Required';
                  if (widget.selectedCategoryId.isEmpty)
                    return 'Select from list';
                  return null;
                },
              ),
            ),
            _fieldDivider(),
            SizedBox(
              key: _unitKey,
              child: _styledField(
                controller: _unitController,
                label: 'Unit of Measure',
                hint: 'Search and select a unit',
                required: true,
                icon: Icons.straighten_rounded,
                suffix: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: _kSubtext,
                ),
                onChanged: _onUnitInput,
                validator: (v) {
                  if (v?.trim().isEmpty == true) return 'Required';
                  if (widget.selectedUnitId.isEmpty) return 'Select from list';
                  return null;
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── STEP 1: Details ────────────────────────────────────────────────────────
  Widget _buildDetailsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Quality & Storage'),
        _fieldCard(
          children: [
            _styledField(
              controller: widget.toleranceController,
              label: 'Tolerance Percentage',
              hint: 'Between 0.00 – 5.00',
              required: true,
              icon: Icons.tune_rounded,
              suffix: const Text(
                '%',
                style: TextStyle(
                  fontSize: 14,
                  color: _kSubtext,
                  fontWeight: FontWeight.w600,
                ),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
              ],
              validator: (v) {
                final val = double.tryParse(v?.trim() ?? '');
                if (val == null) return 'Enter a valid number';
                if (val < 0 || val > 5) return 'Must be between 0.00 – 5.00';
                return null;
              },
            ),
            _fieldDivider(),
            _styledField(
              controller: widget.shelfLifeController,
              label: 'Shelf Life',
              hint: 'Number of days',
              required: true,
              icon: Icons.timer_outlined,
              suffix: const Text(
                'days',
                style: TextStyle(
                  fontSize: 13,
                  color: _kSubtext,
                  fontWeight: FontWeight.w500,
                ),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) {
                final val = int.tryParse(v?.trim() ?? '');
                if (val == null || val < 1)
                  return 'Minimum shelf life is 1 day';
                return null;
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        _sectionLabel('Description'),
        Container(
          decoration: BoxDecoration(
            color: _kFieldBg,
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
            controller: widget.descriptionController,
            maxLines: 4,
            style: const TextStyle(fontSize: 14, color: _kInk, height: 1.5),
            decoration: InputDecoration(
              hintText: 'Add notes, storage instructions, or details…',
              hintStyle: TextStyle(
                fontSize: 13,
                color: _kSubtext.withOpacity(0.7),
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
            ),
          ),
        ),
      ],
    );
  }

  // ── STEP 2: Schedule ────────────────────────────────────────────────────────
  Widget _buildScheduleStep() {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const dayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Available Days'),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _kFieldBg,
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
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(days.length, (i) {
              return StatefulBuilder(
                builder: (ctx, ssb) {
                  final selected = widget.selectedDays[days[i]] ?? false;
                  return GestureDetector(
                    onTap:
                        () => ssb(() {
                          widget.selectedDays[days[i]] = !selected;
                        }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 40,
                      height: 44,
                      decoration: BoxDecoration(
                        color: selected ? _kPrimary : const Color(0xFFF1F3F8),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow:
                            selected
                                ? [
                                  BoxShadow(
                                    color: _kPrimary.withOpacity(0.3),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                                : [],
                      ),
                      child: Center(
                        child: Text(
                          dayShort[i],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : _kSubtext,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            }),
          ),
        ),

        const SizedBox(height: 16),

        if (widget.slots.isNotEmpty) ...[
          _sectionLabel('Delivery Slots'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                widget.slots.map((slot) {
                  return StatefulBuilder(
                    builder: (ctx, ssb) {
                      final isSelected = widget.selectedSlots[slot.id] ?? false;
                      return GestureDetector(
                        onTap:
                            () => ssb(
                              () => widget.selectedSlots[slot.id] = !isSelected,
                            ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected ? _kPrimary : _kFieldBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color:
                                  isSelected
                                      ? _kPrimary
                                      : const Color(0xFFE8ECF4),
                              width: isSelected ? 1.5 : 1,
                            ),
                            boxShadow:
                                isSelected
                                    ? [
                                      BoxShadow(
                                        color: _kPrimary.withOpacity(0.25),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                    : [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.03),
                                        blurRadius: 4,
                                        offset: const Offset(0, 1),
                                      ),
                                    ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.access_time_rounded,
                                size: 15,
                                color: isSelected ? Colors.white : _kSubtext,
                              ),
                              const SizedBox(width: 6),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    slot.name,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: isSelected ? Colors.white : _kInk,
                                    ),
                                  ),
                                  Text(
                                    slot.displayTime,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color:
                                          isSelected
                                              ? Colors.white.withOpacity(0.75)
                                              : _kSubtext,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                }).toList(),
          ),
        ],
      ],
    );
  }

  // ── Field Helpers ──────────────────────────────────────────────────────────

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: _kSectionLabel,
        letterSpacing: 0.8,
      ),
    ),
  );

  Widget _fieldCard({required List<Widget> children}) => Container(
    decoration: BoxDecoration(
      color: _kFieldBg,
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

  Widget _fieldDivider() => Container(
    height: 1,
    margin: const EdgeInsets.only(left: 48),
    color: const Color(0xFFF0F2F7),
  );

  Widget _styledField({
    required TextEditingController controller,
    required String label,
    required String hint,
    bool required = false,
    required IconData icon,
    Widget? suffix,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
    void Function(String)? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      style: const TextStyle(
        fontSize: 14,
        color: _kInk,
        fontWeight: FontWeight.w500,
      ),
      validator: validator,
      decoration: InputDecoration(
        labelText: required ? '$label *' : label,
        labelStyle: const TextStyle(
          fontSize: 13,
          color: _kSubtext,
          fontWeight: FontWeight.w500,
        ),
        hintText: hint,
        hintStyle: TextStyle(fontSize: 13, color: _kSubtext.withOpacity(0.5)),
        prefixIcon: Icon(icon, size: 18, color: _kSubtext),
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
          borderSide: const BorderSide(color: _kFocusRing, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _kDanger, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _kDanger, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        filled: false,
        errorStyle: const TextStyle(fontSize: 11, height: 0.9),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPER WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _OutlineBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const _OutlineBtn({required this.label, required this.icon, this.onTap});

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
          Icon(icon, size: 16, color: _kSubtext),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _kInk,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PrimaryBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isLoading;
  final VoidCallback? onTap;

  const _PrimaryBtn({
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
        color: onTap == null ? _kGrayLight : null,
        borderRadius: BorderRadius.circular(14),
        boxShadow:
            onTap == null
                ? []
                : [
                  BoxShadow(
                    color: _kPrimary.withOpacity(0.35),
                    blurRadius: 12,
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
                      color: onTap == null ? _kSubtext : Colors.white,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    icon,
                    size: 16,
                    color: onTap == null ? _kSubtext : Colors.white,
                  ),
                ],
              ),
    ),
  );
}

class _ActiveChip extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;

  const _ActiveChip({required this.label, required this.onRemove});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
    decoration: BoxDecoration(
      color: _kPrimary.withOpacity(0.1),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _kPrimary.withOpacity(0.3)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: _kPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 4),
        GestureDetector(
          onTap: onRemove,
          child: const Icon(Icons.close_rounded, size: 14, color: _kPrimary),
        ),
      ],
    ),
  );
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _SummaryTile(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

class _ManageMenuItem extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ManageMenuItem({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11.5, color: _kSubtext),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _CategoryDropdownList extends StatelessWidget {
  final List<_Category> categories;
  final void Function(_Category) onSelect;

  const _CategoryDropdownList({
    required this.categories,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ListView.builder(
        padding: EdgeInsets.zero,
        itemCount: categories.length,
        itemBuilder:
            (_, i) => ListTile(
              title: Text(categories[i].name),
              onTap: () => onSelect(categories[i]),
            ),
      ),
    );
  }
}
