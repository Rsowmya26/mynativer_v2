// lib/screens/operations/assignment_list_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// ASSIGNMENT LIST SCREEN
//
// Displays eligible unassigned orders that can be assigned to clusters.
// Supports filtering by cluster ID (e.g. drilling in from a manual cluster).
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../../shared/stage_orders_tab.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS
// ─────────────────────────────────────────────────────────────────────────────
const Color _white = Color(0xFFFFFFFF);
const Color _surface = Color(0xFFF5F7FB);
const Color _ink = Color(0xFF111318);
const Color _inkLight = Color(0xFF6B7280);
const Color _inkLighter = Color(0xFFB0B8C8);
const Color _border = Color(0xFFE4E8F0);

const Color _accent = Color(0xFF3B6FFF);
const Color _accentDeep = Color(0xFF6C4EFF);
const Color _accentSoft = Color(0xFFEAEEFF);

const Color _success = Color(0xFF10B981);
const Color _warning = Color(0xFFF59E0B);
const Color _danger = Color(0xFFEF4444);
const Color _indigo = Color(0xFF6366F1);

// ─────────────────────────────────────────────────────────────────────────────
// CURRENCY HELPERS — same as ChangeLogApprovalScreen / payment_approver:
// the ₹ symbol is rendered in a lighter grey, the amount keeps its own style.
// ─────────────────────────────────────────────────────────────────────────────
Widget _currencyText(
  String formatted,
  TextStyle valueStyle, {
  TextAlign? textAlign,
  TextOverflow? overflow,
}) {
  final spaceIdx = formatted.indexOf(' ');
  final symbol = spaceIdx == -1 ? '' : formatted.substring(0, spaceIdx);
  final value = spaceIdx == -1 ? formatted : formatted.substring(spaceIdx + 1);
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$symbol ',
          style: valueStyle.copyWith(color: _inkLighter),
        ),
        TextSpan(text: value, style: valueStyle),
      ],
    ),
    textAlign: textAlign,
    overflow: overflow,
  );
}

// Indian-comma currency formatting, e.g. 1234.5 -> "₹ 1,234.50".
String _formatIndianCurrency(double amount) {
  final formatted = amount.toStringAsFixed(2);
  final parts = formatted.split('.');
  final integerPart = parts[0];
  final decimalPart = parts.length > 1 ? '.${parts[1]}' : '';
  final length = integerPart.length;
  if (length <= 3) return '₹ $integerPart$decimalPart';
  final lastThree = integerPart.substring(length - 3);
  final remaining = integerPart.substring(0, length - 3);
  final remainingWithCommas = remaining.replaceAllMapped(
    RegExp(r'(\d{1,2})(?=(\d{2})+(?!\d))'),
    (match) => '${match[1]},',
  );
  return '₹ $remainingWithCommas,$lastThree$decimalPart';
}

// ─────────────────────────────────────────────────────────────────────────────
// MODEL
// ─────────────────────────────────────────────────────────────────────────────

// Single line-item inside an order — used by the "View Items" popup.
class OrderItem {
  final String productId;
  final String productName;
  final double qty;
  final double packedQty;
  final double rate;
  final double price;
  final String unitName;
  // ── return-type only ──────────────────────────────────────────────────
  final String billId; // per-item bill id, used when assigning return pickups
  final double returnValue; // per-item return amount (replaces `price`)

  const OrderItem({
    required this.productId,
    required this.productName,
    this.qty = 0,
    this.packedQty = 0,
    this.rate = 0,
    this.price = 0,
    this.unitName = '',
    this.billId = '',
    this.returnValue = 0,
  });

  factory OrderItem.fromJson(Map<String, dynamic> j) => OrderItem(
    productId: j['product_id']?.toString() ?? '',
    productName: j['product_name']?.toString() ?? '',
    qty: double.tryParse(j['qty']?.toString() ?? '') ?? 0,
    packedQty: double.tryParse(j['packed_qty']?.toString() ?? '') ?? 0,
    rate: double.tryParse(j['rate']?.toString() ?? '') ?? 0,
    price: double.tryParse(j['price']?.toString() ?? '') ?? 0,
    unitName: j['unit_name']?.toString() ?? '',
    billId: j['bill_id']?.toString() ?? '',
    returnValue: double.tryParse(j['return_value']?.toString() ?? '') ?? 0,
  );
}

class AssignmentOrder {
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
  final String userClusterId;
  final String userClusterName;
  final String teamId;
  final String teamName;
  final String orderSource;
  final int itemsCount;
  final double orderValue;
  final List<OrderItem> items;
  final bool isApproved;
  final String? deliveryClusterId;
  final String deliveryClusterName;
  final bool isClustered;
  final String assignedEmployeeName;
  final bool reassignmentWindowWaived;
  final bool routineClusterEligible;
  final String clusterAssignmentType; // "routine" | "manual"

  // ── payment info (live orders) ─────────────────────────────────────────
  final String paymentStatus; // 'paid' | 'partially_paid' | 'unpaid'
  final String paymentStatusLabel; // e.g. 'Partially Paid'
  final bool isPartialPayment;
  final double amountPaid;
  final double balanceAmount;

  // ── order type + return-only fields ───────────────────────────────────
  // "live_orders" (packed/unapproved orders) or "return" (return-pickup
  // eligible orders). The combined list API tags every order with this.
  final String type;
  final String billDate; // return-type equivalent of orderPlacedOn
  final double returnValue; // return-type equivalent of orderValue
  final String deliveryClusterAssignedAt;
  final bool reassignmentWindowOpen; // return-type equivalent of *Waived

  const AssignmentOrder({
    required this.guoruId,
    required this.userId,
    required this.userName,
    this.deliveryDate = '',
    this.deliverySlot = '',
    this.noon = '',
    this.orderPlacedOn = '',
    this.mobileNumber = '',
    this.alterMobileNumber = '',
    this.address = '',
    this.area = '',
    this.city = '',
    this.pincode = '',
    this.userClusterId = '',
    this.userClusterName = '',
    this.teamId = '',
    this.teamName = '',
    this.orderSource = '',
    this.itemsCount = 0,
    this.orderValue = 0,
    this.items = const [],
    this.isApproved = false,
    this.deliveryClusterId,
    this.deliveryClusterName = '',
    this.isClustered = false,
    this.assignedEmployeeName = '',
    this.reassignmentWindowWaived = false,
    this.routineClusterEligible = false,
    this.clusterAssignmentType = '',
    this.type = 'live_orders',
    this.billDate = '',
    this.returnValue = 0,
    this.deliveryClusterAssignedAt = '',
    this.reassignmentWindowOpen = false,
    this.paymentStatus = '',
    this.paymentStatusLabel = '',
    this.isPartialPayment = false,
    this.amountPaid = 0,
    this.balanceAmount = 0,
  });

  bool get isManualOnly => clusterAssignmentType.toLowerCase() == 'manual';
  bool get hasAssignedEmployee => assignedEmployeeName.isNotEmpty;
  bool get isReturn => type.toLowerCase() == 'return';

