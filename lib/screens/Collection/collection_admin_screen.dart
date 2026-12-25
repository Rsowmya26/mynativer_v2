// lib/screens/admin/collection_admin_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import 'add_collection_screen.dart';
import '../LiveOrders/cart_payment_link_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODEL  — fields match the real API response
// ─────────────────────────────────────────────────────────────────────────────
class CollectionAdminItem {
  final String billId;
  final String userId;
  final String username;
  final String cr;
  final String type;
  final String billDate;
  final String staffId;
  final String staffName;
  final String paymentMode;
  final String transactionId;
  final String paymentRemarks;

  const CollectionAdminItem({
    required this.billId,
    required this.userId,
    required this.username,
    required this.cr,
    required this.type,
    required this.billDate,
    required this.staffId,
    required this.staffName,
    this.paymentMode = '',
    this.transactionId = '',
    this.paymentRemarks = '',
  });

  factory CollectionAdminItem.fromJson(Map<String, dynamic> j) =>
      CollectionAdminItem(
        billId: j['bill_id'] ?? '',
        userId: j['user_id'] ?? '',
        username: j['username'] ?? '',
        cr: j['cr']?.toString() ?? '0',
        type: j['type'] ?? '',
        billDate: j['bill_date'] ?? '',
        staffId: j['staff_id'] ?? '',
        staffName: j['staff_name'] ?? '',
        paymentMode: j['payment_mode']?.toString() ?? '',
        transactionId: j['transaction_id']?.toString() ?? '',
        paymentRemarks: j['payment_remarks']?.toString() ?? '',
      );

  double get crAmount => double.tryParse(cr) ?? 0.0;
  bool get isCollection => type == 'collection';
  bool get hasStaff => staffId.isNotEmpty;
  bool get hasPaymentMode => paymentMode.isNotEmpty;
}

class PaymentModeTotal {
  final String paymentMode;
  final double total;
  final int recordCount;

  const PaymentModeTotal({
    required this.paymentMode,
    required this.total,
    required this.recordCount,
  });

  factory PaymentModeTotal.fromJson(Map<String, dynamic> j) => PaymentModeTotal(
    paymentMode: j['payment_mode']?.toString() ?? 'Unspecified',
    total: (j['total'] as num?)?.toDouble() ?? 0.0,
    recordCount: (j['record_count'] as num?)?.toInt() ?? 0,
  );
}

class StaffTotal {
  final String staffId;
  final String staffName;
  final double total;
  final int recordCount;

  const StaffTotal({
    required this.staffId,
    required this.staffName,
    required this.total,
    required this.recordCount,
  });

  factory StaffTotal.fromJson(Map<String, dynamic> j) => StaffTotal(
    staffId: j['staff_id']?.toString() ?? '',
    staffName: j['staff_name']?.toString() ?? 'Unassigned',
    total: (j['total'] as num?)?.toDouble() ?? 0.0,
    recordCount: (j['record_count'] as num?)?.toInt() ?? 0,
  );
}

class CollectionSummary {
  final int totalRecords;
  final double totalCr;
  final double totalCollection;
  final double totalSalesReturn;
  final int uniqueUsers;
  final int uniqueStaff;
  final List<PaymentModeTotal> paymentModeTotals;
  final List<StaffTotal> staffTotals;

  const CollectionSummary({
    required this.totalRecords,
    required this.totalCr,
    required this.totalCollection,
    required this.totalSalesReturn,
    required this.uniqueUsers,
    required this.uniqueStaff,
    this.paymentModeTotals = const [],
    this.staffTotals = const [],
  });

