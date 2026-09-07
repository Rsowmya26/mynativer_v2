// lib/screens/operations/live_order_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../LiveOrders/live_orders_list_screen.dart';
import 'live_orders_list_screen.dart' show LiveOrder;

// ─────────────────────────────────────────────────────────────────────────────
// MODE
// ─────────────────────────────────────────────────────────────────────────────

/// Controls how much of the approval workflow this screen exposes.
enum OrderDetailMode {
  /// Full approval workflow — Approve/Reject, bulk actions, item selection,
  /// Edit, Add Items, Assign Delivery. Used from Live Orders.
  full,

  /// View-only — order info, items, tracking, and contact actions
  /// (call/SMS/WhatsApp/maps) remain visible, but nothing that mutates the
  /// order is shown. Used when this screen is opened from any other screen.
  readOnly,
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class TrackingStep {
  final String stage;
  final bool completed;
  final String staffId;
  final String staffName;
  final String timestamp;
  final String paymentMode;
  final String orderPaymentMode;
  final String paymentReceivedById;
  final String paymentReceivedByName;
  final String paymentApprovedById;
  final String paymentApprovedByName;

  const TrackingStep({
    required this.stage,
    required this.completed,
    required this.staffId,
    required this.staffName,
    required this.timestamp,
    required this.paymentMode,
    this.orderPaymentMode = '',
    this.paymentReceivedById = '',
    this.paymentReceivedByName = '',
    this.paymentApprovedById = '',
    this.paymentApprovedByName = '',
  });

  factory TrackingStep.fromJson(Map<String, dynamic> j) {
    String s(String key) => j[key]?.toString() ?? '';
    return TrackingStep(
      stage: s('stage'),
      completed: j['completed'] == true,
      staffId: s('staff_id'),
      staffName: s('staff_name'),
      timestamp: s('timestamp'),
      paymentMode: s('payment_mode'),
      orderPaymentMode: s('order_payment_mode'),
      paymentReceivedById: s('payment_received_by_id'),
      paymentReceivedByName: s('payment_received_by_name'),
      paymentApprovedById: s('payment_approved_by_id'),
      paymentApprovedByName: s('payment_approved_by_name'),
    );
  }

  /// Who actually performed this step. "Payment Received" / "Payment
  /// Approved" now carry their own dedicated by_id/by_name pair from the
  /// API (distinct from the generic staff_id/staff_name, which may be
  /// blank or belong to a different actor for those two stages) — prefer
  /// those when present, and fall back to staff_id/staff_name for every
  /// other stage (or if the dedicated pair wasn't sent).
  String get actorId {
    if (stage == 'Payment Received' && paymentReceivedById.isNotEmpty)
      return paymentReceivedById;
    if (stage == 'Payment Approved' && paymentApprovedById.isNotEmpty)
      return paymentApprovedById;
    return staffId;
  }

  String get actorName {
    if (stage == 'Payment Received' && paymentReceivedByName.isNotEmpty)
      return paymentReceivedByName;
    if (stage == 'Payment Approved' && paymentApprovedByName.isNotEmpty)
      return paymentApprovedByName;
    return staffName;
  }
}

class OrderItem {
  final String changeLogId;
  final String productCategoryId;
  final String productCategoryName;
  final String productId;
  final String productName;
  final String unitName;
  final String qsProductId;
  final String qsProductName;
  final double requestedQty;
  final double packedQty;
  final double qty;
  final String slotId;
  final String status;
  final int isApproved; // 1 = approved/moved for delivery
  final int packed; // 9 = pending, 0 = moved for packing, 1 = packed
  final int canceled; // 1 = canceled
  final String canceledByName;
  final String cancelReason;
  final String canceledAt;
  final String type;
  final double price;
  final double itemTotal;
  final String packedImageName;
  final String packedAt;
  final String packedStaffName;
  final String approvedStaffName;
  final String addedStaffName;
  final String source;
  final String createdAt;
  final String updatedAt;
  final String itemType;
  // ── Delivery assignment (post-packing) ──
  final String assignedDeliveryPersonId;
  final String assignedDeliveryPersonName;
  final String assignedDeliveryPersonAt;
  final String deliveryClusterName;
  // ── Who approved this order item — distinct from approvedStaffName above,
  // this is the dedicated order_approved_by_id/name pair from the API.
  final String orderApprovedById;
  final String orderApprovedByName;
  final String orderApprovedAt;
  final List<TrackingStep> tracking;

  const OrderItem({
    required this.changeLogId,
    required this.productCategoryId,
    required this.productCategoryName,
    required this.productId,
    required this.productName,
    required this.unitName,
    required this.qsProductId,
    required this.qsProductName,
    required this.requestedQty,
    required this.packedQty,
    required this.qty,
    required this.slotId,
    required this.status,
    required this.isApproved,
    required this.packed,
    required this.canceled,
    required this.canceledByName,
    required this.cancelReason,
    required this.canceledAt,
    required this.type,
    required this.price,
    required this.itemTotal,
    required this.packedImageName,
    required this.packedAt,
    required this.packedStaffName,
    required this.approvedStaffName,
    required this.addedStaffName,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
    required this.itemType,
    this.assignedDeliveryPersonId = '',
    this.assignedDeliveryPersonName = '',
    this.assignedDeliveryPersonAt = '',
    this.deliveryClusterName = '',
    this.orderApprovedById = '',
    this.orderApprovedByName = '',
    this.orderApprovedAt = '',
    this.tracking = const [],
  });

  factory OrderItem.fromJson(Map<String, dynamic> j) {
    String s(String key) => j[key]?.toString() ?? '';
    return OrderItem(
      changeLogId: s('change_log_id'),
      productCategoryId: s('product_category_id'),
      productCategoryName: s('product_category_name'),
      productId: s('product_id'),
      productName: s('product_name'),
      unitName: j['unit_name']?.toString() ?? j['qs_unit']?.toString() ?? '',
      qsProductId: s('qs_product_id'),
      qsProductName: s('qs_product_name'),
      requestedQty: double.tryParse(j['requested_qty']?.toString() ?? '0') ?? 0,
      packedQty: double.tryParse(j['packed_qty']?.toString() ?? '0') ?? 0,
      qty: double.tryParse(j['qty']?.toString() ?? '0') ?? 0,
      slotId: s('slot_id'),
      status: s('status'),
      isApproved:
          j['is_approved'] is int
              ? j['is_approved']
              : int.tryParse(j['is_approved']?.toString() ?? '0') ?? 0,
      packed:
          j['packed'] is int
              ? j['packed']
              : int.tryParse(j['packed']?.toString() ?? '9') ?? 9,
      canceled:
          j['canceled'] is int
              ? j['canceled']
              : int.tryParse(j['canceled']?.toString() ?? '0') ?? 0,
      canceledByName: s('canceled_by_name'),
      cancelReason: s('cancel_reason'),
      canceledAt: s('canceled_at'),
      type: s('type'),
      price: double.tryParse(j['price']?.toString() ?? '0') ?? 0,
      itemTotal: double.tryParse(j['item_total']?.toString() ?? '0') ?? 0,
      packedImageName: s('packed_image_name'),
      packedAt: s('packed_at'),
      packedStaffName: s('packed_staff_name'),
      approvedStaffName: s('approved_staff_name'),
      addedStaffName: s('added_staff_name'),
      source: s('source'),
      createdAt: s('created_at'),
      updatedAt: s('updated_at'),
      itemType: s('item_type'),
      assignedDeliveryPersonId: s('assigned_delivery_person_id'),
      assignedDeliveryPersonName: s('assigned_delivery_person_name'),
      assignedDeliveryPersonAt: s('assigned_delivery_person_at'),
      deliveryClusterName: s('delivery_cluster_name'),
      orderApprovedById: s('order_approved_by_id'),
      orderApprovedByName: s('order_approved_by_name'),
      orderApprovedAt: s('order_approved_at'),
      tracking:
          (j['tracking'] as List? ?? [])
              .whereType<Map>()
              .map((e) => TrackingStep.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
    );
  }

  bool get isCanceled => canceled == 1;
  bool get isApprovedOk => isApproved == 1;
  bool get isPending => packed == 9 && canceled == 0 && isApproved == 0;

  /// True once this item has reached "Delivered" or "Billed" in its tracking
  /// (checked directly against tracking rather than the isApproved flag,
  /// since billing can complete even when change_log.is_approved wasn't
  /// updated in sync — this is the reliable "fully done" signal).
  bool get isFinalized => tracking.any(
    (s) => (s.stage == 'Delivered' || s.stage == 'Billed') && s.completed,
  );

  bool get canApprove =>
      !isCanceled && !isApprovedOk && !isFinalized && packed != 0;
  bool get canReject => !isCanceled && !isApprovedOk && !isFinalized;
  bool get canEdit => !isCanceled && !isApprovedOk && !isFinalized;
  bool get hasDeliveryPerson => assignedDeliveryPersonId.isNotEmpty;

  // True exactly when this item is sitting at the "Delivery Approval" tracking
  // step with completed:false — i.e. already packed, not yet approved for
  // delivery, and not canceled. Approving from here is what completes that step.
  bool get isAwaitingDeliveryApproval =>
      !isCanceled && !isApprovedOk && !isFinalized && packed == 1;

  // Delivery person can be assigned/reassigned any time the item isn't
  // canceled or already finalized (delivered/billed) — order_approval.php's
  // `edit` flag doesn't gate assigned_delivery_person_* on packed/approval
  // status, but once an item is delivered/billed there's nothing left to
  // reassign for.
  bool get canAssignDeliveryPerson => !isCanceled && !isFinalized;

  // First assignment is editable any time; after that, order_approval.php
  // only allows a change within 30 minutes of assigned_delivery_person_at.
  bool get deliveryPersonEditableNow {
    if (!hasDeliveryPerson) return true;
    final assignedAt = DateTime.tryParse(assignedDeliveryPersonAt);
    if (assignedAt == null) return true;
    return DateTime.now().difference(assignedAt).inMinutes <= 30;
  }

  /// Last tracking step with completed == true (tracking list is chronological).
  TrackingStep? get _lastCompletedStep {
    if (tracking.isEmpty) return null;
    for (var i = tracking.length - 1; i >= 0; i--) {
      if (tracking[i].completed) return tracking[i];
    }
    return null;
  }

  String get stageLabel {
    if (isCanceled) return 'Canceled';
    final step = _lastCompletedStep;
    if (step != null) return step.stage;
    if (isApprovedOk) return 'Moved for Delivery';
    if (packed == 1) return 'Packed';
    if (packed == 0) return 'Moved for Packing';
    return 'Pending Approval';
  }

  Color get stageColor {
    if (isCanceled) return const Color(0xFF6B7280);
    final step = _lastCompletedStep;
    if (step != null) {
      switch (step.stage) {
        case 'Order Placed':
          return const Color(0xFFEF4444);
        case 'Packing Approval':
          return const Color(0xFFF59E0B);
        case 'Packed':
          return const Color(0xFF3B6FFF);
        case 'Delivery Approval':
          return const Color(0xFFF59E0B);
        case 'Payment Received':
          return const Color(0xFF3B6FFF);
        case 'Delivered':
          return const Color(0xFF10B981);
        case 'Billed':
          return const Color(0xFF10B981);
        default:
          return const Color(0xFF3B6FFF);
      }
    }
    if (isApprovedOk) return const Color(0xFF10B981);
    if (packed == 1) return const Color(0xFF3B6FFF);
    if (packed == 0) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }
}

class OrderDetail {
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
  final String addressTwo;
  final String area;
  final String city;
  final String pincode;
  final String clusterName;
  final String latLong;
  final String teamId;
  final String teamName;
  final String orderSource;
  final String addedStaffId;
  final String addedStaffName;
  final int itemsCount;
  final double orderValue;
  final String orderType;
  final String paymentStatus;
  final String paymentMode;
  final String transactionId;
  final String tripName;
  final String deliveryClusterName;
  // ── Delivery assignment — ONE delivery person covers the whole order
  // (every item), not assigned per item. ──
  final String assignedDeliveryPersonId;
  final String assignedDeliveryPersonName;
  final String assignedDeliveryPersonAt;
  final List<OrderItem> items;

