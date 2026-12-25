import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import '../Users/UserSubscriptionScreen.dart';

// ─── Design Tokens ─────────────────────────────────────────────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kCard = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB);
const Color _kPrimaryLight = Color(0xFF60A5FA);
const Color _kPrimaryDark = Color(0xFF1D4ED8);
const Color _kPrimaryDeep = Color(0xFF6C4EFF);
const Color _kSubtextLight = Color(0xFFB0B8C8);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kInfo = Color(0xFF3B82F6);
const Color _kGray = Color(0xFF6B7280);
const Color _kGrayLight = Color(0xFFE5E7EB);

const double _kRadius = 12.0;
const double _kCardRadius = 16.0;

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

class Customer {
  final String user;
  final String userId;
  final String userName;

  Customer({required this.user, required this.userId, required this.userName});

  factory Customer.fromJson(Map<String, dynamic> json) {
    final user = json['user']?.toString() ?? '';
    final parts = user.split(',');
    return Customer(
      user: user,
      userId: parts.length > 1 ? parts[1].trim() : '',
      userName: parts.length > 0 ? parts[0].trim() : '',
    );
  }

  @override
  String toString() => user;
}

class SubscriptionData {
  final String subscriptionId;
  final String userId;
  final String productName;
  final String productCategoryName;
  final String productCategoryId;
  final String qty;
  final String unitName;
  final String noon;
  final String status;
  final String subscriptionStatus;
  final String packetQuarter;
  final String packetHalf;
  final String packetFull;
  final String orderIntervalName;
  final String productId;
  final String qsProductId;
  final String currentStatus;
  final String currentStatusLabel;

  SubscriptionData({
    required this.subscriptionId,
    required this.userId,
    required this.productName,
    required this.productCategoryName,
    required this.productCategoryId,
    required this.qty,
    required this.unitName,
    required this.noon,
    required this.status,
    required this.subscriptionStatus,
    required this.packetQuarter,
    required this.packetHalf,
    required this.packetFull,
    required this.orderIntervalName,
    required this.productId,
    required this.qsProductId,
    required this.currentStatus,
    required this.currentStatusLabel,
  });

  factory SubscriptionData.fromJson(Map<String, dynamic> json) {
    return SubscriptionData(
      subscriptionId: json['subscription_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      productName: json['product_name']?.toString() ?? '',
      productCategoryName: json['product_category_name']?.toString() ?? '',
      productCategoryId: json['product_category_id']?.toString() ?? '',
      qty: json['qty']?.toString() ?? '',
      unitName: json['unit_name']?.toString() ?? '',
      noon: json['noon']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      subscriptionStatus: json['subscription_status']?.toString() ?? '',
      packetQuarter: json['packet_quarter']?.toString() ?? '',
      packetHalf: json['packet_half']?.toString() ?? '',
      packetFull: json['packet_full']?.toString() ?? '',
      orderIntervalName: json['order_interval_name']?.toString() ?? '',
      productId: json['product_id']?.toString() ?? '',
      qsProductId: json['qs_product_id']?.toString() ?? '',
      currentStatus: json['current_status']?.toString() ?? '',
      currentStatusLabel: json['current_status_label']?.toString() ?? '',
    );
  }
}

class ChangeLogHistoryItem {
  final String changeLogId;
  final String userId;
  final String userName;
  final String productName;
  final String productId;
  final String requestedQty;
  final String status;
  final String packetQuarter;
  final String packetHalf;
  final String packetFull;
  final String type;
  final String productCategoryId;
  final String qsProductId;
  final String slotId;
  final String slotName;

  ChangeLogHistoryItem({
    required this.changeLogId,
    required this.userId,
    required this.productName,
    required this.productId,
    required this.requestedQty,
    required this.status,
    required this.packetQuarter,
    required this.packetHalf,
    required this.packetFull,
    required this.type,
    required this.productCategoryId,
    required this.userName,
    required this.qsProductId,
    this.slotId = '',
    this.slotName = '',
  });

  factory ChangeLogHistoryItem.fromJson(Map<String, dynamic> json) {
    return ChangeLogHistoryItem(
      changeLogId: json['change_log_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      userName: json['user_name']?.toString() ?? '',
      productName: json['product_name']?.toString() ?? '',
      productId: json['product_id']?.toString() ?? '',
      requestedQty: json['requested_qty']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      packetQuarter: json['packet_quarter']?.toString() ?? '',
      packetHalf: json['packet_half']?.toString() ?? '',
      packetFull: json['packet_full']?.toString() ?? '',
      type: json['type']?.toString() ?? '',
      productCategoryId: json['product_category_id']?.toString() ?? '',
      qsProductId: json['qs_product_id']?.toString() ?? '',
      slotId: json['slot_id']?.toString() ?? '',
      slotName: json['slot_name']?.toString() ?? '',
    );
  }
}

class _ChangeLogPagination {
  final int currentPage;
  final int totalPages;
  final int totalRecords;
  final bool hasNextPage;
  final bool hasPreviousPage;

  _ChangeLogPagination({
    required this.currentPage,
    required this.totalPages,
    required this.totalRecords,
    required this.hasNextPage,
    required this.hasPreviousPage,
  });

  factory _ChangeLogPagination.fromJson(Map<String, dynamic> j) =>
      _ChangeLogPagination(
        currentPage: int.tryParse(j['current_page']?.toString() ?? '1') ?? 1,
        totalPages: int.tryParse(j['total_pages']?.toString() ?? '1') ?? 1,
        totalRecords: int.tryParse(j['total_records']?.toString() ?? '0') ?? 0,
        hasNextPage: j['has_next_page'] == true || j['has_next_page'] == 1,
        hasPreviousPage:
            j['has_previous_page'] == true || j['has_previous_page'] == 1,
      );
}

class ProductCategory {
  final String categoryId;
  final String categoryName;

  ProductCategory({required this.categoryId, required this.categoryName});

  factory ProductCategory.fromJson(Map<String, dynamic> json) {
    return ProductCategory(
      categoryId: json['category_id']?.toString() ?? '',
      categoryName: json['category_name']?.toString() ?? '',
    );
  }
}

class ProductListData {
  final String productId;
  final String productName;
  final String qsProductId;
  final String qsProductName;
  final String unitId;
  final String unit;
  final String categoryId;
  final String qsQty;

  ProductListData({
    required this.productId,
    required this.productName,
    required this.qsProductId,
    required this.qsProductName,
    required this.unitId,
    required this.unit,
    required this.categoryId,
    required this.qsQty,
  });

  factory ProductListData.fromJson(Map<String, dynamic> json) {
    return ProductListData(
      productId: json['product_id']?.toString() ?? '',
      productName: json['product_name']?.toString() ?? '',
      qsProductId: json['qs_product_id']?.toString() ?? '',
      qsProductName: json['qs_product_name']?.toString() ?? '',
      unitId: json['unit_id']?.toString() ?? '',
      unit: json['unit']?.toString() ?? '',
      categoryId: json['category_id']?.toString() ?? '',
      qsQty: json['qs_qty']?.toString() ?? '',
    );
  }
}

class SlotOption {
  final String slotId;
  final String slotName;
  final String startTimeFormatted;
  final String endTimeFormatted;

  const SlotOption({
    required this.slotId,
    required this.slotName,
    this.startTimeFormatted = '',
    this.endTimeFormatted = '',
  });

  String get timeRange => '$startTimeFormatted – $endTimeFormatted';

  factory SlotOption.fromJson(Map<String, dynamic> json) => SlotOption(
    slotId: json['slot_id']?.toString() ?? '',
    slotName: json['slot_name']?.toString() ?? '',
    startTimeFormatted: json['start_time_formatted']?.toString() ?? '',
    endTimeFormatted: json['end_time_formatted']?.toString() ?? '',
  );
}

class UnitsListData {
  final String unitId;
  final String unitName;

  UnitsListData({required this.unitId, required this.unitName});

  factory UnitsListData.fromJson(Map<String, dynamic> json) {
    return UnitsListData(
      unitId: json['unit_id']?.toString() ?? '',
      unitName: json['unit_name']?.toString() ?? '',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// API SERVICE
// ─────────────────────────────────────────────────────────────────────────────

class ChangeLogApiService {
  final ApiService _api = ApiService();
  String? _employeeId;

  Future<void> initEmployee() async {
    try {
      final profile = await _api.getEmployeeProfile();
      _employeeId = profile['employee_id']?.toString();
    } catch (e) {
      print('Error loading employee: $e');
    }
  }

  Future<String> _getAndroidId() async {
    // In Flutter, use device_info_plus or similar
    return 'android_id_placeholder';
  }

  Future<String> _getDeviceId() async {
    return 'device_id_placeholder';
  }

  Map<String, dynamic> _buildRequest(
    String requestTag,
    Map<String, dynamic>? vcon,
  ) {
    return {
      'redir': {'for': 'app', 'request': requestTag, 'vcode': '1.0'},
      'acon': {
        'employee_id': _employeeId ?? '',
        'android_id': _getAndroidId(),
        'device_id': _getDeviceId(),
      },
      'vcon': vcon ?? {},
    };
  }

  // ── API: Get Change Log User List ──
  Future<List<Customer>> getChangeLogUserList() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_change_log_user_list',
        vcon: {},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['customers'] as List? ?? [];
        return list.map((e) => Customer.fromJson(e)).toList();
      }
      return [];
    } catch (e) {
      print('Error fetching user list: $e');
      return [];
    }
  }

  // ── API: Get Slots (filter dropdown) ──
  Future<List<SlotOption>> getSlots() async {
    try {
      final list = await _api.getSlots();
      return list.map((e) => SlotOption.fromJson(e)).toList();
    } catch (e) {
      print('Error fetching slots: $e');
      return [];
    }
  }

