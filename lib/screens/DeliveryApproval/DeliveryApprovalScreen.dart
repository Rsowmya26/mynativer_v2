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
  Future<void> _approve(DeliveryApprovalItem item) async {
    final confirm = await _showApproveConfirmDialog(item);
    if (!confirm) return;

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
  Future<void> _cancel(DeliveryApprovalItem item) async {
    final result = await _showCancelDialog(item);
    if (result == null) return;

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
      } else {
        _showSnack(
          content['message']?.toString() ??
              'Change Log Delivery Cancelled Successfully',
          _kWarning,
        );
        _loadList(silent: true);
      }
    } catch (e) {
      setState(() => _actingChangeLogId = null);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), _kDanger);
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
                  actingChangeLogId: _actingChangeLogId,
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

  // ── Cancel dialog: role + reason ────────────────────────────────────
  Future<_CancelResult?> _showCancelDialog(DeliveryApprovalItem item) async {
    const roles = ['Delivery Manager', 'Delivery Staff', 'Supervisor'];
    String selectedRole = roles.first;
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
                      'Cancelled by (role)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _kInk,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: _kBorder),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: selectedRole,
                          items:
                              roles
                                  .map(
                                    (r) => DropdownMenuItem(
                                      value: r,
                                      child: Text(
                                        r,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setDlgState(() => selectedRole = v);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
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
                                _CancelResult(
                                  role: selectedRole,
                                  reason: reason,
                                ),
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
  const _CancelResult({required this.role, required this.reason});
}

// ─────────────────────────────────────────────────────────────────────────
// GROUP CARD (one order / guoru_id, with its list of items)
// ─────────────────────────────────────────────────────────────────────────

class _GroupCard extends StatelessWidget {
  final DeliveryApprovalGroup group;
  final int serialNo;
  final bool Function(DeliveryApprovalItem) isActionable;
  final String Function(DeliveryApprovalItem) statusText;
  final Color Function(DeliveryApprovalItem) statusColor;
  final String? actingChangeLogId;
  final void Function(DeliveryApprovalItem) onApprove;
  final void Function(DeliveryApprovalItem) onCancel;

  const _GroupCard({
    required this.group,
    required this.serialNo,
    required this.isActionable,
    required this.statusText,
    required this.statusColor,
    required this.actingChangeLogId,
    required this.onApprove,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _kPrimary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$serialNo',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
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
                        group.userName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _kInk,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${group.guoruId} • ${group.slot.isNotEmpty ? group.slot : "-"} • ${group.itemsCount} item${group.itemsCount == 1 ? '' : 's'}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: _kSubtext,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!group.eligibleForApproval)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _kWarning.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Not yet eligible',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: _kWarning,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(color: _kBorder, height: 1),
          // Items
          ...group.items.map(
            (item) => _ItemRow(
              item: item,
              groupEligible: group.eligibleForApproval,
              isActionable: isActionable(item),
              statusLabel: statusText(item),
              statusColor: statusColor(item),
              acting: actingChangeLogId == item.changeLogId,
              onApprove: () => onApprove(item),
              onCancel: () => onCancel(item),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// ITEM ROW
// ─────────────────────────────────────────────────────────────────────────

class _ItemRow extends StatelessWidget {
  final DeliveryApprovalItem item;
  final bool groupEligible;
  final bool isActionable;
  final String statusLabel;
  final Color statusColor;
  final bool acting;
  final VoidCallback onApprove;
  final VoidCallback onCancel;

  const _ItemRow({
    required this.item,
    required this.groupEligible,
    required this.isActionable,
    required this.statusLabel,
    required this.statusColor,
    required this.acting,
    required this.onApprove,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final canAct = isActionable && groupEligible && !acting;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap:
                    item.packedImageName.isNotEmpty
                        ? () => _showImageDialog(context, item.packedImageName)
                        : null,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: _DeliveryImage(
                    imageName: item.packedImageName,
                    width: 52,
                    height: 52,
                    fit: BoxFit.cover,
                  ),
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
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _kInk,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${item.qty} ${item.unitName} • ₹${item.price} • ${item.productCategoryName}',
                      style: const TextStyle(fontSize: 11, color: _kSubtext),
                    ),
                    if (item.packedStaffName.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Packed by ${item.packedStaffName}',
                        style: const TextStyle(fontSize: 11, color: _kSubtext),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          if (item.canceled == '1' && item.cancelReason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: _kDanger.withOpacity(0.06),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Cancelled by ${item.canceledByName} (${item.canceledByRole}): ${item.cancelReason}',
                style: const TextStyle(fontSize: 11, color: _kDanger),
              ),
            ),
          ],
          if (item.isDeliveryApproved == '1' &&
              item.deliveryApprovedByName.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Delivery approved by ${item.deliveryApprovedByName} • ${item.deliveryApprovedAt}',
              style: const TextStyle(
                fontSize: 11,
                color: _kSuccess,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (isActionable) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: canAct ? onCancel : null,
                    icon: const Icon(Icons.close_rounded, size: 15),
                    label: const Text('Cancel'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _kDanger,
                      side: BorderSide(color: canAct ? _kDanger : _kBorder),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: canAct ? onApprove : null,
                    icon:
                        acting
                            ? const SizedBox(
                              width: 14,
                              height: 14,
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
                      disabledBackgroundColor: _kBorder,
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (!groupEligible)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'This order is not yet eligible for delivery approval.',
                  style: TextStyle(fontSize: 10, color: _kWarning),
                ),
              ),
          ],
        ],
      ),
    );
  }

  void _showImageDialog(BuildContext context, String imageName) {
    showDialog(
      context: context,
      builder:
          (_) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(20),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: _DeliveryImage(
                imageName: imageName,
                width: double.infinity,
                height: 360,
                fit: BoxFit.contain,
              ),
            ),
          ),
    );
  }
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
