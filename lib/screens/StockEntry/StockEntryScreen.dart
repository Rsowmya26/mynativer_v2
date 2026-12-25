// lib/screens/StockEntry/StockEntryScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// MANUAL STOCK ENTRY SCREEN  –  REDESIGNED
//
// APIs used:
//   • get_product_category_list  → category autocomplete dropdown
//   • product_stock_list         → paginated product list (50/page)
//   • StockImageUpload.php       → multipart image upload
//   • update_manual_stock        → create stock entry (single or bulk)
//   • update_closing_stock       → update existing stock entry
//
// UX Improvements:
//   • Collapsed filter bar (search + filter icon) — expands on demand
//   • Only ONE row always visible: search field + filter toggle chip
//   • Summary bar is a slim pill row — barely 40 px
//   • Product cards are dense & scannable: ~90 px tall minimum
//   • Stock values shown as a horizontal mini scrollable strip
//   • Swipe-to-confirm for bulk save (avoids accidental taps)
//   • Color-coded card left accent strip (green=done, amber=pending, red=missing)
//   • Haptic feedback on save
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import '../../services/image_processor.dart';
import '../PreOrders/preorders_list_screen.dart'
    show PreOrderCustomerGroup, PreOrderProductGroup;
import '../PreOrders/preorder_customer_detail_screen.dart';

// ─── Design Tokens ─────────────────────────────────────────────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kCard = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB); // blue-600
const Color _kSuccess = Color(0xFF16A34A); // green-600
const Color _kDanger = Color(0xFFDC2626); // red-600
const Color _kWarning = Color(0xFFD97706); // amber-600
const Color _kInfo = Color(0xFF0891B2); // cyan-600
const Color _kAccentBg = Color(0xFFEFF6FF); // blue-50

const double _kRadius = 14.0;
const double _kCardRadius = 16.0;

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS  (unchanged from original)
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

double _numVal(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final s = v.toString().replaceAll(',', '').trim();
  return double.tryParse(s) ?? 0;
}

/// A purchase_requirement row raised but not yet approved (is_approved = 0).
/// Mirrors `pending_purchase_requirements` from product_stock_list.
class _PendingPurchaseRequirement {
  final String purReqId;
  final double requiredQty;
  final String purchaseDate;
  final String raisedById;
  final String raisedByName;
  final String raisedAt;
  final String status;

  const _PendingPurchaseRequirement({
    required this.purReqId,
    required this.requiredQty,
    required this.purchaseDate,
    required this.raisedById,
    required this.raisedByName,
    required this.raisedAt,
    required this.status,
  });

  factory _PendingPurchaseRequirement.fromJson(Map<String, dynamic> j) =>
      _PendingPurchaseRequirement(
        purReqId: j['pur_req_id']?.toString() ?? '',
        requiredQty: _numVal(j['required_qty']),
        purchaseDate: j['purchase_date']?.toString() ?? '',
        raisedById: j['raised_by_id']?.toString() ?? '',
        raisedByName: j['raised_by_name']?.toString() ?? '',
        raisedAt: j['raised_at']?.toString() ?? '',
        status: j['status']?.toString() ?? 'Pending',
      );
}

class _Product {
  final String productId;
  final String productName;
  final String displayName;
  final String tamilName;
  final String description;
  final double tolerancePercentage;
  final String unit;
  final String categoryId;
  final String categoryName;
  final String? stockId;
  final double liveOpeningStock;
  final double todayPurchase;
  final double todaySales;
  final double todayWastage;
  final double todayClaimedWastage;
  final double liveClosingStock;
  final double? currentDayClosingStock;
  final String? currentDayClosingStockImage;
  final bool hasTodayManualEntry;
  final bool hasLast3DaysEntry;
  final bool hasLast4DaysEntry;
  final bool hasLast5DaysEntry;
  final bool hasLast3DaysTransactions;
  final DateTime? createdAt;
  final DateTime? currentDayClosingCreatedAt;

  // manual_stock nested extras
  final double manualOpeningStock;
  final String closingStockStatus; // e.g. "Image Missing"

  // yesterday activity + variance
  final double yesterdayPurchase;
  final double yesterdaySales;
  final double? closingVariance;
  final bool? isPerfectMatch;

  // Stock status & shelf life fields
  final String stockCurrentStatus; // in_stock, low_stock, out_of_stock
  final double lastMonthSales;
  final int? shelfLifeDays;
  final String? shelfLifeEndDate;
  final int? remainingShelfLife;
  final double? shelfLifeConsumedPct;
  final bool isShelfLifeExpired;
  final String shelfLifeBand; // Fresh, Warning, Urgency, Shelf Life Lapsed
  final String filterMatchReason;

  // Purchase suggestions
  final double suggestedMinQty;
  final double suggestedAvgQty;

  // Preorder linkage
  final int preorderCountTotal;
  final int approvedCount;

  // Purchase requirements raised but not yet approved
  final List<_PendingPurchaseRequirement> pendingPurchaseRequirements;
  final int pendingPurchaseRequirementCount;
  final double pendingPurchaseRequirementQty;
  final bool hasPendingPurchaseRequirement;

  _Product({
    required this.productId,
    required this.productName,
    this.displayName = '',
    this.tamilName = '',
    this.description = '',
    this.tolerancePercentage = 0,
    this.unit = '',
    required this.categoryId,
    required this.categoryName,
    this.stockId,
    required this.liveOpeningStock,
    required this.todayPurchase,
    required this.todaySales,
    required this.todayWastage,
    required this.todayClaimedWastage,
    required this.liveClosingStock,
    this.currentDayClosingStock,
    this.currentDayClosingStockImage,
    required this.hasTodayManualEntry,
    required this.hasLast3DaysEntry,
    required this.hasLast4DaysEntry,
    required this.hasLast5DaysEntry,
    this.hasLast3DaysTransactions = false,
    this.createdAt,
    this.currentDayClosingCreatedAt,
    this.manualOpeningStock = 0,
    this.closingStockStatus = '',
    this.yesterdayPurchase = 0,
    this.yesterdaySales = 0,
    this.closingVariance,
    this.isPerfectMatch,
    this.stockCurrentStatus = 'in_stock',
    this.lastMonthSales = 0,
    this.shelfLifeDays,
    this.shelfLifeEndDate,
    this.remainingShelfLife,
    this.shelfLifeConsumedPct,
    this.isShelfLifeExpired = false,
    this.shelfLifeBand = '',
    this.filterMatchReason = '',
    this.suggestedMinQty = 0,
    this.suggestedAvgQty = 0,
    this.preorderCountTotal = 0,
    this.approvedCount = 0,
    this.pendingPurchaseRequirements = const [],
    this.pendingPurchaseRequirementCount = 0,
    this.pendingPurchaseRequirementQty = 0,
    this.hasPendingPurchaseRequirement = false,
  });

  factory _Product.fromJson(Map<String, dynamic> j) {
    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      try {
        return DateTime.parse(v.toString());
      } catch (_) {
        return null;
      }
    }

    double d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool b(dynamic v) => v == true || v == 1 || v == '1';

    // manual_stock is a nested object in the API response
    final ms = j['manual_stock'] as Map<String, dynamic>? ?? {};

    // stock_id lives inside manual_stock, not at top level
    final stockId = ms['stock_id']?.toString();

    // created_at is inside manual_stock
    final createdAt = parseDate(ms['created_at']);

    return _Product(
      productId: j['product_id']?.toString() ?? '',
      productName: j['product_name'] ?? '',
      displayName: j['display_name']?.toString() ?? '',
      tamilName: j['tamil_name']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      tolerancePercentage: d(j['tolerance_percentage']),
      unit: j['unit']?.toString() ?? '',
      categoryId: j['category_id']?.toString() ?? '',
      categoryName: j['category_name'] ?? '',
      stockId: stockId,
      liveOpeningStock: d(j['live_opening_stock']),
      todayPurchase: d(j['today_purchase']),
      todaySales: d(j['today_sales']),
      todayWastage: d(j['today_wastage']),
      todayClaimedWastage: d(j['today_claimed_wastage']),
      liveClosingStock: d(j['live_closing_stock']),
      currentDayClosingStock:
          j['current_day_closing_stock'] != null
              ? d(j['current_day_closing_stock'])
              : null,
      currentDayClosingStockImage:
          j['current_day_closing_stock_image']?.toString(),
      hasTodayManualEntry: b(j['has_today_manual_entry']),
      hasLast3DaysEntry: b(j['has_last_3_days_entry']),
      hasLast4DaysEntry: b(j['has_last_4_days_entry']),
      hasLast5DaysEntry: b(j['has_last_5_days_entry']),
      hasLast3DaysTransactions: b(j['has_last_3_days_transactions']),
      createdAt: createdAt,
      currentDayClosingCreatedAt: parseDate(
        j['current_day_closing_created_at'],
      ),
      manualOpeningStock: d(ms['opening_stock']),
      closingStockStatus: ms['closing_stock_status']?.toString() ?? '',
      yesterdayPurchase: d(j['yesterday_purchase']),
      yesterdaySales: d(j['yesterday_sales']),
      closingVariance:
          j['closing_variance'] != null ? d(j['closing_variance']) : null,
      isPerfectMatch:
          j['is_perfect_match'] == null ? null : b(j['is_perfect_match']),
      stockCurrentStatus: j['stock_current_status']?.toString() ?? 'in_stock',
      lastMonthSales: d(j['last_month_sales']),
      shelfLifeDays:
          j['shelf_life_days'] != null
              ? int.tryParse(j['shelf_life_days'].toString())
              : null,
      shelfLifeEndDate: j['shelf_life_end_date']?.toString(),
      remainingShelfLife:
          j['remaining_shelf_life'] != null
              ? int.tryParse(j['remaining_shelf_life'].toString())
              : null,
      shelfLifeConsumedPct:
          j['shelf_life_consumed_pct'] != null
              ? double.tryParse(j['shelf_life_consumed_pct'].toString())
              : null,
      isShelfLifeExpired: b(j['is_shelf_life_expired']),
      shelfLifeBand: j['shelf_life_band']?.toString() ?? '',
      filterMatchReason: j['filter_match_reason']?.toString() ?? '',
      suggestedMinQty: d(j['suggested_min_qty']),
      suggestedAvgQty: d(j['suggested_avg_qty']),
      preorderCountTotal:
          int.tryParse(j['preorder_count_total']?.toString() ?? '0') ?? 0,
      approvedCount: int.tryParse(j['approved_count']?.toString() ?? '0') ?? 0,
      pendingPurchaseRequirements:
          (j['pending_purchase_requirements'] as List? ?? [])
              .whereType<Map>()
              .map(
                (e) => _PendingPurchaseRequirement.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList(),
      pendingPurchaseRequirementCount:
          int.tryParse(
            j['pending_purchase_requirement_count']?.toString() ?? '0',
          ) ??
          0,
      pendingPurchaseRequirementQty: d(j['pending_purchase_requirement_qty']),
      hasPendingPurchaseRequirement: b(j['has_pending_purchase_requirement']),
    );
  }

