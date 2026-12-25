// lib/screens/expenses/ExpenseLedgerScreen.dart
//
// Flutter port of ExpenseLedger.php.
// UI + theme restyled to match ExpenseReportScreen (blue theme):
//   • White app bar with gradient icon badge + bold title
//   • From / To date boxes (with ‹ › arrows) always visible at the top
//   • A small filter button sits at the end of the date row; tapping it
//     opens a bottom-sheet (left categories + right options, same layout
//     as the Live Orders filter sheet) with every other filter
//   • Opening / Closing balance tiles + Total Debit / Total Credit tiles
//   • One card per ledger entry (with running balance) + pagination
//   • Floating snackbars for validation / errors
//
// API (unchanged): get_expense, get_expense_category, get_employees,
//                  get_suppliers_list, get_user_list, get_dcm

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// Adjust these imports to match your project structure
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

// ─── Design Tokens (same as ExpenseReportScreen) ──────────────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB); // blue-600
const Color _kSuccess = Color(0xFF16A34A); // green-600
const Color _kDanger = Color(0xFFDC2626); // red-600
const Color _kAccentBg = Color(0xFFEFF6FF); // blue-50
const Color _kSuccessBg = Color(0xFFECFDF3);
const Color _kDangerBg = Color(0xFFFEF3F2);
const Color _kLabel = Color(0xFF475467);

// Summary-card tints (Opening = neutral, Debit = red, Credit = green)
const Color _kNeutralTint = Color(0xFFF8FAFC); // slate-50
const Color _kNeutralLine = Color(0xFFE2E8F0); // slate-200
const Color _kDebitTint = Color(0xFFFEF2F2); // red-50
const Color _kDebitLine = Color(0xFFFECACA); // red-200
const Color _kCreditTint = Color(0xFFF0FDF4); // green-50
const Color _kCreditLine = Color(0xFFBBF7D0); // green-200

// ─────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────
class CategoryItem {
  final String id;
  final String name;
  final String suggestionType;
  CategoryItem({
    required this.id,
    required this.name,
    required this.suggestionType,
  });
}

class EmployeeItem {
  final String id;
  final String name;
  EmployeeItem({required this.id, required this.name});
}

class UserItem {
  final String id;
  final String name;
  UserItem({required this.id, required this.name});
}

class DistributionCenter {
  final String id;
  final String name;
  DistributionCenter({required this.id, required this.name});
}

class ExpenseRow {
  final String date;
  final String voucherNum;
  final String categoryName;
  final String subCategory;
  final String givenName;
  final String gotName;
  final String verifiedName;
  final String approvedName;
  final String description;
  final double debit;
  final double credit;

  ExpenseRow({
    required this.date,
    required this.voucherNum,
    required this.categoryName,
    required this.subCategory,
    required this.givenName,
    required this.gotName,
    this.verifiedName = '',
    this.approvedName = '',
    required this.description,
    required this.debit,
    required this.credit,
  });

  factory ExpenseRow.fromJson(Map<String, dynamic> j) {
    return ExpenseRow(
      date: j['date']?.toString() ?? '',
      voucherNum: j['voucher_num']?.toString() ?? '',
      categoryName: j['category_name']?.toString() ?? '',
      subCategory: j['sub_category']?.toString() ?? '',
      givenName: j['given_name']?.toString() ?? '',
      gotName: j['got_name']?.toString() ?? '',
      verifiedName: j['verified_name']?.toString() ?? '',
      approvedName: j['approved_name']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      debit: double.tryParse(j['debit']?.toString() ?? '0') ?? 0,
      credit: double.tryParse(j['credit']?.toString() ?? '0') ?? 0,
    );
  }
}

class BalanceSummary {
  final double openingBalance;
  final double totalCredit;
  final double totalDebit;
  final double closingBalance;

  BalanceSummary({
    required this.openingBalance,
    required this.totalCredit,
    required this.totalDebit,
    required this.closingBalance,
  });
}

// ─────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────
class ExpenseLedgerScreen extends StatefulWidget {
  const ExpenseLedgerScreen({super.key});

  @override
  State<ExpenseLedgerScreen> createState() => _ExpenseLedgerScreenState();
}