  factory CollectionSummary.fromJson(
    Map<String, dynamic> j,
  ) => CollectionSummary(
    totalRecords: (j['total_records'] as num?)?.toInt() ?? 0,
    totalCr: (j['total_cr'] as num?)?.toDouble() ?? 0.0,
    totalCollection: (j['total_collection'] as num?)?.toDouble() ?? 0.0,
    totalSalesReturn: (j['total_sales_return'] as num?)?.toDouble() ?? 0.0,
    uniqueUsers: (j['unique_users'] as num?)?.toInt() ?? 0,
    uniqueStaff: (j['unique_staff'] as num?)?.toInt() ?? 0,
    paymentModeTotals:
        (j['payment_mode_totals'] as List? ?? [])
            .whereType<Map>()
            .map((e) => PaymentModeTotal.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
    staffTotals:
        (j['staff_totals'] as List? ?? [])
            .whereType<Map>()
            .map((e) => StaffTotal.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class CollectionAdminScreen extends StatefulWidget {
  /// When true (i.e. reached via the CRM department), the date range is
  /// restricted to the last 3 days. When false (reached via the Admin
  /// department), there is no date restriction.
  final bool isCrmMode;

  const CollectionAdminScreen({super.key, this.isCrmMode = false});

  @override
  State<CollectionAdminScreen> createState() => _CollectionAdminScreenState();
}

class _CollectionAdminScreenState extends State<CollectionAdminScreen> {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  // ── Design tokens ──────────────────────────────────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF5F7FB);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);

  // Additional colorful accents
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _pink = Color(0xFFEC4899);
  static const Color _orange = Color(0xFFF97316);
  static const Color _teal = Color(0xFF14B8A6);
  static const Color _indigo = Color(0xFF6366F1);
  static const Color _rose = Color(0xFFF43F5E);
  static const Color _amber = Color(0xFFF59E0B);
  static const Color _cyan = Color(0xFF06B6D4);

  // ── State ──────────────────────────────────────────────────────────────────
  List<CollectionAdminItem> _allHistory = [];
  List<CollectionAdminItem> _filteredHistory = [];
  CollectionSummary? _summary;

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMoreData = true;
  String _errorMessage = '';

  // Date range
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();

  // Filter state
  String _search = '';
  // The search text the currently displayed results were loaded with.
  // User matches below the payment list follow this (not the live text).
  String _appliedSearch = '';
  String _filterUserId = '';
  String _filterStaffId = '';
  String _filterPaymentMode = '';
  int _page = 1;
  final int _perPage = 20;
  int _totalRecords = 0;
  int _totalPages = 0;

  // Static payment mode options (mirrors AddCollectionScreen's list)
  static const List<String> _paymentModeOptions = [
    'Cash',
    'UPI',
    'Bank Transfer',
    'Card',
  ];

  // Dynamic filter data. _userList is fetched via _loadFilterData;
  // _staffList is derived from the loaded summary's staffTotals (see
  // _loadData) — no separate employee-list call.
  List<Map<String, dynamic>> _userList = [];
  List<Map<String, dynamic>> _staffList = [];
  bool _filterDataLoading = false;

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

  String _fmtDDMMYYYY(String raw) {
    if (raw.isEmpty) return raw;
    try {
      final datePart = raw.split(' ').first;
      final parts = datePart.split('-');
      if (parts.length != 3) return raw;
      return '${parts[2]}-${parts[1]}-${parts[0]}';
    } catch (_) {
      return raw;
    }
  }

  // Format amount in Indian comma separated format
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

  @override
  void initState() {
    super.initState();
    _loadData();
    // Users are needed so a search can also list matching customers.
    _loadFilterData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ── API: Load Data ────────────────────────────────────────────────────────
  Future<void> _loadData({bool resetPage = true}) async {
    if (!mounted) return;
    if (resetPage) {
      _page = 1;
      _allHistory.clear();
      _filteredHistory.clear();
      _hasMoreData = true;
    }
    setState(() {
      _isLoading = resetPage;
      _errorMessage = '';
      _appliedSearch = _search.trim();
    });

    try {
      final vcon = <String, dynamic>{
        'from_date': _fmtApi(_fromDate),
        'to_date': _fmtApi(_toDate),
        'page': _page,
        'limit': _perPage,
      };

      if (_search.isNotEmpty) vcon['search'] = _search;
      if (_filterUserId.isNotEmpty) vcon['user_id'] = _filterUserId;
      if (_filterStaffId.isNotEmpty) vcon['staff_id'] = _filterStaffId;
      if (_filterPaymentMode.isNotEmpty)
        vcon['payment_mode'] = _filterPaymentMode;

      final res = await _apiService.callApi(
        requestTag: 'collection_history',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          _errorMessage = content['message'] ?? 'Failed to load';
          _isLoading = false;
          _isLoadingMore = false;
        });
        return;
      }

      final raw = content['collection_history'] as List? ?? [];
      final items =
          raw
              .whereType<Map>()
              .map(
                (e) =>
                    CollectionAdminItem.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList();

      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};
      final summaryData = content['summary'] as Map<String, dynamic>? ?? {};

      setState(() {
        if (resetPage) {
          _allHistory = items;
        } else {
          _allHistory.addAll(items);
        }
        _filteredHistory = _allHistory;
        _summary =
            summaryData.isNotEmpty
                ? CollectionSummary.fromJson(summaryData)
                : null;
        // Staff filter options come straight from this response's
        // staff_totals — i.e. only staff who actually have a collection
        // record in the current range/filters — rather than the full
        // employee list. "Unassigned" (blank staff_id) is dropped since
        // it isn't a selectable staff filter.
        _staffList =
            (_summary?.staffTotals ?? const <StaffTotal>[])
                .where((s) => s.staffId.isNotEmpty)
                .map(
                  (s) => {
                    'employee_id': s.staffId,
                    'employee_name': s.staffName,
                  },
                )
                .toList();
        _totalRecords = pagination['total_records'] ?? _allHistory.length;
        _totalPages = pagination['total_pages'] ?? 0;
        _hasMoreData = _page < _totalPages;
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _loadMoreData() async {
    if (_isLoadingMore || !_hasMoreData || _isLoading) return;

    setState(() {
      _isLoadingMore = true;
    });

    _page++;
    await _loadData(resetPage: false);
  }

  // ── API: Load Filter Data ────────────────────────────────────────────────
  // Only fetches the user (customer) dropdown list — the staff filter no
  // longer calls a separate employee-list endpoint; its options are derived
  // from the current collection summary's staff_totals in _loadData.
  Future<void> _loadFilterData({VoidCallback? onUpdate}) async {
    if (_filterDataLoading) return;
    if (mounted) setState(() => _filterDataLoading = true);
    onUpdate?.call();

    try {
      final userRes = await _apiService.callApi(
        requestTag: 'user_dropdown_list',
        vcon: {'per_page': 200, 'is_active': 1},
        requireAuth: true,
      );
      final userContent = userRes['content'] as Map<String, dynamic>? ?? {};
      final userRaw =
          userContent['users'] ??
          userContent['user_list'] ??
          userContent['data'] ??
          [];
      if (userRaw is List && mounted) {
        setState(() {
          _userList =
              userRaw
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
        });
        onUpdate?.call();
      }
    } catch (_) {}

    if (mounted) setState(() => _filterDataLoading = false);
    onUpdate?.call();
  }

  // ── Search: matching users ─────────────────────────────────────────────────
  /// Customers matching the applied search (name / mobile / id). Shown below
  /// the payment records so a customer with no payment can still be opened.
  List<Map<String, dynamic>> get _matchedUsers {
    final q = _appliedSearch.toLowerCase();
    if (q.isEmpty) return const [];
    final out = <Map<String, dynamic>>[];
    for (final u in _userList) {
      final id = (u['user_id'] ?? '').toString().trim();
      if (id.isEmpty) continue;
      final name = (u['first_name'] ?? u['user_name'] ?? '').toString();
      final mobile = (u['mobile_number'] ?? '').toString();
      if (name.toLowerCase().contains(q) ||
          mobile.contains(q) ||
          id.toLowerCase().contains(q)) {
        out.add(u);
        if (out.length >= 50) break;
      }
    }
    return out;
  }

  /// Opens the Add Collection screen with this customer pre-selected.
  void _openUserCollection(Map<String, dynamic> u) {
    HapticFeedback.lightImpact();
    final id = (u['user_id'] ?? '').toString().trim();
    final name = (u['first_name'] ?? u['user_name'] ?? '').toString();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddCollectionScreen(
              isCrmMode: widget.isCrmMode,
              isFromUser: true,
              fromUserId: id,
              fromUserName: name,
            ),
      ),
    ).then((_) => _loadData());
  }

  // ── Date picker ────────────────────────────────────────────────────────────
  /// CRM mode restricts the whole range to "today and the last 3 days";
  /// Admin mode keeps the original unrestricted lower bound.
  DateTime get _minSelectableDate {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return widget.isCrmMode
        ? today.subtract(const Duration(days: 3))
        : DateTime(2024);
  }

  Future<void> _pickDate(bool isFrom) async {
    HapticFeedback.lightImpact();
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _fromDate : _toDate,
      firstDate: _minSelectableDate,
      lastDate: DateTime.now(),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _accent,
                onPrimary: _white,
                surface: _white,
                onSurface: _ink,
              ),
              dialogBackgroundColor: _white,
            ),
            child: child!,
          ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
      } else {
        _toDate = picked;
        if (_fromDate.isAfter(_toDate)) _fromDate = _toDate;
      }
    });
    _loadData();
  }

