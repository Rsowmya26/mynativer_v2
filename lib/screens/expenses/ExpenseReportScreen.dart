// lib/screens/expenses/ExpenseReportScreen.dart
//
// Flutter port of ExpenseReport.php
// UI + theme restyled to match StockEntryScreen (blue theme):
//   • White app bar with gradient icon badge + bold title
//   • From / To date boxes in the same style as Stock Entry's date field
//   • Summary header with Opening / Closing balance tiles, one card per
//     category, and Total Debit / Total Credit cards
//   • Floating snackbars for validation / errors
//
// API (unchanged): get_expense_report

import 'package:flutter/material.dart';

// Adjust these imports to match your project structure
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';

// ─── Design Tokens (same as StockEntryScreen) ─────────────────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB); // blue-600
const Color _kSuccess = Color(0xFF16A34A); // green-600
const Color _kDanger = Color(0xFFDC2626); // red-600
const Color _kAccentBg = Color(0xFFEFF6FF); // blue-50
const Color _kBlueTint = Color(0xFFF5F8FF); // card tint
const Color _kBlueLine = Color(0xFFD6E4FF); // card border (blue)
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
class CategoryExpenseRow {
  final String categoryName;
  final double totalDebit;
  final double totalCredit;

  CategoryExpenseRow({
    required this.categoryName,
    required this.totalDebit,
    required this.totalCredit,
  });

  factory CategoryExpenseRow.fromJson(Map<String, dynamic> j) {
    return CategoryExpenseRow(
      categoryName: j['category_name']?.toString() ?? 'N/A',
      totalDebit:
          double.tryParse(j['category_total_debit']?.toString() ?? '0') ?? 0,
      totalCredit:
          double.tryParse(j['category_total_credit']?.toString() ?? '0') ?? 0,
    );
  }
}

class BalanceSummary {
  final double openingBalance;
  final double totalDebit;
  final double totalCredit;
  final double closingBalance;

  BalanceSummary({
    required this.openingBalance,
    required this.totalDebit,
    required this.totalCredit,
    required this.closingBalance,
  });
}

// ─────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────
class ExpenseReportScreen extends StatefulWidget {
  const ExpenseReportScreen({super.key});

  @override
  State<ExpenseReportScreen> createState() => _ExpenseReportScreenState();
}