  /// True when the product's displayed "Closing" stock (live closing stock)
  /// is 0. For these products the closing-stock field defaults to "0" and the
  /// image is optional (as long as the entered value stays 0).
  bool get isZeroClosing => liveClosingStock == 0;

  bool get isUpdateDisabled {
    if (!hasTodayManualEntry) return false;
    final sixHoursAgo = DateTime.now().subtract(const Duration(hours: 6));
    if (createdAt != null && createdAt!.isBefore(sixHoursAgo)) return true;
    if (currentDayClosingCreatedAt != null &&
        currentDayClosingCreatedAt!.isBefore(sixHoursAgo))
      return true;
    return false;
  }
}

class _Pagination {
  final int currentPage;
  final int totalPages;
  final int totalCount;
  _Pagination({
    required this.currentPage,
    required this.totalPages,
    required this.totalCount,
  });
  factory _Pagination.fromJson(Map<String, dynamic> j) => _Pagination(
    currentPage: int.tryParse(j['current_page']?.toString() ?? '1') ?? 1,
    totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
    // API returns total_records (not total_count)
    totalCount:
        int.tryParse(
          (j['total_records'] ?? j['total_count'])?.toString() ?? '0',
        ) ??
        0,
  );
}

class _ProductState {
  final TextEditingController closingStockCtrl;
  String? uploadedImageName;
  File? pickedImageFile;
  bool isSaving = false;
  String? statusMessage;
  bool statusIsError = false;
  // True once the user picks a NEW image during an update session.
  // Reset to false after every successful save/reload.
  bool hasNewImageForUpdate = false;

  _ProductState({String initialValue = ''})
    : closingStockCtrl = TextEditingController(text: initialValue);

  void dispose() => closingStockCtrl.dispose();
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class StockEntryScreen extends StatefulWidget {
  const StockEntryScreen({super.key});
  @override
  State<StockEntryScreen> createState() => _StockEntryScreenState();
}

class _StockEntryScreenState extends State<StockEntryScreen>
    with SingleTickerProviderStateMixin, PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'PhysicalStockEntry';
  final _api = ApiService();

  // Filter state
  final _searchCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  String _stockType = 'all';
  String _selectedCatId = '';
  String _selectedCatName = '';
  bool _filtersExpanded = false;
  List<String> _stockStatusFilter = []; // in_stock, low_stock, out_of_stock
  List<String> _shelfLifeFilter =
      []; // fresh, warning, urgency, shelf_life_lapsed

  // Sort state
  String _sortBy = 'product_name'; // default field
  String _sortOrder = 'asc'; // asc | desc

  // Category autocomplete
  List<_Category> _allCategories = [];
  List<_Category> _filteredCategories = [];
  final _catFieldKey = GlobalKey();
  OverlayEntry? _catOverlay;

  // Products
  List<_Product> _products = [];
  bool _loadingProducts = false;
  bool _refreshing = false;
  String? _loadError;
  bool _isSavingWithOverlay = false;

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalCount = 0;
  static const int _perPage = 50;

  // Per-product mutable state
  final Map<String, _ProductState> _productStates = {};

  // Summary
  int get _totalProducts => _totalCount;
  int get _checkedProducts =>
      _products.where((p) => p.hasTodayManualEntry).length;
  int get _balanceProducts => _totalProducts - _checkedProducts;

  // Employee profile (for update_closing_stock payload)
  String _employeeId = '';
  String _employeeName = '';

  // Image picker
  final _picker = ImagePicker();

  // Filter expand animation
  late AnimationController _filterAnim;
  late Animation<double> _filterHeight;

  @override
  void initState() {
    super.initState();
    _filterAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _filterHeight = CurvedAnimation(
      parent: _filterAnim,
      curve: Curves.easeOutCubic,
    );
    _fetchCategories();
    _loadProducts();
    _loadEmployeeProfile();
    _runSilentStockCalculation(); // fire-and-forget, no UI/loading indicator
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _categoryCtrl.dispose();
    _filterAnim.dispose();
    _removeCatOverlay();
    for (final s in _productStates.values) s.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Employee profile
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _loadEmployeeProfile() async {
    try {
      final profile = await _api.getEmployeeProfile();
      if (mounted) {
        setState(() {
          _employeeId = profile['employee_id'] ?? '';
          _employeeName = profile['name'] ?? '';
        });
      }
    } catch (_) {}
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SILENT background calls (fire on page open, no UI, no error surfaced)
  //   1) stock_calculation  → recalculates stock via the normal API pipeline
  //   2) UpdateLiveOpeningStock.php → refresh live opening stock for today
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _runSilentStockCalculation() async {
    try {
      // 1) silent call through the normal request pipeline
      await _api.callApi(requestTag: 'stock_calculation', vcon: {});
    } catch (_) {
      // swallow errors — this call must never affect the visible UI
    }

    try {
      // 2) silent call to refresh live opening stock for today's date
      final today = DateTime.now();
      final calcDate =
          '${today.year.toString().padLeft(4, '0')}-'
          '${today.month.toString().padLeft(2, '0')}-'
          '${today.day.toString().padLeft(2, '0')}';
      final uri = Uri.parse(
        'https://ni.nativer.in/hc/spotcat/api/DBManagement/UpdateLiveOpeningStock.php'
        '?calculation_date=$calcDate',
      );
      await http.get(uri);
    } catch (_) {
      // swallow errors — this call must never affect the visible UI
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: fetch categories
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _fetchCategories() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: {},
      );
      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['product_category'] as List? ?? [];
        if (mounted) {
          setState(
            () =>
                _allCategories =
                    list.map((e) => _Category.fromJson(e)).toList(),
          );
        }
      }
    } catch (_) {}
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API: load products
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _loadProducts({bool silent = false}) async {
    if (!mounted) return;
    setState(() {
      if (silent) {
        _refreshing = true;
      } else {
        _loadingProducts = true;
      }
      _loadError = null;
    });
    try {
      final data = await _api.callApi(
        requestTag: 'product_stock_list',
        vcon: {
          'stock_type': _stockType,
          'page': _currentPage,
          'per_page': _perPage,
          'search_term': _searchCtrl.text.trim(),
          'search_field': 'all',
          'category_id': _selectedCatId.isNotEmpty ? _selectedCatId : null,
          if (_stockStatusFilter.isNotEmpty)
            'stock_status_filter': _stockStatusFilter,
          if (_shelfLifeFilter.isNotEmpty)
            'shelf_life_filter': _shelfLifeFilter,
          'sort_by': _sortBy,
          'sort_order': _sortOrder,
        },
      );
      if (data['content'] == null) throw Exception('Invalid response');

      final pagination = data['content']['pagination'];
      if (pagination != null) {
        final p = _Pagination.fromJson(pagination);
        _currentPage = p.currentPage;
        _totalPages = p.totalPages;
        _totalCount = p.totalCount;
      }

      List<_Product> products = [];
      if (data['content']['products'] != null) {
        products =
            (data['content']['products'] as List)
                .map((e) => _Product.fromJson(e))
                .toList();
      } else if (data['content']['categories'] != null) {
        for (final cat in data['content']['categories'] as List) {
          if (cat['products'] is List) {
            for (final p in cat['products'] as List) {
              p['category_name'] = cat['category_name'];
              p['category_id'] = cat['category_id'];
              products.add(_Product.fromJson(p));
            }
          }
        }
      }

      for (final p in products) {
        if (!_productStates.containsKey(p.productId)) {
          final cs = p.currentDayClosingStock;
          // Closing stock 0 → default the text field to "0" for this product.
          final initialVal =
              (cs != null && cs != 0.0)
                  ? cs.toStringAsFixed(cs == cs.truncateToDouble() ? 0 : 2)
                  : (p.isZeroClosing ? '0' : '');
          _productStates[p.productId] = _ProductState(initialValue: initialVal);
        } else {
          // Product already has a state — sync with freshly fetched server data.
          final ps = _productStates[p.productId]!;
          // Sync the uploaded image name from the server so the next Update
          // call always sends the correct image (fixes missing image on update).
          if (p.currentDayClosingStockImage != null &&
              p.currentDayClosingStockImage!.isNotEmpty) {
            ps.uploadedImageName = p.currentDayClosingStockImage;
          }
          // Clear only the local picked file (no longer needed after upload).
          ps.pickedImageFile = null;
          // Reset update-image flag so the prompt shows fresh on next edit.
          ps.hasNewImageForUpdate = false;
          // Sync the closing stock text field with the latest server value.
          final cs = p.currentDayClosingStock;
          if (cs != null && cs != 0.0) {
            ps.closingStockCtrl.text = cs.toStringAsFixed(
              cs == cs.truncateToDouble() ? 0 : 2,
            );
          } else if (p.isZeroClosing &&
              ps.closingStockCtrl.text.trim().isEmpty) {
            // Zero live-closing product with an empty field → default "0".
            ps.closingStockCtrl.text = '0';
          }
        }
      }

      if (mounted)
        setState(() {
          _products = products;
          _loadingProducts = false;
          _refreshing = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _loadError = e.toString();
          _loadingProducts = false;
          _refreshing = false;
        });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // API helpers
  // ─────────────────────────────────────────────────────────────────────────
  Future<String?> _uploadImage(File file, String productId) async {
    try {
      // Get GPS location before processing
      final location = await ImageProcessor.getCurrentLocation();
      final timestamp = ImageProcessor.formatTimestamp(DateTime.now());

      // Run smartProcess — exact port of ImageResizer.smartProcess() in imageResizer.js
      // • Resize if largest dimension > 1080px
      // • White background (handles transparent PNGs)
      // • Staff badge: bottom-left 250×80 box with name/id/time/location
      // • JPEG quality 70
      final result = await ImageProcessor.smartProcess(
        file: file,
        productId: productId,
        staff: StaffDetails(
          employeeId: _employeeId,
          employeeName: _employeeName,
          timestamp: timestamp,
          location: location,
        ),
      );

      debugPrint(
        '[ImageProcessor] actions=${result.actions} '
        '${result.originalSize ~/ 1024}KB → ${result.outputSize ~/ 1024}KB',
      );

      return await _api.uploadStockImage(
        result.bytes,
        result.suggestedFileName,
      );
    } catch (e) {
      debugPrint('Image upload error: $e');
      rethrow;
    }
  }

  Future<bool> _createStockEntry(_Product p, double cs, String img) async {
    final data = await _api.callApi(
      requestTag: 'update_manual_stock',
      vcon: {
        'bulk_data': [
          {
            'category_id': p.categoryId,
            'category_name': p.categoryName,
            'product_id': p.productId,
            'product_name': p.productName,
            'closing_stock': cs,
            'today_sales': 0,
            'closing_stock_image_name': img,
          },
        ],
      },
    );
    return data['content'] != null && data['content']['error'] != true;
  }

  Future<bool> _updateStockEntry(
    String stockId,
    String productId,
    double cs,
    String img,
  ) async {
    // Always read fresh from SharedPreferences — avoids race condition
    // if _loadEmployeeProfile() hasn't completed yet when user taps Update.
    final auth = await _api.getAuthContext();
    final empId = auth['employee_id'] ?? '';
    final empName =
        _employeeName.isNotEmpty
            ? _employeeName
            : (await _api.getEmployeeProfile())['name'] ?? '';

    final data = await _api.callApi(
      requestTag: 'update_closing_stock',
      vcon: {
        'stock_id': stockId,
        'closing_stock': cs,
        'updated_by_id': empId,
        'updated_by_name': empName,
        'source': 'crista',
        if (img.isNotEmpty) 'closing_stock_image_name': img,
      },
    );
    return data['content'] != null && data['content']['error'] != true;
  }

  Future<void> _saveProduct(
    _Product product, {
    bool skipImagePrompt = false,
  }) async {
    final ps = _productStates[product.productId]!;
    final cs = double.tryParse(ps.closingStockCtrl.text.trim());
    if (cs == null) {
      setState(() {
        ps.statusMessage = 'Enter cs';
        ps.statusIsError = true;
      });
      return;
    }
    final isCreate = !product.hasTodayManualEntry;

    // Image is optional only when the product's current-day closing stock is 0
    // AND the value being saved is also 0.
    final imageOptional = product.isZeroClosing && cs == 0;

    // ── CREATE: image is mandatory (unless closing stock is 0) ──────────────
    if (isCreate && !imageOptional && ps.uploadedImageName == null) {
      setState(() {
        ps.statusMessage = 'Upload image first';
        ps.statusIsError = true;
      });
      return;
    }

    // ── UPDATE: new image is compulsory ───────────────────────────────────
    if (!isCreate &&
        !imageOptional &&
        !skipImagePrompt &&
        !ps.hasNewImageForUpdate) {
      setState(() {
        ps.statusMessage = 'Upload a new image to update';
        ps.statusIsError = true;
      });
      return;
    }

    // ── Show loading overlay BEFORE starting the save ─────────────────────
    if (mounted) {
      _showSavingOverlay();
    }

    // ── Perform the actual save ────────────────────────────────────────────
    setState(() {
      ps.isSaving = true;
      ps.statusMessage = null;
      _isSavingWithOverlay = true;
    });

    try {
      bool ok;
      if (isCreate) {
        ok = await _createStockEntry(product, cs, ps.uploadedImageName ?? '');
      } else {
        ok = await _updateStockEntry(
          product.stockId ?? '',
          product.productId,
          cs,
          (ps.uploadedImageName != null && ps.uploadedImageName!.isNotEmpty
              ? ps.uploadedImageName!
              : (product.currentDayClosingStockImage ?? '')),
        );
      }

      if (mounted) {
        if (ok) {
          HapticFeedback.lightImpact();
          setState(() {
            ps.isSaving = false;
            ps.hasNewImageForUpdate = false;
            ps.statusMessage = isCreate ? 'Saved ✓' : 'Updated ✓';
            ps.statusIsError = false;
          });

          // ✅ Refresh products while the overlay is still showing
          await _loadProducts(silent: true);
        } else {
          setState(() {
            ps.isSaving = false;
            ps.statusMessage = 'Save failed';
            ps.statusIsError = true;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          ps.isSaving = false;
          ps.statusMessage = 'Error: $e';
          ps.statusIsError = true;
        });
      }
    } finally {
      // ✅ ALWAYS close the overlay
      if (mounted) {
        Navigator.pop(context); // Close the loading dialog
        setState(() {
          _isSavingWithOverlay = false;
        });
      }
    }
  }

  Future<void> _pickAndUploadImageForUpdate(_Product product) async {
    final ps = _productStates[product.productId]!;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ImageSourceSheet(),
    );
    if (source == null) return;

    final picked = await _picker.pickImage(source: source);
    if (picked == null) return;

    final file = File(picked.path);
    setState(() {
      ps.pickedImageFile = file;
      ps.uploadedImageName = null;
      ps.statusMessage = 'Processing & uploading…';
      ps.statusIsError = false;
    });
    try {
      final name = await _uploadImage(file, product.productId);
      if (mounted) {
        setState(() {
          ps.uploadedImageName = name;
          ps.hasNewImageForUpdate = true;
          ps.statusMessage = 'Image ready ✓';
          ps.statusIsError = false;
        });
        // Now save immediately — skip the image prompt since we just uploaded
        await _saveProduct(product, skipImagePrompt: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          ps.statusMessage = 'Upload failed';
          ps.statusIsError = true;
          ps.pickedImageFile = null;
        });
      }
    }
  }

  Future<void> _pickAndUploadImage(_Product product) async {
    final ps = _productStates[product.productId]!;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ImageSourceSheet(),
    );
    if (source == null) return;

    final picked = await _picker.pickImage(source: source);
    if (picked == null) return;

    final file = File(picked.path);
    setState(() {
      ps.pickedImageFile = file;
      ps.uploadedImageName = null;
      ps.statusMessage = 'Processing & uploading…';
      ps.statusIsError = false;
    });
    try {
      final name = await _uploadImage(file, product.productId);
      if (mounted) {
        setState(() {
          ps.uploadedImageName = name;
          ps.hasNewImageForUpdate = true;
          ps.statusMessage = 'Image ready ✓';
          ps.statusIsError = false;
        });
        // Auto-save: stock value already typed → save immediately
        if (ps.closingStockCtrl.text.trim().isNotEmpty) {
          await _saveProduct(product, skipImagePrompt: true);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          ps.statusMessage = 'Upload failed';
          ps.statusIsError = true;
          ps.pickedImageFile = null;
        });
      }
    }
  }

