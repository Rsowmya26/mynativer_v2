// lib/screens/DeliveryApproval/DeliveryApprovalScreen.dart
//
// Delivery Approval screen.
// UI/visual language mirrors ChangeLogApprovalScreen (Packing Approval),
// but data + actions are wired to the Delivery Approval API family:
//
//   LIST    → redir.request = "get_delivery_approval"
//             vcon: { change_log_date, page, per_page, search?, slot_id?,
//                      delivery_approval_status? }
//
//   APPROVE → redir.request = "delivery_approval"
//             vcon: { change_log_id, is_delivery_approved: "1",
//                      delivery_approved_by_id, delivery_approved_by_name,
//                      business_type }
//
//   CANCEL  → redir.request = "delivery_approval"
//             vcon: { change_log_id, is_delivery_approved: "0",
//                      canceled_by_role, canceled_by_id, canceled_by_name,
//                      cancel_reason, business_type }
//
//   business_type ('hyviun' | 'velon') comes from ApiService.getEmployeeProfile()['current_business_type']
//   and picks the brand of the delivery email the server sends the customer.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import '../Packing/PackingScreen.dart' show Slot;
import '../../shared/stage_orders_tab.dart';

// ─── Design tokens (matches ChangeLogApprovalScreen's blue palette) ───────
const Color _kBg = Color(0xFFF5F7FB);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kSubtextLighter = Color(0xFFB0B8C8);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kPrimary = Color(0xFF3B6FFF);
const Color _kPrimaryDeep = Color(0xFF6C4EFF);
const Color _kPrimarySoft = Color(0xFFEAEEFF);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kInfo = Color(0xFF6366F1);

// Display-only trim for the user id shown on the delivery approval card.
// Strips the first 5 characters for presentation; the underlying
// `group.userId` value used elsewhere (API calls, keys, etc.) is untouched.
String _displayUserId(String userId) {
  if (userId.length <= 5) return userId;
  return userId.substring(5);
}

// ─────────────────────────────────────────────────────────────────────────
// CURRENCY TEXT HELPER — identical to ChangeLogApprovalScreen's
// _currencyText: renders the ₹ symbol in a lighter grey with a space before
// the amount, while the amount keeps whatever color/weight the caller passes.
// ─────────────────────────────────────────────────────────────────────────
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
          style: valueStyle.copyWith(color: _kSubtextLighter),
        ),
        TextSpan(text: value, style: valueStyle),
      ],
    ),
    textAlign: textAlign,
    overflow: overflow,
  );
}

// Same Indian-comma currency formatting as ChangeLogApprovalScreen's
// _formatIndianCurrency, e.g. 1234.5 -> "₹ 1,234.50".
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

