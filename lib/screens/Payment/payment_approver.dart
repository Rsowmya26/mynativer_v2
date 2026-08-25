// lib/screens/Payment/payment_approver.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// PAYMENT APPROVER SCREEN
//
// API used:
//   • approval_list  → paginated payment approval list, grouped by user (guoru_id)
//   • update_payment_approved_status → approve all items for a user
//
// UX:
//   • Status tabs with live counters (All / Requested / Approved / Pending)
//   • Date picker with prev/next day arrows + "Today" jump
//   • Debounced search
//   • Page-based pagination
//   • Each user card shows their products with quantities and amounts
//   • Approve button appears only if not all items are approved
//   • After approval, card updates to show "Approved" badge
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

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
const Color _cyan = Color(0xFF06B6D4);
const Color _purple = Color(0xFF8B5CF6);

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

/// Individual product/item in a payment approval record
class PaymentItem {
  final String productId;
  final String productName;
  final double qty;
  final double price;
  final double totalAmount;
  final bool paymentApproved;
  final String date;
  final String noon;

  const PaymentItem({
    required this.productId,
    required this.productName,
    required this.qty,
    required this.price,
    required this.totalAmount,
    this.paymentApproved = false,
    this.date = '',
    this.noon = '',
  });

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;
  static bool _bool(dynamic v) => v?.toString()?.toLowerCase() == 'true';

  factory PaymentItem.fromJson(Map<String, dynamic> j) => PaymentItem(
    productId: j['product_id']?.toString() ?? '',
    productName: j['product_name']?.toString() ?? '',
    qty: _num(j['qty']),
    price: _num(j['price']),
    totalAmount: _num(j['total_amount']),
    paymentApproved: _bool(j['payment_approved']),
    date: j['date']?.toString() ?? '',
    noon: j['noon']?.toString() ?? '',
  );
}

/// User/group record containing multiple items
class PaymentApproverUser {
  final String userId;
  final String guoruId;
  final String name;
  final String orderPlacedOn;
  final String statusCode;
  final List<PaymentItem> records;

  const PaymentApproverUser({
    required this.userId,
    required this.guoruId,
    required this.name,
    this.orderPlacedOn = '',
    this.statusCode = '',
    required this.records,
  });

  double get totalAmount =>
      records.fold(0.0, (sum, item) => sum + item.totalAmount);
  int get itemCount => records.length;
  bool get allApproved =>
      statusCode.toUpperCase() == 'APPROVED' ||
      records.every((item) => item.paymentApproved);

  factory PaymentApproverUser.fromJson(Map<String, dynamic> j) {
    final paymentStatus =
        (j['payment_status'] as Map?)?.cast<String, dynamic>() ?? {};
    return PaymentApproverUser(
      userId: j['user_id']?.toString() ?? '',
      guoruId: j['guoru_id']?.toString() ?? '',
      name: j['name']?.toString() ?? '',
      orderPlacedOn: j['order_placed_on']?.toString() ?? '',
      statusCode: paymentStatus['status_code']?.toString() ?? '',
      records:
          (j['records'] as List? ?? [])
              .whereType<Map>()
              .map((e) => PaymentItem.fromJson(Map<String, dynamic>.from(e)))
              .toList(),
    );
  }
}

/// A single payment-mode breakdown row (e.g. Gpay, Cash, Unknown)
class PaymentModeSummary {
  final String mode;
  final int orderCount;
  final double totalValue;
  final double percentage;

  const PaymentModeSummary({
    required this.mode,
    required this.orderCount,
    required this.totalValue,
    required this.percentage,
  });

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;

  factory PaymentModeSummary.fromJson(Map<String, dynamic> j) =>
      PaymentModeSummary(
        mode: j['payment_mode']?.toString() ?? 'Unknown',
        orderCount: int.tryParse(j['order_count']?.toString() ?? '') ?? 0,
        totalValue: _num(j['total_value']),
        percentage: _num(j['percentage_of_total']),
      );
}

/// Summary counts for status tabs + payment-mode breakdown
class PaymentSummary {
  final int total;
  final int requested;
  final int approved;
  final int pending;
  final double totalValue;
  final List<PaymentModeSummary> byMode;