  // ── API: Get Change Log History (paginated) ──
  Future<Map<String, dynamic>> getChangeLogHistory(
    String date, {
    String? slotId,
    int page = 1,
    int limit = 10,
    String search = '',
  }) async {
    try {
      final vcon = <String, dynamic>{
        'change_log_date': date,
        'page': page,
        'limit': limit,
      };
      if (slotId != null && slotId.isNotEmpty) vcon['slot_id'] = slotId;
      if (search.isNotEmpty) vcon['search'] = search;
      final data = await _api.callApi(
        requestTag: 'get_change_log_history',
        vcon: vcon,
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['change_log_history'] as List? ?? [];
        final items =
            list.map((e) => ChangeLogHistoryItem.fromJson(e)).toList();
        _ChangeLogPagination? pagination;
        if (data['content']['pagination'] != null) {
          pagination = _ChangeLogPagination.fromJson(
            data['content']['pagination'],
          );
        }
        return {'items': items, 'pagination': pagination};
      }
      return {'items': <ChangeLogHistoryItem>[], 'pagination': null};
    } catch (e) {
      print('Error fetching history: $e');
      return {'items': <ChangeLogHistoryItem>[], 'pagination': null};
    }
  }

  // ── API: Get User Subscription Status ──
  Future<List<SubscriptionData>> getUserSubscriptionStatus(
    String userId,
    String userName,
  ) async {
    try {
      final data = await _api.callApi(
        requestTag: 'user_list_subs_status',
        vcon: {'user_id': userId, 'user_name': userName},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['subscription'] as List? ?? [];
        return list.map((e) => SubscriptionData.fromJson(e)).toList();
      }
      return [];
    } catch (e) {
      print('Error fetching subscriptions: $e');
      return [];
    }
  }

  // ── API: Add Change Log ──
  Future<Map<String, dynamic>> addChangeLog(Map<String, dynamic> vcon) async {
    try {
      final data = await _api.callApi(requestTag: 'add_change_log', vcon: vcon);
      return data;
    } catch (e) {
      print('Error adding change log: $e');
      return {
        'content': {'error': true, 'message': e.toString()},
      };
    }
  }

