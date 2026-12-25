// lib/screens/ChangeLogApproval/ChangeLogApprovalScreen.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import '../Packing/PackingScreen.dart' show Slot;
import '../../shared/stage_orders_tab.dart' show StageOrdersTab;

// ─── Design tokens ────────────────────────────────────────────────────────────
// Aligned with payment_approver.dart's palette so both approval screens share
// one visual theme by default.
const Color _kBg = Color(0xFFF5F7FB); // payment_approver: _surface
const Color _kWhite = Color(0xFFFFFFFF); // payment_approver: _white
const Color _kInk = Color(0xFF111318); // payment_approver: _ink
const Color _kSubtext = Color(0xFF6B7280); // payment_approver: _inkLight
const Color _kSubtextLighter = Color(
  0xFFB0B8C8,
); // payment_approver: _inkLighter
const Color _kBorder = Color(0xFFE4E8F0); // payment_approver: _border
const Color _kPrimary = Color(0xFF3B6FFF); // payment_approver: _accent
const Color _kPrimaryDeep = Color(0xFF6C4EFF); // payment_approver: _accentDeep
const Color _kPrimarySoft = Color(0xFFEAEEFF); // payment_approver: _accentSoft
const Color _kSuccess = Color(0xFF10B981);
const Color _kDanger = Color(0xFFEF4444);
const Color _kWarning = Color(0xFFF59E0B);
const Color _kInfo = Color(0xFF6366F1); // payment_approver: _indigo

// ─────────────────────────────────────────────────────────────────────────────
// CURRENCY TEXT HELPER — identical to payment_approver.dart's _currencyText:
// renders the ₹ symbol in a lighter grey with a space before the amount,
// while the amount keeps whatever color/weight the caller passes in.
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
          style: valueStyle.copyWith(color: _kSubtextLighter),
        ),
        TextSpan(text: value, style: valueStyle),
      ],
    ),
    textAlign: textAlign,
    overflow: overflow,
  );
}

// Same Indian-comma currency formatting as payment_approver.dart's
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

