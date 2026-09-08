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
//                      delivery_approved_by_id, delivery_approved_by_name }
//
//   CANCEL  → redir.request = "delivery_approval"
//             vcon: { change_log_id, is_delivery_approved: "0",
//                      canceled_by_role, canceled_by_id, canceled_by_name,
//                      cancel_reason }

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import '../Packing/PackingScreen.dart' show Slot;
import '../../shared/stage_orders_tab.dart';

// ─── Design tokens (matches ChangeLogApprovalScreen) ──────────────────────
const Color _kBg = Color(0xFFF9FAFB);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF1F2937);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kBorder = Color(0xFFE5E7EB);
const Color _kPrimary = Color(0xFF4F46E5);
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kInfo = Color(0xFF3B82F6);

// Display-only trim for the user id shown on the delivery approval card.
// Strips the first 5 characters for presentation; the underlying
// `group.userId` value used elsewhere (API calls, keys, etc.) is untouched.
String _displayUserId(String userId) {
  if (userId.length <= 5) return userId;
  return userId.substring(5);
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
        price: j['price']?.toString() ?? '0',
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
    _scrollController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployee() async {
    final ctx = await _api.getAuthContext();
    _employeeId = ctx['employee_id'] ?? '';
    _employeeName = ctx['employee_name'] ?? '';
  }

  // ── Slots dropdown (mirrors PackingScreen) ────────────────────────────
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
          _selectedSlotId = _resolveCurrentSlotId(slots);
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
  Future<void> _approve(
    DeliveryApprovalItem item, {
    bool skipConfirm = false,
  }) async {
    if (!skipConfirm) {
      final confirm = await _showApproveConfirmDialog(item);
      if (!confirm) return;
    }

    setState(() => _actingChangeLogId = item.changeLogId);
    try {
      final data = await _api.callApi(
        requestTag: 'delivery_approval',
        vcon: {
          'change_log_id': item.changeLogId,
          'is_delivery_approved': '1',
          'delivery_approved_by_id': _employeeId,
          'delivery_approved_by_name': _employeeName,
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
      } else {
        _showSnack(
          content['message']?.toString() ??
              'Change Log Delivery Approved Successfully',
          _kSuccess,
        );
        _loadList(silent: true);
      }
    } catch (e) {
      setState(() => _actingChangeLogId = null);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), _kDanger);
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
      final data = await _api.callApi(
        requestTag: 'delivery_approval',
        vcon: {
          'change_log_id': item.changeLogId,
          'is_delivery_approved': '0',
          'canceled_by_role': result.role,
          'canceled_by_id': _employeeId,
          'canceled_by_name': _employeeName,
          'cancel_reason': result.reason,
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
          content['message']?.toString() ??
              'Change Log Delivery Cancelled Successfully',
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

  void _showSnack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: _kWhite)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(12),
      ),
    );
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
        child: Column(
          children: [
            _buildAppBar(),
            _buildTabBar(),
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

  // ── App bar: back + title + page x/y indicator (mirrors order_return.dart) ──
  Widget _buildAppBar() {
    final onOrdersTab = _tabController.index == 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: _kWhite,
        border: const Border(bottom: BorderSide(color: _kBorder)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _kPrimary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: _kPrimary,
                size: 19,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Delivery Approval',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _kInk,
                letterSpacing: -0.3,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (onOrdersTab) ...[
            IconButton(
              tooltip: 'Refresh',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34),
              icon: const Icon(
                Icons.refresh_rounded,
                color: _kPrimary,
                size: 20,
              ),
              onPressed: () => _loadList(),
            ),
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
                  size: 30,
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
    );
  }

  // ── Tab bar: Orders | Delivery Approved Orders ───────────────────────────
  Widget _buildTabBar() {
    return Container(
      color: _kWhite,
      child: Column(
        children: [
          TabBar(
            controller: _tabController,
            labelColor: _kPrimary,
            unselectedLabelColor: _kSubtext,
            indicatorColor: _kPrimary,
            indicatorWeight: 3,
            labelStyle: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
            tabs: const [
              Tab(text: 'Orders'),
              Tab(text: 'Delivery Approved Orders'),
            ],
          ),
          Container(height: 1, color: _kBorder),
        ],
      ),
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
            ],
          ),
          const SizedBox(height: 8),
          // Search — always visible, full width, no toggle icon
          SizedBox(
            height: h,
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) {
                setState(() {});
                _onSearchChanged(v);
              },
              style: const TextStyle(fontSize: 13, color: _kInk),
              decoration: InputDecoration(
                hintText: 'Search by user name...',
                hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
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
          ),
          const SizedBox(height: 8),
          // Status quick filter
          Row(
            children: [
              Expanded(
                child: _ApprovalStatusChip(
                  label: 'All',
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
                  _kv('Quantity', '${item.qty} ${item.unitName}'),
                  _kv('Price', '₹${item.price}'),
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
                              if (reason.isEmpty) {
                                setDlgState(
                                  () => errorMsg = 'Please enter a reason',
                                );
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
  final Future<void> Function(DeliveryApprovalItem, {bool skipConfirm})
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
              // ── Header: serial avatar, name + guoru id, status pill ─────
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [_kPrimary, _kPrimary.withOpacity(0.7)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(9),
                            boxShadow: [
                              BoxShadow(
                                color: _kPrimary.withOpacity(0.22),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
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
                              Text(
                                group.userName.isNotEmpty
                                    ? group.userName
                                    : '—',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _kInk,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _displayUserId(group.userId),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: _kSubtext,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // ── Corner badge: status pill ───────────────────────
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _groupStatusColor.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _groupStatusLabel,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _groupStatusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    // ── Guoru id row — items badge right-aligned to match
                    //    the Pending pill directly above it ─────────────────
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const SizedBox(width: 44), // avatar width + gap
                        Expanded(
                          child: Text(
                            group.guoruId.isNotEmpty ? group.guoruId : '-',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: _kSubtext,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _kPrimary.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${group.items.length} item${group.items.length == 1 ? '' : 's'}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _kPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (!group.eligibleForApproval) ...[
                      const SizedBox(height: 10),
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
              // ── Footer: total across the group ───────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Expanded(
                      child: Text(
                        'Total',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _kSubtext,
                        ),
                      ),
                    ),
                    Text(
                      '₹${group.items.fold<double>(0, (sum, it) => sum + (double.tryParse(it.price) ?? 0)).toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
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

  void _openSheet(BuildContext context, {required int initialIndex}) {
    HapticFeedback.lightImpact();
    _openDeliveryProductsSheet(
      context,
      items: group.items,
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

  Widget _itemRow(BuildContext context, int index) {
    final item = widget.items[index];
    final qtyVal = double.tryParse(item.qty) ?? 0;
    final qtyStr =
        qtyVal == qtyVal.roundToDouble()
            ? qtyVal.toInt().toString()
            : qtyVal.toStringAsFixed(2);
    final priceVal = double.tryParse(item.price) ?? 0;
    final clr = widget.statusColor(item);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: _kPrimary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${qtyStr}x',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: _kPrimary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              item.productCategoryName.isNotEmpty
                  ? '${item.productName} (${item.productCategoryName})'
                  : item.productName,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            margin: const EdgeInsets.only(right: 6),
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: clr, shape: BoxShape.circle),
          ),
          SizedBox(
            width: 58,
            child: Text(
              '₹${priceVal.toStringAsFixed(2)}',
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: _kInk,
              ),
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

void _openDeliveryProductsSheet(
  BuildContext context, {
  required List<DeliveryApprovalItem> items,
  required int initialIndex,
  required bool groupEligible,
  required bool Function(DeliveryApprovalItem) isActionable,
  required String Function(DeliveryApprovalItem) statusText,
  required Color Function(DeliveryApprovalItem) statusColor,
  required Future<void> Function(DeliveryApprovalItem, {bool skipConfirm})
  onApprove,
  required Future<bool> Function(DeliveryApprovalItem) onCancel,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder:
        (_) => _DeliveryProductsSheet(
          items: items,
          initialIndex: initialIndex,
          groupEligible: groupEligible,
          isActionable: isActionable,
          statusText: statusText,
          statusColor: statusColor,
          onApprove: onApprove,
          onCancel: onCancel,
        ),
  );
}

class _DeliveryProductsSheet extends StatefulWidget {
  final List<DeliveryApprovalItem> items;
  final int initialIndex;
  final bool groupEligible;
  final bool Function(DeliveryApprovalItem) isActionable;
  final String Function(DeliveryApprovalItem) statusText;
  final Color Function(DeliveryApprovalItem) statusColor;
  final Future<void> Function(DeliveryApprovalItem, {bool skipConfirm})
  onApprove;
  final Future<bool> Function(DeliveryApprovalItem) onCancel;

  const _DeliveryProductsSheet({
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
  State<_DeliveryProductsSheet> createState() => _DeliveryProductsSheetState();
}

class _DeliveryProductsSheetState extends State<_DeliveryProductsSheet> {
  late final PageController _pageController;
  late int _index;
  // Which changeLogId is currently mid-action — only that page's buttons spin.
  String? _actingId;
  // Locally-tracked outcomes — widget.items is a snapshot taken when the
  // sheet opened, so an item's approved/cancelled flags never update on
  // their own after a successful call. We track results here so the sheet
  // reflects what happened during this session without waiting on the
  // parent list to reload.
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

  bool get _canActOnCurrent {
    final item = widget.items[_index];
    return widget.groupEligible && !_isHandled(item) && _actingId == null;
  }

  Future<void> _handleApprove(DeliveryApprovalItem item) async {
    if (_actingId != null) return;
    setState(() => _actingId = item.changeLogId);
    try {
      // Review sheet already shows full product details — approve directly,
      // no second confirmation dialog.
      await widget.onApprove(item, skipConfirm: true);
      if (!mounted) return;
      setState(() => _localOutcome[item.changeLogId] = 'approved');
      _advanceToNextPendingOrClose();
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
      _advanceToNextPendingOrClose();
    } finally {
      if (mounted) setState(() => _actingId = null);
    }
  }

  /// After a product is approved/cancelled: jump to the next still-pending
  /// product in this sheet (checking forward first, then wrapping back). If
  /// none is left, everything here has been handled, so close the sheet.
  void _advanceToNextPendingOrClose() {
    final items = widget.items;
    for (int i = _index + 1; i < items.length; i++) {
      if (!_isHandled(items[i])) {
        _pageController.animateToPage(
          i,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        return;
      }
    }
    for (int i = 0; i < _index; i++) {
      if (!_isHandled(items[i])) {
        _pageController.animateToPage(
          i,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        return;
      }
    }
    Navigator.pop(context);
  }

  void _openFullScreenImage(BuildContext context, String imageName) {
    showDialog(
      context: context,
      builder:
          (_) => Dialog(
            backgroundColor: Colors.black,
            insetPadding: const EdgeInsets.all(12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: InteractiveViewer(
                    child: _DeliveryImage(
                      imageName: imageName,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Widget _buildPage(DeliveryApprovalItem item) {
    final hasImage = item.packedImageName.isNotEmpty;
    final qtyStr = item.qty.isNotEmpty ? item.qty : item.requestedQty;
    final statusLabel = widget.statusText(item);
    final statusClr = widget.statusColor(item);

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 16),
      children: [
        // ── Product image — tap to view full screen ─────────────────────
        GestureDetector(
          onTap:
              hasImage
                  ? () => _openFullScreenImage(context, item.packedImageName)
                  : null,
          child:
              hasImage
                  ? ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: _DeliveryImage(
                          imageName: item.packedImageName,
                          width: double.infinity,
                          height: 280,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  )
                  : Container(
                    width: double.infinity,
                    height: 220,
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: _kBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _kBorder),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        size: 36,
                        color: _kSubtext,
                      ),
                    ),
                  ),
        ),
        if (hasImage)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Center(
              child: Text(
                'Tap image to view full screen',
                style: TextStyle(fontSize: 10, color: _kSubtext),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      item.productCategoryName.isNotEmpty
                          ? '${item.productName} (${item.productCategoryName})'
                          : item.productName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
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
                      color: statusClr.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: statusClr.withOpacity(0.3)),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusClr,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _customerLine(item),
                style: const TextStyle(fontSize: 12, color: _kSubtext),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _DetailCol(label: 'Qty', value: qtyStr)),
                  Expanded(
                    child: _DetailCol(
                      label: 'Unit',
                      value: item.unitName.isNotEmpty ? item.unitName : '—',
                    ),
                  ),
                  Expanded(
                    child: _DetailCol(
                      label: 'Price',
                      value:
                          '₹${(double.tryParse(item.price) ?? 0).toStringAsFixed(2)}',
                    ),
                  ),
                ],
              ),
              if (item.packedStaffName.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Packed by ${item.packedStaffName}',
                  style: const TextStyle(fontSize: 12, color: _kSubtext),
                ),
              ],
              if (_outcomeFor(item) == 'cancelled' &&
                  item.cancelReason.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Divider(color: _kBorder, height: 1),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cancel Reason: ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _kInk,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        item.cancelReason,
                        style: const TextStyle(
                          fontSize: 12,
                          color: _kDanger,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (_outcomeFor(item) == 'approved' &&
                  item.deliveryApprovedByName.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Delivery approved by ${item.deliveryApprovedByName}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: _kSuccess,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (!widget.groupEligible) ...[
                const SizedBox(height: 14),
                const Text(
                  'This order is not yet eligible for delivery approval.',
                  style: TextStyle(fontSize: 11, color: _kWarning),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _customerLine(DeliveryApprovalItem item) =>
      item.userName.isNotEmpty ? item.userName : '—';

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final current = items[_index];
    final outcome = _outcomeFor(current);
    final acting = _actingId == current.changeLogId;

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: _kBorder,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header: title + "i / N" counter + close
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Review Products',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _kInk,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _kBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _kBorder),
                  ),
                  child: Text(
                    '${_index + 1} / ${items.length}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _kSubtext,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    color: _kSubtext,
                    size: 20,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _kBorder),
          // ── Swipeable products — one page per product ───────────────────
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: items.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => _buildPage(items[i]),
            ),
          ),
          // ── Page dots (only if a handful of products) ────────────────────
          if (items.length > 1 && items.length <= 10)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (int i = 0; i < items.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _index ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color:
                            i == _index
                                ? widget.statusColor(items[i])
                                : _kBorder,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ),
          // ── Cancel + Approve buttons for the CURRENT page, pinned ───────
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child:
                  outcome == 'approved'
                      ? SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: null,
                          icon: const Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                          ),
                          label: const Text('Delivery Approved'),
                          style: ElevatedButton.styleFrom(
                            disabledBackgroundColor: _kSuccess.withOpacity(
                              0.45,
                            ),
                            disabledForegroundColor: _kWhite,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      )
                      : outcome == 'cancelled'
                      ? SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: null,
                          icon: const Icon(Icons.cancel_rounded, size: 16),
                          label: const Text('Cancelled'),
                          style: ElevatedButton.styleFrom(
                            disabledBackgroundColor: _kDanger.withOpacity(0.45),
                            disabledForegroundColor: _kWhite,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      )
                      : Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed:
                                  _canActOnCurrent
                                      ? () => _handleCancel(current)
                                      : null,
                              icon: const Icon(Icons.close_rounded, size: 15),
                              label: const Text('Cancel'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _kDanger,
                                side: BorderSide(
                                  color: _canActOnCurrent ? _kDanger : _kBorder,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed:
                                  _canActOnCurrent
                                      ? () => _handleApprove(current)
                                      : null,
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
                                        Icons.local_shipping_rounded,
                                        size: 15,
                                      ),
                              label: Text(acting ? 'Please wait' : 'Approve'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _kSuccess,
                                foregroundColor: _kWhite,
                                disabledBackgroundColor: _kSubtext,
                                disabledForegroundColor: _kWhite,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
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
    );
  }
}

// Reusable column widget for the Qty / Unit / Price row in the review sheet.
class _DetailCol extends StatelessWidget {
  final String label;
  final String value;
  const _DetailCol({required this.label, required this.value});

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

class _ApprovalStatusChip extends StatelessWidget {
  final String label;
  final String value;
  final bool selected;
  final ValueChanged<String> onTap;
  final Color color;
  final int? count;

  const _ApprovalStatusChip({
    required this.label,
    required this.value,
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
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : _kBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color : _kBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? color : _kSubtext,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              _CountBadge(count!, color: color),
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
  const _CountBadge(this.count, {this.color = _kPrimary});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color,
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
