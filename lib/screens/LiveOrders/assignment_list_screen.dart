// lib/screens/operations/assignment_list_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// ASSIGNMENT LIST SCREEN
//
// Opened by tapping a manual-cluster card on ManageTripScreen (tapping the
// small info icon next to the cluster name instead opens the existing
// cluster-details popup — this screen is for the card tap itself).
//
// API (web PHP endpoint, same acon/vcon/redir contract as the rest of the
// app — ApiService.callApi() injects `redir` + `acon` automatically):
//
//   • routine_eligible_orders → paginated list of approved, unclustered
//     orders that are eligible for routine/manual cluster assignment
//     (vcon: { date, page, per_page })
//
// The main thing each card needs to surface:
//   • routine_cluster_eligible — whether the order can be auto/routine
//     assigned to a cluster
//   • cluster_assignment_type — "routine" or "manual"
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS (matches ManageTripScreen / OrderReturnScreen)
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
// MODEL
// ─────────────────────────────────────────────────────────────────────────────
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
  final String teamId;
  final String teamName;
  final String orderSource;
  final int itemsCount;
  final double orderValue;
  final bool isApproved;
  final String? deliveryClusterId;
  final bool routineClusterEligible;
  final String clusterAssignmentType; // "routine" | "manual"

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
    this.teamId = '',
    this.teamName = '',
    this.orderSource = '',
    this.itemsCount = 0,
    this.orderValue = 0,
    this.isApproved = false,
    this.deliveryClusterId,
    this.routineClusterEligible = false,
    this.clusterAssignmentType = '',
  });

  bool get isManualOnly => clusterAssignmentType.toLowerCase() == 'manual';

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
    teamId: j['team_id']?.toString() ?? '',
    teamName: j['team_name']?.toString() ?? '',
    orderSource: j['order_source']?.toString() ?? '',
    itemsCount: int.tryParse(j['items_count']?.toString() ?? '') ?? 0,
    orderValue: double.tryParse(j['order_value']?.toString() ?? '') ?? 0,
    isApproved: j['is_approved'] == true,
    deliveryClusterId:
        (j['delivery_cluster_id']?.toString().isNotEmpty ?? false)
            ? j['delivery_cluster_id'].toString()
            : null,
    routineClusterEligible: j['routine_cluster_eligible'] == true,
    clusterAssignmentType: j['cluster_assignment_type']?.toString() ?? '',
  );
}

// Lightweight option model for the "Assign to Manual Cluster" dropdown —
// sourced from get_manual_cluster (content.manual_clusters_list).
class ManualClusterOption {
  final String manualClusterId; // e.g. "MCL_00018" — sent as cluster_id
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
  // Context only (which manual cluster the user tapped from) — the
  // routine_eligible_orders endpoint itself is not cluster-scoped, it just
  // returns approved/unclustered orders eligible for assignment on a date.
  final String? clusterId;
  final String? clusterName;

  const AssignmentListScreen({
    super.key,
    this.initialDate,
    this.clusterId,
    this.clusterName,
  });

  @override
  State<AssignmentListScreen> createState() => _AssignmentListScreenState();
}

class _AssignmentListScreenState extends State<AssignmentListScreen> {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  // ── State ──────────────────────────────────────────────────────────────
  List<AssignmentOrder> _orders = [];
  bool _isLoading = false;
  String _errorMessage = '';

  DateTime? _selectedDate;
  String _search = '';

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
    _selectedDate = widget.initialDate ?? DateTime.now();
    _loadOrders();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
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

  bool _isToday(DateTime d) {
    final now = DateTime.now();
    return d.year == now.year && d.month == now.month && d.day == now.day;
  }

