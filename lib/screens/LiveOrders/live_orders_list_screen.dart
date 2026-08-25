// lib/screens/operations/live_orders_list_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import 'live_order_detail_screen.dart';
import 'place_order_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODEL
// ─────────────────────────────────────────────────────────────────────────────
class LiveOrderSummary {
  final int ordersTotal;
  final int ordersToday;
  final int uninterceptedTotal;
  final int uninterceptedToday;
  final int interceptedTotal;
  final int interceptedToday;
  final int acceptedTotal;
  final int acceptedToday;
  final int canceledTotal;
  final int canceledToday;
  final int deliveredTotal;
  final int paidTotal;
  final int unpaidTotal;

  const LiveOrderSummary({
    required this.ordersTotal,
    required this.ordersToday,
    required this.uninterceptedTotal,
    required this.uninterceptedToday,
    required this.interceptedTotal,
    required this.interceptedToday,
    required this.acceptedTotal,
    required this.acceptedToday,
    required this.canceledTotal,
    required this.canceledToday,
    this.deliveredTotal = 0,
    this.paidTotal = 0,
    this.unpaidTotal = 0,
  });

  factory LiveOrderSummary.fromJson(Map<String, dynamic> j) => LiveOrderSummary(
    ordersTotal: (j['orders_total'] as num?)?.toInt() ?? 0,
    ordersToday: (j['orders_today'] as num?)?.toInt() ?? 0,
    uninterceptedTotal: (j['unintercepted_total'] as num?)?.toInt() ?? 0,
    uninterceptedToday: (j['unintercepted_today'] as num?)?.toInt() ?? 0,
    interceptedTotal: (j['intercepted_total'] as num?)?.toInt() ?? 0,
    interceptedToday: (j['intercepted_today'] as num?)?.toInt() ?? 0,
    acceptedTotal: (j['accepted_total'] as num?)?.toInt() ?? 0,
    acceptedToday: (j['accepted_today'] as num?)?.toInt() ?? 0,
    canceledTotal: (j['canceled_total'] as num?)?.toInt() ?? 0,
    canceledToday: (j['canceled_today'] as num?)?.toInt() ?? 0,
    deliveredTotal: (j['delivered_total'] as num?)?.toInt() ?? 0,
    paidTotal: (j['paid_total'] as num?)?.toInt() ?? 0,
    unpaidTotal: (j['unpaid_total'] as num?)?.toInt() ?? 0,
  );
}

class LiveOrder {
  final String guoruId;
  final String userId;
  final String userName;
  final String deliveryDate;
  final String deliverySlot;
  final String noon;
  final String orderPlacedOn;
  final String mobileNumber;
  final String alterMobileNumber;
  final String address;
  final String area;
  final String city;
  final String pincode;
  final String clusterName;
  final String latLong;
  final String teamId;
  final String teamName;
  final String orderSource;
  final int itemsCount;
  final String orderType;
  final double orderValue;
  final String transactionId;
  final String paymentStatus; // 'paid' | 'unpaid'
  final String paymentMode; // 'POD' | 'Online Payment'
  final bool isDelivered;
  final String deliveryPersonId;
  final String deliveryPersonName;
  final String tripId; // '' when not yet assigned to a trip
  final String tripName;

  const LiveOrder({
    required this.guoruId,
    required this.userId,
    required this.userName,
    required this.deliveryDate,
    required this.deliverySlot,
    required this.noon,
    required this.orderPlacedOn,
    required this.mobileNumber,
    required this.alterMobileNumber,
    required this.address,
    required this.area,
    required this.city,
    required this.pincode,
    required this.clusterName,
    required this.latLong,
    required this.teamId,
    required this.teamName,
    required this.orderSource,
    required this.itemsCount,
    required this.orderType,
    this.orderValue = 0.0,
    this.transactionId = '',
    this.paymentStatus = 'unpaid',
    this.paymentMode = '',
    this.isDelivered = false,
    this.deliveryPersonId = '',
    this.deliveryPersonName = '',
    this.tripId = '',
    this.tripName = '',
  });

  factory LiveOrder.fromJson(Map<String, dynamic> j) => LiveOrder(
    guoruId: j['guoru_id'] ?? '',
    userId: j['user_id'] ?? '',
    userName: j['user_name'] ?? '',
    deliveryDate: j['delivery_date'] ?? '',
    deliverySlot: j['delivery_slot'] ?? '',
    noon: j['noon'] ?? '',
    orderPlacedOn: j['order_placed_on'] ?? '',
    mobileNumber: j['mobile_number'] ?? '',
    alterMobileNumber: j['alter_mobile_number'] ?? '',
    address: j['address'] ?? '',
    area: j['area'] ?? '',
    city: j['city'] ?? '',
    pincode: j['pincode'] ?? '',
    clusterName: j['cluster_name'] ?? '',
    latLong: j['lat_long'] ?? '',
    teamId: j['team_id'] ?? '',
    teamName: j['team_name'] ?? '',
    orderSource: j['order_source'] ?? '',
    itemsCount: (j['items_count'] as num?)?.toInt() ?? 0,
    orderType: j['order_type'] ?? '',
    orderValue: ((j['order_value']) as num?)?.toDouble() ?? 0.0,
    transactionId: j['transaction_id'] ?? '',
    paymentStatus: j['payment_status'] ?? 'unpaid',
    paymentMode: j['payment_mode'] ?? '',
    isDelivered: j['is_delivered'] == true,
    deliveryPersonId: j['delivery_person_id'] ?? '',
    deliveryPersonName: j['delivery_person_name'] ?? '',
    // trip_id comes back as an int (5) when set, or "" when not — normalize to String.
    tripId: (j['trip_id'] == null) ? '' : j['trip_id'].toString(),
    tripName: j['trip_name'] ?? '',
  );

  /// Orders with no trip assigned yet (trip_id empty) are the only ones
  /// eligible to be selected for "Assign Trip".
  bool get hasNoTrip => tripId.trim().isEmpty;

  bool get hasDeliveryPerson => deliveryPersonId.isNotEmpty;

  Color get orderTypeColor {
    switch (orderType.toLowerCase()) {
      case 'unintercepted':
        return const Color(0xFFEF4444);
      case 'intercepted':
        return const Color(0xFFF59E0B);
      case 'accepted':
        return const Color(0xFF10B981);
      case 'canceled':
        return const Color(0xFF6B7280);
      default:
        return const Color(0xFF3B6FFF);
    }
  }

  Color get orderTypeBg {
    switch (orderType.toLowerCase()) {
      case 'unintercepted':
        return const Color(0xFFFEE2E2);
      case 'intercepted':
        return const Color(0xFFFEF3C7);
      case 'accepted':
        return const Color(0xFFD1FAE5);
      case 'canceled':
        return const Color(0xFFF3F4F6);
      default:
        return const Color(0xFFEFF6FF);
    }
  }

  bool get isStaffOrder => orderSource.toLowerCase().contains('staff');

  // POD -> amber, Online Payment -> blue, anything else -> neutral grey
  Color get paymentModeColor {
    switch (paymentMode.toLowerCase()) {
      case 'pod':
        return const Color(0xFFF59E0B);
      case 'online payment':
        return const Color(0xFF3B6FFF);
      default:
        return const Color(0xFF6B7280);
    }
  }

  Color get paymentModeBg {
    switch (paymentMode.toLowerCase()) {
      case 'pod':
        return const Color(0xFFFEF3C7);
      case 'online payment':
        return const Color(0xFFEAEEFF);
      default:
        return const Color(0xFFF3F4F6);
    }
  }
}

class TripInfo {
  final int id;
  final String tripName;
  final String employeeId;
  final String employeeName;
  final String tripDate;
  final int orderCount;
  final int itemCount;