class _ExpenseReportScreenState extends State<ExpenseReportScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Accounts';

  @override
  String getAnalyticsPageName() => 'ExpenseReport';

  final _api = ApiService();
  String _employeeId = '';

  // Filters (default to today like the PHP)
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();

  // Data
  List<CategoryExpenseRow> _rows = [];
  BalanceSummary? _summary;
  bool _loading = true;
  String? _error;
  int _requestId = 0; // guards against out-of-order responses

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    final ctx = await _api.getAuthContext();
    _employeeId = ctx['employee_id'] ?? '';
    _loadData();
  }

  Future<void> _loadData() async {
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
      _rows = [];
      _summary = null;
    });

    try {
      final from = _fmtDate(_fromDate);
      final to = _fmtDate(_toDate);

      final data = await _api.callApi(
        requestTag: 'get_expense_report',
        vcon: {'from_date': from, 'to_date': to, 'group_by_category': true},
        requireAuth: true,
      );

      final content = data['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        throw Exception(
          content['message']?.toString() ?? 'Failed to load report',
        );
      }

      final rawRows =
          (content['data'] as List? ?? []).whereType<Map<String, dynamic>>();
      final rows = rawRows.map(CategoryExpenseRow.fromJson).toList();

      final summaryRaw =
          content['balance_summary'] as Map<String, dynamic>? ?? {};
      final summary = BalanceSummary(
        openingBalance:
            double.tryParse(summaryRaw['opening_balance']?.toString() ?? '0') ??
            0,
        totalDebit:
            double.tryParse(summaryRaw['total_debit']?.toString() ?? '0') ?? 0,
        totalCredit:
            double.tryParse(summaryRaw['total_credit']?.toString() ?? '0') ?? 0,
        closingBalance:
            double.tryParse(summaryRaw['closing_balance']?.toString() ?? '0') ??
            0,
      );

      if (!mounted || reqId != _requestId) return;
      setState(() {
        _rows = rows;
        _summary = summary;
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

  // ── Helpers ────────────────────────────────────────────────────────────

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// yyyy-MM-dd — used for both the API and the date boxes (same as Stock Entry)
  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Display format for the date boxes: 23 Feb 26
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
    _loadData(); // auto-apply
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
    _loadData(); // auto-apply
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
        children: [_buildFilterBar(), Expanded(child: _buildBody())],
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
          child: const Icon(
            Icons.receipt_long_rounded,
            size: 17,
            color: _kWhite,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'Expense Report',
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

  // ── Filter bar (From / To date) ─────────────────────────────────────
  Widget _buildFilterBar() {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildDateField('From Date', true)),
              const SizedBox(width: 12),
              Expanded(child: _buildDateField('To Date', false)),
            ],
          ),
        ],
      ),
    );
  }

  // Same look as the "Purchase Date" box in StockEntryScreen, with the
  // ‹ › arrows (same style as the Stock Entry page arrows) to step the day.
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

  // ── Body ────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }

    if (_error != null) {
      return Center(
        child: Padding(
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
        ),
      );
    }

    if (_summary == null) return const SizedBox.shrink();

    return RefreshIndicator(
      color: _kPrimary,
      onRefresh: _loadData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: [_buildReportCard()],
      ),
    );
  }

  Widget _buildReportCard() {
    final summary = _summary!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeroCard(summary),
        _buildCategoriesHeader(),
        if (_rows.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'No expense data found for the selected period',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: _kSubtext),
            ),
          )
        else
          for (var i = 0; i < _rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            _buildCategoryRow(_rows[i]),
          ],
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _buildCategoriesHeader() => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Row(
      children: [
        const Expanded(
          child: Text(
            'CATEGORIES',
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
            '${_rows.length} ${_rows.length == 1 ? 'category' : 'categories'}',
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

  // ── Balance tiles (no outer card): Opening / Closing, Total Debit / Credit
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

  // ── One card per category: arrow icon, name, and its real amount ───────
  Widget _buildCategoryRow(CategoryExpenseRow row) {
    final hasDebit = row.totalDebit > 0;
    final hasCredit = row.totalCredit > 0;

    final IconData icon;
    final Color iconColor;
    final Color iconBg;
    if (hasCredit && hasDebit) {
      icon = Icons.swap_vert_rounded;
      iconColor = _kPrimary;
      iconBg = _kAccentBg;
    } else if (hasCredit) {
      icon = Icons.arrow_downward_rounded;
      iconColor = _kSuccess;
      iconBg = _kSuccessBg;
    } else if (hasDebit) {
      icon = Icons.arrow_upward_rounded;
      iconColor = _kDanger;
      iconBg = _kDangerBg;
    } else {
      icon = Icons.remove_rounded;
      iconColor = _kSubtext;
      iconBg = _kBg;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                row.categoryName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: _kInk,
                  height: 1.3,
                ),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (hasCredit)
                  _Amount(
                    _num(row.totalCredit),
                    color: _kSuccess,
                    bold: true,
                    rupee: true,
                    size: 14,
                  ),
                if (hasDebit)
                  _Amount(
                    _num(row.totalDebit),
                    color: _kDanger,
                    bold: true,
                    rupee: true,
                    size: 14,
                  ),
                if (!hasCredit && !hasDebit)
                  const _Amount('0.00', color: _kSubtext, size: 14),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Small shared widgets
// ─────────────────────────────────────────────────────────────────────────
/// Right-aligned amount that scales down instead of overflowing.
/// When [rupee] is true it shows "₹ 1234.00" — a space after the symbol and
/// the symbol drawn smaller than the value.
class _Amount extends StatelessWidget {
  final String text;
  final Color color;
  final bool bold;
  final bool rupee;
  final double size;
  const _Amount(
    this.text, {
    required this.color,
    this.bold = false,
    this.rupee = false,
    this.size = 13,
  });

  @override
  Widget build(BuildContext context) {
    final weight = bold ? FontWeight.w700 : FontWeight.w500;
    return Align(
      alignment: Alignment.centerRight,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text.rich(
          TextSpan(
            children: [
              if (rupee)
                TextSpan(
                  text: '₹ ',
                  style: TextStyle(
                    fontSize: size * 0.72,
                    fontWeight: weight,
                    color: color,
                  ),
                ),
              TextSpan(
                text: text,
                style: TextStyle(
                  fontSize: size,
                  fontWeight: weight,
                  color: color,
                ),
              ),
            ],
          ),
          maxLines: 1,
        ),
      ),
    );
  }
}