  // ── payment badge helpers ──────────────────────────────────────────────
  // Amounts alone also prove a partial payment (some responses omit the flag).
  bool get _hasPartialAmounts => amountPaid > 0 && balanceAmount > 0;
  // The badge text comes straight from the API's `payment_status_label`.
  bool get hasPaymentInfo => paymentStatusLabel.isNotEmpty;
  bool get isPaid => paymentStatus.toLowerCase() == 'paid';
  bool get isPartiallyPaid =>
      !isPaid &&
      (paymentStatus.toLowerCase() == 'partially_paid' ||
          isPartialPayment ||
          _hasPartialAmounts);
  // Popup/ⓘ icon depend ONLY on the partial flag, so a now-"Paid" order that
  // was paid in parts still shows its details.
  bool get showPartialInfo =>
      isPartialPayment ||
      paymentStatus.toLowerCase() == 'partially_paid' ||
      _hasPartialAmounts;

  // ── type-aware accessors ───────────────────────────────────────────────
  // Return-pickup orders carry the "order placed at" / "order value" /
  // "clustered" / "reassignable" concepts under different field names
  // (bill_date, return_value, delivery_cluster_id presence,
  // reassignment_window_open) — these getters pick the right source so the
  // UI doesn't need type-checks scattered everywhere.
  // Falls back to the sum of line items when the order-level value is 0 /
  // missing (same idea as the reference screen's _groupTotal).
  double get displayValue {
    if (isReturn) return returnValue;
    if (orderValue > 0) return orderValue;
    return items.fold<double>(0, (sum, it) => sum + it.price);
  }

  String get displayPlacedOnRaw => isReturn ? billDate : orderPlacedOn;

  int get displayItemsCount => isReturn ? items.length : itemsCount;

  bool get effectiveIsClustered =>
      isReturn ? (deliveryClusterId?.isNotEmpty ?? false) : isClustered;

  bool get canReassign =>
      isReturn ? reassignmentWindowOpen : reassignmentWindowWaived;

  // Bill ids for this order's line items — required when assigning
  // return-pickup orders to a manual cluster (sent as `bill_ids` instead of
  // `guoru_ids`).
  List<String> get billIds =>
      items.map((it) => it.billId).where((id) => id.isNotEmpty).toList();

  factory AssignmentOrder.fromJson(Map<String, dynamic> j) => AssignmentOrder(
    guoruId: j['guoru_id']?.toString() ?? '',
    userId: j['user_id']?.toString() ?? '',
    userName: j['user_name']?.toString() ?? '',
    deliveryDate: j['delivery_date']?.toString() ?? '',
    deliverySlot: j['delivery_slot']?.toString() ?? '',
    noon: j['noon']?.toString() ?? '',
    orderPlacedOn: j['order_placed_on']?.toString() ?? '',
    mobileNumber: j['mobile_number']?.toString() ?? '',
    alterMobileNumber: j['alter_mobile_number']?.toString() ?? '',
    address: j['address']?.toString() ?? '',
    area: j['area']?.toString() ?? '',
    city: j['city']?.toString() ?? '',
    pincode: j['pincode']?.toString() ?? '',
    userClusterId: j['user_cluster_id']?.toString() ?? '',
    userClusterName: j['user_cluster_name']?.toString() ?? '',
    teamId: j['team_id']?.toString() ?? '',
    teamName: j['team_name']?.toString() ?? '',
    orderSource: j['order_source']?.toString() ?? '',
    itemsCount: int.tryParse(j['items_count']?.toString() ?? '') ?? 0,
    orderValue: double.tryParse(j['order_value']?.toString() ?? '') ?? 0,
    items: [
      for (final it in (j['items'] as List? ?? []))
        if (it is Map) OrderItem.fromJson(Map<String, dynamic>.from(it)),
    ],
    isApproved: j['is_approved'] == true,
    deliveryClusterId:
        (j['delivery_cluster_id']?.toString().isNotEmpty ?? false)
            ? j['delivery_cluster_id'].toString()
            : null,
    deliveryClusterName: j['delivery_cluster_name']?.toString() ?? '',
    isClustered: j['is_clustered'] == true,
    // Assigned rider's name, once the order is clustered.
    assignedEmployeeName: j['delivery_person_name']?.toString() ?? '',
    reassignmentWindowWaived: j['reassignment_window_waived'] == true,
    routineClusterEligible: j['routine_cluster_eligible'] == true,
    clusterAssignmentType: j['cluster_assignment_type']?.toString() ?? '',
    type: j['type']?.toString() ?? 'live_orders',
    billDate: j['bill_date']?.toString() ?? '',
    returnValue: double.tryParse(j['return_value']?.toString() ?? '') ?? 0,
    deliveryClusterAssignedAt:
        j['delivery_cluster_assigned_at']?.toString() ?? '',
    reassignmentWindowOpen: j['reassignment_window_open'] == true,
    paymentStatus: j['payment_status']?.toString() ?? '',
    paymentStatusLabel: j['payment_status_label']?.toString() ?? '',
    isPartialPayment:
        j['is_partial_payment'] == true ||
        j['is_partial_payment']?.toString() == '1' ||
        j['is_partial_payment']?.toString().toLowerCase() == 'true',
    amountPaid: double.tryParse(j['amount_paid']?.toString() ?? '') ?? 0,
    balanceAmount: double.tryParse(j['balance_amount']?.toString() ?? '') ?? 0,
  );
}

// Lightweight option model for the "Assign to Manual Cluster" dropdown
class ManualClusterOption {
  final String manualClusterId;
  final String manualClusterName;
  final String employeeName;
  final int assignedOrderCount;

  const ManualClusterOption({
    required this.manualClusterId,
    required this.manualClusterName,
    this.employeeName = '',
    this.assignedOrderCount = 0,
  });