  const TripInfo({
    required this.id,
    required this.tripName,
    required this.employeeId,
    required this.employeeName,
    required this.tripDate,
    this.orderCount = 0,
    this.itemCount = 0,
  });

  factory TripInfo.fromJson(Map<String, dynamic> j) => TripInfo(
    id: (j['id'] as num?)?.toInt() ?? 0,
    tripName: j['trip_name'] ?? '',
    employeeId: j['employee_id'] ?? '',
    employeeName: j['employee_name'] ?? '',
    tripDate: j['trip_date'] ?? '',
    orderCount: (j['order_count'] as num?)?.toInt() ?? 0,
    itemCount: (j['item_count'] as num?)?.toInt() ?? 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class LiveOrdersListScreen extends StatefulWidget {
  final String title;
  final List<Color> gradientColors;
  final IconData icon;

  const LiveOrdersListScreen({
    super.key,
    this.title = 'Live Orders',
    this.gradientColors = const [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
    this.icon = Icons.receipt_rounded,
  });

  @override
  State<LiveOrdersListScreen> createState() => _LiveOrdersListScreenState();
}

class _LiveOrdersListScreenState extends State<LiveOrdersListScreen> {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  // ── Design tokens ──────────────────────────────────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);

  // ── State ──────────────────────────────────────────────────────────────────
  List<LiveOrder> _orders = [];
  LiveOrderSummary? _summary;
  bool _isLoading = true;
  String _errorMessage = '';

  // Filter state
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  String _filterType = 'all'; // order status
  String _sortOrder =
      'recent'; // 'recent' (newest placed first) | 'priority' (oldest placed first)
  String _search = '';
  int _page = 1;
  final int _perPage = 50;
  int _totalRecords = 0;
  bool _hasNextPage = false;

  // Assign Trip selection state
  bool _selectionMode = false;
  final Set<String> _selectedGuoruIds = {};
  bool _isAssigningTrip = false;

  // Advanced modal filters (mirrors live_orders.php activeModalFilters)
  String _filterOrderSource = ''; // '' | 'app' | 'staff'
  String _filterSlot =
      ''; // '' | 'Early Morning' | 'Morning' | 'Noon' | 'Afternoon' | 'Evening'
  String _filterTeam = ''; // comma-separated team_ids
  String _filterCustomer = ''; // comma-separated user_ids
  String _filterCategory = ''; // comma-separated product_category_ids
  String _filterProduct = ''; // comma-separated qs_product_ids
  String _filterDeliveryPerson = ''; // single delivery_person_id

  // Dynamic filter lists (loaded when filter sheet opens)
  List<Map<String, dynamic>> _teamList = [];
  List<Map<String, dynamic>> _customerList = [];
  List<Map<String, dynamic>> _categoryList = [];
  List<Map<String, dynamic>> _productList = [];
  // Only employees with designation "Delivery Executive" are eligible delivery
  // staff — filtered client-side from the full delivery-employee list.
  List<Map<String, dynamic>> _deliveryPersonList = [];
  bool _filterDataLoading = false;

  static const List<Map<String, String>> _statusOptions = [
    {'key': 'all', 'label': 'All'},
    {'key': 'unintercepted', 'label': 'Unintercepted'},
    {'key': 'intercepted', 'label': 'Intercepted'},
    {'key': 'accepted', 'label': 'Accepted'},
    {'key': 'canceled', 'label': 'Canceled'},
  ];

  // ── Helpers ────────────────────────────────────────────────────────────────
  /// API date format: YYYY-MM-DD
  String _fmtApi(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Display date format: DD MMM YYYY
  String _fmtDisplay(DateTime d) {
    const m = [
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
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}';
  }

  /// Convert "YYYY-MM-DD" or "YYYY-MM-DD HH:mm:ss AM/PM" → "DD-MM-YYYY"
  String _fmtDDMMYYYY(String raw) {
    if (raw.isEmpty) return raw;
    try {
      final datePart = raw.split(' ').first;
      final parts = datePart.split('-');
      if (parts.length != 3) return raw;
      return '${parts[2]}-${parts[1]}-${parts[0]}';
    } catch (_) {
      return raw;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── API: load orders ───────────────────────────────────────────────────────
  Future<void> _loadOrders({bool resetPage = true}) async {
    if (!mounted) return;
    if (resetPage) _page = 1;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final vcon = <String, dynamic>{
        'from_date': _fmtApi(_fromDate),
        'to_date': _fmtApi(_toDate),
        'page': _page,
        'per_page': _perPage,
        'search': _search,
        'filter_type': _filterType,
        'sort_order': _sortOrder,
      };

      // Advanced modal filters (matches live_orders.php requestData.vcon logic)
      if (_filterDeliveryPerson.isNotEmpty)
        vcon['delivery_person_id'] = _filterDeliveryPerson;
      if (_filterOrderSource.isNotEmpty)
        vcon['order_source'] = _filterOrderSource;
      if (_filterSlot.isNotEmpty) vcon['slot_name'] = _filterSlot;
      if (_filterTeam.isNotEmpty) {
        final teams =
            _filterTeam.split(',').where((s) => s.isNotEmpty).toList();
        vcon['team_id'] = teams.length == 1 ? teams[0] : teams;
      }
      if (_filterCustomer.isNotEmpty) {
        final custs =
            _filterCustomer.split(',').where((s) => s.isNotEmpty).toList();
        if (custs.isNotEmpty) vcon['user_id'] = custs[0];
      }
      if (_filterCategory.isNotEmpty) {
        final cats =
            _filterCategory.split(',').where((s) => s.isNotEmpty).toList();
        vcon['product_category_id'] = cats.length == 1 ? cats[0] : cats;
      }
      if (_filterProduct.isNotEmpty) {
        final prods =
            _filterProduct.split(',').where((s) => s.isNotEmpty).toList();
        vcon['qs_product_id'] = prods.length == 1 ? prods[0] : prods;
      }

      final res = await _apiService.callApi(
        requestTag: 'get_live_orders_list',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        setState(() {
          _errorMessage = content['message'] ?? 'Failed to load';
          _isLoading = false;
        });
        return;
      }

      final rawOrders = content['orders_list'] as List? ?? [];
      final rawSummary = content['summary'] as Map<String, dynamic>? ?? {};
      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};

      setState(() {
        if (resetPage) {
          _orders =
              rawOrders
                  .whereType<Map>()
                  .map((e) => LiveOrder.fromJson(Map<String, dynamic>.from(e)))
                  .toList();
        } else {
          _orders.addAll(
            rawOrders.whereType<Map>().map(
              (e) => LiveOrder.fromJson(Map<String, dynamic>.from(e)),
            ),
          );
        }
        _summary =
            rawSummary.isNotEmpty
                ? LiveOrderSummary.fromJson(rawSummary)
                : null;
        _totalRecords = pagination['total_records'] ?? _orders.length;
        _hasNextPage = pagination['has_next_page'] ?? false;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  // ── Refresh: reload the visible list + kick off stock recalculation ────────
  // The orders list reload is awaited as normal (so RefreshIndicator/pull-to-
  // refresh resolves on it), while the stock calculation runs in the
  // background — it does NOT block the refresh or the UI. A small toast
  // reports its outcome whenever it eventually finishes.
  Future<void> _refreshAll({bool resetPage = true}) async {
    _triggerStockCalculation(); // fire-and-forget, runs alongside the load below
    await _loadOrders(resetPage: resetPage);
  }

  Future<void> _triggerStockCalculation() async {
    try {
      final res = await _apiService.callApi(
        requestTag: 'stock_calculation',
        vcon: {'force_recalculate': true, 'specific_product': null},
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};
      final data = content['data'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true || data['success'] == false) {
        _showToast(
          content['message']?.toString() ?? 'Stock calculation failed',
          isError: true,
        );
        return;
      }

      final processed = data['products_processed'];
      _showToast(
        processed != null
            ? 'Stock recalculated for $processed products'
            : (data['message']?.toString() ?? 'Stock calculation completed'),
      );
    } catch (e) {
      if (!mounted) return;
      _showToast(
        'Stock calculation failed: ${e.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    }
  }

  void _showToast(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        backgroundColor: isError ? _danger : _success,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
  }

  // ── API: load dynamic filter data ─────────────────────────────────────────
  // Each section is fetched independently; a failure in one doesn't block others.
  // [onUpdate] is called after each successful fetch so the filter sheet rebuilds.
  Future<void> _loadFilterData({VoidCallback? onUpdate}) async {
    if (_filterDataLoading) return;
    if (mounted) setState(() => _filterDataLoading = true);
    onUpdate?.call();

    await Future.wait([
      // ── Teams ──────────────────────────────────────────────────────────────
      () async {
        try {
          final res = await _apiService.callApi(
            requestTag: 'get_team',
            vcon: {},
            requireAuth: true,
          );
          final content = res['content'] as Map<String, dynamic>? ?? {};
          final raw =
              content['teams'] ?? content['team_list'] ?? content['data'] ?? [];
          if (raw is List && mounted) {
            setState(() {
              _teamList =
                  raw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList();
            });
            onUpdate?.call();
          }
        } catch (_) {}
      }(),

      // ── Customers ──────────────────────────────────────────────────────────
      () async {
        try {
          final res = await _apiService.callApi(
            requestTag: 'user_dropdown_list',
            vcon: {'per_page': 200, 'is_active': 1},
            requireAuth: true,
          );
          final content = res['content'] as Map<String, dynamic>? ?? {};
          // Try every key the user-list API might return
          final raw =
              content['users'] ?? content['user_list'] ?? content['data'] ?? [];
          if (raw is List && mounted) {
            setState(() {
              _customerList =
                  raw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList();
            });
            onUpdate?.call();
          }
        } catch (_) {}
      }(),

      // ── Product Categories ─────────────────────────────────────────────────
      // Confirmed API key: content.product_category[], field: category_id + category_name
      () async {
        try {
          final res = await _apiService.callApi(
            requestTag: 'get_product_category_list',
            vcon: {},
            requireAuth: true,
          );
          final content = res['content'] as Map<String, dynamic>? ?? {};
          final raw =
              content['product_category'] // ← confirmed key from live API
              ??
              content['categories'] ??
              content['category_list'] ??
              content['data'] ??
              [];
          if (raw is List && mounted) {
            setState(() {
              _categoryList =
                  raw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList();
            });
            onUpdate?.call();
          }
        } catch (_) {}
      }(),

      // ── Products ───────────────────────────────────────────────────────────
      () async {
        try {
          final catIds =
              _filterCategory.split(',').where((s) => s.isNotEmpty).toList();
          final vcon = <String, dynamic>{'per_page': 200};
          if (catIds.isNotEmpty) {
            vcon['product_category_id'] =
                catIds.length == 1 ? catIds[0] : catIds;
          }
          final res = await _apiService.callApi(
            requestTag: 'get_product_category',
            vcon: vcon,
            requireAuth: true,
          );
          final content = res['content'] as Map<String, dynamic>? ?? {};
          final raw =
              content['products'] ??
              content['product_list'] ??
              content['data'] ??
              [];
          if (raw is List && mounted) {
            setState(() {
              _productList =
                  raw
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList();
            });
            onUpdate?.call();
          }
        } catch (_) {}
      }(),

      // ── Delivery Persons — only "Delivery Executive" designation ────────────
      () async {
        try {
          final list = await _apiService.getDeliveryEmployeeList();
          if (mounted) {
            setState(() {
              _deliveryPersonList =
                  list
                      .where(
                        (e) =>
                            (e['designation_name'] ?? '').toString() ==
                            'Delivery Executive',
                      )
                      .toList();
            });
            onUpdate?.call();
          }
        } catch (_) {}
      }(),
    ]);

    if (mounted) setState(() => _filterDataLoading = false);
    onUpdate?.call();
  }

  // ── Date picker ────────────────────────────────────────────────────────────
  Future<void> _pickDate(bool isFrom) async {
    HapticFeedback.lightImpact();
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _fromDate : _toDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _accent,
                onPrimary: _white,
                surface: _white,
                onSurface: _ink,
              ),
              dialogBackgroundColor: _white,
            ),
            child: child!,
          ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
      } else {
        _toDate = picked;
        if (_fromDate.isAfter(_toDate)) _fromDate = _toDate;
      }
    });
    _loadOrders();
  }

  void _openDetail(LiveOrder order) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => LiveOrderDetailScreen(
              guoruId: order.guoruId,
              orderSummary: order,
            ),
      ),
    ).then((_) => _loadOrders());
  }

  // ── Assign Trip: selection mode ─────────────────────────────────────────────
  void _enterAssignTripMode() {
    HapticFeedback.lightImpact();
    setState(() {
      _selectionMode = true;
      _selectedGuoruIds.clear();
    });
  }

  void _cancelAssignTripMode() {
    HapticFeedback.lightImpact();
    setState(() {
      _selectionMode = false;
      _selectedGuoruIds.clear();
    });
  }

  void _toggleOrderSelection(String guoruId) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedGuoruIds.contains(guoruId)) {
        _selectedGuoruIds.remove(guoruId);
      } else {
        _selectedGuoruIds.add(guoruId);
      }
    });
  }

  // ── Assign Trip: fetch today's trips ────────────────────────────────────────
  Future<List<TripInfo>> _fetchTrips() async {
    final res = await _apiService.callApi(
      requestTag: 'get_trip',
      vcon: {'department_name': 'Delivery'},
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    if (content['error'] == true) {
      throw Exception(content['message'] ?? 'Failed to load trips');
    }
    final list = (content['trips_list'] as List?) ?? [];
    return list
        .map((e) => TripInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Assign Trip: open popup modal to pick a trip and assign selected orders ─
  void _openAssignTripSheet() {
    if (_selectedGuoruIds.isEmpty) return;
    HapticFeedback.lightImpact();
    final guoruIds = _selectedGuoruIds.toList();

    showDialog(
      context: context,
      barrierDismissible: true,
      builder:
          (ctx) => _AssignTripSheet(
            orderCount: guoruIds.length,
            fetchTrips: _fetchTrips,
            onAssign: (trip) => _assignTrip(trip, guoruIds),
          ),
    );
  }

  // ── Assign Trip: call assign_trip API ───────────────────────────────────────
  Future<void> _assignTrip(TripInfo trip, List<String> guoruIds) async {
    setState(() => _isAssigningTrip = true);
    try {
      final res = await _apiService.callApi(
        requestTag: 'assign_trip',
        vcon: {'trip_id': trip.id, 'guoru_ids': guoruIds},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (!mounted) return;
      if (content['error'] == true) {
        _showSnack(
          content['message'] ?? 'Failed to assign trip',
          isError: true,
        );
        return;
      }
      final assigned = content['assigned'] as Map<String, dynamic>? ?? {};
      final successCount = (assigned['success_count'] as num?)?.toInt() ?? 0;
      final failedCount = (assigned['failed_count'] as num?)?.toInt() ?? 0;
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // close modal
      _showSnack(
        failedCount > 0
            ? 'Assigned $successCount, failed $failedCount'
            : 'Trip "${trip.tripName}" assigned to $successCount order(s)',
        isError: failedCount > 0 && successCount == 0,
      );
      setState(() {
        _selectionMode = false;
        _selectedGuoruIds.clear();
      });
      _loadOrders();
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed to assign trip: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isAssigningTrip = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? _danger : _success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // ── Active filter count (for badge) ───────────────────────────────────────
  int get _activeFilterCount {
    int n = 0;
    if (_filterType != 'all') n++;
    if (_filterOrderSource.isNotEmpty) n++;
    if (_filterSlot.isNotEmpty) n++;
    if (_filterTeam.isNotEmpty) n++;
    if (_filterCustomer.isNotEmpty) n++;
    if (_filterCategory.isNotEmpty) n++;
    if (_filterProduct.isNotEmpty) n++;
    if (_filterDeliveryPerson.isNotEmpty) n++;
    return n;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ADVANCED FILTER SHEET  (mirrors live_orders.php  #orderFilterModal)
  // Left-panel categories + right-panel options, CRM style
  // ─────────────────────────────────────────────────────────────────────────
  void _showAdvancedFilter() {
    HapticFeedback.lightImpact();

    // Temp copies of all filters
    String tmpStatus = _filterType;
    String tmpSource = _filterOrderSource;
    String tmpSlot = _filterSlot;
    Set<String> tmpTeam = Set.from(
      _filterTeam.split(',').where((s) => s.isNotEmpty),
    );
    Set<String> tmpCustomer = Set.from(
      _filterCustomer.split(',').where((s) => s.isNotEmpty),
    );
    Set<String> tmpCategory = Set.from(
      _filterCategory.split(',').where((s) => s.isNotEmpty),
    );
    Set<String> tmpProduct = Set.from(
      _filterProduct.split(',').where((s) => s.isNotEmpty),
    );
    String tmpDeliveryPerson = _filterDeliveryPerson;
    String activeCategory = 'orderStatus';
    String searchQuery = '';

    // Load dynamic data in background — pass setModal so the sheet rebuilds as data arrives
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              // Kick off data load the first time the sheet is built, passing setModal so
              // the sheet re-renders whenever a fetch completes.
              if (!_filterDataLoading &&
                  _teamList.isEmpty &&
                  _customerList.isEmpty &&
                  _categoryList.isEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadFilterData(
                    onUpdate: () {
                      if (ctx.mounted) setModal(() {});
                    },
                  );
                });
              }
              Widget _radioChip(
                String label,
                String val,
                String current,
                ValueChanged<String> onTap,
              ) {
                final active = current == val;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onTap(val);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: active ? _accent : _surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: active ? _accent : _border),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: active ? _white : _inkLight,
                      ),
                    ),
                  ),
                );
              }

              Widget _checkChip(
                String label,
                String val,
                Set<String> selected,
                ValueChanged<Set<String>> onChanged,
              ) {
                final active = selected.contains(val);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    final next = Set<String>.from(selected);
                    if (active)
                      next.remove(val);
                    else
                      next.add(val);
                    onChanged(next);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: active ? _accent : _surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: active ? _accent : _border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (active) ...[
                          const Icon(
                            Icons.check_rounded,
                            size: 12,
                            color: _white,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: active ? _white : _inkLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              // ── category badge count ──────────────────────────────────────────
              int _catCount(String cat) {
                switch (cat) {
                  case 'orderStatus':
                    return tmpStatus != 'all' ? 1 : 0;
                  case 'orderSource':
                    return tmpSource.isNotEmpty ? 1 : 0;
                  case 'deliverySlot':
                    return tmpSlot.isNotEmpty ? 1 : 0;
                  case 'team':
                    return tmpTeam.length;
                  case 'customer':
                    return tmpCustomer.length;
                  case 'category':
                    return tmpCategory.length;
                  case 'product':
                    return tmpProduct.length;
                  case 'deliveryPerson':
                    return tmpDeliveryPerson.isNotEmpty ? 1 : 0;
                  default:
                    return 0;
                }
              }

              // ── left-panel category button ────────────────────────────────────
              Widget _catButton(String cat, String label) {
                final isActive = activeCategory == cat;
                final count = _catCount(cat);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setModal(() {
                      activeCategory = cat;
                      searchQuery = '';
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: isActive ? _accent : Colors.transparent,
                      border: const Border(
                        bottom: BorderSide(color: Color(0xFFF3F4F6)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  isActive ? FontWeight.w700 : FontWeight.w500,
                              color: isActive ? _white : _ink,
                            ),
                          ),
                        ),
                        if (count > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isActive ? _white : _accent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: isActive ? _accent : _white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              // ── right panel content ───────────────────────────────────────────
              // ── Radio list tile (same style as _checkListTile but single-select) ──
              Widget _radioListTile(
                String label,
                String val,
                String current,
                ValueChanged<String> onSelect,
              ) {
                final active = current == val;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(val);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFFEFF6FF) : _white,
                      border: Border(
                        bottom: const BorderSide(color: Color(0xFFF3F4F6)),
                        left: BorderSide(
                          color: active ? _accent : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w400,
                              color: active ? _accent : _ink,
                            ),
                          ),
                        ),
                        if (active)
                          Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              color: _accent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: _white,
                              size: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget _buildRightPanel() {
                switch (activeCategory) {
                  // ── Order Status (radio list) ──
                  case 'orderStatus':
                    return ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        _radioListTile(
                          'All',
                          'all',
                          tmpStatus,
                          (v) => setModal(() => tmpStatus = v),
                        ),
                        _radioListTile(
                          'Unintercepted',
                          'unintercepted',
                          tmpStatus,
                          (v) => setModal(() => tmpStatus = v),
                        ),
                        _radioListTile(
                          'Intercepted',
                          'intercepted',
                          tmpStatus,
                          (v) => setModal(() => tmpStatus = v),
                        ),
                        _radioListTile(
                          'Accepted',
                          'accepted',
                          tmpStatus,
                          (v) => setModal(() => tmpStatus = v),
                        ),
                        _radioListTile(
                          'Canceled',
                          'canceled',
                          tmpStatus,
                          (v) => setModal(() => tmpStatus = v),
                        ),
                      ],
                    );

                  // ── Delivery Slot (radio list) ──
                  case 'deliverySlot':
                    return ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        _radioListTile(
                          'All',
                          '',
                          tmpSlot,
                          (v) => setModal(() => tmpSlot = v),
                        ),
                        _radioListTile(
                          'Early Morning',
                          'Early Morning',
                          tmpSlot,
                          (v) => setModal(() => tmpSlot = v),
                        ),
                        _radioListTile(
                          'Morning',
                          'Morning',
                          tmpSlot,
                          (v) => setModal(() => tmpSlot = v),
                        ),
                        _radioListTile(
                          'Noon',
                          'Noon',
                          tmpSlot,
                          (v) => setModal(() => tmpSlot = v),
                        ),
                        _radioListTile(
                          'Afternoon',
                          'Afternoon',
                          tmpSlot,
                          (v) => setModal(() => tmpSlot = v),
                        ),
                        _radioListTile(
                          'Evening',
                          'Evening',
                          tmpSlot,
                          (v) => setModal(() => tmpSlot = v),
                        ),
                      ],
                    );

                  // ── Order Source (radio list) ──
                  case 'orderSource':
                    return ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        _radioListTile(
                          'All',
                          '',
                          tmpSource,
                          (v) => setModal(() => tmpSource = v),
                        ),
                        _radioListTile(
                          'App Order',
                          'app',
                          tmpSource,
                          (v) => setModal(() => tmpSource = v),
                        ),
                        _radioListTile(
                          'Staff Order',
                          'staff',
                          tmpSource,
                          (v) => setModal(() => tmpSource = v),
                        ),
                      ],
                    );

                  // ── Team (multi-check, dynamic) ──
                  case 'team':
                    final filteredTeams =
                        _teamList
                            .where(
                              (t) =>
                                  searchQuery.isEmpty ||
                                  (t['team_name'] ?? '')
                                      .toString()
                                      .toLowerCase()
                                      .contains(searchQuery.toLowerCase()),
                            )
                            .toList();
                    return Column(
                      children: [
                        _searchBar(
                          searchQuery,
                          (v) => setModal(() => searchQuery = v),
                        ),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filteredTeams.isEmpty
                                  ? _emptyFilterState('No teams found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filteredTeams.map((t) {
                                          final id =
                                              t['team_id']?.toString() ?? '';
                                          final name =
                                              t['team_name']?.toString() ?? '';
                                          return _checkListTile(
                                            name,
                                            id,
                                            tmpTeam,
                                            (next) =>
                                                setModal(() => tmpTeam = next),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  // ── Customer (multi-check, dynamic) ──
                  case 'customer':
                    final filteredCusts =
                        _customerList
                            .where(
                              (c) =>
                                  searchQuery.isEmpty ||
                                  (c['first_name'] ?? c['user_name'] ?? '')
                                      .toString()
                                      .toLowerCase()
                                      .contains(searchQuery.toLowerCase()) ||
                                  (c['mobile_number'] ?? '')
                                      .toString()
                                      .contains(searchQuery),
                            )
                            .toList();
                    return Column(
                      children: [
                        _searchBar(
                          searchQuery,
                          (v) => setModal(() => searchQuery = v),
                        ),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filteredCusts.isEmpty
                                  ? _emptyFilterState('No customers found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filteredCusts.map((c) {
                                          final id =
                                              c['user_id']?.toString() ?? '';
                                          final name =
                                              c['first_name']?.toString() ??
                                              c['user_name']?.toString() ??
                                              '';
                                          return _checkListTile(
                                            name,
                                            id,
                                            tmpCustomer,
                                            (next) => setModal(
                                              () => tmpCustomer = next,
                                            ),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  // ── Category (multi-check, dynamic) ──
                  case 'category':
                    final filteredCats =
                        _categoryList
                            .where(
                              (c) =>
                                  searchQuery.isEmpty ||
                                  (c['category_name'] ?? '')
                                      .toString()
                                      .toLowerCase()
                                      .contains(searchQuery.toLowerCase()),
                            )
                            .toList();
                    return Column(
                      children: [
                        _searchBar(
                          searchQuery,
                          (v) => setModal(() => searchQuery = v),
                        ),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filteredCats.isEmpty
                                  ? _emptyFilterState('No categories found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filteredCats.map((c) {
                                          // API field confirmed: category_id (not product_category_id)
                                          final id =
                                              c['category_id']?.toString() ??
                                              c['product_category_id']
                                                  ?.toString() ??
                                              '';
                                          final name =
                                              c['category_name']?.toString() ??
                                              '';
                                          return _checkListTile(
                                            name,
                                            id,
                                            tmpCategory,
                                            (next) => setModal(
                                              () => tmpCategory = next,
                                            ),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  // ── Product (multi-check, dynamic) ──
                  case 'product':
                    final filteredProds =
                        _productList
                            .where(
                              (p) =>
                                  searchQuery.isEmpty ||
                                  (p['display_name'] ?? p['product_name'] ?? '')
                                      .toString()
                                      .toLowerCase()
                                      .contains(searchQuery.toLowerCase()),
                            )
                            .toList();
                    return Column(
                      children: [
                        _searchBar(
                          searchQuery,
                          (v) => setModal(() => searchQuery = v),
                        ),
                        if (tmpCategory.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.info_outline_rounded,
                                  size: 12,
                                  color: _accent,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Filtered by selected category',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filteredProds.isEmpty
                                  ? _emptyFilterState('No products found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filteredProds.map((p) {
                                          final id =
                                              p['qs_product_id']?.toString() ??
                                              p['product_id']?.toString() ??
                                              '';
                                          final name =
                                              p['display_name']?.toString() ??
                                              p['product_name']?.toString() ??
                                              '';
                                          return _checkListTile(
                                            name,
                                            id,
                                            tmpProduct,
                                            (next) => setModal(
                                              () => tmpProduct = next,
                                            ),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  // ── Delivery Person (single-select, dynamic, Delivery Executive only) ──
                  case 'deliveryPerson':
                    final filteredDelivery =
                        _deliveryPersonList
                            .where(
                              (e) =>
                                  searchQuery.isEmpty ||
                                  (e['employee_name'] ?? '')
                                      .toString()
                                      .toLowerCase()
                                      .contains(searchQuery.toLowerCase()) ||
                                  (e['employee_mobile_number'] ?? '')
                                      .toString()
                                      .contains(searchQuery),
                            )
                            .toList();
                    return Column(
                      children: [
                        _searchBar(
                          searchQuery,
                          (v) => setModal(() => searchQuery = v),
                        ),
                        Expanded(
                          child:
                              _filterDataLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filteredDelivery.isEmpty
                                  ? _emptyFilterState('No delivery staff found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children: [
                                      _radioListTile(
                                        'All',
                                        '',
                                        tmpDeliveryPerson,
                                        (v) => setModal(
                                          () => tmpDeliveryPerson = v,
                                        ),
                                      ),
                                      ...filteredDelivery.map((e) {
                                        final id =
                                            e['employee_id']?.toString() ?? '';
                                        final name =
                                            e['employee_name']?.toString() ??
                                            '';
                                        return _radioListTile(
                                          name,
                                          id,
                                          tmpDeliveryPerson,
                                          (v) => setModal(
                                            () => tmpDeliveryPerson = v,
                                          ),
                                        );
                                      }),
                                    ],
                                  ),
                        ),
                      ],
                    );

                  default:
                    return const SizedBox.shrink();
                }
              }

              // ── total active filters in temp state ────────────────────────────
              int totalActive =
                  (tmpStatus != 'all' ? 1 : 0) +
                  (tmpSource.isNotEmpty ? 1 : 0) +
                  (tmpSlot.isNotEmpty ? 1 : 0) +
                  tmpTeam.length +
                  tmpCustomer.length +
                  tmpCategory.length +
                  tmpProduct.length +
                  (tmpDeliveryPerson.isNotEmpty ? 1 : 0);

              return Container(
                height: MediaQuery.of(ctx).size.height * 0.85,
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  children: [
                    // ── header ──────────────────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: _border)),
                      ),
                      child: Column(
                        children: [
                          Center(
                            child: Container(
                              width: 36,
                              height: 4,
                              decoration: BoxDecoration(
                                color: _border,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [_accent, _accentDeep],
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.tune_rounded,
                                  color: _white,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                'Filter Orders',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                ),
                              ),
                              const Spacer(),
                              if (totalActive > 0)
                                GestureDetector(
                                  onTap:
                                      () => setModal(() {
                                        tmpStatus = 'all';
                                        tmpSource = '';
                                        tmpSlot = '';
                                        tmpTeam = {};
                                        tmpCustomer = {};
                                        tmpCategory = {};
                                        tmpProduct = {};
                                        tmpDeliveryPerson = '';
                                      }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _danger.withOpacity(0.08),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: _danger.withOpacity(0.2),
                                      ),
                                    ),
                                    child: const Text(
                                      'Clear all',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: _danger,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // ── body: left categories + right options ─────────────────
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Left category list
                          Container(
                            width: 130,
                            color: const Color(0xFFF9FAFB),
                            child: SingleChildScrollView(
                              child: Column(
                                children: [
                                  _catButton('orderStatus', 'Order Status'),
                                  _catButton('deliverySlot', 'Delivery Slot'),
                                  _catButton('orderSource', 'Order Source'),
                                  _catButton('team', 'Team'),
                                  _catButton('customer', 'Customer'),
                                  _catButton('category', 'Category'),
                                  _catButton('product', 'Product'),
                                  _catButton(
                                    'deliveryPerson',
                                    'Delivery Person',
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Container(width: 1, color: _border),
                          // Right options panel
                          Expanded(child: _buildRightPanel()),
                        ],
                      ),
                    ),

                    // ── footer: cancel + apply ────────────────────────────────
                    Container(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        12,
                        16,
                        MediaQuery.of(ctx).padding.bottom + 12,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: _border)),
                      ),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                color: _inkLight,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _filterType = tmpStatus;
                                _filterOrderSource = tmpSource;
                                _filterSlot = tmpSlot;
                                _filterTeam = tmpTeam.join(',');
                                _filterCustomer = tmpCustomer.join(',');
                                _filterCategory = tmpCategory.join(',');
                                _filterProduct = tmpProduct.join(',');
                                _filterDeliveryPerson = tmpDeliveryPerson;
                              });
                              Navigator.pop(ctx);
                              _loadOrders();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [_accent, _accentDeep],
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.check_rounded,
                                    color: _white,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    totalActive > 0
                                        ? 'Apply ($totalActive)'
                                        : 'Apply Filters',
                                    style: const TextStyle(
                                      color: _white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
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
              );
            },
          ),
    );
  }

  /// Search bar used inside filter panels
  Widget _searchBar(String value, ValueChanged<String> onChanged) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: TextField(
        onChanged: onChanged,
        style: const TextStyle(fontSize: 13, color: _ink),
        decoration: InputDecoration(
          hintText: 'Search…',
          hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: _inkLight,
            size: 16,
          ),
          filled: true,
          fillColor: _surface,
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _accent, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _emptyFilterState(String msg) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(msg, style: const TextStyle(fontSize: 13, color: _inkLight)),
    ),
  );

  /// Checkbox-style list tile for multi-select filters
  Widget _checkListTile(
    String label,
    String id,
    Set<String> selected,
    ValueChanged<Set<String>> onChanged,
  ) {
    final active = selected.contains(id);
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        final next = Set<String>.from(selected);
        if (active)
          next.remove(id);
        else
          next.add(id);
        onChanged(next);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFEFF6FF) : _white,
          border: Border(
            bottom: const BorderSide(color: Color(0xFFF3F4F6)),
            left: BorderSide(
              color: active ? _accent : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? _accent : _ink,
                ),
              ),
            ),
            if (active)
              Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                  color: _accent,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_rounded, color: _white, size: 11),
              ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildFilterBar(),
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _errorMessage.isNotEmpty
                      ? _buildError()
                      : _orders.isEmpty
                      ? _buildEmpty()
                      : _buildBody(),
            ),
          ],
        ),
      ),
      // ── FAB: Add Order (bottom-right, + icon only) — hidden during selection ──
      floatingActionButton:
          _selectionMode
              ? null
              : FloatingActionButton(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PlaceOrderScreen()),
                  ).then((_) => _loadOrders());
                },
                backgroundColor: _accent,
                foregroundColor: _white,
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.add_rounded, size: 26),
              ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────────
  // Back ← | icon | title | [Refresh] [Filter (with badge)]
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          // Back button
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 10),
          // Icon badge
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_accent, _accentDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(widget.icon, color: _white, size: 18),
          ),
          const SizedBox(width: 10),
          // Title
          Expanded(
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (!_selectionMode)
            // Assign Trip
            GestureDetector(
              onTap: _enterAssignTripMode,
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.alt_route_rounded, color: _accent, size: 16),
                    SizedBox(width: 5),
                    Text(
                      'Assign Trip',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _accent,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            // Cancel selection
            GestureDetector(
              onTap: _cancelAssignTripMode,
              child: Container(
                height: 34,
                width: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: const Icon(
                  Icons.close_rounded,
                  color: _inkLight,
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Confirm -> open trip picker modal
            GestureDetector(
              onTap: _selectedGuoruIds.isEmpty ? null : _openAssignTripSheet,
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: _selectedGuoruIds.isEmpty ? _border : _accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.alt_route_rounded,
                      color: _selectedGuoruIds.isEmpty ? _inkLight : _white,
                      size: 16,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _selectedGuoruIds.isEmpty
                          ? 'Assign'
                          : 'Assign (${_selectedGuoruIds.length})',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _selectedGuoruIds.isEmpty ? _inkLight : _white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Filter bar: dates + search only (filter icon moved to app bar) ─────────
  Widget _buildFilterBar() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _datePicker(
                  'From',
                  _fromDate,
                  () => _pickDate(true),
                  isFrom: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _datePicker(
                  'To',
                  _toDate,
                  () => _pickDate(false),
                  isFrom: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  style: const TextStyle(fontSize: 14, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Search by name, order ID, mobile…',
                    hintStyle: const TextStyle(color: _inkLight, fontSize: 14),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: _inkLight,
                      size: 18,
                    ),
                    suffixIcon:
                        _search.isNotEmpty
                            ? IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _inkLight,
                              ),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _search = '');
                                _loadOrders();
                              },
                            )
                            : null,
                    filled: true,
                    fillColor: _surface,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _accent, width: 1.5),
                    ),
                  ),
                  onChanged: (v) => setState(() => _search = v),
                  onSubmitted: (_) => _loadOrders(),
                ),
              ),
              const SizedBox(width: 8),
              // Filter button with active badge
              GestureDetector(
                onTap: _showAdvancedFilter,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _activeFilterCount > 0 ? _accent : _accentSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        color: _activeFilterCount > 0 ? _white : _accent,
                        size: 20,
                      ),
                      if (_activeFilterCount > 0)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                              color: _white,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '$_activeFilterCount',
                                style: const TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  color: _accent,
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
          const SizedBox(height: 8),
          _buildSortToggle(),
        ],
      ),
    );
  }

  // ── Recent / Priority sort toggle ───────────────────────────────────────
  // Recent   = order_placed_on DESC (newest orders first)
  // Priority = order_placed_on ASC  (oldest/longest-waiting orders first)
  Widget _buildSortToggle() {
    Widget _sortSeg(String label, IconData icon, String val) {
      final active = _sortOrder == val;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            if (_sortOrder == val) return;
            HapticFeedback.selectionClick();
            setState(() => _sortOrder = val);
            _loadOrders();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: active ? _accent : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: active ? _white : _inkLight),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: active ? _white : _inkLight,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          _sortSeg('Recent', Icons.history_rounded, 'recent'),
          _sortSeg('Priority', Icons.priority_high_rounded, 'priority'),
        ],
      ),
    );
  }

  Widget _datePicker(
    String label,
    DateTime date,
    VoidCallback onTap, {
    required bool isFrom,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          // ← prev day
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                if (isFrom) {
                  _fromDate = _fromDate.subtract(const Duration(days: 1));
                } else {
                  _toDate = _toDate.subtract(const Duration(days: 1));
                  if (_fromDate.isAfter(_toDate)) _fromDate = _toDate;
                }
              });
              _loadOrders();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: const Icon(
                Icons.chevron_left_rounded,
                size: 18,
                color: _accent,
              ),
            ),
          ),
          // Centre: calendar icon + label + date (tappable → date picker)
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    _fmtDisplay(date),
                    style: const TextStyle(
                      fontSize: 13,
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          // → next day
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                if (isFrom) {
                  _fromDate = _fromDate.add(const Duration(days: 1));
                  if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
                } else {
                  _toDate = _toDate.add(const Duration(days: 1));
                }
              });
              _loadOrders();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: _accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Stats strip ────────────────────────────────────────────────────────────
  Widget _buildStatsStrip() {
    if (_summary == null) return const SizedBox.shrink();
    final s = _summary!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Row(
        children: [
          _summaryCard(
            'Intercepted',
            s.interceptedTotal,
            const Color(0xFFFEF3C7),
            const Color(0xFFF59E0B),
            Icons.swap_horiz_rounded,
          ),
          const SizedBox(width: 8),
          _summaryCard(
            'Delivered',
            s.deliveredTotal,
            const Color(0xFFD1FAE5),
            const Color(0xFF10B981),
            Icons.local_shipping_rounded,
          ),
          const SizedBox(width: 8),
          _summaryCard(
            'Paid',
            s.paidTotal,
            _accentSoft,
            _accent,
            Icons.currency_rupee_rounded,
          ),
          const SizedBox(width: 8),
          _summaryCard(
            'Unpaid',
            s.unpaidTotal,
            const Color(0xFFFEE2E2),
            _danger,
            Icons.money_off_rounded,
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(
    String label,
    int count,
    Color bg,
    Color color,
    IconData icon,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_accent, _accentDeep],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$count',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: _white,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ── Body ───────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    return Column(
      children: [
        _buildStatsStrip(),
        Expanded(
          child: RefreshIndicator(
            color: _accent,
            onRefresh: _refreshAll,
            child: ListView.separated(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                16,
                12,
                16,
                96,
              ), // extra bottom for FAB
              itemCount: _orders.length + (_hasNextPage ? 1 : 0),
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                if (i == _orders.length) return _buildLoadMore();
                final order = _orders[i];
                final eligible = order.hasNoTrip;
                return _OrderCard(
                  order: order,
                  selectionMode: _selectionMode,
                  selected: _selectedGuoruIds.contains(order.guoruId),
                  eligibleForSelection: eligible,
                  onTap:
                      _selectionMode
                          ? (eligible
                              ? () => _toggleOrderSelection(order.guoruId)
                              : () => _showSnack(
                                'Already assigned to "${order.tripName.isNotEmpty ? order.tripName : 'a trip'}"',
                                isError: true,
                              ))
                          : () => _openDetail(order),
                  onCheckboxChanged:
                      (_selectionMode && eligible)
                          ? (_) => _toggleOrderSelection(order.guoruId)
                          : null,
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadMore() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: GestureDetector(
        onTap: () {
          setState(() => _page++);
          _loadOrders(resetPage: false);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _accent.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.expand_more_rounded, color: _accent, size: 18),
              const SizedBox(width: 6),
              Text(
                'Load more (${_totalRecords - _orders.length} remaining)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Shimmer ────────────────────────────────────────────────────────────────
  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }

  // ── Error ──────────────────────────────────────────────────────────────────
  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: _danger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Could not load orders',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: _loadOrders,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: _white, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: _white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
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

  // ── Empty ──────────────────────────────────────────────────────────────────
  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: _accentSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.inbox_rounded, color: _accent, size: 36),
          ),
          const SizedBox(height: 16),
          const Text(
            'No orders found',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${_fmtDisplay(_fromDate)} – ${_fmtDisplay(_toDate)}',
            style: const TextStyle(fontSize: 13, color: _inkLight),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final LiveOrder order;
  final VoidCallback onTap;
  final bool selectionMode;
  final bool selected;
  final bool eligibleForSelection;
  final ValueChanged<bool?>? onCheckboxChanged;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _selectedGreen = Color(0xFF10B981);

  const _OrderCard({
    required this.order,
    required this.onTap,
    this.selectionMode = false,
    this.selected = false,
    this.eligibleForSelection = true,
    this.onCheckboxChanged,
  });

  /// Convert "YYYY-MM-DD" → "DD-MM-YYYY"  (date only)
  static String _fmtDDMMYYYY(String raw) {
    if (raw.isEmpty) return raw;
    try {
      final datePart = raw.split(' ').first;
      final parts = datePart.split('-');
      if (parts.length != 3) return raw;
      return '${parts[2]}-${parts[1]}-${parts[0]}';
    } catch (_) {
      return raw;
    }
  }

  /// Return the date + time + AM/PM portion from "YYYY-MM-DD HH:mm:ss AM"
  /// e.g. "2026-06-06 09:21:39 AM" → "06 Jun, 09:21 AM"
  static const List<String> _months = [
    '',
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

  static String _fmtDateTime(String raw) {
    if (raw.isEmpty) return '';
    try {
      final parts = raw.trim().split(' ');
      if (parts.isEmpty) return '';
      final dateParts = parts[0].split('-');
      if (dateParts.length != 3) return raw;
      final day = dateParts[2];
      final month = int.tryParse(dateParts[1]) ?? 0;
      final monthStr =
          (month >= 1 && month <= 12) ? _months[month] : dateParts[1];
      final time = _fmtTime(raw);
      return time.isNotEmpty ? '$day $monthStr, $time' : '$day $monthStr';
    } catch (_) {
      return raw;
    }
  }

  /// Return the time + AM/PM portion from "YYYY-MM-DD HH:mm:ss AM"
  /// e.g. "2026-06-06 09:21:39 AM" → "09:21 AM"
  static String _fmtTime(String raw) {
    if (raw.isEmpty) return '';
    try {
      final parts = raw.trim().split(' ');
      if (parts.length >= 3) {
        final timeParts = parts[1].split(':');
        final hhmm = '${timeParts[0]}:${timeParts[1]}';
        return '$hhmm ${parts[2]}';
      } else if (parts.length == 2) {
        final timeParts = parts[1].split(':');
        return '${timeParts[0]}:${timeParts[1]}';
      }
      return '';
    } catch (_) {
      return '';
    }
  }

  /// Display-only: hide the first 5 characters of the user ID
  /// (e.g. "TFMU_00002728" → "00002728").
  static String _displayUserId(String raw) =>
      raw.length > 5 ? raw.substring(5) : raw;

  @override
  Widget build(BuildContext context) {
    final isStaff = order.isStaffOrder;
    final isCancelled = order.orderType.toLowerCase() == 'canceled';
    final isDimmed = selectionMode && !eligibleForSelection;
    final cardBg =
        isDimmed
            ? const Color(0xFFF7F8FA)
            : isCancelled
            ? const Color(0xFFF3F4F6)
            : _white;
    final cardBorder =
        isCancelled
            ? const Color(0xFFD1D5DB)
            : isStaff
            ? const Color(0xFFE9D5FF)
            : _border;

    return Opacity(
      opacity: isDimmed ? 0.55 : 1,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? _selectedGreen : cardBorder,
              width: selected ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: order.orderTypeColor.withOpacity(0.07),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── TOP HALF: User Details ─────────────────────────────────────
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Selection checkbox (only in Assign Trip selection mode)
                      if (selectionMode) ...[
                        SizedBox(
                          width: 24,
                          child: Center(
                            child:
                                eligibleForSelection
                                    ? Checkbox(
                                      value: selected,
                                      onChanged: onCheckboxChanged,
                                      activeColor: _selectedGreen,
                                      visualDensity: VisualDensity.compact,
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    )
                                    : const Icon(
                                      Icons.lock_outline_rounded,
                                      size: 16,
                                      color: _inkLight,
                                    ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Row 1: person icon | user name | payment status badge
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.person_rounded,
                                  size: 14,
                                  color: _inkLight,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    order.userName,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: _ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: order.paymentModeBg,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: order.paymentModeColor.withOpacity(
                                        0.35,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    order.paymentStatus.toLowerCase() == 'paid'
                                        ? 'Paid'
                                        : 'Unpaid',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: order.paymentModeColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            // Row 2: user ID | order placed on (date + time)
                            Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.badge_outlined,
                                        size: 11,
                                        color: _inkLight,
                                      ),
                                      const SizedBox(width: 3),
                                      Expanded(
                                        child: Text(
                                          _displayUserId(order.userId),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                            color: _inkLight,
                                            fontFamily: 'monospace',
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_fmtDateTime(
                                  order.orderPlacedOn,
                                ).isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.access_time_rounded,
                                    size: 11,
                                    color: _inkLight,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    _fmtDateTime(order.orderPlacedOn),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: _inkLight,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                // Row 3: Location | Mobile number
                Row(
                  children: [
                    Icon(
                      Icons.location_on_rounded,
                      size: 13,
                      color:
                          order.latLong.isNotEmpty
                              ? const Color(0xFF34A853)
                              : _inkLight,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: GestureDetector(
                        onTap:
                            order.latLong.isNotEmpty
                                ? () async {
                                  final parts = order.latLong.split(',');
                                  final lat =
                                      parts.isNotEmpty ? parts[0].trim() : '';
                                  final lng =
                                      parts.length > 1 ? parts[1].trim() : '';
                                  // Try native Maps app first; fall back to browser
                                  final nativeUri = Uri.parse(
                                    'geo:$lat,$lng?q=$lat,$lng',
                                  );
                                  final webUri = Uri.parse(
                                    'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                                  );
                                  try {
                                    await launchUrl(
                                      nativeUri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                  } catch (_) {
                                    await launchUrl(
                                      webUri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                  }
                                }
                                : null,
                        child: Text(
                          [
                            order.area,
                            order.city,
                          ].where((s) => s.isNotEmpty).join(', '),
                          style: TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                            fontWeight:
                                order.latLong.isNotEmpty
                                    ? FontWeight.w500
                                    : FontWeight.w400,
                            decoration: TextDecoration.none,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () async {
                        final uri = Uri(
                          scheme: 'tel',
                          path: order.mobileNumber,
                        );
                        if (await canLaunchUrl(uri)) launchUrl(uri);
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.call_rounded,
                            size: 13,
                            color: _accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            order.mobileNumber,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 6),
                Container(height: 1, color: _border),
                const SizedBox(height: 6),

                // ── BOTTOM HALF: Order Details ─────────────────────────────────
                // Row 1: Order ID | ₹Amount
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.receipt_long_rounded,
                            size: 13,
                            color:
                                order.orderType.toLowerCase() == 'unintercepted'
                                    ? const Color(0xFFEF4444)
                                    : order.orderType.toLowerCase() ==
                                        'intercepted'
                                    ? const Color(0xFF10B981)
                                    : _inkLight,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              order.guoruId,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color:
                                    order.orderType.toLowerCase() ==
                                            'unintercepted'
                                        ? const Color(0xFFEF4444)
                                        : order.orderType.toLowerCase() ==
                                            'intercepted'
                                        ? const Color(0xFF10B981)
                                        : _ink,
                                letterSpacing: -0.1,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (order.orderValue > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '₹${order.orderValue % 1 == 0 ? order.orderValue.toInt().toString() : order.orderValue.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),

                // Row 3: Delivery date + slot | items icon+count (end)
                Row(
                  children: [
                    const Icon(
                      Icons.local_shipping_outlined,
                      size: 12,
                      color: Color(0xFF10B981),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _fmtDDMMYYYY(order.deliveryDate),
                      style: const TextStyle(fontSize: 11, color: _inkLight),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD1FAE5),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${order.deliverySlot} (${order.noon})',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.inventory_2_rounded,
                      size: 13,
                      color: isStaff ? const Color(0xFF6D28D9) : _accent,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${order.itemsCount}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isStaff ? const Color(0xFF6D28D9) : _accent,
                      ),
                    ),
                  ],
                ),

                if (order.hasDeliveryPerson) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.two_wheeler_rounded,
                        size: 12,
                        color: _accent,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          order.deliveryPersonName.isNotEmpty
                              ? order.deliveryPersonName
                              : order.deliveryPersonId,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _accent,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.09),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 10, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    ),
  );

  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

// ─────────────────────────────────────────────────────────────────────────────
// ASSIGN TRIP BOTTOM SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _AssignTripSheet extends StatefulWidget {
  final int orderCount;
  final Future<List<TripInfo>> Function() fetchTrips;
  final Future<void> Function(TripInfo trip) onAssign;

  const _AssignTripSheet({
    required this.orderCount,
    required this.fetchTrips,
    required this.onAssign,
  });

  @override
  State<_AssignTripSheet> createState() => _AssignTripSheetState();
}

class _AssignTripSheetState extends State<_AssignTripSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);

  bool _loading = true;
  bool _assigning = false;
  String _error = '';
  List<TripInfo> _trips = [];
  TripInfo? _selectedTrip;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final trips = await widget.fetchTrips();
      if (!mounted) return;
      setState(() {
        _trips = trips;
        _selectedTrip = trips.isNotEmpty ? trips.first : null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load trips: $e';
        _loading = false;
      });
    }
  }

  Future<void> _handleAssign() async {
    if (_selectedTrip == null || _assigning) return;
    setState(() => _assigning = true);
    try {
      await widget.onAssign(_selectedTrip!);
    } finally {
      if (mounted) setState(() => _assigning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.alt_route_rounded,
                    color: _accent,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Assign Trip',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      Text(
                        '${widget.orderCount} order(s) selected',
                        style: const TextStyle(fontSize: 12, color: _inkLight),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: _inkLight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: _accent,
                    ),
                  ),
                ),
              )
            else if (_error.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _error,
                    style: const TextStyle(fontSize: 13, color: _danger),
                  ),
                  const SizedBox(height: 10),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ],
              )
            else if (_trips.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No trips available for today.',
                  style: TextStyle(fontSize: 13, color: _inkLight),
                ),
              )
            else ...[
              const Text(
                'Trip Name',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F4FA),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<TripInfo>(
                    value: _selectedTrip,
                    isExpanded: true,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: _inkLight,
                    ),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                    items:
                        _trips
                            .map(
                              (t) => DropdownMenuItem<TripInfo>(
                                value: t,
                                child: Text(
                                  '${t.tripName} (${t.employeeName})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                    onChanged: (t) => setState(() => _selectedTrip = t),
                  ),
                ),
              ),
              if (_selectedTrip != null) ...[
                const SizedBox(height: 8),
                Text(
                  '${_selectedTrip!.orderCount} existing order(s) · ${_selectedTrip!.itemCount} item(s)',
                  style: const TextStyle(fontSize: 11.5, color: _inkLight),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed:
                      (_selectedTrip == null || _assigning)
                          ? null
                          : _handleAssign,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: _white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child:
                      _assigning
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: _white,
                            ),
                          )
                          : const Text(
                            'Assign',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER CARD
// ─────────────────────────────────────────────────────────────────────────────
class _ShimmerCard extends StatefulWidget {
  const _ShimmerCard();

  @override
  State<_ShimmerCard> createState() => _ShimmerCardState();
}

class _ShimmerCardState extends State<_ShimmerCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _anim = Tween<double>(
      begin: 0.35,
      end: 0.85,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        final c =
            Color.lerp(
              const Color(0xFFE4E8F0),
              const Color(0xFFF6F7FA),
              _anim.value,
            )!;
        return Container(
          height: 110,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 120,
                    height: 13,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: 80,
                    height: 22,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(height: 1, color: const Color(0xFFE4E8F0)),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                height: 11,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 7),
              Container(
                width: 180,
                height: 10,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