  // ── API: Get User Subscription List (Non-Subs) ──
  Future<List<SubscriptionData>> getUserSubscriptionList(String userId) async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_user_subscription_list',
        vcon: {'user_id': userId},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['subscription'] as List? ?? [];
        return list.map((e) => SubscriptionData.fromJson(e)).toList();
      }
      return [];
    } catch (e) {
      print('Error fetching subscription list: $e');
      return [];
    }
  }

  // ── API: Get Product Category List ──
  Future<List<ProductCategory>> getProductCategoryList() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: {},
      );

      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['product_category'] as List? ?? [];
        return list.map((e) => ProductCategory.fromJson(e)).toList();
      }
      return [];
    } catch (e) {
      print('Error fetching categories: $e');
      return [];
    }
  }

  // ── API: Get Product List ──
  Future<List<ProductListData>> getProductList() async {
    try {
      final data = await _api.callApi(requestTag: 'get_product_list', vcon: {});

      if (data['content'] != null && data['content']['error'] != true) {
        final list = data['content']['products'] as List? ?? [];
        return list.map((e) => ProductListData.fromJson(e)).toList();
      }
      return [];
    } catch (e) {
      print('Error fetching products: $e');
      return [];
    }
  }

  // ── API: Add Non-Subs Change Log ──
  Future<Map<String, dynamic>> addNonSubsChangeLog(
    Map<String, dynamic> vcon,
  ) async {
    try {
      final data = await _api.callApi(
        requestTag: 'add_non_subs_change_log',
        vcon: vcon,
      );
      return data;
    } catch (e) {
      print('Error adding non-subs change log: $e');
      return {
        'content': {'error': true, 'message': e.toString()},
      };
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN: ChangeLogScreen
// ─────────────────────────────────────────────────────────────────────────────

class ChangeLogScreen extends StatefulWidget {
  const ChangeLogScreen({super.key});

  @override
  State<ChangeLogScreen> createState() => _ChangeLogScreenState();
}

class _ChangeLogScreenState extends State<ChangeLogScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'Modifier';
  final ChangeLogApiService _apiService = ChangeLogApiService();

  // State
  List<ChangeLogHistoryItem> _changeLogs = [];
  List<Customer> _customers = [];

  bool _loading = false;
  bool _refreshing = false;
  String? _error;

  // Date & Slot
  DateTime _selectedDateTime = DateTime.now();
  String _selectedDate = '';
  String _selectedDBDate = '';

  List<SlotOption> _slots = [];
  SlotOption? _selectedSlot;
  bool _loadingSlots = false;

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 10;

  // Search
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Timer? _debounce;

  // Employee
  String _employeeId = '';

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    await _apiService.initEmployee();
    _setDefaultDate();
    await _loadSlots();
    await _loadUserList();
    await _loadChangeLogs();
  }

  void _setDefaultDate() {
    final now = DateTime.now();
    final sdf = DateFormat('dd/MM/yyyy');
    final dbsdf = DateFormat('yyyy-MM-dd');

    setState(() {
      _selectedDateTime = now;
      _selectedDate = sdf.format(now);
      _selectedDBDate = dbsdf.format(now);
    });
  }

  Future<void> _loadSlots() async {
    setState(() => _loadingSlots = true);
    try {
      final slots = await _apiService.getSlots();
      if (!mounted) return;
      setState(() {
        _slots = slots;
        _loadingSlots = false;
      });
    } catch (e) {
      print('Error loading slots: $e');
      if (!mounted) return;
      setState(() => _loadingSlots = false);
    }
  }

  Future<void> _loadUserList() async {
    try {
      final customers = await _apiService.getChangeLogUserList();
      setState(() {
        _customers = customers;
      });
    } catch (e) {
      print('Error loading users: $e');
    }
  }

  Future<void> _loadChangeLogs({bool resetPage = false}) async {
    if (resetPage) _currentPage = 1;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _apiService.getChangeLogHistory(
        _selectedDBDate,
        slotId: _selectedSlot?.slotId,
        page: _currentPage,
        limit: _perPage,
        search: _searchQuery,
      );

      final logs = result['items'] as List<ChangeLogHistoryItem>;
      final pagination = result['pagination'] as _ChangeLogPagination?;

      setState(() {
        _changeLogs = logs;
        if (pagination != null) {
          _currentPage = pagination.currentPage;
          _totalPages = pagination.totalPages;
          _totalRecords = pagination.totalRecords;
        } else {
          _totalPages = 1;
          _totalRecords = logs.length;
        }
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      setState(() => _searchQuery = query.trim());
      _loadChangeLogs(resetPage: true);
    });
  }

  void _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _kPrimary),
            ),
            child: child!,
          ),
    );

    if (picked != null) {
      _applyDate(picked);
    }
  }

  void _prevDate() {
    _applyDate(_selectedDateTime.subtract(const Duration(days: 1)));
  }

  void _nextDate() {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    if (_selectedDateTime.isBefore(
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
    )) {
      _applyDate(_selectedDateTime.add(const Duration(days: 1)));
    }
  }

  void _applyDate(DateTime date) {
    final sdf = DateFormat('dd/MM/yyyy');
    final dbsdf = DateFormat('yyyy-MM-dd');
    setState(() {
      _selectedDateTime = date;
      _selectedDate = sdf.format(date);
      _selectedDBDate = dbsdf.format(date);
    });
    _loadChangeLogs(resetPage: true);
  }

  void _onSlotChanged(SlotOption? slot) {
    HapticFeedback.selectionClick();
    setState(() => _selectedSlot = slot);
    _loadChangeLogs(resetPage: true);
  }

  String get _selectedSlotLabel =>
      _selectedSlot == null ? 'All Slots' : _selectedSlot!.slotName;

  void _showChooseCustomerDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _CustomerPickerSheet(
            customers: _customers,
            onSelected: (Customer selection) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder:
                      (_) => UserSubscriptionScreen(
                        userId: selection.userId,
                        userName: selection.userName,
                        mobileNumber: '',
                      ),
                ),
              );
            },
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildAppBar(),
            _buildFilterBar(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  // ── Header: back arrow → gradient icon tile → title → actions
  // (same layout as the Packing screen header) ──────────────────────────────
  Widget _buildAppBar() {
    final hasPrev = _currentPage > 1;
    final hasNext = _currentPage < _totalPages;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _kWhite,
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _kInk, size: 24),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_kPrimary, _kPrimaryDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.history_rounded, size: 18, color: _kWhite),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Change Log',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _kInk,
                letterSpacing: -0.3,
              ),
            ),
          ),
          if (_totalPages > 1) ...[
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_left_rounded,
                size: 26,
                color: hasPrev ? _kPrimary : _kSubtextLight,
              ),
              onPressed:
                  hasPrev && !_loading
                      ? () {
                        setState(() => _currentPage--);
                        _loadChangeLogs();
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
                size: 26,
                color: hasNext ? _kPrimary : _kSubtextLight,
              ),
              onPressed:
                  hasNext && !_loading
                      ? () {
                        setState(() => _currentPage++);
                        _loadChangeLogs();
                      }
                      : null,
            ),
          ],
          IconButton(
            icon: const Icon(Icons.add_rounded, color: _kPrimary),
            onPressed: _showChooseCustomerDialog,
            tooltip: 'Add Change Log',
          ),
        ],
      ),
    );
  }

  // ── Combined filter bar (Row1: date nav + AM/PM toggle, Row2: search) ────────
  Widget _buildFilterBar() {
    // formatted date label
    final months = [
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
    final d = _selectedDateTime;
    final dateLabel = '${d.day} ${months[d.month - 1]} ${d.year}';

    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Row 1: Date navigator + AM/PM toggle ──────────────────────────
          Row(
            children: [
              // Date navigator pill
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: _kBorder),
                    borderRadius: BorderRadius.circular(10),
                    color: _kBg,
                  ),
                  child: Row(
                    children: [
                      // ← prev day
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _prevDate();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          child: const Icon(
                            Icons.chevron_left_rounded,
                            size: 20,
                            color: _kPrimary,
                          ),
                        ),
                      ),
                      // Centre: calendar icon + date label (tappable)
                      Expanded(
                        child: GestureDetector(
                          onTap: _pickDate,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 15,
                                color: _kPrimary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                dateLabel,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _kInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // → next day
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _nextDate();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          child: const Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: _kPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Slot filter dropdown (replaces the old AM/PM toggle)
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: PopupMenuButton<SlotOption?>(
                    enabled: !_loadingSlots,
                    onSelected: _onSlotChanged,
                    offset: const Offset(0, 40),
                    color: _kWhite,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: _kBorder),
                    ),
                    itemBuilder: (ctx) {
                      return [
                        PopupMenuItem<SlotOption?>(
                          value: null,
                          child: Text(
                            'All Slots',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  _selectedSlot == null
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                              color: _selectedSlot == null ? _kPrimary : _kInk,
                            ),
                          ),
                        ),
                        for (final s in _slots)
                          PopupMenuItem<SlotOption?>(
                            value: s,
                            child: Text(
                              s.slotName,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight:
                                    _selectedSlot?.slotId == s.slotId
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                color:
                                    _selectedSlot?.slotId == s.slotId
                                        ? _kPrimary
                                        : _kInk,
                              ),
                            ),
                          ),
                      ];
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _kBg,
                        border: Border.all(color: _kBorder),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _loadingSlots
                              ? const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                  color: _kPrimary,
                                ),
                              )
                              : const Icon(
                                Icons.schedule_rounded,
                                size: 14,
                                color: _kPrimary,
                              ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _selectedSlotLabel,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _kInk,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.expand_more_rounded,
                            size: 16,
                            color: _kSubtext,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // ── Row 2: Search ─────────────────────────────────────────────────
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            style: const TextStyle(fontSize: 13, color: _kInk),
            decoration: InputDecoration(
              hintText: 'Search by customer name or ID…',
              hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 18,
                color: _kSubtext,
              ),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _searchController,
                builder:
                    (_, val, __) =>
                        val.text.isNotEmpty
                            ? GestureDetector(
                              onTap: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                              child: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _kSubtext,
                              ),
                            )
                            : const SizedBox.shrink(),
              ),
              filled: true,
              fillColor: _kBg,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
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
                borderSide: const BorderSide(color: _kPrimary, width: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }

    if (_error != null) {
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
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kSubtext, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loadChangeLogs,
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

    if (_changeLogs.isEmpty) {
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
              'No change logs found',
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

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      itemCount: _changeLogs.length,
      itemBuilder: (_, index) {
        final log = _changeLogs[index];
        return _ChangeLogCard(log: log);
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CUSTOMER PICKER BOTTOM SHEET
// ─────────────────────────────────────────────────────────────────────────────

class _CustomerPickerSheet extends StatefulWidget {
  final List<Customer> customers;
  final ValueChanged<Customer> onSelected;

  const _CustomerPickerSheet({
    required this.customers,
    required this.onSelected,
  });

  @override
  State<_CustomerPickerSheet> createState() => _CustomerPickerSheetState();
}

class _CustomerPickerSheetState extends State<_CustomerPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<Customer> _filtered = [];

  @override
  void initState() {
    super.initState();
    _filtered = widget.customers;
    _searchCtrl.addListener(_onSearch);
  }

  @override
  void dispose() {
    _searchCtrl.removeListener(_onSearch);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearch() {
    final q = _searchCtrl.text.toLowerCase();
    setState(() {
      _filtered =
          q.isEmpty
              ? widget.customers
              : widget.customers.where((c) {
                return c.userName.toLowerCase().contains(q) ||
                    c.userId.toLowerCase().contains(q);
              }).toList();
    });
  }

  String _initials(String name) {
    final parts = name.trim().split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  Color _avatarColor(String userId) {
    const colors = [
      Color(0xFF3B6FFF),
      Color(0xFF10B981),
      Color(0xFFF59E0B),
      Color(0xFFEF4444),
      Color(0xFF8B5CF6),
      Color(0xFF06B6D4),
      Color(0xFFEC4899),
    ];
    final idx = userId.hashCode.abs() % colors.length;
    return colors[idx];
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(bottom: bottomPad),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Drag handle ─────────────────────────────────────────────────
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 4),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _kBorder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),

          // ── Header ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.09),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.people_alt_rounded,
                    size: 20,
                    color: _kPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Select Customer',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                    Text(
                      '${widget.customers.length} customers',
                      style: const TextStyle(fontSize: 11, color: _kSubtext),
                    ),
                  ],
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _kBg,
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

          // ── Search field ─────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              autofocus: true,
              style: const TextStyle(fontSize: 14, color: _kInk),
              decoration: InputDecoration(
                hintText: 'Search by name or ID…',
                hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: _kSubtext,
                ),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _searchCtrl,
                  builder:
                      (_, val, __) =>
                          val.text.isNotEmpty
                              ? GestureDetector(
                                onTap: () => _searchCtrl.clear(),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: _kSubtext,
                                ),
                              )
                              : const SizedBox.shrink(),
                ),
                filled: true,
                fillColor: _kBg,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _kPrimary, width: 1.5),
                ),
              ),
            ),
          ),

          // ── Results count ─────────────────────────────────────────────────
          if (_searchCtrl.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                children: [
                  Text(
                    '${_filtered.length} result${_filtered.length == 1 ? "" : "s"}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: _kSubtext,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),

          const Divider(height: 1, color: _kBorder),

          // ── Customer list ─────────────────────────────────────────────────
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.5,
            ),
            child:
                _filtered.isEmpty
                    ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        children: [
                          Icon(
                            Icons.search_off_rounded,
                            size: 40,
                            color: _kBorder,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'No customers found',
                            style: TextStyle(color: _kSubtext, fontSize: 13),
                          ),
                        ],
                      ),
                    )
                    : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: _filtered.length,
                      separatorBuilder:
                          (_, __) => const Divider(
                            height: 1,
                            color: _kBorder,
                            indent: 68,
                          ),
                      itemBuilder: (_, i) {
                        final c = _filtered[i];
                        final color = _avatarColor(c.userId);
                        final shortId =
                            c.userId.contains('_')
                                ? c.userId.substring(
                                  c.userId.lastIndexOf('_') + 1,
                                )
                                : c.userId;
                        return InkWell(
                          onTap: () {
                            Navigator.pop(context);
                            widget.onSelected(c);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                // Avatar circle with initials
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: color.withOpacity(0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Text(
                                      _initials(c.userName),
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: color,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                // Name + ID
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.userName,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: _kInk,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        shortId,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: _kSubtext,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // Chevron
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: _kSubtext,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
          ),

          // ── Safe area bottom ─────────────────────────────────────────────
          SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CHANGE LOG CARD WIDGET  (ProjectionScreen-style)
// ─────────────────────────────────────────────────────────────────────────────

class _ChangeLogCard extends StatelessWidget {
  final ChangeLogHistoryItem log;

  const _ChangeLogCard({required this.log});

  // ── Product-type helpers ──────────────────────────────────────────────────
  static const Color _cowMilkBg = Color(0xFFE8F5E9);
  static const Color _buffaloMilkBg = Color(0xFFFFF3E0);
  static const Color _accentSoft = Color(0xFFEAEEFF);

  bool get _isMilk => log.productCategoryId == 'PCID_00001';
  bool get _isCow => log.qsProductId == 'QPID_00001';
  bool get _isBuffalo => log.qsProductId == 'QPID_00002';

  Color get _iconBg {
    if (!_isMilk) return _accentSoft;
    if (_isCow) return _cowMilkBg;
    if (_isBuffalo) return _buffaloMilkBg;
    return _accentSoft;
  }

  Color get _packetStripBg {
    if (_isCow) return _cowMilkBg;
    if (_isBuffalo) return _buffaloMilkBg;
    return _accentSoft;
  }

  Color get _packetColor {
    if (_isCow) return Colors.green;
    if (_isBuffalo) return Colors.orange;
    return _kPrimary;
  }

  Widget _iconWidget() {
    if (_isCow) return const Text('🐄', style: TextStyle(fontSize: 20));
    if (_isBuffalo) return const Text('🐃', style: TextStyle(fontSize: 20));
    return const Icon(Icons.shopping_bag_outlined, size: 18, color: _kPrimary);
  }

  @override
  Widget build(BuildContext context) {
    final isStop = log.status == 'Stop';
    final statusColor = isStop ? _kDanger : _kSuccess;

    final pq = int.tryParse(log.packetQuarter) ?? 0;
    final ph = int.tryParse(log.packetHalf) ?? 0;
    final pf = int.tryParse(log.packetFull) ?? 0;

    final userIdShort =
        log.userId.contains('_')
            ? log.userId.substring(log.userId.lastIndexOf('_') + 1)
            : log.userId;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color: _kInk.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header row: icon + customer name + status badge ──────────
            Row(
              children: [
                // Product icon container (matches ProjectionCard style)
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: _iconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(child: _iconWidget()),
                ),
                const SizedBox(width: 12),
                // Customer name + short ID
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        log.userName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _kInk,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        userIdShort,
                        style: const TextStyle(fontSize: 11, color: _kSubtext),
                      ),
                    ],
                  ),
                ),
                // Status badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.09),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: statusColor.withOpacity(0.25)),
                  ),
                  child: Text(
                    log.status,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),
            const Divider(color: _kBorder, height: 1),
            const SizedBox(height: 12),

            // ── Product row: name label + qty ─────────────────────────────
            Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Product',
                        style: TextStyle(fontSize: 10, color: _kSubtext),
                      ),
                      Text(
                        log.productName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: _kInk,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                // Slot (centered)
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Text(
                        'Slot',
                        style: TextStyle(fontSize: 10, color: _kSubtext),
                      ),
                      Text(
                        log.slotName.isNotEmpty ? log.slotName : '-',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: log.slotName.isNotEmpty ? _kInk : _kSubtext,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        'Qty',
                        style: TextStyle(fontSize: 10, color: _kSubtext),
                      ),
                      Text(
                        log.requestedQty,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _kPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ── Packet breakdown strip (milk only) ────────────────────────
            if (_isMilk) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _packetStripBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _packetBadge('¼ Ltr', pq),
                    Container(
                      width: 1,
                      height: 30,
                      color: _packetColor.withOpacity(0.2),
                    ),
                    _packetBadge('½ Ltr', ph),
                    Container(
                      width: 1,
                      height: 30,
                      color: _packetColor.withOpacity(0.2),
                    ),
                    _packetBadge('1 Ltr', pf),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _packetBadge(String label, int count) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _packetColor,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: _packetColor.withOpacity(0.7),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ADD CHANGE LOG SCREEN (Subscription)
// ─────────────────────────────────────────────────────────────────────────────

class AddChangeLogScreen extends StatefulWidget {
  final String userId;
  final String userName;
  final ChangeLogApiService apiService;

  const AddChangeLogScreen({
    super.key,
    required this.userId,
    required this.userName,
    required this.apiService,
  });

  @override
  State<AddChangeLogScreen> createState() => _AddChangeLogScreenState();
}

class _AddChangeLogScreenState extends State<AddChangeLogScreen> {
  List<SubscriptionData> _subscriptions = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSubscriptions();
  }

  Future<void> _loadSubscriptions() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final subs = await widget.apiService.getUserSubscriptionStatus(
        widget.userId,
        widget.userName,
      );

      setState(() {
        _subscriptions = subs;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kWhite,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Add Change Log',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.2,
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              showDialog(
                context: context,
                barrierDismissible: false,
                builder:
                    (_) => AddNonSubsChangeLogScreen(
                      userId: widget.userId,
                      userName: widget.userName,
                      apiService: widget.apiService,
                    ),
              );
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Non-Sub'),
            style: TextButton.styleFrom(foregroundColor: _kPrimary),
          ),
        ],
        // ── Divider directly under the title row ──────────────────────────
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _kBorder),
        ),
      ),
      body: Column(
        children: [_buildUserInfoStrip(), Expanded(child: _buildBody())],
      ),
    );
  }

  // ── User-info badge strip (separated section under the header) ───────────
  Widget _buildUserInfoStrip() {
    final shortId =
        widget.userId.length > 5 ? widget.userId.substring(5) : widget.userId;
    return Container(
      width: double.infinity,
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Centered pill badge: avatar + name • id
          Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
            decoration: BoxDecoration(
              color: _kPrimary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: _kPrimary.withOpacity(0.18)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: _kPrimary,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    size: 15,
                    color: _kWhite,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  widget.userName,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(width: 6),
                Container(
                  width: 3,
                  height: 3,
                  decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.5),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  shortId,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _kPrimary.withOpacity(0.85),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Divider separating the badge section from the list body below
          Container(height: 1, color: _kBorder),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: _kDanger),
              const SizedBox(height: 16),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kSubtext),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _loadSubscriptions,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_subscriptions.isEmpty) {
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
                Icons.inbox_rounded,
                color: _kSubtext,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No subscriptions found',
              style: TextStyle(
                color: _kSubtext,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () {
                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder:
                      (_) => AddNonSubsChangeLogScreen(
                        userId: widget.userId,
                        userName: widget.userName,
                        apiService: widget.apiService,
                      ),
                );
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Non-Subscription Product'),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      itemCount: _subscriptions.length,
      itemBuilder: (_, index) {
        final sub = _subscriptions[index];
        return _SubscriptionCard(
          subscription: sub,
          userName: widget.userName,
          onEdit: () {
            _showUpdateDialog(sub);
          },
        );
      },
    );
  }

  void _showUpdateDialog(SubscriptionData item) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => _UpdateChangeLogDialog(
            subscription: item,
            userName: widget.userName,
            apiService: widget.apiService,
            onSuccess: _loadSubscriptions,
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SUBSCRIPTION CARD WIDGET
// ─────────────────────────────────────────────────────────────────────────────

class _SubscriptionCard extends StatelessWidget {
  final SubscriptionData subscription;
  final String userName;
  final VoidCallback onEdit;

  const _SubscriptionCard({
    required this.subscription,
    required this.userName,
    required this.onEdit,
  });

  // ── Product-type helpers ──────────────────────────────────────────────────
  bool get _isMilk =>
      subscription.productCategoryName.toLowerCase().contains('milk') ||
      subscription.productCategoryId == 'PCID_00001' ||
      subscription.productId == 'PID_00001';

  bool get _isCow => subscription.qsProductId == 'QPID_00001';
  bool get _isBuffalo => subscription.qsProductId == 'QPID_00002';

  Color get _iconBg {
    if (!_isMilk) return const Color(0xFFEAEEFF);
    if (_isCow) return const Color(0xFFE8F5E9);
    if (_isBuffalo) return const Color(0xFFFFF3E0);
    return const Color(0xFFEAEEFF);
  }

  Color get _packetStripBg {
    if (_isCow) return const Color(0xFFE8F5E9);
    if (_isBuffalo) return const Color(0xFFFFF3E0);
    return const Color(0xFFEAEEFF);
  }

  Color get _packetColor {
    if (_isCow) return Colors.green;
    if (_isBuffalo) return Colors.orange;
    return _kPrimary;
  }

  Widget _iconWidget() {
    if (_isCow) return const Text('🐄', style: TextStyle(fontSize: 20));
    if (_isBuffalo) return const Text('🐃', style: TextStyle(fontSize: 20));
    return const Icon(Icons.shopping_bag_outlined, size: 18, color: _kPrimary);
  }

  // ── Current-status strip color ────────────────────────────────────────────
  Color get _currentStatusColor {
    final s = subscription.currentStatus.toLowerCase();
    if (s == 'start') return _kSuccess;
    if (s == 'stop') return _kDanger;
    if (s == 'skip') return _kWarning;
    return _kSubtext;
  }

  @override
  Widget build(BuildContext context) {
    final isStart = subscription.status == 'Start';
    final statusColor = isStart ? _kSuccess : _kDanger;

    final pq = int.tryParse(subscription.packetQuarter) ?? 0;
    final ph = int.tryParse(subscription.packetHalf) ?? 0;
    final pf = int.tryParse(subscription.packetFull) ?? 0;

    final hasCurrentStatus = subscription.currentStatus.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color: _kInk.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Main card body ────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header row: icon + product name + status + edit ──────────
                Row(
                  children: [
                    // Product icon container
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: _iconBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(child: _iconWidget()),
                    ),
                    const SizedBox(width: 12),
                    // Product name + category
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            subscription.productName,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _kInk,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subscription.productCategoryName,
                            style: const TextStyle(
                              fontSize: 11,
                              color: _kSubtext,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Current status badge
                    if (hasCurrentStatus)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _currentStatusColor.withOpacity(0.09),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _currentStatusColor.withOpacity(0.25),
                          ),
                        ),
                        child: Text(
                          subscription.currentStatus,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _currentStatusColor,
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    // Edit button
                    GestureDetector(
                      onTap: onEdit,
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: _kPrimary.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.edit_rounded,
                          size: 16,
                          color: _kPrimary,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),
                const Divider(color: _kBorder, height: 1),
                const SizedBox(height: 12),

                // ── Details row: qty + noon + interval ───────────────────────
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Quantity',
                            style: TextStyle(fontSize: 10, color: _kSubtext),
                          ),
                          Text(
                            '${subscription.qty} ${subscription.unitName}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _kInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Text(
                            'Session',
                            style: TextStyle(fontSize: 10, color: _kSubtext),
                          ),
                          Text(
                            subscription.noon,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _kInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'Interval',
                            style: TextStyle(fontSize: 10, color: _kSubtext),
                          ),
                          Text(
                            subscription.orderIntervalName,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _kInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // ── Packet breakdown strip (milk only) ───────────────────────
                if (_isMilk) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _packetStripBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _packetBadge('¼ Ltr', pq),
                        Container(
                          width: 1,
                          height: 30,
                          color: _packetColor.withOpacity(0.2),
                        ),
                        _packetBadge('½ Ltr', ph),
                        Container(
                          width: 1,
                          height: 30,
                          color: _packetColor.withOpacity(0.2),
                        ),
                        _packetBadge('1 Ltr', pf),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Current status strip ──────────────────────────────────────────
          if (hasCurrentStatus) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: _currentStatusColor.withOpacity(0.07),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(16),
                ),
                border: Border(
                  top: BorderSide(color: _currentStatusColor.withOpacity(0.2)),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: _currentStatusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      subscription.currentStatusLabel.isNotEmpty
                          ? subscription.currentStatusLabel
                          : subscription.currentStatus,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _currentStatusColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _packetBadge(String label, int count) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: _packetColor,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: _packetColor.withOpacity(0.7),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// UPDATE CHANGE LOG DIALOG
// ─────────────────────────────────────────────────────────────────────────────

class _UpdateChangeLogDialog extends StatefulWidget {
  final SubscriptionData subscription;
  final String userName;
  final ChangeLogApiService apiService;
  final VoidCallback onSuccess;

  const _UpdateChangeLogDialog({
    required this.subscription,
    required this.userName,
    required this.apiService,
    required this.onSuccess,
  });

  @override
  State<_UpdateChangeLogDialog> createState() => _UpdateChangeLogDialogState();
}

class _UpdateChangeLogDialogState extends State<_UpdateChangeLogDialog> {
  final List<String> _actions = [
    'Select Action',
    'Start Milk',
    'Skip 1 Day',
    'Skip Many Days',
    'Stop Until Date',
    'Stop for Some Days',
    'Change Quantity',
  ];

  String _selectedAction = 'Select Action';
  String _selectedReason = '';
  String _selectedNotes = '';
  String _selectedFromDate = '';
  String _selectedToDate = '';
  String _selectedQty = '';
  String _selectedQuarter = '';
  String _selectedHalf = '';
  String _selectedFull = '';

  bool _showReasonNotes = false;
  bool _showDateLayout = false;
  bool _showQuantityLayout = false;
  bool _isSubmitting = false;
  String? _submitError;

  final TextEditingController _reasonController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _qtyController = TextEditingController();
  final TextEditingController _quarterController = TextEditingController();
  final TextEditingController _halfController = TextEditingController();
  final TextEditingController _fullController = TextEditingController();

  // ── Stepper helpers for Change Quantity ──────────────────────────────────
  double get _dlgPacketQ => double.tryParse(_quarterController.text) ?? 0;
  double get _dlgPacketH => double.tryParse(_halfController.text) ?? 0;
  double get _dlgPacketF => double.tryParse(_fullController.text) ?? 0;

  String _dlgFmt(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  void _dlgStep(String field, int delta) {
    setState(() {
      if (field == 'q') {
        _quarterController.text = _dlgFmt(
          (_dlgPacketQ + delta).clamp(0.0, double.infinity),
        );
      } else if (field == 'h') {
        _halfController.text = _dlgFmt(
          (_dlgPacketH + delta).clamp(0.0, double.infinity),
        );
      } else {
        _fullController.text = _dlgFmt(
          (_dlgPacketF + delta).clamp(0.0, double.infinity),
        );
      }
      final computed =
          (_dlgPacketQ * 0.25) + (_dlgPacketH * 0.5) + (_dlgPacketF * 1.0);
      _qtyController.text = _dlgFmt(computed);
    });
  }

  @override
  void initState() {
    super.initState();
    // Pre-fill with existing values
    _qtyController.text = widget.subscription.qty;
    _quarterController.text = widget.subscription.packetQuarter;
    _halfController.text = widget.subscription.packetHalf;
    _fullController.text = widget.subscription.packetFull;

    _setDefaultDates();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _notesController.dispose();
    _qtyController.dispose();
    _quarterController.dispose();
    _halfController.dispose();
    _fullController.dispose();
    super.dispose();
  }

  void _setDefaultDates() {
    final now = DateTime.now();
    final apiFormat = DateFormat('yyyy-MM-dd');
    final displayFormat = DateFormat('dd MMM yyyy');

    setState(() {
      _selectedFromDate = apiFormat.format(now);
      _selectedToDate = apiFormat.format(now);
    });
  }

  void _showDatePicker(bool isFrom) {
    final now = DateTime.now();
    final initialDate =
        isFrom
            ? (_selectedFromDate.isNotEmpty
                ? DateTime.tryParse(_selectedFromDate) ?? now
                : now)
            : (_selectedToDate.isNotEmpty
                ? DateTime.tryParse(_selectedToDate) ?? now
                : now);

    showDatePicker(
      context: context,
      initialDate: initialDate!,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    ).then((picked) {
      if (picked != null) {
        final apiFormat = DateFormat('yyyy-MM-dd');
        final displayFormat = DateFormat('dd MMM yyyy');

        setState(() {
          if (isFrom) {
            _selectedFromDate = apiFormat.format(picked);
            // Auto-update ToDate if invalid
            if (_selectedToDate.isEmpty ||
                DateTime.parse(
                  _selectedFromDate,
                ).isAfter(DateTime.parse(_selectedToDate))) {
              _selectedToDate = _selectedFromDate;
            }
          } else {
            if (_selectedFromDate.isNotEmpty &&
                picked.isBefore(DateTime.parse(_selectedFromDate))) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('To date must be after From date'),
                ),
              );
              return;
            }
            _selectedToDate = apiFormat.format(picked);
          }
        });
      }
    });
  }

  void _onActionSelected(String action) {
    setState(() {
      _selectedAction = action;
      _showReasonNotes = false;
      _showDateLayout = false;
      _showQuantityLayout = false;
    });

    // Mirrors Android's when() block exactly
    switch (action) {
      case 'Start Milk':
        // resume only — no extra fields
        break;

      case 'Stop Milk':
      case 'Skip 1 Day':
      case 'Stop for Some Days':
        setState(() => _showReasonNotes = true);
        break;

      // These need reason + date range (like Android)
      case 'Skip Many Days':
      case 'Stop Until Date':
        setState(() {
          _showReasonNotes = true;
          _showDateLayout = true;
        });
        _setDefaultDates();
        break;

      case 'Change Quantity':
        setState(() {
          _showDateLayout = true;
          _showQuantityLayout = true;
          // Pre-fill current subscription values (same as Android)
          _qtyController.text = widget.subscription.qty;
          _quarterController.text = widget.subscription.packetQuarter;
          _halfController.text = widget.subscription.packetHalf;
          _fullController.text = widget.subscription.packetFull;
        });
        _setDefaultDates();
        break;
    }
  }

  bool _validateFields() {
    if (_selectedAction == 'Select Action') {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please choose any action')));
      return false;
    }

    final stopActions = [
      'Stop Milk',
      'Skip 1 Day',
      'Skip Many Days',
      'Stop Until Date',
      'Stop for Some Days',
    ];
    if (stopActions.contains(_selectedAction) &&
        _reasonController.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please enter the reason')));
      return false;
    }

    if (_showDateLayout) {
      if (_selectedFromDate.isEmpty || _selectedToDate.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select valid dates')),
        );
        return false;
      }
    }

    if (_selectedAction == 'Change Quantity') {
      if (_dlgPacketQ == 0 && _dlgPacketH == 0 && _dlgPacketF == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please set at least one packet qty!')),
        );
        return false;
      }
    }

    return true;
  }

  /// Maps a subscription's `noon` value ("AM"/"PM") to the corresponding
  /// slot_id / slot_name pair.
  ///   AM -> SLT_0001, Early Morning
  ///   PM -> SLT_0005, Evening
  /// Returns null if noon is empty/unrecognized so callers can skip sending
  /// slot fields rather than sending bad data.
  Map<String, String>? _slotForNoon(String noon) {
    switch (noon.trim().toUpperCase()) {
      case 'AM':
        return {'slot_id': 'SLT_0001', 'slot_name': 'Early Morning'};
      case 'PM':
        return {'slot_id': 'SLT_0005', 'slot_name': 'Evening'};
      default:
        return null;
    }
  }

  Future<void> _submitChangeLog() async {
    if (!_validateFields()) return;

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      final vcon = <String, dynamic>{
        'subscription_id': widget.subscription.subscriptionId,
      };

      // Derive slot_id / slot_name from the subscription's noon value.
      final noonSlot = _slotForNoon(widget.subscription.noon);
      if (noonSlot != null) {
        vcon['slot_id'] = noonSlot['slot_id'];
        vcon['slot_name'] = noonSlot['slot_name'];
      }

      switch (_selectedAction) {
        case 'Start Milk':
          vcon['status'] = 'Start';
          break;
        case 'Stop Milk':
          vcon['status'] = 'Stop';
          vcon['reason'] = _reasonController.text.trim();
          vcon['notes'] = _notesController.text.trim();
          break;
        case 'Skip 1 Day':
          vcon['status'] = 'Skip';
          vcon['reason'] = _reasonController.text.trim();
          vcon['notes'] = _notesController.text.trim();
          break;
        case 'Skip Many Days':
          vcon['status'] = 'Pause';
          vcon['reason'] = _reasonController.text.trim();
          vcon['notes'] = _notesController.text.trim();
          vcon['from_date'] = _selectedFromDate;
          vcon['to_date'] = _selectedToDate;
          break;
        case 'Stop Until Date':
          vcon['status'] = 'Temp_Stop';
          vcon['reason'] = _reasonController.text.trim();
          vcon['notes'] = _notesController.text.trim();
          vcon['from_date'] = _selectedFromDate;
          vcon['to_date'] = _selectedToDate;
          break;
        case 'Stop for Some Days':
          vcon['status'] = 'Temp_Stop';
          vcon['reason'] = _reasonController.text.trim();
          vcon['notes'] = _notesController.text.trim();
          break;
        case 'Change Quantity':
          vcon['status'] = 'QTY_UPDATE';
          vcon['qty'] =
              (_dlgPacketQ * 0.25) + (_dlgPacketH * 0.5) + (_dlgPacketF * 1.0);
          vcon['packet_quarter'] = _dlgPacketQ.toInt();
          vcon['packet_half'] = _dlgPacketH.toInt();
          vcon['packet_full'] = _dlgPacketF.toInt();
          vcon['from_date'] = _selectedFromDate;
          vcon['to_date'] = _selectedToDate;
          break;
      }

      final response = await widget.apiService.addChangeLog(vcon);

      if (mounted) {
        setState(() => _isSubmitting = false);

        if (response['content'] != null &&
            response['content']['error'] != true) {
          Navigator.pop(context);
          widget.onSuccess();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                response['content']?['message'] ??
                    'Change log added successfully',
              ),
              backgroundColor: _kSuccess,
              behavior: SnackBarBehavior.floating,
            ),
          );
        } else {
          setState(() {
            _submitError =
                response['content']?['message'] ?? 'Failed to add change log';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Error: $e';
        });
      }
    }
  }

  // ── Action metadata (icon + color) for the picker ─────────────────────────
  static const Map<String, IconData> _actionIcons = {
    'Start Milk': Icons.play_circle_rounded,
    'Stop Milk': Icons.stop_circle_rounded,
    'Skip 1 Day': Icons.skip_next_rounded,
    'Skip Many Days': Icons.fast_forward_rounded,
    'Stop Until Date': Icons.event_busy_rounded,
    'Stop for Some Days': Icons.pause_circle_rounded,
    'Change Quantity': Icons.tune_rounded,
  };

  Color _actionColor(String action) {
    switch (action) {
      case 'Start Milk':
        return _kSuccess;
      case 'Stop Milk':
      case 'Stop Until Date':
      case 'Stop for Some Days':
        return _kDanger;
      case 'Skip 1 Day':
      case 'Skip Many Days':
        return _kWarning;
      case 'Change Quantity':
        return _kPrimary;
      default:
        return _kSubtext;
    }
  }

  // ── Internal page state (0 = pick action, 1 = action details) ────────────
  int _page = 0;

  void _selectActionAndAdvance(String action) {
    _onActionSelected(action);
    setState(() {
      _page = 1;
      _submitError = null;
    });
  }

  void _goBackToActionList() {
    setState(() {
      _page = 0;
      _submitError = null;
    });
  }

  // ── Page 0: Choose Action list ────────────────────────────────────────────
  Widget _buildActionListPage() {
    return Column(
      key: const ValueKey('action_list_page'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 12, 16),
          decoration: BoxDecoration(
            color: _kPrimary.withOpacity(0.05),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _kPrimary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.edit_note_rounded,
                  size: 22,
                  color: _kPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.subscription.productName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _kWhite,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _kBorder),
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: _kSubtext,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _kBorder),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
          child: Text(
            'CHOOSE ACTION',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _kSubtext,
              letterSpacing: 0.6,
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.55,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children:
                  _actions.where((a) => a != 'Select Action').map((action) {
                    final color = _actionColor(action);
                    final isSelected = _selectedAction == action;
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _selectActionAndAdvance(action),
                          child: Container(
                            decoration: BoxDecoration(
                              color:
                                  isSelected
                                      ? _kPrimary.withOpacity(0.06)
                                      : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    isSelected
                                        ? _kPrimary.withOpacity(0.3)
                                        : Colors.transparent,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: color.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    _actionIcons[action] ??
                                        Icons.circle_outlined,
                                    size: 18,
                                    color: color,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    action,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight:
                                          isSelected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                      color: _kInk,
                                    ),
                                  ),
                                ),
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.chevron_right_rounded,
                                  size: 18,
                                  color: isSelected ? _kPrimary : _kSubtext,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  // ── Page 1: Selected action's details / form ──────────────────────────────
  Widget _buildDetailsPage() {
    final hasAction = _selectedAction != 'Select Action';
    final actionColor = hasAction ? _actionColor(_selectedAction) : _kSubtext;
    final isSimpleAction =
        _selectedAction == 'Start Milk' &&
        !_showReasonNotes &&
        !_showDateLayout &&
        !_showQuantityLayout;

    return Column(
      key: const ValueKey('details_page'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header with back arrow + selected action chip
        Container(
          padding: const EdgeInsets.fromLTRB(10, 14, 12, 14),
          decoration: BoxDecoration(
            color: actionColor.withOpacity(0.05),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Row(
            children: [
              GestureDetector(
                onTap: _isSubmitting ? null : _goBackToActionList,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _kWhite,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _kBorder),
                  ),
                  child: const Icon(
                    Icons.arrow_back_rounded,
                    size: 17,
                    color: _kInk,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: actionColor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _actionIcons[_selectedAction] ?? Icons.circle_outlined,
                  size: 19,
                  color: actionColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedAction,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      widget.subscription.productName,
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
              GestureDetector(
                onTap: _isSubmitting ? null : () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _kWhite,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _kBorder),
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: _kSubtext,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _kBorder),

        // ── Body ──────────────────────────────────────────────────────────
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Simple confirmation summary for actions with no extra fields
                if (isSimpleAction) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: actionColor.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: actionColor.withOpacity(0.22)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: actionColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Summary',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: actionColor,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _summaryRow('Action', _selectedAction),
                        const SizedBox(height: 6),
                        _summaryRow('Product', widget.subscription.productName),
                        const SizedBox(height: 6),
                        _summaryRow(
                          'Quantity',
                          '${widget.subscription.qty} ${widget.subscription.unitName}',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // Reason & Notes
                if (_showReasonNotes) ...[
                  TextFormField(
                    controller: _reasonController,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: 'Reason *',
                      filled: true,
                      fillColor: _kBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: _kPrimary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _notesController,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: 'Notes (Optional)',
                      filled: true,
                      fillColor: _kBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: _kPrimary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Date Layout
                if (_showDateLayout) ...[
                  const Text(
                    'DATE RANGE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _kSubtext,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _showDatePicker(true),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: _kBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _kBorder),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 15,
                                  color: _kPrimary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _selectedFromDate.isEmpty
                                        ? 'From Date'
                                        : DateFormat('dd MMM yyyy').format(
                                          DateTime.parse(_selectedFromDate),
                                        ),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color:
                                          _selectedFromDate.isEmpty
                                              ? _kSubtext
                                              : _kInk,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: _kSubtext,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _showDatePicker(false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: _kBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _kBorder),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.event_rounded,
                                  size: 15,
                                  color: _kPrimary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _selectedToDate.isEmpty
                                        ? 'To Date'
                                        : DateFormat('dd MMM yyyy').format(
                                          DateTime.parse(_selectedToDate),
                                        ),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color:
                                          _selectedToDate.isEmpty
                                              ? _kSubtext
                                              : _kInk,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],

                // Quantity Layout
                if (_showQuantityLayout) ...[
                  const Text(
                    'PACKETS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _kSubtext,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.07),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _kPrimary.withOpacity(0.22)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Computed Qty',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _kPrimary,
                          ),
                        ),
                        Text(
                          _dlgFmt(
                            (_dlgPacketQ * 0.25) +
                                (_dlgPacketH * 0.5) +
                                (_dlgPacketF * 1.0),
                          ),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: _kPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _kBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _StepperRow(
                          label: '¼ Ltr  (0.25)',
                          value: _dlgPacketQ,
                          fmtVal: _dlgFmt,
                          onDecrement:
                              _dlgPacketQ > 0 ? () => _dlgStep('q', -1) : null,
                          onIncrement: () => _dlgStep('q', 1),
                        ),
                        const SizedBox(height: 12),
                        _StepperRow(
                          label: '½ Ltr  (0.5)',
                          value: _dlgPacketH,
                          fmtVal: _dlgFmt,
                          onDecrement:
                              _dlgPacketH > 0 ? () => _dlgStep('h', -1) : null,
                          onIncrement: () => _dlgStep('h', 1),
                        ),
                        const SizedBox(height: 12),
                        _StepperRow(
                          label: '1 Ltr',
                          value: _dlgPacketF,
                          fmtVal: _dlgFmt,
                          onDecrement:
                              _dlgPacketF > 0 ? () => _dlgStep('f', -1) : null,
                          onIncrement: () => _dlgStep('f', 1),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),

        // ── Error banner (shown inside modal, above footer) ──────────────
        if (_submitError != null)
          Container(
            margin: const EdgeInsets.fromLTRB(18, 0, 18, 0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: _kDanger.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kDanger.withOpacity(0.35)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 16,
                  color: _kDanger,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _submitError!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: _kDanger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _submitError = null),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: _kDanger,
                  ),
                ),
              ],
            ),
          ),

        // ── Footer actions ───────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: _kBorder)),
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _isSubmitting ? null : () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _kSubtext,
                    side: const BorderSide(color: _kBorder),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitChangeLog,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child:
                      _isSubmitting
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                          : const Text(
                            'Submit',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: _kSubtext,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              color: _kInk,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      backgroundColor: _kWhite,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 420,
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              // Slide direction depends on which page is entering:
              // page 1 (details) slides in from the right; page 0 (list)
              // slides back in from the left.
              final isDetails = (child.key == const ValueKey('details_page'));
              final beginOffset =
                  isDetails ? const Offset(0.18, 0) : const Offset(-0.18, 0);
              return SlideTransition(
                position: Tween<Offset>(
                  begin: beginOffset,
                  end: Offset.zero,
                ).animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              );
            },
            layoutBuilder: (currentChild, previousChildren) {
              return Stack(
                alignment: Alignment.topCenter,
                children: [
                  ...previousChildren,
                  if (currentChild != null) currentChild,
                ],
              );
            },
            child: _page == 0 ? _buildActionListPage() : _buildDetailsPage(),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ADD NON-SUBSCRIPTION CHANGE LOG SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class AddNonSubsChangeLogScreen extends StatefulWidget {
  final String userId;
  final String userName;
  final ChangeLogApiService apiService;

  const AddNonSubsChangeLogScreen({
    super.key,
    required this.userId,
    required this.userName,
    required this.apiService,
  });

  @override
  State<AddNonSubsChangeLogScreen> createState() =>
      _AddNonSubsChangeLogScreenState();
}

class _AddNonSubsChangeLogScreenState extends State<AddNonSubsChangeLogScreen> {
  List<ProductCategory> _categories = [];
  List<ProductListData> _products = [];
  List<SubscriptionData> _subscriptions = [];

  String _selectedCategoryId = '';
  String _selectedCategoryName = '';
  String _selectedProductId = '';
  String _selectedProductName = '';
  String _selectedQSProductId = '';
  String _selectedQSProductName = '';
  String _selectedUnitId = '';
  String _selectedUnitName = '';
  String _selectedQSQty = '';
  String _selectedStatus = 'Start';

  List<SlotOption> _slots = [];
  SlotOption? _selectedSlot;
  bool _loadingSlots = false;

  final TextEditingController _qtyController = TextEditingController();
  final TextEditingController _quarterController = TextEditingController(
    text: '0',
  );
  final TextEditingController _halfController = TextEditingController(
    text: '0',
  );
  final TextEditingController _fullController = TextEditingController(
    text: '0',
  );
  final TextEditingController _fromDateController = TextEditingController();
  final TextEditingController _toDateController = TextEditingController();
  // API-format dates (yyyy-MM-dd) stored separately — same as Android selectedFromDate/selectedToDate
  String _fromDateApi = '';
  String _toDateApi = '';

  bool _loading = false;
  bool _isSubmitting = false;
  String? _error;
  String? _submitError;

  bool _isSampleProduct = false;
  bool _showPackets = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _quarterController.dispose();
    _halfController.dispose();
    _fullController.dispose();
    _fromDateController.dispose();
    _toDateController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    await _loadCategories();
    await _loadProducts();
    await _loadSubscriptions();
    await _loadSlots();
    _setDefaultDates();
  }

  Future<void> _loadSlots() async {
    setState(() => _loadingSlots = true);
    try {
      final slots = await widget.apiService.getSlots();
      if (!mounted) return;
      setState(() {
        _slots = slots;
        _loadingSlots = false;
        // Default to the first available slot, same spirit as the old
        // "current time of day" default for AM/PM.
        if (_selectedSlot == null && _slots.isNotEmpty) {
          _selectedSlot = _slots.first;
        }
      });
    } catch (e) {
      print('Error loading slots: $e');
      if (!mounted) return;
      setState(() => _loadingSlots = false);
    }
  }

  void _setDefaultDates() {
    final now = DateTime.now();
    final apiFormat = DateFormat('yyyy-MM-dd');
    final displayFormat = DateFormat('dd MMM yyyy');

    setState(() {
      _fromDateApi = apiFormat.format(now);
      _toDateApi = apiFormat.format(now);
      _fromDateController.text = displayFormat.format(now);
      _toDateController.text = displayFormat.format(now);
    });
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await widget.apiService.getProductCategoryList();
      setState(() {
        _categories = categories;
      });
    } catch (e) {
      print('Error loading categories: $e');
    }
  }

  Future<void> _loadProducts() async {
    try {
      final products = await widget.apiService.getProductList();
      setState(() {
        _products = products;
      });
    } catch (e) {
      print('Error loading products: $e');
    }
  }

  Future<void> _loadSubscriptions() async {
    try {
      final subs = await widget.apiService.getUserSubscriptionList(
        widget.userId,
      );
      setState(() {
        _subscriptions = subs;
      });
    } catch (e) {
      print('Error loading subscriptions: $e');
    }
  }

  void _onCategorySelected(String categoryId) {
    setState(() {
      _selectedCategoryId = categoryId;
      final category = _categories.firstWhere(
        (c) => c.categoryId == categoryId,
        orElse: () => ProductCategory(categoryId: '', categoryName: ''),
      );
      _selectedCategoryName = category.categoryName;
      _showPackets = categoryId == 'PCID_00001' || categoryId == 'PCID_00024';
      _isSampleProduct = categoryId == 'PCID_00024';
    });
  }

  void _onProductSelected(String productId) {
    setState(() {
      _selectedProductId = productId;
      final product = _products.firstWhere(
        (p) => p.productId == productId,
        orElse:
            () => ProductListData(
              productId: '',
              productName: '',
              qsProductId: '',
              qsProductName: '',
              unitId: '',
              unit: '',
              categoryId: '',
              qsQty: '',
            ),
      );
      _selectedProductName = product.productName;
      _selectedQSProductId = product.qsProductId;
      _selectedQSProductName = product.qsProductName;
      _selectedUnitId = product.unitId;
      _selectedUnitName = product.unit;
      _selectedQSQty = product.qsQty;

      _loadProductData(product);
    });
  }

  void _loadProductData(ProductListData product) {
    // Check if product exists in subscriptions
    final existingSub = _subscriptions.firstWhere(
      (s) => s.productId == product.productId,
      orElse:
          () => SubscriptionData(
            subscriptionId: '',
            userId: '',
            productName: '',
            productCategoryName: '',
            productCategoryId: '',
            qty: '',
            unitName: '',
            noon: '',
            status: '',
            subscriptionStatus: '',
            packetQuarter: '0',
            packetHalf: '0',
            packetFull: '0',
            orderIntervalName: '',
            productId: '',
            qsProductId: '',
            currentStatus: '',
            currentStatusLabel: '',
          ),
    );

    if (_isSampleProduct) {
      // Sample milk product
      final qty = double.tryParse(product.qsQty) ?? 0;
      _applySampleMilkLogic(qty);
      setState(() {
        _selectedStatus = 'Start';
      });
    } else if (existingSub.subscriptionId.isNotEmpty) {
      setState(() {
        _qtyController.text = existingSub.qty;
        _selectedStatus = existingSub.status;
        _quarterController.text = existingSub.packetQuarter;
        _halfController.text = existingSub.packetHalf;
        _fullController.text = existingSub.packetFull;
      });
    } else {
      setState(() {
        _qtyController.clear();
        _selectedStatus = 'Start';
        _quarterController.text = '0';
        _halfController.text = '0';
        _fullController.text = '0';
      });
    }
  }

  void _applySampleMilkLogic(double qty) {
    setState(() {
      _quarterController.text = '0';
      _halfController.text = '0';
      _fullController.text = '0';
      _qtyController.text = qty.toString();

      switch (qty) {
        case 0.25:
          _quarterController.text = '1';
          break;
        case 0.5:
          _halfController.text = '1';
          break;
        case 0.75:
          _quarterController.text = '1';
          _halfController.text = '1';
          break;
        case 1.0:
          _fullController.text = '1';
          break;
      }
    });
  }

  void _showStatusDialog() {
    showDialog(
      context: context,
      builder:
          (dialogCtx) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 40,
              vertical: 24,
            ),
            backgroundColor: _kWhite,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Select Status',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _kInk,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _choiceTile(
                    label: 'Start',
                    icon: Icons.play_circle_rounded,
                    color: _kSuccess,
                    isSelected: _selectedStatus == 'Start',
                    onTap: () {
                      setState(() => _selectedStatus = 'Start');
                      Navigator.pop(dialogCtx);
                    },
                  ),
                  const SizedBox(height: 8),
                  _choiceTile(
                    label: 'Skip',
                    icon: Icons.skip_next_rounded,
                    color: _kWarning,
                    isSelected: _selectedStatus == 'Skip',
                    onTap: () {
                      setState(() => _selectedStatus = 'Skip');
                      Navigator.pop(dialogCtx);
                    },
                  ),
                ],
              ),
            ),
          ),
    );
  }

  void _showSlotDialog() {
    showDialog(
      context: context,
      builder:
          (dialogCtx) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 40,
              vertical: 24,
            ),
            backgroundColor: _kWhite,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Select Slot',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _kInk,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_loadingSlots)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: CircularProgressIndicator(color: _kPrimary),
                      ),
                    )
                  else if (_slots.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No slots available',
                        style: TextStyle(fontSize: 13, color: _kSubtext),
                      ),
                    )
                  else
                    ...List.generate(_slots.length * 2 - 1, (i) {
                      if (i.isOdd) return const SizedBox(height: 8);
                      final s = _slots[i ~/ 2];
                      return _choiceTile(
                        label: s.slotName,
                        icon: Icons.schedule_rounded,
                        color: _kPrimary,
                        isSelected: _selectedSlot?.slotId == s.slotId,
                        onTap: () {
                          setState(() => _selectedSlot = s);
                          Navigator.pop(dialogCtx);
                        },
                      );
                    }),
                ],
              ),
            ),
          ),
    );
  }

  // ── Shared choice tile used by Status & Slot pickers ──────────────────────
  Widget _choiceTile({
    required String label,
    required IconData icon,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: isSelected ? color.withOpacity(0.07) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? color.withOpacity(0.3) : _kBorder,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: _kInk,
                  ),
                ),
              ),
              if (isSelected)
                Icon(Icons.check_circle_rounded, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }

  void _showDatePicker(bool isFrom) {
    final now = DateTime.now().copyWith(
      hour: 0,
      minute: 0,
      second: 0,
      millisecond: 0,
    );
    final maxDate = now.add(const Duration(days: 30));

    // Initialise picker at the already-selected date (mirrors Android)
    final initialDate =
        isFrom
            ? (_fromDateApi.isNotEmpty
                ? (DateTime.tryParse(_fromDateApi) ?? now)
                : now)
            : (_toDateApi.isNotEmpty
                ? (DateTime.tryParse(_toDateApi) ?? now)
                : now);

    // minDate for ToDate is FromDate (matches Android dp.datePicker.minDate logic)
    final minDate =
        (!isFrom && _fromDateApi.isNotEmpty)
            ? (DateTime.tryParse(_fromDateApi) ?? now)
            : now;

    showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: minDate,
      lastDate: maxDate,
    ).then((picked) {
      if (picked == null) return;

      final apiFormat = DateFormat('yyyy-MM-dd');
      final displayFormat = DateFormat('dd MMM yyyy');
      final pickedDay = picked.copyWith(
        hour: 0,
        minute: 0,
        second: 0,
        millisecond: 0,
      );

      setState(() {
        if (isFrom) {
          _fromDateApi = apiFormat.format(pickedDay);
          _fromDateController.text = displayFormat.format(pickedDay);

          // Auto-advance ToDate if it is before the new FromDate (same as Android)
          if (_toDateApi.isEmpty ||
              pickedDay.isAfter(DateTime.parse(_toDateApi))) {
            _toDateApi = _fromDateApi;
            _toDateController.text = _fromDateController.text;
          }
        } else {
          // Extra guard: ToDate must not be before FromDate
          if (_fromDateApi.isNotEmpty &&
              pickedDay.isBefore(DateTime.parse(_fromDateApi))) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('To Date should be same or after From Date!'),
              ),
            );
            return;
          }
          _toDateApi = apiFormat.format(pickedDay);
          _toDateController.text = displayFormat.format(pickedDay);
        }
      });
    });
  }

  Future<void> _submitChangeLog() async {
    if (_selectedCategoryId.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please select a category')));
      return;
    }

    if (_selectedProductId.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please select a product')));
      return;
    }

    if (_selectedStatus.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please select status')));
      return;
    }

    if (_selectedSlot == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please select a slot')));
      return;
    }

    if (_qtyController.text.trim().isEmpty &&
        !(_showPackets && !_isSampleProduct)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please enter quantity')));
      return;
    }

    // Validate packet tally for milk products
    if (_showPackets && !_isSampleProduct) {
      if (_packetQ == 0 && _packetH == 0 && _packetF == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please set at least one packet qty!')),
        );
        return;
      }
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      final vcon = {
        'user_id': widget.userId,
        'user_name': widget.userName,
        'product_category_id': _selectedCategoryId,
        'product_category_name': _selectedCategoryName,
        'product_id': _selectedProductId,
        'product_name': _selectedProductName,
        'unit_id': _selectedUnitId,
        'unit_name': _selectedUnitName,
        'qs_product_id': _selectedQSProductId,
        'qs_product_name': _selectedQSProductName,
        'requested_qty': _qtyController.text.trim(),
        'packet_quarter': _quarterController.text.trim(),
        'packet_half': _halfController.text.trim(),
        'packet_full': _fullController.text.trim(),
        'start_date': _fromDateApi,
        'end_date': _toDateApi,
        'type': _isSampleProduct ? 'Sample' : '',
        'slot_id': _selectedSlot?.slotId ?? '',
        'slot_name': _selectedSlot?.slotName ?? '',
        'status': _selectedStatus,
        'added_staff_id': '',
        'added_staff_name': '',
        'is_approved': 0,
      };

      final response = await widget.apiService.addNonSubsChangeLog(vcon);

      if (mounted) {
        setState(() => _isSubmitting = false);

        if (response['content'] != null &&
            response['content']['error'] != true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                response['content']?['message'] ??
                    'Change log added successfully',
              ),
              backgroundColor: _kSuccess,
              behavior: SnackBarBehavior.floating,
            ),
          );
          Navigator.pop(context);
        } else {
          setState(() {
            _submitError =
                response['content']?['message'] ?? 'Failed to add change log';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = 'Error: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      backgroundColor: _kWhite,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 440,
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 12, 16),
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.05),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.add_box_rounded,
                      size: 22,
                      color: _kPrimary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Add Non-Subscription',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _kInk,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${widget.userName} • ${widget.userId.length > 5 ? widget.userId.substring(5) : widget.userId}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: _kSubtext,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: _isSubmitting ? null : () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: _kWhite,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _kBorder),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: _kSubtext,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: _kBorder),

            // ── Body ────────────────────────────────────────────────────────
            Flexible(
              child:
                  _loading
                      ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 60),
                        child: Center(
                          child: CircularProgressIndicator(color: _kPrimary),
                        ),
                      )
                      : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'CATEGORY & PRODUCT',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _kSubtext,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _buildCategoryDropdown(),
                            const SizedBox(height: 10),
                            _buildProductDropdown(),
                            const SizedBox(height: 16),

                            const Text(
                              'STATUS & SLOT',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _kSubtext,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _buildStatusSelector(),
                            const SizedBox(height: 8),
                            _buildSlotSelector(),
                            const SizedBox(height: 16),

                            const Text(
                              'DATE RANGE',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _kSubtext,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _buildDateRange(),
                            const SizedBox(height: 16),

                            const Text(
                              'QUANTITY',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _kSubtext,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _buildQuantityFields(),
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
            ),

            // ── Error banner (shown inside modal, above footer) ────────────
            if (_submitError != null)
              Container(
                margin: const EdgeInsets.fromLTRB(18, 0, 18, 0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: _kDanger.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kDanger.withOpacity(0.35)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 16,
                      color: _kDanger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _submitError!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _kDanger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => _submitError = null),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: _kDanger,
                      ),
                    ),
                  ],
                ),
              ),

            // ── Footer actions ─────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: _kBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _isSubmitting ? null : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _kSubtext,
                        side: const BorderSide(color: _kBorder),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _submitChangeLog,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kPrimary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child:
                          _isSubmitting
                              ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                              : const Text(
                                'Add Change Log',
                                style: TextStyle(fontWeight: FontWeight.w700),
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

  Widget _buildCategoryDropdown() {
    return Autocomplete<ProductCategory>(
      initialValue: TextEditingValue(text: _selectedCategoryName),
      optionsBuilder: (TextEditingValue textEditingValue) {
        if (textEditingValue.text.isEmpty) return _categories;
        return _categories.where(
          (c) => c.categoryName.toLowerCase().contains(
            textEditingValue.text.toLowerCase(),
          ),
        );
      },
      displayStringForOption: (c) => c.categoryName,
      onSelected: (ProductCategory selection) {
        _onCategorySelected(selection.categoryId);
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(10),
            color: _kWhite,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 4),
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (_, i) {
                  final opt = options.elementAt(i);
                  return InkWell(
                    onTap: () => onSelected(opt),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Text(
                        opt.categoryName,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: _kInk,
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
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        return TextFormField(
          controller: controller,
          focusNode: focusNode,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            labelText: 'Category *',
            labelStyle: const TextStyle(fontSize: 13, color: _kSubtext),
            filled: true,
            fillColor: _kBg,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 11,
            ),
            suffixIcon: const Icon(
              Icons.search_rounded,
              size: 16,
              color: _kSubtext,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kPrimary, width: 1.5),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProductDropdown() {
    final filteredProducts =
        _selectedCategoryId.isNotEmpty
            ? _products
                .where((p) => p.categoryId == _selectedCategoryId)
                .toList()
            : _products;

    return Autocomplete<ProductListData>(
      initialValue: TextEditingValue(text: _selectedProductName),
      optionsBuilder: (TextEditingValue textEditingValue) {
        if (textEditingValue.text.isEmpty) return filteredProducts;
        return filteredProducts.where(
          (p) => p.productName.toLowerCase().contains(
            textEditingValue.text.toLowerCase(),
          ),
        );
      },
      displayStringForOption: (p) => p.productName,
      onSelected: (ProductListData selection) {
        _onProductSelected(selection.productId);
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(10),
            color: _kWhite,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 4),
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (_, i) {
                  final opt = options.elementAt(i);
                  return InkWell(
                    onTap: () => onSelected(opt),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Text(
                        opt.productName,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: _kInk,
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
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        return TextFormField(
          controller: controller,
          focusNode: focusNode,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            labelText: 'Product *',
            labelStyle: const TextStyle(fontSize: 13, color: _kSubtext),
            filled: true,
            fillColor: _kBg,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 11,
            ),
            suffixIcon: const Icon(
              Icons.search_rounded,
              size: 16,
              color: _kSubtext,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kPrimary, width: 1.5),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusSelector() {
    return _buildBadgeToggle(
      label: 'Status',
      options: const ['Start', 'Skip'],
      selected: _selectedStatus,
      activeColors: const {'Start': _kSuccess, 'Skip': _kWarning},
      icons: const {
        'Start': Icons.play_circle_rounded,
        'Skip': Icons.skip_next_rounded,
      },
      onTap: (v) => setState(() => _selectedStatus = v),
    );
  }

  Widget _buildSlotSelector() {
    return GestureDetector(
      onTap: _loadingSlots ? null : _showSlotDialog,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kBorder),
        ),
        child: Row(
          children: [
            _loadingSlots
                ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: _kPrimary,
                  ),
                )
                : const Icon(
                  Icons.schedule_rounded,
                  size: 15,
                  color: _kPrimary,
                ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _selectedSlot?.slotName ?? 'Select Slot *',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _selectedSlot != null ? _kInk : _kSubtext,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.expand_more_rounded, size: 18, color: _kSubtext),
          ],
        ),
      ),
    );
  }

  /// Compact inline badge toggle – replaces dialogs for 2-option choices.
  Widget _buildBadgeToggle({
    required String label,
    required List<String> options,
    required String selected,
    required Map<String, Color> activeColors,
    required Map<String, IconData> icons,
    required ValueChanged<String> onTap,
  }) {
    return Row(
      children:
          options.map((opt) {
            final isActive = selected == opt;
            final color = activeColors[opt] ?? _kPrimary;
            return Expanded(
              child: GestureDetector(
                onTap: () => onTap(opt),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  margin: EdgeInsets.only(right: opt == options.first ? 6 : 0),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: isActive ? color.withOpacity(0.10) : _kBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isActive ? color.withOpacity(0.45) : _kBorder,
                      width: isActive ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icons[opt],
                        size: 14,
                        color: isActive ? color : _kSubtext,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        opt,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isActive ? FontWeight.w800 : FontWeight.w600,
                          color: isActive ? color : _kSubtext,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
    );
  }

  Widget _buildDateRange() {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => _showDatePicker(true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: _kBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _kBorder),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 15,
                    color: _kPrimary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _fromDateController.text.isNotEmpty
                          ? _fromDateController.text
                          : 'From Date *',
                      style: TextStyle(
                        color:
                            _fromDateController.text.isNotEmpty
                                ? _kInk
                                : _kSubtext,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        const Icon(Icons.arrow_forward_rounded, size: 16, color: _kSubtext),
        const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            onTap: () => _showDatePicker(false),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: _kBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _kBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_rounded, size: 15, color: _kPrimary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _toDateController.text.isNotEmpty
                          ? _toDateController.text
                          : 'To Date *',
                      style: TextStyle(
                        color:
                            _toDateController.text.isNotEmpty
                                ? _kInk
                                : _kSubtext,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Stepper helpers ──────────────────────────────────────────────────────
  double get _packetQ => double.tryParse(_quarterController.text) ?? 0;
  double get _packetH => double.tryParse(_halfController.text) ?? 0;
  double get _packetF => double.tryParse(_fullController.text) ?? 0;

  String _fmtVal(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  void _stepPacket(String field, int delta) {
    setState(() {
      if (field == 'q') {
        final next = (_packetQ + delta).clamp(0.0, double.infinity);
        _quarterController.text = _fmtVal(next);
      } else if (field == 'h') {
        final next = (_packetH + delta).clamp(0.0, double.infinity);
        _halfController.text = _fmtVal(next);
      } else {
        final next = (_packetF + delta).clamp(0.0, double.infinity);
        _fullController.text = _fmtVal(next);
      }
      // Auto-compute qty from steppers
      final computed = (_packetQ * 0.25) + (_packetH * 0.5) + (_packetF * 1.0);
      _qtyController.text = _fmtVal(computed);
    });
  }

  Widget _buildQuantityFields() {
    if (_showPackets && !_isSampleProduct) {
      // ── Stepper UI for milk products ──────────────────────────────────
      final computedQty =
          (_packetQ * 0.25) + (_packetH * 0.5) + (_packetF * 1.0);
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Readonly qty badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Packets',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _kPrimary.withOpacity(0.25)),
                  ),
                  child: Row(
                    children: [
                      const Text(
                        'Qty  ',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _kPrimary,
                        ),
                      ),
                      Text(
                        _fmtVal(computedQty),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: _kPrimary,
                        ),
                      ),
                      if (_selectedUnitName.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Text(
                          _selectedUnitName,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _kPrimary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(color: _kBorder, height: 1),
            const SizedBox(height: 12),
            _StepperRow(
              label: '¼ Ltr  (0.25)',
              value: _packetQ,
              fmtVal: _fmtVal,
              onDecrement: _packetQ > 0 ? () => _stepPacket('q', -1) : null,
              onIncrement: () => _stepPacket('q', 1),
            ),
            const SizedBox(height: 12),
            _StepperRow(
              label: '½ Ltr  (0.5)',
              value: _packetH,
              fmtVal: _fmtVal,
              onDecrement: _packetH > 0 ? () => _stepPacket('h', -1) : null,
              onIncrement: () => _stepPacket('h', 1),
            ),
            const SizedBox(height: 12),
            _StepperRow(
              label: '1 Ltr',
              value: _packetF,
              fmtVal: _fmtVal,
              onDecrement: _packetF > 0 ? () => _stepPacket('f', -1) : null,
              onIncrement: () => _stepPacket('f', 1),
            ),
          ],
        ),
      );
    }

    // ── Normal qty field (non-milk products) ──────────────────────────────
    return TextFormField(
      controller: _qtyController,
      keyboardType: TextInputType.number,
      enabled: !_isSampleProduct,
      decoration: InputDecoration(
        labelText: 'Quantity *',
        suffixText: _selectedUnitName.isNotEmpty ? _selectedUnitName : null,
        filled: true,
        fillColor: _kBg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _kPrimary, width: 1.5),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED STEPPER WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _StepperRow extends StatelessWidget {
  final String label;
  final double value;
  final String Function(double) fmtVal;
  final VoidCallback? onDecrement;
  final VoidCallback onIncrement;

  const _StepperRow({
    required this.label,
    required this.value,
    required this.fmtVal,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _kInk,
            ),
          ),
        ),
        _StepBtn(
          icon: Icons.remove_rounded,
          onTap: onDecrement,
          active: onDecrement != null,
        ),
        Container(
          width: 56,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: _kBg,
            border: Border.all(color: _kBorder),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            fmtVal(value),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
        ),
        _StepBtn(icon: Icons.add_rounded, onTap: onIncrement, active: true),
      ],
    );
  }
}

class _StepBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool active;

  const _StepBtn({
    required this.icon,
    required this.onTap,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6),
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: active ? _kPrimary : _kBorder,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 18, color: active ? _kWhite : _kSubtext),
      ),
    );
  }
}
