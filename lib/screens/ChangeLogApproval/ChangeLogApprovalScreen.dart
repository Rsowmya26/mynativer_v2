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

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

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

  const ChangeLogGroup({
    required this.guoruId,
    required this.userName,
    required this.userId,
    required this.items,
    this.totalOrderValue,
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
  // Mirrors PackingScreen._loadSlots exactly: get_slots → auto-pick the slot
  // that "now" falls into → then load the change-log list.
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
      // If slots fail to load, fall back to "All Slots" so the screen still works.
      if (mounted) setState(() => _slotsLoading = false);
    }
    _loadChangeLog();
  }

  /// Picks the slot that "now" falls inside; if now is between slots, picks
  /// the most recently started one; if before every slot, picks the earliest.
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

  // ── API 1: get_change_log_approver_history ────────────────────────────────
  // vcon: { change_log_date, slot_id, approval_status, page, per_page }
  Future<void> _loadChangeLog({int? page, bool silent = false}) async {
    final targetPage = page ?? _currentPage;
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
          _rawChangeLogList = [];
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
  Future<void> _approve(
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
      if (!confirm) return;
    }

    setState(() => _loading = true);

    try {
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
          'status': 'Start',
          'is_approved': '1',
          'approved_staff_id': _employeeId,
          'approved_staff_name': _employeeName,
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
      } else {
        _showSnack('Product approved successfully', _kSuccess);
        _loadChangeLog(silent: true);
      }
    } catch (e) {
      setState(() => _loading = false);
      _showSnack(e.toString().replaceFirst('Exception: ', ''), _kDanger);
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
  Future<void> _showMilkEditSheet(ChangeLogItem item) async {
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
                                _fmtVal(computedQty),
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
          totalOrderValue: double.tryParse(
            raw['total_order_value']?.toString() ?? '',
          ),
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
  bool _canApprove(ChangeLogItem item) =>
      item.status == 'Start' && item.isApproved == '0';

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
    final totalQtyStr =
        totalQty == totalQty.truncateToDouble()
            ? totalQty.toInt().toString()
            : totalQty.toStringAsFixed(2);

    final requestedQtyStr = () {
      final n =
          double.tryParse(
            item.requestedQty.isNotEmpty ? item.requestedQty : item.qty,
          ) ??
          0;
      return n == n.truncateToDouble()
          ? n.toInt().toString()
          : n.toStringAsFixed(2);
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

  void _showSnack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(fontWeight: FontWeight.w600, color: _kWhite),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: _buildAppBar(),
      body: TabBarView(
        controller: _outerTabController,
        children: [
          _buildAllOrdersTab(),
          const StageOrdersTab(stageName: 'Packing Approval'),
        ],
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

  AppBar _buildAppBar() {
    final onAllOrdersTab = _outerTabController.index == 0;

    return AppBar(
      backgroundColor: _kWhite,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
        onPressed: () => Navigator.pop(context),
      ),
      title: const Text(
        'Packing Approval',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: _kInk,
          letterSpacing: -0.3,
        ),
      ),
      actions: [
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
          const SizedBox(width: 4),
        ],
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(45),
        child: Column(
          children: [
            Container(
              color: _kWhite,
              child: TabBar(
                controller: _outerTabController,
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
                  Tab(text: 'All Orders'),
                  Tab(text: 'Approved Orders'),
                ],
              ),
            ),
            Container(height: 1, color: _kBorder),
          ],
        ),
      ),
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
                        // → next day
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedDate = _selectedDate.add(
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
          // ── Row 3: Approval-status quick filter — equal-width rectangle
          // cards filling the row ────────────────────────────────────────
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

  String get _selectedSlotLabel {
    if (_selectedSlotId.isEmpty) return 'All Slots';
    final match = _slots.where((s) => s.slotId == _selectedSlotId);
    return match.isNotEmpty ? match.first.slotName : 'All Slots';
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
    final selectedIndex = _tabController.index;
    final count =
        _loaded
            ? _countItems(tab: ['milk', 'grocery', 'sampleMilk'][selectedIndex])
            : 0;

    Widget tabLabel(String label, int index) {
      final isSelected = selectedIndex == index;
      return Tab(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label),
            if (isSelected) ...[const SizedBox(width: 6), _CountBadge(count)],
          ],
        ),
      );
    }

    return Container(
      color: _kWhite,
      child: TabBar(
        controller: _tabController,
        onTap: (_) => _onTabChanged(),
        labelColor: _kPrimary,
        unselectedLabelColor: _kSubtext,
        indicatorColor: _kPrimary,
        isScrollable: false,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        tabs: [
          tabLabel('Milk', 0),
          tabLabel('Grocery', 1),
          tabLabel('Sample', 2),
        ],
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
  final Future<void> Function(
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

  static String _currency(double v) => '₹${v.toStringAsFixed(2)}';

  String get _shortUserId =>
      group.userId.length > 5 ? group.userId.substring(5) : group.userId;

  double get _groupTotal =>
      group.totalOrderValue ??
      group.items.fold<double>(
        0,
        (sum, it) => sum + (double.tryParse(it.price) ?? 0),
      );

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

  @override
  Widget build(BuildContext context) {
    // Grocery tab gets the order_return-style card: compact item rows +
    // footer, whole card taps open a single swipeable "all products" sheet.
    if (!isMilkTab && !isSampleTab) {
      return _buildGroceryCard(context);
    }
    return _buildMilkOrSampleCard(context);
  }

  // ── GROCERY TAB — order_return-style card ─────────────────────────────
  Widget _buildGroceryCard(BuildContext context) {
    final isPaid =
        group.items.isNotEmpty && group.items.first.amountReceivedPackage;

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
              // ── Header: serial avatar, name + id, aggregate status pill ─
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
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                group.userId.isNotEmpty ? _shortUserId : '—',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: _kSubtext,
                                  fontWeight: FontWeight.w500,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _groupStatusLabel,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _groupStatusColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Guoru ID + "- Paid/Unpaid" (plain colored text, no badge)
                    // on the left · item-count badge on the right.
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.tag_rounded,
                                size: 13,
                                color: _kSubtext,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: RichText(
                                  overflow: TextOverflow.ellipsis,
                                  text: TextSpan(
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: _kSubtext,
                                    ),
                                    children: [
                                      TextSpan(text: group.guoruId),
                                      TextSpan(
                                        text: isPaid ? ' - Paid' : ' - Unpaid',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: isPaid ? _kSuccess : _kDanger,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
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
              // ── Footer: total across the group ───────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        'Total',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _kSubtext,
                        ),
                      ),
                    ),
                    Text(
                      _currency(_groupTotal),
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

  void _openProductsSheet(BuildContext context, {required int initialIndex}) {
    HapticFeedback.lightImpact();
    _openGroceryProductsSheet(
      context,
      items: group.items,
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
                // Items: single item → full-width card (unchanged).
                // Multiple items in the same user/guoru group → horizontal
                // swipeable row instead of stacking vertically.
                if (group.items.length > 1)
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cardWidth = constraints.maxWidth * 0.86;
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (int i = 0; i < group.items.length; i++)
                              Padding(
                                padding: EdgeInsets.only(
                                  right: i == group.items.length - 1 ? 0 : 10,
                                ),
                                child: SizedBox(
                                  width: cardWidth,
                                  child: _ItemCard(
                                    item: group.items[i],
                                    onApprove: onApprove,
                                    onUpdate: onUpdate,
                                    statusText: statusText,
                                    statusColor: statusColor,
                                    canApprove: canApprove,
                                    hasPackingInfo: hasPackingInfo,
                                    isSampleTab: isSampleTab,
                                    isMilkTab: isMilkTab,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  )
                else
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

  Widget _itemRow(BuildContext context, int index) {
    final item = widget.items[index];
    final priceVal = double.tryParse(item.price) ?? 0;
    final qtyVal =
        double.tryParse(item.qty.isNotEmpty ? item.qty : item.requestedQty) ??
        0;
    final qtyStr =
        qtyVal == qtyVal.roundToDouble()
            ? qtyVal.toInt().toString()
            : qtyVal.toStringAsFixed(2);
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
              item.productCategoryId != 'PCID_00001'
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

// ─────────────────────────────────────────────────────────────────────────────
// ITEM CARD  (matches PHP's guoru-item layout)
// ─────────────────────────────────────────────────────────────────────────────

class _ItemCard extends StatelessWidget {
  final ChangeLogItem item;
  final Future<void> Function(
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
    final showActions = canApprove(item);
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
                          return Text(
                            'Qty: ${_fmt(item.qty)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: qtyColor,
                            ),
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
                  child: Text(
                    item.productCategoryId != 'PCID_00001'
                        ? '${item.productName} (${item.productCategoryName})'
                        : item.productName,
                    style: const TextStyle(
                      fontSize: 16,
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
                    value: _fmt(item.requestedQty),
                  ),
                ),
                Expanded(
                  child: _DetailCol(
                    label: 'Packed Qty',
                    value: _fmt(item.packedQty),
                  ),
                ),
                Expanded(
                  child: _DetailCol(
                    label: 'Price',
                    value: '₹${priceVal.toStringAsFixed(2)}',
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
            // Milk tab — Approve only (no cancel, no packing validation)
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
      if (item.type.toLowerCase().contains('package')) {
        // Package products are not editable — tapping the card shows a snack
        return GestureDetector(
          onTap: () {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: const Text(
                    'Package product — quantity cannot be edited',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _kWhite,
                    ),
                  ),
                  backgroundColor: _kSubtext,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  duration: const Duration(seconds: 2),
                ),
              );
          },
          child: cardContent,
        );
      }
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

  static String _fmt(String val) {
    final n = double.tryParse(val) ?? 0;
    return n.toStringAsFixed(2);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GROCERY PRODUCTS SHEET — opened by tapping the GROUP card (or any item row
// inside it). Shows every product in the group as one swipeable page each
// (image, name, qty/unit, its own Approve button) — a single modal for the
// whole group instead of one modal per product.
// ─────────────────────────────────────────────────────────────────────────────

void _openGroceryProductsSheet(
  BuildContext context, {
  required List<ChangeLogItem> items,
  required int initialIndex,
  required Future<void> Function(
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
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder:
        (_) => _GroceryProductsSheet(
          items: items,
          initialIndex: initialIndex,
          onApprove: onApprove,
          canApprove: canApprove,
          hasPackingInfo: hasPackingInfo,
          statusText: statusText,
          statusColor: statusColor,
        ),
  );
}

class _GroceryProductsSheet extends StatefulWidget {
  final List<ChangeLogItem> items;
  final int initialIndex;
  final Future<void> Function(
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

  const _GroceryProductsSheet({
    required this.items,
    required this.initialIndex,
    required this.onApprove,
    required this.canApprove,
    required this.hasPackingInfo,
    required this.statusText,
    required this.statusColor,
  });

  @override
  State<_GroceryProductsSheet> createState() => _GroceryProductsSheetState();
}

class _GroceryProductsSheetState extends State<_GroceryProductsSheet> {
  late final PageController _pageController;
  late int _index;
  // Which changeLogId is currently mid-approve — only that page's button spins.
  String? _approvingId;
  // Locally-tracked approvals — widget.items is a snapshot taken when the
  // sheet opened, so item.isApproved never updates on its own after a
  // successful call. We track approved ids here so the UI (and the
  // advance/close logic below) reflects approvals made during this sheet's
  // lifetime without waiting on the parent list to reload.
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

  bool get _eligibleForApprovalNow {
    final item = widget.items[_index];
    return widget.canApprove(item) &&
        !_isApproved(item) &&
        widget.hasPackingInfo(item) &&
        item.eligibleForApproval;
  }

  Future<void> _handleApprove(ChangeLogItem item) async {
    if (_approvingId != null) return;
    setState(() => _approvingId = item.changeLogId);
    try {
      // Grocery tab: approve directly, no confirmation dialog.
      await widget.onApprove(item, skipConfirm: true);
      if (!mounted) return;
      setState(() => _approvedIds.add(item.changeLogId));
      _advanceToNextPendingOrClose();
    } finally {
      if (mounted) setState(() => _approvingId = null);
    }
  }

  /// After a product is approved: jump to the next still-pending product in
  /// this sheet (checking forward first, then wrapping back). If none is
  /// left, every product here has been approved, so close the sheet.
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
    // Nothing left to approve in this sheet.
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

  Widget _buildPage(ChangeLogItem item) {
    final hasImage = item.packedImageName.isNotEmpty;
    final qtyStr = _ItemCard._fmt(
      item.qsQty.isNotEmpty ? item.qsQty : item.requestedQty,
    );
    final unitStr = item.qsUnit.isNotEmpty ? item.qsUnit : item.unitName;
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
                        child: _PackingImage(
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
                      item.productCategoryId != 'PCID_00001'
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _DetailCol(label: 'Qty', value: qtyStr)),
                  Expanded(
                    child: _DetailCol(
                      label: 'Unit',
                      value: unitStr.isNotEmpty ? unitStr : '—',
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
              if (item.canceled == '1' && item.cancelReason.isNotEmpty) ...[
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
              if (!widget.hasPackingInfo(item)) ...[
                const SizedBox(height: 14),
                const Text(
                  'Cannot approve: Packing information is missing',
                  style: TextStyle(fontSize: 11, color: _kSubtext),
                ),
              ] else if (!item.eligibleForApproval &&
                  item.isApproved != '1') ...[
                const SizedBox(height: 14),
                const Text(
                  'Not eligible for approval yet',
                  style: TextStyle(fontSize: 11, color: _kSubtext),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final current = items[_index];
    final alreadyApproved = _isApproved(current);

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
          // ── Page dots (only if a handful of products — else just the
          // counter above carries the position) ───────────────────────────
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
          // ── Approve button for the CURRENT page's product, pinned ───────
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: SizedBox(
                width: double.infinity,
                child:
                    alreadyApproved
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
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        )
                        : ElevatedButton.icon(
                          onPressed:
                              (_eligibleForApprovalNow && _approvingId == null)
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
                                  : const Icon(Icons.check_rounded, size: 16),
                          label: Text(
                            _approvingId == current.changeLogId
                                ? 'Approving…'
                                : 'Approve',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kSuccess,
                            foregroundColor: _kWhite,
                            disabledBackgroundColor: _kSubtext,
                            disabledForegroundColor: _kWhite,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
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
  required Future<void> Function(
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
  final Future<void> Function(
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

  Future<void> _handleApprove() async {
    if (_approving) return;
    setState(() => _approving = true);
    try {
      // Grocery tab: approve directly, no confirmation dialog.
      await widget.onApprove(widget.item, skipConfirm: true);
      if (mounted) Navigator.pop(context);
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
    final qtyStr = _ItemCard._fmt(
      item.qsQty.isNotEmpty ? item.qsQty : item.requestedQty,
    );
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
                        widget.alreadyApproved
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

// ── Approval-status quick filter chip (mirrors PackingScreen._FilterChip) ──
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