// Formats the API's "dd/MM/yyyy hh:mm:ss a" timestamp (e.g.
// "19/09/2026 01:19:50 PM", as returned by created_at) into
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

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────────
// DISPLAY QUANTITY HELPERS
//   Non Milk (grocery): packed_qty × qs_qty   (before packing → requested_qty × qs_qty)
//   Milk / Sample     : qty × qs_qty, shown with qs_unit
// Qty rule: unit "Count" -> whole number (no decimals);
// any other unit -> rounded to 3 decimals (1.5 -> "1.500", 0.2506 -> "0.251");
// no unit -> rounded to 3 decimals with trailing zeros dropped (old behaviour).
// ─────────────────────────────────────────────────────────────────────────────
String _fmtDisplayQty(double n, [String unit = '']) {
  final u = unit.trim();
  if (u.toLowerCase() == 'count') return n.toStringAsFixed(0);
  var s = n.toStringAsFixed(3);
  if (u.isEmpty && s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

extension ChangeLogItemQty on ChangeLogItem {
  double get _qsFactor {
    final q = double.tryParse(qsQty) ?? 0;
    return q > 0 ? q : 1;
  }

  /// Non Milk: packed_qty × qs_qty. Falls back to requested_qty until the
  /// item has been packed so unpacked rows don't show "0".
  String get groceryDisplayQty {
    final packed = double.tryParse(packedQty) ?? 0;
    final base =
        packed > 0
            ? packed
            : (double.tryParse(requestedQty.isNotEmpty ? requestedQty : qty) ??
                0);
    return _fmtDisplayQty(
      base * _qsFactor,
      qsUnit.isNotEmpty ? qsUnit : unitName,
    );
  }

  /// Milk / Sample: qty × qs_qty (e.g. 1 packet × 0.5 = 0.5 Ltr).
  String get milkDisplayQty {
    final base = double.tryParse(qty.isNotEmpty ? qty : requestedQty) ?? 0;
    return _fmtDisplayQty(base * _qsFactor, qsUnit.isNotEmpty ? qsUnit : 'Ltr');
  }

  /// "0.5 Ltr" — quantity plus qs_unit. Some responses (e.g. the Pending
  /// list) come back with qs_unit empty; milk/sample quantities are always
  /// litres (the packet badges are ¼/½/1 Ltr), so fall back to "Ltr".
  String get milkDisplayLabel =>
      '$milkDisplayQty ${qsUnit.isNotEmpty ? qsUnit : 'Ltr'}'.trim();
}

class ChangeLogItem {
  final String changeLogId;
  final String productName;
  final String productCategoryId;
  final String productCategoryName;
  final String productId;
  final String userId;
  final String userName;
  final String guoruId;
  final String unitId;
  final String unitName;
  final String qsProductId;
  final String qsProductName;
  final String qsQty;
  final String qsUnit;
  final String requestedQty;
  final String packedQty;
  final String price;
  final String qty;
  final double totalAmount;
  final String packetQuarter;
  final String packetHalf;
  final String packetFull;
  final String referralId;
  final String referralFrom;
  final String type;
  final String status;
  final String isApproved;
  final String packed;
  final String canceled;
  final String cancelReason;
  final String packedImageName;
  final String packedStaffId;
  final String packedStaffName;
  final String modifyDate;
  final String modifyNoon;
  final String createdAt;
  final String slot;
  final bool amountReceivedPackage;
  final bool eligibleForApproval;

  const ChangeLogItem({
    required this.changeLogId,
    required this.productName,
    required this.productCategoryId,
    required this.productCategoryName,
    required this.productId,
    required this.userId,
    required this.userName,
    required this.guoruId,
    required this.unitId,
    required this.unitName,
    required this.qsProductId,
    required this.qsProductName,
    required this.qsQty,
    required this.qsUnit,
    required this.requestedQty,
    required this.packedQty,
    required this.price,
    required this.qty,
    this.totalAmount = 0,
    required this.packetQuarter,
    required this.packetHalf,
    required this.packetFull,
    required this.referralId,
    required this.referralFrom,
    required this.type,
    required this.status,
    required this.isApproved,
    required this.packed,
    required this.canceled,
    required this.cancelReason,
    required this.packedImageName,
    required this.packedStaffId,
    required this.packedStaffName,
    required this.modifyDate,
    required this.modifyNoon,
    required this.createdAt,
    this.slot = '',
    this.amountReceivedPackage = false,
    this.eligibleForApproval = false,
  });

  factory ChangeLogItem.fromJson(
    Map<String, dynamic> j, {
    bool eligibleForApproval = false,
  }) => ChangeLogItem(
    changeLogId: j['change_log_id']?.toString() ?? '',
    productName: j['product_name']?.toString() ?? '',
    productCategoryId: j['product_category_id']?.toString() ?? '',
    productCategoryName: j['product_category_name']?.toString() ?? '',
    productId: j['product_id']?.toString() ?? '',
    userId: j['user_id']?.toString() ?? '',
    userName: j['user_name']?.toString() ?? '',
    guoruId: j['guoru_id']?.toString() ?? '',
    unitId: j['unit_id']?.toString() ?? '',
    unitName: j['unit_name']?.toString() ?? '',
    qsProductId: j['qs_product_id']?.toString() ?? '',
    qsProductName: j['qs_product_name']?.toString() ?? '',
    qsQty: j['qs_qty']?.toString() ?? '',
    qsUnit: j['qs_unit']?.toString() ?? '',
    requestedQty: j['requested_qty']?.toString() ?? '0',
    packedQty: j['packed_qty']?.toString() ?? '0',
    price: j['price']?.toString() ?? '0',
    qty: j['qty']?.toString() ?? '0',
    // total_amount comes straight from the backend — don't recompute
    // price × qty client-side.
    totalAmount: double.tryParse(j['total_amount']?.toString() ?? '') ?? 0,
    packetQuarter: j['packet_quarter']?.toString() ?? '0',
    packetHalf: j['packet_half']?.toString() ?? '0',
    packetFull: j['packet_full']?.toString() ?? '0',
    referralId: j['referral_id']?.toString() ?? '',
    referralFrom: j['referral_from']?.toString() ?? '',
    type: j['type']?.toString() ?? '',
    status: j['status']?.toString() ?? '',
    isApproved: j['is_approved']?.toString() ?? '0',
    packed: j['packed']?.toString() ?? '0',
    canceled: j['canceled']?.toString() ?? '0',
    cancelReason: j['cancel_reason']?.toString() ?? '',
    packedImageName: j['packed_image_name']?.toString() ?? '',
    packedStaffId: j['packed_staff_id']?.toString() ?? '',
    packedStaffName: j['packed_staff_name']?.toString() ?? '',
    modifyDate: j['modify_date']?.toString() ?? '',
    modifyNoon: j['modify_noon']?.toString() ?? '',
    createdAt: j['created_at']?.toString() ?? '',
    slot: j['slot']?.toString() ?? '',
    amountReceivedPackage: j['amount_received_package'] == true,
    eligibleForApproval: eligibleForApproval,
  );
}

class ChangeLogGroup {
  final String guoruId;
  final String userName;
  final String userId;
  final List<ChangeLogItem> items;
  final double? totalOrderValue;

  // Order-level payment info (payment_status / partial payment amounts)
  final String paymentStatus; // 'paid' | 'partially_paid' | 'unpaid'
  final String paymentStatusLabel; // e.g. 'Partially Paid'
  final bool isPartialPayment;
  final double amountPaid;
  final double balanceAmount;

  const ChangeLogGroup({
    required this.guoruId,
    required this.userName,
    required this.userId,
    required this.items,
    this.totalOrderValue,
    this.paymentStatus = '',
    this.paymentStatusLabel = '',
    this.isPartialPayment = false,
    this.amountPaid = 0,
    this.balanceAmount = 0,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class ChangeLogApprovalScreen extends StatefulWidget {
  const ChangeLogApprovalScreen({super.key});

  @override
  State<ChangeLogApprovalScreen> createState() =>
      _ChangeLogApprovalScreenState();
}

class _ChangeLogApprovalScreenState extends State<ChangeLogApprovalScreen>
    with TickerProviderStateMixin, PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'DeliveryApproval';
  final _api = ApiService();

  // Filter controllers
  DateTime _selectedDate = DateTime.now();
  final _searchCtrl = TextEditingController();
  final _searchFocusNode = FocusNode();
  bool _searchExpanded = false;
  Timer? _searchDebounce;

  // Slot state (replaces the old AM/PM session toggle) — mirrors PackingScreen
  List<Slot> _slots = [];
  String _selectedSlotId = ''; // '' = All Slots
  bool _slotsLoading = false;

  // Approval-status quick filter: all | approved | pending
  String _approvalStatus = 'pending';
  // Last-known record count per status — like payment_approver's status
  // counters, so all three summary cards keep showing a number (not just
  // whichever filter is currently active) once that filter has been loaded
  // at least once this session.
  final Map<String, int> _statusCounts = {};

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 20;

  // State
  List<Map<String, dynamic>> _rawChangeLogList = [];
  bool _loading = false;
  bool _loaded = false;
  bool _refreshing =
      false; // true when silently refreshing after approve/cancel
  // Which tab (0 Milk / 1 Grocery / 2 Sample) _rawChangeLogList belongs to.
  // Pages of any other tab show a loader instead of this list, so the
  // previous tab's data is never flashed while the new tab is loading.
  int _dataTabIndex = 1; // matches TabController initialIndex
  // Incremented per request so a slow, stale response (e.g. from the tab the
  // user just left) can never overwrite the current tab's data.
  int _requestSeq = 0;
  String? _error;

  // Scroll controllers — one per tab, so position is preserved on silent refresh
  final _scrollControllers = [
    ScrollController(),
    ScrollController(),
    ScrollController(),
  ];

  // Employee session
  String _employeeId = '';
  String _employeeName = '';

  late TabController _tabController;

  // ── Outer tabs: All Orders | Orders (crossed "Packing Approval" stage) ───
  late TabController _outerTabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: 1);
    _tabController.addListener(_onTabIndexChanged);
    _outerTabController = TabController(length: 2, vsync: this);
    _outerTabController.addListener(() {
      if (_outerTabController.indexIsChanging) return;
      setState(() {}); // refresh AppBar (pagination differs per outer tab)
    });
    _loadEmployee();
    _loadSlots(); // auto-defaults to current slot, then fetches the list
  }

  /// Returns the category_type string the server expects based on the active tab.
  String get _currentCategoryType {
    switch (_tabController.index) {
      case 1:
        return 'Non Milk';
      case 2:
        return 'Sample';
      default:
        return 'Milk';
    }
  }

  void _onTabIndexChanged() {
    // Fired on every animation tick — only act when the tab has fully settled.
    if (_tabController.indexIsChanging ||
        _tabController.index == _tabController.previousIndex)
      return;
    _currentPage = 1;
    setState(() {});
    _loadChangeLog();
  }

  void _onTabChanged() {
    // Called from TabBar onTap with the tapped index already set on controller.
    _currentPage = 1;
    setState(() {}); // rebuild tab bar to show badge on selected tab only
    _loadChangeLog();
  }

  @override
  void dispose() {
    _removeToast();
    _tabController.removeListener(_onTabIndexChanged);
    _tabController.dispose();
    _outerTabController.dispose();
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _searchFocusNode.dispose();
    for (final sc in _scrollControllers) {
      sc.dispose();
    }
    super.dispose();
  }

  Future<void> _loadEmployee() async {
    final ctx = await _api.getAuthContext();
    _employeeId = ctx['employee_id'] ?? '';
    _employeeName = ctx['employee_name'] ?? '';
  }

  // ── Slots (dropdown replacing the old AM/PM toggle) ────────────────────────
  // Matches payment_approver's default view: loads every slot into the
  // dropdown but leaves the filter on "All Slots" (_selectedSlotId stays ''),
  // with the Pending quick-filter selected by default (see _approvalStatus
  // above), instead of auto-picking whichever slot "now" falls into.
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
          // Default stays "All Slots" — _selectedSlotId is already ''.
          _slotsLoading = false;
        });
      }
    } catch (_) {
      // If slots fail to load, fall back to "All Slots" so the screen still works.
      if (mounted) setState(() => _slotsLoading = false);
    }
    _loadChangeLog();
  }

  // ── API 1: get_change_log_approver_history ────────────────────────────────
  // vcon: { change_log_date, slot_id, approval_status, page, per_page }
  Future<void> _loadChangeLog({int? page, bool silent = false}) async {
    final targetPage = page ?? _currentPage;
    final reqSeq = ++_requestSeq;
    final reqTab = _tabController.index;
    if (silent) {
      // Silent refresh after approve/cancel — keep list visible, no spinner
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
        'approval_status': _approvalStatus, // all | approved | pending
        'page': targetPage,
        'per_page': _perPage,
        'category_type': _currentCategoryType,
      };
      if (_selectedSlotId.isNotEmpty) vcon['slot_id'] = _selectedSlotId;
      final search = _searchCtrl.text.trim();
      if (search.isNotEmpty) vcon['search'] = search;

      final data = await _api.callApi(
        requestTag: 'get_change_log_approver_history',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted || reqSeq != _requestSeq) return; // stale response
      final content = data['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          if (!silent)
            _error = content['message']?.toString() ?? 'Failed to load';
          _loading = false;
          _refreshing = false;
        });
        return;
      }

      // Parse pagination
      final pag = content['pagination'] as Map<String, dynamic>? ?? {};
      final totalPages =
          int.tryParse(pag['total_pages']?.toString() ?? '1') ?? 1;
      final totalRecords =
          int.tryParse(pag['total_records']?.toString() ?? '0') ?? 0;
      final currentPage =
          int.tryParse(pag['current_page']?.toString() ?? '1') ?? 1;

      setState(() {
        _rawChangeLogList = List<Map<String, dynamic>>.from(
          content['change_log_list'] ?? [],
        );
        _totalPages = totalPages;
        _totalRecords = totalRecords;
        _currentPage = currentPage;
        _statusCounts[_approvalStatus] = totalRecords;
        _dataTabIndex = reqTab;
        _loading = false;
        _refreshing = false;
        _loaded = true;
      });
      // The API only ever returns total_records for whichever
      // approval_status was requested, so the other two summary chips
      // (e.g. "Total"/"Approved" while viewing "Pending") were left
      // showing a stale/zero count until the user tapped them directly.
      // Refresh them in the background here so all three chips always
      // reflect the current date/slot/category/search filters.
      _refreshOtherStatusCounts();
    } catch (e) {
      if (!mounted || reqSeq != _requestSeq) return; // stale response
      final msg = e.toString().toLowerCase();
      if (msg.contains('no record') ||
          msg.contains('not found') ||
          msg.contains('no data') ||
          msg.contains('empty')) {
        setState(() {
          _rawChangeLogList = [];
          _totalPages = 1;
          _totalRecords = 0;
          _dataTabIndex = reqTab;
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

  // ── Keeps the two non-active summary chips accurate ─────────────────────────
  // Fired after every successful _loadChangeLog so "Total" / "Pending" /
  // "Approved" all show real, current numbers instead of only whichever one
  // is currently selected.
  Future<void> _refreshOtherStatusCounts() async {
    final others = [
      'all',
      'pending',
      'approved',
    ].where((s) => s != _approvalStatus);
    for (final status in others) {
      // Fire-and-forget; each call updates its own entry in _statusCounts
      // independently and silently, so one slow/failed request never
      // blocks or corrupts the others.
      unawaited(_fetchStatusCount(status));
    }
  }

  Future<void> _fetchStatusCount(String status) async {
    try {
      final vcon = <String, dynamic>{
        'change_log_date': _formatDate(_selectedDate),
        'approval_status': status,
        'page': 1,
        // We only need pagination.total_records here, not the actual
        // list, so keep this lightweight.
        'per_page': 1,
        'category_type': _currentCategoryType,
      };
      if (_selectedSlotId.isNotEmpty) vcon['slot_id'] = _selectedSlotId;
      final search = _searchCtrl.text.trim();
      if (search.isNotEmpty) vcon['search'] = search;

      final data = await _api.callApi(
        requestTag: 'get_change_log_approver_history',
        vcon: vcon,
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) return;

      final pag = content['pagination'] as Map<String, dynamic>? ?? {};
      final totalRecords =
          int.tryParse(pag['total_records']?.toString() ?? '0') ?? 0;

      // Guard against a stale response landing after the user has since
      // switched date/slot/category/search — only trust it if the filter
      // context hasn't changed underneath us.
      if (!mounted) return;
      if (_formatDate(_selectedDate) != vcon['change_log_date'] ||
          _currentCategoryType != vcon['category_type'] ||
          _selectedSlotId != (vcon['slot_id'] ?? '') ||
          _searchCtrl.text.trim() != (vcon['search'] ?? '')) {
        return;
      }
      setState(() => _statusCounts[status] = totalRecords);
    } catch (_) {
      // Best-effort only — leave the previous count in place on failure
      // rather than blanking it out or surfacing an error for a
      // background refresh.
    }
  }

  // ── Search debounce (matches PackingScreen) ────────────────────────────────
  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 500), () {
      _currentPage = 1;
      _loadChangeLog();
    });
  }

  // ── Approval-status quick filter (All / Approved / Pending) ────────────────
  void _onApprovalStatusChange(String value) {
    if (_approvalStatus == value) return;
    HapticFeedback.selectionClick();
    setState(() {
      _approvalStatus = value;
      _currentPage = 1;
    });
    _loadChangeLog();
  }

  // ── Slot dropdown change ────────────────────────────────────────────────────
  void _onSlotChange(String slotId) {
    if (_selectedSlotId == slotId) return;
    setState(() {
      _selectedSlotId = slotId;
      _currentPage = 1;
    });
    _loadChangeLog();
  }

  // ── API 2: update_change_log_approver (Approve) ───────────────────────────
  // Matches PHP exactly — full vcon as PHP's approveChangeLog()
  // Returns true ONLY when the server approved the item, so callers (e.g. the
  // image popup) can decide whether to close / advance after the success toast.
  Future<bool> _approve(
    ChangeLogItem item, {
    bool isSample = false,
    bool isMilk = false,
    bool skipConfirm = false,
  }) async {
    if (!skipConfirm) {
      final confirm = await _showApproveConfirmDialog(
        item,
        isMilk: isMilk,
        isSample: isSample,
      );
      if (!confirm) return false;
    }

    setState(() => _loading = true);

    try {
      // 'hyviun' | 'velon' — picks the brand of the "Packing Approved" email.
      // A failure here must never block approval, so fall back to '' (server -> hyviun).
      var businessType = '';
      try {
        final profile = await _api.getEmployeeProfile();
        businessType = (profile['current_business_type'] ?? '').toString();
        debugPrint(
          '[PackingApproval] profile keys=${profile.keys.toList()} '
          'current_business_type="$businessType"',
        );
      } catch (e) {
        debugPrint('[PackingApproval] getEmployeeProfile failed: $e');
      }

      final content = await _api.updateChangeLogApprover(
        vcon: {
          'change_log_id': item.changeLogId,
          'guoru_id': item.guoruId,
          'modify_date':
              item.modifyDate.isNotEmpty
                  ? item.modifyDate
                  : _formatDate(_selectedDate),
          'modify_noon': item.modifyNoon.isNotEmpty ? item.modifyNoon : '',
          'user_id': item.userId,
          'user_name': item.userName,
          'product_category_id': item.productCategoryId,
          'product_category_name': item.productCategoryName,
          'product_id': item.productId,
          'product_name': item.productName,
          'unit_id': item.unitId,
          'unit_name': item.unitName,
          'qs_product_id': item.qsProductId,
          'qs_product_name': item.qsProductName,
          'qty': item.qty.isNotEmpty ? item.qty : item.requestedQty,
          'packet_quarter': item.packetQuarter,
          'packet_half': item.packetHalf,
          'packet_full': item.packetFull,
          'referral_id': item.referralId,
          'referral_from':
              item.referralFrom.isNotEmpty ? item.referralFrom : 'spu',
          // Milk keeps its own status (e.g. "Skip"); others go to "Start".
          'status': (isMilk && item.status.isNotEmpty) ? item.status : 'Start',
          'is_approved': '1',
          'approved_staff_id': _employeeId,
          'approved_staff_name': _employeeName,
          'business_type': businessType,
          'canceled': '0',
          'canceled_by_role': '',
          'canceled_by_id': '',
          'canceled_by_name': '',
          'cancel_reason': '',
        },
      );

      setState(() => _loading = false);

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Approval failed',
          _kDanger,
        );
        return false;
      } else {
        _showSnack('Packing approved successfully', _kSuccess);
        _loadChangeLog(silent: true);
        return true;
      }
    } catch (e) {
      setState(() => _loading = false);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), _kDanger);
      return false;
    }
  }

  // ── API: update_change_log (Milk edit) ───────────────────────────────────
  Future<void> _updateMilkItem(
    ChangeLogItem item, {
    required String qty,
    required String packetQuarter,
    required String packetHalf,
    required String packetFull,
  }) async {
    setState(() => _loading = true);
    try {
      final content = await _api.updateChangeLog(
        vcon: {
          'change_log_id': item.changeLogId,
          'user_id': item.userId,
          'user_name': item.userName,
          'product_category_id': item.productCategoryId,
          'product_category_name': item.productCategoryName,
          'product_id': item.productId,
          'product_name': item.productName,
          'requested_qty': qty,
          'qty': qty,
          'packet_quarter': packetQuarter,
          'packet_half': packetHalf,
          'packet_full': packetFull,
          'status': item.status,
          'added_staff_id': _employeeId,
          'added_staff_name': _employeeName,
        },
      );
      setState(() => _loading = false);
      if (content['error'] == true) {
        _showSnack(content['message']?.toString() ?? 'Update failed', _kDanger);
      } else {
        _showSnack('Updated successfully', _kSuccess);
        _loadChangeLog(silent: true);
      }
    } catch (e) {
      setState(() => _loading = false);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), _kDanger);
    }
  }

  // ── Dialog: Edit milk item ────────────────────────────────────────────────
  // ── API: edit_package_order (Skip a package delivery) ────────────────────
  // Request vcon: { changelog_id, status: "Skip" }. The backend reschedules
  // the delivery to the next day and extends the package end date.
  Future<bool> _skipPackageOrder(ChangeLogItem item) async {
    try {
      final data = await _api.callApi(
        requestTag: 'edit_package_order',
        vcon: {'changelog_id': item.changeLogId, 'status': 'Skip'},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        _showSnack(content['message']?.toString() ?? 'Skip failed', _kDanger);
        return false;
      }
      _showSnack(
        content['message']?.toString() ?? 'Delivery skipped',
        _kSuccess,
      );
      _loadChangeLog(silent: true);
      return true;
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), _kDanger);
      return false;
    }
  }

  // ── Dialog: Package product -> small popup with only a Skip button ───────
  Future<void> _showPackageSkipDialog(ChangeLogItem item) async {
    bool skipping = false;
    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              backgroundColor: _kWhite,
              insetPadding: const EdgeInsets.symmetric(horizontal: 32),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Skipping will move this delivery to the next day and extend the package end date.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _kInk,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed:
                            skipping
                                ? null
                                : () async {
                                  setDlgState(() => skipping = true);
                                  final ok = await _skipPackageOrder(item);
                                  if (ok && ctx.mounted) {
                                    Navigator.pop(ctx);
                                  } else if (ctx.mounted) {
                                    setDlgState(() => skipping = false);
                                  }
                                },
                        icon:
                            skipping
                                ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _kWhite,
                                  ),
                                )
                                : const Icon(Icons.skip_next_rounded, size: 16),
                        label: Text(skipping ? 'Skipping…' : 'Skip'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kWarning,
                          foregroundColor: _kWhite,
                          disabledBackgroundColor: _kWarning.withOpacity(0.6),
                          disabledForegroundColor: _kWhite,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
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

  Future<void> _showMilkEditSheet(ChangeLogItem item) async {
    // Package products can't have their quantity edited — they get a small
    // popup with a Skip option instead.
    if (item.type.toLowerCase().contains('package')) {
      await _showPackageSkipDialog(item);
      return;
    }
    // Use double values for steppers; qty is derived and readonly.
    double packetQ = double.tryParse(item.packetQuarter) ?? 0;
    double packetH = double.tryParse(item.packetHalf) ?? 0;
    double packetF = double.tryParse(item.packetFull) ?? 0;

    double _calcQty(double q, double h, double f) =>
        (q * 0.25) + (h * 0.5) + (f * 1.0);

    String _fmtVal(double v) =>
        v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

    String? errorMsg;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            final computedQty = _calcQty(packetQ, packetH, packetF);

            void _step(String field, int delta) {
              setDlgState(() {
                errorMsg = null;
                if (field == 'q') {
                  packetQ = (packetQ + delta).clamp(0, double.infinity);
                } else if (field == 'h') {
                  packetH = (packetH + delta).clamp(0, double.infinity);
                } else {
                  packetF = (packetF + delta).clamp(0, double.infinity);
                }
              });
            }

            void _save() {
              final qtyStr = _fmtVal(computedQty);
              final qStr = _fmtVal(packetQ);
              final hStr = _fmtVal(packetH);
              final fStr = _fmtVal(packetF);

              if (packetQ == 0 && packetH == 0 && packetF == 0) {
                setDlgState(
                  () => errorMsg = 'Please set at least one packet qty!',
                );
                return;
              }

              Navigator.pop(ctx);
              _updateMilkItem(
                item,
                qty: qtyStr,
                packetQuarter: qStr,
                packetHalf: hStr,
                packetFull: fStr,
              );
            }

            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              backgroundColor: _kWhite,
              insetPadding: const EdgeInsets.symmetric(horizontal: 24),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Dialog title row ──────────────────────────────────
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.productName,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: _kInk,
                                ),
                              ),
                              Text(
                                item.userName,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _kSubtext,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Readonly Qty badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: _kPrimary.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _kPrimary.withOpacity(0.25),
                            ),
                          ),
                          child: Column(
                            children: [
                              const Text(
                                'Qty',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: _kPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                computedQty.toStringAsFixed(3),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: _kPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),
                    const Divider(color: _kBorder, height: 1),
                    const SizedBox(height: 16),

                    // ── Stepper rows ──────────────────────────────────────
                    _StepperRow(
                      label: '¼ Ltr  (0.25)',
                      value: packetQ,
                      fmtVal: _fmtVal,
                      onDecrement: packetQ > 0 ? () => _step('q', -1) : null,
                      onIncrement: () => _step('q', 1),
                    ),
                    const SizedBox(height: 12),
                    _StepperRow(
                      label: '½ Ltr  (0.5)',
                      value: packetH,
                      fmtVal: _fmtVal,
                      onDecrement: packetH > 0 ? () => _step('h', -1) : null,
                      onIncrement: () => _step('h', 1),
                    ),
                    const SizedBox(height: 12),
                    _StepperRow(
                      label: '1 Ltr',
                      value: packetF,
                      fmtVal: _fmtVal,
                      onDecrement: packetF > 0 ? () => _step('f', -1) : null,
                      onIncrement: () => _step('f', 1),
                    ),

                    // ── Error banner ──────────────────────────────────────
                    if (errorMsg != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _kDanger.withOpacity(0.08),
                          border: Border.all(color: _kDanger.withOpacity(0.4)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 15,
                              color: _kDanger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                errorMsg!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _kDanger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 20),

                    // ── Action buttons ────────────────────────────────────
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _kSubtext,
                              side: const BorderSide(color: _kBorder),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _save,
                            icon: const Icon(Icons.save_rounded, size: 16),
                            label: const Text('Save'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _kPrimary,
                              foregroundColor: _kWhite,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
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
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  String _formatDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _formatDisplayDate(DateTime d) {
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
    final yy = (d.year % 100).toString().padLeft(2, '0');
    return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} $yy';
  }

  /// Parse raw list → iterate directly (API already sends each entry as its
  /// own array element — no map/grouping by guoru_id needed).
  List<ChangeLogGroup> _buildGroups({required String tab}) {
    final List<ChangeLogGroup> groups = [];

    for (final raw in _rawChangeLogList) {
      final groupEligibleForApproval = raw['eligible_for_approval'] == true;
      final rawItems =
          (raw['items'] as List? ?? [])
              .whereType<Map<String, dynamic>>()
              .map(
                (it) => ChangeLogItem.fromJson(
                  it,
                  eligibleForApproval: groupEligibleForApproval,
                ),
              )
              .where((_) => true)
              .toList();

      if (rawItems.isEmpty) continue;

      groups.add(
        ChangeLogGroup(
          guoruId: raw['guoru_id']?.toString() ?? '',
          userName: rawItems.first.userName,
          userId: rawItems.first.userId,
          items: rawItems,
          // The API returns this per group as "order_value" (not
          // "total_order_value" — that key is only the page-wide grand
          // total at the content root). Use it straight from the backend
          // rather than recomputing it from items client-side.
          totalOrderValue: double.tryParse(
            raw['order_value']?.toString() ?? '',
          ),
          paymentStatus: raw['payment_status']?.toString() ?? '',
          paymentStatusLabel: raw['payment_status_label']?.toString() ?? '',
          isPartialPayment:
              raw['is_partial_payment'] == true ||
              raw['is_partial_payment']?.toString() == '1' ||
              raw['is_partial_payment']?.toString().toLowerCase() == 'true',
          amountPaid:
              double.tryParse(raw['amount_paid']?.toString() ?? '') ?? 0,
          balanceAmount:
              double.tryParse(raw['balance_amount']?.toString() ?? '') ?? 0,
        ),
      );
    }
    return groups;
  }

  int _countItems({required String tab}) =>
      _buildGroups(tab: tab).fold(0, (sum, g) => sum + g.items.length);

  /// Matches PHP: getStatusText()
  String _statusText(ChangeLogItem item) {
    if (item.canceled == '1') return 'Canceled';
    if (item.packed == '1' && item.isApproved == '1') return 'Approved';
    if (item.packed == '1' && item.isApproved == '0') return 'Packed';
    return item.status.isNotEmpty ? item.status : 'Pending';
  }

  /// Matches PHP: getStatusClass()
  Color _statusColor(ChangeLogItem item) {
    if (item.canceled == '1') return _kDanger;
    if (item.packed == '1' && item.isApproved == '1') return _kSuccess;
    if (item.packed == '1' && item.isApproved == '0') return _kInfo;
    return _kWarning;
  }

  /// Row visibility: item is still actionable (not yet approved/cancelled).
  /// This does NOT depend on eligible_for_approval — the Approve/Cancel row
  /// stays visible either way; eligibility only gates whether the Approve
  /// button itself is enabled (see _ItemCard's Grocery-tab button below).
  /// "Combo" (the parent combo line) never needs its own approval — its
  /// price/value is already carried by the combo's sub (Combo_Product)
  /// items, so it's excluded here even though it still shows in the list.
  bool _canApprove(ChangeLogItem item) =>
      item.status == 'Start' &&
      item.isApproved == '0' &&
      item.type.toLowerCase() != 'combo';

  bool _hasPackingInfo(ChangeLogItem item) =>
      item.packedStaffId.isNotEmpty && item.packedStaffName.isNotEmpty;

  Future<bool> _showApproveConfirmDialog(
    ChangeLogItem item, {
    bool isMilk = false,
    bool isSample = false,
  }) async {
    // Single blue theme for all confirmation dialogs
    const accentColor = _kPrimary;
    final accentBg = _kPrimary.withOpacity(0.07);

    // Qty values
    final packetQ = int.tryParse(item.packetQuarter) ?? 0;
    final packetH = int.tryParse(item.packetHalf) ?? 0;
    final packetF = int.tryParse(item.packetFull) ?? 0;
    final totalQty = (packetQ * 0.25) + (packetH * 0.5) + (packetF * 1.0);
    // Milk / Sample total is in litres -> always 3 decimals.
    final totalQtyStr = totalQty.toStringAsFixed(3);

    final requestedQtyStr = () {
      final n =
          double.tryParse(
            item.requestedQty.isNotEmpty ? item.requestedQty : item.qty,
          ) ??
          0;
      return _fmtDisplayQty(
        n,
        item.qsUnit.isNotEmpty ? item.qsUnit : item.unitName,
      );
    }();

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
                  // ── Header: icon + title ──────────────────────────────────────
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: accentBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(
                            isMilk
                                ? '🥛'
                                : isSample
                                ? '🧪'
                                : '✅',
                            style: const TextStyle(fontSize: 22),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Confirm Approval',
                              style: TextStyle(
                                fontSize: 13,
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
                  // ── Confirmation question ─────────────────────────────────────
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
                      'Are you sure you want to approve this product?',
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

                  // ── Qty breakdown ─────────────────────────────────────────────
                  if (isMilk || isSample) ...[
                    // Packet breakdown + total for milk/sample
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: accentBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: accentColor.withOpacity(0.2)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Packet Breakdown',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: accentColor,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _ApproveQtyChip(
                                label: '¼ Ltr',
                                count: packetQ,
                                color: accentColor,
                              ),
                              Container(
                                width: 1,
                                height: 32,
                                color: accentColor.withOpacity(0.2),
                              ),
                              _ApproveQtyChip(
                                label: '½ Ltr',
                                count: packetH,
                                color: accentColor,
                              ),
                              Container(
                                width: 1,
                                height: 32,
                                color: accentColor.withOpacity(0.2),
                              ),
                              _ApproveQtyChip(
                                label: '1 Ltr',
                                count: packetF,
                                color: accentColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const Divider(color: Color(0xFFE5E7EB), height: 1),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Total Qty',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _kInk,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '$totalQtyStr L',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // Grocery: requested qty pill
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: accentBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: accentColor.withOpacity(0.2)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Requested Qty',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _kInk,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              requestedQtyStr,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),

                  // ── Action buttons: Cancel (left) | Approve (right) ───────────
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(dlgCtx, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _kSubtext,
                            side: const BorderSide(color: _kBorder),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => Navigator.pop(dlgCtx, true),
                          icon: const Icon(Icons.check_rounded, size: 16),
                          label: const Text('Approve'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accentColor,
                            foregroundColor: _kWhite,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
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

  // Toast is inserted into the ROOT overlay, so it renders above any open
  // modal (review sheet / viewer / dialog) at the top of the screen and keeps
  // showing after that modal closes. It never covers the bottom buttons.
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

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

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
                controller: _outerTabController,
                children: [
                  _buildAllOrdersTab(),
                  const StageOrdersTab(stageName: 'Packing Approval'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Outer Tab 1: All Orders (original change-log approval workflow) ────
  Widget _buildAllOrdersTab() {
    return Column(
      children: [
        _buildFilterBar(),
        _buildTabBar(),
        Expanded(child: _buildTabContent()),
      ],
    );
  }

  // ── Header: back arrow → gradient icon tile → title → actions, with the
  // tab bar underneath. Same layout as PreOrdersListScreen's shared AppBar.
  Widget _buildAppBar() {
    final onAllOrdersTab = _outerTabController.index == 0;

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
                  Icons.fact_check_rounded,
                  size: 18,
                  color: _kWhite,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Packing Approval',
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
              // ── Pagination (All Orders tab only) ──
              if (onAllOrdersTab && _loaded && _totalPages > 1) ...[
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
                          ? () => _loadChangeLog(page: _currentPage - 1)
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
                          ? () => _loadChangeLog(page: _currentPage + 1)
                          : null,
                ),
              ],
            ],
          ),
        ),
        Container(
          color: _kWhite,
          child: TabBar(
            controller: _outerTabController,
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
            tabs: const [Tab(text: 'All Orders'), Tab(text: 'Approved Orders')],
          ),
        ),
      ],
    );
  }

  Widget _buildFilterBar() {
    const double h = 44.0;
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Row 1: Date (with arrows) + Slot dropdown, 50/50 ─────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Date field with left/right arrows
              Expanded(
                flex: 1,
                child: SizedBox(
                  height: h,
                  child: Container(
                    decoration: BoxDecoration(
                      color: _kBg,
                      border: Border.all(color: _kBorder),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        // ← prev day
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedDate = _selectedDate.subtract(
                                const Duration(days: 1),
                              );
                              _currentPage = 1;
                            });
                            _loadChangeLog();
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
                        // Centre: calendar icon + date (tappable → date picker)
                        Expanded(
                          child: GestureDetector(
                            onTap: _pickDate,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 14,
                                    color: _kPrimary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _formatDisplayDate(_selectedDate),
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
                        ),
                        // → next day (disabled once today is reached, same
                        // as the date picker's lastDate)
                        GestureDetector(
                          onTap:
                              _canGoNextDay
                                  ? () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _selectedDate = _selectedDate.add(
                                        const Duration(days: 1),
                                      );
                                      _currentPage = 1;
                                    });
                                    _loadChangeLog();
                                  }
                                  : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color:
                                  _canGoNextDay
                                      ? _kPrimary
                                      : _kPrimary.withOpacity(0.3),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Slot dropdown (replaces the old AM/PM toggle) — other half
              // of the row, and matches the date field's height exactly.
              Expanded(
                flex: 1,
                child: SizedBox(
                  height: h,
                  child: PopupMenuButton<String>(
                    enabled: !_slotsLoading,
                    onSelected: _onSlotChange,
                    offset: Offset(0, h),
                    color: _kWhite, // dropdown menu background: white
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: _kBorder),
                    ),
                    itemBuilder: (ctx) {
                      return [
                        PopupMenuItem<String>(
                          value: '',
                          child: Text(
                            'All Slots',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  _selectedSlotId.isEmpty
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                              color:
                                  _selectedSlotId.isEmpty ? _kPrimary : _kInk,
                            ),
                          ),
                        ),
                        for (final s in _slots)
                          PopupMenuItem<String>(
                            value: s.slotId,
                            child: Text(
                              '${s.slotName} (${s.startTimeFormatted} – ${s.endTimeFormatted})',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight:
                                    _selectedSlotId == s.slotId
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                color:
                                    _selectedSlotId == s.slotId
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
              // Small search toggle icon — tap to expand/collapse the
              // search field below, right next to the slot field.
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
          // ── Row 2: Search (expands/collapses via the icon above) ─────────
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
          // ── Row 3: Summary cards — colourful counter chips, styled like
          // payment_approver.dart's status tabs (Total / Requested /
          // Approved). Each keeps showing its last-known count even while
          // another filter is active, instead of blanking out. ───────────
          Row(
            children: [
              Expanded(
                child: _ApprovalStatusChip(
                  label: 'Total',
                  value: 'all',
                  icon: Icons.grid_view_rounded,
                  selected: _approvalStatus == 'all',
                  onTap: _onApprovalStatusChange,
                  color: _kPrimary,
                  count: _statusCounts['all'],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ApprovalStatusChip(
                  label: 'Pending',
                  value: 'pending',
                  icon: Icons.assignment_return_rounded,
                  selected: _approvalStatus == 'pending',
                  onTap: _onApprovalStatusChange,
                  color: _kWarning,
                  count: _statusCounts['pending'],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ApprovalStatusChip(
                  label: 'Approved',
                  value: 'approved',
                  icon: Icons.task_alt_rounded,
                  selected: _approvalStatus == 'approved',
                  onTap: _onApprovalStatusChange,
                  color: _kSuccess,
                  count: _statusCounts['approved'],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String get _selectedSlotLabel {
    if (_selectedSlotId.isEmpty) return 'All Slots';
    final match = _slots.where((s) => s.slotId == _selectedSlotId);
    return match.isNotEmpty ? match.first.slotName : 'All Slots';
  }

  // True only when the selected date is before today — mirrors the
  // date picker's lastDate: DateTime.now() so the arrow can't reach future dates.
  bool get _canGoNextDay {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sel = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    return sel.isBefore(today);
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
      _loadChangeLog(page: 1);
    }
  }

  Widget _buildTabBar() {
    Widget tabLabel(String label) => Tab(text: label);

    return Container(
      color: _kWhite,
      child: TabBar(
        controller: _tabController,
        onTap: (_) => _onTabChanged(),
        labelColor: _kPrimary,
        unselectedLabelColor: _kSubtext,
        indicatorColor: _kPrimary,
        indicatorWeight: 2.5,
        isScrollable: false,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
        tabs: [tabLabel('Milk'), tabLabel('Grocery'), tabLabel('Sample')],
      ),
    );
  }

  Widget _buildTabContent() {
    if (!_loaded && !_loading && _error == null) {
      return _buildInitialState();
    }
    // Full-screen spinner only on first load (not on silent refresh)
    if (_loading && !_loaded) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_error != null && !_loaded) {
      return _buildErrorState();
    }

    final tabView = TabBarView(
      controller: _tabController,
      children: [
        _buildGroupList(tab: 'milk'),
        _buildGroupList(tab: 'grocery'),
        _buildGroupList(tab: 'sampleMilk'),
      ],
    );

    // Wrap with a thin progress indicator at the top during silent refresh
    return Stack(
      children: [
        tabView,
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

  Widget _buildGroupList({required String tab}) {
    // The loaded list belongs to one tab only. Any other tab's page shows a
    // loader (or the error) instead of the previous tab's stale data.
    final pageIndex =
        tab == 'milk'
            ? 0
            : tab == 'grocery'
            ? 1
            : 2;
    if (pageIndex != _dataTabIndex) {
      if (_error != null && !_loading) return _buildErrorState();
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    final groups = _buildGroups(tab: tab);
    if (groups.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              tab == 'milk'
                  ? Icons.water_drop_outlined
                  : tab == 'sampleMilk'
                  ? Icons.science_outlined
                  : Icons.inventory_2_outlined,
              size: 48,
              color: _kSubtext,
            ),
            const SizedBox(height: 12),
            Text(
              tab == 'milk'
                  ? 'No milk change log data'
                  : tab == 'sampleMilk'
                  ? 'No sample milk change log data'
                  : 'No grocery change log data',
              style: const TextStyle(
                fontSize: 14,
                color: _kSubtext,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    final scrollCtrl =
        _scrollControllers[tab == 'milk'
            ? 0
            : tab == 'grocery'
            ? 1
            : 2];

    return ListView.separated(
      controller: scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      itemCount: groups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder:
          (_, i) => _GroupCard(
            group: groups[i],
            serialNo: i + 1,
            onApprove: _approve,
            onUpdate: _showMilkEditSheet,
            statusText: _statusText,
            statusColor: _statusColor,
            canApprove: _canApprove,
            hasPackingInfo: _hasPackingInfo,
            isSampleTab: tab == 'sampleMilk',
            isMilkTab: tab == 'milk',
          ),
    );
  }

  Widget _buildInitialState() => const Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.history_rounded, size: 56, color: _kSubtext),
        SizedBox(height: 12),
        Text(
          'Select date to load Change Log History',
          style: TextStyle(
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
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline_rounded, size: 48, color: _kDanger),
          const SizedBox(height: 12),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _kSubtext),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _loadChangeLog,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kPrimary,
              foregroundColor: _kWhite,
              elevation: 0,
            ),
          ),
        ],
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// GROUP CARD  (matches PHP's guoru-card layout)
// ─────────────────────────────────────────────────────────────────────────────

class _GroupCard extends StatelessWidget {
  final ChangeLogGroup group;
  final int serialNo;
  final Future<bool> Function(
    ChangeLogItem, {
    bool isSample,
    bool isMilk,
    bool skipConfirm,
  })
  onApprove;
  final Future<void> Function(ChangeLogItem) onUpdate;
  final String Function(ChangeLogItem) statusText;
  final Color Function(ChangeLogItem) statusColor;
  final bool Function(ChangeLogItem) canApprove;
  final bool Function(ChangeLogItem) hasPackingInfo;
  final bool isSampleTab;
  final bool isMilkTab;

  const _GroupCard({
    required this.group,
    required this.serialNo,
    required this.onApprove,
    required this.onUpdate,
    required this.statusText,
    required this.statusColor,
    required this.canApprove,
    required this.hasPackingInfo,
    this.isSampleTab = false,
    this.isMilkTab = false,
  });

  // Corner badge showing the item count — matches payment_approver.dart's
  // _PaymentUserCard._itemsBadge exactly (icon + soft-accent pill).
  Widget _groupItemsBadge(int itemCount) {
    final label = itemCount == 1 ? '1 item' : '$itemCount items';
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

  String get _shortUserId =>
      group.userId.length > 5 ? group.userId.substring(5) : group.userId;

  double get _groupTotal =>
      group.totalOrderValue ??
      group.items.fold<double>(0, (sum, it) => sum + it.totalAmount);

  // Aggregate pill for the whole group — mirrors order_return's per-order
  // _StatusPill, but rolled up across every item in the group.
  String get _groupStatusLabel {
    if (group.items.every((it) => it.canceled == '1')) return 'Canceled';
    if (group.items.every((it) => it.isApproved == '1')) return 'Approved';
    if (group.items.any(canApprove)) return 'Pending';
    return 'Review';
  }

  Color get _groupStatusColor {
    switch (_groupStatusLabel) {
      case 'Canceled':
        return _kDanger;
      case 'Approved':
        return _kSuccess;
      case 'Pending':
        return _kWarning;
      default:
        return _kInfo;
    }
  }

  // Same icon set as payment_approver.dart's _paymentStatusMeta.
  IconData get _groupStatusIcon {
    switch (_groupStatusLabel) {
      case 'Canceled':
        return Icons.cancel_rounded;
      case 'Approved':
        return Icons.task_alt_rounded;
      case 'Pending':
        return Icons.hourglass_empty_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  // Exact match to payment_approver.dart's _PaymentStatusPill: label text
  // then a small icon, both in the status color.
  Widget get _groupStatusPill => Row(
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
      Icon(_groupStatusIcon, size: 15, color: _groupStatusColor),
    ],
  );

  // First item's packed/created timestamp for the footer clock — matches
  // payment_approver.dart's user.paymentReceivedAt usage.
  String get _groupCreatedAt =>
      group.items.isNotEmpty ? group.items.first.createdAt : '';

  @override
  Widget build(BuildContext context) {
    // Grocery tab gets the order_return-style card: compact item rows +
    // footer, whole card taps open a single swipeable "all products" sheet.
    if (!isMilkTab && !isSampleTab) {
      return _buildGroceryCard(context);
    }
    return _buildMilkOrSampleCard(context);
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
                    if (group.totalOrderValue != null)
                      row('Order value', group.totalOrderValue!, _kInk),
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

  // ── GROCERY TAB — order_return-style card ─────────────────────────────
  Widget _buildGroceryCard(BuildContext context) {
    // Paid / Partially Paid / Unpaid come from the order's payment_status.
    final ps = group.paymentStatus.toLowerCase();
    final isPaid = ps == 'paid';
    final isPartial =
        !isPaid && (ps == 'partially_paid' || group.isPartialPayment);
    final chipLabel =
        isPaid
            ? 'Paid'
            : isPartial
            ? (group.paymentStatusLabel.isNotEmpty
                ? group.paymentStatusLabel
                : 'Partially Paid')
            : 'Unpaid';
    final chipColor = isPaid ? _kPrimary : (isPartial ? _kWarning : _kDanger);
    final chipBg = isPaid ? _kPrimarySoft : chipColor.withOpacity(0.1);
    // The popup depends ONLY on the partial-payment flag — an order can be
    // fully "Paid" now and still have been paid in parts (is_partial_payment
    // true), so the status label must not hide the details.
    final showPartialInfo = group.isPartialPayment || ps == 'partially_paid';

    return Material(
      color: _kWhite,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openProductsSheet(context, initialIndex: 0),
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
              // ── Header: serial avatar, name/id, status pill, items badge —
              // exact structure/order as payment_approver.dart's
              // _PaymentUserCard header (avatar, then a 2-row column: row 1
              // is name + status pill + items badge, row 2 is userId • guoruId).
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
                              _groupStatusPill,
                              const SizedBox(width: 8),
                              _groupItemsBadge(group.items.length),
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
                                                ? _shortUserId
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
              // ── Items — compact rows (whole card opens the products sheet) ──
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                child: _GroceryItemsList(
                  items: group.items,
                  statusText: statusText,
                  statusColor: statusColor,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Divider(height: 1, color: _kBorder),
              ),
              // ── Footer: paid/unpaid chip, packed time, group total ───────
              // Exact structure as payment_approver.dart's footer row.
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      // partial payment → tap the badge for paid / balance
                      onTap:
                          showPartialInfo
                              ? () => _showPartialPaymentPopup(context)
                              : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: chipBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              chipLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: chipColor,
                              ),
                            ),
                            if (showPartialInfo) ...[
                              const SizedBox(width: 3),
                              Icon(
                                Icons.info_outline_rounded,
                                size: 12,
                                color: chipColor,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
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

  void _openProductsSheet(BuildContext context, {required int initialIndex}) {
    HapticFeedback.lightImpact();
    // The "Combo" parent line (as opposed to its "Combo_Product" sub-items)
    // never needs its own photo/approval step, so it's left out of the
    // image viewer entirely — it still shows normally in the item list.
    final sheetItems =
        group.items.where((it) => it.type.toLowerCase() != 'combo').toList();
    _openGroceryProductsSheet(
      context,
      items: sheetItems.isNotEmpty ? sheetItems : group.items,
      initialIndex: initialIndex,
      onApprove: onApprove,
      canApprove: canApprove,
      hasPackingInfo: hasPackingInfo,
      statusText: statusText,
      statusColor: statusColor,
    );
  }

  // ── MILK / SAMPLE TABS — unchanged existing behavior ────────────────────
  Widget _buildMilkOrSampleCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header — user name (sliced userId) | items count badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF3F4F6),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(10),
                topRight: Radius.circular(14),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.person_rounded, size: 16, color: _kSubtext),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${group.userName} (${group.userId.length > 5 ? group.userId.substring(5) : group.userId})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          // Items
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // All items (single or multiple) are stacked vertically,
                // one card below the other — no horizontal swiping.
                ...group.items
                    .map(
                      (item) => _ItemCard(
                        item: item,
                        onApprove: onApprove,
                        onUpdate: onUpdate,
                        statusText: statusText,
                        statusColor: statusColor,
                        canApprove: canApprove,
                        hasPackingInfo: hasPackingInfo,
                        isSampleTab: isSampleTab,
                        isMilkTab: isMilkTab,
                      ),
                    )
                    .toList(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GROCERY ITEMS LIST — collapsed to 2 rows + "N more" toggle, exactly like
// order_return's _ReturnItemsList. Each row: qty pill, product name, price.
// The whole card opens the shared products sheet — rows are just a preview.
// ─────────────────────────────────────────────────────────────────────────────
class _GroceryItemsList extends StatefulWidget {
  final List<ChangeLogItem> items;
  final String Function(ChangeLogItem) statusText;
  final Color Function(ChangeLogItem) statusColor;

  const _GroceryItemsList({
    required this.items,
    required this.statusText,
    required this.statusColor,
  });

  @override
  State<_GroceryItemsList> createState() => _GroceryItemsListState();
}

class _GroceryItemsListState extends State<_GroceryItemsList> {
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

  // Exact row layout as payment_approver.dart's _PaymentItemRow: product
  // name (truncates), qty + unit as plain grey text, then the ₹ order
  // value right-aligned in a fixed-width column. No category shown.
  Widget _itemRow(BuildContext context, int index) {
    final item = widget.items[index];
    final qsQtyVal = double.tryParse(item.qsQty) ?? 0;
    // Qty + unit shown next to the product name: prefer qs_qty/qs_unit,
    // falling back to qty/requested_qty when qs_qty isn't populated —
    // same precedence as payment_approver's _PaymentItemRow.
    // Non Milk: packed_qty × qs_qty (see ChangeLogItemQty).
    final unitValue = qsQtyVal > 0 ? item.qsUnit : '';
    final qtyLabel = '${item.groceryDisplayQty} $unitValue'.trim();

    // Order value comes straight from the backend (item.totalAmount, i.e.
    // the API's total_amount) rather than being recomputed client-side.
    final orderValue = item.totalAmount;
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
              _formatIndianCurrency(orderValue),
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

// ─────────────────────────────────────────────────────────────────────────────
// ITEM CARD  (matches PHP's guoru-item layout)
// ─────────────────────────────────────────────────────────────────────────────

class _ItemCard extends StatelessWidget {
  final ChangeLogItem item;
  final Future<bool> Function(
    ChangeLogItem, {
    bool isSample,
    bool isMilk,
    bool skipConfirm,
  })
  onApprove;
  final Future<void> Function(ChangeLogItem) onUpdate;
  final String Function(ChangeLogItem) statusText;
  final Color Function(ChangeLogItem) statusColor;
  final bool Function(ChangeLogItem) canApprove;
  final bool Function(ChangeLogItem) hasPackingInfo;
  final bool isSampleTab;
  final bool isMilkTab;

  const _ItemCard({
    required this.item,
    required this.onApprove,
    required this.onUpdate,
    required this.statusText,
    required this.statusColor,
    required this.canApprove,
    required this.hasPackingInfo,
    this.isSampleTab = false,
    this.isMilkTab = false,
  });

  @override
  Widget build(BuildContext context) {
    final statusLabel = statusText(item);
    final statusClr = statusColor(item);
    // Milk items can be "Start" or "Skip" (skipped delivery) and still need
    // approval, so milk uses its own check instead of the Start-only one.
    final showActions =
        isMilkTab
            ? (item.isApproved == '0' &&
                item.canceled != '1' &&
                item.type.toLowerCase() != 'combo' &&
                (item.status == 'Start' || item.status == 'Skip'))
            : canApprove(item);
    final hasPacking = hasPackingInfo(item);
    final priceVal = double.tryParse(item.price) ?? 0;
    final hasImage = item.packedImageName.isNotEmpty;

    final cardContent = Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Milk tab: emoji icon + product name + status badge + edit ──────
          // ── Other tabs: plain product name + status badge ──────────────────
          if (isMilkTab) ...[
            // Top row: icon box + product name (left) | status badge + edit (right)
            Row(
              children: [
                // Cow 🐄 / Buffalo 🐃 icon box — driven by qs_product_id
                () {
                  final isCow = item.qsProductId == 'QPID_00001';
                  final isBuffalo = item.qsProductId == 'QPID_00002';
                  final bgColor =
                      isCow
                          ? const Color(0xFFE8F5E9)
                          : isBuffalo
                          ? const Color(0xFFFFF3E0)
                          : _kBorder;
                  return Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Text(
                        isCow
                            ? '🐄'
                            : isBuffalo
                            ? '🐃'
                            : '🥛',
                        style: const TextStyle(fontSize: 20),
                      ),
                    ),
                  );
                }(),
                const SizedBox(width: 10),
                // Product name (with qty inline on the same name row)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.productName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _kInk,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Builder(
                        builder: (_) {
                          final isCow = item.qsProductId == 'QPID_00001';
                          final isBuffalo = item.qsProductId == 'QPID_00002';
                          final qtyColor =
                              isCow
                                  ? Colors.green
                                  : isBuffalo
                                  ? Colors.orange
                                  : _kPrimary;
                          // "05:00:00 AM" -> "05:00 AM" so the slot fits the card.
                          final slotText = item.slot.replaceAllMapped(
                            RegExp(r'(\d{1,2}:\d{2}):\d{2}'),
                            (m) => m[1]!,
                          );
                          return Row(
                            children: [
                              Text(
                                'Qty: ${item.milkDisplayLabel}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: qtyColor,
                                ),
                              ),
                              if (slotText.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _kPrimarySoft,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.schedule_rounded,
                                          size: 11,
                                          color: _kPrimary,
                                        ),
                                        const SizedBox(width: 3),
                                        Flexible(
                                          child: Text(
                                            slotText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: _kPrimary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
                // Status badge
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
                const SizedBox(width: 6),
                // Edit / lock icon
                if (!item.type.toLowerCase().contains('package'))
                  GestureDetector(
                    onTap: () => onUpdate(item),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: _kWarning.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.edit_rounded,
                        size: 14,
                        color: _kWarning,
                      ),
                    ),
                  )
                else
                  Tooltip(
                    message: 'Package product — cannot be edited',
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: _kSubtext.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.lock_outline_rounded,
                        size: 14,
                        color: _kSubtext,
                      ),
                    ),
                  ),
              ],
            ),
          ] else if (isSampleTab) ...[
            // Sample tab: icon box + big product name + status badge (no edit button)
            Row(
              children: [
                () {
                  final isCow = item.qsProductId == 'QPID_00001';
                  final isBuffalo = item.qsProductId == 'QPID_00002';
                  final bgColor =
                      isCow
                          ? const Color(0xFFE8F5E9)
                          : isBuffalo
                          ? const Color(0xFFFFF3E0)
                          : _kBorder;
                  return Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Text(
                        isCow
                            ? '🐄'
                            : isBuffalo
                            ? '🐃'
                            : '🥛',
                        style: const TextStyle(fontSize: 20),
                      ),
                    ),
                  );
                }(),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.productCategoryId != 'PCID_00001'
                            ? '${item.productName} (${item.productCategoryName})'
                            : item.productName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _kInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      // Sample: qty × qs_qty with qs_unit, same as Milk.
                      Text(
                        'Qty: ${item.milkDisplayLabel}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color:
                              item.qsProductId == 'QPID_00001'
                                  ? Colors.green
                                  : item.qsProductId == 'QPID_00002'
                                  ? Colors.orange
                                  : _kPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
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
          ] else ...[
            // Non-milk / non-sample tabs: plain product name + status badge
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.productCategoryId != 'PCID_00001'
                        ? '${item.productName} (${item.productCategoryName})'
                        : item.productName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _kInk,
                    ),
                  ),
                ),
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
          ],

          // ── Grocery tab: no image shown directly on the card. Tap the card
          // (see the wrapping GestureDetector at the bottom of build()) to
          // open the review sheet with the image and Approve action. A small
          // hint here mirrors the order-return card's "view details" cue.
          if (!isMilkTab && !isSampleTab && hasImage) ...[
            const SizedBox(height: 8),
            Row(
              children: const [
                Icon(Icons.image_outlined, size: 13, color: _kSubtext),
                SizedBox(width: 4),
                Text(
                  'Tap to view photo & approve',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _kSubtext,
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 10),
          const Divider(color: _kBorder, height: 1),
          const SizedBox(height: 8),
          // Details grid — table style, no borders
          // Milk + Sample tab: Qty | 0.25 Ltr | 0.5 Ltr | 1 Ltr
          // Grocery tab: Requested Qty | Packed Qty | Price
          if (isSampleTab || isMilkTab)
            () {
              final isCow = item.qsProductId == 'QPID_00001';
              final isBuffalo = item.qsProductId == 'QPID_00002';
              final milkColor =
                  isCow
                      ? Colors.green
                      : isBuffalo
                      ? Colors.orange
                      : _kPrimary;
              final milkBg =
                  isCow
                      ? const Color(0xFFE8F5E9)
                      : isBuffalo
                      ? const Color(0xFFFFF3E0)
                      : _kBg;
              final packetQ = int.tryParse(item.packetQuarter) ?? 0;
              final packetH = int.tryParse(item.packetHalf) ?? 0;
              final packetF = int.tryParse(item.packetFull) ?? 0;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Colored packet breakdown container
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isMilkTab ? milkBg : _kBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _MilkPacketBadge(
                          label: '¼ Ltr',
                          count: packetQ,
                          color: isMilkTab ? milkColor : _kPrimary,
                        ),
                        Container(
                          width: 1,
                          height: 30,
                          color: (isMilkTab ? milkColor : _kPrimary)
                              .withOpacity(0.2),
                        ),
                        _MilkPacketBadge(
                          label: '½ Ltr',
                          count: packetH,
                          color: isMilkTab ? milkColor : _kPrimary,
                        ),
                        Container(
                          width: 1,
                          height: 30,
                          color: (isMilkTab ? milkColor : _kPrimary)
                              .withOpacity(0.2),
                        ),
                        _MilkPacketBadge(
                          label: '1 Ltr',
                          count: packetF,
                          color: isMilkTab ? milkColor : _kPrimary,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }()
          else
            Row(
              children: [
                Expanded(
                  child: _DetailCol(
                    label: 'Requested Qty',
                    value: _fmt(
                      item.requestedQty,
                      item.qsUnit.isNotEmpty ? item.qsUnit : item.unitName,
                    ),
                  ),
                ),
                Expanded(
                  child: _DetailCol(
                    label: 'Packed Qty',
                    value: _fmt(
                      item.packedQty,
                      item.qsUnit.isNotEmpty ? item.qsUnit : item.unitName,
                    ),
                  ),
                ),
                Expanded(
                  child: _DetailCol(
                    label: 'Price',
                    value: _formatIndianCurrency(priceVal),
                    valueWidget: _currencyText(
                      _formatIndianCurrency(priceVal),
                      const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _kInk,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          // Cancel reason
          if (item.canceled == '1' && item.cancelReason.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(color: _kBorder, height: 1),
            const SizedBox(height: 6),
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
          // Approve / Cancel buttons
          if (isSampleTab && item.isApproved == '1') ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.check_circle_rounded, size: 16),
                label: const Text('Approved'),
                style: ElevatedButton.styleFrom(
                  disabledBackgroundColor: _kSuccess.withOpacity(0.45),
                  disabledForegroundColor: _kWhite,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ] else if (isSampleTab && showActions) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => onApprove(item, isSample: true),
                icon: const Icon(Icons.check_rounded, size: 16),
                label: const Text('Approve'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kSuccess,
                  foregroundColor: _kWhite,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ] else if (isMilkTab) ...[
            // Milk tab — Approve button lives on the card itself (no image
            // viewer, no packing validation).
            if (showActions) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => onApprove(item, isMilk: true),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Approve'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kSuccess,
                    foregroundColor: _kWhite,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ],
          ] else if (showActions) ...[
            // Grocery tab — Approve now happens inside the tap-to-open
            // review modal (see wrapping GestureDetector below), not here.
            if (!hasPacking)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Cannot approve: Packing information is missing',
                  style: TextStyle(fontSize: 11, color: _kSubtext),
                ),
              )
            else if (!item.eligibleForApproval)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Not eligible for approval yet',
                  style: TextStyle(fontSize: 11, color: _kSubtext),
                ),
              ),
          ],
        ],
      ),
    );

    if (isMilkTab) {
      return GestureDetector(onTap: () => onUpdate(item), child: cardContent);
    }
    if (!isSampleTab) {
      // Grocery tab: tapping the card opens the review sheet (image, name,
      // qty, unit) with the Approve action on it — no inline image or
      // Approve/Cancel buttons on the card itself.
      return GestureDetector(
        onTap:
            () => _openGroceryReviewSheet(
              context,
              item: item,
              onApprove: onApprove,
              canApproveNow:
                  showActions && hasPacking && item.eligibleForApproval,
              alreadyApproved: item.isApproved == '1',
            ),
        child: cardContent,
      );
    }
    return cardContent;
  }

  // Same decimal handling as payment_approver.dart / the order tracking
  // screen: whole numbers drop the decimal entirely, fractional values keep
  // only their significant decimal digits (no trailing zeros). Applies to
  // qty, qs_qty, requested_qty and packed_qty everywhere they're displayed.
  static String _fmt(String val, [String unit = '']) {
    final n = double.tryParse(val) ?? 0;
    // Qty rule: Count -> whole number; other units -> 3 decimals.
    if (unit.trim().isNotEmpty) return _fmtDisplayQty(n, unit);
    if (n == n.roundToDouble()) return n.toInt().toString();
    String s = n.toString();
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '');
      s = s.replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GROCERY IMAGE VIEWER — opened by tapping the GROUP card (or any item row
// inside it). Full-screen swipeable image viewer styled like
// payment_approver.dart's _DeliveryImageViewerPage (black background,
// PageView carousel, top name/counter pill, bottom details overlay).
//
// Key difference from Milk/Sample: here each page IS a separate approvable
// product, so the Approve button is pinned on EVERY page/image — not just
// the last one like payment_approver, and not kept outside the image the
// way Milk/Sample keep theirs.
// ─────────────────────────────────────────────────────────────────────────────

void _openGroceryProductsSheet(
  BuildContext context, {
  required List<ChangeLogItem> items,
  required int initialIndex,
  required Future<bool> Function(
    ChangeLogItem, {
    bool isSample,
    bool isMilk,
    bool skipConfirm,
  })
  onApprove,
  required bool Function(ChangeLogItem) canApprove,
  required bool Function(ChangeLogItem) hasPackingInfo,
  required String Function(ChangeLogItem) statusText,
  required Color Function(ChangeLogItem) statusColor,
}) {
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder:
          (_) => _GroceryImageViewerPage(
            items: items,
            initialIndex: initialIndex,
            onApprove: onApprove,
            canApprove: canApprove,
            hasPackingInfo: hasPackingInfo,
            statusText: statusText,
            statusColor: statusColor,
          ),
    ),
  );
}

class _GroceryImageViewerPage extends StatefulWidget {
  final List<ChangeLogItem> items;
  final int initialIndex;
  final Future<bool> Function(
    ChangeLogItem, {
    bool isSample,
    bool isMilk,
    bool skipConfirm,
  })
  onApprove;
  final bool Function(ChangeLogItem) canApprove;
  final bool Function(ChangeLogItem) hasPackingInfo;
  final String Function(ChangeLogItem) statusText;
  final Color Function(ChangeLogItem) statusColor;

  const _GroceryImageViewerPage({
    required this.items,
    required this.initialIndex,
    required this.onApprove,
    required this.canApprove,
    required this.hasPackingInfo,
    required this.statusText,
    required this.statusColor,
  });

  @override
  State<_GroceryImageViewerPage> createState() =>
      _GroceryImageViewerPageState();
}

class _GroceryImageViewerPageState extends State<_GroceryImageViewerPage> {
  late final PageController _pageController;
  late int _index;
  // Which changeLogId is currently mid-approve — only that page's button spins.
  String? _approvingId;
  // Locally-tracked approvals — widget.items is a snapshot taken when the
  // viewer opened, so item.isApproved never updates on its own after a
  // successful call. We track approved ids here so the UI (and the
  // advance/close logic below) reflects approvals made during this
  // viewer's lifetime without waiting on the parent list to reload.
  final Set<String> _approvedIds = {};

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

  bool _isApproved(ChangeLogItem item) =>
      item.isApproved == '1' || _approvedIds.contains(item.changeLogId);

  bool _eligibleForApprovalNow(ChangeLogItem item) =>
      widget.canApprove(item) &&
      !_isApproved(item) &&
      widget.hasPackingInfo(item) &&
      item.eligibleForApproval;

  Future<void> _handleApprove(ChangeLogItem item) async {
    if (_approvingId != null) return;
    setState(() => _approvingId = item.changeLogId);
    try {
      // Grocery tab: approve directly, no confirmation dialog.
      final ok = await widget.onApprove(item, skipConfirm: true);
      if (!mounted || !ok) return; // failed / cancelled → stay as-is
      setState(() => _approvedIds.add(item.changeLogId));
      // After the success message (same idea as the Purchase Approver popup):
      //  • no more images left to review  → close the popup
      //  • images still left              → keep it open; the Approve spot
      //                                     becomes a "Next" button
      if (_nextImageIndex() < 0) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _approvingId = null);
    }
  }

  /// Index of the next product (forward first, then wrapping) that still has
  /// an image AND can be approved right now. -1 when there is none.
  int _nextImageIndex() {
    final items = widget.items;
    bool pendingWithImage(int i) =>
        items[i].packedImageName.isNotEmpty &&
        _eligibleForApprovalNow(items[i]);
    for (int i = _index + 1; i < items.length; i++) {
      if (pendingWithImage(i)) return i;
    }
    for (int i = 0; i < _index; i++) {
      if (pendingWithImage(i)) return i;
    }
    return -1;
  }

  /// After a product is approved: jump to the next still-pending product in
  /// this viewer (checking forward first, then wrapping back). If none is
  /// left, every product here has been approved, so close the viewer.
  void _advanceToNextPendingOrClose() {
    final items = widget.items;
    for (int i = _index + 1; i < items.length; i++) {
      if (!_isApproved(items[i])) {
        _pageController.animateToPage(
          i,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        return;
      }
    }
    for (int i = 0; i < _index; i++) {
      if (!_isApproved(items[i])) {
        _pageController.animateToPage(
          i,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        return;
      }
    }
    // Nothing left to approve here.
    if (mounted) Navigator.pop(context);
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
    final alreadyApproved = _isApproved(current);
    final eligibleNow = _eligibleForApprovalNow(current);
    final qtyStr = current.groceryDisplayQty; // packed_qty × qs_qty
    final unitStr =
        current.qsUnit.isNotEmpty ? current.qsUnit : current.unitName;
    final totalVal = current.totalAmount; // API total_amount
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
                        child: _PackingImage(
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

            // Product Details Overlay on the image — mirrors payment_approver's
            // "Payment Received Details" panel, positioned just above the
            // Approve button (which is now shown on every page, not just
            // the last one).
            Positioned(
              left: 16,
              right: 16,
              bottom: 84,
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
                          Icons.inventory_2_rounded,
                          size: 15,
                          color: _kSuccess,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            current.productCategoryId != 'PCID_00001'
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
                          _formatIndianCurrency(totalVal),
                          const TextStyle(
                            color: _kSuccess,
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
                          'Qty: $qtyStr${unitStr.isNotEmpty ? ' $unitStr' : ''}',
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
                    if (current.canceled == '1' &&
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
                    ] else if (!widget.hasPackingInfo(current)) ...[
                      const SizedBox(height: 4),
                      const Text(
                        'Cannot approve: Packing information is missing',
                        style: TextStyle(color: Colors.white54, fontSize: 11),
                      ),
                    ] else if (!current.eligibleForApproval &&
                        !alreadyApproved) ...[
                      const SizedBox(height: 4),
                      const Text(
                        'Not eligible for approval yet',
                        style: TextStyle(color: Colors.white54, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ── Approve button — shown on EVERY page/image, since each
            // image here is its own approvable product. This is the one
            // deliberate difference from Milk/Sample, where Approve stays
            // outside the image viewer entirely. ───────────────────────
            Positioned(
              left: 16,
              right: 16,
              bottom: 20,
              child:
                  (alreadyApproved && _nextImageIndex() >= 0)
                      // Approved here, but more images are waiting → Next
                      // (same look/spot as the Purchase Approver popup).
                      ? ElevatedButton(
                        onPressed: () => _goTo(_nextImageIndex()),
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
                      : alreadyApproved
                      ? ElevatedButton.icon(
                        onPressed: null,
                        icon: const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: _kWhite,
                        ),
                        label: const Text(
                          'Approved',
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
                      : ElevatedButton.icon(
                        onPressed:
                            (eligibleNow && _approvingId == null)
                                ? () => _handleApprove(current)
                                : null,
                        icon:
                            _approvingId == current.changeLogId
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
                          _approvingId == current.changeLogId
                              ? 'Approving…'
                              : 'Approve Product',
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
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GROCERY REVIEW SHEET  — opened by tapping a grocery-tab item card.
// Layout: tall packed image → product name → Qty / Unit → Approve button.
// This is the ONLY place the Approve action lives for the grocery tab; the
// card itself carries no image or action buttons (mirrors the order-return
// card pattern: plain card in the list, details + actions live in a sheet).
// ─────────────────────────────────────────────────────────────────────────────

void _openGroceryReviewSheet(
  BuildContext context, {
  required ChangeLogItem item,
  required Future<bool> Function(
    ChangeLogItem, {
    bool isSample,
    bool isMilk,
    bool skipConfirm,
  })
  onApprove,
  required bool canApproveNow,
  required bool alreadyApproved,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder:
        (_) => _GroceryReviewSheet(
          item: item,
          onApprove: onApprove,
          canApproveNow: canApproveNow,
          alreadyApproved: alreadyApproved,
        ),
  );
}

class _GroceryReviewSheet extends StatefulWidget {
  final ChangeLogItem item;
  final Future<bool> Function(
    ChangeLogItem, {
    bool isSample,
    bool isMilk,
    bool skipConfirm,
  })
  onApprove;
  final bool canApproveNow;
  final bool alreadyApproved;

  const _GroceryReviewSheet({
    required this.item,
    required this.onApprove,
    required this.canApproveNow,
    required this.alreadyApproved,
  });

  @override
  State<_GroceryReviewSheet> createState() => _GroceryReviewSheetState();
}

class _GroceryReviewSheetState extends State<_GroceryReviewSheet> {
  bool _approving = false;
  bool _approvedHere = false;

  Future<void> _handleApprove() async {
    if (_approving) return;
    setState(() => _approving = true);
    try {
      // Grocery tab: approve directly, no confirmation dialog.
      final ok = await widget.onApprove(widget.item, skipConfirm: true);
      if (!mounted || !ok) return;
      setState(() => _approvedHere = true);
      // After the success message: no image → close the popup;
      // has an image → stay open (button flips to "Approved").
      if (widget.item.packedImageName.isEmpty) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _approving = false);
    }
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
                    child: _PackingImage(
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

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final hasImage = item.packedImageName.isNotEmpty;
    final qtyStr = item.groceryDisplayQty; // packed_qty × qs_qty
    final unitStr = item.qsUnit.isNotEmpty ? item.qsUnit : item.unitName;

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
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
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: EdgeInsets.zero,
                  children: [
                    // ── Long/tall product image ─────────────────────────
                    GestureDetector(
                      onTap:
                          hasImage
                              ? () => _openFullScreenImage(
                                context,
                                item.packedImageName,
                              )
                              : null,
                      child:
                          hasImage
                              ? ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: _PackingImage(
                                  imageName: item.packedImageName,
                                  width: double.infinity,
                                  height: 320,
                                  fit: BoxFit.cover,
                                ),
                              )
                              : Container(
                                width: double.infinity,
                                height: 220,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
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
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── Product name ─────────────────────────────
                          Text(
                            item.productCategoryId != 'PCID_00001'
                                ? '${item.productName} (${item.productCategoryName})'
                                : item.productName,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _kInk,
                            ),
                          ),
                          const SizedBox(height: 16),
                          // ── Qty | Unit ────────────────────────────────
                          Row(
                            children: [
                              Expanded(
                                child: _DetailCol(label: 'Qty', value: qtyStr),
                              ),
                              Expanded(
                                child: _DetailCol(
                                  label: 'Unit',
                                  value: unitStr.isNotEmpty ? unitStr : '—',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // ── Approve button, pinned to the bottom ────────────────────
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child:
                        (widget.alreadyApproved || _approvedHere)
                            ? ElevatedButton.icon(
                              onPressed: null,
                              icon: const Icon(
                                Icons.check_circle_rounded,
                                size: 16,
                              ),
                              label: const Text('Approved'),
                              style: ElevatedButton.styleFrom(
                                disabledBackgroundColor: _kSuccess.withOpacity(
                                  0.45,
                                ),
                                disabledForegroundColor: _kWhite,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            )
                            : ElevatedButton.icon(
                              onPressed:
                                  (widget.canApproveNow && !_approving)
                                      ? _handleApprove
                                      : null,
                              icon:
                                  _approving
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
                                        size: 16,
                                      ),
                              label: Text(
                                _approving ? 'Approving…' : 'Approve',
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _kSuccess,
                                foregroundColor: _kWhite,
                                disabledBackgroundColor: _kSubtext,
                                disabledForegroundColor: _kWhite,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MILK PACKET BADGE  (matches ProjectionScreen._packetBadge)
// ─────────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────────
// APPROVE CONFIRM QTY CHIP  (used inside the approval confirmation dialog)
// ─────────────────────────────────────────────────────────────────────────────

class _ApproveQtyChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  const _ApproveQtyChip({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        count.toString(),
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Color(0xFF111827),
        ),
      ),
    ],
  );
}

class _MilkPacketBadge extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  const _MilkPacketBadge({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        count.toString(),
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
      const SizedBox(height: 1),
      Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Color(0xFF111827),
        ),
      ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MICRO WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _Detail extends StatelessWidget {
  final String label;
  final String value;
  const _Detail({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        '$label: ',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: _kInk,
        ),
      ),
      Text(value, style: const TextStyle(fontSize: 12, color: _kSubtext)),
    ],
  );
}

// Reusable column widget for the details grid in _ItemCard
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

// Input field used inside the milk edit bottom sheet
class _MilkEditField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  const _MilkEditField({required this.label, required this.controller});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: _kSubtext,
        ),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: _kInk,
        ),
        decoration: InputDecoration(
          contentPadding: const EdgeInsets.symmetric(
            vertical: 10,
            horizontal: 8,
          ),
          isDense: true,
          filled: true,
          fillColor: _kWhite,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _kPrimary, width: 1.5),
          ),
        ),
      ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// STEPPER ROW  (label on left, − value + on right, step = 0.25)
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
        // Label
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
        // − button
        _StepBtn(
          icon: Icons.remove_rounded,
          onTap: onDecrement,
          active: onDecrement != null,
        ),
        // Value display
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
        // + button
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

// ── Summary/status filter card — styled like payment_approver.dart's
// _StatusFilterChip (colourful counter cards that double as tab filters).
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
            const SizedBox(width: 6),
            _CountBadge(count ?? 0, color: color, dim: !selected),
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

// ─────────────────────────────────────────────────────────────────────────────
// PACKING IMAGE WIDGET  (mirrors PackingScreen._PackingImage)
// Uses packingImageProxyUrl — same proxy pattern as PackingScreen.
// Falls back to a placeholder on any network/load error.
// ─────────────────────────────────────────────────────────────────────────────

class _PackingImage extends StatefulWidget {
  final String imageName;
  final double width;
  final double height;
  final BoxFit fit;

  const _PackingImage({
    required this.imageName,
    required this.width,
    required this.height,
    required this.fit,
  });

  @override
  State<_PackingImage> createState() => _PackingImageState();
}

class _PackingImageState extends State<_PackingImage> {
  bool _failed = false;
  late final String _url;

  @override
  void initState() {
    super.initState();
    // Same minute-bucket cache-bust as PackingScreen → card + dialog share cache.
    final cacheBust = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    _url = '${ApiService.packingImageProxyUrl(widget.imageName)}?v=$cacheBust';
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return _placeholder();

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
      size: 24,
      color: _kSubtext,
    ),
  );
}

// ─── Top toast (rendered in the root overlay, above modals) ──────────────────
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
          // Centered on screen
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