  factory ManualClusterOption.fromJson(Map<String, dynamic> j) =>
      ManualClusterOption(
        manualClusterId: j['manual_cluster_id']?.toString() ?? '',
        manualClusterName: j['manual_cluster_name']?.toString() ?? '',
        employeeName: j['employee_name']?.toString() ?? '',
        assignedOrderCount:
            int.tryParse(j['assigned_order_count']?.toString() ?? '') ?? 0,
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class AssignmentListScreen extends StatefulWidget {
  final DateTime? initialDate;
  final String? clusterId;
  final String? clusterName;
  final Function(DateTime)? onDateChanged; // ← NEW: callback for parent
  final bool showHeader; // ← NEW: hide title/back button when embedded

  const AssignmentListScreen({
    super.key,
    this.initialDate,
    this.clusterId,
    this.clusterName,
    this.onDateChanged,
    this.showHeader = true,
  });

  @override
  State<AssignmentListScreen> createState() => AssignmentListScreenState();
}

// Make state public for parent widgets that hold a GlobalKey to this screen
class AssignmentListScreenState extends State<AssignmentListScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _searchDebounce;
  bool _searchExpanded = false;

  // ── Tabs: Grouping list | Grouped List ───────────────────────────────
  late final TabController _tabController;

  // ── State ──────────────────────────────────────────────────────────────
  List<AssignmentOrder> _orders = [];
  bool _isLoading = false;
  String _errorMessage = '';

  DateTime? _selectedDate;
  String _search = '';
  String? _filterClusterId; // ← NEW: filter by cluster ID

  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 30;

  // ── Selection + Assign flow ───────────────────────────────────────────
  final Set<String> _selectedGuoruIds = {};
  bool _isAssigning = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      setState(() {}); // refresh AppBar/FAB — only shown on "Grouping list"
    });
    _selectedDate = widget.initialDate ?? DateTime.now();
    _filterClusterId = widget.clusterId;
    _loadOrders();
    _fetchProjectionOrderSilently(); // fire-and-forget, no UI feedback
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _searchDebounce?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  // ── Public refresh method for parent widgets holding a GlobalKey ──────────────────────
  void refresh({String? clusterId}) {
    setState(() {
      if (clusterId != null) _filterClusterId = clusterId;
      _currentPage = 1;
      _selectedGuoruIds.clear();
    });
    _loadOrders();
  }

  // ── Helpers ────────────────────────────────────────────────────────────
  String _fmtApi(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtDisplay(String apiDate) {
    if (apiDate.isEmpty) return '—';
    final d = DateTime.tryParse(apiDate);
    if (d == null) return apiDate;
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

  String _fmtTime(String raw) {
    if (raw.isEmpty) return '—';
    final parts = raw.split(' ');
    return parts.length >= 3 ? '${parts[1]} ${parts[2]}' : raw;
  }

  // Display-only: hide the first 5 characters of the user ID
  // (e.g. "TFMU_00002728" → "00002728"). The underlying order.userId is
  // left untouched — only this row's rendering is trimmed.
  String _displayUserId(String raw) => raw.length > 5 ? raw.substring(5) : raw;

  bool _isToday(DateTime d) {
    final now = DateTime.now();
    return d.year == now.year && d.month == now.month && d.day == now.day;
  }

  // Price rule: always 2 decimals (rounded) + Indian grouping.
  // 1234.5 -> ₹ 1,234.50 | 1235 -> ₹ 1,235.00 | 100000 -> ₹ 1,00,000.00
  String _fmtCurrency(double amount) => _formatIndianCurrency(amount);

  void _showSnack(String message, {bool success = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? _success : _danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(12),
      ),
    );
  }

  // ── Selection helpers ─────────────────────────────────────────────────
  // Only unclustered orders (is_clustered == false) can be selected for the
  // assign flow. Clustered orders are excluded either way — if the
  // reassignment window is waived they can still be individually edited via
  // the cluster row's edit icon, otherwise they're fully locked.
  //
  // Selections must also be same-type: once a Routine-eligible order is
  // selected, only other Routine-eligible orders can join the selection
  // (and likewise Manual can only join Manual) — mixing the two isn't
  // allowed since the bulk "Assign" flow assigns them differently.
  void _toggleSelected(AssignmentOrder order) {
    if (order.effectiveIsClustered) return;
    final isSelected = _selectedGuoruIds.contains(order.guoruId);
    if (!isSelected && _selectedGuoruIds.isNotEmpty) {
      final firstSelectedId = _selectedGuoruIds.first;
      final firstSelected = _orders.firstWhere(
        (o) => o.guoruId == firstSelectedId,
        orElse: () => order,
      );
      if (firstSelected.isManualOnly != order.isManualOnly) {
        _showSnack(
          order.isManualOnly
              ? 'Deselect routine orders first to select a manual order.'
              : 'Deselect manual orders first to select a routine order.',
          success: false,
        );
        return;
      }
    }
    HapticFeedback.selectionClick();
    setState(() {
      if (isSelected) {
        _selectedGuoruIds.remove(order.guoruId);
      } else {
        _selectedGuoruIds.add(order.guoruId);
      }
    });
  }

  void _clearSelection() {
    if (_selectedGuoruIds.isEmpty) return;
    setState(() => _selectedGuoruIds.clear());
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: get_manual_cluster (dropdown source for manual assignment)
  // ═══════════════════════════════════════════════════════════════════════
  Future<List<ManualClusterOption>> _fetchManualClusters() async {
    final date = _selectedDate ?? DateTime.now();
    final res = await _apiService.callApi(
      requestTag: 'get_manual_cluster',
      vcon: {
        'from_date': _fmtApi(date),
        'to_date': _fmtApi(date),
        'department': 'Delivery',
        // Only clusters that are NOT completed yet (tat/distance still
        // empty) can take new orders. Use 'completed' to list finished ones.
        'type': 'not_completed',
        'sort_order': 'recent',
        'page': 1,
        'per_page': 50,
      },
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    if (content['error'] == true) {
      throw Exception(
        content['message']?.toString() ?? 'Failed to load manual clusters',
      );
    }
    final raw = content['manual_clusters_list'] as List? ?? [];
    return [
      for (final item in raw)
        if (item is Map)
          ManualClusterOption.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  // 'hyviun' | 'velon' — picks the brand of the delivery-grouped email.
  // Same source as ChangeLogApprovalScreen (getEmployeeProfile ->
  // current_business_type). A failure here must never block assignment, so it
  // falls back to '' (server -> hyviun).
  Future<String> _fetchBusinessType() async {
    try {
      final profile = await _apiService.getEmployeeProfile();
      final bt = (profile['current_business_type'] ?? '').toString();
      debugPrint('[AssignCluster] current_business_type="$bt"');
      return bt;
    } catch (e) {
      debugPrint('[AssignCluster] getEmployeeProfile failed: $e');
      return '';
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: assign_manual_cluster (shared by both the bulk "Assign" flow and
  // the single-order "Edit" flow — same endpoint, same request shape)
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _submitAssignmentFor(
    List<AssignmentOrder> orders, {
    required bool isManual,
    String? manualClusterId,
  }) async {
    if (orders.isEmpty) return;

    setState(() => _isAssigning = true);

    try {
      int successCount = 0;
      int failedCount = 0;
      final errors = <String>[];
      final businessType = await _fetchBusinessType();

      if (isManual) {
        if (manualClusterId == null || manualClusterId.isEmpty) {
          throw Exception('Please select a manual cluster');
        }

        // The combined list mixes two order types with different assignment
        // payloads: live orders are assigned by `guoru_ids`, while return
        // pickups are assigned by the individual `bill_ids` of their line
        // items. Split the selection and fire one call per type present.
        final liveOrders = orders.where((o) => !o.isReturn).toList();
        final returnOrders = orders.where((o) => o.isReturn).toList();

        if (liveOrders.isNotEmpty) {
          final res = await _apiService.callApi(
            requestTag: 'assign_manual_cluster',
            vcon: {
              'cluster_id': manualClusterId,
              'guoru_ids': [for (final o in liveOrders) o.guoruId],
              'manual_cluster': true,
              'business_type': businessType,
            },
            requireAuth: true,
          );
          final content = res['content'] as Map<String, dynamic>? ?? {};
          if (content['error'] == true) {
            throw Exception(
              content['message']?.toString() ?? 'Assignment failed',
            );
          }
          final assigned = content['assigned'] as Map<String, dynamic>? ?? {};
          successCount +=
              int.tryParse(assigned['success_count']?.toString() ?? '') ?? 0;
          failedCount +=
              int.tryParse(assigned['failed_count']?.toString() ?? '') ?? 0;
        }

        if (returnOrders.isNotEmpty) {
          final billIds = [for (final o in returnOrders) ...o.billIds];
          if (billIds.isEmpty) {
            throw Exception(
              'No bill IDs found for the selected return order(s)',
            );
          }
          final res = await _apiService.callApi(
            requestTag: 'assign_manual_cluster',
            vcon: {
              'cluster_id': manualClusterId,
              'bill_ids': billIds,
              'manual_cluster': true,
              'business_type': businessType,
            },
            requireAuth: true,
          );
          final content = res['content'] as Map<String, dynamic>? ?? {};
          if (content['error'] == true) {
            throw Exception(
              content['message']?.toString() ?? 'Assignment failed',
            );
          }
          final assignedReturns =
              content['assigned_returns'] as Map<String, dynamic>? ?? {};
          successCount +=
              int.tryParse(
                assignedReturns['success_count']?.toString() ?? '',
              ) ??
              0;
          failedCount +=
              int.tryParse(assignedReturns['failed_count']?.toString() ?? '') ??
              0;
        }
      } else {
        final groups = <String, List<String>>{};
        for (final o in orders) {
          if (!o.routineClusterEligible || o.userClusterId.isEmpty) continue;
          groups.putIfAbsent(o.userClusterId, () => []).add(o.guoruId);
        }
        if (groups.isEmpty) {
          throw Exception('None of the selected orders are routine-eligible');
        }
        for (final entry in groups.entries) {
          final res = await _apiService.callApi(
            requestTag: 'assign_manual_cluster',
            vcon: {
              'cluster_id': entry.key,
              'guoru_ids': entry.value,
              'manual_cluster': false,
              'business_type': businessType,
            },
            requireAuth: true,
          );
          final content = res['content'] as Map<String, dynamic>? ?? {};
          if (content['error'] == true) {
            errors.add(
              content['message']?.toString() ?? 'Failed for ${entry.key}',
            );
            continue;
          }
          final assigned = content['assigned'] as Map<String, dynamic>? ?? {};
          successCount +=
              int.tryParse(assigned['success_count']?.toString() ?? '') ?? 0;
          failedCount +=
              int.tryParse(assigned['failed_count']?.toString() ?? '') ?? 0;
        }
      }

      if (!mounted) return;
      setState(() {
        _isAssigning = false;
        _selectedGuoruIds.clear();
      });
      Navigator.of(context).pop(); // close the bottom sheet

      final parts = <String>[
        if (successCount > 0) '$successCount assigned',
        if (failedCount > 0) '$failedCount failed',
        ...errors,
      ];
      _showSnack(
        parts.isEmpty ? 'Assignment completed' : parts.join(' · '),
        success: failedCount == 0 && errors.isEmpty,
      );
      _loadOrders();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAssigning = false);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    }
  }

  // Bulk "Assign" flow — operates on whatever is currently multi-selected.
  Future<void> _submitAssignment({
    required bool isManual,
    String? manualClusterId,
  }) {
    final selected =
        _orders.where((o) => _selectedGuoruIds.contains(o.guoruId)).toList();
    return _submitAssignmentFor(
      selected,
      isManual: isManual,
      manualClusterId: manualClusterId,
    );
  }

  // ── Assign modal ───────────────────────────────────────────────────────
  void _openAssignModal() {
    if (_selectedGuoruIds.isEmpty) {
      _showSnack('Select at least one order to assign', success: false);
      return;
    }
    HapticFeedback.lightImpact();
    final selectedOrders =
        _orders.where((o) => _selectedGuoruIds.contains(o.guoruId)).toList();

    showDialog(
      context: context,
      barrierDismissible: true,
      builder:
          (ctx) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: _AssignSheet(
                selectedOrders: selectedOrders,
                fetchManualClusters: _fetchManualClusters,
                onSubmit: _submitAssignment,
              ),
            ),
          ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: get_projection_order (silent — fired once on page load; no
  // loading state, no error snackbar, failures are swallowed quietly)
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _fetchProjectionOrderSilently() async {
    try {
      final date = _selectedDate ?? DateTime.now();
      final noon = DateTime.now().hour < 12 ? 'AM' : 'PM';
      await _apiService.callApi(
        requestTag: 'get_projection_order',
        vcon: {'projection_date': _fmtApi(date), 'projection_noon': noon},
        requireAuth: true,
      );
      // Response intentionally unused for now — this call is silent/fire-and-forget.
    } catch (_) {
      // Silent by design: no _showSnack, no setState — page load must not
      // be affected by this call failing.
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: routine_eligible_orders
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _loadOrders() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final date = _selectedDate ?? DateTime.now();
      final vcon = <String, dynamic>{
        'date': _fmtApi(date),
        'page': _currentPage,
        'per_page': _perPage,
        if (_search.isNotEmpty) 'search': _search,
        if (_filterClusterId != null && _filterClusterId!.isNotEmpty)
          'cluster_id': _filterClusterId, // ← NEW: filter by cluster
      };

      final res = await _apiService.callApi(
        requestTag: 'routine_eligible_orders',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          _errorMessage =
              content['message']?.toString() ?? 'Failed to load orders';
          _isLoading = false;
          _orders = [];
        });
        return;
      }

      final rawOrders = content['orders_list'] as List? ?? [];
      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};

      final orders = <AssignmentOrder>[
        for (final item in rawOrders)
          if (item is Map)
            AssignmentOrder.fromJson(Map<String, dynamic>.from(item)),
      ];

      setState(() {
        _orders = orders;
        _currentPage =
            int.tryParse(pagination['current_page']?.toString() ?? '') ??
            _currentPage;
        _totalPages =
            int.tryParse(pagination['total_pages']?.toString() ?? '') ?? 1;
        _totalRecords =
            int.tryParse(pagination['total_records']?.toString() ?? '') ??
            orders.length;
        _isLoading = false;
      });

      // Notify parent of date change
      widget.onDateChanged?.call(_selectedDate!);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _orders = [];
      });
    }
  }

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage || _isLoading) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _currentPage = page;
      _selectedGuoruIds.clear();
    });
    _loadOrders();
  }

  void _changeDate(DateTime? d) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedDate = d;
      _currentPage = 1;
      _selectedGuoruIds.clear();
      _filterClusterId = null; // Clear cluster filter when date changes
    });
    _loadOrders();
  }

  void _onSearchChanged(String v) {
    _search = v;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() {
        _currentPage = 1;
        _selectedGuoruIds.clear();
      });
      _loadOrders();
    });
  }

  // ═══════════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildTabBar(),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildGroupingListTab(),
                  const StageOrdersTab(stageName: 'Delivery Grouping'),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton:
          _tabController.index == 0 && _selectedGuoruIds.isNotEmpty
              ? FloatingActionButton.extended(
                onPressed: _openAssignModal,
                backgroundColor: _accent,
                foregroundColor: _white,
                icon: const Icon(Icons.playlist_add_check_rounded, size: 20),
                label: Text(
                  'Assign (${_selectedGuoruIds.length})',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              )
              : null,
    );
  }

  // ── Tab 1: Grouping list (original filter bar + order cards) ──────────
  Widget _buildGroupingListTab() {
    return Column(
      children: [
        _buildFilterBar(),
        Expanded(
          child:
              _isLoading
                  ? _buildShimmer()
                  : _errorMessage.isNotEmpty
                  ? _buildError()
                  : _orders.isEmpty
                  ? _buildEmpty()
                  : _buildList(),
        ),
      ],
    );
  }

  // ── Tabs row: Grouping list | Grouped List ─────────────────────────────
  // Same TabBar styling as PreOrdersListScreen (white strip, accent label,
  // 2.5px indicator, 13px w700/w500 labels).
  Widget _buildTabBar() {
    return Container(
      color: _white,
      child: TabBar(
        controller: _tabController,
        labelColor: _accent,
        unselectedLabelColor: _inkLight,
        indicatorColor: _accent,
        indicatorWeight: 2.5,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        tabs: const [Tab(text: 'Grouping list'), Tab(text: 'Grouped List')],
      ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    // Nothing to show at all → collapse the bar entirely (e.g. embedded,
    // no active selection, and no pagination needed).
    if (!widget.showHeader && (_tabController.index != 0 || _totalPages <= 1)) {
      return const SizedBox.shrink();
    }

    // Layout mirrors PreOrdersListScreen's shared AppBar: back arrow →
    // gradient icon tile → title (→ pagination on the right).
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          // Only show back button if used standalone (no parent context)
          if (widget.showHeader &&
              widget.clusterName == null &&
              widget.clusterId == null) ...[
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
          ],
          if (widget.showHeader) ...[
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
              child: const Icon(
                Icons.local_shipping_rounded,
                color: _white,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
          ],
          if (widget.showHeader)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Delivery Grouping',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  if (_filterClusterId != null && _filterClusterId!.isNotEmpty)
                    Text(
                      'Filtered by: ${widget.clusterName ?? _filterClusterId}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: _inkLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            )
          else
            const Spacer(),
          if (_tabController.index == 0 && _totalPages > 1) ...[
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_left_rounded,
                size: 24,
                color: _currentPage > 1 ? _accent : _inkLighter,
              ),
              onPressed:
                  _currentPage > 1 && !_isLoading
                      ? () => _goToPage(_currentPage - 1)
                      : null,
            ),
            Text(
              '$_currentPage/$_totalPages',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_right_rounded,
                size: 24,
                color: _currentPage < _totalPages ? _accent : _inkLighter,
              ),
              onPressed:
                  _currentPage < _totalPages && !_isLoading
                      ? () => _goToPage(_currentPage + 1)
                      : null,
            ),
          ],
        ],
      ),
    );
  }

  // ── Filter bar: prev/today/next date + search ────────────────────────
  Widget _buildFilterBar() {
    final date = _selectedDate ?? DateTime.now();
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap:
                            () => _changeDate(
                              date.subtract(const Duration(days: 1)),
                            ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            Icons.chevron_left_rounded,
                            size: 18,
                            color: _accent,
                          ),
                        ),
                      ),
                      Container(width: 1, height: 20, color: _border),
                      Expanded(
                        child: GestureDetector(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: date,
                              firstDate: DateTime(2024),
                              lastDate: DateTime.now().add(
                                const Duration(days: 60),
                              ),
                              builder:
                                  (ctx, child) => Theme(
                                    data: Theme.of(ctx).copyWith(
                                      colorScheme: const ColorScheme.light(
                                        primary: _accent,
                                        onPrimary: _white,
                                        surface: _white,
                                        onSurface: _ink,
                                      ),
                                    ),
                                    child: child!,
                                  ),
                            );
                            if (picked != null) _changeDate(picked);
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 13,
                                color: _accent,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _fmtDisplay(_fmtApi(date)),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                              if (_isToday(date)) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _accentSoft,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'Today',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      color: _accent,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      Container(width: 1, height: 20, color: _border),
                      GestureDetector(
                        onTap:
                            () =>
                                _changeDate(date.add(const Duration(days: 1))),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: _accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _searchExpanded = !_searchExpanded);
                  if (_searchExpanded) {
                    Future.delayed(const Duration(milliseconds: 220), () {
                      if (mounted) _searchFocusNode.requestFocus();
                    });
                  } else if (_search.isNotEmpty) {
                    _searchController.clear();
                    setState(() => _search = '');
                    _loadOrders();
                  }
                },
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _searchExpanded ? _accentSoft : _surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _searchExpanded ? _accent : _border,
                    ),
                  ),
                  child: Icon(
                    _searchExpanded
                        ? Icons.close_rounded
                        : Icons.search_rounded,
                    size: 18,
                    color: _searchExpanded ? _accent : _inkLight,
                  ),
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child:
                _searchExpanded
                    ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextField(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        style: const TextStyle(fontSize: 14, color: _ink),
                        decoration: InputDecoration(
                          hintText: 'Search order id or customer…',
                          hintStyle: const TextStyle(
                            color: _inkLight,
                            fontSize: 13,
                          ),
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
                                      _searchController.clear();
                                      setState(() => _search = '');
                                      _loadOrders();
                                    },
                                  )
                                  : null,
                          filled: true,
                          fillColor: _surface,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                          ),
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
                            borderSide: const BorderSide(
                              color: _accent,
                              width: 1.5,
                            ),
                          ),
                        ),
                        onChanged: _onSearchChanged,
                      ),
                    )
                    : const SizedBox(width: double.infinity, height: 0),
          ),
          // ── Clear cluster filter button ──────────────────────────────────
          if (_filterClusterId != null && _filterClusterId!.isNotEmpty) ...[
            const SizedBox(height: 4),
            GestureDetector(
              onTap: () {
                setState(() {
                  _filterClusterId = null;
                  _currentPage = 1;
                  _selectedGuoruIds.clear();
                });
                _loadOrders();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.filter_alt_off_rounded,
                      size: 12,
                      color: _accent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Clear cluster filter',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _accent,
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

  // ── List ──────────────────────────────────────────────────────────────
  Widget _buildList() {
    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadOrders,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        itemCount: _orders.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _orderCard(_orders[i], i + 1),
      ),
    );
  }

  Widget _orderCard(AssignmentOrder order, int serialNo) {
    final selected = _selectedGuoruIds.contains(order.guoruId);
    final lockedFromSelection = order.effectiveIsClustered;
    // Tint the footer by assignment type — mirrors how the live-orders card
    // tints its footer with the order's current stage color.
    final typeColor = order.isManualOnly ? _warning : _success;
    final cardBorder = selected ? _success : _border;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        if (!lockedFromSelection) _toggleSelected(order);
      },
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cardBorder, width: selected ? 1.5 : 1),
          boxShadow: [
            BoxShadow(
              color: typeColor.withOpacity(0.07),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── TOP HALF: user details ───────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1: avatar/checkbox | user name | assignment type
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 150),
                          child:
                              lockedFromSelection
                                  ? Container(
                                    key: const ValueKey('locked'),
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: _inkLighter.withOpacity(0.25),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: const Icon(
                                      Icons.lock_rounded,
                                      size: 16,
                                      color: _inkLight,
                                    ),
                                  )
                                  : selected
                                  ? Container(
                                    key: const ValueKey('checked'),
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: _success,
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: const Icon(
                                      Icons.check_rounded,
                                      size: 18,
                                      color: _white,
                                    ),
                                  )
                                  : Container(
                                    key: const ValueKey('serial'),
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [_accent, _accentDeep],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Center(
                                      child: Text(
                                        '$serialNo',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: _white,
                                        ),
                                      ),
                                    ),
                                  ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            order.userName.isNotEmpty ? order.userName : '—',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _assignmentTypeTag(order),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Row 2: user id | placed date/time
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
                                  order.userId.isNotEmpty
                                      ? _displayUserId(order.userId)
                                      : '—',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _inkLight,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (order.displayPlacedOnRaw.isNotEmpty) ...[
                          Icon(
                            order.isReturn
                                ? Icons.event_outlined
                                : Icons.access_time_rounded,
                            size: 11,
                            color: _inkLight,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            // Live orders don't have a placed time for
                            // return-pickups — fall back to bill date.
                            order.isReturn
                                ? _fmtDisplay(order.displayPlacedOnRaw)
                                : _fmtTime(order.displayPlacedOnRaw),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Row 3: location | mobile (tap to call)
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          size: 13,
                          color: _inkLight,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            [
                              order.area,
                              order.city,
                            ].where((s) => s.isNotEmpty).join(', '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: _inkLight,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (order.mobileNumber.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () async {
                              final uri = Uri(
                                scheme: 'tel',
                                path: order.mobileNumber,
                              );
                              if (await canLaunchUrl(uri)) {
                                launchUrl(uri);
                              }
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
                      ],
                    ),
                  ],
                ),
              ),

              // divider spans the full card width
              Container(height: 1, color: _border),

              // ── BOTTOM HALF: order details — tinted with a mild
              // wash of the assignment type color ──────────────────
              Container(
                color: typeColor.withOpacity(0.06),
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1: guoru id | items count, total price
                    Row(
                      children: [
                        Icon(
                          Icons.receipt_long_rounded,
                          size: 13,
                          color: typeColor,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            order.guoruId.isNotEmpty ? order.guoruId : '—',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: typeColor,
                              letterSpacing: -0.1,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _showItemsPopup(order);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _accentSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.inventory_2_outlined,
                                  size: 13,
                                  color: _accent,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${order.displayItemsCount}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: _accent,
                                  ),
                                ),
                                const SizedBox(width: 3),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 14,
                                  color: _accent,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _currencyText(
                          _fmtCurrency(order.displayValue),
                          const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                    // Row 2: delivery date | delivery slot (noon) | payment badge
                    if (order.deliveryDate.isNotEmpty ||
                        order.deliverySlot.isNotEmpty ||
                        order.hasPaymentInfo) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (order.deliveryDate.isNotEmpty ||
                              order.deliverySlot.isNotEmpty)
                            Expanded(
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.local_shipping_outlined,
                                    size: 12,
                                    color: typeColor,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _fmtDisplay(order.deliveryDate),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: _inkLight,
                                    ),
                                  ),
                                  if (order.deliverySlot.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: typeColor.withOpacity(0.14),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          order.noon.isNotEmpty
                                              ? '${order.deliverySlot} (${order.noon})'
                                              : order.deliverySlot,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: typeColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            )
                          else
                            const Spacer(),
                          if (order.hasPaymentInfo) ...[
                            const SizedBox(width: 8),
                            _paymentBadge(order),
                          ],
                        ],
                      ),
                    ],
                    // Below that: edit option (only when the
                    // reassignment window is open), plus the cluster
                    // / rider info it edits.
                    if (order.effectiveIsClustered || order.canReassign) ...[
                      const SizedBox(height: 8),
                      _clusterInfoRow(order),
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

  // ── Payment badge: text is exactly `payment_status_label` from the API.
  // Tapping it opens the popup with order value / amount paid / balance.
  Widget _paymentBadge(AssignmentOrder order) {
    final label = order.paymentStatusLabel;
    if (label.isEmpty) return const SizedBox.shrink();
    final ps = order.paymentStatus.toLowerCase();
    final color =
        ps == 'paid'
            ? _accent
            : (ps == 'partially_paid' || order.isPartialPayment)
            ? _warning
            : _danger;
    final bg = ps == 'paid' ? _accentSoft : color.withOpacity(0.1);

    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () {
        HapticFeedback.selectionClick();
        _showPartialPaymentPopup(order);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(width: 3),
            Icon(Icons.info_outline_rounded, size: 12, color: color),
          ],
        ),
      ),
    );
  }

  // ── Partial payment popup: order value / amount paid / balance ─────────
  void _showPartialPaymentPopup(AssignmentOrder order) {
    Widget row(String label, double v, Color color) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: _inkLight,
              ),
            ),
          ),
          _currencyText(
            _formatIndianCurrency(v),
            TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );

    showDialog<void>(
      context: context,
      builder:
          (ctx) => Dialog(
            backgroundColor: _white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Payment Details',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.pop(ctx),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: _inkLight,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    row('Order value', order.displayValue, _ink),
                    row('Amount paid', order.amountPaid, _success),
                    const Divider(height: 14, color: _border),
                    row(
                      'Balance',
                      order.balanceAmount,
                      order.balanceAmount > 0 ? _danger : _success,
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  // ── Cluster name + assigned rider (edit enabled when reassignment
  // window is waived) ──────────────────────────────────────────────────
  Widget _clusterInfoRow(AssignmentOrder order) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.alt_route_rounded,
                      size: 13,
                      color: _inkLight,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        order.deliveryClusterName.isNotEmpty
                            ? order.deliveryClusterName
                            : (order.deliveryClusterId ?? '—'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(
                      order.hasAssignedEmployee
                          ? Icons.person_rounded
                          : Icons.person_off_rounded,
                      size: 12,
                      color: _inkLight,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        order.hasAssignedEmployee
                            ? order.assignedEmployeeName
                            : 'No rider assigned yet',
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (order.canReassign)
            GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                _editClusterAssignment(order);
              },
              child: Container(
                width: 28,
                height: 28,
                margin: const EdgeInsets.only(left: 8),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _border),
                ),
                child: const Icon(
                  Icons.edit_outlined,
                  size: 14,
                  color: _accent,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // Reopens rider/cluster assignment for an already-clustered order.
  // Only reachable when reassignment_window_waived is true. Reuses the same
  // _AssignSheet + assign_manual_cluster endpoint as the bulk assign flow,
  // pre-selected to the order's current assignment type so it can be
  // switched between Manual ⇄ Routine.
  void _editClusterAssignment(AssignmentOrder order) {
    HapticFeedback.lightImpact();
    showDialog(
      context: context,
      barrierDismissible: true,
      builder:
          (ctx) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: _AssignSheet(
                selectedOrders: [order],
                fetchManualClusters: _fetchManualClusters,
                onSubmit:
                    ({required isManual, manualClusterId}) =>
                        _submitAssignmentFor(
                          [order],
                          isManual: isManual,
                          manualClusterId: manualClusterId,
                        ),
                isEdit: true,
              ),
            ),
          ),
    );
  }

  // ── Items popup: shows product name / qty / price per line item,
  // plus the overall order value. Scrollable + height-capped so it stays
  // usable however many products the order has.
  void _showItemsPopup(AssignmentOrder order) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder:
          (ctx) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: _OrderItemsSheet(order: order, fmtCurrency: _fmtCurrency),
            ),
          ),
    );
  }

  // ── Compact top-right identification: "Routine Available" only ─────────
  // Manual-assignment orders show nothing here; routine-eligible orders
  // show a plain green "Routine Available" label (no icon/tick).
  Widget _assignmentTypeTag(AssignmentOrder order) {
    if (order.isManualOnly) return const SizedBox.shrink();
    return const Text(
      'Routine Available',
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        color: _success,
      ),
    );
  }

  // ── Empty / Error / Shimmer ─────────────────────────────────────────
  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: _accentSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.assignment_turned_in_outlined,
              size: 32,
              color: _accent,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'No orders eligible for assignment',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Try a different date or search term',
            style: TextStyle(fontSize: 12, color: _inkLight),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, size: 40, color: _danger),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _loadOrders,
            style: ElevatedButton.styleFrom(
              backgroundColor: _accent,
              foregroundColor: _white,
              elevation: 0,
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => const _ShimmerOrderCard(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ASSIGN SHEET — "Assign" bottom sheet
// ─────────────────────────────────────────────────────────────────────────────
class _AssignSheet extends StatefulWidget {
  final List<AssignmentOrder> selectedOrders;
  final Future<List<ManualClusterOption>> Function() fetchManualClusters;
  final Future<void> Function({required bool isManual, String? manualClusterId})
  onSubmit;
  // When true, this sheet is editing a single already-clustered order rather
  // than bulk-assigning a fresh selection. The current assignment type
  // (manual/routine) is pre-selected and can be switched either way.
  final bool isEdit;

  const _AssignSheet({
    required this.selectedOrders,
    required this.fetchManualClusters,
    required this.onSubmit,
    this.isEdit = false,
  });

  @override
  State<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends State<_AssignSheet> {
  late bool _isManual;
  bool _submitting = false;

  Future<List<ManualClusterOption>>? _manualClustersFuture;
  ManualClusterOption? _selectedCluster;

  // The single order being edited, when in edit mode.
  AssignmentOrder? get _editingOrder =>
      widget.isEdit && widget.selectedOrders.length == 1
          ? widget.selectedOrders.first
          : null;

  @override
  void initState() {
    super.initState();
    final editing = _editingOrder;
    // Pre-select whatever the order is currently assigned as; default to
    // Manual for the fresh bulk-assign flow.
    _isManual = editing != null ? editing.isManualOnly : true;
    _manualClustersFuture = widget.fetchManualClusters();
    if (editing != null &&
        editing.isManualOnly &&
        (editing.deliveryClusterId?.isNotEmpty ?? false)) {
      _manualClustersFuture!.then((clusters) {
        if (!mounted) return;
        for (final c in clusters) {
          if (c.manualClusterId == editing.deliveryClusterId) {
            setState(() => _selectedCluster = c);
            break;
          }
        }
      });
    }
  }

  Map<String, List<AssignmentOrder>> get _routineGroups {
    final map = <String, List<AssignmentOrder>>{};
    for (final o in widget.selectedOrders) {
      if (!o.routineClusterEligible || o.userClusterId.isEmpty) continue;
      map.putIfAbsent(o.userClusterId, () => []).add(o);
    }
    return map;
  }

  List<AssignmentOrder> get _routineIneligible =>
      widget.selectedOrders
          .where((o) => !o.routineClusterEligible || o.userClusterId.isEmpty)
          .toList();

  Future<void> _submit() async {
    if (_isManual && _selectedCluster == null) return;
    if (!_isManual && _routineGroups.isEmpty) return;
    setState(() => _submitting = true);
    await widget.onSubmit(
      isManual: _isManual,
      manualClusterId: _selectedCluster?.manualClusterId,
    );
    if (mounted) setState(() => _submitting = false);
  }

  @override
  Widget build(BuildContext context) {
    final editing = _editingOrder;
    final count = widget.selectedOrders.length;
    final canSubmit =
        !_submitting &&
        (_isManual ? _selectedCluster != null : _routineGroups.isNotEmpty);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.8,
      ),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    editing != null
                        ? 'Edit Assignment'
                        : 'Assign $count Order${count == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: const Icon(
                    Icons.close_rounded,
                    color: _inkLight,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              editing != null
                  ? 'Currently assigned via ${editing.isManualOnly ? 'Manual' : 'Routine'} Cluster${editing.deliveryClusterName.isNotEmpty ? ' (${editing.deliveryClusterName})' : ''}. Switch below to reassign.'
                  : 'Choose how these orders should be assigned to a cluster',
              style: const TextStyle(fontSize: 12, color: _inkLight),
            ),
            _buildPartialPaymentNotice(),
            const SizedBox(height: 16),
            // ── Type selector: Manual / Routine ─────────────────────────
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _typeChip(
                      label: 'Manual Cluster',
                      icon: Icons.pan_tool_alt_outlined,
                      selected: _isManual,
                      onTap:
                          _submitting
                              ? null
                              : () => setState(() => _isManual = true),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _typeChip(
                      label: 'Routine Cluster',
                      icon: Icons.alt_route_rounded,
                      selected: !_isManual,
                      onTap:
                          _submitting
                              ? null
                              : () => setState(() => _isManual = false),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_isManual) _buildManualSection() else _buildRoutineSection(),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: canSubmit ? _submit : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: _white,
                  disabledBackgroundColor: _inkLighter,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child:
                    _submitting
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: _white,
                          ),
                        )
                        : Text(
                          editing != null
                              ? 'Update Assignment'
                              : (_isManual
                                  ? 'Assign to Manual Cluster'
                                  : 'Assign to Routine Cluster${_routineGroups.length > 1 ? 's' : ''}'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Heads-up when the orders being grouped are partially paid, so the rider's
  // cluster knows there is a balance to collect on delivery.
  Widget _buildPartialPaymentNotice() {
    final partial =
        widget.selectedOrders.where((o) => o.showPartialInfo).toList();
    if (partial.isEmpty) return const SizedBox.shrink();
    final balance = partial.fold<double>(0, (sum, o) => sum + o.balanceAmount);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: _warning.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(Icons.payments_outlined, size: 15, color: _warning),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${partial.length} partially paid order${partial.length == 1 ? '' : 's'}'
                ' · balance to collect ${_formatIndianCurrency(balance)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: _warning,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _typeChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? _accent : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: selected ? _white : _inkLight),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? _white : _inkLight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Manual cluster dropdown ────────────────────────────────────────────
  Widget _buildManualSection() {
    return FutureBuilder<List<ManualClusterOption>>(
      future: _manualClustersFuture,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: _accent,
                ),
              ),
            ),
          );
        }
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 16,
                  color: _danger,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Failed to load manual clusters: ${snap.error}',
                    style: const TextStyle(fontSize: 12, color: _danger),
                  ),
                ),
              ],
            ),
          );
        }
        final clusters = snap.data ?? [];
        if (clusters.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No manual clusters found for this date. Create one from Manage Trip first.',
              style: TextStyle(fontSize: 12, color: _inkLight),
            ),
          );
        }
        return Container(
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<ManualClusterOption>(
              isExpanded: true,
              value: _selectedCluster,
              hint: const Text(
                'Select a manual cluster',
                style: TextStyle(fontSize: 13, color: _inkLight),
              ),
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: _inkLight,
              ),
              items: [
                for (final c in clusters)
                  DropdownMenuItem(
                    value: c,
                    child: Text(
                      c.employeeName.isNotEmpty
                          ? '${c.manualClusterName} · ${c.employeeName}'
                          : c.manualClusterName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
              ],
              onChanged:
                  _submitting
                      ? null
                      : (v) => setState(() => _selectedCluster = v),
            ),
          ),
        );
      },
    );
  }

  // ── Routine assignment summary ─────────────────────────────────────────
  Widget _buildRoutineSection() {
    final groups = _routineGroups;
    final ineligible = _routineIneligible;

    String _clusterLabelFor(List<AssignmentOrder> orders, String fallbackId) {
      for (final o in orders) {
        if (o.userClusterName.isNotEmpty) return o.userClusterName;
      }
      for (final o in orders) {
        if (o.deliveryClusterName.isNotEmpty) return o.deliveryClusterName;
      }
      return fallbackId;
    }

    if (groups.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 16, color: _danger),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'None of the selected orders are routine-eligible. Use Manual Cluster instead.',
                style: TextStyle(fontSize: 12, color: _danger),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Will be assigned to ${groups.length} existing cluster${groups.length == 1 ? '' : 's'}:',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _inkLight,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in groups.entries)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '${_clusterLabelFor(entry.value, entry.key)} · ${entry.value.length} order${entry.value.length == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: _accent,
                  ),
                ),
              ),
          ],
        ),
        if (ineligible.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 15,
                color: _warning,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${ineligible.length} selected order${ineligible.length == 1 ? '' : 's'} skipped (not routine-eligible) — assign ${ineligible.length == 1 ? 'it' : 'them'} manually instead.',
                  style: const TextStyle(fontSize: 11.5, color: _warning),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ORDER ITEMS SHEET — small popup listing product name / qty / price
// ─────────────────────────────────────────────────────────────────────────────
class _OrderItemsSheet extends StatelessWidget {
  final AssignmentOrder order;
  final String Function(double) fmtCurrency;

  const _OrderItemsSheet({required this.order, required this.fmtCurrency});

  String _fmtQty(double qty, String unit) {
    // Qty rule: unit "Count" -> whole number; any other unit -> 3 decimals.
    // No unit -> old behaviour (whole numbers without ".0", else as-is).
    final u = unit.trim();
    if (u.toLowerCase() == 'count') return qty.toStringAsFixed(0);
    if (u.isNotEmpty) return qty.toStringAsFixed(3);
    return qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();
  }

  @override
  Widget build(BuildContext context) {
    final items = order.items;
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.75),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ───────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Order Items',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        order.guoruId.isNotEmpty ? order.guoruId : '—',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _inkLight,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      color: _inkLight,
                      size: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: _border),
          // ── Product list — scrollable, so it handles any item count ──
          Flexible(
            child:
                items.isEmpty
                    ? const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 32,
                        horizontal: 20,
                      ),
                      child: Center(
                        child: Text(
                          'No product details available for this order.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.5, color: _inkLight),
                        ),
                      ),
                    )
                    : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      itemCount: items.length,
                      separatorBuilder:
                          (_, __) => Container(height: 1, color: _border),
                      itemBuilder: (_, i) => _itemRow(items[i]),
                    ),
          ),
          Container(height: 1, color: _border),
          if (order.showPartialInfo) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Column(
                children: [
                  _payRow('Amount paid', order.amountPaid, _success),
                  _payRow(
                    'Balance',
                    order.balanceAmount,
                    order.balanceAmount > 0 ? _danger : _success,
                  ),
                ],
              ),
            ),
          ],
          // ── Footer: item count + total order value ──────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${items.isNotEmpty ? items.length : order.displayItemsCount} product${(items.isNotEmpty ? items.length : order.displayItemsCount) == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _inkLight,
                    ),
                  ),
                ),
                Text(
                  order.isReturn ? 'Return Value  ' : 'Order Value  ',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _inkLight,
                  ),
                ),
                Text(
                  fmtCurrency(order.displayValue),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _payRow(String label, double v, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _inkLight,
            ),
          ),
        ),
        _currencyText(
          fmtCurrency(v),
          TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: color),
        ),
      ],
    ),
  );

  Widget _itemRow(OrderItem item) {
    final qty = item.qty > 0 ? item.qty : item.packedQty;
    final unitPrice = item.rate;
    // Return-pickup items carry their line total in `return_value` instead
    // of `price` — fall back through both so live and return items render
    // correctly from the same row widget.
    final lineTotal =
        item.returnValue > 0
            ? item.returnValue
            : (item.price > 0 ? item.price : (unitPrice * qty));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.productName.isNotEmpty ? item.productName : '—',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Qty: ${_fmtQty(qty, item.unitName)}${item.unitName.isNotEmpty ? ' ${item.unitName}' : ''}'
                  '${unitPrice > 0 ? '  ·  ${fmtCurrency(unitPrice)} each' : ''}',
                  style: const TextStyle(fontSize: 11, color: _inkLight),
                ),
                if (item.billId.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Bill: ${item.billId}',
                    style: const TextStyle(fontSize: 10, color: _inkLighter),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            fmtCurrency(lineTotal),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER
// ─────────────────────────────────────────────────────────────────────────────
class _ShimmerOrderCard extends StatefulWidget {
  const _ShimmerOrderCard();

  @override
  State<_ShimmerOrderCard> createState() => _ShimmerOrderCardState();
}

class _ShimmerOrderCardState extends State<_ShimmerOrderCard>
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
          height: 190,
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
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      height: 13,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Container(width: double.infinity, height: 1, color: c),
              const SizedBox(height: 10),
              Container(
                width: 200,
                height: 10,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 32,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 32,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(10),
                      ),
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
}
