// lib/screens/operations/live_order_detail_screen.dart
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';
import '../LiveOrders/live_orders_list_screen.dart';
import 'live_orders_list_screen.dart' show LiveOrder;
import 'cart_payment_link_screen.dart';
import 'place_order_screen.dart' show Product, CartItem, Customer;

// ─────────────────────────────────────────────────────────────────────────────
// MODE
// ─────────────────────────────────────────────────────────────────────────────

/// Controls how much of the approval workflow this screen exposes.
enum OrderDetailMode {
  /// Full approval workflow — Approve/Reject, bulk actions, item selection,
  /// Edit, Add Items. Used from Live Orders.
  full,

  /// View-only — order info, items, tracking, and contact actions
  /// (call/SMS/WhatsApp/maps) remain visible, but nothing that mutates the
  /// order is shown. Used when this screen is opened from any other screen.
  readOnly,
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

/// Price rule: always 2 decimals (rounded) + Indian digit grouping.
/// 5 -> 5.00 | 1234.5 -> 1,234.50 | 100000 -> 1,00,000.00 | 12345678.9 -> 1,23,45,678.90
String _formatPrice(double value) {
  if (value.isNaN || value.isInfinite) return '0.00';
  final negative = value < 0;
  final parts = value.abs().toStringAsFixed(2).split('.');
  final intPart = parts[0];
  final decPart = parts[1];

  String grouped;
  if (intPart.length <= 3) {
    grouped = intPart;
  } else {
    final last3 = intPart.substring(intPart.length - 3);
    var rest = intPart.substring(0, intPart.length - 3);
    final chunks = <String>[];
    while (rest.length > 2) {
      chunks.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) chunks.insert(0, rest);
    grouped = '${chunks.join(',')},$last3';
  }
  return '${negative ? '-' : ''}$grouped.$decPart';
}

/// Qty rule: unit "Count" -> whole number (no decimals);
/// any other unit -> rounded to 3 decimals; no unit -> old _fmtQty behaviour.
/// Count: 15 -> "15 Count" | Kg: 1.5 -> "1.500 Kg" | Ltr: 0.2506 -> "0.251 Ltr"
String _formatQtyWithUnit(double n, String unit) {
  final u = unit.trim();
  if (u.isEmpty) return _fmtQty(n);
  if (u.toLowerCase() == 'count') return '${n.toStringAsFixed(0)} $u';
  return '${n.toStringAsFixed(3)} $u';
}

/// Same decimal handling as ChangeLogApprovalScreen's _fmt / _fmtQty: whole
/// numbers drop the decimal entirely (1.000 → "1"), fractional values keep
/// only their significant digits (0.500 → "0.5", 1.01 → "1.01").
String _fmtQty(double n) {
  if (n == n.roundToDouble()) return n.toInt().toString();
  String s = n.toString();
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

/// Parses a backend timestamp — either day-first "21/09/2026 10:00:09 AM" or
/// "2026-09-09 10:56:39" — into a DateTime. Returns null for blank / "0000-00-00"
/// placeholders / anything unparseable. Used for the 48-hour return window.
DateTime? _parseBackendTimestamp(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;

  DateTime? dt;
  final m = RegExp(
    r'^(\d{1,2})/(\d{1,2})/(\d{4})\s+(\d{1,2}):(\d{2}):(\d{2})\s*(AM|PM)$',
    caseSensitive: false,
  ).firstMatch(t);

  if (m != null) {
    var day = int.parse(m.group(1)!);
    var month = int.parse(m.group(2)!);
    if (month > 12 && day <= 12) {
      final swap = day;
      day = month;
      month = swap;
    }
    final year = int.parse(m.group(3)!);
    var hour = int.parse(m.group(4)!);
    final minute = int.parse(m.group(5)!);
    final second = int.parse(m.group(6)!);
    final ampm = m.group(7)!.toUpperCase();
    if (ampm == 'PM' && hour != 12) hour += 12;
    if (ampm == 'AM' && hour == 12) hour = 0;
    final parsed = DateTime(year, month, day, hour, minute, second);
    dt =
    (parsed.year == year && parsed.month == month && parsed.day == day)
        ? parsed
        : null;
  } else {
    dt = DateTime.tryParse(t) ?? DateTime.tryParse(t.replaceFirst(' ', 'T'));
  }

  if (dt == null || dt.year <= 1) return null;
  return dt;
}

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
  // Billed stage only — bills.bill_id (blank for every other stage / until billed)
  // Also carried on the Returned stage (same bill).
  final String billId;
  // Returned stage only — why the return was raised (bills.return_request_reason)
  final String returnReason;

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
    this.billId = '',
    this.returnReason = '',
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
      billId: s('bill_id'),
      returnReason: s('return_reason'),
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
  // qs_qty / qs_unit — the qty in real stock units (e.g. 0.5 Kg), same
  // fields ChangeLogApprovalScreen shows next to the product name.
  final double qsQty;
  final String qsUnit;
  final String slotId;
  final String status;
  // bill_id sent on the item (or the order), used if tracking has none.
  final String rawBillId;
  // Item-level delivery_status from the API, shown as the item badge.
  final String deliveryStatus;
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
  // 1 once a return request has been raised for this item's bill (return_request API)
  final int returnRequest;
  // ids needed to build the razorpay_order_link request (blank if the
  // order-detail API doesn't return them)
  final String unitId;
  final String unit;
  final String spuId;
  final String offerId;
  final String typeId;

  /// 'spu' / 'offer(s)' — which catalogue the item came from.
  static String _refKind(Map<String, dynamic> j) {
    final k =
    (j['referral_from'] ?? j['source'] ?? '').toString().toLowerCase();
    return k.trim();
  }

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
    this.deliveryStatus = '',
    this.rawBillId = '',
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
    this.qsQty = 0,
    this.qsUnit = '',
    this.assignedDeliveryPersonId = '',
    this.assignedDeliveryPersonName = '',
    this.assignedDeliveryPersonAt = '',
    this.deliveryClusterName = '',
    this.orderApprovedById = '',
    this.orderApprovedByName = '',
    this.orderApprovedAt = '',
    this.tracking = const [],
    this.returnRequest = 0,
    this.unitId = '',
    this.unit = '',
    this.spuId = '',
    this.offerId = '',
    this.typeId = '',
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
      qsQty: double.tryParse(j['qs_qty']?.toString() ?? '0') ?? 0,
      qsUnit: s('qs_unit'),
      slotId: s('slot_id'),
      status: s('status'),
      deliveryStatus: s('delivery_status').trim(),
      rawBillId: s('bill_id'),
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
      unitId: s('unit_id'),
      unit: j['unit']?.toString() ?? j['unit_name']?.toString() ?? '',
      // The order-detail API doesn't send spu_id / offer_id; it sends the
      // catalogue id as referral_id with referral_from (or source) telling
      // which kind it is. Fall back to that so razorpay_order_link gets an id.
      spuId:
      s('spu_id').isNotEmpty
          ? s('spu_id')
          : (_refKind(j) == 'spu' ? s('referral_id') : ''),
      offerId:
      s('offer_id').isNotEmpty
          ? s('offer_id')
          : (_refKind(j).startsWith('offer') ? s('referral_id') : ''),
      typeId: s('type_id'),
      returnRequest:
      j['return_request'] is int
          ? j['return_request']
          : int.tryParse(j['return_request']?.toString() ?? '0') ?? 0,
    );
  }

  // ── Qty / unit for display ────────────────────────────────────────────
  // Same precedence as ChangeLogApprovalScreen: prefer qs_qty + qs_unit;
  // when qs_qty isn't populated fall back to qty / requested_qty with no
  // unit (the packed qty isn't in qs_unit terms, so a unit would mislead).
  //
  // qs_qty is the size of ONE ordered unit in stock terms (0.5 Kg, 1 Count),
  // NOT the order quantity -- so the real quantity is qty × qs_qty
  // (e.g. 15 × 1 Count = 15 Count; 3 × 0.5 Kg = 1.5 Kg). Showing qs_qty alone
  // was only right when exactly 1 unit was ordered. Same conversion as
  // displayPackedQty below, and equals the API's stock_qty.
  double get displayQty {
    final ordered = qty > 0 ? qty : requestedQty;
    return qsQty > 0
        ? double.parse((ordered * qsQty).toStringAsFixed(3))
        : ordered;
  }

  String get displayUnit => qsQty > 0 ? qsUnit : '';

  /// e.g. "0.5 Kg", "1 Count".
  String get displayQtyLabel => _formatQtyWithUnit(displayQty, displayUnit);

  // Packed qty in real stock units. The packing flow stores
  // packed_qty = (qty the packer entered) ÷ qs_qty, so multiplying by qs_qty
  // gives the actual packed quantity back in qs_unit terms (e.g. packed_qty
  // 2 × qs_qty 0.5 → 1 Kg). Rounded to 3 decimals (the packing screen's own
  // limit) so float noise such as 0.8999999999999999 never reaches the UI.
  // When qs_qty isn't populated there's nothing to convert with, so the raw
  // packed_qty is shown with no unit — same fallback as displayQty.
  double get displayPackedQty =>
      qsQty > 0
          ? double.parse((packedQty * qsQty).toStringAsFixed(3))
          : packedQty;

  /// e.g. "1 Kg", "3 Count".
  String get displayPackedQtyLabel =>
      _formatQtyWithUnit(displayPackedQty, displayUnit);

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

  // ── Return (after delivery) ───────────────────────────────────────────
  /// The completed "Billed" tracking step, if any.
  TrackingStep? get billedStep {
    for (final st in tracking) {
      if (st.stage == 'Billed' && st.completed) return st;
    }
    return null;
  }

  bool get isBilled => billedStep != null;
  /// Bill id from the Billed / Delivered tracking step, else from the API's
  /// item or order bill_id.
  String get billId {
    for (final st in tracking) {
      if ((st.stage == 'Billed' || st.stage == 'Delivered') &&
          st.billId.isNotEmpty) {
        return st.billId;
      }
    }
    return rawBillId;
  }

  /// True once this item's bill has been raised for return — either the
  /// API's item-level return_request flag is 1, or the tracking already
  /// carries a completed "Returned" step.
  bool get isReturned =>
      tracking.any((st) => st.stage == 'Returned' && st.completed);

  bool get isReturnRequested => returnRequest == 1 || isReturned;

  /// Return is offered only when the API's delivery_status is Delivered.
  bool get isDelivered => deliveryStatus.toLowerCase() == 'delivered';

  bool get canReturn =>
      !isCanceled &&
          isDelivered &&
          !isReturnRequested;

  /// Still needs a decision (not cancelled / approved / billed / delivered).
  bool get isActionable => !isCanceled && !isApprovedOk && !isFinalized;

  bool get canApprove =>
      !isCanceled && !isApprovedOk && !isFinalized && packed != 0;
  bool get canReject => !isCanceled && !isApprovedOk && !isFinalized;
  bool get canEdit => !isCanceled && !isApprovedOk && !isFinalized;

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
    if (deliveryStatus.isNotEmpty) return deliveryStatus;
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
    final stage = deliveryStatus.isNotEmpty ? deliveryStatus : step?.stage;
    if (stage != null) {
      switch (stage) {
        case 'Canceled':
          return const Color(0xFF6B7280);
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
        case 'Returned':
          return const Color(0xFFF59E0B);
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

/// One paid installment of a partial payment (partial_payment.payments[]).
class PartialInstallment {
  final int installmentNo;
  final double amount;
  final String status;
  final String paidAt;
  final String paymentId;
  final String note;
  final String staffName;
  const PartialInstallment({
    required this.installmentNo,
    required this.amount,
    required this.status,
    required this.paidAt,
    required this.paymentId,
    required this.note,
    required this.staffName,
  });

  factory PartialInstallment.fromJson(Map<String, dynamic> j) {
    String s(String k) => j[k]?.toString() ?? '';
    return PartialInstallment(
      installmentNo: int.tryParse(s('installment_no')) ?? 0,
      amount: double.tryParse(s('amount')) ?? 0,
      status: s('status'),
      paidAt: s('paid_at'),
      paymentId: s('payment_id'),
      note: s('note'),
      staffName: s('added_staff_name'),
    );
  }
}

bool _asBool(dynamic v) =>
    v == true || v?.toString() == 'true' || v?.toString() == '1';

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
  // Display label from API ("Paid" / "Partially Paid" / "Unpaid" ...)
  final String paymentStatusLabel;
  final bool isPartialPayment;
  final List<String> transactionIds;
  // Hyviun wallet: >0 = postpaid (outstanding due), <0 = prepaid balance.
  final double closingBalance;
  // partial-payment info (partial_payment.is_fully_paid / balance_amount)
  final bool isFullyPaid;
  final double balanceAmount;
  final List<PartialInstallment> partialPayments; // paid installments only
  final double partialAmountPaid;
  final double partialOrderValue;
  final double partialBalance;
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
    this.paymentStatusLabel = '',
    this.isPartialPayment = false,
    this.transactionIds = const [],
    this.closingBalance = 0,
    this.isFullyPaid = false,
    this.balanceAmount = 0,
    this.partialPayments = const [],
    this.partialAmountPaid = 0,
    this.partialOrderValue = 0,
    this.partialBalance = 0,
    this.tripName = '',
    this.deliveryClusterName = '',
    this.assignedDeliveryPersonId = '',
    this.assignedDeliveryPersonName = '',
    this.assignedDeliveryPersonAt = '',
    required this.items,
  });

  factory OrderDetail.fromJson(Map<String, dynamic> j) {
    final rawItems = j['items'] as List? ?? [];
    final pp =
    j['partial_payment'] is Map
        ? Map<String, dynamic>.from(j['partial_payment'] as Map)
        : <String, dynamic>{};
    double dn(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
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
      paymentStatusLabel: s('payment_status_label'),
      isPartialPayment: _asBool(j['is_partial_payment']),
      transactionIds:
      (j['transaction_ids'] as List? ?? [])
          .map((e) => e?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .toList(),
      closingBalance: double.tryParse(s('closing_balance')) ?? 0,
      isFullyPaid: _asBool((j['partial_payment'] as Map?)?['is_fully_paid']),
      balanceAmount: double.tryParse(s('balance_amount')) ?? 0,
      partialPayments:
      (pp['payments'] as List? ?? [])
          .whereType<Map>()
          .map(
            (e) =>
            PartialInstallment.fromJson(Map<String, dynamic>.from(e)),
      )
          .where((x) => x.status.toLowerCase() == 'paid')
          .toList(),
      partialAmountPaid: dn(pp['amount_paid'] ?? j['amount_paid']),
      partialOrderValue: dn(pp['order_value'] ?? j['order_value']),
      partialBalance: dn(pp['balance_amount'] ?? j['balance_amount']),
      tripName: s('trip_name'),
      deliveryClusterName: s('delivery_cluster_name'),
      assignedDeliveryPersonId: s('assigned_delivery_person_id'),
      assignedDeliveryPersonName: s('assigned_delivery_person_name'),
      assignedDeliveryPersonAt: s('assigned_delivery_person_at'),
      items:
      rawItems
          .whereType<Map>()
          .map(
            (e) => OrderItem.fromJson({
          ...Map<String, dynamic>.from(e),
          if ((e['bill_id']?.toString() ?? '').isEmpty)
            'bill_id': j['bill_id'],
        }),
      )
          .toList(),
    );
  }

  bool get isCanceled => orderType.toLowerCase() == 'canceled';
  bool get allItemsCanceled =>
      items.isNotEmpty && items.every((i) => i.isCanceled);
  bool get canBulkAction => !isCanceled && !allItemsCanceled;

  /// Completed = not canceled and every non-canceled item is Delivered/Billed.
  bool get isCompleted {
    if (isCanceled) return false;
    final live = items.where((i) => !i.isCanceled).toList();
    return live.isNotEmpty && live.every((i) => i.isFinalized);
  }

  bool get isPaid => paymentStatus.toLowerCase() == 'paid';

  /// "partially_paid" from the API (or is_partial_payment / amount paid > 0
  /// while not fully paid).
  bool get isPartiallyPaid =>
      !isPaid &&
          (isPartialPayment ||
              paymentStatus.toLowerCase().replaceAll(' ', '_') ==
                  'partially_paid' ||
              (partialAmountPaid > 0 && !isFullyPaid));

  /// Show the "Partial Payment" row (total paid, tap -> breakdown popup).
  bool get showPartialRow =>
      isPartialPayment || isPartiallyPaid || hasPartialPayments;

  /// Badge text comes from payment_status_label; falls back to payment_status.
  String get paymentBadgeLabel {
    final l = paymentStatusLabel.trim();
    if (l.isNotEmpty) return l;
    if (isPaid) return 'Paid';
    if (isPartiallyPaid) return 'Partially Paid';
    return 'Unpaid';
  }

  // Paid -> green, Partially Paid -> amber, Unpaid -> red
  Color get paymentBadgeColor {
    if (isPaid) return const Color(0xFF16A34A);
    if (isPartiallyPaid) return const Color(0xFFF59E0B);
    return const Color(0xFFDC2626);
  }

  IconData get paymentBadgeIcon {
    if (isPaid) return Icons.check_rounded;
    if (isPartiallyPaid) return Icons.timelapse_rounded;
    return Icons.close_rounded;
  }

  bool get hasPartialPayments => partialPayments.isNotEmpty;

  /// Payment link is offered once the order has been approved (any item has a
  /// completed "Order Approved" / "Order Approval" step, or is_approved == 1)
  /// but NOT once it is billed. Billed orders must not offer a payment link.
  bool get canGeneratePayLink {
    if (isCanceled || isPaid || isFullyPaid) return false;

    // Hide once anything is billed.
    if (items.any((i) => i.isBilled)) return false;

    // Show only after at least one live item has been approved.
    return items.any(
          (i) => !i.isCanceled && (i.isApprovedOk || _hasApprovalStep(i)),
    );
  }

  /// Invoice is available for any non-canceled order that has at least one
  /// approved live item (paid / partly paid / billed orders included).
  bool get canInvoice {
    if (isCanceled) return false;
    return items.any(
          (i) => !i.isCanceled && (i.isApprovedOk || _hasApprovalStep(i)),
    );
  }

  /// Bill (bill of supply) is offered only once the "Billed" stage is
  /// completed on at least one live item.
  bool get canBill {
    if (isCanceled) return false;
    return items.any((i) => !i.isCanceled && i.isBilled);
  }

  bool _hasApprovalStep(OrderItem i) => i.tracking.any(
        (s) =>
    (s.stage == 'Order Approved' || s.stage == 'Order Approval') &&
        s.completed,
  );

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
  bool _isGeneratingInvoice = false;
  bool _isGeneratingBill = false;
  String _errorMessage = '';

  // For select-all / bulk actions
  Set<String> _selectedIds = {};

  // bill_ids a return has just been raised for in this session (so the Return
  // button disappears immediately even before the detail reload reflects it)
  final Set<String> _returnedBillIds = {};

  // Add Items state
  final TextEditingController _addItemSearchCtrl = TextEditingController();

  // ── Mode ──────────────────────────────────────────────────────────────────
  // True for the full approval workflow (Live Orders). False everywhere else
  // — hides Approve/Reject, bulk actions, item selection, Edit, and Add
  // Items, while info/tracking/contact actions stay visible.
  bool get _showActions => widget.mode == OrderDetailMode.full;

  /// Approve / Edit / Cancel (Reject) — including the bulk versions and item
  /// selection — are only available while the order's delivery date is today.
  /// For any other day they are hidden. The Return action is NOT affected by
  /// this; it keeps its own existing conditions (_showActions + isBilled).
  /// Unparseable / blank delivery date → treated as not today (buttons hidden).
  /// Add Items is only offered on today's order, and only until 6:00 PM
  /// (same 6 PM cutoff the Place Order screen uses). Hidden for any other
  /// delivery date and after 6 PM. Return / Approve / Edit / Cancel are
  /// not affected by this.
  bool get _canAddItemsNow => _canActToday && DateTime.now().hour < 18;

  bool get _canActToday {
    final raw = _detail?.deliveryDate ?? '';
    final dt = _parseBackendTimestamp(raw);
    if (dt == null) return false;
    final now = DateTime.now();
    return dt.year == now.year && dt.month == now.month && dt.day == now.day;
  }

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

  // ── Payment link for a completed order (place_order: false) ───────────────
  Future<void> _openPaymentLink(OrderDetail d) async {
    final live = d.items.where((i) => !i.isCanceled).toList();
    if (live.isEmpty) {
      _showSnack('No items to generate a link for', isError: true);
      return;
    }
    final dt = _parseBackendTimestamp(d.deliveryDate);
    final ymd =
    dt == null
        ? d.deliveryDate
        : '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

    final cart =
    live.map((i) {
      final q = (i.qty > 0 ? i.qty : i.requestedQty).round();
      final qty = q < 1 ? 1 : q;
      final unitPrice =
      (i.price <= 0 && i.itemTotal > 0) ? i.itemTotal / qty : i.price;
      final isOffer = i.spuId.isEmpty && i.offerId.isNotEmpty;
      return CartItem(
        product: Product(
          productId: i.productId,
          displayName: i.productName,
          productName: i.productName,
          categoryId: i.productCategoryId,
          categoryName: i.productCategoryName,
          unitId: i.unitId,
          unit: i.unit,
          qsProductId: i.qsProductId,
          qsProductName: i.qsProductName,
          qsQty: i.qsQty > 0 ? i.qsQty.toStringAsFixed(3) : '1',
          qsUnit: i.qsUnit.isEmpty ? i.unit : i.qsUnit,
          spuId: i.spuId,
          offerId: i.offerId,
          source: isOffer ? 'offers' : 'spu',
          orderType: 'Regular Order',
          type: i.type.isEmpty ? 'Regular' : i.type,
          typeId: i.typeId,
          nativePrice: unitPrice,
          marketPrice: unitPrice,
          minPrice: 0,
          maxPrice: 0,
          stockStatus: '',
          currentStock: '0',
          availableDays: '',
          endDate: '',
          slots: const [],
        ),
        quantity: qty,
        selectedDay: '',
        selectedDate: ymd,
        selectedSlotId: i.slotId,
        selectedSlotName: d.deliverySlot,
      );
    }).toList();

    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder:
            (_) => CartPaymentLinkScreen(
          customer: Customer(
            userId: d.userId,
            name: d.userName,
            mobileNumber: d.mobileNumber,
          ),
          items: cart,
          placeOrder: false,
          noon: d.noon.isEmpty ? 'PM' : d.noon,
          guoruId: d.guoruId,
          // partly paid order: only this remaining balance is payable now
          // (Total / Current Order Only / Partial all work on it)
          balanceAmount:
          d.partialBalance > 0
              ? d.partialBalance
              : (d.balanceAmount > 0 ? d.balanceAmount : null),
        ),
      ),
    );
    if (done == true && mounted) _loadDetail();
  }

  // ── Invoice / Bill (PDF returned as base64) ────────────────────────────────
  Future<void> _generateInvoice(OrderDetail d) async {
    if (_isGeneratingInvoice || _isGeneratingBill) return;
    setState(() => _isGeneratingInvoice = true);
    try {
      await _downloadPdf(
        requestTag: 'invoice_generation',
        vcon: {'user_id': d.userId, 'guoru_id': d.guoruId},
        label: 'Invoice',
        numberKey: 'invoice_no',
      );
    } finally {
      if (mounted) setState(() => _isGeneratingInvoice = false);
    }
  }

  Future<void> _generateBill(OrderDetail d) async {
    if (_isGeneratingInvoice || _isGeneratingBill) return;
    setState(() => _isGeneratingBill = true);
    try {
      await _downloadPdf(
        requestTag: 'bill_generation',
        vcon: {'guoru_id': d.guoruId},
        label: 'Bill',
        numberKey: 'bill_no',
      );
    } finally {
      if (mounted) setState(() => _isGeneratingBill = false);
    }
  }

  /// Calls [requestTag], decodes `pdf_base64` and saves / shares it.
  /// web → downloads the file, mobile → opens the share / save sheet.
  Future<void> _downloadPdf({
    required String requestTag,
    required Map<String, dynamic> vcon,
    required String label,
    required String numberKey,
  }) async {
    try {
      final res = await _apiService.callApi(
        requestTag: requestTag,
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted) return;
      final c = (res['content'] as Map?)?.cast<String, dynamic>() ?? {};
      final err = c['error'];
      if (err == true || err?.toString() == 'true' || err?.toString() == '1') {
        throw Exception(
          c['message']?.toString() ??
              'Failed to generate ${label.toLowerCase()}',
        );
      }
      final b64 = (c['pdf_base64']?.toString() ?? '').replaceAll(
        RegExp(r'\s'),
        '',
      );
      if (b64.isEmpty) {
        throw Exception('${label} file was not received');
      }
      final Uint8List bytes = base64Decode(b64);

      final number = c[numberKey]?.toString() ?? '';
      var name = c['file_name']?.toString().trim() ?? '';
      if (name.isEmpty) {
        name =
        number.isEmpty
            ? '${label.toLowerCase()}.pdf'
            : '${number.replaceAll('/', '-')}.pdf';
      }
      if (!name.toLowerCase().endsWith('.pdf')) name = '$name.pdf';

      await Printing.sharePdf(bytes: bytes, filename: name);
      if (mounted) {
        _showSnack(
          number.isEmpty ? '$label ready' : '$label $number ready',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) {
        _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
      }
    }
  }

  // "hyviun" | "velon" — the brand the staff member is currently working in
  // (set at login / by the brand toggle). Falls back to "hyviun".
  Future<String> _currentBusinessType() async {
    final profile = await _apiService.getEmployeeProfile();
    final raw =
    (profile['current_business_type'] ?? '')
        .toString()
        .toLowerCase()
        .trim();
    return (raw == 'hyviun' || raw == 'velon') ? raw : 'hyviun';
  }

  // ── Combo cancel linking ───────────────────────────────────────────────────
  /// When any selected item is a `Combo_Product`, every other item of the
  /// same order with the same `type` + `type_id` must be canceled with it.
  /// Returns the original ids plus the linked combo siblings (no duplicates,
  /// original order kept). Items already canceled / approved / billed /
  /// delivered are left alone.
  List<String> _expandComboCancelIds(List<String> ids) {
    final d = _detail;
    if (d == null) return ids;

    bool isCombo(OrderItem i) =>
        i.type.trim().toLowerCase() == 'combo_product' &&
            i.typeId.trim().isNotEmpty;

    final result = <String>[...ids];
    final seen = ids.toSet();

    // type_ids of the combos being canceled
    final comboTypeIds = <String>{
      for (final i in d.items)
        if (seen.contains(i.changeLogId) && isCombo(i)) i.typeId.trim(),
    };
    if (comboTypeIds.isEmpty) return ids;

    for (final i in d.items) {
      if (!isCombo(i)) continue;
      if (!comboTypeIds.contains(i.typeId.trim())) continue;
      if (seen.contains(i.changeLogId)) continue;
      if (!i.canReject) continue; // already canceled / approved / finalized
      seen.add(i.changeLogId);
      result.add(i.changeLogId);
    }
    return result;
  }

  // ── API: approve / reject ──────────────────────────────────────────────────
  Future<void> _approveReject(
      List<String> changeLogIds,
      String flag, {
        String cancelReason = '',
      }) async {
    if (!mounted) return;
    // Canceling one Combo_Product cancels every item sharing its type_id.
    if (flag == 'cancel') {
      changeLogIds = _expandComboCancelIds(changeLogIds);
    }
    setState(() => _isActing = true);
    try {
      final vcon = <String, dynamic>{
        'flag': flag,
        'business_type': await _currentBusinessType(),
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

  // ── API: return request (billed items, within 48 hrs of billing) ──────────
  Future<void> _submitReturnRequest(OrderItem item, String reason) async {
    if (!mounted) return;
    final d = _detail;
    if (d == null) return;

    if (!item.canReturn) return;
    if (item.billId.isEmpty) {
      _showSnack('Bill ID not received for this item', isError: true);
      return;
    }

    setState(() => _isActing = true);
    try {
      final res = await _apiService.callApi(
        requestTag: 'return_request',
        vcon: {
          'user_id': d.userId,
          'user_name': d.userName,
          'guoru_id': d.guoruId,
          'return_request_reason': reason,
          'orders': [
            {'bill_id': item.billId, 'return_request_reason': reason},
          ],
        },
        requireAuth: true,
      );
      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};
      final raised = (content['success_items'] as List? ?? []).any(
            (e) => e is Map && e['bill_id']?.toString() == item.billId,
      );
      if (content['error'] == false && raised) {
        _returnedBillIds.add(item.billId);
        _showSnack(
          content['message']?.toString() ?? 'Return request raised',
          isError: false,
        );
        await _loadDetail();
      } else {
        _showSnack(
          content['message']?.toString() ?? 'Return request failed',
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
          'business_type': await _currentBusinessType(),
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
          'business_type': await _currentBusinessType(),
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
                            Text.rich(
                              TextSpan(
                                children: [
                                  const TextSpan(
                                    text: '₹ ',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF6B7280),
                                    ),
                                  ),
                                  TextSpan(
                                    text: _formatPrice(
                                      double.tryParse(price.toString()) ?? 0,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: _accent,
                                    ),
                                  ),
                                ],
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
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext sheetContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Container(
              decoration: BoxDecoration(
                color: _white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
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
            ),
          ),
        );
      },
    );
  }

  void _confirmReject(List<String> ids) {
    // Combo_Product items sharing a type_id are canceled together.
    final int requestedCount = ids.length;
    ids = _expandComboCancelIds(ids);
    final int linkedComboCount = ids.length - requestedCount;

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

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setS) {
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 24,
                bottom: 24 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 440,
                  maxHeight: MediaQuery.of(ctx).size.height * 0.85,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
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
                        if (linkedComboCount > 0)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: _danger.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.link_rounded,
                                    color: _danger,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '$linkedComboCount more item${linkedComboCount > 1 ? 's' : ''} '
                                          'from the same combo will also be canceled.',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: _danger,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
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
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: _ink,
                                  ),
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

    showDialog(
      context: context,
      barrierDismissible: true,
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

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 24,
                bottom: 24 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 440,
                  maxHeight: MediaQuery.of(ctx).size.height * 0.85,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 16),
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
                                              contentPadding:
                                              EdgeInsets.symmetric(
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
                                        borderRadius: BorderRadius.circular(
                                          10,
                                        ),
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
                                          color:
                                          active ? _white : _inkLight,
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
                                _editItem(
                                  item.changeLogId,
                                  qty,
                                  slotId,
                                  slotName,
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _accent,
                                foregroundColor: _white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 15,
                                ),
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
    d.items.where((i) => i.isActionable).map((i) => i.changeLogId).toList();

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
                if (d.canGeneratePayLink || d.canInvoice || d.canBill) ...[
                  const SizedBox(height: 20),
                  _buildActionButtons(d),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Only items that can really be approved (excludes finalized / unpacked).
  List<String> _approvableIds(OrderDetail d, Set<String> ids) =>
      d.items
          .where((i) => ids.contains(i.changeLogId) && i.canApprove)
          .map((i) => i.changeLogId)
          .toList();

  Widget _buildBulkBar(OrderDetail d, List<String> allIds) {
    final activeItems = d.items.where((i) => i.isActionable).toList();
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
              tooltip: 'Approve',
              onTap:
                  () =>
                  _confirmApprove(_approvableIds(d, _selectedIds)),
            ),
            const SizedBox(width: 8),
            _bulkIconBtn(
              icon: Icons.cancel_rounded,
              color: _danger,
              tooltip: 'Reject',
              onTap: () => _confirmReject(_selectedIds.toList()),
            ),
          ]
              : [
            _bulkIconBtn(
              icon: Icons.done_all_rounded,
              color: _success,
              tooltip: 'Approve All',
              onTap:
              _approvableIds(d, allIds.toSet()).isEmpty
                  ? null
                  : () => _confirmApprove(
                _approvableIds(d, allIds.toSet()),
              ),
            ),
            const SizedBox(width: 8),
            _bulkIconBtn(
              icon: Icons.remove_done_rounded,
              color: _danger,
              tooltip: 'Reject All',
              onTap:
              allIds.isEmpty ? null : () => _confirmReject(allIds),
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
                    _formatPrice(d.orderValue),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    d.paymentBadgeIcon,
                    size: 15,
                    color:
                    d.isPaid
                        ? const Color(0xFF6EE7B7)
                        : d.isPartiallyPaid
                        ? const Color(0xFFFCD34D)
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

  /// Generate Payment Link + Invoice + Bill (bill only once Billed), side by side.
  Widget _buildActionButtons(OrderDetail d) {
    final buttons = <Widget>[
      if (d.canGeneratePayLink) _buildPayLinkButton(d),
      if (d.canInvoice) _buildInvoiceButton(d),
      if (d.canBill) _buildBillButton(d),
    ];
    return Row(
      children: [
        for (var i = 0; i < buttons.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: buttons[i]),
        ],
      ],
    );
  }

  Widget _buildPayLinkButton(OrderDetail d) {
    return ElevatedButton.icon(
      onPressed: _isActing ? null : () => _openPaymentLink(d),
      icon: const Icon(Icons.link_rounded, size: 20, color: _white),
      label: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          'Generate Payment Link',
          maxLines: 1,
          style: TextStyle(
            color: _white,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: _accent,
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 0,
      ),
    );
  }

  Widget _buildInvoiceButton(OrderDetail d) {
    return OutlinedButton.icon(
      onPressed:
      (_isActing || _isGeneratingInvoice || _isGeneratingBill)
          ? null
          : () => _generateInvoice(d),
      icon:
      _isGeneratingInvoice
          ? const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: _accent,
        ),
      )
          : const Icon(
        Icons.receipt_long_rounded,
        size: 20,
        color: _accent,
      ),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          _isGeneratingInvoice ? 'Generating...' : 'Invoice',
          maxLines: 1,
          style: const TextStyle(
            color: _accent,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ),
      style: OutlinedButton.styleFrom(
        backgroundColor: _white,
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 10),
        side: const BorderSide(color: _accent, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildBillButton(OrderDetail d) {
    return ElevatedButton.icon(
      onPressed:
      (_isActing || _isGeneratingInvoice || _isGeneratingBill)
          ? null
          : () => _generateBill(d),
      icon:
      _isGeneratingBill
          ? const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: _white),
      )
          : const Icon(Icons.description_rounded, size: 20, color: _white),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          _isGeneratingBill ? 'Generating...' : 'Generate Bill',
          maxLines: 1,
          style: const TextStyle(
            color: _white,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: _success,
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 0,
      ),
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
          // partial payments list their transaction ids in the popup instead
          _infoRowPayment(d, d.showPartialRow ? '' : d.transactionId),
          if (d.showPartialRow) _infoRowPartialPayment(d),
          _infoRowWalletBalance(d.closingBalance),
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

  Widget _infoRowPayment(OrderDetail d, String transactionId) {
    final paymentMode = d.paymentMode;
    // Badge label = payment_status_label; colour/icon follow the status.
    final color = d.paymentBadgeColor;
    final icon = d.paymentBadgeIcon;
    final label = d.paymentBadgeLabel;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.payment_rounded, size: 15, color: _inkLight),
          const SizedBox(width: 8),
          const SizedBox(
            width: 106,
            child: Text(
              'Payment',
              style: TextStyle(
                fontSize: 15,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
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
                if (paymentMode.isNotEmpty)
                  Text(
                    '· $paymentMode',
                    style: const TextStyle(
                      fontSize: 14,
                      color: _inkLight,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                if (transactionId.isNotEmpty)
                  Text(
                    '· $transactionId',
                    style: const TextStyle(
                      fontSize: 14,
                      color: _inkLight,
                      fontWeight: FontWeight.w400,
                    ),
                    softWrap: true,
                    overflow: TextOverflow.visible,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Partial payment: title + total paid (tap → transactions popup) ────────
  Widget _infoRowPartialPayment(OrderDetail d) {
    const green = Color(0xFF16A34A);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _showPartialPaymentsDialog(d),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Icon(Icons.pie_chart_rounded, size: 15, color: _inkLight),
            const SizedBox(width: 8),
            const SizedBox(
              width: 106,
              child: Text(
                'Partial Payment',
                style: TextStyle(
                  fontSize: 15,
                  color: _inkLight,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: RichText(
                text: TextSpan(
                  children: [
                    const TextSpan(
                      text: '\u20B9',
                      style: TextStyle(
                        fontSize: 13,
                        color: green,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const TextSpan(text: '  '),
                    TextSpan(
                      text: _fmtMoney(d.partialAmountPaid),
                      style: const TextStyle(
                        fontSize: 18,
                        color: green,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 22, color: _inkLight),
          ],
        ),
      ),
    );
  }

  void _showPartialPaymentsDialog(OrderDetail d) {
    const green = Color(0xFF16A34A);

    Widget summary(String label, double v, {Color? color}) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13.5, color: _inkLight),
            ),
          ),
          Text(
            '\u20B9 ${_fmtMoney(v)}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: color ?? _ink,
            ),
          ),
        ],
      ),
    );

    showDialog<void>(
      context: context,
      builder:
          (ctx) => Dialog(
        backgroundColor: _white,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 40,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380, maxHeight: 520),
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
                        'Partial Payment',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.pop(ctx),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 22,
                        color: _inkLight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      summary('Order value', d.partialOrderValue),
                      summary(
                        'Paid so far',
                        d.partialAmountPaid,
                        color: green,
                      ),
                      summary(
                        'Balance',
                        d.partialBalance,
                        color: d.partialBalance > 0 ? _danger : green,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (d.partialPayments.isNotEmpty) ...[
                  Text(
                    'Transactions (${d.partialPayments.length})',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _inkLight,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: d.partialPayments.length,
                      separatorBuilder:
                          (_, __) =>
                      const Divider(height: 16, color: _border),
                      itemBuilder: (_, i) {
                        final p = d.partialPayments[i];
                        final when = _fmtTrackingTimestamp(p.paidAt);
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: green.withOpacity(0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '#${p.installmentNo}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: green,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '\u20B9 ${_fmtMoney(p.amount)}',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: _ink,
                                    ),
                                  ),
                                  if (when.isNotEmpty)
                                    Text(
                                      when,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: _inkLight,
                                      ),
                                    ),
                                  if (p.paymentId.isNotEmpty)
                                    SelectableText(
                                      p.paymentId,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: _inkLight,
                                      ),
                                    ),
                                  if (p.note.isNotEmpty ||
                                      p.staffName.isNotEmpty)
                                    Text(
                                      [
                                        if (p.note.isNotEmpty) p.note,
                                        if (p.staffName.isNotEmpty)
                                          p.staffName,
                                      ].join(' · '),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: _inkLight,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
                if (d.partialPayments.isEmpty &&
                    d.transactionIds.isNotEmpty) ...[
                  Text(
                    'Transactions (${d.transactionIds.length})',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _inkLight,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final id in d.transactionIds)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: SelectableText(
                        id,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _inkLight,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Hyviun wallet balance.
  //  closing_balance > 0  -> postpaid -> "Outstanding Due"  (red)
  //  closing_balance < 0  -> prepaid  -> "Prepaid Balance"  (green, shown as positive)
  Widget _infoRowWalletBalance(double closingBalance) {
    final isPrepaid = closingBalance < 0;
    final isPostpaid = closingBalance > 0;
    const red = Color(0xFFDC2626);
    const green = Color(0xFF16A34A);
    final color = isPrepaid ? green : (isPostpaid ? red : _ink);
    final title = isPrepaid ? 'Prepaid Balance' : 'Outstanding Due';
    final amount = _fmtMoney(closingBalance.abs());
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.account_balance_wallet_rounded,
            size: 15,
            color: _inkLight,
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 106,
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            // Small ₹ symbol, larger value, with a gap between them.
            child: RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: '\u20B9',
                    style: TextStyle(
                      fontSize: 13,
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const TextSpan(text: '  '),
                  TextSpan(
                    text: amount,
                    style: TextStyle(
                      fontSize: 18,
                      color: color,
                      fontWeight: FontWeight.w700,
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

  // 1073723 -> "10,73,723.00" (Indian grouping, via _formatPrice)
  String _fmtMoney(double v) => _formatPrice(v);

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
            width: 106,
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
    final actionableCount = d.items.where((i) => i.isActionable).length;
    final showBulk =
        _showActions && _canActToday && d.canBulkAction && actionableCount >= 2;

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
            if (_showActions && _canAddItemsNow && !d.isCanceled)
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
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: '₹ ',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                  TextSpan(
                    text: _formatPrice(d.orderValue),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _accent,
                    ),
                  ),
                ],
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
    final selectable = _showActions && _canActToday && item.isActionable;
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
                        'Qty',
                        item.displayQtyLabel,
                        _ink,
                        align: CrossAxisAlignment.center,
                      ),
                    ),
                    Container(width: 1, height: 36, color: _border),
                    Expanded(
                      child: _statCell(
                        'Packed Qty',
                        item.displayPackedQtyLabel,
                        _ink,
                        align: CrossAxisAlignment.center,
                      ),
                    ),
                    Container(width: 1, height: 36, color: _border),
                    Expanded(
                      child: _statCell(
                        'Price',
                        _formatPrice(item.price),
                        _ink,
                        align: CrossAxisAlignment.center,
                        isCurrency: true,
                      ),
                    ),
                    Container(width: 1, height: 36, color: _border),
                    Expanded(
                      child: _statCell(
                        'Total',
                        _formatPrice(item.itemTotal),
                        _accent,
                        align: CrossAxisAlignment.center,
                        isCurrency: true,
                      ),
                    ),
                  ],
                ),
              ),

              // Action buttons row (View Tracking on the left, actions on the right — same row)
              if (item.isActionable || item.tracking.isNotEmpty) ...[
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
                    if (_showActions &&
                        item.isDelivered &&
                        !item.isCanceled)
                      _buildReturnAction(item)
                    else if (_showActions && _canActToday && item.isActionable)
                      Row(
                        children: [
                          if (item.canEdit)
                            _iconActionBtn(
                              Icons.edit_rounded,
                              _accent,
                                  () => _showEditDialog(item),
                              'Edit',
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
                            ),
                          if (item.canApprove && item.canReject)
                            const SizedBox(width: 8),
                          if (item.canReject)
                            _iconActionBtn(
                              Icons.cancel_rounded,
                              _danger,
                                  () => _confirmReject([item.changeLogId]),
                              'Reject',
                            ),
                        ],
                      ),
                  ],
                ),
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

  // ── Return action shown on delivered items ────────────────────────────────────
  Widget _buildReturnAction(OrderItem item) {
    final alreadyRequested =
        item.isReturnRequested || _returnedBillIds.contains(item.billId);

    // Already returned: nothing to show here — the item's stage badge and the
    // "Returned" step in View Tracking already say so.
    if (alreadyRequested) return const SizedBox.shrink();

    return Tooltip(
      message: 'Return',
      child: GestureDetector(
        onTap: _isActing ? null : () => _confirmReturn(item),
        child: Opacity(
          opacity: _isActing ? 0.4 : 1.0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: _warning,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.assignment_return_rounded,
                  size: 15,
                  color: _white,
                ),
                const SizedBox(width: 6),
                const Text(
                  'Return',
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
      ),
    );
  }

  void _confirmReturn(OrderItem item) {
    String selectedReason = '';
    final otherReasonCtrl = TextEditingController();
    String? otherReasonError; // inline validation error for the 'Other' field

    // Returns an error message, or null when the custom reason is valid.
    String? validateOtherReason(String raw) {
      final v = raw.trim();
      if (v.isEmpty) return 'Please enter a reason';
      if (v.length < 5) return 'Reason must be at least 5 characters';
      if (!RegExp(r'[A-Za-z\u0B80-\u0BFF]').hasMatch(v)) {
        return 'Reason must contain letters, not just numbers or symbols';
      }
      return null;
    }

    const standardReasons = <Map<String, String>>[
      {
        'value': 'Product quality not as expected',
        'label': '⚠️ Product quality not as expected',
      },
      {'value': 'Damaged / spoiled product', 'label': '💔 Damaged / spoiled'},
      {'value': 'Wrong item delivered', 'label': '❌ Wrong item delivered'},
      {'value': 'Quantity mismatch', 'label': '⚖️ Quantity mismatch'},
      {
        'value': 'Customer requested return',
        'label': '🙅 Customer requested return',
      },
    ];

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setS) {
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 24,
                bottom: 24 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 440,
                  maxHeight: MediaQuery.of(ctx).size.height * 0.85,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            const SizedBox(width: 16),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _warning.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.assignment_return_rounded,
                                color: _warning,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Return Item',
                                style: TextStyle(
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
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.productName,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Bill ${item.billId}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _inkLight,
                                ),
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Select return reason',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ...standardReasons.map(
                                    (r) => RadioListTile<String>(
                                  title: Text(
                                    r['label']!,
                                    style: const TextStyle(fontSize: 15),
                                  ),
                                  value: r['value']!,
                                  groupValue: selectedReason,
                                  onChanged: (v) {
                                    setS(() {
                                      selectedReason = v!;
                                      otherReasonCtrl.clear();
                                      otherReasonError = null;
                                    });
                                  },
                                  activeColor: _warning,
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
                                onChanged:
                                    (v) => setS(() {
                                  selectedReason = v!;
                                  otherReasonError = null;
                                }),
                                activeColor: _warning,
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                              ),
                              if (selectedReason == 'Other') ...[
                                const SizedBox(height: 8),
                                TextField(
                                  controller: otherReasonCtrl,
                                  maxLines: 2,
                                  maxLength: 200,
                                  textCapitalization:
                                  TextCapitalization.sentences,
                                  onChanged: (_) {
                                    if (otherReasonError != null) {
                                      setS(() => otherReasonError = null);
                                    }
                                  },
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: _ink,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Enter reason…',
                                    errorText: otherReasonError,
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
                                        color: _warning,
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
                        const SizedBox(height: 20),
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
                                    var finalReason = selectedReason;
                                    if (selectedReason == 'Other') {
                                      final err = validateOtherReason(
                                        otherReasonCtrl.text,
                                      );
                                      if (err != null) {
                                        setS(() => otherReasonError = err);
                                        return;
                                      }
                                      finalReason = otherReasonCtrl.text.trim();
                                    } else if (selectedReason.isEmpty) {
                                      _showSnack(
                                        'Please select a reason',
                                        isError: true,
                                      );
                                      return;
                                    }
                                    Navigator.pop(ctx);
                                    _submitReturnRequest(item, finalReason);
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _warning,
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
                                    'Request Return',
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
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(otherReasonCtrl.dispose);
  }

  void _showTrackingSheet(OrderItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          // Cap the sheet height; the timeline scrolls inside instead of overflowing.
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetCtx).size.height * 0.88,
          ),
          decoration: const BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            16 + MediaQuery.of(sheetCtx).padding.bottom,
          ),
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
              // Timeline (scrolls when there are many steps)
              Flexible(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildItemTracking(item.tracking),
                  ),
                ),
              ),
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
          final formattedTimestamp = _fmtTrackingTimestamp(step.timestamp);
          // "Returned" is shown in amber so it stands apart from the green
          // happy-path stages above it.
          final activeColor = step.stage == 'Returned' ? _warning : _success;
          final dotColor = step.completed ? activeColor : _border;
          final lineColor =
          step.completed ? activeColor.withOpacity(0.4) : _border;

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
                          color: step.completed ? activeColor : _surface,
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
                            if (formattedTimestamp.isNotEmpty)
                              Text(
                                formattedTimestamp,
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
                                        ? ' (${_maskStaffId(step.actorId)})'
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
                        // Bill id — on the Billed and Returned stages
                        if (step.billId.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(
                                Icons.receipt_long_rounded,
                                size: 11,
                                color: _inkLight,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  'Bill ${step.billId}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _inkLight,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        // Return reason — Returned stage only
                        if (step.returnReason.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: Icon(
                                  Icons.info_outline_rounded,
                                  size: 11,
                                  color: _warning,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  'Reason: ${step.returnReason}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _warning,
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
        bool isCurrency = false,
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
        FittedBox(
          fit: BoxFit.scaleDown,
          child:
          isCurrency
              ? Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text: '₹ ',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF6B7280),
                  ),
                ),
                TextSpan(
                  text: value,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: valueColor,
                  ),
                ),
              ],
            ),
            maxLines: 1,
          )
              : Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
            maxLines: 1,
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
      message: tooltip,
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

  /// Formats a tracking-step timestamp for display, accepting either the
  /// "dd/MM/yyyy hh:mm:ss AM/PM" style (e.g. "21/09/2026 10:00:09 AM") or
  /// the "yyyy-MM-dd HH:mm:ss" style (e.g. "2026-09-09 10:56:39") that the
  /// tracking payload mixes across stages, and rendering both as a single
  /// consistent "23 Feb 2026, 12:34 pm" format. Unset/placeholder
  /// timestamps (blank, or "0000-00-00 00:00:00") return ''.
  String _fmtTrackingTimestamp(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    DateTime? dt;

    final slashMatch = RegExp(
      r'^(\d{1,2})/(\d{1,2})/(\d{4})\s+(\d{1,2}):(\d{2}):(\d{2})\s*(AM|PM)$',
      caseSensitive: false,
    ).firstMatch(trimmed);

    if (slashMatch != null) {
      // The backend sends day-first ("21/09/2026 10:00:09 AM"). Reading it
      // month-first turned "21/09/2026" into month 21, which Dart's DateTime
      // silently rolls over into Sep 2027 instead of throwing. Day-first is
      // the default; the two are only swapped when the second number can't be
      // a month (> 12) while the first can (a genuine month-first value).
      var day = int.parse(slashMatch.group(1)!);
      var month = int.parse(slashMatch.group(2)!);
      if (month > 12 && day <= 12) {
        final swap = day;
        day = month;
        month = swap;
      }
      final year = int.parse(slashMatch.group(3)!);
      var hour = int.parse(slashMatch.group(4)!);
      final minute = int.parse(slashMatch.group(5)!);
      final second = int.parse(slashMatch.group(6)!);
      final ampm = slashMatch.group(7)!.toUpperCase();
      if (ampm == 'PM' && hour != 12) hour += 12;
      if (ampm == 'AM' && hour == 12) hour = 0;
      final parsed = DateTime(year, month, day, hour, minute, second);
      // DateTime never throws on out-of-range parts — it rolls them over into
      // the next month/year. Reject anything that didn't come back as
      // entered rather than showing a wrong date.
      dt =
      (parsed.year == year && parsed.month == month && parsed.day == day)
          ? parsed
          : null;
    } else {
      dt =
          DateTime.tryParse(trimmed) ??
              DateTime.tryParse(trimmed.replaceFirst(' ', 'T'));
    }

    // Guards against "0000-00-00 00:00:00" placeholders and anything else
    // that didn't parse to a sensible date.
    if (dt == null || dt.year <= 1) return '';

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
    final day = dt.day.toString().padLeft(2, '0');
    final month = months[dt.month - 1];
    final year = dt.year.toString();

    var hour12 = dt.hour % 12;
    if (hour12 == 0) hour12 = 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final ampmLabel = dt.hour >= 12 ? 'pm' : 'am';

    return '$day $month $year, $hour12:$minute $ampmLabel';
  }

  /// Masks the first 4 characters of a staff/employee id for display in the
  /// tracking sheet, e.g. "EID_00065" → "****00065".
  String _maskStaffId(String id) {
    if (id.isEmpty) return id;
    if (id.length <= 4) return '*' * id.length;
    return '${'*' * 4}${id.substring(4)}';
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