// Formats the API's "dd/MM/yyyy hh:mm:ss a" timestamp into
// "19 Sep 2026, 1:19 PM". Falls back to the raw text if it doesn't parse.
String _formatDdMmYyyy(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return trimmed;
  final match = RegExp(
    r'^(\d{1,2})/(\d{1,2})/(\d{4})\s+(\d{1,2}):(\d{2}):(\d{2})\s*(AM|PM)$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (match == null) return trimmed;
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
  final day = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final year = match.group(3)!;
  final hour = match.group(4)!;
  final minute = match.group(5)!;
  final ampm = match.group(7)!.toUpperCase();
  if (month < 1 || month > 12) return trimmed;
  return '$day ${months[month - 1]} $year, $hour:$minute $ampm';
}

// ─────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────

class DeliveryApprovalItem {
  final String changeLogId;
  final String userId;
  final String userName;
  final String productCategoryId;
  final String productCategoryName;
  final String productId;
  final String productName;
  final String unitId;
  final String unitName;
  final String qsProductId;
  final String qsProductName;
  final String qsQty;
  final String qsUnit;
  final String requestedQty;
  final String packedQty;
  final String qty;
  final String price;
  final String referralId;
  final String referralFrom;
  final String modifyDate;
  final String modifyNoon;
  final String slotId;
  final String slot;
  final String status;
  final String type;
  final String addedStaffId;
  final String addedStaffName;
  final String packedStaffId;
  final String packedStaffName;
  final String approvedStaffId;
  final String approvedStaffName;
  final String packedImageName;
  final String createdAt;
  final String packedAt;
  final String updatedAt;
  final String isApproved; // packing-stage approval (upstream)
  final String packed;
  final String source;
  final String guoruId;
  final String stockQty;
  final String deliveryClusterId;

  // Delivery-approval specific
  final String isDeliveryApproved; // "0" | "1"
  final String deliveryApprovedById;
  final String deliveryApprovedByName;
  final String deliveryApprovedAt;

  // Cancellation
  final String canceled; // "0" | "1"
  final String canceledByRole;
  final String canceledById;
  final String canceledByName;
  final String canceledAt;
  final String cancelReason;

  const DeliveryApprovalItem({
    required this.changeLogId,
    required this.userId,
    required this.userName,
    required this.productCategoryId,
    required this.productCategoryName,
    required this.productId,
    required this.productName,
    required this.unitId,
    required this.unitName,
    required this.qsProductId,
    required this.qsProductName,
    required this.qsQty,
    required this.qsUnit,
    required this.requestedQty,
    required this.packedQty,
    required this.qty,
    required this.price,
    required this.referralId,
    required this.referralFrom,
    required this.modifyDate,
    required this.modifyNoon,
    required this.slotId,
    required this.slot,
    required this.status,
    required this.type,
    required this.addedStaffId,
    required this.addedStaffName,
    required this.packedStaffId,
    required this.packedStaffName,
    required this.approvedStaffId,
    required this.approvedStaffName,
    required this.packedImageName,
    required this.createdAt,
    required this.packedAt,
    required this.updatedAt,
    required this.isApproved,
    required this.packed,
    required this.source,
    required this.guoruId,
    required this.stockQty,
    required this.deliveryClusterId,
    required this.isDeliveryApproved,
    required this.deliveryApprovedById,
    required this.deliveryApprovedByName,
    required this.deliveryApprovedAt,
    required this.canceled,
    required this.canceledByRole,
    required this.canceledById,
    required this.canceledByName,
    required this.canceledAt,
    required this.cancelReason,
  });

  factory DeliveryApprovalItem.fromJson(Map<String, dynamic> j) =>
      DeliveryApprovalItem(
        changeLogId: j['change_log_id']?.toString() ?? '',
        userId: j['user_id']?.toString() ?? '',
        userName: j['user_name']?.toString() ?? '',
        productCategoryId: j['product_category_id']?.toString() ?? '',
        productCategoryName: j['product_category_name']?.toString() ?? '',
        productId: j['product_id']?.toString() ?? '',
        productName: j['product_name']?.toString() ?? '',
        unitId: j['unit_id']?.toString() ?? '',
        unitName: j['unit_name']?.toString() ?? '',
        qsProductId: j['qs_product_id']?.toString() ?? '',
        qsProductName: j['qs_product_name']?.toString() ?? '',
        qsQty: j['qs_qty']?.toString() ?? '',
        qsUnit: j['qs_unit']?.toString() ?? '',
        requestedQty: j['requested_qty']?.toString() ?? '0',
        packedQty: j['packed_qty']?.toString() ?? '0',
        qty: j['qty']?.toString() ?? '0',
        price: (j['total_amount'] ?? j['price'])?.toString() ?? '0',
        referralId: j['referral_id']?.toString() ?? '',
        referralFrom: j['referral_from']?.toString() ?? '',
        modifyDate: j['modify_date']?.toString() ?? '',
        modifyNoon: j['modify_noon']?.toString() ?? '',
        slotId: j['slot_id']?.toString() ?? '',
        slot: j['slot']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
        type: j['type']?.toString() ?? '',
        addedStaffId: j['added_staff_id']?.toString() ?? '',
        addedStaffName: j['added_staff_name']?.toString() ?? '',
        packedStaffId: j['packed_staff_id']?.toString() ?? '',
        packedStaffName: j['packed_staff_name']?.toString() ?? '',
        approvedStaffId: j['approved_staff_id']?.toString() ?? '',
        approvedStaffName: j['approved_staff_name']?.toString() ?? '',
        packedImageName: j['packed_image_name']?.toString() ?? '',
        createdAt: j['created_at']?.toString() ?? '',
        packedAt: j['packed_at']?.toString() ?? '',
        updatedAt: j['updated_at']?.toString() ?? '',
        isApproved: j['is_approved']?.toString() ?? '0',
        packed: j['packed']?.toString() ?? '0',
        source: j['source']?.toString() ?? '',
        guoruId: j['guoru_id']?.toString() ?? '',
        stockQty: j['stock_qty']?.toString() ?? '',
        deliveryClusterId: j['delivery_cluster_id']?.toString() ?? '',
        isDeliveryApproved: j['is_delivery_approved']?.toString() ?? '0',
        deliveryApprovedById: j['delivery_approved_by_id']?.toString() ?? '',
        deliveryApprovedByName:
            j['delivery_approved_by_name']?.toString() ?? '',
        deliveryApprovedAt: j['delivery_approved_at']?.toString() ?? '',
        canceled: j['canceled']?.toString() ?? '0',
        canceledByRole: j['canceled_by_role']?.toString() ?? '',
        canceledById: j['canceled_by_id']?.toString() ?? '',
        canceledByName: j['canceled_by_name']?.toString() ?? '',
        canceledAt: j['canceled_at']?.toString() ?? '',
        cancelReason: j['cancel_reason']?.toString() ?? '',
      );

  // ── Qty / unit for display ────────────────────────────────────────────
  // Non Milk: packed_qty × qs_qty (same rule as ChangeLogApprovalScreen).
  //   e.g. packed 1.51 × qs_qty 1 = 1.51 Kg.
  // Before the item is packed (packed_qty = 0) it uses requested_qty × qs_qty
  // so the row never shows "0". When qs_qty isn't populated the factor is 1
  // and no unit is shown (the qty isn't in qs_unit terms, so a unit would
  // mislead).
  double get displayQty {
    final qs = double.tryParse(qsQty) ?? 0;
    final factor = qs > 0 ? qs : 1;
    final packed = double.tryParse(packedQty) ?? 0;
    final base =
        packed > 0
            ? packed
            : (double.tryParse(requestedQty.isNotEmpty ? requestedQty : qty) ??
                0);
    return base * factor;
  }

  String get displayUnit => (double.tryParse(qsQty) ?? 0) > 0 ? qsUnit : '';

  /// Qty rule: unit "Count" -> whole number (15 Count);
  /// any other unit -> rounded to 3 decimals (1.500 Kg, 0.251 Ltr);
  /// no unit -> 3 decimals with trailing zeros dropped (old behaviour).
  String get displayQtyLabel {
    final u = displayUnit.trim();
    if (u.toLowerCase() == 'count') {
      return '${displayQty.toStringAsFixed(0)} $u';
    }
    var n = displayQty.toStringAsFixed(3);
    if (u.isEmpty && n.contains('.')) {
      n = n.replaceFirst(RegExp(r'0+$'), '');
      n = n.replaceFirst(RegExp(r'\.$'), '');
    }
    return '$n $u'.trim();
  }
}

class DeliveryApprovalGroup {
  final String guoruId;
  final String userId;
  final String userName;
  final String modifyDate;
  final String modifyNoon;
  final String slotId;
  final String slot;
  final String source;
  final String addedStaffId;
  final String addedStaffName;
  final String deliveryClusterId;
  final bool eligibleForApproval;
  final int itemsCount;
  final List<DeliveryApprovalItem> items;

  // Order-level payment info (payment_status / partial payment amounts)
  final double? orderValue;
  final String paymentStatus; // 'paid' | 'partially_paid' | 'unpaid'
  final String paymentStatusLabel; // e.g. 'Partially Paid'
  final bool isPartialPayment;
  final double amountPaid;
  final double balanceAmount;

  const DeliveryApprovalGroup({
    required this.guoruId,
    required this.userId,
    required this.userName,
    required this.modifyDate,
    required this.modifyNoon,
    required this.slotId,
    required this.slot,
    required this.source,
    required this.addedStaffId,
    required this.addedStaffName,
    required this.deliveryClusterId,
    required this.eligibleForApproval,
    required this.itemsCount,
    required this.items,
    this.orderValue,
    this.paymentStatus = '',
    this.paymentStatusLabel = '',
    this.isPartialPayment = false,
    this.amountPaid = 0,
    this.balanceAmount = 0,
  });

  factory DeliveryApprovalGroup.fromJson(Map<String, dynamic> j) {
    final rawItems =
        (j['items'] as List? ?? []).whereType<Map<String, dynamic>>();
    return DeliveryApprovalGroup(
      guoruId: j['guoru_id']?.toString() ?? '',
      userId: j['user_id']?.toString() ?? '',
      userName: j['user_name']?.toString() ?? '',
      modifyDate: j['modify_date']?.toString() ?? '',
      modifyNoon: j['modify_noon']?.toString() ?? '',
      slotId: j['slot_id']?.toString() ?? '',
      slot: j['slot']?.toString() ?? '',
      source: j['source']?.toString() ?? '',
      addedStaffId: j['added_staff_id']?.toString() ?? '',
      addedStaffName: j['added_staff_name']?.toString() ?? '',
      deliveryClusterId: j['delivery_cluster_id']?.toString() ?? '',
      eligibleForApproval: j['eligible_for_approval'] == true,
      itemsCount:
          int.tryParse(j['items_count']?.toString() ?? '') ?? rawItems.length,
      items: rawItems.map((e) => DeliveryApprovalItem.fromJson(e)).toList(),
      orderValue: double.tryParse(j['order_value']?.toString() ?? ''),
      paymentStatus: j['payment_status']?.toString() ?? '',
      paymentStatusLabel: j['payment_status_label']?.toString() ?? '',
      isPartialPayment:
          j['is_partial_payment'] == true ||
          j['is_partial_payment']?.toString() == '1' ||
          j['is_partial_payment']?.toString().toLowerCase() == 'true',
      amountPaid: double.tryParse(j['amount_paid']?.toString() ?? '') ?? 0,
      balanceAmount:
          double.tryParse(j['balance_amount']?.toString() ?? '') ?? 0,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────

class DeliveryApprovalScreen extends StatefulWidget {
  const DeliveryApprovalScreen({super.key});

  @override
  State<DeliveryApprovalScreen> createState() => _DeliveryApprovalScreenState();
}

class _DeliveryApprovalScreenState extends State<DeliveryApprovalScreen>
    with PageAnalyticsMixin, SingleTickerProviderStateMixin {
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'DeliveryApproval';

  final _api = ApiService();

  // ── Tabs: Orders | Delivery Approved Orders ─────────────────────────────
  late final TabController _tabController;

  // Filters
  DateTime _selectedDate = DateTime.now();
  final _searchCtrl = TextEditingController();
  final _searchFocusNode = FocusNode();
  bool _searchExpanded = false;
  Timer? _searchDebounce;

  // Slots
  List<Slot> _slots = [];
  String _selectedSlotId = ''; // '' = All Slots
  bool _slotsLoading = false;

  // Quick filter: all | pending | approved
  String _approvalStatus = 'pending';

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 20;

  // State
  List<DeliveryApprovalGroup> _groups = [];
  bool _loading = false;
  bool _loaded = false;
  bool _refreshing = false;
  String? _error;

  final _scrollController = ScrollController();

  // Employee session
  String _employeeId = '';
  String _employeeName = '';

  // Per-row spinners
  String? _actingChangeLogId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      setState(() {}); // refresh app bar (pagination arrows only on Orders tab)
    });
    _loadEmployee();
    _loadSlots(); // auto-picks current slot, then loads the list
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    _tabController.dispose();
    _removeToast();
    super.dispose();
  }

  Future<void> _loadEmployee() async {
    final ctx = await _api.getAuthContext();
    _employeeId = ctx['employee_id'] ?? '';
    _employeeName = ctx['employee_name'] ?? '';
  }

  // ── Slots dropdown (mirrors PackingScreen) ────────────────────────────
  // Defaults to "All Slots" (no auto-pick of the current slot) so the list
  // opens showing every slot's pending orders, matching ChangeLogApprovalScreen.
  Future<void> _loadSlots() async {
    if (!mounted) return;
    setState(() => _slotsLoading = true);
    try {
      final data = await _api.callApi(
        requestTag: 'get_slots',
        vcon: const {},
        requireAuth: true,
      );
      final contentMap = data['content'] as Map<String, dynamic>? ?? {};
      final rawList =
          (contentMap['data'] as List? ?? []).whereType<Map<String, dynamic>>();
      final slots = rawList.map((j) => Slot.fromJson(j)).toList();
      if (mounted) {
        setState(() {
          _slots = slots;
          _slotsLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _slotsLoading = false);
    }
    _loadList();
  }

  String _resolveCurrentSlotId(List<Slot> slots) {
    if (slots.isEmpty) return '';
    final now = DateTime.now();
    final nowMinutes = now.hour * 60 + now.minute;

    for (final s in slots) {
      if (nowMinutes >= s.startMinutes && nowMinutes < s.endMinutes) {
        return s.slotId;
      }
    }
    Slot? mostRecentlyStarted;
    for (final s in slots) {
      if (s.startMinutes <= nowMinutes) {
        if (mostRecentlyStarted == null ||
            s.startMinutes > mostRecentlyStarted.startMinutes) {
          mostRecentlyStarted = s;
        }
      }
    }
    if (mostRecentlyStarted != null) return mostRecentlyStarted.slotId;

    final sorted = [...slots]
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    return sorted.first.slotId;
  }

  // ── API 1: get_delivery_approval (LIST) ────────────────────────────────
  Future<void> _loadList({int? page, bool silent = false}) async {
    final targetPage = page ?? _currentPage;
    if (silent) {
      setState(() {
        _refreshing = true;
        _currentPage = targetPage;
      });
    } else {
      setState(() {
        _loading = true;
        _error = null;
        _currentPage = targetPage;
      });
    }

    try {
      final vcon = <String, dynamic>{
        'change_log_date': _formatDate(_selectedDate),
        'page': targetPage,
        'per_page': _perPage,
      };
      if (_approvalStatus != 'all') {
        vcon['delivery_approval_status'] = _approvalStatus;
      }
      if (_selectedSlotId.isNotEmpty) vcon['slot_id'] = _selectedSlotId;
      final search = _searchCtrl.text.trim();
      if (search.isNotEmpty) vcon['search'] = search;

      final data = await _api.callApi(
        requestTag: 'get_delivery_approval',
        vcon: vcon,
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          if (!silent) {
            _error = content['message']?.toString() ?? 'Failed to load';
          }
          _loading = false;
          _refreshing = false;
        });
        return;
      }

      final pag = content['pagination'] as Map<String, dynamic>? ?? {};
      final totalPages =
          int.tryParse(pag['total_pages']?.toString() ?? '1') ?? 1;
      final totalRecords =
          int.tryParse(pag['total_records']?.toString() ?? '0') ?? 0;
      final currentPage =
          int.tryParse(pag['current_page']?.toString() ?? '1') ?? 1;

      final rawGroups =
          (content['change_log_list'] as List? ?? [])
              .whereType<Map<String, dynamic>>();

      setState(() {
        _groups =
            rawGroups.map((g) => DeliveryApprovalGroup.fromJson(g)).toList();
        _totalPages = totalPages;
        _totalRecords = totalRecords;
        _currentPage = currentPage;
        _loading = false;
        _refreshing = false;
        _loaded = true;
      });
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('no record') ||
          msg.contains('not found') ||
          msg.contains('no data') ||
          msg.contains('empty')) {
        setState(() {
          _groups = [];
          _totalPages = 1;
          _totalRecords = 0;
          _loading = false;
          _refreshing = false;
          _loaded = true;
        });
        return;
      }
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
        _refreshing = false;
      });
    }
  }

  // ── API 2: delivery_approval (APPROVE) ─────────────────────────────────
  // skipConfirm: true is used by the review sheet, which already shows the
  // full product (image, qty, unit, price) before the Approve button — no
  // need to stack a second confirmation dialog on top of it.
  // Returns true ONLY when the server approved the item, so the image viewer
  // can decide whether to show "Next" / close after the success toast.
  Future<bool> _approve(
    DeliveryApprovalItem item, {
    bool skipConfirm = false,
  }) async {
    if (!skipConfirm) {
      final confirm = await _showApproveConfirmDialog(item);
      if (!confirm) return false;
    }

    setState(() => _actingChangeLogId = item.changeLogId);
    try {
      final profile = await _api.getEmployeeProfile();
      final businessType = (profile['current_business_type'] ?? '').toString();
      final data = await _api.callApi(
        requestTag: 'delivery_approval',
        vcon: {
          'change_log_id': item.changeLogId,
          'is_delivery_approved': '1',
          'delivery_approved_by_id': _employeeId,
          'delivery_approved_by_name': _employeeName,
          'business_type': businessType,
        },
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      setState(() => _actingChangeLogId = null);

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Delivery approval failed',
          _kDanger,
        );
        return false;
      } else {
        _showSnack(
          content['message']?.toString() ?? 'Delivery Approved Successfully',
          _kSuccess,
        );
        _loadList(silent: true);
        return true;
      }
    } catch (e) {
      setState(() => _actingChangeLogId = null);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), _kDanger);
      return false;
    }
  }

  // ── API 2: delivery_approval (CANCEL) ──────────────────────────────────
  // Returns true only if the cancellation actually went through (role +
  // reason submitted and the API call succeeded) — false if the person
  // backed out of the reason dialog, or the call failed. The review sheet
  // uses this to decide whether to mark the item cancelled and advance.
  Future<bool> _cancel(DeliveryApprovalItem item) async {
    final result = await _showCancelDialog(item);
    if (result == null) return false;

    setState(() => _actingChangeLogId = item.changeLogId);
    try {
      final profile = await _api.getEmployeeProfile();
      final businessType = (profile['current_business_type'] ?? '').toString();
      final data = await _api.callApi(
        requestTag: 'delivery_approval',
        vcon: {
          'change_log_id': item.changeLogId,
          'is_delivery_approved': '0',
          'canceled_by_role': result.role,
          'canceled_by_id': _employeeId,
          'canceled_by_name': _employeeName,
          'cancel_reason': result.reason,
          'business_type': businessType,
        },
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      setState(() => _actingChangeLogId = null);

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Cancellation failed',
          _kDanger,
        );
        return false;
      } else {
        _showSnack(
          content['message']?.toString() ?? 'Delivery Cancelled Successfully',
          _kWarning,
        );
        _loadList(silent: true);
        return true;
      }
    } catch (e) {
      setState(() => _actingChangeLogId = null);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), _kDanger);
      return false;
    }
  }

  // ── Filter handlers ─────────────────────────────────────────────────────
  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      _currentPage = 1;
      _loadList();
    });
  }

  void _onApprovalStatusChange(String value) {
    if (_approvalStatus == value) return;
    HapticFeedback.selectionClick();
    setState(() {
      _approvalStatus = value;
      _currentPage = 1;
    });
    _loadList();
  }

  void _onSlotChange(String slotId) {
    if (_selectedSlotId == slotId) return;
    setState(() {
      _selectedSlotId = slotId;
      _currentPage = 1;
    });
    _loadList();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      _loadList(page: 1);
    }
  }

  // ── Prev/next-day arrows next to the date field ─────────────────────────
  void _shiftDate(int days) {
    final next = _selectedDate.add(Duration(days: days));
    if (next.isAfter(DateTime.now())) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedDate = next);
    _loadList(page: 1);
  }

  bool _isToday(DateTime d) {
    final now = DateTime.now();
    return d.year == now.year && d.month == now.month && d.day == now.day;
  }

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage) return;
    _loadList(page: page);
  }

  // ── Status helpers ──────────────────────────────────────────────────────
  String _statusText(DeliveryApprovalItem item) {
    if (item.canceled == '1') return 'Cancelled';
    if (item.isDeliveryApproved == '1') return 'Delivery Approved';
    return 'Pending';
  }

  Color _statusColor(DeliveryApprovalItem item) {
    if (item.canceled == '1') return _kDanger;
    if (item.isDeliveryApproved == '1') return _kSuccess;
    return _kWarning;
  }

  bool _isActionable(DeliveryApprovalItem item) =>
      item.canceled == '0' && item.isDeliveryApproved == '0';

  String get _selectedSlotLabel {
    if (_selectedSlotId.isEmpty) return 'All Slots';
    final match = _slots.where((s) => s.slotId == _selectedSlotId);
    return match.isNotEmpty ? match.first.slotName : 'All Slots';
  }

  String _formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _displayDate(DateTime d) {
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
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  // Toast is inserted into the ROOT overlay, so it renders in the middle of
  // the screen above any open modal (image viewer / dialog) and keeps showing
  // after that modal closes — same as the Change Log approver.
  OverlayEntry? _toastEntry;
  Timer? _toastTimer;

  void _showSnack(String msg, Color color) {
    if (!mounted) return;
    _removeToast();
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder:
          (ctx) =>
              _TopToast(message: msg, color: color, onDismiss: _removeToast),
    );
    _toastEntry = entry;
    overlay.insert(entry);
    _toastTimer = Timer(const Duration(seconds: 2), () {
      if (identical(_toastEntry, entry)) _removeToast();
    });
  }

  void _removeToast() {
    _toastTimer?.cancel();
    _toastTimer = null;
    _toastEntry?.remove();
    _toastEntry = null;
  }

  int get _totalItemCount => _groups.fold(0, (sum, g) => sum + g.items.length);

  // ─────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildOrdersTab(),
                  const StageOrdersTab(stageName: 'Delivery Approval'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Tab 1: Orders (existing delivery-approval workflow) ─────────────────
  Widget _buildOrdersTab() {
    return Column(
      children: [
        _buildFilterBar(),
        Expanded(child: _buildBody()),
        if (_loaded && _totalPages > 1) _buildPaginationFooter(),
      ],
    );
  }

  // ── Header: back arrow → gradient icon tile → title → actions, with the
  // tab bar underneath. Same layout as PreOrdersListScreen's shared AppBar
  // (and ChangeLogApprovalScreen / PackingScreen).
  Widget _buildAppBar() {
    final onOrdersTab = _tabController.index == 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: const BoxDecoration(
            color: _kWhite,
            border: Border(bottom: BorderSide(color: _kBorder)),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: _kInk,
                  size: 24,
                ),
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
                child: const Icon(
                  Icons.local_shipping_rounded,
                  size: 18,
                  color: _kWhite,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Delivery Approval',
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
              if (onOrdersTab) ...[
                const SizedBox(width: 8),
                if (_totalPages > 1) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32),
                    icon: Icon(
                      Icons.chevron_left_rounded,
                      size: 28,
                      color: _currentPage > 1 ? _kPrimary : _kSubtext,
                    ),
                    onPressed:
                        _currentPage > 1 && !_loading
                            ? () => _goToPage(_currentPage - 1)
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
                      size: 28,
                      color: _currentPage < _totalPages ? _kPrimary : _kSubtext,
                    ),
                    onPressed:
                        _currentPage < _totalPages && !_loading
                            ? () => _goToPage(_currentPage + 1)
                            : null,
                  ),
                ],
              ],
            ],
          ),
        ),
        Container(
          color: _kWhite,
          child: TabBar(
            controller: _tabController,
            labelColor: _kPrimary,
            unselectedLabelColor: _kSubtext,
            indicatorColor: _kPrimary,
            indicatorWeight: 2.5,
            labelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
            tabs: const [
              Tab(text: 'Orders'),
              Tab(text: 'Delivery Approved Orders'),
            ],
          ),
        ),
      ],
    );
  }

  // ── Filter bar: date + slot + search + status chips ────────────────────
  Widget _buildFilterBar() {
    const h = 40.0;
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              // Date field — arrows live inside the same bordered pill
              Expanded(
                flex: 6,
                child: Container(
                  height: h,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: _kBg,
                    border: Border.all(color: _kBorder),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => _shiftDate(-1),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            Icons.chevron_left_rounded,
                            size: 20,
                            color: _kPrimary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: _pickDate,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 13,
                                color: _kPrimary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  _displayDate(_selectedDate),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _kInk,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap:
                            _isToday(_selectedDate)
                                ? null
                                : () => _shiftDate(1),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color:
                                _isToday(_selectedDate) ? _kSubtext : _kPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Slot dropdown
              Expanded(
                flex: 5,
                child: SizedBox(
                  height: h,
                  child: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    onSelected: _onSlotChange,
                    itemBuilder: (_) {
                      return [
                        const PopupMenuItem(
                          value: '',
                          child: Text('All Slots'),
                        ),
                        ..._slots.map(
                          (s) => PopupMenuItem(
                            value: s.slotId,
                            child: Text(
                              s.slotName,
                              style: TextStyle(
                                fontWeight:
                                    _selectedSlotId == s.slotId
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                color:
                                    _selectedSlotId == s.slotId
                                        ? _kPrimary
                                        : _kInk,
                              ),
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
                          _slotsLoading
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
              const SizedBox(width: 8),
              // Search toggle icon — tap to expand/collapse the search field
              SizedBox(
                width: h,
                height: h,
                child: Material(
                  color: _searchExpanded ? _kPrimary.withOpacity(0.08) : _kBg,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _searchExpanded = !_searchExpanded);
                      if (_searchExpanded) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _searchFocusNode.requestFocus();
                        });
                      }
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: _searchExpanded ? _kPrimary : _kBorder,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        _searchExpanded
                            ? Icons.search_off_rounded
                            : Icons.search_rounded,
                        size: 18,
                        color: _searchExpanded ? _kPrimary : _kSubtext,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Search field (expands/collapses via the icon above)
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child:
                _searchExpanded
                    ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextField(
                        controller: _searchCtrl,
                        focusNode: _searchFocusNode,
                        onChanged: (v) {
                          setState(() {});
                          _onSearchChanged(v);
                        },
                        style: const TextStyle(fontSize: 13, color: _kInk),
                        decoration: InputDecoration(
                          hintText: 'Search by user name...',
                          hintStyle: const TextStyle(
                            fontSize: 13,
                            color: _kSubtext,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: _kSubtext,
                          ),
                          suffixIcon:
                              _searchCtrl.text.isNotEmpty
                                  ? GestureDetector(
                                    onTap: () {
                                      _searchCtrl.clear();
                                      setState(() {});
                                      _onSearchChanged('');
                                    },
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: _kSubtext,
                                    ),
                                  )
                                  : null,
                          filled: true,
                          fillColor: _kBg,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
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
                      ),
                    )
                    : const SizedBox(width: double.infinity, height: 0),
          ),
          const SizedBox(height: 8),
          // Status quick filter
          Row(
            children: [
              Expanded(
                child: _ApprovalStatusChip(
                  label: 'Total',
                  value: 'all',
                  selected: _approvalStatus == 'all',
                  onTap: _onApprovalStatusChange,
                  count:
                      _approvalStatus == 'all' && _loaded
                          ? _totalRecords
                          : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ApprovalStatusChip(
                  label: 'Pending',
                  value: 'pending',
                  selected: _approvalStatus == 'pending',
                  onTap: _onApprovalStatusChange,
                  color: _kWarning,
                  count:
                      _approvalStatus == 'pending' && _loaded
                          ? _totalRecords
                          : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ApprovalStatusChip(
                  label: 'Approved',
                  value: 'approved',
                  selected: _approvalStatus == 'approved',
                  onTap: _onApprovalStatusChange,
                  color: _kSuccess,
                  count:
                      _approvalStatus == 'approved' && _loaded
                          ? _totalRecords
                          : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Body ─────────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (!_loaded && !_loading && _error == null) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_loading && !_loaded) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_error != null && !_loaded) {
      return _buildErrorState();
    }
    if (_groups.isEmpty) {
      return _buildEmptyState();
    }

    return Stack(
      children: [
        RefreshIndicator(
          color: _kPrimary,
          onRefresh: () => _loadList(silent: true),
          child: ListView.separated(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            itemCount: _groups.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder:
                (_, i) => _GroupCard(
                  group: _groups[i],
                  serialNo: (_currentPage - 1) * _perPage + i + 1,
                  isActionable: _isActionable,
                  statusText: _statusText,
                  statusColor: _statusColor,
                  onApprove: _approve,
                  onCancel: _cancel,
                ),
          ),
        ),
        if (_refreshing)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              color: _kPrimary,
              backgroundColor: Colors.transparent,
              minHeight: 2,
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyState() => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.local_shipping_outlined, size: 48, color: _kSubtext),
        const SizedBox(height: 12),
        Text(
          _approvalStatus == 'pending'
              ? 'No orders pending delivery approval'
              : _approvalStatus == 'approved'
              ? 'No delivery-approved orders'
              : 'No delivery approval records',
          style: const TextStyle(
            fontSize: 14,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );

  Widget _buildErrorState() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline_rounded, size: 44, color: _kDanger),
          const SizedBox(height: 12),
          Text(
            _error ?? 'Something went wrong',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: _kSubtext),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => _loadList(),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kPrimary,
              foregroundColor: _kWhite,
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    ),
  );

  // ── Pagination footer ───────────────────────────────────────────────
  Widget _buildPaginationFooter() {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _kBorder)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '$_totalRecords orders • Page $_currentPage of $_totalPages',
            style: const TextStyle(
              fontSize: 12,
              color: _kSubtext,
              fontWeight: FontWeight.w600,
            ),
          ),
          Row(
            children: [
              _PageBtn(
                icon: Icons.chevron_left_rounded,
                enabled: _currentPage > 1,
                onTap: () => _goToPage(_currentPage - 1),
              ),
              const SizedBox(width: 8),
              _PageBtn(
                icon: Icons.chevron_right_rounded,
                enabled: _currentPage < _totalPages,
                onTap: () => _goToPage(_currentPage + 1),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Approve confirmation dialog ─────────────────────────────────────
  Future<bool> _showApproveConfirmDialog(DeliveryApprovalItem item) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder:
          (dlgCtx) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            backgroundColor: _kWhite,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: _kSuccess.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Center(
                          child: Text('🚚', style: TextStyle(fontSize: 22)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Confirm Delivery Approval',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _kSubtext,
                              ),
                            ),
                            Text(
                              item.productName,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _kInk,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Are you sure you want to mark this item as delivered / approved for delivery?',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _kInk,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Divider(color: _kBorder, height: 1),
                  const SizedBox(height: 14),
                  _kv('Customer', item.userName),
                  _kv('Quantity', item.displayQtyLabel),
                  _kv(
                    'Price',
                    _formatIndianCurrency(double.tryParse(item.price) ?? 0),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(dlgCtx, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _kSubtext,
                            side: const BorderSide(color: _kBorder),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(dlgCtx, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kSuccess,
                            foregroundColor: _kWhite,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'Approve',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
    return result ?? false;
  }

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(
          width: 80,
          child: Text(
            k,
            style: const TextStyle(fontSize: 12, color: _kSubtext),
          ),
        ),
        Expanded(
          child: Text(
            v,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
        ),
      ],
    ),
  );

  // ── Cancel reason validation ─────────────────────────────────────────
  // Rules:
  //  • required, at least 5 characters (after trimming)
  //  • not purely numbers            e.g. "12345"      → rejected
  //  • not purely special characters e.g. "@#\$%^&"    → rejected
  //  • mixed content is fine         e.g. "Item damaged", "Order #123"
  // Returns an error message, or null when the reason is valid.
  String? _validateCancelReason(String reason) {
    final text = reason.trim();
    if (text.isEmpty) return 'Please enter a reason';
    if (text.length < 5) return 'Reason must be at least 5 characters';
    // Must contain at least one letter (any language, e.g. Tamil/English),
    // which rules out pure numbers, pure special chars, and digits+symbols only.
    final hasLetter = RegExp(r'\p{L}', unicode: true).hasMatch(text);
    if (!hasLetter) {
      if (RegExp(r'^[0-9\s]+$').hasMatch(text)) {
        return 'Reason cannot contain only numbers';
      }
      if (RegExp(r'^[^\p{L}0-9]+$', unicode: true).hasMatch(text)) {
        return 'Reason cannot contain only special characters';
      }
      return 'Reason must include some letters';
    }
    return null;
  }

  // ── Cancel dialog: reason only (role defaults to 'Staff') ────────────
  Future<_CancelResult?> _showCancelDialog(DeliveryApprovalItem item) async {
    final reasonCtrl = TextEditingController();
    String? errorMsg;

    final result = await showDialog<_CancelResult>(
      context: context,
      barrierDismissible: false,
      builder: (dlgCtx) {
        return StatefulBuilder(
          builder: (dlgCtx, setDlgState) {
            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              backgroundColor: _kWhite,
              insetPadding: const EdgeInsets.symmetric(horizontal: 24),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: _kDanger.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Center(
                            child: Text('✖️', style: TextStyle(fontSize: 20)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Cancel Delivery',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _kSubtext,
                                ),
                              ),
                              Text(
                                item.productName,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: _kInk,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Reason for cancellation',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _kInk,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: reasonCtrl,
                      maxLines: 3,
                      style: const TextStyle(fontSize: 13),
                      onChanged: (_) {
                        // Clear the old error as soon as the person edits.
                        if (errorMsg != null) {
                          setDlgState(() => errorMsg = null);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'e.g. Customer not available at address',
                        hintStyle: const TextStyle(fontSize: 12),
                        filled: true,
                        fillColor: _kBg,
                        contentPadding: const EdgeInsets.all(10),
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
                            color: _kDanger,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        errorMsg!,
                        style: const TextStyle(fontSize: 11, color: _kDanger),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(dlgCtx),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _kSubtext,
                              side: const BorderSide(color: _kBorder),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text('Back'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              final reason = reasonCtrl.text.trim();
                              final validationError = _validateCancelReason(
                                reason,
                              );
                              if (validationError != null) {
                                setDlgState(() => errorMsg = validationError);
                                return;
                              }
                              Navigator.pop(
                                dlgCtx,
                                _CancelResult(reason: reason),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _kDanger,
                              foregroundColor: _kWhite,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text(
                              'Confirm Cancel',
                              style: TextStyle(fontWeight: FontWeight.w700),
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
        );
      },
    );
    return result;
  }
}

class _CancelResult {
  final String role;
  final String reason;
  const _CancelResult({this.role = 'Staff', required this.reason});
}

// ─────────────────────────────────────────────────────────────────────────
// GROUP CARD (one order / guoru_id) — order_return / Grocery-tab style:
// compact header + collapsed item rows + footer. The whole card opens a
// swipeable review sheet (image, qty, unit, price, Approve/Cancel) — no
// inline image or action buttons live on the card itself.
// ─────────────────────────────────────────────────────────────────────────

class _GroupCard extends StatelessWidget {
  final DeliveryApprovalGroup group;
  final int serialNo;
  final bool Function(DeliveryApprovalItem) isActionable;
  final String Function(DeliveryApprovalItem) statusText;
  final Color Function(DeliveryApprovalItem) statusColor;
  final Future<bool> Function(DeliveryApprovalItem, {bool skipConfirm})
  onApprove;
  final Future<bool> Function(DeliveryApprovalItem) onCancel;

  const _GroupCard({
    required this.group,
    required this.serialNo,
    required this.isActionable,
    required this.statusText,
    required this.statusColor,
    required this.onApprove,
    required this.onCancel,
  });

  // Aggregate status pill for the whole group.
  String get _groupStatusLabel {
    if (group.items.every((it) => it.canceled == '1')) return 'Cancelled';
    if (group.items.every((it) => it.isDeliveryApproved == '1')) {
      return 'Approved';
    }
    if (group.items.any(isActionable)) return 'Pending';
    return 'Review';
  }

  Color get _groupStatusColor {
    switch (_groupStatusLabel) {
      case 'Cancelled':
        return _kDanger;
      case 'Approved':
        return _kSuccess;
      case 'Pending':
        return _kWarning;
      default:
        return _kInfo;
    }
  }

  // Corner badge showing the item count — matches ChangeLogApprovalScreen's
  // _GroupCard._groupItemsBadge exactly (icon + soft-accent pill).
  Widget get _groupItemsBadge {
    final n = group.items.length;
    final label = n == 1 ? '1 item' : '$n items';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: _kPrimarySoft,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.inventory_2_outlined, size: 13, color: _kPrimary),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: _kPrimary,
            ),
          ),
        ],
      ),
    );
  }

  double get _groupTotal => group.items.fold<double>(
    0,
    (sum, it) => sum + (double.tryParse(it.price) ?? 0),
  );

  String get _groupCreatedAt =>
      group.items.isNotEmpty ? group.items.first.createdAt : '';

  // Paid / Partially Paid / Unpaid chip — same as ChangeLogApprovalScreen.
  // Hidden when the order carries no payment info.
  Widget _paymentChip(BuildContext context) {
    final ps = group.paymentStatus.toLowerCase();
    final isPaid = ps == 'paid';
    final isPartial =
        !isPaid && (ps == 'partially_paid' || group.isPartialPayment);
    final label =
        isPaid
            ? 'Paid'
            : isPartial
            ? (group.paymentStatusLabel.isNotEmpty
                ? group.paymentStatusLabel
                : 'Partially Paid')
            : 'Unpaid';
    final color = isPaid ? _kPrimary : (isPartial ? _kWarning : _kDanger);
    final bg = isPaid ? _kPrimarySoft : color.withOpacity(0.1);
    // Popup depends ONLY on the partial flag — works even when the order is
    // now fully "Paid" but was paid in parts.
    final showPartialInfo = group.isPartialPayment || ps == 'partially_paid';

    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: showPartialInfo ? () => _showPartialPaymentPopup(context) : null,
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
            if (showPartialInfo) ...[
              const SizedBox(width: 3),
              Icon(Icons.info_outline_rounded, size: 12, color: color),
            ],
          ],
        ),
      ),
    );
  }

  // ── Partial payment popup: order value / amount paid / balance ─────────
  void _showPartialPaymentPopup(BuildContext context) {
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
                color: _kSubtext,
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
            backgroundColor: _kWhite,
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
                            'Partial Payment',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: _kInk,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.pop(ctx),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: _kSubtext,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    row('Order value', group.orderValue ?? _groupTotal, _kInk),
                    row('Amount paid', group.amountPaid, _kSuccess),
                    const Divider(height: 14, color: _kBorder),
                    row(
                      'Balance',
                      group.balanceAmount,
                      group.balanceAmount > 0 ? _kDanger : _kSuccess,
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _kWhite,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openSheet(context, initialIndex: 0),
        child: Container(
          decoration: BoxDecoration(
            color: _kWhite,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _kBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header: serial avatar, then a 2-row column — row 1 is
              // name + status pill + items badge, row 2 is userId • guoruId.
              // Exact structure/order as ChangeLogApprovalScreen's grocery
              // card header.
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_kPrimary, _kPrimaryDeep],
                        ),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Center(
                        child: Text(
                          '$serialNo',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: _kWhite,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  group.userName.isNotEmpty
                                      ? group.userName
                                      : '—',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: _kInk,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _groupStatusLabel,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: _groupStatusColor,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    _groupStatusLabel == 'Cancelled'
                                        ? Icons.cancel_rounded
                                        : _groupStatusLabel == 'Approved'
                                        ? Icons.task_alt_rounded
                                        : _groupStatusLabel == 'Pending'
                                        ? Icons.hourglass_empty_rounded
                                        : Icons.info_outline_rounded,
                                    size: 15,
                                    color: _groupStatusColor,
                                  ),
                                ],
                              ),
                              const SizedBox(width: 8),
                              _groupItemsBadge,
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text:
                                            group.userId.isNotEmpty
                                                ? _displayUserId(group.userId)
                                                : '—',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: _kSubtext,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      if (group.guoruId.isNotEmpty) ...[
                                        const TextSpan(
                                          text: '  •  ',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: _kSubtextLighter,
                                          ),
                                        ),
                                        TextSpan(
                                          text: group.guoruId,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: _kSubtext,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.visible,
                                ),
                              ),
                            ],
                          ),
                          if (!group.eligibleForApproval) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: const [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 13,
                                  color: _kWarning,
                                ),
                                SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'Not yet eligible for delivery approval',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: _kWarning,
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
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Divider(height: 1, color: _kBorder),
              ),
              // ── Items — compact rows (whole card opens the review sheet) ──
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                child: _DeliveryItemsList(
                  items: group.items,
                  statusText: statusText,
                  statusColor: statusColor,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Divider(height: 1, color: _kBorder),
              ),
              // ── Footer: timestamp, group total — exact structure as
              // ChangeLogApprovalScreen's footer row.
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Row(
                  children: [
                    if (group.paymentStatus.isNotEmpty ||
                        group.isPartialPayment) ...[
                      _paymentChip(context),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child:
                          _groupCreatedAt.isEmpty
                              ? const SizedBox.shrink()
                              : Row(
                                children: [
                                  const Icon(
                                    Icons.schedule_rounded,
                                    size: 13,
                                    color: _kSubtext,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      _formatDdMmYyyy(_groupCreatedAt),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: _kSubtext,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Total',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _kSubtext,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _currencyText(
                      _formatIndianCurrency(_groupTotal),
                      const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: _kPrimary,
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

  // Matches ChangeLogApprovalScreen's _GroupCard._openProductsSheet: the
  // "Combo" parent line (as opposed to its "Combo_Product" sub-items) never
  // needs its own photo/approval step, so it's left out of the image viewer
  // entirely — it still shows normally in the card's item list.
  void _openSheet(BuildContext context, {required int initialIndex}) {
    HapticFeedback.lightImpact();
    final sheetItems =
        group.items.where((it) => it.type.toLowerCase() != 'combo').toList();
    _openDeliveryProductsSheet(
      context,
      items: sheetItems.isNotEmpty ? sheetItems : group.items,
      initialIndex: initialIndex,
      groupEligible: group.eligibleForApproval,
      isActionable: isActionable,
      statusText: statusText,
      statusColor: statusColor,
      onApprove: onApprove,
      onCancel: onCancel,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// DELIVERY ITEMS LIST — collapsed to 2 rows + "N more" toggle, mirrors the
// Grocery tab's compact item list (qty chip, product name, status dot, price).
// ─────────────────────────────────────────────────────────────────────────

class _DeliveryItemsList extends StatefulWidget {
  final List<DeliveryApprovalItem> items;
  final String Function(DeliveryApprovalItem) statusText;
  final Color Function(DeliveryApprovalItem) statusColor;

  const _DeliveryItemsList({
    required this.items,
    required this.statusText,
    required this.statusColor,
  });

  @override
  State<_DeliveryItemsList> createState() => _DeliveryItemsListState();
}

class _DeliveryItemsListState extends State<_DeliveryItemsList> {
  static const int _collapsedCount = 2;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final hasMore = items.length > _collapsedCount;
    final visibleCount = _expanded || !hasMore ? items.length : _collapsedCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < visibleCount; i++) _itemRow(context, i),
        if (hasMore)
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _expanded
                        ? 'Show less'
                        : '+${items.length - _collapsedCount} more',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _kPrimary,
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: _kPrimary,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // Exact row layout as ChangeLogApprovalScreen's _GroceryItemsList._itemRow:
  // product name (truncates, no category), qty + unit as plain grey text,
  // then the ₹ price right-aligned in a fixed-width column.
  Widget _itemRow(BuildContext context, int index) {
    final item = widget.items[index];
    // qs_qty + qs_unit (falls back to qty) — same as ChangeLog's item row.
    final qtyLabel = item.displayQtyLabel;
    final priceVal = double.tryParse(item.price) ?? 0;
    final clr = widget.statusColor(item);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Product name — truncates so qty and total stay visible/aligned.
          Expanded(
            child: Text(
              item.productName.isNotEmpty ? item.productName : '—',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _kInk,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          // Qty + unit — grey, between the name and the total.
          Text(
            qtyLabel,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _kSubtext,
            ),
            maxLines: 1,
          ),
          const SizedBox(width: 8),
          Container(
            margin: const EdgeInsets.only(right: 2),
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: clr, shape: BoxShape.circle),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 62),
            child: _currencyText(
              _formatIndianCurrency(priceVal),
              const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _kInk,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// DELIVERY PRODUCTS SHEET — opened by tapping a group card. One swipeable
// page per item: tall image → product name → Qty / Unit / Price → pinned
// Cancel + Approve buttons. This is the only place the actions live; the
// card itself carries no image or buttons.
// ─────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────
// DELIVERY IMAGE VIEWER — full-screen, swipeable image viewer opened by
// tapping a group card. Mirrors ChangeLogApprovalScreen's
// _GroceryImageViewerPage exactly: one zoomable image per page, a details
// overlay near the bottom, and the action button(s) pinned at the very
// bottom. The one deliberate difference from ChangeLog's grocery viewer is
// that delivery approval also needs a Cancel action (with a reason), so
// both buttons live on every page here instead of just Approve.
// ─────────────────────────────────────────────────────────────────────────

void _openDeliveryProductsSheet(
  BuildContext context, {
  required List<DeliveryApprovalItem> items,
  required int initialIndex,
  required bool groupEligible,
  required bool Function(DeliveryApprovalItem) isActionable,
  required String Function(DeliveryApprovalItem) statusText,
  required Color Function(DeliveryApprovalItem) statusColor,
  required Future<bool> Function(DeliveryApprovalItem, {bool skipConfirm})
  onApprove,
  required Future<bool> Function(DeliveryApprovalItem) onCancel,
}) {
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder:
          (_) => _DeliveryImageViewerPage(
            items: items,
            initialIndex: initialIndex,
            groupEligible: groupEligible,
            isActionable: isActionable,
            statusText: statusText,
            statusColor: statusColor,
            onApprove: onApprove,
            onCancel: onCancel,
          ),
    ),
  );
}

class _DeliveryImageViewerPage extends StatefulWidget {
  final List<DeliveryApprovalItem> items;
  final int initialIndex;
  final bool groupEligible;
  final bool Function(DeliveryApprovalItem) isActionable;
  final String Function(DeliveryApprovalItem) statusText;
  final Color Function(DeliveryApprovalItem) statusColor;
  final Future<bool> Function(DeliveryApprovalItem, {bool skipConfirm})
  onApprove;
  final Future<bool> Function(DeliveryApprovalItem) onCancel;

  const _DeliveryImageViewerPage({
    required this.items,
    required this.initialIndex,
    required this.groupEligible,
    required this.isActionable,
    required this.statusText,
    required this.statusColor,
    required this.onApprove,
    required this.onCancel,
  });

  @override
  State<_DeliveryImageViewerPage> createState() =>
      _DeliveryImageViewerPageState();
}

class _DeliveryImageViewerPageState extends State<_DeliveryImageViewerPage> {
  late final PageController _pageController;
  late int _index;
  // Which changeLogId is currently mid-action — only that page's buttons spin.
  String? _actingId;
  // Locally-tracked outcomes — widget.items is a snapshot taken when the
  // viewer opened, so an item's approved/cancelled flags never update on
  // their own after a successful call. We track results here so the UI
  // (and the advance/close logic below) reflects what happened during this
  // viewer's lifetime without waiting on the parent list to reload.
  final Map<String, String> _localOutcome = {}; // id -> 'approved'|'cancelled'

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.items.length - 1);
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  bool _isHandled(DeliveryApprovalItem item) =>
      !widget.isActionable(item) || _localOutcome.containsKey(item.changeLogId);

  String? _outcomeFor(DeliveryApprovalItem item) {
    if (_localOutcome.containsKey(item.changeLogId)) {
      return _localOutcome[item.changeLogId];
    }
    if (item.isDeliveryApproved == '1') return 'approved';
    if (item.canceled == '1') return 'cancelled';
    return null;
  }

  bool _canActOn(DeliveryApprovalItem item) =>
      widget.groupEligible && !_isHandled(item) && _actingId == null;

  Future<void> _handleApprove(DeliveryApprovalItem item) async {
    if (_actingId != null) return;
    setState(() => _actingId = item.changeLogId);
    try {
      // Viewer already shows full product details — approve directly, no
      // second confirmation dialog.
      final ok = await widget.onApprove(item, skipConfirm: true);
      if (!mounted || !ok) return; // failed → stay as-is, error toast shown
      setState(() => _localOutcome[item.changeLogId] = 'approved');
      _afterActionNextOrClose();
    } finally {
      if (mounted) setState(() => _actingId = null);
    }
  }

  Future<void> _handleCancel(DeliveryApprovalItem item) async {
    if (_actingId != null) return;
    setState(() => _actingId = item.changeLogId);
    try {
      // Cancellation needs a role + reason, so this still opens its own
      // small dialog — that's unavoidable input, not a redundant confirm.
      // Only advance/mark handled if the person actually went through with
      // it (didn't tap "Back", and the API call succeeded).
      final didCancel = await widget.onCancel(item);
      if (!mounted || !didCancel) return;
      setState(() => _localOutcome[item.changeLogId] = 'cancelled');
      _afterActionNextOrClose();
    } finally {
      if (mounted) setState(() => _actingId = null);
    }
  }

  /// Index of the next product (forward first, then wrapping) that can still
  /// be approved/cancelled. -1 when there is none.
  int _nextPendingIndex() {
    if (!widget.groupEligible) return -1;
    final items = widget.items;
    for (int i = _index + 1; i < items.length; i++) {
      if (!_isHandled(items[i])) return i;
    }
    for (int i = 0; i < _index; i++) {
      if (!_isHandled(items[i])) return i;
    }
    return -1;
  }

  /// After a successful approve/cancel (the toast is already showing in the
  /// middle of the screen):
  ///  • nothing left to action → close the popup
  ///  • more products waiting  → keep it open; the Approve/Cancel spot
  ///                             becomes a "Next" button
  void _afterActionNextOrClose() {
    if (_nextPendingIndex() < 0 && mounted) {
      Navigator.pop(context);
    }
  }

  void _goTo(int i) {
    if (i < 0 || i >= widget.items.length) return;
    _pageController.animateToPage(
      i,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Widget _navArrow({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(enabled ? 0.55 : 0.25),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withOpacity(enabled ? 0.25 : 0.1),
            width: 1,
          ),
        ),
        child: Icon(
          icon,
          color: enabled ? _kWhite : _kWhite.withOpacity(0.35),
          size: 22,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final current = items[_index];
    final outcome = _outcomeFor(current);
    final acting = _actingId == current.changeLogId;
    final canAct = _canActOn(current);
    final nextIdx = _nextPendingIndex();
    // qs_qty + qs_unit (falls back to qty) — same as ChangeLog's viewer.
    final qtyLabel = current.displayQtyLabel;
    final priceVal = double.tryParse(current.price) ?? 0;
    final statusLabel = widget.statusText(current);
    final statusClr = widget.statusColor(current);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            PageView.builder(
              controller: _pageController,
              itemCount: items.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) {
                final it = items[i];
                return it.packedImageName.isNotEmpty
                    ? InteractiveViewer(
                      child: Center(
                        child: _DeliveryImage(
                          imageName: it.packedImageName,
                          width: double.infinity,
                          height: double.infinity,
                          fit: BoxFit.contain,
                        ),
                      ),
                    )
                    : const Center(
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        size: 48,
                        color: _kSubtextLighter,
                      ),
                    );
              },
            ),

            if (items.length > 1) ...[
              // Prev / next chevrons — vertically centered on each side.
              Positioned(
                left: 12,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _navArrow(
                    icon: Icons.chevron_left_rounded,
                    enabled: _index > 0,
                    onTap: () => _goTo(_index - 1),
                  ),
                ),
              ),
              Positioned(
                right: 12,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _navArrow(
                    icon: Icons.chevron_right_rounded,
                    enabled: _index < items.length - 1,
                    onTap: () => _goTo(_index + 1),
                  ),
                ),
              ),
            ],

            // Top header: product name pill & close button
            Positioned(
              top: 12,
              left: 10,
              right: 10,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.image_rounded,
                            size: 14,
                            color: _kWhite,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              items.length > 1
                                  ? '${current.productName}  •  ${_index + 1}/${items.length}'
                                  : current.productName,
                              style: const TextStyle(
                                color: _kWhite,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: _kWhite,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Product details overlay on the image — mirrors ChangeLog's
            // panel, positioned just above the action button(s).
            Positioned(
              left: 16,
              right: 16,
              bottom: outcome == null ? 90 : 84,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.75),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.local_shipping_rounded,
                          size: 15,
                          color: _kPrimary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            current.productCategoryName.isNotEmpty
                                ? '${current.productName} (${current.productCategoryName})'
                                : current.productName,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        _currencyText(
                          _formatIndianCurrency(priceVal),
                          const TextStyle(
                            color: _kPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          'Qty: $qtyLabel',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusClr,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    if (outcome == 'cancelled' &&
                        current.cancelReason.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Cancel reason: ${current.cancelReason}',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ] else if (outcome == 'approved' &&
                        current.deliveryApprovedByName.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Delivery approved by ${current.deliveryApprovedByName}',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                        ),
                      ),
                    ] else if (!widget.groupEligible) ...[
                      const SizedBox(height: 4),
                      const Text(
                        'Not yet eligible for delivery approval',
                        style: TextStyle(color: Colors.white54, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ── Action button(s) — shown on EVERY page/image, since each
            // image here is its own actionable product. Delivery needs both
            // Cancel and Approve (unlike ChangeLog's grocery tab, which only
            // has Approve), so both live here when the item is still open.
            Positioned(
              left: 16,
              right: 16,
              bottom: 20,
              child:
                  (outcome != null && nextIdx >= 0)
                      // Approved/cancelled here, but more products are waiting
                      // → Next (same look/spot as the Change Log approver).
                      ? ElevatedButton(
                        onPressed: () => _goTo(nextIdx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kPrimary,
                          elevation: 3,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Next',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _kWhite,
                              ),
                            ),
                            SizedBox(width: 6),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                              color: _kWhite,
                            ),
                          ],
                        ),
                      )
                      : outcome == 'approved'
                      ? ElevatedButton.icon(
                        onPressed: null,
                        icon: const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: _kWhite,
                        ),
                        label: const Text(
                          'Delivery Approved',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _kWhite,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          disabledBackgroundColor: _kSuccess.withOpacity(0.45),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      )
                      : outcome == 'cancelled'
                      ? ElevatedButton.icon(
                        onPressed: null,
                        icon: const Icon(
                          Icons.cancel_rounded,
                          size: 18,
                          color: _kWhite,
                        ),
                        label: const Text(
                          'Cancelled',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _kWhite,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          disabledBackgroundColor: _kDanger.withOpacity(0.45),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      )
                      : Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed:
                                  canAct ? () => _handleCancel(current) : null,
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _kDanger,
                              ),
                              label: const Text(
                                'Cancel',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _kDanger,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.black54,
                                side: BorderSide(
                                  color: canAct ? _kDanger : Colors.white24,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed:
                                  canAct ? () => _handleApprove(current) : null,
                              icon:
                                  acting
                                      ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: _kWhite,
                                        ),
                                      )
                                      : const Icon(
                                        Icons.check_rounded,
                                        size: 18,
                                        color: _kWhite,
                                      ),
                              label: Text(
                                acting ? 'Please wait' : 'Approve',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _kWhite,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _kSuccess,
                                disabledBackgroundColor: _kSubtext,
                                elevation: 3,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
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

// Reusable column widget for the Qty / Unit / Price row in the review sheet.
class _DetailCol extends StatelessWidget {
  final String label;
  final String value;
  // Optional override for the value row — used to render currency with the
  // grey-₹-symbol-plus-space treatment instead of plain text.
  final Widget? valueWidget;
  const _DetailCol({
    required this.label,
    required this.value,
    this.valueWidget,
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: _kSubtext,
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 3),
      valueWidget ??
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
            textAlign: TextAlign.center,
          ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────
// STATUS QUICK-FILTER CHIP
// ─────────────────────────────────────────────────────────────────────────

// ── Summary/status filter chip — matches ChangeLogApprovalScreen's
// _ApprovalStatusChip exactly (colourful counter cards that double as tab
// filters).
class _ApprovalStatusChip extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final bool selected;
  final ValueChanged<String> onTap;
  final Color color;
  final int? count;

  const _ApprovalStatusChip({
    required this.label,
    required this.value,
    this.icon,
    required this.selected,
    required this.onTap,
    this.color = _kPrimary,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onTap(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.10) : _kBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color : _kBorder,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: selected ? color : _kSubtext),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? color : _kInk,
                ),
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              _CountBadge(count!, color: color, dim: !selected),
            ],
          ],
        ),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final int count;
  final Color color;
  final bool dim;
  const _CountBadge(this.count, {this.color = _kPrimary, this.dim = false});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: dim ? _kSubtextLighter.withOpacity(0.5) : color,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      '$count',
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: _kWhite,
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
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: enabled ? _kPrimary : _kBorder,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 18, color: enabled ? _kWhite : _kSubtext),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// DELIVERY IMAGE  (mirrors PackingScreen._PackingImage)
// ─────────────────────────────────────────────────────────────────────────

class _DeliveryImage extends StatefulWidget {
  final String imageName;
  final double width;
  final double height;
  final BoxFit fit;

  const _DeliveryImage({
    required this.imageName,
    required this.width,
    required this.height,
    required this.fit,
  });

  @override
  State<_DeliveryImage> createState() => _DeliveryImageState();
}

class _DeliveryImageState extends State<_DeliveryImage> {
  bool _failed = false;
  late final String _url;

  @override
  void initState() {
    super.initState();
    final cacheBust = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    _url = '${ApiService.packingImageProxyUrl(widget.imageName)}?v=$cacheBust';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.imageName.isEmpty || _failed) return _placeholder();

    return Image.network(
      _url,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (_, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _failed = true);
        });
        return _placeholder();
      },
      loadingBuilder: (_, child, event) {
        if (event == null) return child;
        return Container(
          width: widget.width,
          height: widget.height,
          color: _kBg,
          child: const Center(
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: _kPrimary,
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder() => Container(
    width: widget.width,
    height: widget.height,
    color: _kBg,
    child: const Icon(
      Icons.image_not_supported_outlined,
      size: 22,
      color: _kSubtext,
    ),
  );
}

// ─── Centered toast (rendered in the root overlay, above modals) ─────────────
// Same look/behaviour as the Change Log approver: small pill in the middle of
// the screen, visible ~2s, never blocks taps, keeps showing after a modal closes.
class _TopToast extends StatefulWidget {
  final String message;
  final Color color;
  final VoidCallback onDismiss;
  const _TopToast({
    required this.message,
    required this.color,
    required this.onDismiss,
  });

  @override
  State<_TopToast> createState() => _TopToastState();
}

class _TopToastState extends State<_TopToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();
  Timer? _fadeTimer;

  @override
  void initState() {
    super.initState();
    // Total on-screen time = 2s: 1.8s visible, then a quick fade-out.
    _fadeTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) _ctrl.reverse();
    });
  }

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      // IgnorePointer: the toast never blocks taps on the page underneath.
      child: IgnorePointer(
        child: Center(
          child: FadeTransition(
            opacity: _ctrl,
            child: Material(
              color: widget.color,
              elevation: 3,
              borderRadius: BorderRadius.circular(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width - 48,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  child: Text(
                    widget.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _kWhite,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