  const PaymentSummary({
    this.total = 0,
    this.requested = 0,
    this.approved = 0,
    this.pending = 0,
    this.totalValue = 0,
    this.byMode = const [],
  });

  static double _num(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0.0;

  /// [content] is the top-level unwrapped API response body — the fields we
  /// need ("total_orders", "payment_summary") live there, not in a nested
  /// "summary" object.
  factory PaymentSummary.fromContent(Map<String, dynamic> content) {
    final paymentSummary =
        (content['payment_summary'] as Map?)?.cast<String, dynamic>() ?? {};
    return PaymentSummary(
      total:
          int.tryParse(content['total_orders']?.toString() ?? '') ??
          int.tryParse(paymentSummary['total_orders']?.toString() ?? '') ??
          0,
      totalValue: _num(paymentSummary['total_value']),
      byMode:
          (paymentSummary['by_mode'] as List? ?? [])
              .whereType<Map>()
              .map(
                (e) =>
                    PaymentModeSummary.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STATUS TAB CONFIG
// ─────────────────────────────────────────────────────────────────────────────

class _StatusTab {
  final String actionType;
  final String label;
  final IconData icon;
  final Color color;
  final int Function(PaymentSummary) count;

  const _StatusTab(
    this.actionType,
    this.label,
    this.icon,
    this.color,
    this.count,
  );
}

final List<_StatusTab> _kStatusTabs = [
  _StatusTab('all', 'Total', Icons.grid_view_rounded, _accent, (s) => s.total),
  _StatusTab(
    'requested',
    'Requested',
    Icons.assignment_return_rounded,
    _warning,
    (s) => s.requested,
  ),
  _StatusTab(
    'approved',
    'Approved',
    Icons.task_alt_rounded,
    _success,
    (s) => s.approved,
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
// PAYMENT STATUS PILL (top-right corner of each card)
// ─────────────────────────────────────────────────────────────────────────────

class _PaymentStatusMeta {
  final String label;
  final IconData icon;
  final Color color;
  const _PaymentStatusMeta(this.label, this.icon, this.color);
}

_PaymentStatusMeta _paymentStatusMeta(String code) {
  switch (code.toUpperCase()) {
    case 'WAITING_APPROVAL':
      return const _PaymentStatusMeta(
        'Requested',
        Icons.assignment_return_rounded,
        _warning,
      );
    case 'APPROVED':
      return const _PaymentStatusMeta(
        'Approved',
        Icons.task_alt_rounded,
        _success,
      );
    default:
      return const _PaymentStatusMeta(
        'Pending',
        Icons.hourglass_empty_rounded,
        _inkLight,
      );
  }
}

class _PaymentStatusPill extends StatelessWidget {
  final String statusCode;
  const _PaymentStatusPill({required this.statusCode});

  @override
  Widget build(BuildContext context) {
    final meta = _paymentStatusMeta(statusCode);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          meta.label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: meta.color,
          ),
        ),
        const SizedBox(width: 4),
        Icon(meta.icon, size: 15, color: meta.color),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class PaymentApproverScreen extends StatefulWidget {
  const PaymentApproverScreen({super.key});

  @override
  State<PaymentApproverScreen> createState() => _PaymentApproverScreenState();
}

class _PaymentApproverScreenState extends State<PaymentApproverScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'PaymentApprover';
  final ApiService _apiService = ApiService();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _listScrollController = ScrollController();
  Timer? _searchDebounce;

  // ── State ──────────────────────────────────────────────────────────────────
  List<PaymentApproverUser> _users = [];
  PaymentSummary _summary = const PaymentSummary();

  bool _isLoading = false;
  String _errorMessage = '';

  DateTime? _selectedDate;
  String _search = '';
  String _actionType = 'all';
  String _noon = 'AM'; // AM or PM

  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 25;

  String? _processingUserId;

  // ── Logged-in employee context ───────────────────────────────────────────
  // Loaded from session (SharedPreferences) via ApiService.getEmployeeProfile()
  String _currentEmployeeId = '';
  String _currentEmployeeName = '';

  // ── Helpers ────────────────────────────────────────────────────────────────

  String _fmtApi(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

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

  String _formatIndianCurrency(double amount) {
    final formatted = amount.toStringAsFixed(2);
    final parts = formatted.split('.');
    final integerPart = parts[0];
    final decimalPart = parts.length > 1 ? '.${parts[1]}' : '';
    final length = integerPart.length;
    if (length <= 3) return '₹$integerPart$decimalPart';
    final lastThree = integerPart.substring(length - 3);
    final remaining = integerPart.substring(0, length - 3);
    final remainingWithCommas = remaining.replaceAllMapped(
      RegExp(r'(\d{1,2})(?=(\d{2})+(?!\d))'),
      (match) => '${match[1]},',
    );
    return '₹$remainingWithCommas,$lastThree$decimalPart';
  }

  String _fmtQty(double qty) =>
      qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _loadCurrentEmployee();
    _loadPaymentApprovers();
  }

  /// Pulls the logged-in employee's id/name from the session
  /// (SharedPreferences, saved at login) instead of using any hardcoded value.
  Future<void> _loadCurrentEmployee() async {
    final profile = await _apiService.getEmployeeProfile();
    if (!mounted) return;
    setState(() {
      _currentEmployeeId = profile['employee_id']?.toString() ?? '';
      _currentEmployeeName = profile['name']?.toString() ?? '';
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _listScrollController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  // ── API Calls ──────────────────────────────────────────────────────────────

  Future<void> _loadPaymentApprovers({bool silent = false}) async {
    if (!mounted) return;

    // On a silent reload (e.g. right after approving) we keep the list
    // mounted instead of swapping to the shimmer state, so the ListView's
    // scroll offset is preserved and the user isn't bounced back to top.
    final double? savedOffset =
        silent && _listScrollController.hasClients
            ? _listScrollController.offset
            : null;

    setState(() {
      if (!silent) _isLoading = true;
      _errorMessage = '';
    });

    try {
      final vcon = <String, dynamic>{
        'action_type': _actionType,
        if (_selectedDate != null) 'projection_date': _fmtApi(_selectedDate!),
        'projection_noon': _noon,
        'search': _search,
        'page': _currentPage,
        'per_page': _perPage,
      };

      final res = await _apiService.callApi(
        requestTag: 'approval_list',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      print('🟢 Payment Approver Response keys: ${res.keys}');

      // API responses are wrapped as { acon: {...}, content: {...} }.
      // Unwrap "content" before reading error/message/delivery_list/etc.
      final content = (res['content'] as Map?)?.cast<String, dynamic>() ?? res;

      if (content['error'] == true) {
        setState(() {
          _errorMessage =
              content['message']?.toString() ??
              'Failed to load payment approvals';
          _isLoading = false;
          _users = [];
        });
        return;
      }

      // Parse response - same structure as Kotlin
      final rawUsers = content['delivery_list'] as List? ?? [];
      print('🟢 Raw users count: ${rawUsers.length}');

      final users = <PaymentApproverUser>[];
      for (var item in rawUsers) {
        try {
          if (item is Map) {
            users.add(
              PaymentApproverUser.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        } catch (e) {
          print('🔴 Error parsing user: $e');
        }
      }

      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};

      setState(() {
        _users = users;
        _summary = PaymentSummary.fromContent(content);
        _currentPage =
            int.tryParse(
              pagination['current_page']?.toString() ??
                  pagination['page']?.toString() ??
                  '',
            ) ??
            _currentPage;
        _totalPages =
            int.tryParse(pagination['total_pages']?.toString() ?? '') ?? 1;
        _totalRecords =
            int.tryParse(pagination['total_records']?.toString() ?? '') ??
            users.length;
        _isLoading = false;
      });

      // Restore the scroll offset the user was at before a silent reload,
      // once the list has finished rebuilding with the fresh data.
      if (savedOffset != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_listScrollController.hasClients) return;
          final maxExtent = _listScrollController.position.maxScrollExtent;
          _listScrollController.jumpTo(
            savedOffset.clamp(0, maxExtent).toDouble(),
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      print('🔴 Error in _loadPaymentApprovers: $e');
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _users = [];
      });
    }
  }

  Future<void> _approveUser(PaymentApproverUser user) async {
    if (_currentEmployeeId.isEmpty || _currentEmployeeName.isEmpty) {
      _showSnack(
        'Could not verify your session. Please re-login and try again.',
        success: false,
      );
      return;
    }

    final confirmed = await _showApproveConfirmation(user);
    if (!confirmed || !mounted) return;

    setState(() => _processingUserId = user.userId);

    try {
      final vcon = <String, dynamic>{
        'projection_date': _selectedDate != null ? _fmtApi(_selectedDate!) : '',
        'projection_noon': _noon,
        'user_id': user.userId,
        'guoru_id': user.guoruId,
        'employee_id': _currentEmployeeId,
        'employee_name': _currentEmployeeName,
      };

      final res = await _apiService.callApi(
        requestTag: 'update_payment_approved_status',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      if (res['error'] == true) {
        _showSnack(
          res['message']?.toString() ?? 'Failed to approve payment',
          success: false,
        );
        return;
      }

      _showSnack(res['message']?.toString() ?? 'Payment approved successfully');
      await _loadPaymentApprovers(silent: true);
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    } finally {
      if (mounted) setState(() => _processingUserId = null);
    }
  }

  Future<bool> _showApproveConfirmation(PaymentApproverUser user) async {
    return await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: _white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text(
              'Approve Payment',
              style: TextStyle(fontWeight: FontWeight.w800, color: _ink),
            ),
            contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Are you sure you want to approve payment for ${user.name}?',
                    style: const TextStyle(color: _inkLight, fontSize: 13.5),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    constraints: BoxConstraints(
                      // Cap the item list so long orders scroll instead of
                      // pushing the dialog (and its action buttons) off-screen.
                      maxHeight: MediaQuery.of(context).size.height * 0.35,
                    ),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Scrollbar(
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(right: 4),
                        child: Column(
                          children: [
                            for (int i = 0; i < user.records.length; i++) ...[
                              _buildConfirmationItem(user.records[i]),
                              if (i != user.records.length - 1)
                                const Divider(height: 1, color: _border),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 1, color: _border),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text(
                        'Total',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _formatIndianCurrency(user.totalAmount),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: _accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel', style: TextStyle(color: _inkLight)),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _success,
                  foregroundColor: _white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Approve'),
              ),
            ],
          ),
    ).then((value) => value ?? false);
  }

  Widget _buildConfirmationItem(PaymentItem item) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${_fmtQty(item.qty)}x',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: _accent,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              item.productName,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            _formatIndianCurrency(item.totalAmount),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
        ],
      ),
    );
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

  // ── Navigation helpers ────────────────────────────────────────────────────

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage || _isLoading)
      return;
    HapticFeedback.selectionClick();
    setState(() => _currentPage = page);
    _loadPaymentApprovers();
  }

  void _selectTab(_StatusTab tab) {
    if (tab.actionType == _actionType) return;
    HapticFeedback.selectionClick();
    setState(() {
      _actionType = tab.actionType;
      _currentPage = 1;
    });
    _loadPaymentApprovers();
  }

  void _onSearchChanged(String v) {
    _search = v;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadPaymentApprovers();
    });
  }

  void _changeDate(int days) {
    setState(() {
      _selectedDate =
          _selectedDate?.add(Duration(days: days)) ?? DateTime.now();
      _currentPage = 1;
    });
    _loadPaymentApprovers();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildDateFilterBar(),
            _buildStatusTabs(),
            _buildSummaryStrip(),
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _errorMessage.isNotEmpty
                      ? _buildError()
                      : _users.isEmpty
                      ? _buildEmpty()
                      : _buildList(),
            ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ──────────────────────────────────────────────────────────────────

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
          const Expanded(
            child: Text(
              'Payment Approver',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (_totalPages > 1) ...[
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_left_rounded,
                size: 26,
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
                size: 26,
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

  // ── Date Filter Bar ──────────────────────────────────────────────────────

  Widget _buildDateFilterBar() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Date nav (prev / date / next) + AM/PM segmented toggle
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: _border),
                      borderRadius: BorderRadius.circular(12),
                      color: _surface,
                    ),
                    child: Row(
                      children: [
                        // ← prev day
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30),
                          icon: const Icon(
                            Icons.chevron_left_rounded,
                            size: 22,
                            color: _accent,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            _changeDate(-1);
                          },
                        ),
                        // Centre: calendar icon + date (tappable → date picker)
                        Expanded(
                          child: GestureDetector(
                            onTap: _showDatePicker,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 14,
                                  color: _accent,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _selectedDate != null
                                      ? _fmtDisplay(_selectedDate!)
                                      : 'Select Date',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: _ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // → next day
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30),
                          icon: const Icon(
                            Icons.chevron_right_rounded,
                            size: 22,
                            color: _accent,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            _changeDate(1);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // AM / PM toggle
              SizedBox(
                height: 44,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: _border),
                    borderRadius: BorderRadius.circular(12),
                    color: _surface,
                  ),
                  child: Row(
                    children:
                        ['AM', 'PM']
                            .map(
                              (s) => GestureDetector(
                                onTap: () {
                                  if (_noon == s) return;
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _noon = s;
                                    _currentPage = 1;
                                  });
                                  _loadPaymentApprovers();
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  alignment: Alignment.center,
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        _noon == s
                                            ? _accent
                                            : Colors.transparent,
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Text(
                                    s,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _noon == s ? _white : _inkLight,
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Row 2: Search
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            style: const TextStyle(fontSize: 13, color: _ink),
            decoration: InputDecoration(
              hintText: 'Search by name or product…',
              hintStyle: const TextStyle(fontSize: 13, color: _inkLight),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 18,
                color: _inkLight,
              ),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _searchController,
                builder:
                    (_, val, __) =>
                        val.text.isNotEmpty
                            ? GestureDetector(
                              onTap: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                              child: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: _inkLight,
                              ),
                            )
                            : const SizedBox.shrink(),
              ),
              filled: true,
              fillColor: _surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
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
        ],
      ),
    );
  }

  // ── Status Tabs ──────────────────────────────────────────────────────────

  Widget _buildStatusTabs() {
    return Container(
      decoration: BoxDecoration(
        color: _white,
        border: const Border(bottom: BorderSide(color: _border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Row(
        children:
            _kStatusTabs.map((tab) {
              final isActive = tab.actionType == _actionType;
              final isLast = tab == _kStatusTabs.last;
              // Only the "Total" tab shows its numeric value; the rest act as
              // plain filter buttons.
              final showValue = tab.actionType == 'all';
              final count = tab.count(_summary);
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: isLast ? 0 : 8),
                  child: GestureDetector(
                    onTap: () => _selectTab(tab),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color:
                            isActive ? tab.color.withOpacity(0.10) : _surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isActive ? tab.color : _border,
                          width: isActive ? 1.4 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            tab.icon,
                            size: 14,
                            color: isActive ? tab.color : _inkLight,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              tab.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isActive ? tab.color : _ink,
                              ),
                            ),
                          ),
                          if (showValue) ...[
                            const SizedBox(width: 5),
                            Text(
                              '($count)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: isActive ? tab.color : _inkLight,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
      ),
    );
  }

  // ── Summary Strip (total orders + total value → tap for mode breakdown) ──

  Widget _buildSummaryStrip() {
    return GestureDetector(
      onTap: _showPaymentModeSheet,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: _accentSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _accent.withOpacity(0.22)),
        ),
        child: Row(
          children: [
            const Icon(Icons.receipt_long_rounded, size: 16, color: _accent),
            const SizedBox(width: 8),
            Text(
              '${_summary.total} orders',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const SizedBox(width: 6),
            const Text('•', style: TextStyle(color: _inkLighter, fontSize: 12)),
            const SizedBox(width: 6),
            Text(
              _formatIndianCurrency(_summary.totalValue),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: _accent,
              ),
            ),
            const Spacer(),
            const Icon(Icons.chevron_right_rounded, size: 18, color: _accent),
          ],
        ),
      ),
    );
  }

  IconData _paymentModeIcon(String mode) {
    final m = mode.toLowerCase();
    if (m.contains('gpay') || m.contains('upi') || m.contains('phonepe')) {
      return Icons.qr_code_2_rounded;
    }
    if (m.contains('cash')) return Icons.payments_rounded;
    if (m.contains('card')) return Icons.credit_card_rounded;
    if (m.contains('bank') || m.contains('neft') || m.contains('imps')) {
      return Icons.account_balance_rounded;
    }
    return Icons.help_outline_rounded;
  }

  Future<void> _showPaymentModeSheet() async {
    HapticFeedback.lightImpact();
    await showModalBottomSheet(
      context: context,
      backgroundColor: _white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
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
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Payment Summary',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_summary.total} orders  •  ${_formatIndianCurrency(_summary.totalValue)}',
                  style: const TextStyle(fontSize: 12.5, color: _inkLight),
                ),
                const SizedBox(height: 16),
                if (_summary.byMode.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No payment mode data',
                        style: TextStyle(fontSize: 13, color: _inkLight),
                      ),
                    ),
                  )
                else
                  for (final mode in _summary.byMode) _paymentModeRow(mode),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _paymentModeRow(PaymentModeSummary mode) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(
              color: _accentSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(_paymentModeIcon(mode.mode), size: 16, color: _accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mode.mode,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${mode.orderCount} orders',
                  style: const TextStyle(fontSize: 11.5, color: _inkLight),
                ),
              ],
            ),
          ),
          Text(
            _formatIndianCurrency(mode.totalValue),
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: _accent,
            ),
          ),
        ],
      ),
    );
  }

  // ── List ───────────────────────────────────────────────────────────────────

  Widget _buildList() {
    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadPaymentApprovers,
      child: ListView.separated(
        controller: _listScrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        itemCount: _users.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          final user = _users[i];
          final serial = (_currentPage - 1) * _perPage + i + 1;
          return _PaymentUserCard(
            user: user,
            serialNo: serial,
            formatCurrency: _formatIndianCurrency,
            onApprove: () => _approveUser(user),
            isProcessing: _processingUserId == user.userId,
          );
        },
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
                gradient: LinearGradient(
                  colors: [_danger.withOpacity(0.1), _warning.withOpacity(0.1)],
                ),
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
              'Could not load payment approvals',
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
              onTap: _loadPaymentApprovers,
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
                  boxShadow: [
                    BoxShadow(
                      color: _accent.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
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
    final tab = _kStatusTabs.firstWhere(
      (t) => t.actionType == _actionType,
      orElse: () => _kStatusTabs.first,
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [_accentSoft, _purple.withOpacity(0.1)],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.payment_rounded,
                color: _accent,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No ${tab.label.toLowerCase()} payments',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _selectedDate != null ? _fmtDisplay(_selectedDate!) : 'All dates',
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            if (_search.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Filtered by: "$_search"',
                style: const TextStyle(fontSize: 12, color: _accent),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Date Picker ───────────────────────────────────────────────────────────

  Future<void> _showDatePicker() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder:
          (dCtx, child) => Theme(
            data: Theme.of(dCtx).copyWith(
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
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        _currentPage = 1;
      });
      _loadPaymentApprovers();
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PAYMENT USER CARD
// ─────────────────────────────────────────────────────────────────────────────

class _PaymentUserCard extends StatefulWidget {
  final PaymentApproverUser user;
  final int serialNo;
  final String Function(double) formatCurrency;
  final VoidCallback onApprove;
  final bool isProcessing;

  const _PaymentUserCard({
    required this.user,
    required this.serialNo,
    required this.formatCurrency,
    required this.onApprove,
    this.isProcessing = false,
  });

  @override
  State<_PaymentUserCard> createState() => _PaymentUserCardState();
}

class _PaymentUserCardState extends State<_PaymentUserCard> {
  static const int _collapsedCount = 2;
  bool _expanded = false;

  PaymentApproverUser get user => widget.user;
  int get serialNo => widget.serialNo;
  String Function(double) get formatCurrency => widget.formatCurrency;
  VoidCallback get onApprove => widget.onApprove;
  bool get isProcessing => widget.isProcessing;

  // Formats "2026-07-17 10:08:47 PM" → "17 Jul 2026 10:08 PM"
  String _fmtOrderPlacedOn(String raw) {
    if (raw.isEmpty) return '';
    try {
      final parts = raw.trim().split(' ');
      if (parts.length < 3) return raw;
      final dateParts = parts[0].split('-');
      if (dateParts.length != 3) return raw;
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
      final year = dateParts[0];
      final monthIdx = int.tryParse(dateParts[1]) ?? 0;
      final day = dateParts[2];
      final mon =
          (monthIdx >= 1 && monthIdx <= 12)
              ? months[monthIdx - 1]
              : dateParts[1];
      final timeSegments = parts[1].split(':');
      final hhmm =
          timeSegments.length >= 2
              ? '${timeSegments[0]}:${timeSegments[1]}'
              : parts[1];
      final ampm = parts[2];
      return '$day $mon $year $hhmm $ampm';
    } catch (_) {
      return raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ───────────────────────────────────────────────────────
          Container(
            width: double.infinity,
            color: _white,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_accent, _accentDeep],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: [
                      BoxShadow(
                        color: _accent.withOpacity(0.22),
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
                        color: _white,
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
                              user.name.isNotEmpty ? user.name : '—',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _PaymentStatusPill(statusCode: user.statusCode),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.userId.length > 5
                            ? user.userId.substring(5)
                            : user.userId,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _inkLight,
                          fontWeight: FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: _border),

          // ── Items ────────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // guoru_id — icon + value only, no label, shown above the first product
                if (user.guoruId.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.confirmation_number_outlined,
                          size: 12,
                          color: _inkLighter,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            user.guoruId,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _inkLight,
                              letterSpacing: 0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                () {
                  final bool canCollapse =
                      user.records.length > _collapsedCount;
                  final int visibleCount =
                      (!canCollapse || _expanded)
                          ? user.records.length
                          : _collapsedCount;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (int i = 0; i < visibleCount; i++)
                        _PaymentItemRow(
                          item: user.records[i],
                          formatCurrency: formatCurrency,
                        ),
                      if (canCollapse)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _expanded = !_expanded);
                          },
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2, bottom: 10),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _expanded
                                      ? Icons.keyboard_arrow_up_rounded
                                      : Icons.add_circle_outline_rounded,
                                  size: 14,
                                  color: _accent,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _expanded
                                      ? 'Show less'
                                      : '${user.records.length - _collapsedCount} more',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: _accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                }(),
              ],
            ),
          ),

          // ── Footer ──────────────────────────────────────────────────────
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Divider(height: 1, color: _border),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                Text(
                  _fmtOrderPlacedOn(user.orderPlacedOn),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: _inkLighter,
                  ),
                ),
                const Spacer(),
                const Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatCurrency(user.totalAmount),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: _accent,
                  ),
                ),
              ],
            ),
          ),

          // ── Action Button ──────────────────────────────────────────────
          if (!user.allApproved)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: GestureDetector(
                onTap: isProcessing ? null : onApprove,
                child: Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_success, Color(0xFF059669)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: _success.withOpacity(0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child:
                      isProcessing
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _white,
                            ),
                          )
                          : const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 16,
                                color: _white,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Approve Payment',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _white,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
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
// PAYMENT ITEM ROW
// ─────────────────────────────────────────────────────────────────────────────

class _PaymentItemRow extends StatelessWidget {
  final PaymentItem item;
  final String Function(double) formatCurrency;

  const _PaymentItemRow({required this.item, required this.formatCurrency});

  String _fmtQty(double qty) =>
      qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${_fmtQty(item.qty)}x',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: _accent,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              item.productName,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 54,
            child: Text(
              formatCurrency(item.price),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: _inkLight,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 58,
            child: Text(
              formatCurrency(item.totalAmount),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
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
          height: 160,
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
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 120,
                          height: 13,
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 160,
                          height: 10,
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 80,
                    height: 20,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(width: double.infinity, height: 1, color: c),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 12,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  Container(
                    width: 50,
                    height: 12,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 60,
                    height: 12,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 12,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 12,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  Container(
                    width: 50,
                    height: 12,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 60,
                    height: 12,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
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