  const OrderDetail({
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
    required this.addressTwo,
    required this.area,
    required this.city,
    required this.pincode,
    required this.clusterName,
    required this.latLong,
    required this.teamId,
    required this.teamName,
    required this.orderSource,
    required this.addedStaffId,
    required this.addedStaffName,
    required this.itemsCount,
    required this.orderValue,
    required this.orderType,
    this.paymentStatus = 'unpaid',
    this.paymentMode = '',
    this.transactionId = '',
    this.tripName = '',
    this.deliveryClusterName = '',
    this.assignedDeliveryPersonId = '',
    this.assignedDeliveryPersonName = '',
    this.assignedDeliveryPersonAt = '',
    required this.items,
  });

  factory OrderDetail.fromJson(Map<String, dynamic> j) {
    final rawItems = j['items'] as List? ?? [];
    String s(String key) => j[key]?.toString() ?? '';
    return OrderDetail(
      guoruId: s('guoru_id'),
      userId: s('user_id'),
      userName: s('user_name'),
      deliveryDate: s('delivery_date'),
      deliverySlot: s('delivery_slot'),
      noon: s('noon'),
      orderPlacedOn: s('order_placed_on'),
      mobileNumber: s('mobile_number'),
      alterMobileNumber: s('alter_mobile_number'),
      address: s('address'),
      addressTwo: s('address_two'),
      area: s('area'),
      city: s('city'),
      pincode: s('pincode'),
      clusterName: s('cluster_name'),
      latLong: s('lat_long'),
      teamId: s('team_id'),
      teamName: s('team_name'),
      orderSource: s('order_source'),
      addedStaffId: s('added_staff_id'),
      addedStaffName: s('added_staff_name'),
      itemsCount: j['items_count'] ?? 0,
      orderValue: double.tryParse(j['order_value']?.toString() ?? '0') ?? 0,
      orderType: s('order_type'),
      paymentStatus:
          s('payment_status').isEmpty ? 'unpaid' : s('payment_status'),
      paymentMode: s('payment_mode'),
      transactionId: s('transaction_id'),
      tripName: s('trip_name'),
      deliveryClusterName: s('delivery_cluster_name'),
      assignedDeliveryPersonId: s('assigned_delivery_person_id'),
      assignedDeliveryPersonName: s('assigned_delivery_person_name'),
      assignedDeliveryPersonAt: s('assigned_delivery_person_at'),
      items:
          rawItems
              .whereType<Map>()
              .map((e) => OrderItem.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
    );
  }

  bool get isCanceled => orderType.toLowerCase() == 'canceled';
  bool get allItemsCanceled =>
      items.isNotEmpty && items.every((i) => i.isCanceled);
  bool get canBulkAction => !isCanceled && !allItemsCanceled;

  bool get hasDeliveryPerson => assignedDeliveryPersonId.isNotEmpty;

  // One delivery person is assigned for the whole order — available while at
  // least one non-canceled item is still short of Delivered/Billed (mirrors
  // OrderItem.canAssignDeliveryPerson). Once every item is finalized there's
  // nothing left to assign a delivery person for.
  bool get canAssignDeliveryPerson =>
      items.any((i) => !i.isCanceled && !i.isFinalized);

  // True when at least one item is waiting on the "Delivery Approval" step
  // (completed:false) and no delivery person is assigned yet. While true,
  // item Approve/Reject/Edit actions are blurred — only Assign/Change
  // Delivery Person stays enabled, since it's the prerequisite next step.
  bool get blockActionsForDeliveryPerson =>
      canAssignDeliveryPerson &&
      !hasDeliveryPerson &&
      items.any((i) => i.isAwaitingDeliveryApproval);

  // First assignment is editable any time; after that, order_approval.php only
  // allows a change within 30 minutes of assigned_delivery_person_at.
  bool get deliveryPersonEditableNow {
    if (!hasDeliveryPerson) return true;
    final assignedAt = DateTime.tryParse(assignedDeliveryPersonAt);
    if (assignedAt == null) return true;
    return DateTime.now().difference(assignedAt).inMinutes <= 30;
  }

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

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class LiveOrderDetailScreen extends StatefulWidget {
  final String guoruId;
  // Unused by this screen (all data is fetched fresh via guoruId) — kept
  // optional so Live Orders can keep passing it without a cast, while other
  // screens that don't have a LiveOrder handy can simply omit it.
  final LiveOrder? orderSummary;
  final OrderDetailMode mode;

  const LiveOrderDetailScreen({
    super.key,
    required this.guoruId,
    this.orderSummary,
    this.mode = OrderDetailMode.full,
  });

  @override
  State<LiveOrderDetailScreen> createState() => _LiveOrderDetailScreenState();
}

class _LiveOrderDetailScreenState extends State<LiveOrderDetailScreen> {
  final ApiService _apiService = ApiService();

  // ── Design tokens ──────────────────────────────────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _primary = Color(0xFF3B6FFF);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _disabledGrey = Color(0xFF9CA3AF);

  // ── State ─────────────────────────────────────────────────────────────────
  OrderDetail? _detail;
  bool _isLoading = true;
  bool _isActing = false;
  String _errorMessage = '';

  // For select-all / bulk actions
  Set<String> _selectedIds = {};

  // Add Items state
  final TextEditingController _addItemSearchCtrl = TextEditingController();

  // ── Mode ──────────────────────────────────────────────────────────────────
  // True for the full approval workflow (Live Orders). False everywhere else
  // — hides Approve/Reject, bulk actions, item selection, Edit, Add Items,
  // and Assign Delivery, while info/tracking/contact actions stay visible.
  bool get _showActions => widget.mode == OrderDetailMode.full;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  @override
  void dispose() {
    _addItemSearchCtrl.dispose();
    super.dispose();
  }

  // ── API: load detail ───────────────────────────────────────────────────────
  Future<void> _loadDetail() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _selectedIds = {};
    });
    try {
      final res = await _apiService.callApi(
        requestTag: 'get_live_order_detail',
        vcon: {'guoru_id': widget.guoruId},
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
      final rawOrder = content['order'] as Map<String, dynamic>? ?? {};
      setState(() {
        _detail = OrderDetail.fromJson(rawOrder);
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

  // ── API: approve / reject ──────────────────────────────────────────────────
  Future<void> _approveReject(
    List<String> changeLogIds,
    String flag, {
    String cancelReason = '',
  }) async {
    if (!mounted) return;
    setState(() => _isActing = true);
    try {
      final vcon = <String, dynamic>{
        'flag': flag,
        'updates': changeLogIds.map((id) => {'change_log_id': id}).toList(),
      };
      if (flag == 'cancel' && cancelReason.trim().isNotEmpty) {
        vcon['cancel_reason'] = cancelReason;
      }
      final res = await _apiService.callApi(
        requestTag: 'order_approval',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == false) {
        _showSnack(content['message'] ?? 'Done', isError: false);
        await _loadDetail();
      } else {
        _showSnack(content['message'] ?? 'Action failed', isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  // ── API: edit item qty / slot ──────────────────────────────────────────────
  Future<void> _editItem(
    String changeLogId,
    double qty,
    String slotId,
    String slotName,
  ) async {
    if (!mounted) return;
    setState(() => _isActing = true);
    try {
      final res = await _apiService.callApi(
        requestTag: 'order_approval',
        vcon: {
          'flag': 'edit',
          'updates': [
            {
              'change_log_id': changeLogId,
              'qty': qty,
              'slot_id': slotId,
              'slot_name': slotName,
            },
          ],
        },
        requireAuth: true,
      );
      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == false) {
        _showSnack('Item updated', isError: false);
        await _loadDetail();
      } else {
        _showSnack(content['message'] ?? 'Update failed', isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  // ── API: assign / reassign delivery person via order_approval flag=edit ────
  // One delivery person covers the WHOLE order — every non-canceled item gets
  // the same assigned_delivery_person_id/name in a single call (change_log_id
  // sent as an array, per order_approval.php's bulk-update-within-one-entry
  // support), rather than assigning per item.
  // Also sends order_approved_by_id/name — the currently logged-in employee
  // from the session (acon), not the delivery person — so the record shows
  // who actioned the assignment. order_approval.php requires both fields of
  // each pair together and enforces its own 30-minute re-edit window.
  Future<void> _assignDeliveryPerson(
    List<String> changeLogIds,
    String staffId,
    String staffName,
  ) async {
    if (!mounted || changeLogIds.isEmpty) return;
    setState(() => _isActing = true);
    try {
      final authContext = await _apiService.getAuthContext();
      final sessionEmployeeId = authContext['employee_id'] ?? '';
      final sessionEmployeeName = authContext['employee_name'] ?? '';

      final res = await _apiService.callApi(
        requestTag: 'order_approval',
        vcon: {
          'flag': 'edit',
          'updates': [
            {
              'change_log_id': changeLogIds,
              'assigned_delivery_person_id': staffId,
              'assigned_delivery_person_name': staffName,
              'order_approved_by_id': sessionEmployeeId,
              'order_approved_by_name': sessionEmployeeName,
            },
          ],
        },
        requireAuth: true,
      );
      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == false) {
        _showSnack('Delivery person assigned', isError: false);
        await _loadDetail();
      } else {
        _showSnack(
          content['message'] ?? 'Failed to assign delivery person',
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  // ── Assign Delivery Person sheet — searchable autocomplete over the
  // delivery-eligible employee list (Delivery Executive / Delivery and
  // Operation), fetched fresh each time the sheet opens. Applies to every
  // non-canceled item on the order at once — one delivery person per order. ──
  void _showAssignDeliverySheet(OrderDetail d) {
    final targetChangeLogIds =
        d.items.where((i) => !i.isCanceled).map((i) => i.changeLogId).toList();
    if (targetChangeLogIds.isEmpty) return;
    List<Map<String, dynamic>> allEmployees = [];
    List<Map<String, dynamic>> filtered = [];
    bool isLoading = true;
    String error = '';
    String query = '';
    final searchCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setS) {
            Future<void> load() async {
              setS(() {
                isLoading = true;
                error = '';
              });
              try {
                final list = await _apiService.getDeliveryEmployeeList();
                // Only staff with the "Delivery Executive" designation are
                // eligible to be assigned as the order's delivery person.
                final eligible =
                    list
                        .where(
                          (e) =>
                              (e['designation_name'] ?? '').toString() ==
                              'Delivery Executive',
                        )
                        .toList();
                setS(() {
                  allEmployees = eligible;
                  filtered = eligible;
                  isLoading = false;
                });
              } catch (e) {
                setS(() {
                  error = e.toString().replaceFirst('Exception: ', '');
                  isLoading = false;
                });
              }
            }

            void applyFilter(String q) {
              query = q;
              final term = q.trim().toLowerCase();
              setS(() {
                filtered =
                    term.isEmpty
                        ? allEmployees
                        : allEmployees.where((e) {
                          final name =
                              (e['employee_name'] ?? '')
                                  .toString()
                                  .toLowerCase();
                          final mobile =
                              (e['employee_mobile_number'] ?? '').toString();
                          return name.contains(term) || mobile.contains(term);
                        }).toList();
              });
            }

            if (isLoading && allEmployees.isEmpty && error.isEmpty) {
              load();
            }

            return DraggableScrollableSheet(
              initialChildSize: 0.75,
              minChildSize: 0.5,
              maxChildSize: 0.92,
              expand: false,
              builder:
                  (context, scrollController) => Container(
                    decoration: const BoxDecoration(
                      color: _white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // ── Header ──
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                          decoration: const BoxDecoration(
                            border: Border(bottom: BorderSide(color: _border)),
                          ),
                          child: Column(
                            children: [
                              Center(
                                child: Container(
                                  width: 40,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: _border,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.local_shipping_rounded,
                                    color: _accent,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Assign Delivery Person',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: _ink,
                                          ),
                                        ),
                                        Text(
                                          '${targetChangeLogIds.length} item${targetChangeLogIds.length == 1 ? '' : 's'} in this order',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: _inkLight,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => Navigator.pop(ctx),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      color: _inkLight,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              // Autocomplete search field
                              TextField(
                                controller: searchCtrl,
                                autofocus: false,
                                onChanged: applyFilter,
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText:
                                      'Search delivery staff by name or mobile',
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    size: 20,
                                    color: _inkLight,
                                  ),
                                  suffixIcon:
                                      query.isNotEmpty
                                          ? GestureDetector(
                                            onTap: () {
                                              searchCtrl.clear();
                                              applyFilter('');
                                            },
                                            child: const Icon(
                                              Icons.close_rounded,
                                              size: 18,
                                              color: _inkLight,
                                            ),
                                          )
                                          : null,
                                  filled: true,
                                  fillColor: _surface,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                    horizontal: 12,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // ── List ──
                        Expanded(
                          child:
                              isLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                  : error.isNotEmpty
                                  ? Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.error_outline_rounded,
                                            size: 28,
                                            color: _danger,
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            error,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: _inkLight,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                          const SizedBox(height: 10),
                                          TextButton(
                                            onPressed: load,
                                            child: const Text('Retry'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                  : filtered.isEmpty
                                  ? const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Text(
                                        'No delivery staff found',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: _inkLight,
                                        ),
                                      ),
                                    ),
                                  )
                                  : ListView.builder(
                                    controller: scrollController,
                                    padding: const EdgeInsets.all(16),
                                    itemCount: filtered.length,
                                    itemBuilder: (ctx2, i) {
                                      final emp = filtered[i];
                                      final empId =
                                          (emp['employee_id'] ?? '').toString();
                                      final empName =
                                          (emp['employee_name'] ?? '')
                                              .toString();
                                      final mobile =
                                          (emp['employee_mobile_number'] ?? '')
                                              .toString();
                                      final designation =
                                          (emp['designation_name'] ?? '')
                                              .toString();
                                      final isCurrent =
                                          d.assignedDeliveryPersonId == empId;

                                      return GestureDetector(
                                        onTap: () async {
                                          Navigator.pop(ctx);
                                          await _assignDeliveryPerson(
                                            targetChangeLogIds,
                                            empId,
                                            empName,
                                          );
                                        },
                                        child: Container(
                                          margin: const EdgeInsets.only(
                                            bottom: 8,
                                          ),
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color:
                                                isCurrent
                                                    ? _accent.withOpacity(0.06)
                                                    : _white,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color:
                                                  isCurrent ? _accent : _border,
                                              width: isCurrent ? 2 : 1,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      empName,
                                                      style: const TextStyle(
                                                        fontSize: 13.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: _ink,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      [mobile, designation]
                                                          .where(
                                                            (s) => s.isNotEmpty,
                                                          )
                                                          .join(' • '),
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        color: _inkLight,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (isCurrent)
                                                const Icon(
                                                  Icons.check_circle_rounded,
                                                  size: 18,
                                                  color: _accent,
                                                ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                        ),
                      ],
                    ),
                  ),
            );
          },
        );
      },
    );
  }

  // ── API: add items via order_approval flag=add_items ──────────────────────
  Future<void> _submitAddItems(List<Map<String, dynamic>> selectedItems) async {
    if (!mounted) return;
    final d = _detail;
    if (d == null) return;
    setState(() => _isActing = true);
    try {
      final orderItems =
          selectedItems
              .map(
                (p) => {
                  'spu_id': p['spu_id'] ?? '',
                  'offer_id': p['offer_id'] ?? '',
                  'product_id': p['product_id'] ?? '',
                  'product_name': p['product_name'] ?? '',
                  'display_name': p['display_name'] ?? p['product_name'] ?? '',
                  'category_id': p['category_id'] ?? '',
                  'category_name': p['category_name'] ?? '',
                  'unit_id': p['unit_id'] ?? '',
                  'unit': p['unit'] ?? '',
                  'qs_product_id': p['qs_product_id'] ?? '',
                  'qs_product_name': p['qs_product_name'] ?? '',
                  'qs_qty': p['qs_qty'] ?? 1,
                  'qs_unit': p['qs_unit'] ?? '',
                  'type': p['type'] ?? 'Regular',
                  'type_id': p['type_id'],
                  'order_qty': p['order_qty'] ?? 1,
                  'slot_id': p['slot_id'] ?? '',
                  'slot_name': p['slot_name'] ?? '',
                },
              )
              .toList();

      final authCtx = await _apiService.getAuthContext();
      final profile = await _apiService.getEmployeeProfile();
      final staffId = authCtx['employee_id'] ?? '';
      final staffName = profile['name'] ?? '';

      final res = await _apiService.callApi(
        requestTag: 'order_approval',
        vcon: {
          'flag': 'add_items',
          'guoru_id': d.guoruId,
          'user_id': d.userId,
          'user_name': d.userName,
          'modify_date': d.deliveryDate,
          'modify_noon': 'AM',
          'is_approved': 0,
          'order_type': 'spu',
          'added_staff_id': staffId,
          'added_staff_name': staffName,
          'order': orderItems,
        },
        requireAuth: true,
      );
      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == false) {
        final added =
            content['add_items_summary']?['items_added'] ??
            selectedItems.length;
        _showSnack(
          '$added item${added == 1 ? '' : 's'} added to order',
          isError: false,
        );
        await _loadDetail();
      } else {
        _showSnack(content['message'] ?? 'Failed to add items', isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  // ── Add Items bottom sheet ─────────────────────────────────────────────────
  void _showAddItemsSheet() {
    String searchTerm = '';
    String source = 'spu';
    List<Map<String, dynamic>> searchResults = [];
    bool isSearching = false;
    final Map<String, Map<String, dynamic>> selected = {};

    // Pagination state (mirrors PlaceOrderScreen's _page / _perPage / _totalPages pattern)
    int page = 1;
    int perPage = 25;
    int totalPages = 1;
    int totalRecords = 0;

    _addItemSearchCtrl.clear();
    bool hasSearchedOnce = false;

    Color _stockBg(String s) {
      switch (s) {
        case 'Good Stock':
          return const Color(0xFFD1FAE5);
        case 'Moving Fast':
          return const Color(0xFFFEF3C7);
        case 'Hurry Up':
          return const Color(0xFFFFEDD5);
        case 'Out of Stock':
          return const Color(0xFFFEE2E2);
        default:
          return const Color(0xFFF3F4F6);
      }
    }

    Color _stockFg(String s) {
      switch (s) {
        case 'Good Stock':
          return const Color(0xFF065F46);
        case 'Moving Fast':
          return const Color(0xFF92400E);
        case 'Hurry Up':
          return const Color(0xFF9A3412);
        case 'Out of Stock':
          return const Color(0xFF991B1B);
        default:
          return const Color(0xFF374151);
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setS) {
            Future<void> doSearch({bool resetPage = true}) async {
              if (resetPage) page = 1;
              setS(() {
                isSearching = true;
              });
              try {
                final res = await _apiService.callApi(
                  requestTag: 'get_spu_offer_product_list',
                  vcon: {
                    'current_date':
                        DateTime.now().toIso8601String().split('T')[0],
                    'search_term': searchTerm.trim(),
                    'source': source,
                    'order_type': 'Regular Order',
                    'page': page,
                    'per_page': perPage,
                  },
                  requireAuth: true,
                );
                final content = res['content'] as Map<String, dynamic>? ?? {};
                final raw = content['list'] as List? ?? [];
                final pagination =
                    content['pagination'] as Map<String, dynamic>? ?? {};
                setS(() {
                  searchResults =
                      raw
                          .whereType<Map>()
                          .map((e) => Map<String, dynamic>.from(e))
                          .toList();
                  totalPages =
                      (pagination['total_pages'] as num?)?.toInt() ?? 1;
                  totalRecords =
                      (pagination['total_records'] as num?)?.toInt() ??
                      searchResults.length;
                  isSearching = false;
                  hasSearchedOnce = true;
                });
              } catch (_) {
                setS(() {
                  isSearching = false;
                  hasSearchedOnce = true;
                });
              }
            }

            Future<void> doSubmit() async {
              if (selected.isEmpty) return;
              Navigator.pop(ctx);
              await _submitAddItems(selected.values.toList());
            }

            Widget _qtyRow(String pid) {
              final p = selected[pid]!;
              final oqty = (p['order_qty'] as num?)?.toDouble() ?? 1.0;
              final ctrl = TextEditingController(text: oqty.toStringAsFixed(0));
              ctrl.selection = TextSelection.collapsed(
                offset: ctrl.text.length,
              );

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () {
                      if (oqty > 1)
                        setS(() => selected[pid]!['order_qty'] = oqty - 1);
                    },
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: _danger.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _danger.withOpacity(0.25)),
                      ),
                      child: const Icon(
                        Icons.remove_rounded,
                        size: 15,
                        color: _danger,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: TextField(
                      controller: ctrl,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: _border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: _border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: _accent),
                        ),
                      ),
                      onChanged: (v) {
                        final parsed = double.tryParse(v);
                        if (parsed != null && parsed > 0) {
                          selected[pid]!['order_qty'] = parsed;
                        }
                      },
                    ),
                  ),
                  GestureDetector(
                    onTap:
                        () =>
                            setS(() => selected[pid]!['order_qty'] = oqty + 1),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: _success.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _success.withOpacity(0.25)),
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        size: 15,
                        color: _success,
                      ),
                    ),
                  ),
                ],
              );
            }

            Widget _productCard(Map<String, dynamic> p) {
              final pid = p['product_id'] as String? ?? '';
              final isSelected = selected.containsKey(pid);
              final price = p['offer_price'] ?? p['nativer_price'];
              final isOffer = (p['source'] as String? ?? '') == 'offers';

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected ? _primary : _border,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color:
                                  isOffer
                                      ? const Color(0xFFFCE7F3)
                                      : const Color(0xFFEDE9FE),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              isOffer
                                  ? Icons.local_offer_rounded
                                  : Icons.storefront_rounded,
                              size: 20,
                              color:
                                  isOffer
                                      ? const Color(0xFF9D174D)
                                      : const Color(0xFF6D28D9),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              p['display_name'] as String? ??
                                  p['product_name'] as String? ??
                                  '',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                              // No maxLines/ellipsis — show the full product name.
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (price != null)
                            Text(
                              '₹$price',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: _accent,
                              ),
                            ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () {
                              setS(() {
                                if (isSelected) {
                                  selected.remove(pid);
                                } else {
                                  final slots = _slotsFromProduct(p);
                                  final def =
                                      slots.isNotEmpty
                                          ? slots.first
                                          : <String, String>{};
                                  selected[pid] = {
                                    ...p,
                                    'order_qty': 1.0,
                                    'slot_id': def['slot_id'] ?? '',
                                    'slot_name': def['slot_name'] ?? '',
                                  };
                                }
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color:
                                    isSelected
                                        ? const Color(0xFFEF4444)
                                        : _primary,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Icon(
                                isSelected
                                    ? Icons.remove_rounded
                                    : Icons.add_rounded,
                                size: 17,
                                color: _white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isSelected) ...[
                      Container(height: 1, color: _primary.withOpacity(0.1)),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Qty',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: _inkLight,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _qtyRow(pid),
                              ],
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Delivery Slot',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: _inkLight,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Builder(
                                    builder: (_) {
                                      final slots = _slotsFromProduct(p);
                                      if (slots.isEmpty) {
                                        return Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _surface,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(color: _border),
                                          ),
                                          child: const Text(
                                            'No slots available',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: _inkLight,
                                            ),
                                          ),
                                        );
                                      }

                                      return Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children:
                                            slots.map((slot) {
                                              final isSelectedSlot =
                                                  selected[pid]!['slot_id'] ==
                                                  slot['slot_id'];
                                              return GestureDetector(
                                                onTap: () {
                                                  setS(() {
                                                    selected[pid]!['slot_id'] =
                                                        slot['slot_id']!;
                                                    selected[pid]!['slot_name'] =
                                                        slot['slot_name']!;
                                                  });
                                                },
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 6,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        isSelectedSlot
                                                            ? _primary
                                                            : _surface,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                    border: Border.all(
                                                      color:
                                                          isSelectedSlot
                                                              ? _primary
                                                              : _border,
                                                      width:
                                                          isSelectedSlot
                                                              ? 1.5
                                                              : 1,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    slot['slot_name'] ?? '',
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color:
                                                          isSelectedSlot
                                                              ? _white
                                                              : _inkLight,
                                                    ),
                                                  ),
                                                ),
                                              );
                                            }).toList(),
                                      );
                                    },
                                  ),
                                ],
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

            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!hasSearchedOnce && !isSearching) doSearch();
            });

            return DraggableScrollableSheet(
              initialChildSize: 0.92,
              minChildSize: 0.55,
              maxChildSize: 0.97,
              builder:
                  (_, scrollCtrl) => Container(
                    decoration: const BoxDecoration(
                      color: Color(0xFFF2F4FA),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          decoration: const BoxDecoration(
                            color: _white,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(24),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 10),
                              Container(
                                width: 40,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: _border,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  10,
                                  8,
                                  8,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [
                                            Color(0xFF3B6FFF),
                                            Color(0xFF6C4EFF),
                                          ],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        borderRadius: BorderRadius.circular(11),
                                      ),
                                      child: const Icon(
                                        Icons.add_shopping_cart_rounded,
                                        size: 17,
                                        color: _white,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Add Items',
                                            style: TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.w800,
                                              color: _ink,
                                            ),
                                          ),
                                          Text(
                                            widget.guoruId,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              color: _inkLight,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (selected.isNotEmpty)
                                      Container(
                                        margin: const EdgeInsets.only(right: 6),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _accent.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          border: Border.all(
                                            color: _accent.withOpacity(0.3),
                                          ),
                                        ),
                                        child: Text(
                                          '${selected.length} selected',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: _accent,
                                          ),
                                        ),
                                      ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        color: _inkLight,
                                      ),
                                      onPressed: () => Navigator.pop(ctx),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  4,
                                ),
                                child: Row(
                                  children: [
                                    _sourceChip('Regular', 'spu', source, (v) {
                                      setS(() => source = v);
                                      doSearch();
                                    }),
                                    const SizedBox(width: 6),
                                    _sourceChip('Deals', 'offers', source, (v) {
                                      setS(() => source = v);
                                      doSearch();
                                    }),
                                    const SizedBox(width: 6),
                                    _sourceChip('All', '', source, (v) {
                                      setS(() => source = v);
                                      doSearch();
                                    }),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  6,
                                  16,
                                  12,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: SizedBox(
                                        height: 40,
                                        child: TextField(
                                          controller: _addItemSearchCtrl,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            color: _ink,
                                          ),
                                          textInputAction:
                                              TextInputAction.search,
                                          onChanged: (v) => searchTerm = v,
                                          onSubmitted: (_) => doSearch(),
                                          decoration: InputDecoration(
                                            hintText: 'Search product name…',
                                            hintStyle: const TextStyle(
                                              color: _inkLight,
                                              fontSize: 15,
                                            ),
                                            prefixIcon: const Icon(
                                              Icons.search_rounded,
                                              size: 18,
                                              color: _inkLight,
                                            ),
                                            suffixIcon:
                                                searchTerm.isNotEmpty
                                                    ? IconButton(
                                                      padding: EdgeInsets.zero,
                                                      icon: const Icon(
                                                        Icons.close_rounded,
                                                        size: 16,
                                                        color: _inkLight,
                                                      ),
                                                      onPressed: () {
                                                        _addItemSearchCtrl
                                                            .clear();
                                                        setS(
                                                          () => searchTerm = '',
                                                        );
                                                        doSearch();
                                                      },
                                                    )
                                                    : null,
                                            filled: true,
                                            fillColor: _surface,
                                            isDense: true,
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                  vertical: 0,
                                                ),
                                            border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              borderSide: const BorderSide(
                                                color: _border,
                                              ),
                                            ),
                                            enabledBorder: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              borderSide: const BorderSide(
                                                color: _border,
                                              ),
                                            ),
                                            focusedBorder: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              borderSide: BorderSide(
                                                color: _accent,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      height: 40,
                                      child: ElevatedButton(
                                        onPressed:
                                            isSearching ? null : doSearch,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: _accent,
                                          foregroundColor: _white,
                                          disabledBackgroundColor: _border,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          elevation: 0,
                                        ),
                                        child:
                                            isSearching
                                                ? const SizedBox(
                                                  width: 14,
                                                  height: 14,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: _white,
                                                      ),
                                                )
                                                : const Text(
                                                  'Search',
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
                              Container(
                                color: _surface,
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  7,
                                  16,
                                  7,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.inventory_2_rounded,
                                      size: 13,
                                      color: _inkLight,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      isSearching
                                          ? 'SEARCHING…'
                                          : searchResults.isEmpty
                                          ? 'NO PRODUCTS FOUND'
                                          : 'PRODUCTS  (${totalRecords > 0 ? totalRecords : searchResults.length})',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const Spacer(),
                                    // Inline pagination: < page/total >  (mirrors PlaceOrderScreen)
                                    if (!isSearching &&
                                        searchResults.isNotEmpty &&
                                        totalPages > 1)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          GestureDetector(
                                            onTap:
                                                page <= 1
                                                    ? null
                                                    : () {
                                                      page--;
                                                      doSearch(
                                                        resetPage: false,
                                                      );
                                                    },
                                            child: Container(
                                              width: 26,
                                              height: 26,
                                              decoration: BoxDecoration(
                                                color:
                                                    page <= 1
                                                        ? _white
                                                        : _accent,
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                                border: Border.all(
                                                  color: _border,
                                                ),
                                              ),
                                              child: Icon(
                                                Icons.chevron_left_rounded,
                                                size: 17,
                                                color:
                                                    page <= 1
                                                        ? _inkLight
                                                        : _white,
                                              ),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            child: Text(
                                              '$page / $totalPages',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: _ink,
                                              ),
                                            ),
                                          ),
                                          GestureDetector(
                                            onTap:
                                                page >= totalPages
                                                    ? null
                                                    : () {
                                                      page++;
                                                      doSearch(
                                                        resetPage: false,
                                                      );
                                                    },
                                            child: Container(
                                              width: 26,
                                              height: 26,
                                              decoration: BoxDecoration(
                                                color:
                                                    page >= totalPages
                                                        ? _white
                                                        : _accent,
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                                border: Border.all(
                                                  color: _border,
                                                ),
                                              ),
                                              child: Icon(
                                                Icons.chevron_right_rounded,
                                                size: 17,
                                                color:
                                                    page >= totalPages
                                                        ? _inkLight
                                                        : _white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                              Container(height: 1, color: _border),
                            ],
                          ),
                        ),
                        Expanded(
                          child:
                              isSearching
                                  ? const Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        CircularProgressIndicator(
                                          color: _accent,
                                        ),
                                        SizedBox(height: 12),
                                        Text(
                                          'Loading products…',
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: _inkLight,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                  : searchResults.isEmpty
                                  ? Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: const [
                                        Icon(
                                          Icons.search_off_rounded,
                                          size: 44,
                                          color: Color(0xFFE4E8F0),
                                        ),
                                        SizedBox(height: 10),
                                        Text(
                                          'No products found',
                                          style: TextStyle(
                                            fontSize: 15,
                                            color: _inkLight,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          'Try a different search term',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: _inkLight,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                  : ListView.builder(
                                    controller: scrollCtrl,
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      10,
                                      14,
                                      100,
                                    ),
                                    itemCount: searchResults.length,
                                    itemBuilder:
                                        (_, i) =>
                                            _productCard(searchResults[i]),
                                  ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: _white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.06),
                                blurRadius: 8,
                                offset: const Offset(0, -2),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      selected.isEmpty
                                          ? 'Tap + to select products'
                                          : '${selected.length} item${selected.length == 1 ? '' : 's'} selected',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color:
                                            selected.isEmpty ? _inkLight : _ink,
                                      ),
                                    ),
                                    if (selected.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        selected.values
                                            .map(
                                              (p) =>
                                                  p['display_name'] ??
                                                  p['product_name'] ??
                                                  '',
                                            )
                                            .join(', '),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: _inkLight,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              ElevatedButton.icon(
                                onPressed: selected.isEmpty ? null : doSubmit,
                                icon: const Icon(Icons.check_rounded, size: 16),
                                label: Text(
                                  selected.isEmpty
                                      ? 'Add Items'
                                      : 'Confirm  ${selected.length}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _accent,
                                  foregroundColor: _white,
                                  disabledBackgroundColor: _border,
                                  disabledForegroundColor: _inkLight,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 13,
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
                      ],
                    ),
                  ),
            );
          },
        );
      },
    );
  }

  List<Map<String, String>> _slotsFromProduct(Map<String, dynamic> p) {
    final raw = p['slot'] ?? p['slots'];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map(
            (s) => {
              'slot_id': (s['slot_id'] ?? '').toString(),
              'slot_name': (s['slot_name'] ?? '').toString(),
            },
          )
          .toList();
    }
    return [];
  }

  Widget _sourceChip(
    String label,
    String value,
    String current,
    ValueChanged<String> onTap,
  ) {
    final active = current == value;
    IconData chipIcon;
    switch (value) {
      case 'spu':
        chipIcon = Icons.storefront_rounded;
        break;
      case 'offers':
        chipIcon = Icons.local_offer_rounded;
        break;
      default:
        chipIcon = Icons.apps_rounded;
    }
    return GestureDetector(
      onTap: () => onTap(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? _primary : _surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? _primary : _border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(chipIcon, size: 13, color: active ? _white : _inkLight),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: active ? _white : _inkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSnack(String msg, {required bool isError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? _danger : _success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _confirmApprove(List<String> ids) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: false,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return Container(
          decoration: const BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const SizedBox(width: 16),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _success.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      color: _success,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Approve ${ids.length} Item${ids.length > 1 ? 's' : ''}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: _inkLight),
                    onPressed: () => Navigator.pop(sheetContext),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Moving ${ids.length} item${ids.length > 1 ? 's' : ''} to packing queue',
                  style: const TextStyle(fontSize: 16, color: _inkLight),
                ),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: _border),
                          ),
                        ),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: _inkLight,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _approveReject(ids, 'approved');
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _success,
                          foregroundColor: _white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Approve',
                          style: TextStyle(
                            fontSize: 16,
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
        );
      },
    );
  }

  void _confirmReject(List<String> ids) {
    String selectedReason = '';
    TextEditingController otherReasonCtrl = TextEditingController();

    final List<Map<String, String>> standardReasons = [
      {'value': 'Out of stock', 'label': '📦 Out of stock'},
      {
        'value': 'Customer requested cancellation',
        'label': '🙅 Customer requested cancellation',
      },
      {'value': 'Wrong item ordered', 'label': '❌ Wrong item ordered'},
      {'value': 'Quality issue', 'label': '⚠️ Quality issue'},
      {'value': 'Price mismatch', 'label': '💰 Price mismatch'},
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setS) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const SizedBox(width: 16),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _danger.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.cancel_rounded,
                            color: _danger,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Reject ${ids.length} Item${ids.length > 1 ? 's' : ''}',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: _inkLight,
                          ),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Select rejection reason',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ...standardReasons.map(
                            (reason) => RadioListTile<String>(
                              title: Text(
                                reason['label']!,
                                style: const TextStyle(fontSize: 15),
                              ),
                              value: reason['value']!,
                              groupValue: selectedReason,
                              onChanged: (value) {
                                setS(() {
                                  selectedReason = value!;
                                  otherReasonCtrl.clear();
                                });
                              },
                              activeColor: _danger,
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                            ),
                          ),
                          RadioListTile<String>(
                            title: const Text(
                              'Other',
                              style: TextStyle(fontSize: 15),
                            ),
                            value: 'Other',
                            groupValue: selectedReason,
                            onChanged: (value) {
                              setS(() {
                                selectedReason = value!;
                              });
                            },
                            activeColor: _danger,
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                          ),
                          if (selectedReason == 'Other') ...[
                            const SizedBox(height: 8),
                            TextField(
                              controller: otherReasonCtrl,
                              maxLines: 2,
                              style: const TextStyle(fontSize: 15, color: _ink),
                              decoration: InputDecoration(
                                hintText: 'Enter reason…',
                                hintStyle: const TextStyle(
                                  fontSize: 14,
                                  color: _inkLight,
                                ),
                                filled: true,
                                fillColor: _surface,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: _border),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: _border),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                    color: _danger,
                                    width: 1.5,
                                  ),
                                ),
                                contentPadding: const EdgeInsets.all(12),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: _border),
                                ),
                              ),
                              child: const Text(
                                'Cancel',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: _inkLight,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                String finalReason = selectedReason;
                                if (selectedReason == 'Other') {
                                  finalReason = otherReasonCtrl.text.trim();
                                  if (finalReason.isEmpty) {
                                    _showSnack(
                                      'Please enter a reason',
                                      isError: true,
                                    );
                                    return;
                                  }
                                } else if (selectedReason.isEmpty) {
                                  _showSnack(
                                    'Please select a reason',
                                    isError: true,
                                  );
                                  return;
                                }
                                Navigator.pop(ctx);
                                _approveReject(
                                  ids,
                                  'cancel',
                                  cancelReason: finalReason,
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _danger,
                                foregroundColor: _white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text(
                                'Reject',
                                style: TextStyle(
                                  fontSize: 16,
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
      },
    );
  }

  void _showEditDialog(OrderItem item) {
    double qty = item.qty;
    String slotId = item.slotId;
    String slotName = _slotNameFromId(slotId);
    final qtyCtrl = TextEditingController(text: qty.toStringAsFixed(0));

    const slots = [
      {'id': 'SLT_0001', 'name': 'Early Morning'},
      {'id': 'SLT_0002', 'name': 'Morning'},
      {'id': 'SLT_0003', 'name': 'Noon'},
      {'id': 'SLT_0004', 'name': 'Afternoon'},
      {'id': 'SLT_0005', 'name': 'Evening'},
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setS) {
            void setQty(double v) {
              if (v < 1) return;
              setS(() {
                qty = v;
                qtyCtrl.text = v.toStringAsFixed(0);
                qtyCtrl.selection = TextSelection.collapsed(
                  offset: qtyCtrl.text.length,
                );
              });
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _accent.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.edit_rounded,
                              color: _accent,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.productName,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  item.productCategoryName,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: _inkLight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              color: _inkLight,
                            ),
                            onPressed: () {
                              qtyCtrl.dispose();
                              Navigator.pop(ctx);
                            },
                          ),
                        ],
                      ),
                    ),
                    Container(
                      height: 1,
                      color: _border,
                      margin: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Quantity',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _inkLight,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _border),
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                children: [
                                  GestureDetector(
                                    onTap: () => setQty(qty - 1),
                                    child: Container(
                                      width: 56,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: _danger.withOpacity(0.08),
                                        borderRadius:
                                            const BorderRadius.horizontal(
                                              left: Radius.circular(11),
                                            ),
                                      ),
                                      child: const Icon(
                                        Icons.remove_rounded,
                                        size: 22,
                                        color: _danger,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                        horizontal: 4,
                                      ),
                                      child: TextField(
                                        controller: qtyCtrl,
                                        keyboardType: TextInputType.number,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                          color: _ink,
                                        ),
                                        decoration: const InputDecoration(
                                          border: InputBorder.none,
                                          isDense: true,
                                          contentPadding: EdgeInsets.symmetric(
                                            vertical: 4,
                                          ),
                                        ),
                                        onChanged: (v) {
                                          final parsed = double.tryParse(v);
                                          if (parsed != null && parsed > 0)
                                            qty = parsed;
                                        },
                                      ),
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => setQty(qty + 1),
                                    child: Container(
                                      width: 56,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: _success.withOpacity(0.08),
                                        borderRadius:
                                            const BorderRadius.horizontal(
                                              right: Radius.circular(11),
                                            ),
                                      ),
                                      child: const Icon(
                                        Icons.add_rounded,
                                        size: 22,
                                        color: _success,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Delivery Slot',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _inkLight,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children:
                                slots.map((s) {
                                  final active = s['id'] == slotId;
                                  return GestureDetector(
                                    onTap:
                                        () => setS(() {
                                          slotId = s['id']!;
                                          slotName = s['name']!;
                                        }),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 150,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: active ? _accent : _surface,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: active ? _accent : _border,
                                          width: active ? 1.5 : 1,
                                        ),
                                      ),
                                      child: Text(
                                        s['name']!,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: active ? _white : _inkLight,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            qtyCtrl.dispose();
                            Navigator.pop(ctx);
                            _editItem(item.changeLogId, qty, slotId, slotName);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _accent,
                            foregroundColor: _white,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
                          ),
                          child: const Text(
                            'Save Changes',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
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
        );
      },
    );
  }

  String _slotNameFromId(String id) {
    const map = {
      'SLT_0001': 'Early Morning',
      'SLT_0002': 'Morning',
      'SLT_0003': 'Noon',
      'SLT_0004': 'Afternoon',
      'SLT_0005': 'Evening',
    };
    return map[id] ?? id;
  }

  @override
  Widget build(BuildContext context) {
    final showFab = _detail != null && !_detail!.isCanceled;
    return Scaffold(
      backgroundColor: _surface,
      appBar: _buildAppBar(),

      body:
          _isLoading
              ? const Center(child: CircularProgressIndicator(color: _accent))
              : _errorMessage.isNotEmpty
              ? _buildError()
              : _buildContent(),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final d = _detail;
    return AppBar(
      backgroundColor: _white,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
        onPressed: () => Navigator.pop(context),
        padding: EdgeInsets.zero,
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Order Detail',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          if (d != null)
            Text(
              d.guoruId,
              style: const TextStyle(
                fontSize: 15,
                color: _inkLight,
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
      actions: [
        if (_detail != null)
          IconButton(
            tooltip: 'Call',
            icon: const Icon(Icons.call_rounded, color: _accent, size: 22),
            onPressed: () async {
              final uri = Uri(scheme: 'tel', path: _detail!.mobileNumber);
              if (await canLaunchUrl(uri)) launchUrl(uri);
            },
          ),
        if (_detail != null)
          IconButton(
            tooltip: 'SMS',
            icon: const Icon(Icons.sms_rounded, color: _success, size: 22),
            onPressed: () async {
              final uri = Uri(scheme: 'sms', path: _detail!.mobileNumber);
              if (await canLaunchUrl(uri)) launchUrl(uri);
            },
          ),
        if (_detail != null)
          IconButton(
            tooltip: 'WhatsApp',
            icon: SizedBox(
              width: 24,
              height: 24,
              child: CustomPaint(painter: _WhatsAppIconPainter()),
            ),
            onPressed: () async {
              final cleaned = _detail!.mobileNumber.replaceAll(
                RegExp(r'[^0-9]'),
                '',
              );
              final number = cleaned.startsWith('91') ? cleaned : '91$cleaned';
              final uri = Uri.parse('https://wa.me/$number');
              if (await canLaunchUrl(uri))
                launchUrl(uri, mode: LaunchMode.externalApplication);
            },
          ),
        if (_detail != null)
          IconButton(
            tooltip: 'Open in Maps',
            icon: const Icon(
              Icons.location_on_rounded,
              color: _danger,
              size: 22,
            ),
            onPressed: () async {
              final ll = _detail!.latLong;
              if (ll.isEmpty) {
                _showSnack('No location available', isError: true);
                return;
              }
              final parts = ll.split(',');
              final lat = parts.isNotEmpty ? parts[0].trim() : '';
              final lng = parts.length > 1 ? parts[1].trim() : '';
              // Try native Maps app first; fall back to browser
              // (matches LiveOrdersListScreen's map-launch behavior)
              final nativeUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng');
              final webUri = Uri.parse(
                'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
              );
              try {
                await launchUrl(
                  nativeUri,
                  mode: LaunchMode.externalApplication,
                );
              } catch (_) {
                await launchUrl(webUri, mode: LaunchMode.externalApplication);
              }
            },
          ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _border),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48, color: _danger),
            const SizedBox(height: 12),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _inkLight),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _loadDetail,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: _white,
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final d = _detail!;
    final allIds =
        d.items
            .where((i) => !i.isCanceled && !i.isApprovedOk)
            .map((i) => i.changeLogId)
            .toList();

    return Column(
      children: [
        if (_isActing)
          LinearProgressIndicator(
            color: _accent,
            backgroundColor: const Color(0xFFEAEEFF),
          ),
        Expanded(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildOrderHeader(d),
                const SizedBox(height: 16),
                _buildInfoCard(d),
                const SizedBox(height: 16),
                _buildItemsSection(d, allIds),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBulkBar(OrderDetail d, List<String> allIds) {
    final activeItems =
        d.items.where((i) => !i.isCanceled && !i.isApprovedOk).toList();
    final selectableIds = activeItems.map((i) => i.changeLogId).toSet();
    final allSelected =
        selectableIds.isNotEmpty && selectableIds.every(_selectedIds.contains);

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () {
              setState(() {
                if (allSelected) {
                  _selectedIds.removeAll(selectableIds);
                } else {
                  _selectedIds.addAll(selectableIds);
                }
              });
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: allSelected ? _primary : _surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: allSelected ? _primary : _border,
                      width: 2,
                    ),
                  ),
                  child:
                      allSelected
                          ? const Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: _white,
                          )
                          : null,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _selectedIds.isEmpty
                        ? 'Select All'
                        : '${_selectedIds.length} selected',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children:
              _selectedIds.isNotEmpty
                  ? [
                    _bulkIconBtn(
                      icon: Icons.check_circle_rounded,
                      color: _success,
                      tooltip:
                          d.blockActionsForDeliveryPerson
                              ? 'Assign a delivery person first'
                              : 'Approve',
                      onTap:
                          d.blockActionsForDeliveryPerson
                              ? null
                              : () => _confirmApprove(_selectedIds.toList()),
                    ),
                    const SizedBox(width: 8),
                    _bulkIconBtn(
                      icon: Icons.cancel_rounded,
                      color: _danger,
                      tooltip:
                          d.blockActionsForDeliveryPerson
                              ? 'Assign a delivery person first'
                              : 'Reject',
                      onTap:
                          d.blockActionsForDeliveryPerson
                              ? null
                              : () => _confirmReject(_selectedIds.toList()),
                    ),
                  ]
                  : [
                    _bulkIconBtn(
                      icon: Icons.done_all_rounded,
                      color: _success,
                      tooltip:
                          d.blockActionsForDeliveryPerson
                              ? 'Assign a delivery person first'
                              : 'Approve All',
                      onTap:
                          (allIds.isEmpty || d.blockActionsForDeliveryPerson)
                              ? null
                              : () => _confirmApprove(allIds),
                    ),
                    const SizedBox(width: 8),
                    _bulkIconBtn(
                      icon: Icons.remove_done_rounded,
                      color: _danger,
                      tooltip:
                          d.blockActionsForDeliveryPerson
                              ? 'Assign a delivery person first'
                              : 'Reject All',
                      onTap:
                          (allIds.isEmpty || d.blockActionsForDeliveryPerson)
                              ? null
                              : () => _confirmReject(allIds),
                    ),
                  ],
        ),
      ],
    );
  }

  Widget _bulkIconBtn({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    final enabled = onTap != null && !_isActing;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: _white),
          ),
        ),
      ),
    );
  }

  Widget _buildOrderHeader(OrderDetail d) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Order ID',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white70,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      d.guoruId,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _white,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _capitalize(d.orderType),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _headerStat(Icons.inventory_2_rounded, '${d.itemsCount} Items'),
              const SizedBox(width: 16),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.currency_rupee_rounded,
                    size: 14,
                    color: Colors.white70,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    d.orderValue % 1 == 0
                        ? d.orderValue.toInt().toString()
                        : d.orderValue.toStringAsFixed(2),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    d.paymentStatus.toLowerCase() == 'paid'
                        ? Icons.check_rounded
                        : Icons.close_rounded,
                    size: 15,
                    color:
                        d.paymentStatus.toLowerCase() == 'paid'
                            ? const Color(0xFF6EE7B7)
                            : const Color(0xFFFCA5A5),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              _headerStat(Icons.source_rounded, d.orderSource),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerStat(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white70),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: _white,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoCard(OrderDetail d) {
    // When an order is canceled, the order-level assigned_delivery_person_*
    // and delivery_cluster_name fields come back blank from the API even
    // though the items still carry what was assigned before cancellation —
    // fall back to the first item's values so the info isn't just dropped,
    // and grey it out to signal it no longer applies.
    final firstItem = d.items.isNotEmpty ? d.items.first : null;
    final deliveryPersonName =
        d.assignedDeliveryPersonName.isNotEmpty
            ? d.assignedDeliveryPersonName
            : (d.isCanceled
                ? (firstItem?.assignedDeliveryPersonName ?? '')
                : '');
    final deliveryClusterName =
        d.deliveryClusterName.isNotEmpty
            ? d.deliveryClusterName
            : (d.isCanceled ? (firstItem?.deliveryClusterName ?? '') : '');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Order Info',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 12),
          _infoRow(
            Icons.person_rounded,
            'Customer',
            '${d.userName} (${_maskId(d.userId, 5)})',
          ),
          _infoRow(
            Icons.phone_rounded,
            'Mobile',
            d.mobileNumber +
                (d.alterMobileNumber.isNotEmpty
                    ? ' / ${d.alterMobileNumber}'
                    : ''),
          ),
          _infoRow(
            Icons.location_on_rounded,
            'Address',
            [
              d.address,
              d.area,
              d.city,
              d.pincode,
            ].where((s) => s.isNotEmpty).join(', '),
          ),
          _infoRow(
            Icons.people_rounded,
            'Cluster / Team',
            '${d.clusterName} / ${d.teamName}',
          ),
          _infoRow(
            Icons.calendar_today_rounded,
            'Delivery Date',
            '${_fmtDate(d.deliveryDate)} • ${d.deliverySlot} (${d.noon})',
          ),
          _infoRow(
            Icons.access_time_rounded,
            'Placed On',
            '${_fmtDate(d.orderPlacedOn)}${_fmtTime(d.orderPlacedOn).isNotEmpty ? '  ${_fmtTime(d.orderPlacedOn)}' : ''}',
          ),
          if (d.addedStaffName.isNotEmpty)
            _infoRow(
              Icons.badge_rounded,
              'Added By',
              '${d.addedStaffName} (${_maskId(d.addedStaffId, 4)})',
            ),
          _infoRowPayment(d.paymentStatus, d.paymentMode, d.transactionId),
          if (d.tripName.isNotEmpty)
            _infoRow(Icons.alt_route_rounded, 'Trip', d.tripName),
          if (deliveryPersonName.isNotEmpty)
            _infoRow(
              Icons.local_shipping_rounded,
              'Delivery Person',
              deliveryPersonName,
              muted: d.isCanceled,
            ),
          if (deliveryClusterName.isNotEmpty)
            _infoRow(
              Icons.map_rounded,
              'Delivery Cluster',
              deliveryClusterName,
              muted: d.isCanceled,
            ),
        ],
      ),
    );
  }

  Widget _infoRowPayment(
    String paymentStatus,
    String paymentMode,
    String transactionId,
  ) {
    final isPaid = paymentStatus.toLowerCase() == 'paid';
    // Colour is driven by payment mode (POD vs Online Payment); label still reflects paid/unpaid.
    final color = paymentModeColorFor(paymentMode);
    final icon = isPaid ? Icons.check_rounded : Icons.close_rounded;
    final label = isPaid ? 'Paid' : 'Unpaid';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.payment_rounded, size: 15, color: _inkLight),
          const SizedBox(width: 8),
          const SizedBox(
            width: 90,
            child: Text(
              'Payment',
              style: TextStyle(
                fontSize: 15,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withOpacity(0.35)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 14, color: color),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (paymentMode.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  '· $paymentMode',
                  style: const TextStyle(
                    fontSize: 14,
                    color: _inkLight,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
              if (transactionId.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  '· $transactionId',
                  style: const TextStyle(
                    fontSize: 14,
                    color: _inkLight,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // POD -> amber, Online Payment -> blue, anything else -> neutral grey
  Color paymentModeColorFor(String paymentMode) {
    switch (paymentMode.toLowerCase()) {
      case 'pod':
        return const Color(0xFFF59E0B);
      case 'online payment':
        return const Color(0xFF3B6FFF);
      default:
        return const Color(0xFF6B7280);
    }
  }

  // Masks the first `hideCount` characters of an id with '*', keeping the rest visible.
  String _maskId(String value, int hideCount) {
    if (value.isEmpty) return value;
    if (value.length <= hideCount) return '*' * value.length;
    return ('*' * hideCount) + value.substring(hideCount);
  }

  Widget _infoRow(
    IconData icon,
    String label,
    String value, {
    bool muted = false,
  }) {
    final color = muted ? _disabledGrey : _inkLight;
    final valueColor = muted ? _disabledGrey : _ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 8),
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: TextStyle(
                fontSize: 15,
                color: valueColor,
                fontWeight: FontWeight.w500,
                fontStyle: muted ? FontStyle.italic : FontStyle.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemsSection(OrderDetail d, List<String> allIds) {
    final itemsTotal = d.items.fold<double>(0, (s, i) => s + i.itemTotal);
    // Show bulk bar only when there are 2+ actionable items
    final actionableCount =
        d.items.where((i) => !i.isCanceled && !i.isApprovedOk).length;
    final showBulk = _showActions && d.canBulkAction && actionableCount >= 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Section header: title + Add Items button + order value ────────────
        Row(
          children: [
            const Text(
              'Order Items',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(width: 10),
            if (_showActions && !d.isCanceled)
              GestureDetector(
                onTap: _isActing ? null : _showAddItemsSheet,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _accent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_rounded, size: 14, color: _white),
                      SizedBox(width: 4),
                      Text(
                        'Add Items',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const Spacer(),
            Text(
              '₹${d.orderValue % 1 == 0 ? d.orderValue.toInt() : d.orderValue.toStringAsFixed(2)}',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ── Bulk bar: only when 2+ actionable items ────────────────────────────
        if (showBulk) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: _buildBulkBar(d, allIds),
          ),
          const SizedBox(height: 12),
        ],

        ...d.items.map((item) => _buildItemCard(item, d)),
      ],
    );
  }

  Widget _buildItemCard(OrderItem item, OrderDetail d) {
    final selectable = _showActions && !item.isCanceled && !item.isApprovedOk;
    final isSelected = _selectedIds.contains(item.changeLogId);

    return GestureDetector(
      onTap:
          selectable
              ? () {
                setState(() {
                  if (isSelected) {
                    _selectedIds.remove(item.changeLogId);
                  } else {
                    _selectedIds.add(item.changeLogId);
                  }
                });
              }
              : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: isSelected ? _primary.withOpacity(0.06) : _white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color:
                isSelected
                    ? _primary.withOpacity(0.4)
                    : (item.isCanceled ? _danger.withOpacity(0.3) : _border),
            width: isSelected ? 1.5 : (item.isCanceled ? 1.5 : 1),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row with product name and category
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (selectable)
                    Container(
                      width: 20,
                      height: 20,
                      margin: const EdgeInsets.only(right: 10, top: 1),
                      decoration: BoxDecoration(
                        color: isSelected ? _primary : _surface,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: isSelected ? _primary : _border,
                          width: 2,
                        ),
                      ),
                      child:
                          isSelected
                              ? const Icon(
                                Icons.check_rounded,
                                size: 12,
                                color: _white,
                              )
                              : null,
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: () {
                            showDialog(
                              context: context,
                              builder:
                                  (BuildContext dialogContext) => AlertDialog(
                                    backgroundColor: _white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    content: Text(
                                      item.productName,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        color: _ink,
                                      ),
                                    ),
                                  ),
                            );
                          },
                          child: Text(
                            item.productName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.productCategoryName,
                          style: const TextStyle(
                            fontSize: 13,
                            color: _inkLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Stage badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: item.stageColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: item.stageColor.withOpacity(0.3),
                      ),
                    ),
                    child: Text(
                      item.stageLabel,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: item.stageColor,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Stats row - Req Qty, Packed Qty, Price, Total
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 10,
                ),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _statCell(
                        'Req Qty',
                        '${item.requestedQty.toStringAsFixed(0)}',
                        _ink,
                        align: CrossAxisAlignment.center,
                      ),
                    ),
                    Container(width: 1, height: 36, color: _border),
                    Expanded(
                      child: _statCell(
                        'Packed Qty',
                        '${item.qty.toStringAsFixed(0)}',
                        _ink,
                        align: CrossAxisAlignment.center,
                      ),
                    ),
                    Container(width: 1, height: 36, color: _border),
                    Expanded(
                      child: _statCell(
                        'Price',
                        '₹${item.price.toStringAsFixed(0)}',
                        _ink,
                        align: CrossAxisAlignment.center,
                      ),
                    ),
                    Container(width: 1, height: 36, color: _border),
                    Expanded(
                      child: _statCell(
                        'Total',
                        '₹${item.itemTotal.toStringAsFixed(0)}',
                        _accent,
                        align: CrossAxisAlignment.center,
                      ),
                    ),
                  ],
                ),
              ),

              // Action buttons row (View Tracking on the left, actions on the right — same row)
              if ((!item.isCanceled && !item.isApprovedOk) ||
                  item.tracking.isNotEmpty) ...[
                const SizedBox(height: 12),
                Divider(height: 1, color: _border.withOpacity(0.5)),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (item.tracking.isNotEmpty)
                      GestureDetector(
                        onTap: () => _showTrackingSheet(item),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.timeline_rounded,
                              size: 14,
                              color: _accent,
                            ),
                            const SizedBox(width: 5),
                            const Text(
                              'View Tracking',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _accent,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 15,
                              color: _accent,
                            ),
                          ],
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    if (_showActions && !item.isCanceled && !item.isApprovedOk)
                      Row(
                        children: [
                          if (item.canEdit)
                            _iconActionBtn(
                              Icons.edit_rounded,
                              _accent,
                              () => _showEditDialog(item),
                              'Edit',
                              disabled:
                                  item.isAwaitingDeliveryApproval &&
                                  d.blockActionsForDeliveryPerson,
                            ),
                          if (item.canEdit &&
                              (item.canApprove || item.canReject))
                            const SizedBox(width: 8),
                          if (item.canApprove)
                            _iconActionBtn(
                              Icons.check_circle_rounded,
                              _success,
                              () => _confirmApprove([item.changeLogId]),
                              'Approve',
                              disabled:
                                  item.isAwaitingDeliveryApproval &&
                                  d.blockActionsForDeliveryPerson,
                            ),
                          if (item.canApprove && item.canReject)
                            const SizedBox(width: 8),
                          if (item.canReject)
                            _iconActionBtn(
                              Icons.cancel_rounded,
                              _danger,
                              () => _confirmReject([item.changeLogId]),
                              'Reject',
                              disabled:
                                  item.isAwaitingDeliveryApproval &&
                                  d.blockActionsForDeliveryPerson,
                            ),
                        ],
                      ),
                  ],
                ),
                if (_showActions &&
                    item.isAwaitingDeliveryApproval &&
                    d.blockActionsForDeliveryPerson) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => _showAssignDeliverySheet(d),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: _warning.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _warning.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.local_shipping_rounded,
                            size: 13,
                            color: _warning,
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              'Assign a delivery person to enable Approve/Reject/Edit',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _warning,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 15,
                            color: _warning,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],

              // Delivery person is assigned once for the whole order — see the
              // "Delivery Person" row in the Order Info card, not here per item.

              // Cancel reason
              if (item.isCanceled && item.cancelReason.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _danger.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _danger.withOpacity(0.2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 14,
                        color: _danger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Rejected: ${item.cancelReason}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: _danger,
                            fontWeight: FontWeight.w500,
                          ),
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
    );
  }

  void _showTrackingSheet(OrderItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return Container(
          decoration: const BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Product name header
              Text(
                item.productName,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                item.productCategoryName,
                style: const TextStyle(fontSize: 13, color: _inkLight),
              ),
              const SizedBox(height: 16),
              Divider(height: 1, color: _border),
              const SizedBox(height: 16),
              // Timeline
              _buildItemTracking(item.tracking),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Widget _buildItemTracking(List<TrackingStep> steps) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Icon(Icons.timeline_rounded, size: 14, color: _inkLight),
            SizedBox(width: 5),
            Text(
              'Tracking',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _inkLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...List.generate(steps.length, (index) {
          final step = steps[index];
          final isLast = index == steps.length - 1;
          final dotColor = step.completed ? _success : _border;
          final lineColor =
              step.completed ? _success.withOpacity(0.4) : _border;

          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Timeline column: dot + vertical line
                SizedBox(
                  width: 20,
                  child: Column(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.only(top: 2),
                        decoration: BoxDecoration(
                          color: step.completed ? _success : _surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: dotColor, width: 2),
                        ),
                        child:
                            step.completed
                                ? const Icon(
                                  Icons.check_rounded,
                                  size: 8,
                                  color: _white,
                                )
                                : null,
                      ),
                      if (!isLast)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.symmetric(vertical: 2),
                            color: lineColor,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                // Content
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                step.stage,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: step.completed ? _ink : _inkLight,
                                ),
                              ),
                            ),
                            if (step.timestamp.isNotEmpty)
                              Text(
                                step.timestamp,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _inkLight,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                          ],
                        ),
                        if (step.actorName.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(
                                Icons.person_outline_rounded,
                                size: 11,
                                color: _inkLight,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                step.actorName +
                                    (step.actorId.isNotEmpty
                                        ? ' (${step.actorId})'
                                        : ''),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _inkLight,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (step.paymentMode.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(
                                Icons.payment_rounded,
                                size: 11,
                                color: _inkLight,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                step.orderPaymentMode.isNotEmpty &&
                                        step.orderPaymentMode !=
                                            step.paymentMode
                                    ? '${step.paymentMode} (ordered as ${step.orderPaymentMode})'
                                    : step.paymentMode,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _inkLight,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _statCell(
    String label,
    String value,
    Color valueColor, {
    CrossAxisAlignment align = CrossAxisAlignment.start,
  }) {
    return Column(
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: _inkLight,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  Widget _iconActionBtn(
    IconData icon,
    Color color,
    VoidCallback onTap,
    String tooltip, {
    bool disabled = false,
  }) {
    final enabled = !disabled && !_isActing;
    return Tooltip(
      message: disabled ? 'Assign a delivery person first' : tooltip,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.4,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: _white),
          ),
        ),
      ),
    );
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  /* "2026-06-08" → "08 Jun 2026" */
  String _fmtDate(String raw) {
    if (raw.isEmpty) return raw;
    try {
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
      final datePart = raw.split(' ').first;
      final parts = datePart.split('-');
      if (parts.length != 3) return raw;
      final month = int.tryParse(parts[1]);
      if (month == null || month < 1 || month > 12) return raw;
      return '${parts[2]} ${months[month - 1]} ${parts[0]}';
    } catch (_) {
      return raw;
    }
  }

  /* "2026-06-08 10:24:55 AM" → "10:24 AM" */
  String _fmtTime(String raw) {
    if (raw.isEmpty) return '';
    try {
      final parts = raw.trim().split(' ');
      if (parts.length >= 3) {
        final timeParts = parts[1].split(':');
        return '${timeParts[0]}:${timeParts[1]} ${parts[2]}';
      }
      return '';
    } catch (_) {
      return '';
    }
  }
}

// ── WhatsApp icon painter (top-level, outside the widget class) ──────────────
class _WhatsAppIconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF25D366);
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width / 2,
      bg,
    );

    final fg =
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.09
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;

    // Simplified phone-in-bubble outline
    final path = Path();
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.28;
    path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
    canvas.drawPath(path, fg..style = PaintingStyle.stroke);

    // Tail
    final tail =
        Path()
          ..moveTo(cx - r * 0.3, cy + r * 0.85)
          ..lineTo(cx - r * 0.9, cy + r * 1.4)
          ..lineTo(cx + r * 0.2, cy + r * 0.95);
    canvas.drawPath(
      tail,
      fg
        ..style = PaintingStyle.fill
        ..color = const Color(0xFF25D366),
    );
    canvas.drawPath(
      tail,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.07
        ..strokeJoin = StrokeJoin.round,
    );

    // Phone handset icon inside bubble
    final phone =
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.08
          ..strokeCap = StrokeCap.round;
    final phonePath =
        Path()
          ..moveTo(cx - r * 0.45, cy - r * 0.6)
          ..quadraticBezierTo(
            cx - r * 0.6,
            cy - r * 0.1,
            cx - r * 0.1,
            cy + r * 0.15,
          )
          ..quadraticBezierTo(
            cx + r * 0.3,
            cy + r * 0.5,
            cx + r * 0.55,
            cy + r * 0.3,
          );
    canvas.drawPath(phonePath, phone);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