  // Fix the _onCategoryInput method - change this:
  void _onCategoryInput(String val) {
    if (val.isEmpty) {
      _selectedCatId = '';
      _removeCatOverlay();
      _currentPage = 1;
      _loadProducts();
      return;
    }
    _filteredCategories =
        _allCategories
            .where((c) => c.name.toLowerCase().contains(val.toLowerCase()))
            .toList();
    if (_filteredCategories.isEmpty) {
      _removeCatOverlay();
      return;
    }
    _showCatOverlay();
  }

  // And update the _showCatOverlay method:
  void _showCatOverlay() {
    _removeCatOverlay();

    // Get exact position and size of the category text field
    final rb = _catFieldKey.currentContext?.findRenderObject() as RenderBox?;
    if (rb == null) return;
    final offset = rb.localToGlobal(Offset.zero);
    final fieldWidth = rb.size.width;
    final fieldHeight = rb.size.height;

    _catOverlay = OverlayEntry(
      builder:
          (_) => Stack(
            children: [
              // Transparent barrier to dismiss on outside tap
              Positioned.fill(
                child: GestureDetector(
                  onTap: _removeCatOverlay,
                  behavior: HitTestBehavior.translucent,
                ),
              ),
              // Dropdown positioned exactly below the field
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
                    child: _CategoryDropdown(
                      categories: _filteredCategories,
                      onSelect: (cat) {
                        _categoryCtrl.text = cat.name;
                        _selectedCatId = cat.id;
                        _selectedCatName = cat.name;
                        _removeCatOverlay();
                        _currentPage = 1;
                        _loadProducts();
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
    );
    Overlay.of(context).insert(_catOverlay!);
  }

  void _removeCatOverlay() {
    _catOverlay?.remove();
    _catOverlay = null;
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: isError ? _kDanger : _kSuccess,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _showSavingOverlay() {
    showDialog(
      context: context,
      barrierDismissible: false, // User CANNOT tap outside to close
      builder:
          (context) => WillPopScope(
            onWillPop: () async => false, // User CANNOT press back button
            child: Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: _kWhite,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 48,
                      height: 48,
                      child: CircularProgressIndicator(
                        color: _kPrimary,
                        strokeWidth: 3,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Saving stock entry...',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _kInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Please wait while we save and refresh',
                      style: TextStyle(fontSize: 13, color: _kSubtext),
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  void _toggleFilters() {
    setState(() => _filtersExpanded = !_filtersExpanded);
    if (_filtersExpanded) {
      _filterAnim.forward();
    } else {
      _filterAnim.reverse();
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Category → icon for the small product avatar (mirrors the mapping used
  // in requirement_analysis_screen.dart / the collection ledger rows).
  // ─────────────────────────────────────────────────────────────────────────
  static IconData _categoryIcon(String categoryName) {
    final c = categoryName.toLowerCase();
    if (c.contains('milk')) return Icons.local_drink_rounded;
    if (c.contains('dairy')) return Icons.icecream_rounded;
    if (c.contains('veg') || c.contains('green')) return Icons.grass_rounded;
    if (c.contains('fruit')) return Icons.apple_rounded;
    if (c.contains('non veg') ||
        c.contains('meat') ||
        c.contains('chicken') ||
        c.contains('mutton')) {
      return Icons.kebab_dining_rounded;
    }
    if (c.contains('rice') || c.contains('millet')) {
      return Icons.rice_bowl_rounded;
    }
    if (c.contains('pulse') || c.contains('spice')) {
      return Icons.scatter_plot_rounded;
    }
    if (c.contains('oil')) return Icons.water_drop_rounded;
    if (c.contains('nut')) return Icons.eco_rounded;
    if (c.contains('flour')) return Icons.bakery_dining_rounded;
    if (c.contains('chocolate')) return Icons.cake_rounded;
    if (c.contains('instant')) return Icons.ramen_dining_rounded;
    if (c.contains('package') || c.contains('essential')) {
      return Icons.card_giftcard_rounded;
    }
    if (c.contains('homemade')) return Icons.dinner_dining_rounded;
    if (c.contains('batter')) return Icons.blender_rounded;
    if (c.contains('feed')) return Icons.pets_rounded;
    return Icons.inventory_2_rounded;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Navigate to the Preorders detail screen for this product — same
  // `get_preorder` request/response handling as requirement_analysis_screen.
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _openProductPreorders(_Product product) async {
    HapticFeedback.selectionClick();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final res = await _api.callApi(
        requestTag: 'get_preorder',
        vcon: {'product_id': product.productId, 'page': 1, 'per_page': 200},
        requireAuth: true,
      );

      if (!mounted) return;
      Navigator.pop(context); // close loading dialog

      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Failed to load preorders',
          isError: true,
        );
        return;
      }

      final rawUsers = content['users'] as List? ?? [];
      final customers =
          rawUsers
              .whereType<Map>()
              .map(
                (e) => PreOrderCustomerGroup.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList();

      final productGroup = PreOrderProductGroup.fromUserGroups(
        productId: product.productId,
        productName: product.productName,
        productCategoryName: product.categoryName,
        customers: customers,
      );

      if (productGroup.allItems.isEmpty) {
        _showSnack('No preorders found for this product');
        return;
      }

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder:
              (_) => PreOrderCustomerDetailScreen(productGroup: productGroup),
        ),
      ).then((_) => _loadProducts(silent: true));
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Raise Purchase Requirement bottom sheet — same `create_purchase_requirement`
  // request/response handling as requirement_analysis_screen.dart, locked to
  // the product that was tapped (no product picker needed here).
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _showRaisePurchaseSheet(
    BuildContext context, {
    required _Product product,
  }) async {
    HapticFeedback.lightImpact();

    final qtyCtrl = TextEditingController(
      text:
          product.suggestedAvgQty > 0
              ? product.suggestedAvgQty.toStringAsFixed(1)
              : '',
    );
    final notesCtrl = TextEditingController();

    final tomorrow = DateTime.now().add(const Duration(days: 1));
    DateTime purchaseDate = DateTime(
      tomorrow.year,
      tomorrow.month,
      tomorrow.day,
    );

    String fmtDate(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final pending = product.pendingPurchaseRequirements;
    final pendingTotalQty = product.pendingPurchaseRequirementQty;

    Widget alreadyRaisedCard() {
      if (pending.isEmpty) return const SizedBox.shrink();
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _kWarning.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kWarning.withOpacity(0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.history_rounded, size: 14, color: _kWarning),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Already Raised: ${pendingTotalQty.toStringAsFixed(1)} ${product.unit}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _kWarning,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children:
                  pending.map((r) {
                    final name =
                        r.raisedByName.isNotEmpty ? r.raisedByName : 'Unknown';
                    final id = r.raisedById.isNotEmpty ? r.raisedById : '—';
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _kWhite,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _kBorder),
                      ),
                      child: Text(
                        '${r.requiredQty.toStringAsFixed(1)} · $name ($id)',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: _kInk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }).toList(),
            ),
          ],
        ),
      );
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              Future<void> pickDate() async {
                final now = DateTime.now();
                final tmr = DateTime(now.year, now.month, now.day + 1);
                final picked = await showDatePicker(
                  context: ctx,
                  initialDate: purchaseDate,
                  firstDate: tmr,
                  lastDate: tmr.add(const Duration(days: 365)),
                );
                if (picked != null) setModal(() => purchaseDate = picked);
              }

              Future<void> confirmAndRaise() async {
                final qty = double.tryParse(qtyCtrl.text.trim());
                if (qty == null || qty <= 0) {
                  _showSnack('Please enter a valid quantity', isError: true);
                  return;
                }

                final bool hasAlreadyRaised = pending.isNotEmpty;
                int dCountdown = hasAlreadyRaised ? 10 : 0;
                Timer? dTimer;
                bool dSubmitting = false;
                String? dError;

                await showDialog(
                  context: ctx,
                  barrierDismissible: false,
                  builder:
                      (dctx) => StatefulBuilder(
                        builder: (dctx2, setDialog) {
                          if (hasAlreadyRaised) {
                            dTimer ??= Timer.periodic(
                              const Duration(seconds: 1),
                              (t) {
                                if (dCountdown <= 0) {
                                  t.cancel();
                                  return;
                                }
                                dCountdown--;
                                if (dctx2.mounted) setDialog(() {});
                                if (dCountdown <= 0) t.cancel();
                              },
                            );
                          }
                          final canOk = dCountdown <= 0 && !dSubmitting;

                          Future<void> doRaise() async {
                            setDialog(() {
                              dSubmitting = true;
                              dError = null;
                            });
                            try {
                              final res = await _api.callApi(
                                requestTag: 'create_purchase_requirement',
                                vcon: {
                                  'product_category_id': product.categoryId,
                                  'product_category_name': product.categoryName,
                                  'qs_product_id': product.productId,
                                  'qs_product_name': product.productName,
                                  'required_qty': qty,
                                  'purchase_date': fmtDate(purchaseDate),
                                  'notes': notesCtrl.text.trim(),
                                },
                                requireAuth: true,
                              );

                              final content =
                                  res['content'] as Map<String, dynamic>? ?? {};
                              if (content['error'] == true) {
                                throw Exception(
                                  content['message']?.toString() ??
                                      'Failed to raise purchase',
                                );
                              }

                              dTimer?.cancel();
                              if (dctx2.mounted) Navigator.pop(dctx2);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                _showSnack(
                                  'Purchase requirement raised for ${product.productName}',
                                );
                                _loadProducts(silent: true);
                              }
                            } catch (e) {
                              setDialog(() {
                                dSubmitting = false;
                                dError = e.toString().replaceFirst(
                                  'Exception: ',
                                  '',
                                );
                              });
                            }
                          }

                          return Dialog(
                            backgroundColor: Colors.transparent,
                            insetPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: _kWhite,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.add_shopping_cart_rounded,
                                        color: _kPrimary,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      const Expanded(
                                        child: Text(
                                          'Confirm Purchase Raise',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: _kInk,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: _kBg,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          product.productName,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: _kInk,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${product.categoryName} · ${qty.toStringAsFixed(1)} ${product.unit} · ${fmtDate(purchaseDate)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: _kSubtext,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (hasAlreadyRaised) ...[
                                    const SizedBox(height: 10),
                                    alreadyRaisedCard(),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'A purchase has already been raised for this product. Are you sure you want to raise another one?',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: _kInk,
                                      ),
                                    ),
                                  ],
                                  if (dError != null) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: _kDanger.withOpacity(0.08),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: _kDanger.withOpacity(0.25),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.error_outline_rounded,
                                            size: 15,
                                            color: _kDanger,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              dError!,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: _kDanger,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: GestureDetector(
                                          onTap:
                                              dSubmitting
                                                  ? null
                                                  : () {
                                                    dTimer?.cancel();
                                                    Navigator.pop(dctx2);
                                                  },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 12,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _kBg,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            alignment: Alignment.center,
                                            child: const Text(
                                              'Cancel',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: _kSubtext,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: GestureDetector(
                                          onTap: canOk ? doRaise : null,
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 150,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 12,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  canOk ? _kPrimary : _kBorder,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            alignment: Alignment.center,
                                            child:
                                                dSubmitting
                                                    ? const SizedBox(
                                                      width: 16,
                                                      height: 16,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: _kWhite,
                                                          ),
                                                    )
                                                    : Text(
                                                      canOk
                                                          ? 'OK, Raise'
                                                          : (hasAlreadyRaised
                                                              ? 'Raise in ${dCountdown}s'
                                                              : 'OK, Raise'),
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color:
                                                            canOk
                                                                ? _kWhite
                                                                : _kSubtext,
                                                      ),
                                                    ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                );
                dTimer?.cancel();
              }

              return DraggableScrollableSheet(
                initialChildSize: 0.72,
                minChildSize: 0.5,
                maxChildSize: 0.95,
                expand: false,
                builder:
                    (_, scrollCtrl) => Container(
                      decoration: const BoxDecoration(
                        color: _kWhite,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(20),
                        ),
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: _kBorder),
                              ),
                            ),
                            child: Column(
                              children: [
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
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.add_shopping_cart_rounded,
                                      color: _kPrimary,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text(
                                        'Raise Purchase',
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: _kInk,
                                        ),
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () => Navigator.pop(ctx),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        color: _kSubtext,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ListView(
                              controller: scrollCtrl,
                              padding: const EdgeInsets.all(16),
                              children: [
                                Row(
                                  children: [
                                    const SizedBox(
                                      width: 72,
                                      child: Text(
                                        'Category:',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: _kSubtext,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        product.categoryName.isNotEmpty
                                            ? product.categoryName
                                            : '—',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: _kInk,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    const SizedBox(
                                      width: 72,
                                      child: Text(
                                        'Product:',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: _kSubtext,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        product.productName,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: _kInk,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Required Quantity *',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: _kInk,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          SizedBox(
                                            height: 46,
                                            child: TextField(
                                              controller: qtyCtrl,
                                              keyboardType:
                                                  const TextInputType.numberWithOptions(
                                                    decimal: true,
                                                  ),
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                              decoration: InputDecoration(
                                                suffixText: product.unit,
                                                isDense: true,
                                                filled: true,
                                                fillColor: _kWhite,
                                                contentPadding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 12,
                                                    ),
                                                enabledBorder:
                                                    OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            10,
                                                          ),
                                                      borderSide:
                                                          const BorderSide(
                                                            color: _kBorder,
                                                          ),
                                                    ),
                                                focusedBorder:
                                                    OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            10,
                                                          ),
                                                      borderSide:
                                                          const BorderSide(
                                                            color: _kPrimary,
                                                          ),
                                                    ),
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Purchase Date',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: _kInk,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          GestureDetector(
                                            onTap: pickDate,
                                            child: Container(
                                              height: 46,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                  ),
                                              alignment: Alignment.centerLeft,
                                              decoration: BoxDecoration(
                                                border: Border.all(
                                                  color: _kBorder,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      fmtDate(purchaseDate),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: _kInk,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  const Icon(
                                                    Icons.edit_calendar_rounded,
                                                    size: 15,
                                                    color: _kPrimary,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                const Text(
                                  'Notes (optional)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _kInk,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: notesCtrl,
                                  maxLines: 2,
                                  style: const TextStyle(fontSize: 13),
                                  decoration: InputDecoration(
                                    hintText: 'Any additional notes…',
                                    isDense: true,
                                    filled: true,
                                    fillColor: _kWhite,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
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
                                      ),
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              12,
                              16,
                              MediaQuery.of(ctx).padding.bottom + 12,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(top: BorderSide(color: _kBorder)),
                            ),
                            child: SizedBox(
                              width: double.infinity,
                              child: GestureDetector(
                                onTap: confirmAndRaise,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _kPrimary,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        color: _kWhite,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      const Text(
                                        'Confirm Raise Purchase',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: _kWhite,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
              );
            },
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _removeCatOverlay,
      child: Scaffold(
        backgroundColor: _kBg,
        appBar: _buildAppBar(),
        body: Column(
          children: [
            _buildSearchBar(),
            SizeTransition(
              sizeFactor: _filterHeight,
              axisAlignment: -1,
              child: _buildExpandedFilters(),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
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
    title: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(
            Icons.inventory_2_rounded,
            size: 17,
            color: _kWhite,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'Stock Entry',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.3,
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
            color: _currentPage > 1 ? _kPrimary : _kSubtext,
          ),
          onPressed:
              _currentPage > 1 && !_loadingProducts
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
              _currentPage < _totalPages && !_loadingProducts
                  ? () {
                    setState(() => _currentPage++);
                    _loadProducts();
                  }
                  : null,
        ),
        const SizedBox(width: 4),
      ],
      // ── View History button ──
      IconButton(
        icon: const Icon(Icons.history_rounded, color: _kPrimary),
        tooltip: 'View History',
        onPressed:
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _StockHistoryScreen()),
            ),
      ),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Search bar (always visible, slim) ────────────────────────────────────
  Widget _buildSearchBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 42,
            child: TextField(
              controller: _searchCtrl,
              style: const TextStyle(fontSize: 14, color: _kInk),
              decoration: InputDecoration(
                hintText: 'Search products…',
                hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: _kSubtext,
                ),
                suffixIcon:
                    _searchCtrl.text.isNotEmpty
                        ? IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: _kSubtext,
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
        // Filter toggle button with active indicator
        GestureDetector(
          onTap: _toggleFilters,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 42,
            width: 42,
            decoration: BoxDecoration(
              color: _filtersExpanded ? _kPrimary : _kBg,
              borderRadius: BorderRadius.circular(_kRadius),
              border: Border.all(
                color: _filtersExpanded ? _kPrimary : _kBorder,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: _filtersExpanded ? _kWhite : _kSubtext,
                ),
                // Active dot if any filter is applied
                if (_selectedCatId.isNotEmpty ||
                    _stockType != 'all' ||
                    _stockStatusFilter.isNotEmpty ||
                    _shelfLifeFilter.isNotEmpty ||
                    _sortBy != 'product_name' ||
                    _sortOrder != 'asc')
                  Positioned(
                    top: 7,
                    right: 7,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: _filtersExpanded ? _kWhite : _kDanger,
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

  // ── Expanded filters (animated, hidden by default) ───────────────────────
  Widget _buildExpandedFilters() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 1,
          color: _kBorder,
          margin: const EdgeInsets.only(bottom: 10),
        ),
        // Row 1: Stock type dropdown + Category search — compact side-by-side
        Row(
          children: [
            // Stock type — compact fixed width
            _buildDropdown(),
            const SizedBox(width: 8),
            // Category — compact, remaining space
            Expanded(
              child: SizedBox(
                key: _catFieldKey,
                height: 36,
                child: TextField(
                  controller: _categoryCtrl,
                  style: const TextStyle(fontSize: 12, color: _kInk),
                  decoration: InputDecoration(
                    hintText: 'Category…',
                    hintStyle: const TextStyle(fontSize: 12, color: _kSubtext),
                    prefixIcon: const Icon(
                      Icons.category_outlined,
                      size: 14,
                      color: _kSubtext,
                    ),
                    suffixIcon:
                        _categoryCtrl.text.isNotEmpty
                            ? GestureDetector(
                              onTap: () {
                                _categoryCtrl.clear();
                                _selectedCatId = '';
                                _removeCatOverlay();
                                _currentPage = 1;
                                _loadProducts();
                                setState(() {});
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
                      vertical: 0,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _kBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _kBorder),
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
        const SizedBox(height: 10),

        // Row 2: Stock Status multi-select
        _buildFilterGroupLabel('Stock Status', Icons.circle_outlined),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _buildMultiChip(
              label: 'In Stock',
              value: 'in_stock',
              selected: _stockStatusFilter.contains('in_stock'),
              color: _kSuccess,
              onTap: () => _toggleStockStatus('in_stock'),
            ),
            _buildMultiChip(
              label: 'Low Stock',
              value: 'low_stock',
              selected: _stockStatusFilter.contains('low_stock'),
              color: _kWarning,
              onTap: () => _toggleStockStatus('low_stock'),
            ),
            _buildMultiChip(
              label: 'Stock Out',
              value: 'out_of_stock',
              selected: _stockStatusFilter.contains('out_of_stock'),
              color: _kDanger,
              onTap: () => _toggleStockStatus('out_of_stock'),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Row 3: Shelf Life multi-select
        _buildFilterGroupLabel('Shelf Life', Icons.hourglass_bottom_rounded),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _buildMultiChip(
              label: 'Fresh',
              value: 'fresh',
              selected: _shelfLifeFilter.contains('fresh'),
              color: _kSuccess,
              onTap: () => _toggleShelfLife('fresh'),
            ),
            _buildMultiChip(
              label: 'Warning',
              value: 'warning',
              selected: _shelfLifeFilter.contains('warning'),
              color: _kWarning,
              onTap: () => _toggleShelfLife('warning'),
            ),
            _buildMultiChip(
              label: 'Urgency',
              value: 'urgency',
              selected: _shelfLifeFilter.contains('urgency'),
              color: _kDanger,
              onTap: () => _toggleShelfLife('urgency'),
            ),
            _buildMultiChip(
              label: 'Lapsed',
              value: 'shelf_life_lapsed',
              selected: _shelfLifeFilter.contains('shelf_life_lapsed'),
              color: const Color(0xFF7C3AED),
              onTap: () => _toggleShelfLife('shelf_life_lapsed'),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Row 4: Sort By + Sort Order
        _buildFilterGroupLabel('Sort By', Icons.sort_rounded),
        const SizedBox(height: 6),
        _buildSortRow(),
        const SizedBox(height: 10),

        // Active chips + clear all
        if (_selectedCatId.isNotEmpty ||
            _stockType != 'all' ||
            _stockStatusFilter.isNotEmpty ||
            _shelfLifeFilter.isNotEmpty ||
            _sortBy != 'product_name' ||
            _sortOrder != 'asc') ...[
          Row(
            children: [
              if (_stockType != 'all')
                _ActiveChip(
                  label:
                      _stockType == 'stock_priority'
                          ? 'Priority'
                          : 'Recommended',
                  onRemove: () {
                    setState(() => _stockType = 'all');
                    _currentPage = 1;
                    _loadProducts();
                  },
                ),
              if (_stockType != 'all' && _selectedCatId.isNotEmpty)
                const SizedBox(width: 6),
              if (_selectedCatId.isNotEmpty)
                _ActiveChip(
                  label: _selectedCatName,
                  onRemove: () {
                    _categoryCtrl.clear();
                    setState(() {
                      _selectedCatId = '';
                      _selectedCatName = '';
                    });
                    _currentPage = 1;
                    _loadProducts();
                  },
                ),
              const Spacer(),
              GestureDetector(
                onTap: () {
                  _categoryCtrl.clear();
                  setState(() {
                    _selectedCatId = '';
                    _selectedCatName = '';
                    _stockType = 'all';
                    _stockStatusFilter = [];
                    _shelfLifeFilter = [];
                    _sortBy = 'product_name';
                    _sortOrder = 'asc';
                  });
                  _currentPage = 1;
                  _loadProducts();
                },
                child: const Text(
                  'Clear all',
                  style: TextStyle(
                    fontSize: 12,
                    color: _kPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );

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

  Widget _buildMultiChip({
    required String label,
    required String value,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
  }) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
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

  void _toggleStockStatus(String value) {
    setState(() {
      if (_stockStatusFilter.contains(value)) {
        _stockStatusFilter.remove(value);
      } else {
        _stockStatusFilter.add(value);
      }
    });
    _currentPage = 1;
    _loadProducts();
  }

  void _toggleShelfLife(String value) {
    setState(() {
      if (_shelfLifeFilter.contains(value)) {
        _shelfLifeFilter.remove(value);
      } else {
        _shelfLifeFilter.add(value);
      }
    });
    _currentPage = 1;
    _loadProducts();
  }

  Widget _buildDropdown() => SizedBox(
    height: 36,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _stockType,
          isExpanded: false,
          isDense: true,
          style: const TextStyle(fontSize: 12, color: _kInk),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: _kSubtext,
          ),
          items: const [
            DropdownMenuItem(value: 'all', child: Text('All Types')),
            DropdownMenuItem(value: 'stock_priority', child: Text('Priority')),
            DropdownMenuItem(value: 'recommended', child: Text('Recommended')),
          ],
          onChanged: (v) {
            if (v != null) {
              setState(() => _stockType = v);
              _currentPage = 1;
              _loadProducts();
            }
          },
        ),
      ),
    ),
  );

  // ── Sort row ──────────────────────────────────────────────────────────────
  static const _kSortOptions = [
    ('product_name', 'Product Name'),
    ('live_closing_stock', 'Closing Stock'),
    ('today_sales', 'Today Sales'),
    ('today_purchase', 'Today Purchase'),
    ('today_wastage', 'Today Wastage'),
    ('closing_variance', 'Variance'),
    ('shelf_life_consumed_pct', 'Shelf Life %'),
  ];

  Widget _buildSortRow() => Row(
    children: [
      // Sort-by dropdown
      Expanded(
        child: SizedBox(
          height: 36,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: _kBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kBorder),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _sortBy,
                isExpanded: true,
                isDense: true,
                style: const TextStyle(fontSize: 12, color: _kInk),
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: _kSubtext,
                ),
                items:
                    _kSortOptions
                        .map(
                          (opt) => DropdownMenuItem(
                            value: opt.$1,
                            child: Text(
                              opt.$2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _sortBy = v);
                    _currentPage = 1;
                    _loadProducts();
                  }
                },
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 8),
      // Asc / Desc toggle pair
      _buildOrderToggle('asc', Icons.arrow_upward_rounded, 'A→Z / Low→High'),
      const SizedBox(width: 6),
      _buildOrderToggle('desc', Icons.arrow_downward_rounded, 'Z→A / High→Low'),
    ],
  );

  Widget _buildOrderToggle(String order, IconData icon, String tooltip) {
    final selected = _sortOrder == order;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () {
          if (!selected) {
            setState(() => _sortOrder = order);
            _currentPage = 1;
            _loadProducts();
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: selected ? _kPrimary : _kBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? _kPrimary : _kBorder,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Icon(icon, size: 16, color: selected ? _kWhite : _kSubtext),
        ),
      ),
    );
  }

  // ── Summary bar (slim pill) ────────────────────────────────────────────────
  Widget _buildSummaryBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          _SummaryTile('Total', _totalProducts, _kPrimary),
          _divider(),
          _SummaryTile('Done', _checkedProducts, _kSuccess),
          _divider(),
          _SummaryTile('Left', _balanceProducts, _kWarning),
        ],
      ),
    ),
  );

  Widget _divider() => Container(width: 1, height: 28, color: _kBorder);

  // ── Body ─────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (_loadingProducts) {
      return const Center(child: _LoadingPulse());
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
          ],
        ),
      );
    }
    return Stack(
      children: [
        ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 100),
          itemCount: _products.length,
          itemBuilder:
              (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _ProductCard(
                  product: _products[i],
                  state: _productStates[_products[i].productId]!,
                  onSave: () => _saveProduct(_products[i]),
                  onPickImage: () => _pickAndUploadImage(_products[i]),
                  onChanged: () => setState(() {}),
                  onRaise:
                      () => _showRaisePurchaseSheet(
                        context,
                        product: _products[i],
                      ),
                  onPreordersTap: () => _openProductPreorders(_products[i]),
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
class _ProductCard extends StatelessWidget {
  final _Product product;
  final _ProductState state;
  final VoidCallback onSave;
  final VoidCallback onPickImage;
  final VoidCallback onChanged;
  final VoidCallback onRaise;
  final VoidCallback onPreordersTap;

  const _ProductCard({
    required this.product,
    required this.state,
    required this.onSave,
    required this.onPickImage,
    required this.onChanged,
    required this.onRaise,
    required this.onPreordersTap,
  });

  // Category → icon for the small product avatar (mirrors the mapping used
  // on requirement_analysis_screen.dart / the collection ledger rows).
  static IconData _categoryIcon(String categoryName) {
    final c = categoryName.toLowerCase();
    if (c.contains('milk')) return Icons.local_drink_rounded;
    if (c.contains('dairy')) return Icons.icecream_rounded;
    if (c.contains('veg') || c.contains('green')) return Icons.grass_rounded;
    if (c.contains('fruit')) return Icons.apple_rounded;
    if (c.contains('non veg') ||
        c.contains('meat') ||
        c.contains('chicken') ||
        c.contains('mutton')) {
      return Icons.kebab_dining_rounded;
    }
    if (c.contains('rice') || c.contains('millet')) {
      return Icons.rice_bowl_rounded;
    }
    if (c.contains('pulse') || c.contains('spice')) {
      return Icons.scatter_plot_rounded;
    }
    if (c.contains('oil')) return Icons.water_drop_rounded;
    if (c.contains('nut')) return Icons.eco_rounded;
    if (c.contains('flour')) return Icons.bakery_dining_rounded;
    if (c.contains('chocolate')) return Icons.cake_rounded;
    if (c.contains('instant')) return Icons.ramen_dining_rounded;
    if (c.contains('package') || c.contains('essential')) {
      return Icons.card_giftcard_rounded;
    }
    if (c.contains('homemade')) return Icons.dinner_dining_rounded;
    if (c.contains('batter')) return Icons.blender_rounded;
    if (c.contains('feed')) return Icons.pets_rounded;
    return Icons.inventory_2_rounded;
  }

  // Stock status badge config
  _StockConfig get _stockStatusConfig {
    switch (product.stockCurrentStatus) {
      case 'low_stock':
        return _StockConfig(
          _kWarning,
          'Low Stock',
          Icons.trending_down_rounded,
        );
      case 'out_of_stock':
        return _StockConfig(
          _kDanger,
          'Stock Out',
          Icons.remove_circle_outline_rounded,
        );
      default:
        return _StockConfig(
          _kSuccess,
          'In Stock',
          Icons.check_circle_outline_rounded,
        );
    }
  }

  // Shelf life band config
  _ShelfConfig _shelfLifeConfig(String band) {
    switch (band.toLowerCase()) {
      case 'fresh':
        return _ShelfConfig(_kSuccess, Icons.eco_rounded);
      case 'warning':
        return _ShelfConfig(_kWarning, Icons.warning_amber_rounded);
      case 'urgency':
        return _ShelfConfig(_kDanger, Icons.priority_high_rounded);
      case 'shelf life lapsed':
        return _ShelfConfig(const Color(0xFF7C3AED), Icons.block_rounded);
      default:
        return _ShelfConfig(_kSubtext, Icons.hourglass_empty_rounded);
    }
  }

  void _showInfoSheet(BuildContext context) {
    final sl = _shelfLifeConfig(product.shelfLifeBand);
    final ss = _stockStatusConfig;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _StockInfoSheet(product: product, sl: sl, ss: ss),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCreate = !product.hasTodayManualEntry;
    final isDisabled = product.isUpdateDisabled;

    // Left accent color
    Color accent;
    if (isDisabled) {
      accent = _kSubtext;
    } else if (product.hasTodayManualEntry) {
      accent = _kSuccess;
    } else {
      accent = _kPrimary;
    }

    // Age badge
    Color? ageBadgeColor;
    String? ageBadgeLabel;
    if (!product.hasLast3DaysEntry &&
        product.hasLast4DaysEntry &&
        product.hasLast5DaysEntry) {
      ageBadgeColor = _kWarning;
      ageBadgeLabel = '3 Day';
    } else if (!product.hasLast4DaysEntry && product.hasLast5DaysEntry) {
      ageBadgeColor = _kInfo;
      ageBadgeLabel = '4 Day';
    } else if (!product.hasLast5DaysEntry) {
      ageBadgeColor = _kDanger;
      ageBadgeLabel = '5 Day';
    }

    // Inline stock status icon
    Color statusIconColor;
    IconData statusIconData;
    String statusIconTooltip;
    switch (product.stockCurrentStatus) {
      case 'out_of_stock':
        statusIconColor = _kDanger;
        statusIconData = Icons.circle_rounded;
        statusIconTooltip = 'Stock Out';
        break;
      case 'low_stock':
        statusIconColor = _kWarning;
        statusIconData = Icons.arrow_circle_down_rounded;
        statusIconTooltip = 'Low Stock';
        break;
      default:
        statusIconColor = _kSuccess;
        statusIconData = Icons.circle_rounded;
        statusIconTooltip = 'In Stock';
    }

    return GestureDetector(
      onTap: onRaise,
      child: Container(
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(_kCardRadius),
          border: Border.all(
            color:
                product.hasTodayManualEntry
                    ? _kSuccess.withOpacity(0.25)
                    : _kBorder,
            width: product.hasTodayManualEntry ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_kCardRadius),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Header ──────────────────────────────────
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Product avatar — category icon, same handling as
                        // requirement_analysis_screen.dart. Tapping it also
                        // opens the details sheet.
                        GestureDetector(
                          onTap: () => _showInfoSheet(context),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: _kAccentBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              _categoryIcon(product.categoryName),
                              size: 18,
                              color: _kPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                product.productName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _kInk,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 1),
                              Text(
                                product.unit.trim().isEmpty
                                    ? product.categoryName
                                    : '${product.categoryName} · ${product.unit}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: _kSubtext,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (ageBadgeLabel != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: ageBadgeColor!.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: ageBadgeColor!.withOpacity(0.35),
                                width: 1.2,
                              ),
                            ),
                            child: Text(
                              ageBadgeLabel!,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: ageBadgeColor,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        // Small info icon — opens the full details sheet.
                        // A separate GestureDetector so it wins the tap
                        // arena over the card's own onTap (Raise Purchase).
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _showInfoSheet(context);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: _kBg,
                              shape: BoxShape.circle,
                              border: Border.all(color: _kBorder),
                            ),
                            child: const Icon(
                              Icons.info_outline_rounded,
                              size: 15,
                              color: _kSubtext,
                            ),
                          ),
                        ),
                      ],
                    ),

                    // ── Preorders / Approved / Raised badges ─────
                    if (product.preorderCountTotal > 0 ||
                        product.hasPendingPurchaseRequirement) ...[
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            if (product.preorderCountTotal > 0)
                              GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  onPreordersTap();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _kAccentBg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.event_note_rounded,
                                        size: 11,
                                        color: _kPrimary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Preorders: ${product.preorderCountTotal}',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: _kPrimary,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 12,
                                        color: _kPrimary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (product.preorderCountTotal > 0)
                              const SizedBox(width: 8),
                            if (product.preorderCountTotal > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _kSuccess.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.thumb_up_rounded,
                                      size: 11,
                                      color: _kSuccess,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Approved: ${product.approvedCount}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: _kSuccess,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (product.preorderCountTotal > 0 &&
                                product.hasPendingPurchaseRequirement)
                              const SizedBox(width: 8),
                            if (product.hasPendingPurchaseRequirement)
                              GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  _showInfoSheet(context);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _kWarning.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.receipt_long_rounded,
                                        size: 11,
                                        color: _kWarning,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Raised: ${product.pendingPurchaseRequirementQty.toStringAsFixed(1)} ${product.unit}',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: _kWarning,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 13,
                                        color: _kWarning,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),

                    // ── Stock values grid ────────────────────────
                    // Row 1: Opening | Purchase | Sales | Closing
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: _kBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _kBorder),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _StockCell(
                                  topIcon: Icons.inventory_2_outlined,
                                  label: 'Opening',
                                  value: _fmt(product.liveOpeningStock),
                                ),
                              ),
                              _cellDivider(),
                              Expanded(
                                child: _StockCell(
                                  topIcon: Icons.add_shopping_cart_rounded,
                                  label: 'Purchase',
                                  value: _fmt(product.todayPurchase),
                                ),
                              ),
                              _cellDivider(),
                              Expanded(
                                child: _StockCell(
                                  topIcon: Icons.point_of_sale_rounded,
                                  label: 'Sales',
                                  value: _fmt(product.todaySales),
                                ),
                              ),
                              _cellDivider(),
                              Expanded(
                                child: _StockCell(
                                  topIcon: Icons.inventory_rounded,
                                  label: 'Closing',
                                  value: _fmt(product.liveClosingStock),
                                  valueColor: _kPrimary,
                                  bold: true,
                                ),
                              ),
                              // Manual column — only when exists
                              if (product.hasTodayManualEntry &&
                                  product.currentDayClosingStock != null) ...[
                                _cellDivider(),
                                Expanded(
                                  child: _StockCell(
                                    topIcon: Icons.fact_check_rounded,
                                    label: 'Manual',
                                    value: _fmt(
                                      product.currentDayClosingStock!,
                                    ),
                                    valueColor: _kSuccess,
                                    bold: true,
                                    icon: Icons.check_circle_rounded,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 10),

                    // ── Input row ────────────────────────────────
                    Row(
                      children: [
                        // Stock status badge
                        SizedBox(
                          height: 44,
                          width: 72,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color: statusIconColor.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: statusIconColor.withOpacity(0.35),
                                width: 1.2,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  statusIconTooltip,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: statusIconColor,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Number input
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: TextField(
                              controller: state.closingStockCtrl,
                              enabled: !isDisabled,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'^\d*\.?\d*'),
                                ),
                              ],
                              onChanged: (_) => onChanged(),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _kInk,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Enter cs',
                                hintStyle: const TextStyle(
                                  fontSize: 13,
                                  color: _kSubtext,
                                  fontWeight: FontWeight.w400,
                                ),
                                filled: true,
                                fillColor: isDisabled ? _kBg : _kAccentBg,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(color: _kBorder),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(
                                    color: _kPrimary,
                                    width: 1.5,
                                  ),
                                ),
                                disabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(color: _kBorder),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(
                                    color: _kPrimary,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Camera button
                        _CameraBtn(
                          product: product,
                          state: state,
                          isDisabled: isDisabled,
                          onPickImage: onPickImage,
                        ),
                        const SizedBox(width: 8),
                        // Save / Update button
                        _SaveBtn(
                          isCreate: isCreate,
                          isDisabled: isDisabled,
                          isSaving: state.isSaving,
                          onTap: isDisabled ? null : onSave,
                        ),
                      ],
                    ),

                    // ── Status message ──────────────────────────
                    if (state.statusMessage != null) ...[
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Icon(
                            state.statusIsError
                                ? Icons.error_outline_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 13,
                            color: state.statusIsError ? _kDanger : _kSuccess,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              state.statusMessage!,
                              style: TextStyle(
                                fontSize: 11.5,
                                color:
                                    state.statusIsError ? _kDanger : _kSuccess,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cellDivider() => Container(
    width: 1,
    height: 32,
    color: _kBorder,
    margin: const EdgeInsets.symmetric(horizontal: 6),
  );

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}

// ─────────────────────────────────────────────────────────────────────────────
// STOCK INFO BOTTOM SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _StockInfoSheet extends StatelessWidget {
  final _Product product;
  final _ShelfConfig sl;
  final _StockConfig ss;

  const _StockInfoSheet({
    required this.product,
    required this.sl,
    required this.ss,
  });

  String _fmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  String _fmtDate(String? raw) {
    if (raw == null || raw.isEmpty) return raw ?? '';
    try {
      final dt = DateTime.parse(raw);
      const months = [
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
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxSheetHeight = MediaQuery.of(context).size.height * 0.75;
    return Container(
      margin: const EdgeInsets.all(12),
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(24),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle
            const SizedBox(height: 16),
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _kBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Title
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                product.productName,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: _kInk,
                                ),
                              ),
                              Text(
                                product.unit.trim().isEmpty
                                    ? product.categoryName
                                    : '${product.categoryName} · ${product.unit}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _kSubtext,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Stock status badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: ss.color.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: ss.color.withOpacity(0.3),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(ss.icon, size: 13, color: ss.color),
                              const SizedBox(width: 5),
                              Text(
                                ss.label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: ss.color,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // ── Product Info Section ────────────────────────────────────
                    _SheetSection(
                      title: 'Product Info',
                      icon: Icons.badge_outlined,
                      color: _kInfo,
                      children: [
                        _InfoRow('Product ID', product.productId),
                        _InfoRow('Category', product.categoryName),
                        if (product.categoryId.isNotEmpty)
                          _InfoRow('Category ID', product.categoryId),
                        if (product.displayName.trim().isNotEmpty &&
                            product.displayName.trim() !=
                                product.productName.trim())
                          _InfoRow('Display Name', product.displayName.trim()),
                        if (product.tamilName.trim().isNotEmpty)
                          _InfoRow('Tamil Name', product.tamilName.trim()),
                        _InfoRow(
                          'Unit',
                          product.unit.isEmpty ? '-' : product.unit,
                        ),
                        if (product.description.trim().isNotEmpty)
                          _InfoRow('Description', product.description.trim()),
                        _InfoRow(
                          'Tolerance %',
                          '${_fmt(product.tolerancePercentage)}%',
                        ),
                        if (product.filterMatchReason.isNotEmpty)
                          _InfoRow(
                            'Filter Match Reason',
                            product.filterMatchReason,
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // ── Stock Details Section ──────────────────────────────────
                    _SheetSection(
                      title: 'Stock Details',
                      icon: Icons.inventory_2_outlined,
                      color: _kPrimary,
                      children: [
                        _InfoRow(
                          'Opening Stock',
                          _fmt(product.liveOpeningStock),
                        ),
                        _InfoRow('Today Purchase', _fmt(product.todayPurchase)),
                        _InfoRow('Today Sales', _fmt(product.todaySales)),
                        _InfoRow('Today Wastage', _fmt(product.todayWastage)),
                        _InfoRow(
                          'Claimed Wastage',
                          _fmt(product.todayClaimedWastage),
                        ),
                        _InfoRow(
                          'Live Closing',
                          _fmt(product.liveClosingStock),
                          highlight: true,
                        ),
                        if (product.hasTodayManualEntry &&
                            product.currentDayClosingStock != null)
                          _InfoRow(
                            'Manual Closing',
                            _fmt(product.currentDayClosingStock!),
                            highlight: true,
                            highlightColor: _kSuccess,
                          ),
                        if (product.currentDayClosingCreatedAt != null)
                          _InfoRow(
                            'Manual Closing At',
                            _fmtDate(
                              product.currentDayClosingCreatedAt!
                                  .toIso8601String(),
                            ),
                          ),
                        _InfoRow(
                          'Manual Opening Stock',
                          _fmt(product.manualOpeningStock),
                        ),
                        if (product.closingStockStatus.isNotEmpty)
                          _InfoRow(
                            'Closing Stock Image',
                            product.closingStockStatus,
                            valueColor:
                                product.closingStockStatus == 'Image Missing'
                                    ? _kWarning
                                    : _kSuccess,
                          ),
                        _InfoRow(
                          'Yesterday Purchase',
                          _fmt(product.yesterdayPurchase),
                        ),
                        _InfoRow(
                          'Yesterday Sales',
                          _fmt(product.yesterdaySales),
                        ),
                        if (product.closingVariance != null)
                          _InfoRow(
                            'Closing Variance',
                            _fmt(product.closingVariance!),
                            valueColor:
                                product.closingVariance == 0
                                    ? _kSuccess
                                    : _kWarning,
                          ),
                        if (product.isPerfectMatch != null)
                          _InfoRow(
                            'Perfect Match',
                            product.isPerfectMatch! ? 'Yes' : 'No',
                            valueColor:
                                product.isPerfectMatch! ? _kSuccess : _kWarning,
                            bold: true,
                          ),
                        _InfoRow(
                          'Last Month Sales',
                          _fmt(product.lastMonthSales),
                        ),
                        _InfoRow(
                          'Suggested Min Qty',
                          _fmt(product.suggestedMinQty),
                          valueColor: _kWarning,
                        ),
                        _InfoRow(
                          'Suggested Avg Qty',
                          _fmt(product.suggestedAvgQty),
                          valueColor: _kSuccess,
                        ),
                        _InfoRow(
                          'Today Entry Done',
                          product.hasTodayManualEntry ? 'Yes' : 'No',
                          valueColor:
                              product.hasTodayManualEntry
                                  ? _kSuccess
                                  : _kSubtext,
                        ),
                        _InfoRow(
                          'Last 3 Days Entry',
                          product.hasLast3DaysEntry ? 'Yes' : 'No',
                        ),
                        _InfoRow(
                          'Last 4 Days Entry',
                          product.hasLast4DaysEntry ? 'Yes' : 'No',
                        ),
                        _InfoRow(
                          'Last 5 Days Entry',
                          product.hasLast5DaysEntry ? 'Yes' : 'No',
                        ),
                        _InfoRow(
                          'Last 3 Days Transactions',
                          product.hasLast3DaysTransactions ? 'Yes' : 'No',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // ── Shelf Life Section ─────────────────────────────────────
                    _SheetSection(
                      title: 'Shelf Life',
                      icon: Icons.hourglass_bottom_rounded,
                      color: sl.color,
                      children: [
                        if (product.shelfLifeBand.isNotEmpty)
                          _InfoRow(
                            'Status',
                            product.shelfLifeBand,
                            valueColor: sl.color,
                            bold: true,
                          ),
                        if (product.shelfLifeDays != null)
                          _InfoRow(
                            'Total Shelf Life',
                            '${product.shelfLifeDays} days',
                          ),
                        if (product.shelfLifeEndDate != null)
                          _InfoRow(
                            'Expiry Date',
                            _fmtDate(product.shelfLifeEndDate),
                          ),
                        if (product.remainingShelfLife != null)
                          _InfoRow(
                            'Remaining Days',
                            product.remainingShelfLife! < 0
                                ? 'Lapsed by ${product.remainingShelfLife!.abs()} days'
                                : '${product.remainingShelfLife} days',
                            valueColor:
                                product.remainingShelfLife! < 0
                                    ? _kDanger
                                    : product.remainingShelfLife! <= 7
                                    ? _kWarning
                                    : _kSuccess,
                          ),
                        _InfoRow(
                          'Expired',
                          product.isShelfLifeExpired ? 'Yes' : 'No',
                          valueColor:
                              product.isShelfLifeExpired ? _kDanger : _kSuccess,
                          bold: true,
                        ),
                      ],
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
}

class _SheetSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final List<Widget> children;
  const _SheetSection({
    required this.title,
    required this.icon,
    required this.color,
    required this.children,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Container(
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kBorder),
        ),
        child: Column(children: children),
      ),
    ],
  );
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;
  final Color? highlightColor;
  final Color? valueColor;
  final bool bold;
  const _InfoRow(
    this.label,
    this.value, {
    this.highlight = false,
    this.highlightColor,
    this.valueColor,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 150,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: _kSubtext),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.left,
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold || highlight ? FontWeight.w700 : FontWeight.w600,
              color:
                  valueColor ??
                  (highlight ? (highlightColor ?? _kPrimary) : _kInk),
            ),
          ),
        ),
      ],
    ),
  );
}

class _ShelfLifeBar extends StatelessWidget {
  final double pct;
  final Color color;
  const _ShelfLifeBar({required this.pct, required this.color});

  @override
  Widget build(BuildContext context) {
    final clamped = (pct / 100).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Shelf life used',
                style: TextStyle(fontSize: 11, color: _kSubtext),
              ),
              Text(
                '${pct.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: clamped,
              minHeight: 7,
              backgroundColor: color.withOpacity(0.15),
              color: color,
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _StockPill extends StatelessWidget {
  final String label;
  final double value;
  final bool highlight;
  const _StockPill(this.label, this.value, {this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final display =
        value == value.truncateToDouble()
            ? value.toInt().toString()
            : value.toStringAsFixed(2);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: highlight ? _kPrimary.withOpacity(0.8) : _kSubtext,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          display,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: highlight ? _kPrimary : _kInk,
          ),
        ),
      ],
    );
  }
}

// Uniform stock cell used inside the card grid — icon stacked above a
// (possibly wrapping) label above the value, matching the 4-up metric row
// style used in requirement_analysis_screen.dart's product cards.
class _StockCell extends StatelessWidget {
  final IconData? topIcon;
  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;
  final IconData? icon;

  const _StockCell({
    this.topIcon,
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final color = valueColor ?? _kInk;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (topIcon != null) ...[
          Icon(topIcon, size: 14, color: valueColor ?? _kPrimary),
          const SizedBox(height: 3),
        ],
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 9.5,
            height: 1.15,
            color:
                valueColor != null ? valueColor!.withOpacity(0.75) : _kSubtext,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 11, color: color),
                const SizedBox(width: 3),
              ],
              Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: color,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniTag extends StatelessWidget {
  final String label;
  final Color color;
  const _MiniTag(this.label, this.color);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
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
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: color,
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
}

class _CameraBtn extends StatelessWidget {
  final _Product product;
  final _ProductState state;
  final bool isDisabled;
  final VoidCallback onPickImage;
  const _CameraBtn({
    required this.product,
    required this.state,
    required this.isDisabled,
    required this.onPickImage,
  });

  @override
  Widget build(BuildContext context) {
    // ── Priority order ──────────────────────────────────────────────────────
    // 1. Local file just picked → show instantly (no network needed)
    // 2. Newly uploaded name still in state → proxy URL + cache-buster
    // 3. Existing server image from API → proxy URL + cache-buster
    // 4. No image → show camera icon button

    final localFile = state.pickedImageFile;

    // Cache-buster: changes every minute so Flutter never serves a stale
    // "not found" response for an image that now exists on the server.
    final cacheBust = DateTime.now().millisecondsSinceEpoch ~/ 60000;

    final uploadedUrl =
        state.uploadedImageName?.isNotEmpty == true
            ? '${ApiService.stockImageProxyUrl(state.uploadedImageName!)}?v=$cacheBust'
            : null;
    final existingUrl =
        product.currentDayClosingStockImage?.isNotEmpty == true
            ? '${ApiService.stockImageProxyUrl(product.currentDayClosingStockImage!)}?v=$cacheBust'
            : null;
    final serverUrl = uploadedUrl ?? existingUrl;

    final hasImage = localFile != null || serverUrl != null;

    Widget child;
    if (hasImage) {
      // Build the image widget — local file takes priority over network
      Widget imageWidget;
      if (localFile != null) {
        // Instant local preview — no network call needed
        imageWidget = Image.file(
          localFile,
          width: 42,
          height: 42,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _emptyBtn(),
        );
      } else {
        imageWidget = Image.network(
          serverUrl!,
          width: 42,
          height: 42,
          fit: BoxFit.cover,
          loadingBuilder:
              (_, child, progress) =>
                  progress == null
                      ? child
                      : Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: _kPrimary.withOpacity(0.07),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _kPrimary,
                            ),
                          ),
                        ),
                      ),
          errorBuilder: (_, __, ___) => _emptyBtn(),
        );
      }

      child = Stack(
        children: [
          // Tappable image — opens full-screen preview
          GestureDetector(
            onTap:
                () => _showImg(
                  context,
                  serverUrl,
                  localFile,
                  isDisabled ? null : onPickImage,
                ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: imageWidget,
            ),
          ),
          // Small camera badge (edit overlay) — only when not locked
          if (!isDisabled)
            Positioned(
              right: 0,
              bottom: 0,
              child: GestureDetector(
                onTap: onPickImage,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: _kPrimary,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(6),
                      bottomRight: Radius.circular(10),
                    ),
                  ),
                  child: const Icon(
                    Icons.camera_alt_rounded,
                    size: 10,
                    color: _kWhite,
                  ),
                ),
              ),
            ),
        ],
      );
    } else {
      child = GestureDetector(
        onTap: isDisabled ? null : onPickImage,
        child: _emptyBtn(),
      );
    }
    return SizedBox(width: 42, height: 42, child: child);
  }

  Widget _emptyBtn() => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      color: isDisabled ? _kBg : _kPrimary.withOpacity(0.07),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(
        color: isDisabled ? _kBorder : _kPrimary.withOpacity(0.3),
      ),
    ),
    child: Icon(
      Icons.camera_alt_rounded,
      size: 20,
      color: isDisabled ? _kSubtext : _kPrimary,
    ),
  );

  void _showImg(
    BuildContext context,
    String? serverUrl,
    File? localFile,
    VoidCallback? onUpdateImage,
  ) {
    showDialog(
      context: context,
      builder:
          (_) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                  // Show local file instantly; fall back to network URL
                  child:
                      localFile != null
                          ? Image.file(
                            localFile,
                            fit: BoxFit.contain,
                            errorBuilder:
                                (_, __, ___) => const Padding(
                                  padding: EdgeInsets.all(32),
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    size: 48,
                                    color: _kSubtext,
                                  ),
                                ),
                          )
                          : Image.network(
                            serverUrl!,
                            fit: BoxFit.contain,
                            loadingBuilder:
                                (_, child, progress) =>
                                    progress == null
                                        ? child
                                        : const Padding(
                                          padding: EdgeInsets.all(32),
                                          child: CircularProgressIndicator(
                                            color: _kPrimary,
                                            strokeWidth: 2,
                                          ),
                                        ),
                            errorBuilder:
                                (_, __, ___) => const Padding(
                                  padding: EdgeInsets.all(32),
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    size: 48,
                                    color: _kSubtext,
                                  ),
                                ),
                          ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text(
                          'Close',
                          style: TextStyle(color: _kSubtext),
                        ),
                      ),
                      if (onUpdateImage != null) ...[
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            onUpdateImage();
                          },
                          icon: const Icon(Icons.camera_alt_rounded, size: 14),
                          label: const Text(
                            'Update Image',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kPrimary,
                            foregroundColor: _kWhite,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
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

class _SaveBtn extends StatelessWidget {
  final bool isCreate, isDisabled, isSaving;
  final VoidCallback? onTap;
  const _SaveBtn({
    required this.isCreate,
    required this.isDisabled,
    required this.isSaving,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final label =
        isDisabled
            ? 'Locked'
            : (isSaving ? '…' : (isCreate ? 'Save' : 'Update'));
    final bg =
        isDisabled
            ? _kSubtext.withOpacity(0.15)
            : (isCreate ? _kPrimary : _kSuccess);
    final fg = isDisabled ? _kSubtext : _kWhite;

    return SizedBox(
      height: 42,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          elevation: 0,
        ),
        onPressed: isSaving || isDisabled ? null : onTap,
        child:
            isSaving
                ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    color: isDisabled ? _kSubtext : _kWhite,
                    strokeWidth: 2,
                  ),
                )
                : Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
      ),
    );
  }
}

class _LoadingPulse extends StatelessWidget {
  const _LoadingPulse();
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const CircularProgressIndicator(color: _kPrimary, strokeWidth: 2.5),
      const SizedBox(height: 14),
      Text(
        'Loading products…',
        style: TextStyle(color: _kSubtext, fontSize: 13),
      ),
    ],
  );
}

class _ImageSourceSheet extends StatelessWidget {
  const _ImageSourceSheet();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: _kWhite,
      borderRadius: BorderRadius.circular(20),
    ),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: _kBorder,
                borderRadius: BorderRadius.circular(2),
              ),
              margin: const EdgeInsets.only(bottom: 8),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.camera_alt_rounded, color: _kPrimary),
              ),
              title: const Text(
                'Take Photo',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _kInfo.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.photo_library_rounded, color: _kInfo),
              ),
              title: const Text(
                'Choose from Gallery',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PageBtn extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  const _PageBtn({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: enabled ? onTap : null,
    child: Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: enabled ? _kPrimary : _kBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: enabled ? _kPrimary : _kBorder),
      ),
      child: Icon(icon, size: 20, color: enabled ? _kWhite : _kSubtext),
    ),
  );
}

class _CategoryDropdown extends StatelessWidget {
  final List<_Category> categories;
  final void Function(_Category) onSelect;
  const _CategoryDropdown({required this.categories, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ListView.separated(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        itemCount: categories.length,
        separatorBuilder:
            (_, __) => const Divider(
              height: 1,
              thickness: 0.5,
              indent: 14,
              endIndent: 14,
            ),
        itemBuilder:
            (_, i) => InkWell(
              onTap: () => onSelect(categories[i]),
              borderRadius:
                  i == 0
                      ? const BorderRadius.vertical(top: Radius.circular(12))
                      : i == categories.length - 1
                      ? const BorderRadius.vertical(bottom: Radius.circular(12))
                      : BorderRadius.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Text(
                  categories[i].name,
                  style: const TextStyle(
                    fontSize: 13,
                    color: _kInk,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CONFIG HELPERS  (replaces Dart-3 record types for compatibility)
// ─────────────────────────────────────────────────────────────────────────────
class _StockConfig {
  final Color color;
  final String label;
  final IconData icon;
  const _StockConfig(this.color, this.label, this.icon);
}

class _ShelfConfig {
  final Color color;
  final IconData icon;
  const _ShelfConfig(this.color, this.icon);
}

extension _DoubleX on double {
  double get truncate => truncateToDouble();
}

// ─────────────────────────────────────────────────────────────────────────────
// STOCK HISTORY SCREEN  –  table view of today's manual stock entries
//   API: product_stock_list  { stock_type: 'manual_today', page, per_page: 50 }
//   Columns: Product (name / tamil name) | Live Stock (Opening) | Manual Stock (Closing)
// ─────────────────────────────────────────────────────────────────────────────
class _HistoryRow {
  final String productName;
  final String tamilName;
  final double liveOpeningStock; // live_stock.opening_stock
  final double manualClosingStock; // manual_stock.closing_stock

  _HistoryRow({
    required this.productName,
    required this.tamilName,
    required this.liveOpeningStock,
    required this.manualClosingStock,
  });

  factory _HistoryRow.fromJson(Map<String, dynamic> j) {
    final live = (j['live_stock'] as Map?)?.cast<String, dynamic>() ?? {};
    final manual = (j['manual_stock'] as Map?)?.cast<String, dynamic>() ?? {};
    return _HistoryRow(
      productName:
          (j['display_name'] ?? j['product_name'] ?? '').toString().trim(),
      tamilName: j['tamil_name']?.toString() ?? '',
      liveOpeningStock: _numVal(live['opening_stock']),
      manualClosingStock: _numVal(manual['closing_stock']),
    );
  }
}

class _StockHistoryScreen extends StatefulWidget {
  const _StockHistoryScreen();
  @override
  State<_StockHistoryScreen> createState() => _StockHistoryScreenState();
}

class _StockHistoryScreenState extends State<_StockHistoryScreen> {
  final _api = ApiService();
  static const int _perPage = 50;

  bool _loading = true;
  String? _error;
  int _page = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  List<_HistoryRow> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _fmt(double v) => v.toStringAsFixed(v == v.truncateToDouble() ? 0 : 2);

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.callApi(
        requestTag: 'product_stock_list',
        vcon: {
          'stock_type': 'manual_today',
          'page': _page,
          'per_page': _perPage,
        },
      );
      final content = data['content'];
      if (content == null) throw Exception('Invalid response');
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }

      final rows = <_HistoryRow>[];
      for (final cat in (content['categories'] as List? ?? [])) {
        for (final p in (cat['products'] as List? ?? [])) {
          rows.add(_HistoryRow.fromJson(Map<String, dynamic>.from(p as Map)));
        }
      }

      final pg = content['pagination'] as Map? ?? {};
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _page = int.tryParse('${pg['current_page']}') ?? _page;
        _totalPages = int.tryParse('${pg['total_pages']}') ?? 1;
        _totalRecords = int.tryParse('${pg['total_records']}') ?? rows.length;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Widget _hdr(String t) => Text(
    t,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w800,
      color: _kInk,
    ),
  );

  Widget _table() {
    const borderColor = Color(0xFFCBD5E1); // soft slate-300
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: DataTable(
        border: TableBorder(
          horizontalInside: BorderSide(color: borderColor, width: 1),
          verticalInside: BorderSide(color: borderColor, width: 1),
        ),
        headingRowColor: MaterialStateProperty.all(_kAccentBg),
        headingRowHeight: 44,
        dataRowMinHeight: 52,
        dataRowMaxHeight: 68,
        columnSpacing: 16,
        horizontalMargin: 14,
        dividerThickness: 0,
        columns: [
          DataColumn(label: _hdr('Product')),
          DataColumn(label: _hdr('Live Stock\n(Opening)'), numeric: true),
          DataColumn(label: _hdr('Manual Stock\n(Closing)'), numeric: true),
        ],
        rows: [
          for (final r in _rows)
            DataRow(
              cells: [
                DataCell(
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.46,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.productName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _kInk,
                          ),
                        ),
                        if (r.tamilName.isNotEmpty)
                          Text(
                            r.tamilName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: _kSubtext,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    _fmt(r.liveOpeningStock),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _kInfo,
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    _fmt(r.manualClosingStock),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _kPrimary,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: _LoadingPulse());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: _kDanger,
                size: 40,
              ),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kInk, fontSize: 13),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: _kWhite,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_rows.isEmpty) {
      return const Center(
        child: Text(
          'No stock entries found for today',
          style: TextStyle(color: _kSubtext, fontSize: 14),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: _table(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kWhite,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Stock History',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _kBorder),
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: _kWhite,
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            child: Text(
              "Today's manual entries · $_totalRecords product(s)",
              style: const TextStyle(
                fontSize: 12,
                color: _kSubtext,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(child: _body()),
          if (_totalPages > 1)
            SafeArea(
              top: false,
              child: Container(
                color: _kWhite,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _PageBtn(
                      icon: Icons.chevron_left_rounded,
                      enabled: _page > 1 && !_loading,
                      onTap: () {
                        _page--;
                        _load();
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'Page $_page / $_totalPages',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _kInk,
                        ),
                      ),
                    ),
                    _PageBtn(
                      icon: Icons.chevron_right_rounded,
                      enabled: _page < _totalPages && !_loading,
                      onTap: () {
                        _page++;
                        _load();
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