  /// True when the given picker's date is already at (or somehow before)
  /// the CRM 3-day lower bound — used to grey out and disable its
  /// "previous day" arrow. Always false in Admin mode.
  bool _isPrevDisabled(DateTime date) {
    if (!widget.isCrmMode) return false;
    final min = _minSelectableDate;
    final d = DateTime(date.year, date.month, date.day);
    return !d.isAfter(min);
  }

  void _showCrmDateLimitNotice() {
    HapticFeedback.selectionClick();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text("You're able to see only the past 3 days' records"),
        backgroundColor: _ink,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(12),
      ),
    );
  }

  void _goToPreviousDay(bool isFrom) {
    HapticFeedback.selectionClick();
    final minDate = _minSelectableDate;
    if (widget.isCrmMode) {
      final current = isFrom ? _fromDate : _toDate;
      final currentDay = DateTime(current.year, current.month, current.day);
      if (!currentDay.isAfter(minDate)) {
        _showCrmDateLimitNotice();
        return;
      }
    }
    setState(() {
      if (isFrom) {
        final next = _fromDate.subtract(const Duration(days: 1));
        _fromDate = next.isBefore(minDate) ? minDate : next;
      } else {
        final next = _toDate.subtract(const Duration(days: 1));
        _toDate = next.isBefore(minDate) ? minDate : next;
        if (_fromDate.isAfter(_toDate)) _fromDate = _toDate;
      }
    });
    _loadData();
  }

  void _goToNextDay(bool isFrom) {
    HapticFeedback.selectionClick();
    final today = DateTime.now();
    setState(() {
      if (isFrom) {
        _fromDate = _fromDate.add(const Duration(days: 1));
        if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
      } else {
        _toDate = _toDate.add(const Duration(days: 1));
        if (_toDate.isAfter(DateTime(today.year, today.month, today.day))) {
          _toDate = DateTime(today.year, today.month, today.day);
        }
      }
    });
    _loadData();
  }

  bool get isToday {
    final now = DateTime.now();
    return _toDate.year == now.year &&
        _toDate.month == now.month &&
        _toDate.day == now.day;
  }

  // ── Filter Dialog ──────────────────────────────────────────────────────────
  void _showFilterDialog() {
    HapticFeedback.lightImpact();

    String tempUserId = _filterUserId;
    String tempStaffId = _filterStaffId;
    String tempPaymentMode = _filterPaymentMode;
    String activeCategory = 'user';
    String searchQuery = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              if (!_filterDataLoading && _userList.isEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadFilterData(
                    onUpdate: () {
                      if (ctx.mounted) setModal(() {});
                    },
                  );
                });
              }

              int _catCount(String cat) {
                switch (cat) {
                  case 'user':
                    return tempUserId.isNotEmpty ? 1 : 0;
                  case 'staff':
                    return tempStaffId.isNotEmpty ? 1 : 0;
                  case 'payment':
                    return tempPaymentMode.isNotEmpty ? 1 : 0;
                  default:
                    return 0;
                }
              }

              Widget _catButton(String cat, String label) {
                final isActive = activeCategory == cat;
                final count = _catCount(cat);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setModal(() {
                      activeCategory = cat;
                      searchQuery = '';
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: isActive ? _accent : Colors.transparent,
                      border: const Border(
                        bottom: BorderSide(color: Color(0xFFF3F4F6)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  isActive ? FontWeight.w700 : FontWeight.w500,
                              color: isActive ? _white : _ink,
                            ),
                          ),
                        ),
                        if (count > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isActive ? _white : _accent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: isActive ? _accent : _white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget _radioListTile(
                String label,
                String subtitle,
                String val,
                String current,
                ValueChanged<String> onSelect,
              ) {
                final active = current == val;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(val);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFFEFF6FF) : _white,
                      border: Border(
                        bottom: const BorderSide(color: Color(0xFFF3F4F6)),
                        left: BorderSide(
                          color: active ? _accent : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight:
                                      active
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                  color: active ? _accent : _ink,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (subtitle.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _inkLight,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (active)
                          Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              color: _accent,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: _white,
                              size: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget _searchBar(ValueChanged<String> onChanged) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  child: TextField(
                    onChanged: onChanged,
                    style: const TextStyle(fontSize: 13, color: _ink),
                    decoration: InputDecoration(
                      hintText: 'Search…',
                      hintStyle: const TextStyle(
                        color: _inkLight,
                        fontSize: 13,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: _inkLight,
                        size: 16,
                      ),
                      filled: true,
                      fillColor: _surface,
                      contentPadding: const EdgeInsets.symmetric(vertical: 6),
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
                        borderSide: const BorderSide(
                          color: _accent,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                );
              }

              Widget _emptyState(String msg) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    msg,
                    style: const TextStyle(fontSize: 13, color: _inkLight),
                    textAlign: TextAlign.center,
                  ),
                ),
              );

              Widget _buildRightPanel() {
                switch (activeCategory) {
                  case 'user':
                    final filteredUsers =
                        _userList.where((u) {
                          if (searchQuery.isEmpty) return true;
                          final q = searchQuery.toLowerCase();
                          final name =
                              (u['first_name'] ?? u['user_name'] ?? '')
                                  .toString()
                                  .toLowerCase();
                          final mobile = (u['mobile_number'] ?? '').toString();
                          final id =
                              (u['user_id'] ?? '').toString().toLowerCase();
                          return name.contains(q) ||
                              mobile.contains(searchQuery) ||
                              id.contains(q);
                        }).toList();
                    return Column(
                      children: [
                        _searchBar((v) => setModal(() => searchQuery = v)),
                        Expanded(
                          child:
                              _filterDataLoading && _userList.isEmpty
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _accent,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : filteredUsers.isEmpty
                                  ? _emptyState('No users found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filteredUsers.map((u) {
                                          final id =
                                              u['user_id']?.toString().trim() ??
                                              '';
                                          if (id.isEmpty)
                                            return const SizedBox.shrink();
                                          final name =
                                              u['first_name']?.toString() ??
                                              u['user_name']?.toString() ??
                                              '';
                                          return _radioListTile(
                                            name.isNotEmpty ? name : id,
                                            id,
                                            id,
                                            tempUserId,
                                            (v) => setModal(
                                              () =>
                                                  tempUserId =
                                                      tempUserId == v ? '' : v,
                                            ),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  case 'staff':
                    final filteredStaff =
                        _staffList.where((s) {
                          if (searchQuery.isEmpty) return true;
                          final q = searchQuery.toLowerCase();
                          final name =
                              (s['employee_name'] ?? s['staff_name'] ?? '')
                                  .toString()
                                  .toLowerCase();
                          final id =
                              (s['employee_id'] ?? s['staff_id'] ?? '')
                                  .toString()
                                  .toLowerCase();
                          return name.contains(q) || id.contains(q);
                        }).toList();
                    return Column(
                      children: [
                        _searchBar((v) => setModal(() => searchQuery = v)),
                        Expanded(
                          child:
                              filteredStaff.isEmpty
                                  ? _emptyState('No staff found')
                                  : ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children:
                                        filteredStaff.map((s) {
                                          final id =
                                              (s['employee_id']?.toString() ??
                                                      s['staff_id']
                                                          ?.toString() ??
                                                      '')
                                                  .trim();
                                          if (id.isEmpty)
                                            return const SizedBox.shrink();
                                          final name =
                                              s['employee_name']?.toString() ??
                                              s['staff_name']?.toString() ??
                                              '';
                                          return _radioListTile(
                                            name.isNotEmpty ? name : id,
                                            id,
                                            id,
                                            tempStaffId,
                                            (v) => setModal(
                                              () =>
                                                  tempStaffId =
                                                      tempStaffId == v ? '' : v,
                                            ),
                                          );
                                        }).toList(),
                                  ),
                        ),
                      ],
                    );

                  case 'payment':
                    return ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children:
                          _paymentModeOptions.map((mode) {
                            return _radioListTile(
                              mode,
                              '',
                              mode,
                              tempPaymentMode,
                              (v) => setModal(
                                () =>
                                    tempPaymentMode =
                                        tempPaymentMode == v ? '' : v,
                              ),
                            );
                          }).toList(),
                    );

                  default:
                    return const SizedBox.shrink();
                }
              }

              final totalActive =
                  (tempUserId.isNotEmpty ? 1 : 0) +
                  (tempStaffId.isNotEmpty ? 1 : 0) +
                  (tempPaymentMode.isNotEmpty ? 1 : 0);

              return Container(
                height: MediaQuery.of(ctx).size.height * 0.75,
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: _border)),
                      ),
                      child: Column(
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
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [_accent, _accentDeep],
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.tune_rounded,
                                  color: _white,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                'Filter Collections',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                ),
                              ),
                              const Spacer(),
                              if (totalActive > 0)
                                GestureDetector(
                                  onTap:
                                      () => setModal(() {
                                        tempUserId = '';
                                        tempStaffId = '';
                                        tempPaymentMode = '';
                                      }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _danger.withOpacity(0.08),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: _danger.withOpacity(0.2),
                                      ),
                                    ),
                                    child: const Text(
                                      'Clear all',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: _danger,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 110,
                            color: const Color(0xFFF9FAFB),
                            child: SingleChildScrollView(
                              child: Column(
                                children: [
                                  _catButton('user', 'User'),
                                  _catButton('staff', 'Staff'),
                                  _catButton('payment', 'Payment Mode'),
                                ],
                              ),
                            ),
                          ),
                          Container(width: 1, color: _border),
                          Expanded(child: _buildRightPanel()),
                        ],
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        12,
                        16,
                        MediaQuery.of(ctx).padding.bottom + 12,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: _border)),
                      ),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                color: _inkLight,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _filterUserId = tempUserId;
                                _filterStaffId = tempStaffId;
                                _filterPaymentMode = tempPaymentMode;
                              });
                              Navigator.pop(ctx);
                              _loadData();
                            },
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
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.check_rounded,
                                    color: _white,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    totalActive > 0
                                        ? 'Apply ($totalActive)'
                                        : 'Apply Filters',
                                    style: const TextStyle(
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
                  ],
                ),
              );
            },
          ),
    );
  }

  int get _activeFilterCount {
    int n = 0;
    if (_filterUserId.isNotEmpty) n++;
    if (_filterStaffId.isNotEmpty) n++;
    if (_filterPaymentMode.isNotEmpty) n++;
    return n;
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
            _buildFilterBar(),
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _errorMessage.isNotEmpty
                      ? _buildError()
                      : _filteredHistory.isEmpty && _matchedUsers.isEmpty
                      ? _buildEmpty()
                      : _buildBody(),
            ),
          ],
        ),
      ),
    );
  }

  // ── Row detail bottom sheet ───────────────────────────────────────────────
  void _showCollectionDetail(CollectionAdminItem item) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => Container(
            decoration: const BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).padding.bottom + 20,
            ),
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_accent, _accentDeep],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.receipt_long_rounded,
                        color: _white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.username.isNotEmpty ? item.username : '—',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.billId,
                            style: const TextStyle(
                              fontSize: 11,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatIndianCurrency(item.crAmount),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: item.isCollection ? _success : _warning,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _detailRow(
                  Icons.calendar_today_rounded,
                  'Date',
                  _fmtDDMMYYYY(item.billDate),
                ),
                _detailRow(
                  Icons.payment_rounded,
                  'Payment Mode',
                  item.paymentMode.isNotEmpty ? item.paymentMode : '—',
                ),
                _detailRow(
                  Icons.confirmation_number_outlined,
                  'Transaction ID',
                  item.transactionId.isNotEmpty ? item.transactionId : '—',
                ),
                _detailRow(
                  Icons.notes_rounded,
                  'Remarks',
                  item.paymentRemarks.isNotEmpty ? item.paymentRemarks : '—',
                ),
                _detailRow(
                  Icons.person_outline_rounded,
                  'Staff',
                  item.staffName.isNotEmpty
                      ? '${item.staffName}${item.staffId.isNotEmpty ? " (${item.staffId})" : ""}'
                      : '—',
                ),
              ],
            ),
          ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: _accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: _inkLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: _ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Payment-mode-wise / staff-wise total breakdown sheet (backend-computed,
  // scoped to the selected date range + active filters — not just loaded pages) ──
  void _showSummaryInfo() {
    HapticFeedback.lightImpact();
    final paymentTotals =
        _summary?.paymentModeTotals ?? const <PaymentModeTotal>[];
    final staffTotals = _summary?.staffTotals ?? const <StaffTotal>[];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => DraggableScrollableSheet(
            initialChildSize: 0.6,
            minChildSize: 0.35,
            maxChildSize: 0.9,
            expand: false,
            builder:
                (ctx, scrollController) => Container(
                  decoration: const BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: _border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [_accent, _accentDeep],
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.insights_rounded,
                                color: _white,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Collection Breakdown',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: _ink,
                                    ),
                                  ),
                                  Text(
                                    '${_fmtDisplay(_fromDate)} – ${_fmtDisplay(_toDate)}',
                                    style: const TextStyle(
                                      fontSize: 11,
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
                                size: 20,
                              ),
                              onPressed: () => Navigator.pop(ctx),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: _border),
                      Expanded(
                        child:
                            (paymentTotals.isEmpty && staffTotals.isEmpty)
                                ? ListView(
                                  controller: scrollController,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.all(32),
                                      child: Text(
                                        'No records for this date range',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: _inkLight,
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                                : ListView(
                                  controller: scrollController,
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    14,
                                    20,
                                    24,
                                  ),
                                  children: [
                                    const Text(
                                      'Payment Mode wise Total',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    ...paymentTotals.map(
                                      (e) => _breakdownRow(
                                        e.paymentMode,
                                        e.total,
                                        e.recordCount,
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    const Text(
                                      'Staff wise Total',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    ...staffTotals.map(
                                      (e) => _breakdownRow(
                                        e.staffName,
                                        e.total,
                                        e.recordCount,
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

  Widget _breakdownRow(String label, double value, int recordCount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '$recordCount record${recordCount == 1 ? '' : 's'}',
                    style: const TextStyle(fontSize: 10, color: _inkLight),
                  ),
                ],
              ),
            ),
            Text(
              _formatIndianCurrency(value),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Razorpay collection link ────────────────────────────────────────────────
  Future<void> _openPaymentLink() async {
    HapticFeedback.lightImpact();
    final generated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CartPaymentLinkScreen.collection()),
    );
    // a link was generated → refresh the list
    if (generated == true && mounted) _loadData();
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
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_accent, _accentDeep, _purple],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.account_balance_wallet_rounded,
              color: _white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Collections',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          // Page info
          if (_totalRecords > 0) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${_allHistory.length}/$_totalRecords',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _accent,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          GestureDetector(
            onTap: _showSummaryInfo,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.insights_rounded,
                color: _accent,
                size: 17,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Razorpay payment-link button
          Tooltip(
            message: 'Razorpay payment link',
            child: GestureDetector(
              onTap: _openPaymentLink,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.link_rounded, color: _white, size: 18),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Filter Bar ─────────────────────────────────────────────────────────────
  Widget _buildFilterBar() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _datePicker(_fromDate, true)),
              const SizedBox(width: 8),
              Expanded(child: _datePicker(_toDate, false)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  style: const TextStyle(fontSize: 14, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Search payments or users…',
                    hintStyle: const TextStyle(color: _inkLight, fontSize: 14),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: _accent,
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
                                _loadData();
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
                  onChanged: (v) => setState(() => _search = v),
                  onSubmitted: (_) => _loadData(),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _showFilterDialog,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient:
                        _activeFilterCount > 0
                            ? const LinearGradient(
                              colors: [_accent, _accentDeep],
                            )
                            : LinearGradient(
                              colors: [
                                _accentSoft,
                                _accentSoft.withOpacity(0.5),
                              ],
                            ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        color: _activeFilterCount > 0 ? _white : _accent,
                        size: 20,
                      ),
                      if (_activeFilterCount > 0)
                        Positioned(
                          right: 6,
                          top: 6,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: const BoxDecoration(
                              color: _white,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '$_activeFilterCount',
                                style: const TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  color: _accent,
                                ),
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
        ],
      ),
    );
  }

  Widget _datePicker(DateTime date, bool isFrom) {
    final prevDisabled = _isPrevDisabled(date);
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap:
                prevDisabled
                    ? _showCrmDateLimitNotice
                    : () => _goToPreviousDay(isFrom),
            child: Opacity(
              opacity: prevDisabled ? 0.35 : 1,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                child: Icon(
                  Icons.chevron_left_rounded,
                  size: 18,
                  color: prevDisabled ? _inkLighter : _accent,
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => _pickDate(isFrom),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.calendar_today_rounded, size: 11, color: _accent),
                  const SizedBox(width: 5),
                  Text(
                    _fmtDisplay(date),
                    style: const TextStyle(
                      fontSize: 13,
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            onTap: () => _goToNextDay(isFrom),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: isFrom ? _accent : (isToday ? _inkLighter : _accent),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Stats Strip ────────────────────────────────────────────────────────────
  Widget _buildStatsStrip() {
    if (_summary == null) return const SizedBox.shrink();
    final s = _summary!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          _statCard(
            'Total',
            _formatIndianCurrency(s.totalCr),
            _accent,
            Icons.attach_money_rounded,
          ),
          const SizedBox(width: 6),
          _statCard(
            'Collection',
            _formatIndianCurrency(s.totalCollection),
            _success,
            Icons.arrow_downward_rounded,
          ),
          const SizedBox(width: 6),
          _statCard(
            'Returns',
            _formatIndianCurrency(s.totalSalesReturn),
            _warning,
            Icons.arrow_upward_rounded,
          ),
          const SizedBox(width: 6),
          _statCard('Users', '${s.uniqueUsers}', _purple, Icons.people_rounded),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color, color.withOpacity(0.7)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.2),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: _white),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: _white,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: _white,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ── Body ───────────────────────────────────────────────────────────────────
  Widget _buildSectionHeader(IconData icon, String label, {double top = 10}) {
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 2),
      child: Row(
        children: [
          Icon(icon, size: 16, color: _accent),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(child: Divider(color: _border, height: 1)),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final matchedUsers = _matchedUsers;
    final n = _filteredHistory.length;
    // Layout: [Payments header] [payment cards…] [Users header] [user cards…]
    // [footer — "all caught up" / load more — always last]
    final h = n > 0 ? 1 : 0;
    final userExtra = matchedUsers.isEmpty ? 0 : matchedUsers.length + 1;
    final footerIndex = h + n + userExtra;
    return Column(
      children: [
        _buildStatsStrip(),
        Expanded(
          child: RefreshIndicator(
            color: _accent,
            onRefresh: () => _loadData(),
            child: ListView.separated(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: footerIndex + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                if (i == footerIndex) return _buildLoadMoreFooter();
                if (h == 1 && i == 0) {
                  return _buildSectionHeader(
                    Icons.receipt_long_rounded,
                    'Payments ($_totalRecords)',
                    top: 2,
                  );
                }
                final r = i - h;
                if (r < n) {
                  final item = _filteredHistory[r];
                  return _CollectionCard(
                    item: item,
                    serialNo: r + 1,
                    // S.No circle -> details popup
                    onSerialTap: () => _showCollectionDetail(item),
                    // anywhere else on the card -> Add Collection (prefilled)
                    onTap:
                        () => _openUserCollection({
                          'user_id': item.userId,
                          'first_name': item.username,
                        }),
                  );
                }
                final k = r - n;
                if (k == 0) {
                  return _buildSectionHeader(
                    Icons.people_alt_rounded,
                    'Users (${matchedUsers.length})',
                  );
                }
                final u = matchedUsers[k - 1];
                return _UserSearchCard(
                  name: (u['first_name'] ?? u['user_name'] ?? '').toString(),
                  userId: (u['user_id'] ?? '').toString(),
                  mobile: (u['mobile_number'] ?? '').toString(),
                  onTap: () => _openUserCollection(u),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  // ── Load More footer button ───────────────────────────────────────────────
  Widget _buildLoadMoreFooter() {
    if (!_hasMoreData) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'You\u2019re all caught up — that\u2019s every record for this range.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: _inkLight),
        ),
      );
    }
    return GestureDetector(
      onTap: _isLoadingMore ? null : _loadMoreData,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Center(
          child:
              _isLoadingMore
                  ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: _accent,
                      strokeWidth: 2,
                    ),
                  )
                  : const Text(
                    'Load More',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _accent,
                    ),
                  ),
        ),
      ),
    );
  }

  // ── Shimmer ────────────────────────────────────────────────────────────────
  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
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
                  colors: [_danger.withOpacity(0.1), _orange.withOpacity(0.1)],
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
              'Could not load collections',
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
              onTap: _loadData,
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
              child: Icon(Icons.inbox_rounded, color: _accent, size: 36),
            ),
            const SizedBox(height: 16),
            const Text(
              'No collection records',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${_fmtDisplay(_fromDate)} – ${_fmtDisplay(_toDate)}',
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            if (_filterUserId.isNotEmpty ||
                _filterStaffId.isNotEmpty ||
                _filterPaymentMode.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Filtered by: ${[if (_filterUserId.isNotEmpty) 'User $_filterUserId', if (_filterStaffId.isNotEmpty) 'Staff $_filterStaffId', if (_filterPaymentMode.isNotEmpty) _filterPaymentMode].join(' & ')}',
                style: TextStyle(fontSize: 12, color: _accent),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// COLLECTION CARD
// ─────────────────────────────────────────────────────────────────────────────
class _CollectionCard extends StatelessWidget {
  final CollectionAdminItem item;
  final int serialNo;
  final VoidCallback? onTap;
  final VoidCallback? onSerialTap;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);

  const _CollectionCard({
    required this.item,
    required this.serialNo,
    this.onTap,
    this.onSerialTap,
  });

  Color get _typeColor => item.isCollection ? _success : _warning;

  String get _shortUserId {
    final id = item.userId;
    return id.length > 8 ? id.substring(id.length - 8) : id;
  }

  String _fmtDDMMYYYY(String raw) {
    if (raw.isEmpty) return raw;
    try {
      final datePart = raw.split(' ').first;
      final parts = datePart.split('-');
      if (parts.length != 3) return raw;
      return '${parts[2]}-${parts[1]}-${parts[0]}';
    } catch (_) {
      return raw;
    }
  }

  String _formatIndianCurrency(String amount) {
    try {
      final value = double.tryParse(amount) ?? 0.0;
      final formatted = value.toStringAsFixed(2);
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
    } catch (_) {
      return '₹$amount';
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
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
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // S.No circle — tap opens the details popup
              GestureDetector(
                onTap: onSerialTap,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_accent, _accentDeep],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: _accent.withOpacity(0.2),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      '$serialNo',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _white,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      item.username.isNotEmpty ? item.username : '—',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (_shortUserId.isNotEmpty)
                          Text(
                            _shortUserId,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: _inkLight,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (item.billDate.isNotEmpty) ...[
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 10,
                            color: _inkLight,
                          ),
                          Text(
                            _fmtDDMMYYYY(item.billDate),
                            style: const TextStyle(
                              fontSize: 11,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 38,
                child: Center(
                  child: Text(
                    _formatIndianCurrency(item.cr),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _typeColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// USER SEARCH CARD  (customer matched by search — tap opens Add Collection)
// ─────────────────────────────────────────────────────────────────────────────
class _UserSearchCard extends StatelessWidget {
  final String name;
  final String userId;
  final String mobile;
  final VoidCallback onTap;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);

  const _UserSearchCard({
    required this.name,
    required this.userId,
    required this.mobile,
    required this.onTap,
  });

  String get _shortUserId =>
      userId.length > 8 ? userId.substring(userId.length - 8) : userId;

  @override
  Widget build(BuildContext context) {
    final title = name.isNotEmpty ? name : userId;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque, // whole card is tappable
      child: Container(
        padding: const EdgeInsets.all(14),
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
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: _accentSoft,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  title.isNotEmpty ? title[0].toUpperCase() : '?',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _accent,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (mobile.isNotEmpty) mobile,
                      if (_shortUserId.isNotEmpty) _shortUserId,
                    ].join('  •  '),
                    style: const TextStyle(fontSize: 11, color: _inkLight),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: _inkLight),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER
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
          height: 90,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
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
                  mainAxisAlignment: MainAxisAlignment.center,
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
                      width: 180,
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
                width: 60,
                height: 20,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