  String _fmtCurrency(double amount) {
    final formatted = amount.toStringAsFixed(0);
    final length = formatted.length;
    if (length <= 3) return '₹$formatted';
    final lastThree = formatted.substring(length - 3);
    final remaining = formatted.substring(0, length - 3);
    final withCommas = remaining.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{2})+(?!\d))'),
      (match) => '${match[1]},',
    );
    return '₹$withCommas$lastThree';
  }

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
  void _toggleSelected(AssignmentOrder order) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedGuoruIds.contains(order.guoruId)) {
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

  // ═══════════════════════════════════════════════════════════════════════
  // API: assign_manual_cluster (both "manual" and "routine" flows use the
  // same request tag — only manual_cluster + cluster_id differ)
  // ═══════════════════════════════════════════════════════════════════════
  //
  // Manual: one call — cluster_id = the manual cluster chosen in the
  //         dropdown, guoru_ids = every selected order, manual_cluster: true.
  //
  // Routine: each order already carries its own eligible cluster in
  //         user_cluster_id. Selected orders can legitimately belong to
  //         different clusters, so they're grouped by user_cluster_id and
  //         one call is fired per group, each with manual_cluster: false.
  //         Orders that aren't routine_cluster_eligible are skipped.
  Future<void> _submitAssignment({
    required bool isManual,
    String? manualClusterId,
  }) async {
    final selected =
        _orders.where((o) => _selectedGuoruIds.contains(o.guoruId)).toList();
    if (selected.isEmpty) return;

    setState(() => _isAssigning = true);

    try {
      int successCount = 0;
      int failedCount = 0;
      final errors = <String>[];

      if (isManual) {
        if (manualClusterId == null || manualClusterId.isEmpty) {
          throw Exception('Please select a manual cluster');
        }
        final res = await _apiService.callApi(
          requestTag: 'assign_manual_cluster',
          vcon: {
            'cluster_id': manualClusterId,
            'guoru_ids': [for (final o in selected) o.guoruId],
            'manual_cluster': true,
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
      } else {
        final groups = <String, List<String>>{};
        for (final o in selected) {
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

  // ── Assign modal ───────────────────────────────────────────────────────
  void _openAssignModal() {
    if (_selectedGuoruIds.isEmpty) {
      _showSnack('Select at least one order to assign', success: false);
      return;
    }
    HapticFeedback.lightImpact();
    final selectedOrders =
        _orders.where((o) => _selectedGuoruIds.contains(o.guoruId)).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => _AssignSheet(
            selectedOrders: selectedOrders,
            fetchManualClusters: _fetchManualClusters,
            onSubmit: _submitAssignment,
          ),
    );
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
        ),
      ),
      floatingActionButton:
          _selectedGuoruIds.isNotEmpty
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

  // ── AppBar ─────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: _white,
        border: const Border(bottom: BorderSide(color: _border)),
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
                gradient: LinearGradient(
                  colors: [
                    _accent.withOpacity(0.1),
                    _accentDeep.withOpacity(0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: _accent,
                size: 19,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Assignment List',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.3,
                  ),
                ),
                if ((widget.clusterName ?? '').isNotEmpty)
                  Text(
                    'From "${widget.clusterName}"',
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
          ),
          if (_selectedGuoruIds.isNotEmpty)
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                _clearSelection();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${_selectedGuoruIds.length} selected',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _accent,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.close_rounded, size: 14, color: _accent),
                  ],
                ),
              ),
            ),
          if (_totalPages > 1) ...[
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
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _searchController,
            style: const TextStyle(fontSize: 14, color: _ink),
            decoration: InputDecoration(
              hintText: 'Search order id or customer…',
              hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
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
            onChanged: _onSearchChanged,
          ),
          if (_totalRecords > 0) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '$_totalRecords order${_totalRecords == 1 ? '' : 's'} eligible for assignment',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _inkLight,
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
    return GestureDetector(
      onTap: () => _toggleSelected(order),
      child: Container(
        decoration: BoxDecoration(
          color: selected ? _accentSoft : _white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? _accent : _border,
            width: selected ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header: checkbox/avatar, name, id, order source ──────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    child:
                        selected
                            ? Container(
                              key: const ValueKey('checked'),
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: _accent,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                size: 19,
                                color: _white,
                              ),
                            )
                            : Container(
                              key: const ValueKey('serial'),
                              width: 34,
                              height: 34,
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
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: _white,
                                  ),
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
                          order.userName.isNotEmpty ? order.userName : '—',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                            letterSpacing: -0.2,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          order.guoruId.isNotEmpty ? order.guoruId : '—',
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (order.orderSource.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _accentSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        order.orderSource,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: _accent,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Container(height: 1, color: _border),
              const SizedBox(height: 10),
              // ── Mobile · slot · area/city ────────────────────────────────
              Row(
                children: [
                  Icon(Icons.call_outlined, size: 13, color: _accent),
                  const SizedBox(width: 4),
                  Text(
                    order.mobileNumber.isNotEmpty ? order.mobileNumber : '—',
                    style: const TextStyle(fontSize: 11.5, color: _inkLight),
                  ),
                  const SizedBox(width: 12),
                  const Icon(
                    Icons.schedule_rounded,
                    size: 13,
                    color: _inkLight,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    order.deliverySlot.isNotEmpty ? order.deliverySlot : '—',
                    style: const TextStyle(fontSize: 11.5, color: _inkLight),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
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
                      style: const TextStyle(fontSize: 11.5, color: _inkLight),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(height: 1, color: _border),
              const SizedBox(height: 10),
              // ── Items · value · placed time ─────────────────────────────
              Row(
                children: [
                  const Icon(
                    Icons.inventory_2_outlined,
                    size: 13,
                    color: _inkLight,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${order.itemsCount} items',
                    style: const TextStyle(fontSize: 11.5, color: _inkLight),
                  ),
                  const SizedBox(width: 12),
                  const Icon(
                    Icons.access_time_rounded,
                    size: 13,
                    color: _inkLight,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _fmtTime(order.orderPlacedOn),
                    style: const TextStyle(fontSize: 11.5, color: _inkLight),
                  ),
                  const Spacer(),
                  Text(
                    _fmtCurrency(order.orderValue),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // ── Main: routine-eligible + assignment-type pills ──────────
              Row(
                children: [
                  Expanded(child: _eligibilityPill(order)),
                  const SizedBox(width: 8),
                  Expanded(child: _assignmentTypePill(order)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _eligibilityPill(AssignmentOrder order) {
    final eligible = order.routineClusterEligible;
    final color = eligible ? _success : _warning;
    final bg = eligible ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7);
    final fg = eligible ? const Color(0xFF047857) : const Color(0xFF92400E);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            eligible ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              eligible ? 'Routine Eligible' : 'Not Eligible',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _assignmentTypePill(AssignmentOrder order) {
    final isManual = order.isManualOnly;
    final color = isManual ? _accentDeep : _indigo;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isManual ? Icons.pan_tool_alt_outlined : Icons.alt_route_rounded,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              isManual ? 'Manual Assignment' : 'Routine Assignment',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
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
// ASSIGN SHEET — "Assign" bottom sheet: Manual vs Routine cluster assignment
// ─────────────────────────────────────────────────────────────────────────────
class _AssignSheet extends StatefulWidget {
  final List<AssignmentOrder> selectedOrders;
  final Future<List<ManualClusterOption>> Function() fetchManualClusters;
  final Future<void> Function({required bool isManual, String? manualClusterId})
  onSubmit;

  const _AssignSheet({
    required this.selectedOrders,
    required this.fetchManualClusters,
    required this.onSubmit,
  });

  @override
  State<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends State<_AssignSheet> {
  bool _isManual = true; // "Manual" tab selected by default
  bool _submitting = false;

  Future<List<ManualClusterOption>>? _manualClustersFuture;
  ManualClusterOption? _selectedCluster;

  @override
  void initState() {
    super.initState();
    _manualClustersFuture = widget.fetchManualClusters();
  }

  // Orders eligible for routine assignment, grouped by their existing
  // user_cluster_id — mirrors the grouping done server-side per call.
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
    final count = widget.selectedOrders.length;
    final canSubmit =
        !_submitting &&
        (_isManual ? _selectedCluster != null : _routineGroups.isNotEmpty);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Assign $count Order${count == 1 ? '' : 's'}',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Choose how these orders should be assigned to a cluster',
              style: TextStyle(fontSize: 12, color: _inkLight),
            ),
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
                          _isManual
                              ? 'Assign to Manual Cluster'
                              : 'Assign to Routine Cluster${_routineGroups.length > 1 ? 's' : ''}',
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
                  '${entry.key} · ${entry.value.length} order${entry.value.length == 1 ? '' : 's'}',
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