class _ExpenseLedgerScreenState extends State<ExpenseLedgerScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Accounts';

  @override
  String getAnalyticsPageName() => 'ExpenseLedger';

  final _api = ApiService();
  String _employeeId = '';

  // Filters
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  String? _categoryId;
  String? _subCategoryId;
  String _modeOfPayment = '';
  String? _givenId;
  String? _gotId;
  String? _dcId;

  // Dropdown Data
  List<CategoryItem> _categories = [];
  List<EmployeeItem> _employees = [];
  List<UserItem> _users = [];
  List<UserItem> _suppliers = [];
  List<DistributionCenter> _dcs = [];

  // Table Data
  List<ExpenseRow> _rows = [];
  BalanceSummary? _summary;
  bool _loading = true;
  String? _error;
  int _requestId = 0; // guards against out-of-order responses

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  final int _perPage = 20;
  bool _loadingMore = false; // "Load More" button spinner

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    final ctx = await _api.getAuthContext();
    _employeeId = ctx['employee_id'] ?? '';

    // Load dropdown data in parallel
    await Future.wait([
      _loadCategories(),
      _loadEmployees(),
      _loadSuppliers(),
      _loadUsers(),
      _loadDistributionCenters(),
    ]);

    // Then load initial table data
    _loadData(page: 1);
  }

  // ── API Calls ──────────────────────────────────────────────────────────

  Future<void> _loadCategories() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_expense_category',
        vcon: {'app': 'expense', 'is_web_console': true},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      final raw =
          (content['data'] as List? ?? []).whereType<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _categories =
            raw
                .map(
                  (e) => CategoryItem(
                    id: e['category_id']?.toString() ?? '',
                    name: e['category_name']?.toString() ?? '',
                    suggestionType: e['suggestion_type']?.toString() ?? 'None',
                  ),
                )
                .toList();
      });
    } catch (e) {
      debugPrint('Error loading categories: $e');
    }
  }

  Future<void> _loadEmployees() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_employees',
        vcon: {'app': 'expense', 'is_web_console': true},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      final raw =
          (content['data'] as List? ?? []).whereType<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _employees =
            raw
                .map(
                  (e) => EmployeeItem(
                    id: e['employee_id']?.toString() ?? '',
                    name: e['employee_name']?.toString() ?? '',
                  ),
                )
                .toList();
      });
    } catch (e) {
      debugPrint('Error loading employees: $e');
    }
  }

  Future<void> _loadSuppliers() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_suppliers_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      final raw =
          (content['supplier'] as List? ?? [])
              .whereType<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _suppliers =
            raw.map((e) {
              final first = e['first_name']?.toString() ?? '';
              final last = e['last_name']?.toString() ?? '';
              return UserItem(
                id: e['user_id']?.toString() ?? '',
                name: '$first $last'.trim(),
              );
            }).toList();
      });
    } catch (e) {
      debugPrint('Error loading suppliers: $e');
    }
  }

  Future<void> _loadUsers() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_user_list',
        vcon: {'page_number': 0, 'items_per_page': 100, 'is_active': 1},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      final raw =
          (content['users'] as List? ?? []).whereType<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _users =
            raw.map((e) {
              final first = e['first_name']?.toString() ?? '';
              final last = e['last_name']?.toString() ?? '';
              return UserItem(
                id: e['user_id']?.toString() ?? '',
                name: '$first $last - ${e['user_id']}',
              );
            }).toList();
      });
    } catch (e) {
      debugPrint('Error loading users: $e');
    }
  }

  Future<void> _loadDistributionCenters() async {
    try {
      final data = await _api.callApi(
        requestTag: 'get_dcm',
        vcon: {'app': 'expense', 'is_web_console': true},
        requireAuth: true,
      );
      final content = data['content'] as Map<String, dynamic>? ?? {};
      final raw =
          (content['data'] as List? ?? []).whereType<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _dcs =
            raw
                .map(
                  (e) => DistributionCenter(
                    id: e['dcm_id']?.toString() ?? '',
                    name: e['dcm_name']?.toString() ?? '',
                  ),
                )
                .toList();
      });
    } catch (e) {
      debugPrint('Error loading DCMs: $e');
    }
  }

  Future<void> _loadData({int page = 1}) async {
    // Validate dates
    if (_dateOnly(_fromDate).isAfter(_dateOnly(_toDate))) {
      _showAlert('From date cannot be after to date', isError: true);
      return;
    }
    if (_dateOnly(_toDate).isAfter(_dateOnly(DateTime.now()))) {
      _showAlert('To date cannot be in the future', isError: true);
      return;
    }

    final reqId = ++_requestId;

    setState(() {
      _loading = true;
      _error = null;
      _currentPage = page;
      _loadingMore = false;
      _rows = [];
      _summary = null;
    });

    try {
      final vcon = <String, dynamic>{
        'from_date': _fmtDate(_fromDate),
        'to_date': _fmtDate(_toDate),
        'category_id': _categoryId ?? '',
        'sub_category_id': _subCategoryId ?? '',
        'mode_of_payment': _modeOfPayment,
        'given_id': _givenId ?? '',
        'got_id': _gotId ?? '',
        'dc_id': _dcId ?? '',
        'page': page,
        'per_page': _perPage,
      };

      final data = await _api.callApi(
        requestTag: 'get_expense',
        vcon: vcon,
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Failed to load data',
        );
      }

      final rawRows =
          (content['data'] as List? ?? []).whereType<Map<String, dynamic>>();
      final rows = rawRows.map(ExpenseRow.fromJson).toList();

      final summaryRaw =
          content['balance_summary'] as Map<String, dynamic>? ?? {};
      final summary = BalanceSummary(
        openingBalance:
            double.tryParse(summaryRaw['opening_balance']?.toString() ?? '0') ??
            0,
        totalCredit:
            double.tryParse(summaryRaw['total_credit']?.toString() ?? '0') ?? 0,
        totalDebit:
            double.tryParse(summaryRaw['total_debit']?.toString() ?? '0') ?? 0,
        closingBalance:
            double.tryParse(summaryRaw['closing_balance']?.toString() ?? '0') ??
            0,
      );

      final pag = content['pagination'] as Map<String, dynamic>? ?? {};
      final totalPages =
          int.tryParse(pag['total_pages']?.toString() ?? '1') ?? 1;
      final totalRecords =
          int.tryParse(pag['total_records']?.toString() ?? '0') ?? 0;

      if (!mounted || reqId != _requestId) return;
      setState(() {
        _rows = rows;
        _summary = summary;
        _totalPages = totalPages;
        _totalRecords = totalRecords;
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

  /// Fetches the next page and appends it to the rows already on screen.
  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _currentPage >= _totalPages) return;

    final reqId = _requestId; // a filter change bumps this and drops us
    final nextPage = _currentPage + 1;
    setState(() => _loadingMore = true);

    try {
      final data = await _api.callApi(
        requestTag: 'get_expense',
        vcon: {
          'from_date': _fmtDate(_fromDate),
          'to_date': _fmtDate(_toDate),
          'category_id': _categoryId ?? '',
          'sub_category_id': _subCategoryId ?? '',
          'mode_of_payment': _modeOfPayment,
          'given_id': _givenId ?? '',
          'got_id': _gotId ?? '',
          'dc_id': _dcId ?? '',
          'page': nextPage,
          'per_page': _perPage,
        },
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Could not load more',
        );
      }

      final more =
          (content['data'] as List? ?? [])
              .whereType<Map<String, dynamic>>()
              .map(ExpenseRow.fromJson)
              .toList();
      final pag = content['pagination'] as Map<String, dynamic>? ?? {};
      final totalPages =
          int.tryParse(pag['total_pages']?.toString() ?? '') ?? _totalPages;

      if (!mounted || reqId != _requestId) return;
      setState(() {
        _rows = [..._rows, ...more];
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

  // ── Helpers ────────────────────────────────────────────────────────────

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// yyyy-MM-dd — used for the API
  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Display format for dates: 23 Feb 26
  String _fmtDisplay(DateTime d) {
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

  /// Removes employee ids from a name: "Nagaraj (EID_00001)" -> "Nagaraj"
  String _cleanName(String name) =>
      name
          .replaceAll(RegExp(r'\s*\(?\s*EID_\w+\s*\)?'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

  /// Formats an API date string for display; falls back to the raw text.
  String _fmtRowDate(String raw) {
    final d = DateTime.tryParse(raw);
    return d == null ? (raw.isEmpty ? '-' : raw) : _fmtDisplay(d);
  }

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

  static final DateTime _minDate = DateTime(2020);

  /// Number of filters (inside the filter sheet) that are currently applied.
  int get _activeFilterCount {
    var n = 0;
    if (_categoryId != null && _categoryId!.isNotEmpty) n++;
    if (_subCategoryId != null && _subCategoryId!.isNotEmpty) n++;
    if (_modeOfPayment.isNotEmpty) n++;
    if (_givenId != null && _givenId!.isNotEmpty) n++;
    if (_gotId != null && _gotId!.isNotEmpty) n++;
    if (_dcId != null && _dcId!.isNotEmpty) n++;
    return n;
  }

  void _clearFilters() {
    setState(() {
      _categoryId = null;
      _subCategoryId = null;
      _modeOfPayment = '';
      _givenId = null;
      _gotId = null;
      _dcId = null;
    });
    _loadData(page: 1);
  }

  /// Step a date by [days] (‹ / › arrows) and keep From ≤ To.
  void _shiftDate({required bool isFrom, required int days}) {
    final today = _dateOnly(DateTime.now());
    final current = _dateOnly(isFrom ? _fromDate : _toDate);
    final next = current.add(Duration(days: days));
    if (next.isAfter(today) || next.isBefore(_minDate)) return;
    setState(() {
      if (isFrom) {
        _fromDate = next;
        if (_dateOnly(_toDate).isBefore(next)) _toDate = next;
      } else {
        _toDate = next;
        if (_dateOnly(_fromDate).isAfter(next)) _fromDate = next;
      }
    });
    _loadData(page: 1); // auto-apply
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

  Future<void> _pickDate({required bool isFrom}) async {
    final today = _dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _fromDate : _toDate,
      firstDate: DateTime(2020),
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
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        // keep the range valid
        if (_dateOnly(_toDate).isBefore(_dateOnly(picked))) _toDate = picked;
      } else {
        _toDate = picked;
        if (_dateOnly(_fromDate).isAfter(_dateOnly(picked))) _fromDate = picked;
      }
    });
    _loadData(page: 1); // auto-apply
  }

  // ─────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kWhite,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildDateBar(),
          Expanded(
            child: RefreshIndicator(
              color: _kPrimary,
              onRefresh: () => _loadData(page: 1),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(12),
                children: [..._buildContent()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  AppBar _buildAppBar() => AppBar(
    backgroundColor: _kWhite,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _kBorder,
    surfaceTintColor: Colors.transparent,
    leading: IconButton(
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
          child: const Icon(Icons.menu_book_rounded, size: 17, color: _kWhite),
        ),
        const SizedBox(width: 10),
        const Text(
          'Expense Ledger',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.3,
          ),
        ),
      ],
    ),
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Date bar (From / To) — always visible in front ─────────────────────
  Widget _buildDateBar() {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: _buildDateField('From Date', true)),
          const SizedBox(width: 12),
          Expanded(child: _buildDateField('To Date', false)),
          const SizedBox(width: 10),
          // Small filter button at the end of the date row
          // (row is bottom-aligned, so it sits exactly level with the boxes)
          _buildFilterButton(),
        ],
      ),
    );
  }

  /// Small square filter button (same look as the Live Orders screen):
  /// soft blue when idle, solid blue + count badge when filters are applied.
  /// Tapping opens the filter bottom sheet.
  Widget _buildFilterButton() {
    final active = _activeFilterCount;
    final on = active > 0;
    return GestureDetector(
      onTap: _showFilterSheet,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: on ? _kPrimary : _kAccentBg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(Icons.tune_rounded, size: 20, color: on ? _kWhite : _kPrimary),
            if (active > 0)
              Positioned(
                right: 6,
                top: 6,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: const BoxDecoration(
                    color: _kWhite,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      '$active',
                      style: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        color: _kPrimary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateField(String label, bool isFrom) {
    final date = isFrom ? _fromDate : _toDate;
    final today = _dateOnly(DateTime.now());
    final canPrev = _dateOnly(date).isAfter(_minDate);
    final canNext = _dateOnly(date).isBefore(today);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 46,
          decoration: BoxDecoration(
            border: Border.all(color: _kBorder),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              _dateArrow(
                icon: Icons.chevron_left_rounded,
                enabled: canPrev,
                onTap: () => _shiftDate(isFrom: isFrom, days: -1),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pickDate(isFrom: isFrom),
                  child: Center(
                    child: Text(
                      _fmtDisplay(date),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _kInk,
                      ),
                    ),
                  ),
                ),
              ),
              _dateArrow(
                icon: Icons.chevron_right_rounded,
                enabled: canNext,
                onTap: () => _shiftDate(isFrom: isFrom, days: 1),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dateArrow({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: SizedBox(
        width: 32,
        height: 46,
        child: Icon(
          icon,
          size: 26,
          color: enabled ? _kPrimary : _kSubtext.withOpacity(0.5),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // FILTER BOTTOM SHEET  (same layout as the Live Orders filter sheet)
  // Left-panel categories + right-panel options, Cancel / Apply footer
  // ─────────────────────────────────────────────────────────────────────
  void _showFilterSheet() {
    HapticFeedback.lightImpact();

    // Temp copies — only committed when "Apply" is tapped. '' = All
    String tmpCategory = _categoryId ?? '';
    String tmpSub = _subCategoryId ?? '';
    String tmpMode = _modeOfPayment;
    String tmpGiven = _givenId ?? '';
    String tmpGot = _gotId ?? '';
    String tmpDc = _dcId ?? '';
    String activeCat = 'category';
    String searchQuery = '';

    final employeeOptions =
        _employees.map((e) => MapEntry(e.id, _cleanName(e.name))).toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              // ── badge count per left-panel category ──────────────────
              int catCount(String cat) {
                switch (cat) {
                  case 'category':
                    return tmpCategory.isNotEmpty ? 1 : 0;
                  case 'subCategory':
                    return tmpSub.isNotEmpty ? 1 : 0;
                  case 'payment':
                    return tmpMode.isNotEmpty ? 1 : 0;
                  case 'given':
                    return tmpGiven.isNotEmpty ? 1 : 0;
                  case 'got':
                    return tmpGot.isNotEmpty ? 1 : 0;
                  case 'dc':
                    return tmpDc.isNotEmpty ? 1 : 0;
                  default:
                    return 0;
                }
              }

              // ── left-panel category button ───────────────────────────
              Widget catButton(String cat, String label) {
                final isActive = activeCat == cat;
                final count = catCount(cat);
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setModal(() {
                      activeCat = cat;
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

              // ── right panel: single-select list (first row = All) ────
              Widget optionsPanel({
                required List<MapEntry<String, String>> options,
                required String current,
                required ValueChanged<String> onSelect,
                bool searchable = false,
                String emptyMsg = 'No options found',
              }) {
                final q = searchQuery.trim().toLowerCase();
                final filtered =
                    q.isEmpty
                        ? options
                        : options
                            .where((o) => o.value.toLowerCase().contains(q))
                            .toList();
                return Column(
                  key: ValueKey(activeCat),
                  children: [
                    if (searchable)
                      _filterSearchBar((v) => setModal(() => searchQuery = v)),
                    Expanded(
                      child:
                          options.isEmpty || filtered.isEmpty
                              ? _emptyFilterState(emptyMsg)
                              : ListView(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                children: [
                                  if (q.isEmpty)
                                    _filterRadioTile(
                                      'All',
                                      '',
                                      current,
                                      onSelect,
                                    ),
                                  ...filtered.map(
                                    (o) => _filterRadioTile(
                                      o.value,
                                      o.key,
                                      current,
                                      onSelect,
                                    ),
                                  ),
                                ],
                              ),
                    ),
                  ],
                );
              }

              Widget buildRightPanel() {
                switch (activeCat) {
                  case 'category':
                    return optionsPanel(
                      options:
                          _categories
                              .map((c) => MapEntry(c.id, c.name))
                              .toList(),
                      current: tmpCategory,
                      searchable: true,
                      emptyMsg: 'No categories found',
                      onSelect:
                          (v) => setModal(() {
                            tmpCategory = v;
                            tmpSub = ''; // reset sub category on change
                          }),
                    );
                  case 'subCategory':
                    // Sub-category options are not populated yet
                    // (same simplified behaviour as before).
                    return optionsPanel(
                      options: const [],
                      current: tmpSub,
                      emptyMsg: 'No sub categories available',
                      onSelect: (v) => setModal(() => tmpSub = v),
                    );
                  case 'payment':
                    return optionsPanel(
                      options: const [
                        MapEntry('cash', 'Cash'),
                        MapEntry('gpay', 'Gpay'),
                      ],
                      current: tmpMode,
                      onSelect: (v) => setModal(() => tmpMode = v),
                    );
                  case 'given':
                    return optionsPanel(
                      options: employeeOptions,
                      current: tmpGiven,
                      searchable: true,
                      emptyMsg: 'No employees found',
                      onSelect: (v) => setModal(() => tmpGiven = v),
                    );
                  case 'got':
                    return optionsPanel(
                      options: employeeOptions,
                      current: tmpGot,
                      searchable: true,
                      emptyMsg: 'No employees found',
                      onSelect: (v) => setModal(() => tmpGot = v),
                    );
                  case 'dc':
                    return optionsPanel(
                      options: _dcs.map((d) => MapEntry(d.id, d.name)).toList(),
                      current: tmpDc,
                      searchable: true,
                      emptyMsg: 'No distribution centers found',
                      onSelect: (v) => setModal(() => tmpDc = v),
                    );
                  default:
                    return const SizedBox.shrink();
                }
              }

              final totalActive =
                  (tmpCategory.isNotEmpty ? 1 : 0) +
                  (tmpSub.isNotEmpty ? 1 : 0) +
                  (tmpMode.isNotEmpty ? 1 : 0) +
                  (tmpGiven.isNotEmpty ? 1 : 0) +
                  (tmpGot.isNotEmpty ? 1 : 0) +
                  (tmpDc.isNotEmpty ? 1 : 0);

              return Container(
                height: MediaQuery.of(ctx).size.height * 0.85,
                decoration: const BoxDecoration(
                  color: _kWhite,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  children: [
                    // ── header ─────────────────────────────────────────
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
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF2563EB),
                                      Color(0xFF1D4ED8),
                                    ],
                                  ),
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
                                'Filter Expenses',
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
                                        tmpCategory = '';
                                        tmpSub = '';
                                        tmpMode = '';
                                        tmpGiven = '';
                                        tmpGot = '';
                                        tmpDc = '';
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

                    // ── body: left categories + right options ──────────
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
                                  catButton('category', 'Category'),
                                  catButton('subCategory', 'Sub Category'),
                                  catButton('payment', 'Payment Mode'),
                                  catButton('given', 'Given By'),
                                  catButton('got', 'Received By'),
                                  catButton('dc', 'Dist. Center'),
                                ],
                              ),
                            ),
                          ),
                          Container(width: 1, color: _kBorder),
                          Expanded(child: buildRightPanel()),
                        ],
                      ),
                    ),

                    // ── footer: cancel + apply ─────────────────────────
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
                                _categoryId =
                                    tmpCategory.isEmpty ? null : tmpCategory;
                                _subCategoryId = tmpSub.isEmpty ? null : tmpSub;
                                _modeOfPayment = tmpMode;
                                _givenId = tmpGiven.isEmpty ? null : tmpGiven;
                                _gotId = tmpGot.isEmpty ? null : tmpGot;
                                _dcId = tmpDc.isEmpty ? null : tmpDc;
                              });
                              Navigator.pop(ctx);
                              _loadData(page: 1);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF2563EB),
                                    Color(0xFF1D4ED8),
                                  ],
                                ),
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

  /// Search box used inside the sheet's right panel.
  Widget _filterSearchBar(ValueChanged<String> onChanged) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: TextField(
        onChanged: onChanged,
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
            borderSide: const BorderSide(color: _kPrimary, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _emptyFilterState(String msg) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        msg,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: _kSubtext),
      ),
    ),
  );

  /// Single-select list tile (highlight + left accent bar + check circle).
  Widget _filterRadioTile(
    String label,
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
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

  // ── Content below the date bar ──────────────────────────────────────
  List<Widget> _buildContent() {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 60),
          child: Center(child: CircularProgressIndicator(color: _kPrimary)),
        ),
      ];
    }

    if (_error != null) return [_buildError()];

    final summary = _summary;
    if (summary == null) return const [];

    // Running balance (starts from the opening balance, same as before)
    double running = summary.openingBalance;
    final balances =
        _rows.map((r) {
          running += (r.credit - r.debit);
          return running;
        }).toList();

    return [
      _buildHeroCard(summary),
      _buildEntriesHeader(),
      if (_rows.isEmpty)
        const Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'No expenses found for the selected filters',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: _kSubtext),
          ),
        )
      else
        _buildLedgerGroups(balances),
      if (_rows.isNotEmpty && _totalPages > 1) _buildLoadMoreFooter(),
      const SizedBox(height: 4),
    ];
  }

  Widget _buildError() {
    return Padding(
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
            onPressed: () => _loadData(page: 1),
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
  }

  Widget _buildEntriesHeader() {
    final count = _totalRecords > 0 ? _totalRecords : _rows.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'LEDGER ENTRIES',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: _kLabel,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _kAccentBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count ${count == 1 ? 'entry' : 'entries'}',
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
  }

  // ── Balance tiles: Opening / Closing, Total Debit / Credit ─────────────
  Widget _buildHeroCard(BalanceSummary summary) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildBalanceTile(
                label: 'Opening Balance',
                value: summary.openingBalance,
                bg: _kNeutralTint,
                border: _kNeutralLine,
                labelColor: _kLabel,
                valueColor: _kInk,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildBalanceTile(
                label: 'Closing Balance',
                value: summary.closingBalance,
                bg: _kPrimary,
                border: _kPrimary,
                labelColor: const Color(0xFFDCE8FF),
                valueColor: _kWhite,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildBalanceTile(
                label: 'Total Debit',
                value: summary.totalDebit,
                bg: _kDebitTint,
                border: _kDebitLine,
                labelColor: _kLabel,
                valueColor: _kDanger,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildBalanceTile(
                label: 'Total Credit',
                value: summary.totalCredit,
                bg: _kCreditTint,
                border: _kCreditLine,
                labelColor: _kLabel,
                valueColor: _kSuccess,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBalanceTile({
    required String label,
    required double value,
    required Color bg,
    required Color border,
    required Color labelColor,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: labelColor,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: _rupeeText(_num(value), size: 18, color: valueColor),
          ),
        ],
      ),
    );
  }

  /// Small ₹ symbol, a gap, then the value (all on one line).
  Widget _rupeeText(String text, {required double size, required Color color}) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '₹',
            style: TextStyle(
              fontSize: size * 0.6,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const WidgetSpan(child: SizedBox(width: 5)),
          TextSpan(
            text: text,
            style: TextStyle(
              fontSize: size,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
      maxLines: 1,
    );
  }

  // ── Ledger list (transaction-history style, grouped by day) ────────────
  Widget _buildLedgerGroups(List<double> balances) {
    // Group row indexes by date, keeping the incoming order.
    final groups = <String, List<int>>{};
    for (var i = 0; i < _rows.length; i++) {
      groups.putIfAbsent(_rows[i].date, () => []).add(i);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children:
          groups.entries.map((g) {
            final idxs = g.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 8),
                    child: Text(
                      _dayGroupLabel(g.key),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                  ),
                  Container(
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
                      children: [
                        for (var k = 0; k < idxs.length; k++) ...[
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _showEntryDialog(_rows[idxs[k]]),
                            child: _buildEntryRow(
                              _rows[idxs[k]],
                              balances[idxs[k]],
                            ),
                          ),
                          if (k < idxs.length - 1)
                            const Divider(
                              height: 1,
                              indent: 64,
                              endIndent: 12,
                              color: _kBorder,
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
    );
  }

  // "Today" / "Yesterday" / "Tuesday, 03 Nov 2026"
  String _dayGroupLabel(String raw) {
    final dt = DateTime.tryParse(raw.split(' ').first);
    if (dt == null) return raw.isEmpty ? '-' : raw;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(that).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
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
    return '${weekdays[dt.weekday - 1]}, ${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
  }

  /// Leading 40x40 rounded-square avatar (same as the collection screen).
  Widget _entryAvatar({
    required IconData icon,
    required Color color,
    required Color bg,
  }) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 18, color: color),
    );
  }

  /// ₹ amount: small faded ₹, optional sign, bold value.
  Widget _amountText(
    String amount, {
    String sign = '',
    required Color color,
    required double fontSize,
    required FontWeight fontWeight,
  }) {
    return RichText(
      text: TextSpan(
        children: [
          if (sign.isNotEmpty)
            TextSpan(
              text: '$sign ',
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: fontWeight,
                color: color,
              ),
            ),
          TextSpan(
            text: '₹ ',
            style: TextStyle(
              fontSize: fontSize - 2,
              fontWeight: FontWeight.w500,
              color: color.withOpacity(0.55),
            ),
          ),
          TextSpan(
            text: amount,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: fontWeight,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ── One transaction row: voucher → category → sub category | amount → bal
  Widget _buildEntryRow(ExpenseRow row, double balance) {
    final hasDebit = row.debit > 0;
    final hasCredit = row.credit > 0;

    final IconData icon;
    final Color color;
    final Color bg;
    if (hasCredit && hasDebit) {
      icon = Icons.swap_vert_rounded;
      color = _kPrimary;
      bg = _kAccentBg;
    } else if (hasCredit) {
      icon = Icons.arrow_downward_rounded;
      color = _kSuccess;
      bg = _kSuccessBg;
    } else if (hasDebit) {
      icon = Icons.arrow_upward_rounded;
      color = _kDanger;
      bg = _kDangerBg;
    } else {
      icon = Icons.remove_rounded;
      color = _kSubtext;
      bg = _kBg;
    }

    final balanceColor =
        balance > 0 ? _kSuccess : (balance < 0 ? _kDanger : _kSubtext);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _entryAvatar(icon: icon, color: color, bg: bg),
          const SizedBox(width: 10),
          // Voucher no → Category → Sub category
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.voucherNum.isEmpty ? '-' : row.voucherNum,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _kInk,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  row.categoryName.isEmpty ? '-' : row.categoryName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _kLabel,
                  ),
                ),
                if (row.subCategory.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    row.subCategory,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: _kSubtext),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Debit / Credit amount, then running balance — right aligned
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (hasCredit)
                _amountText(
                  _num(row.credit),
                  color: _kSuccess,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              if (hasDebit)
                _amountText(
                  _num(row.debit),
                  color: _kDanger,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              if (!hasCredit && !hasDebit)
                _amountText(
                  '0.00',
                  color: _kSubtext,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Bal',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w400,
                      color: balanceColor.withOpacity(0.7),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _amountText(
                    _num(balance),
                    color: balanceColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Small details popup: Given By / Received By (+ date & description) ──
  void _showEntryDialog(ExpenseRow row) {
    // Only rows that actually have a value are shown (no empty "-" rows).
    final details =
        <_Detail>[
          _Detail(
            icon: Icons.arrow_upward_rounded,
            label: 'Given By',
            value: _cleanName(row.givenName),
          ),
          _Detail(
            icon: Icons.arrow_downward_rounded,
            label: 'Received By',
            value: _cleanName(row.gotName),
          ),
          _Detail(
            icon: Icons.verified_outlined,
            label: 'Verified By',
            value: _cleanName(row.verifiedName),
          ),
          _Detail(
            icon: Icons.task_alt_rounded,
            label: 'Approved By',
            value: _cleanName(row.approvedName),
          ),
          _Detail(
            icon: Icons.calendar_today_rounded,
            label: 'Date',
            value: row.date.isEmpty ? '' : _fmtRowDate(row.date),
          ),
          _Detail(
            icon: Icons.notes_rounded,
            label: 'Description',
            value: row.description.trim(),
          ),
        ].where((d) => d.value.isNotEmpty).toList();

    showDialog<void>(
      context: context,
      builder:
          (ctx) => Dialog(
            backgroundColor: _kWhite,
            surfaceTintColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 28),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'ENTRY DETAILS',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: _kLabel,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                row.voucherNum.isEmpty ? '-' : row.voucherNum,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: _kInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 22,
                            color: _kSubtext,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: _kBorder),
                    const SizedBox(height: 12),
                    for (var i = 0; i < details.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _detailRow(
                        details[i].icon,
                        details[i].label,
                        details[i].value,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            color: _kAccentBg,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 15, color: _kPrimary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 11.5, color: _kSubtext),
              ),
              const SizedBox(height: 1),
              Text(
                value.isEmpty ? '-' : value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _kInk,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Load More ──────────────────────────────────────────────────────────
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
}

/// One row of the entry-details popup.
class _Detail {
  final IconData icon;
  final String label;
  final String value;
  const _Detail({required this.icon, required this.label, required this.value});
}
