// lib/screens/expense/expense_list_screen.dart
// Day Book: single date filter in the app bar, "Load More" pagination.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import 'expense_add_screen.dart';
import 'expense_edit_screen.dart';
import 'ExpenseCategoryScreen.dart';
import '../LiveOrders/cart_payment_link_screen.dart';
import '../Collection/add_collection_screen.dart'; // TODO: adjust path if different

// ─── Design Tokens (same as ExpenseReportScreen) ──────────────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB);
const Color _kSuccess = Color(0xFF16A34A);
const Color _kDanger = Color(0xFFDC2626);
const Color _kAccentBg = Color(0xFFEFF6FF);
const Color _kSuccessBg = Color(0xFFECFDF3);
const Color _kDangerBg = Color(0xFFFEF3F2);
const Color _kLabel = Color(0xFF475467);

class ExpenseListScreen extends StatefulWidget {
  const ExpenseListScreen({super.key});

  @override
  State<ExpenseListScreen> createState() => _ExpenseListScreenState();
}

class _ExpenseListScreenState extends State<ExpenseListScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Accounts';
  @override
  String getAnalyticsPageName() => 'ExpenseList';

  final _api = ApiService();

  // Single selected day – sent to the API as both from & to date.
  DateTime _selectedDate = DateTime.now();

  List<dynamic> _expenses = [];
  Map<String, dynamic>? _balanceSummary;
  bool _loading = true;
  bool _loadingMore = false; // "Load More" button spinner
  bool _fabOpen = false; // speed-dial (Add Expense / Add Collection)
  String? _error;

  // Permission from the `expense_access` API. Blocked until the API says yes.
  bool _canAddExpense = false;

  int _currentPage = 1;
  final int _perPage = 10;
  int _totalRecords = 0;
  int _totalPages = 1;
  int _requestId = 0;

  static final DateTime _minDate = DateTime(2020);

  // ── Search + filters (all sent to the backend) ──────────────────────────
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  static const Duration _searchDelay = Duration(milliseconds: 400);
  String _search = '';

  String _fType = 'all'; // all | credit | debit
  String _fMode = ''; // cash | gpay | cheque | upi | other
  String _fCategoryId = '';
  String _fCategoryName = '';
  String _fCategoryType = ''; // suggestion_type of the chosen category
  String _fSubId = '';
  String _fSubName = '';

  // Same modes as the Add Expense screen.
  static const List<String> _modeOptions = [
    'cash',
    'gpay',
    'cheque',
    'upi',
    'other',
  ];

  // Dynamic filter data (loaded when the filter sheet opens)
  List<Map<String, dynamic>> _categoryList = [];
  List<Map<String, String>> _subList = [];
  String _subListFor = ''; // category id the _subList belongs to
  bool _catLoading = false;
  bool _catTried = false; // avoid retry loop if the category call fails
  bool _subLoading = false;

  int get _activeFilterCount =>
      (_fType != 'all' ? 1 : 0) +
      (_fMode.isNotEmpty ? 1 : 0) +
      (_fCategoryId.isNotEmpty ? 1 : 0) +
      (_fSubId.isNotEmpty ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadExpenseAccess();
  }

  /// Asks the server whether this employee may add expenses.
  /// Fails closed: any error / missing flag => "not allowed".
  Future<void> _loadExpenseAccess() async {
    try {
      final data = await _api.callApi(
        requestTag: 'expense_access',
        vcon: {},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) throw Exception(content['message']);

      final d = content['data'] as Map<String, dynamic>? ?? {};
      final access = d['access'] as Map<String, dynamic>? ?? {};
      final allowed =
          _toBool(d['can_add_expense']) || _toBool(access['add_expense']);

      if (!mounted) return;
      setState(() => _canAddExpense = allowed);
    } catch (_) {
      if (!mounted) return;
      setState(() => _canAddExpense = false);
    }
  }

  bool _toBool(dynamic v) =>
      v == true ||
      v?.toString().toLowerCase() == 'true' ||
      v?.toString() == '1';

  void _showNotAllowed() {
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.lock_outline_rounded, color: Colors.white, size: 18),
              SizedBox(width: 8),
              Expanded(child: Text('You are not allowed to add expenses')),
            ],
          ),
          backgroundColor: _kInk,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String v) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(_searchDelay, () {
      final q = v.trim();
      if (!mounted || q == _search) return;
      _search = q;
      _loadData();
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    if (_search.isEmpty) {
      setState(() {});
      return;
    }
    _search = '';
    _loadData();
  }

  // ── Data ────────────────────────────────────────────────────────────────
  Map<String, dynamic> _vcon(int page) {
    final v = <String, dynamic>{
      'date_from': _fmtIso(_selectedDate),
      'date_to': _fmtIso(_selectedDate),
      'from_date': _fmtIso(_selectedDate),
      'to_date': _fmtIso(_selectedDate),
      'page': page,
      'per_page': _perPage,
    };
    if (_search.isNotEmpty) v['search'] = _search;
    if (_fType != 'all') v['type'] = _fType;
    if (_fMode.isNotEmpty) v['mode_of_payment'] = _fMode;
    if (_fCategoryId.isNotEmpty) v['category_id'] = _fCategoryId;
    if (_fSubId.isNotEmpty) v['sub_category_id'] = _fSubId;
    return v;
  }

  /// Loads page 1 for the selected date (replaces what is on screen).
  Future<void> _loadData() async {
    final reqId = ++_requestId;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
      _currentPage = 1;
    });
    try {
      final data = await _api.callApi(
        requestTag: 'get_expense',
        vcon: _vcon(1),
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) throw Exception(content['message']);

      final pag = content['pagination'] as Map<String, dynamic>? ?? {};
      final totalRecords =
          int.tryParse(pag['total_records']?.toString() ?? '0') ?? 0;
      final totalPages =
          int.tryParse(pag['total_pages']?.toString() ?? '') ??
          (totalRecords / _perPage).ceil().clamp(1, 1 << 30);

      if (!mounted || reqId != _requestId) return;
      setState(() {
        _expenses = content['data'] as List? ?? [];
        _balanceSummary = content['balance_summary'] as Map<String, dynamic>?;
        _totalRecords = totalRecords;
        _totalPages = totalPages;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  /// Fetches the next page and appends it to the entries already on screen.
  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _currentPage >= _totalPages) return;

    final reqId = _requestId; // a date change bumps this and drops us
    final nextPage = _currentPage + 1;
    setState(() => _loadingMore = true);

    try {
      final data = await _api.callApi(
        requestTag: 'get_expense',
        vcon: _vcon(nextPage),
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Could not load more',
        );
      }

      final more = content['data'] as List? ?? [];
      final pag = content['pagination'] as Map<String, dynamic>? ?? {};
      final totalPages =
          int.tryParse(pag['total_pages']?.toString() ?? '') ?? _totalPages;

      if (!mounted || reqId != _requestId) return;
      setState(() {
        _expenses = [..._expenses, ...more];
        _currentPage = nextPage;
        _totalPages = totalPages;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || reqId != _requestId) return;
      setState(() => _loadingMore = false);
      _showAlert(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  // ── Helpers ─────────────────────────────────────────────────────────────
  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  String _fmtIso(DateTime d) =>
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
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]}';
  }

  /// Parses API `date_time` ("2026-11-03 12:49:36") and formats it:
  ///  • today      -> "03:42 PM"
  ///  • past date  -> "09 Nov, 06:30 PM"
  /// Returns '' if the value is missing / unparsable.
  String _fmtDateTime(dynamic raw) {
    final text = raw?.toString().trim() ?? '';
    if (text.isEmpty) return '';
    final dt = DateTime.tryParse(text.replaceFirst(' ', 'T'));
    if (dt == null) return '';

    final h24 = dt.hour;
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final time =
        '${h12.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} ${h24 >= 12 ? 'PM' : 'AM'}';

    final now = DateTime.now();
    final isToday =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    if (isToday) return time;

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
    return '${dt.day.toString().padLeft(2, '0')} ${m[dt.month - 1]}, $time';
  }

  /// "2026-02-23" / "2026-02-23 11:31:51" -> "23 Feb 2026"
  /// (with [withTime]: "23 Feb 2026, 11:31 AM"). Falls back to the raw text.
  String _fmtLongDate(dynamic raw, {bool withTime = false}) {
    final text = raw?.toString().trim() ?? '';
    if (text.isEmpty) return '';
    final dt = DateTime.tryParse(text.replaceFirst(' ', 'T'));
    if (dt == null) return text;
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
    var out = '${dt.day} ${m[dt.month - 1]} ${dt.year}';
    if (withTime && text.length > 10) {
      final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      out +=
          ', ${h12.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} ${dt.hour >= 12 ? 'PM' : 'AM'}';
    }
    return out;
  }

  double _d(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0;

  /// Indian digit grouping with 2 decimals: 1234567.5 -> 12,34,567.50
  String _num(double v) {
    final neg = v < 0;
    final parts = v.abs().toStringAsFixed(2).split('.');
    final digits = parts[0];
    String grouped;
    if (digits.length <= 3) {
      grouped = digits;
    } else {
      final last3 = digits.substring(digits.length - 3);
      var rest = digits.substring(0, digits.length - 3);
      final buf = <String>[];
      while (rest.length > 2) {
        buf.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) buf.insert(0, rest);
      grouped = '${buf.join(',')},$last3';
    }
    return '${neg ? '-' : ''}$grouped.${parts[1]}';
  }

  void _showAlert(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _kDanger : _kSuccess,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _shiftDate(int days) {
    final today = _dateOnly(DateTime.now());
    final next = _dateOnly(_selectedDate).add(Duration(days: days));
    if (next.isAfter(today) || next.isBefore(_minDate)) return;
    setState(() => _selectedDate = next);
    _loadData();
  }

  Future<void> _pickDate() async {
    final today = _dateOnly(DateTime.now());
    final p = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isAfter(today) ? today : _selectedDate,
      firstDate: _minDate,
      lastDate: today,
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _kPrimary,
                onPrimary: Colors.white,
                onSurface: _kInk,
              ),
            ),
            child: child!,
          ),
    );
    if (p == null) return;
    setState(() => _selectedDate = p);
    _loadData();
  }

  Future<void> _openAdd() async {
    final res = await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => ExpenseAddScreen(
              voucherNumber:
                  _balanceSummary?['next_voucher_number']?.toString(),
            ),
      ),
    );
    if (res == true) _loadData();
  }

  Future<void> _openEdit(dynamic item) async {
    // Entries coming from bills (collections) are read-only here.
    if ((item['source']?.toString().toLowerCase() ?? '') == 'bills') {
      HapticFeedback.lightImpact();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.info_outline_rounded, color: Colors.white, size: 18),
                SizedBox(width: 8),
                Expanded(child: Text('This entry can\'t be edited')),
              ],
            ),
            backgroundColor: _kInk,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      return;
    }
    final res = await Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => ExpenseEditScreen(expenseId: item['expenses_id'].toString()),
      ),
    );
    if (res == true) _loadData();
  }

  void _toggleFab() {
    HapticFeedback.lightImpact();
    setState(() => _fabOpen = !_fabOpen);
    if (_fabOpen) _loadExpenseAccess(); // keep the permission fresh
  }

  void _closeFab() {
    if (_fabOpen) setState(() => _fabOpen = false);
  }

  Future<void> _openAddExpense() async {
    _closeFab();
    if (!_canAddExpense) {
      _showNotAllowed();
      return;
    }
    await _openAdd();
  }

  Future<void> _openAddCollection() async {
    _closeFab();
    HapticFeedback.lightImpact();
    // Replace AddCollectionScreen() with your own destination if needed.
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddCollectionScreen()),
    );
    if (mounted) _loadData();
  }

  void _openCategory() {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ExpenseCategoryScreen()),
    );
  }

  /// Opens the category-wise summary bottom sheet for the selected day.
  void _openSummary() {
    HapticFeedback.lightImpact();
    final iso = _fmtIso(_selectedDate);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => DraggableScrollableSheet(
            initialChildSize: 0.8,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            expand: false,
            builder:
                (ctx, scrollController) => _CategorySummarySheet(
                  api: _api,
                  fromDate: iso,
                  toDate: iso,
                  scrollController: scrollController,
                ),
          ),
    );
  }

  Future<void> _openPaymentLink() async {
    HapticFeedback.lightImpact();
    final generated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CartPaymentLinkScreen.collection()),
    );
    // A link was generated — refresh the day book so any collection that
    // lands against today's date shows up.
    if (generated == true && mounted) _loadData();
  }

  // ── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kWhite,
      appBar: _buildAppBar(),
      body: Stack(
        children: [
          _buildBody(),
          // dim + tap-outside-to-close layer while the menu is open
          if (_fabOpen)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeFab,
                child: Container(color: Colors.black.withOpacity(0.12)),
              ),
            ),
        ],
      ),
      floatingActionButton: _buildSpeedDial(),
    );
  }

  // ── Add speed-dial ──────────────────────────────────────────────────────
  Widget _buildSpeedDial() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          transitionBuilder:
              (child, anim) => FadeTransition(
                opacity: anim,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.9, end: 1).animate(anim),
                  alignment: Alignment.bottomRight,
                  child: child,
                ),
              ),
          child:
              _fabOpen
                  ? Container(
                    key: const ValueKey('menu'),
                    width: 230,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: _kWhite,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.12),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _fabMenuItem(
                          icon: Icons.receipt_long_rounded,
                          label: 'Add Expense',
                          onTap: _openAddExpense,
                          enabled: _canAddExpense,
                        ),
                        Container(
                          height: 1,
                          margin: const EdgeInsets.symmetric(horizontal: 14),
                          color: _kBorder,
                        ),
                        _fabMenuItem(
                          icon: Icons.volunteer_activism_rounded,
                          label: 'Add Collection',
                          onTap: _openAddCollection,
                        ),
                      ],
                    ),
                  )
                  : const SizedBox.shrink(key: ValueKey('empty')),
        ),
        FloatingActionButton(
          onPressed: _toggleFab,
          backgroundColor: _kPrimary,
          foregroundColor: _kWhite,
          elevation: 3,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder:
                (child, anim) => RotationTransition(
                  turns: Tween<double>(begin: 0.75, end: 1).animate(anim),
                  child: FadeTransition(opacity: anim, child: child),
                ),
            child: Icon(
              _fabOpen ? Icons.close_rounded : Icons.add_rounded,
              key: ValueKey(_fabOpen),
              size: 28,
            ),
          ),
        ),
      ],
    );
  }

  Widget _fabMenuItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    // Disabled = faded + greyscale, but still tappable so we can explain why.
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: enabled ? _kAccentBg : _kBorder,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  enabled ? icon : Icons.lock_outline_rounded,
                  size: 18,
                  color: enabled ? _kPrimary : _kSubtext,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: _kSubtext.withOpacity(0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }

  AppBar _buildAppBar() => AppBar(
    backgroundColor: _kWhite,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _kBorder,
    surfaceTintColor: Colors.transparent,
    leadingWidth: 44,
    titleSpacing: 0,
    leading: IconButton(
      padding: EdgeInsets.zero,
      icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
      onPressed: () => Navigator.pop(context),
    ),
    title: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(
            Icons.account_balance_wallet_rounded,
            size: 17,
            color: _kWhite,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'Day Book',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.3,
          ),
        ),
      ],
    ),
    actions: [_buildDateField(), const SizedBox(width: 8)],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Date field (app bar, top right) ─────────────────────────────────────
  Widget _buildDateField() {
    final today = _dateOnly(DateTime.now());
    final canPrev = _dateOnly(_selectedDate).isAfter(_minDate);
    final canNext = _dateOnly(_selectedDate).isBefore(today);

    return Center(
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          border: Border.all(color: _kBorder),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _dateArrow(
              Icons.chevron_left_rounded,
              canPrev,
              () => _shiftDate(-1),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pickDate,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  _fmtDisplay(_selectedDate),
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
              ),
            ),
            _dateArrow(
              Icons.chevron_right_rounded,
              canNext,
              () => _shiftDate(1),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateArrow(IconData icon, bool enabled, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: SizedBox(
        width: 28,
        height: 36,
        child: Icon(
          icon,
          size: 24,
          color: enabled ? _kPrimary : _kSubtext.withOpacity(0.5),
        ),
      ),
    );
  }

  // ── Body ────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    Widget content;
    if (_loading) {
      content = const Padding(
        padding: EdgeInsets.symmetric(vertical: 64),
        child: Center(child: CircularProgressIndicator(color: _kPrimary)),
      );
    } else if (_error != null) {
      content = _buildError();
    } else {
      content = Column(
        children: [
          if (_balanceSummary != null) _buildSummary(_balanceSummary!),
          _buildListHeader(),
          if (_expenses.isEmpty)
            _buildEmpty()
          else
            for (var i = 0; i < _expenses.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              _buildExpenseCard(_expenses[i], i),
            ],
          if (_expenses.isNotEmpty && _totalPages > 1) ...[
            const SizedBox(height: 8),
            _buildLoadMoreFooter(),
          ],
        ],
      );
    }

    return RefreshIndicator(
      color: _kPrimary,
      onRefresh: _loadData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        children: [
          _buildSearchRow(),
          const SizedBox(height: 8),
          _buildActionButtons(),
          const SizedBox(height: 10),
          content,
          const SizedBox(height: 72),
        ],
      ),
    );
  }

  Widget _buildError() => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.error_outline_rounded,
          size: 48,
          color: _kSubtext.withOpacity(0.6),
        ),
        const SizedBox(height: 16),
        const Text(
          'Something went wrong',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _kInk,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _error!,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: _kSubtext),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: _loadData,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Retry'),
          style: OutlinedButton.styleFrom(
            foregroundColor: _kPrimary,
            side: const BorderSide(color: _kPrimary),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildEmpty() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: const BoxDecoration(
            color: _kAccentBg,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.receipt_long_rounded,
            size: 26,
            color: _kPrimary,
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'No expenses found',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: _kInk,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          (_search.isNotEmpty || _activeFilterCount > 0)
              ? 'Try changing the search or filters'
              : 'Try a different date or add a new expense',
          style: TextStyle(fontSize: 12, color: _kSubtext),
        ),
      ],
    ),
  );

  // ── Search + filter row ─────────────────────────────────────────────────
  void _comingSoon() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Coming soon'),
          backgroundColor: _kInk,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // ── Filter data (same sources as the Add Expense screen) ────────────────
  bool _hasSubType(String t) => t.isNotEmpty && t != 'None';

  // Collection has no sub category of its own: its filter is the staff (employee)
  // id stored on the bills rows, so the sub category list shows the employees.
  static const String _kCollectionCategoryId = 'ECID_0001';

  String _subTypeFor(Map<String, dynamic> c) {
    if ('${c['category_id'] ?? ''}' == _kCollectionCategoryId)
      return 'Employee';
    return (c['suggestion_type'] ?? 'None').toString();
  }

  Future<void> _loadCategories(VoidCallback onUpdate) async {
    if (_catLoading) return;
    _catLoading = true;
    _catTried = true;
    onUpdate();
    try {
      final res = await _api.callApi(
        requestTag: 'get_expense_category',
        vcon: {'app': 'expense'},
        requireAuth: true,
      );
      final list = res['content']?['data'] as List? ?? [];
      _categoryList = list.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      debugPrint('Error loading categories: $e');
    }
    _catLoading = false;
    onUpdate();
  }

  /// Loads sub categories for a category, based on its `suggestion_type`
  /// (Supplier / Employee / Customer) – exactly like the Add screen.
  Future<void> _loadSubList(
    String catId,
    String type,
    VoidCallback onUpdate,
  ) async {
    _subListFor = catId;
    _subList = [];
    if (!_hasSubType(type)) {
      _subLoading = false;
      onUpdate();
      return;
    }
    _subLoading = true;
    onUpdate();

    String fullName(dynamic e) =>
        '${e['first_name'] ?? ''} ${e['last_name'] ?? ''}'.trim();

    List<Map<String, String>> out = [];
    try {
      if (type == 'Supplier') {
        final r = await _api.callApi(
          requestTag: 'get_suppliers_list',
          vcon: {},
          requireAuth: true,
        );
        final list = r['content']?['supplier'] as List? ?? [];
        out =
            list
                .map(
                  (e) => {
                    'id': e['user_id']?.toString() ?? '',
                    'name': fullName(e),
                  },
                )
                .toList();
      } else if (type == 'Employee') {
        final r = await _api.callApi(
          requestTag: 'get_employees',
          vcon: {'app': 'base_access', 'is_web_console': 'true'},
          requireAuth: true,
        );
        final list = r['content']?['data'] as List? ?? [];
        out =
            list
                .map(
                  (e) => {
                    'id': e['employee_id']?.toString() ?? '',
                    'name': (e['employee_name'] ?? fullName(e)).toString(),
                  },
                )
                .toList();
      } else if (type == 'Customer') {
        final r = await _api.callApi(
          requestTag: 'user_dropdown_list',
          vcon: {},
          requireAuth: true,
        );
        final list = r['content']?['users'] as List? ?? [];
        out =
            list
                .map(
                  (e) => {
                    'id': e['user_id']?.toString() ?? '',
                    'name': fullName(e),
                  },
                )
                .toList();
      }
    } catch (e) {
      debugPrint('Error loading sub categories: $e');
    }
    if (_subListFor != catId) return; // user picked another category meanwhile
    _subList = out.where((e) => e['id']!.isNotEmpty).toList();
    _subLoading = false;
    onUpdate();
  }

  // ── Filter bottom sheet (same layout as Live Orders) ────────────────────
  void _showFilterSheet() {
    HapticFeedback.lightImpact();

    String tmpType = _fType;
    String tmpMode = _fMode;
    String tmpCatId = _fCategoryId;
    String tmpCatName = _fCategoryName;
    String tmpCatSug = _fCategoryType;
    String tmpSubId = _fSubId;
    String tmpSubName = _fSubName;
    String activeCat = 'type';
    String panelSearch = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              void refresh() {
                if (ctx.mounted) setModal(() {});
              }

              // First open: load categories (+ sub list if one is selected).
              if (_categoryList.isEmpty && !_catLoading && !_catTried) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadCategories(refresh);
                });
              }
              if (tmpCatId.isNotEmpty &&
                  _hasSubType(tmpCatSug) &&
                  _subListFor != tmpCatId &&
                  !_subLoading) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _loadSubList(tmpCatId, tmpCatSug, refresh);
                });
              }

              int catCount(String c) {
                switch (c) {
                  case 'type':
                    return tmpType != 'all' ? 1 : 0;
                  case 'mode':
                    return tmpMode.isNotEmpty ? 1 : 0;
                  case 'category':
                    return tmpCatId.isNotEmpty ? 1 : 0;
                  case 'sub':
                    return tmpSubId.isNotEmpty ? 1 : 0;
                  default:
                    return 0;
                }
              }

              final totalActive =
                  catCount('type') +
                  catCount('mode') +
                  catCount('category') +
                  catCount('sub');

              Widget catButton(String key, String label) {
                final isActive = activeCat == key;
                final count = catCount(key);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setModal(() {
                      activeCat = key;
                      panelSearch = '';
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
                      color: isActive ? _kPrimary : Colors.transparent,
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
                              color: isActive ? _kWhite : _kInk,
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
                              color: isActive ? _kWhite : _kPrimary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: isActive ? _kPrimary : _kWhite,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget radioTile(
                String label,
                String val,
                String current,
                ValueChanged<String> onTap,
              ) {
                final active = current == val;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onTap(val);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: active ? _kAccentBg : _kWhite,
                      border: Border(
                        bottom: const BorderSide(color: Color(0xFFF3F4F6)),
                        left: BorderSide(
                          color: active ? _kPrimary : Colors.transparent,
                          width: 3,
                        ),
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
                                  active ? FontWeight.w600 : FontWeight.w400,
                              color: active ? _kPrimary : _kInk,
                            ),
                          ),
                        ),
                        if (active)
                          Container(
                            width: 18,
                            height: 18,
                            decoration: const BoxDecoration(
                              color: _kPrimary,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: _kWhite,
                              size: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }

              Widget panelSearchBar() => Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: TextField(
                  onChanged: (v) => setModal(() => panelSearch = v),
                  style: const TextStyle(fontSize: 13, color: _kInk),
                  decoration: InputDecoration(
                    hintText: 'Search…',
                    hintStyle: const TextStyle(color: _kSubtext, fontSize: 13),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: _kSubtext,
                      size: 16,
                    ),
                    filled: true,
                    fillColor: _kBg,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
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
              );

              Widget emptyState(String msg) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    msg,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: _kSubtext),
                  ),
                ),
              );

              // Categories narrowed by the selected Type (credit_debit),
              // mirroring the Add screen's category → credit/debit rule.
              bool catMatchesType(Map<String, dynamic> c, String t) {
                if (t == 'all') return true;
                final cd = (c['credit_debit'] ?? '').toString().toLowerCase();
                if (cd != 'credit' && cd != 'debit') return true;
                return cd == t;
              }

              Widget rightPanel() {
                switch (activeCat) {
                  case 'type':
                    return ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        for (final o in const [
                          ['All', 'all'],
                          ['Credit', 'credit'],
                          ['Debit', 'debit'],
                        ])
                          radioTile(
                            o[0],
                            o[1],
                            tmpType,
                            (v) => setModal(() {
                              tmpType = v;
                              // chosen category no longer fits this type
                              final cur = _categoryList.where(
                                (c) => '${c['category_id']}' == tmpCatId,
                              );
                              if (cur.isNotEmpty &&
                                  !catMatchesType(cur.first, v)) {
                                tmpCatId = '';
                                tmpCatName = '';
                                tmpCatSug = '';
                                tmpSubId = '';
                                tmpSubName = '';
                              }
                            }),
                          ),
                      ],
                    );

                  case 'mode':
                    return ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        radioTile(
                          'All',
                          '',
                          tmpMode,
                          (v) => setModal(() => tmpMode = v),
                        ),
                        for (final m in _modeOptions)
                          radioTile(
                            m.toUpperCase(),
                            m,
                            tmpMode,
                            (v) => setModal(() => tmpMode = v),
                          ),
                      ],
                    );

                  case 'category':
                    final q = panelSearch.trim().toLowerCase();
                    final cats =
                        _categoryList
                            .where((c) => catMatchesType(c, tmpType))
                            .where(
                              (c) => '${c['category_name'] ?? ''}'
                                  .toLowerCase()
                                  .contains(q),
                            )
                            .toList();
                    return Column(
                      children: [
                        panelSearchBar(),
                        Expanded(
                          child:
                              _catLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _kPrimary,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : ListView(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    children: [
                                      radioTile('All', '', tmpCatId, (_) {
                                        setModal(() {
                                          tmpCatId = '';
                                          tmpCatName = '';
                                          tmpCatSug = '';
                                          tmpSubId = '';
                                          tmpSubName = '';
                                        });
                                      }),
                                      if (cats.isEmpty)
                                        SizedBox(
                                          height: 120,
                                          child: emptyState(
                                            'No categories found',
                                          ),
                                        ),
                                      for (final c in cats)
                                        radioTile(
                                          '${c['category_name'] ?? '-'}',
                                          '${c['category_id'] ?? ''}',
                                          tmpCatId,
                                          (id) {
                                            final sug = _subTypeFor(c);
                                            setModal(() {
                                              if (id != tmpCatId) {
                                                tmpSubId = '';
                                                tmpSubName = '';
                                                _subList = [];
                                                _subListFor = '';
                                              }
                                              tmpCatId = id;
                                              tmpCatName =
                                                  '${c['category_name'] ?? ''}';
                                              tmpCatSug = sug;
                                            });
                                            _loadSubList(id, sug, refresh);
                                          },
                                        ),
                                    ],
                                  ),
                        ),
                      ],
                    );

                  case 'sub':
                    if (tmpCatId.isEmpty) {
                      return emptyState(
                        'Select a category first to filter by sub category',
                      );
                    }
                    if (!_hasSubType(tmpCatSug)) {
                      return emptyState('"$tmpCatName" has no sub categories');
                    }
                    final q = panelSearch.trim().toLowerCase();
                    final subs =
                        _subList
                            .where((e) => e['name']!.toLowerCase().contains(q))
                            .toList();
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '$tmpCatSug  •  $tmpCatName',
                              style: const TextStyle(
                                fontSize: 11,
                                color: _kSubtext,
                              ),
                            ),
                          ),
                        ),
                        panelSearchBar(),
                        Expanded(
                          child:
                              _subLoading
                                  ? const Center(
                                    child: CircularProgressIndicator(
                                      color: _kPrimary,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : subs.isEmpty
                                  ? emptyState('No sub categories found')
                                  : ListView.builder(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    itemCount: subs.length + 1,
                                    itemBuilder: (_, i) {
                                      if (i == 0) {
                                        return radioTile(
                                          'All',
                                          '',
                                          tmpSubId,
                                          (_) => setModal(() {
                                            tmpSubId = '';
                                            tmpSubName = '';
                                          }),
                                        );
                                      }
                                      final e = subs[i - 1];
                                      return radioTile(
                                        e['name']!,
                                        e['id']!,
                                        tmpSubId,
                                        (id) => setModal(() {
                                          tmpSubId = id;
                                          tmpSubName = e['name']!;
                                        }),
                                      );
                                    },
                                  ),
                        ),
                      ],
                    );

                  default:
                    return const SizedBox.shrink();
                }
              }

              return Container(
                height: MediaQuery.of(ctx).size.height * 0.85,
                decoration: const BoxDecoration(
                  color: _kWhite,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  children: [
                    // ── header ────────────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: _kBorder)),
                      ),
                      child: Column(
                        children: [
                          Center(
                            child: Container(
                              width: 36,
                              height: 4,
                              decoration: BoxDecoration(
                                color: _kBorder,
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
                                  color: _kPrimary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.tune_rounded,
                                  color: _kWhite,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                'Filter Entries',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: _kInk,
                                ),
                              ),
                              const Spacer(),
                              if (totalActive > 0)
                                GestureDetector(
                                  onTap:
                                      () => setModal(() {
                                        tmpType = 'all';
                                        tmpMode = '';
                                        tmpCatId = '';
                                        tmpCatName = '';
                                        tmpCatSug = '';
                                        tmpSubId = '';
                                        tmpSubName = '';
                                      }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _kDanger.withOpacity(0.08),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: _kDanger.withOpacity(0.2),
                                      ),
                                    ),
                                    child: const Text(
                                      'Clear all',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: _kDanger,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // ── body: left categories + right options ─────────────
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 130,
                            color: const Color(0xFFF9FAFB),
                            child: SingleChildScrollView(
                              child: Column(
                                children: [
                                  catButton('type', 'Type'),
                                  catButton('mode', 'Mode of Payment'),
                                  catButton('category', 'Category'),
                                  catButton('sub', 'Sub Category'),
                                ],
                              ),
                            ),
                          ),
                          Container(width: 1, color: _kBorder),
                          Expanded(child: rightPanel()),
                        ],
                      ),
                    ),

                    // ── footer: cancel + apply ────────────────────────────
                    Container(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        12,
                        16,
                        MediaQuery.of(ctx).padding.bottom + 12,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: _kBorder)),
                      ),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                color: _kSubtext,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _fType = tmpType;
                                _fMode = tmpMode;
                                _fCategoryId = tmpCatId;
                                _fCategoryName = tmpCatName;
                                _fCategoryType = tmpCatSug;
                                _fSubId = tmpSubId;
                                _fSubName = tmpSubName;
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
                                color: _kPrimary,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.check_rounded,
                                    color: _kWhite,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    totalActive > 0
                                        ? 'Apply ($totalActive)'
                                        : 'Apply Filters',
                                    style: const TextStyle(
                                      color: _kWhite,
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

  Widget _buildSearchRow() {
    final count = _activeFilterCount;
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _kBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _kBorder),
            ),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 22, color: _kSubtext),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) {
                      setState(() {}); // refresh the clear (x) button
                      _onSearchChanged(v);
                    },
                    onSubmitted: (v) {
                      _searchDebounce?.cancel();
                      final q = v.trim();
                      if (q == _search) return;
                      _search = q;
                      _loadData();
                    },
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(fontSize: 14, color: _kInk),
                    decoration: const InputDecoration(
                      hintText: 'Search entries...',
                      hintStyle: TextStyle(fontSize: 14, color: _kSubtext),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                if (_searchCtrl.text.isNotEmpty)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _clearSearch,
                    child: const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: _kSubtext,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _showFilterSheet,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: count > 0 ? _kAccentBg : _kBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: count > 0 ? _kPrimary : _kBorder),
                ),
                child: Icon(
                  Icons.tune_rounded,
                  size: 22,
                  color: count > 0 ? _kPrimary : _kInk,
                ),
              ),
              if (count > 0)
                Positioned(
                  top: -4,
                  right: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: _kPrimary,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _kWhite, width: 1.5),
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: _kWhite,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: _actionButton(
            'Summary',
            Icons.pie_chart_rounded,
            const Color(0xFF8B5CF6),
            onTap: _openSummary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _actionButton(
            'Generate Link',
            Icons.link_rounded,
            const Color(0xFF10B981),
            onTap: _openPaymentLink, // ← pass the callback
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _actionButton(
            'Category',
            Icons.sell_rounded,
            _kPrimary,
            onTap: _openCategory,
          ),
        ),
      ],
    );
  }

  Widget _actionButton(
    String label,
    IconData icon,
    Color iconColor, {
    VoidCallback? onTap, // ← new optional param
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap ?? _comingSoon, // ← fallback to placeholder
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: _kBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kBorder),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: iconColor),
                const SizedBox(width: 6),
                Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Balance summary cards (single row of 4 coloured cards) ─────────────
  Widget _buildSummary(Map<String, dynamic> s) {
    final cards = <Widget>[
      if (s.containsKey('opening_balance'))
        _summaryCard(
          label: 'Opening',
          value: _d(s['opening_balance']),
          color: const Color(0xFF2563EB), // blue
          icon: Icons.account_balance_wallet_rounded,
        ),
      if (s.containsKey('closing_balance'))
        _summaryCard(
          label: 'Closing',
          value: _d(s['closing_balance']),
          color: const Color(0xFF10B981), // green
          icon: Icons.arrow_downward_rounded,
        ),
      _summaryCard(
        label: 'Total Debit',
        value: _d(s['total_debit']),
        color: const Color(0xFFF59E0B), // orange
        icon: Icons.arrow_upward_rounded,
      ),
      _summaryCard(
        label: 'Total Credit',
        value: _d(s['total_credit']),
        color: const Color(0xFF8B5CF6), // purple
        icon: Icons.call_received_rounded,
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: cards[i]),
        ],
      ],
    );
  }

  Widget _summaryCard({
    required String label,
    required double value,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      height: 62,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 13, color: _kWhite),
                const SizedBox(width: 3),
                Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _kWhite,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: '\u20B9',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: _kWhite,
                    ),
                  ),
                  const WidgetSpan(child: SizedBox(width: 3)),
                  TextSpan(
                    text: _num(value),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _kWhite,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListHeader() => Padding(
    padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
    child: Row(
      children: [
        const Expanded(
          child: Text(
            'ENTRIES',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: _kLabel,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: _kAccentBg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '$_totalRecords ${_totalRecords == 1 ? 'record' : 'records'}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _kPrimary,
            ),
          ),
        ),
      ],
    ),
  );

  // ── Load More ───────────────────────────────────────────────────────────
  Widget _buildLoadMoreFooter() {
    final hasMore = _currentPage < _totalPages;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child:
          hasMore
              ? GestureDetector(
                onTap: _loadingMore ? null : _loadMore,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: _kWhite,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _kBorder),
                  ),
                  child: Center(
                    child:
                        _loadingMore
                            ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: _kPrimary,
                                strokeWidth: 2,
                              ),
                            )
                            : const Text(
                              'Load More',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _kPrimary,
                              ),
                            ),
                  ),
                ),
              )
              : const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  'You\u2019re all caught up.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: _kSubtext),
                ),
              ),
    );
  }

  // ── Entry details card (opened from the voucher badge) ───────────────
  // Shows every value of the entry that actually has data. No ids.
  bool _hasVal(dynamic v) {
    if (v == null) return false;
    final t = v.toString().trim();
    return t.isNotEmpty &&
        t != '-' &&
        t != 'null' &&
        !t.startsWith('0000-00-00');
  }

  void _showEntryDetails(dynamic item) {
    HapticFeedback.lightImpact();

    // A row: icon, label, value and an optional small line under the value.
    // Only rows that have data are kept; empty groups are dropped.
    final groups = <_DetailGroup>[];
    _DetailGroup group(String title, IconData icon) {
      final g = _DetailGroup(title, icon);
      groups.add(g);
      return g;
    }

    void add(
      _DetailGroup g,
      IconData icon,
      String label,
      dynamic v, {
      String Function(dynamic)? fmt,
      dynamic sub,
      bool wide = false,
    }) {
      if (!_hasVal(v)) return;
      g.rows.add(
        _DetailRow(
          icon,
          label,
          fmt != null ? fmt(v) : v.toString().trim(),
          _hasVal(sub) ? sub.toString().trim() : null,
          wide: wide,
        ),
      );
    }

    void addMoney(_DetailGroup g, IconData icon, String label, dynamic v) {
      if (!_hasVal(v) || _d(v) == 0) return;
      g.rows.add(_DetailRow(icon, label, '₹ ${_num(_d(v))}', null));
    }

    String Function(dynamic) withTime = (v) => _fmtLongDate(v, withTime: true);

    final general = group('General', Icons.info_outline_rounded);
    add(general, Icons.category_outlined, 'Category', item['category_name']);
    add(
      general,
      Icons.label_outline_rounded,
      'Sub Category',
      item['sub_category'],
    );
    add(
      general,
      Icons.payments_outlined,
      'Payment Mode',
      item['mode_of_payment'],
    );
    add(
      general,
      Icons.notes_rounded,
      'Description',
      (item['description']?.toString() ?? '').replaceAll('"', ''),
      wide: true,
    );

    final dates = group('Dates', Icons.event_rounded);
    add(
      dates,
      Icons.calendar_today_rounded,
      'Date',
      item['date'],
      fmt: _fmtLongDate,
    );
    final sameAsDate =
        '${item['expenses_from'] ?? ''}' == '${item['date'] ?? ''}' &&
        '${item['expenses_to'] ?? ''}' == '${item['date'] ?? ''}';
    if (!sameAsDate) {
      add(
        dates,
        Icons.event_available_rounded,
        'Expense From',
        item['expenses_from'],
        fmt: _fmtLongDate,
      );
      add(
        dates,
        Icons.event_busy_rounded,
        'Expense To',
        item['expenses_to'],
        fmt: _fmtLongDate,
      );
    }

    final people = group('People', Icons.groups_rounded);
    add(
      people,
      Icons.north_east_rounded,
      'Given By',
      item['given_name'],
      sub: item['given_mob_num'],
    );
    add(
      people,
      Icons.south_west_rounded,
      'Got By',
      item['got_name'],
      sub: item['got_mob_num'],
    );
    add(
      people,
      Icons.verified_outlined,
      'Verified By',
      item['verified_name'],
      sub: item['verified_mob_num'],
    );
    add(
      people,
      Icons.task_alt_rounded,
      'Approved By',
      item['approved_name'],
      sub: item['approved_mob_num'],
    );
    add(people, Icons.local_shipping_outlined, 'DC', item['dc_name']);

    final tax = group('Tax & GST', Icons.receipt_long_rounded);
    addMoney(tax, Icons.percent_rounded, 'Tax 1', item['tax_1']);
    addMoney(tax, Icons.percent_rounded, 'Tax 2', item['tax_2']);
    addMoney(tax, Icons.percent_rounded, 'Tax 3', item['tax_3']);
    addMoney(tax, Icons.request_quote_outlined, 'GST', item['gst']);
    add(
      tax,
      Icons.event_note_rounded,
      'GST Bill Date',
      item['gst_bill_date'],
      fmt: _fmtLongDate,
    );
    add(tax, Icons.numbers_rounded, 'GST Number', item['gst_number']);
    add(
      tax,
      Icons.notes_rounded,
      'GST Description',
      item['gst_description'],
      wide: true,
    );

    final activity = group('Activity', Icons.history_rounded);
    add(
      activity,
      Icons.add_circle_outline_rounded,
      'Added On',
      item['date_time'],
      fmt: withTime,
    );
    add(
      activity,
      Icons.edit_calendar_rounded,
      'Updated On',
      item['update_date'],
      fmt: withTime,
    );
    add(
      activity,
      Icons.person_outline_rounded,
      'Updated By',
      item['update_staff_name'],
    );

    groups.removeWhere((g) => g.rows.isEmpty);

    final bill = item['bill_photo']?.toString().trim() ?? '';

    // Two fields per line; wide fields (descriptions) take a full line.
    List<List<_DetailRow>> lines(_DetailGroup g) {
      final out = <List<_DetailRow>>[];
      List<_DetailRow>? open;
      for (final r in g.rows) {
        if (r.wide) {
          open = null;
          out.add([r]);
        } else if (open != null && open.length == 1) {
          open.add(r);
          open = null;
        } else {
          open = [r];
          out.add(open);
        }
      }
      return out;
    }

    Widget cell(_DetailRow r) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _kAccentBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(r.icon, size: 14, color: _kPrimary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.label,
                  style: const TextStyle(fontSize: 11, color: _kSubtext),
                ),
                const SizedBox(height: 2),
                Text(
                  r.value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                    height: 1.3,
                  ),
                ),
                if (r.sub != null) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(
                        Icons.phone_outlined,
                        size: 11,
                        color: _kSubtext,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          r.sub!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: _kSubtext,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    Widget sectionCard(_DetailGroup g) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Row(
                children: [
                  Icon(g.icon, size: 15, color: _kPrimary),
                  const SizedBox(width: 6),
                  Text(
                    g.title.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: _kPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: _kBorder),
            for (var i = 0; i < lines(g).length; i++) ...[
              if (i > 0) Container(height: 1, color: _kBorder),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: cell(lines(g)[i][0])),
                    if (lines(g)[i].length > 1) ...[
                      const SizedBox(width: 12),
                      Expanded(child: cell(lines(g)[i][1])),
                    ] else if (!lines(g)[i][0].wide) ...[
                      const SizedBox(width: 12),
                      const Expanded(child: SizedBox.shrink()),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    }

    showDialog(
      context: context,
      builder:
          (ctx) => Dialog(
            backgroundColor: _kBg,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 36,
            ),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.85,
                maxWidth: 480,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // blue gradient header
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [Color(0xFF1D4ED8), Color(0xFF3B82F6)],
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.receipt_long_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Entry Details',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                          ),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                      children: [
                        for (final g in groups) sectionCard(g),
                        if (bill.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _kWhite,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _kBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.image_outlined,
                                      size: 15,
                                      color: _kPrimary,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'BILL PHOTO',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.8,
                                        color: _kPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.network(
                                    ApiService.expenseImageProxyUrl(bill),
                                    fit: BoxFit.contain,
                                    errorBuilder:
                                        (_, __, ___) => const Padding(
                                          padding: EdgeInsets.all(12),
                                          child: Text(
                                            'Could not load bill photo',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: _kSubtext,
                                            ),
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
                  // close button
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kPrimary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Close',
                          style: TextStyle(
                            fontSize: 14,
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
    );
  }

  // ── Expense card ────────────────────────────────────────────────────────
  Widget _buildExpenseCard(dynamic item, int i) {
    final debit = _d(item['debit']);
    final credit = _d(item['credit']);
    final isCredit = credit > 0;
    final amount = isCredit ? credit : debit;
    final color = isCredit ? _kSuccess : _kDanger;

    final category = item['category_name']?.toString() ?? '-';
    final sub = item['sub_category']?.toString() ?? '';
    final mode = item['mode_of_payment']?.toString() ?? '';
    final voucher = item['voucher_num']?.toString() ?? '-';
    final dateTime = _fmtDateTime(item['date_time']);
    final hasSub = sub.trim().isNotEmpty && sub.trim() != '-';
    final description =
        (item['description']?.toString() ?? '').replaceAll('"', '').trim();

    return Material(
      color: _kWhite,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => _openEdit(item),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kBorder),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _showEntryDetails(item),
                      child: Container(
                        width: 62,
                        height: 26,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: _kAccentBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            voucher,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: _kPrimary,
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
                            category,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _kInk,
                              height: 1.25,
                            ),
                          ),
                          // Sub category has priority; description is the fallback.
                          if (hasSub) ...[
                            const SizedBox(height: 2),
                            Text(
                              sub,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _kSubtext,
                              ),
                            ),
                          ] else if (description.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _kSubtext,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _amountText(amount, color, mode, dateTime),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _amountText(
    double v,
    Color color,
    String mode, [
    String dateTime = '',
  ]) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '₹ ',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              TextSpan(
                text: _num(v),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
        if (mode.isNotEmpty && mode != '-') ...[
          const SizedBox(height: 1),
          Text(
            mode.toUpperCase(),
            style: const TextStyle(fontSize: 10.5, color: _kSubtext),
          ),
        ],
        if (dateTime.isNotEmpty) ...[
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.access_time, size: 11, color: _kSubtext),
              const SizedBox(width: 3),
              Text(
                dateTime,
                style: const TextStyle(fontSize: 10.5, color: _kSubtext),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _chip(
    String text,
    Color bg,
    Color fg, {
    Color? border,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: border != null ? Border.all(color: border) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: 2),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  CATEGORY SUMMARY BOTTOM SHEET
//  Calls get_expense_report with group_by_category = true and shows the
//  balance strip + category-wise credit (green) / debit (red) in ₹.
// ═══════════════════════════════════════════════════════════════════════════

/// Indian digit grouping with 2 decimals: 1234567.5 -> 12,34,567.50
String _inr(double v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  final digits = parts[0];
  String grouped;
  if (digits.length <= 3) {
    grouped = digits;
  } else {
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final buf = <String>[];
    while (rest.length > 2) {
      buf.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) buf.insert(0, rest);
    grouped = '${buf.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$grouped.${parts[1]}';
}

double _toD(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0;

/// "74.08%" -> 0.7408
double _pct(dynamic v) {
  final n = double.tryParse((v?.toString() ?? '0').replaceAll('%', '')) ?? 0;
  return (n / 100).clamp(0.0, 1.0);
}

class _CategorySummarySheet extends StatefulWidget {
  final ApiService api;
  final String fromDate; // yyyy-MM-dd
  final String toDate; // yyyy-MM-dd
  final ScrollController scrollController;

  const _CategorySummarySheet({
    required this.api,
    required this.fromDate,
    required this.toDate,
    required this.scrollController,
  });

  @override
  State<_CategorySummarySheet> createState() => _CategorySummarySheetState();
}

class _CategorySummarySheetState extends State<_CategorySummarySheet> {
  bool _loading = true;
  String? _error;
  List<dynamic> _categories = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Request:
      // {"redir":{"for":"web","request":"get_expense_report"},
      //  "acon":{...},
      //  "vcon":{"from_date":..,"to_date":..,"group_by_category":true}}
      final data = await widget.api.callApi(
        requestTag: 'get_expense_report',
        vcon: {
          'from_date': widget.fromDate,
          'to_date': widget.toDate,
          'group_by_category': true,
        },
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Failed to load');
      }
      if (!mounted) return;
      setState(() {
        _categories = content['data'] as List? ?? [];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  String _dateLabel() {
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
    String f(String iso) {
      final p = iso.split('-');
      if (p.length != 3) return iso;
      return '${p[2]} ${m[(int.tryParse(p[1]) ?? 1) - 1]} ${p[0]}';
    }

    return widget.fromDate == widget.toDate
        ? f(widget.fromDate)
        : '${f(widget.fromDate)}  –  ${f(widget.toDate)}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // drag handle
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _kBorder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          // header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 8, 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.pie_chart_rounded,
                    size: 19,
                    color: Color(0xFF8B5CF6),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Category Summary',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: _kInk,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _dateLabel(),
                        style: const TextStyle(fontSize: 12, color: _kSubtext),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: _kSubtext),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Container(height: 1, color: _kBorder),
          Expanded(child: _buildContent()),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_loading) {
      return ListView(
        controller: widget.scrollController,
        children: const [
          SizedBox(height: 120),
          Center(child: CircularProgressIndicator(color: _kPrimary)),
        ],
      );
    }

    if (_error != null) {
      return ListView(
        controller: widget.scrollController,
        padding: const EdgeInsets.all(32),
        children: [
          const SizedBox(height: 40),
          Icon(
            Icons.error_outline_rounded,
            size: 44,
            color: _kSubtext.withOpacity(0.6),
          ),
          const SizedBox(height: 12),
          const Text(
            'Could not load summary',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: _kSubtext),
          ),
          const SizedBox(height: 16),
          Center(
            child: OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _kPrimary,
                side: const BorderSide(color: _kPrimary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return ListView(
      controller: widget.scrollController,
      padding: EdgeInsets.fromLTRB(
        14,
        14,
        14,
        20 + MediaQuery.of(context).padding.bottom,
      ),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'CATEGORY WISE',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: _kLabel,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: _kAccentBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${_categories.length} categories',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _kPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_categories.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: Text(
                'No data for this period',
                style: TextStyle(fontSize: 13, color: _kSubtext),
              ),
            ),
          )
        else
          for (var i = 0; i < _categories.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _buildCategoryCard(_categories[i]),
          ],
      ],
    );
  }

  Widget _rupee(
    double v,
    Color color,
    double size,
    double symSize, {
    String prefix = '',
  }) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$prefix\u20B9 ',
            style: TextStyle(
              fontSize: symSize,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          TextSpan(
            text: _inr(v),
            style: TextStyle(
              fontSize: size,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
      maxLines: 1,
    );
  }

  // ── One category row: name on the left, amount on the right ─────────────
  // Same look as the expense list card: green = credit, red = debit.
  Widget _buildCategoryCard(dynamic c) {
    final name = c['category_name']?.toString() ?? '-';
    final isCredit = (c['type']?.toString().toLowerCase() ?? '') == 'credit';
    final amount = _toD(c['total_amount']);
    final color = isCredit ? _kSuccess : _kDanger;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _rupee(amount, color, 15, 11),
        ],
      ),
    );
  }
}

// Small models for the entry details popup.
class _DetailGroup {
  final String title;
  final IconData icon;
  final List<_DetailRow> rows = [];
  _DetailGroup(this.title, this.icon);
}

class _DetailRow {
  final IconData icon;
  final String label;
  final String value;
  final String? sub;
  final bool wide; // takes a full line instead of half
  _DetailRow(this.icon, this.label, this.value, this.sub, {this.wide = false});
}
