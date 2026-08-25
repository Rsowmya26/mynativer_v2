// lib/screens/fines/fine_history_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// FINE HISTORY SCREEN
//
// API used:
//   • get_fine → employee fine records for a given date range
//
// Request format:
//   {
//     "redir": { "for": "web", "request": "get_fine" },
//     "acon": { "employee_id": "EID_00065", "session_id": "..." },
//     "vcon": {
//       "start_date": "2026-07-01",
//       "end_date": "2026-07-31",
//       "page": 1,
//       "limit": 100,
//       "employee_id": "EID_00065"
//     }
//   }
//
// Note: ApiService.callApi(requireAuth: true) automatically injects the
// "acon" block (employee_id + session_id) from the stored session, exactly
// like MyWorkspace.dart does for get_employee_day_summary. We only build
// "vcon" here.
//
// Response:
//   {
//     "content": {
//       "error": false,
//       "message": "Fines retrieved successfully",
//       "data": {
//         "fines": [ { fine_id, employee_id, employee_name, date, amount,
//                       reason, created_by_id, created_by_name, created_at } ],
//         "pagination": { current_page, per_page, total_records, total_pages },
//         "summary": { total_fines, total_amount }
//       }
//     }
//   }
//
// UX:
//   • Same visual language as the rest of the app — flat white cards,
//     accent-blue gradient header stat, soft rounded borders.
//   • Filter pill (This Week / Last Week / This Month / Last Month /
//     This Year) — picking one auto-computes start_date & end_date and
//     re-fetches. No manual date pickers.
//   • Always sends page: 1, limit: 100 — no pagination UI, matches spec.
//   • Pull-to-refresh, shimmer loading, empty & error states.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS (kept identical to MyWorkspace.dart so both screens match)
// ─────────────────────────────────────────────────────────────────────────────
const Color _white = Color(0xFFFFFFFF);
const Color _surface = Color(0xFFF0F2F8);
const Color _ink = Color(0xFF111318);
const Color _inkLight = Color(0xFF6B7280);
const Color _inkLighter = Color(0xFFB0B8C8);
const Color _border = Color(0xFFE4E8F0);

const Color _accent = Color(0xFF3B6FFF);
const Color _accentSoft = Color(0xFFEAEEFF);
const Color _accentGradientStart = Color(0xFF3B6FFF);
const Color _accentGradientEnd = Color(0xFF8B5CF6);

const Color _danger = Color(0xFFEF4444);
const Color _dangerSoft = Color(0xFFFDEDED);

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
class FineItem {
  final String fineId;
  final String employeeId;
  final String employeeName;
  final String date;
  final num amount;
  final String reason;
  final String createdById;
  final String createdByName;
  final String createdAt;

  const FineItem({
    required this.fineId,
    required this.employeeId,
    required this.employeeName,
    required this.date,
    required this.amount,
    required this.reason,
    required this.createdById,
    required this.createdByName,
    required this.createdAt,
  });

  factory FineItem.fromJson(Map<String, dynamic> j) => FineItem(
    fineId: j['fine_id']?.toString() ?? '',
    employeeId: j['employee_id']?.toString() ?? '',
    employeeName: j['employee_name']?.toString() ?? '',
    date: j['date']?.toString() ?? '',
    amount: num.tryParse(j['amount']?.toString() ?? '') ?? 0,
    reason: j['reason']?.toString() ?? '',
    createdById: j['created_by_id']?.toString() ?? '',
    createdByName: j['created_by_name']?.toString() ?? '',
    createdAt: j['created_at']?.toString() ?? '',
  );

  DateTime? get parsedDate => DateTime.tryParse(date);
}

class FineSummary {
  final int totalFines;
  final num totalAmount;

  const FineSummary({required this.totalFines, required this.totalAmount});

  factory FineSummary.fromJson(Map<String, dynamic> j) => FineSummary(
    totalFines: int.tryParse(j['total_fines']?.toString() ?? '') ?? 0,
    totalAmount: num.tryParse(j['total_amount']?.toString() ?? '') ?? 0,
  );

  factory FineSummary.empty() => const FineSummary(totalFines: 0, totalAmount: 0);
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER
// ─────────────────────────────────────────────────────────────────────────────
enum FineFilter { thisWeek, lastWeek, thisMonth, lastMonth, thisYear }

extension FineFilterX on FineFilter {
  String get label {
    switch (this) {
      case FineFilter.thisWeek:
        return 'This Week';
      case FineFilter.lastWeek:
        return 'Last Week';
      case FineFilter.thisMonth:
        return 'This Month';
      case FineFilter.lastMonth:
        return 'Last Month';
      case FineFilter.thisYear:
        return 'This Year';
    }
  }
}

class _DateRange {
  final DateTime start;
  final DateTime end;
  const _DateRange(this.start, this.end);
}

_DateRange _rangeFor(FineFilter f) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  switch (f) {
    case FineFilter.thisWeek:
      final monday = today.subtract(Duration(days: today.weekday - 1));
      final sunday = monday.add(const Duration(days: 6));
      return _DateRange(monday, sunday);

    case FineFilter.lastWeek:
      final thisMonday = today.subtract(Duration(days: today.weekday - 1));
      final lastMonday = thisMonday.subtract(const Duration(days: 7));
      final lastSunday = lastMonday.add(const Duration(days: 6));
      return _DateRange(lastMonday, lastSunday);

    case FineFilter.thisMonth:
      final start = DateTime(today.year, today.month, 1);
      final end = DateTime(today.year, today.month + 1, 0);
      return _DateRange(start, end);

    case FineFilter.lastMonth:
      final start = DateTime(today.year, today.month - 1, 1);
      final end = DateTime(today.year, today.month, 0);
      return _DateRange(start, end);

    case FineFilter.thisYear:
      final start = DateTime(today.year, 1, 1);
      final end = DateTime(today.year, 12, 31);
      return _DateRange(start, end);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class FineHistoryScreen extends StatefulWidget {
  final String employeeId;

  const FineHistoryScreen({super.key, required this.employeeId});

  @override
  State<FineHistoryScreen> createState() => _FineHistoryScreenState();
}

class _FineHistoryScreenState extends State<FineHistoryScreen> {
  final ApiService _apiService = ApiService();

  FineFilter _filter = FineFilter.thisWeek;
  List<FineItem> _fines = [];
  FineSummary _summary = FineSummary.empty();

  bool _isLoading = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _loadFines();
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _loadFines() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final range = _rangeFor(_filter);

      // Request format matching your reference:
      // {
      //   "redir": { "for": "web", "request": "get_fine" },
      //   "acon": { "employee_id": "...", "session_id": "..." },
      //   "vcon": {
      //     "start_date": "...", "end_date": "...",
      //     "page": 1, "limit": 100, "employee_id": "..."
      //   }
      // }
      //
      // The ApiService injects the acon block automatically when
      // requireAuth: true — we only build vcon.
      final vcon = <String, dynamic>{
        'start_date': _fmt(range.start),
        'end_date': _fmt(range.end),
        'page': 1,
        'limit': 100,
        'employee_id': widget.employeeId,
      };

      final res = await _apiService.callApi(
        requestTag: 'get_fine',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      if (res['error'] == true) {
        setState(() {
          _errorMessage = res['message']?.toString() ?? 'Failed to load fines';
          _isLoading = false;
        });
        return;
      }

      final content = res['content'] as Map<String, dynamic>?;
      if (content == null) {
        setState(() {
          _errorMessage = 'Invalid response format';
          _isLoading = false;
        });
        return;
      }

      if (content['error'] == true) {
        setState(() {
          _errorMessage = content['message']?.toString() ?? 'Failed to load fines';
          _isLoading = false;
        });
        return;
      }

      final data = content['data'] as Map<String, dynamic>?;
      if (data == null) {
        setState(() {
          _errorMessage = 'No data received from server';
          _isLoading = false;
        });
        return;
      }

      final rawFines = (data['fines'] as List?) ?? [];
      final fines = rawFines
          .whereType<Map>()
          .map((e) => FineItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      final rawSummary = data['summary'] as Map<String, dynamic>?;
      final summary = rawSummary != null
          ? FineSummary.fromJson(rawSummary)
          : FineSummary(
        totalFines: fines.length,
        totalAmount: fines.fold<num>(0, (sum, f) => sum + f.amount),
      );

      setState(() {
        _fines = fines;
        _summary = summary;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _pickFilter() async {
    HapticFeedback.selectionClick();
    final picked = await showModalBottomSheet<FineFilter>(
      context: context,
      backgroundColor: _white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Filter by',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ...FineFilter.values.map((f) {
                final selected = f == _filter;
                return ListTile(
                  onTap: () => Navigator.pop(ctx, f),
                  title: Text(
                    f.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? _accent : _ink,
                    ),
                  ),
                  trailing: selected
                      ? const Icon(Icons.check_rounded, color: _accent, size: 20)
                      : null,
                );
              }),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );

    if (picked != null && picked != _filter) {
      setState(() => _filter = picked);
      _loadFines();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        surfaceTintColor: _white,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: _ink, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Fine History',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: GestureDetector(
              onTap: _pickFilter,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _filter.label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: _inkLight),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: _accent,
          onRefresh: _loadFines,
          child: _isLoading
              ? _buildShimmerList()
              : _errorMessage.isNotEmpty
              ? _buildError()
              : _fines.isEmpty
              ? _buildEmpty()
              : _buildList(),
        ),
      ),
    );
  }

  // ── Content list ────────────────────────────────────────────────────────
  Widget _buildList() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        _buildSummaryCard(),
        const SizedBox(height: 16),
        ..._fines.map((f) => _buildFineCard(f)),
      ],
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _dangerSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _danger.withOpacity(0.15)),
      ),
      child: Row(
        children: [
          Icon(Icons.receipt_long_rounded, color: _danger, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Text(
                  '${_summary.totalFines}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: _danger,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  _summary.totalFines == 1 ? 'Fine' : 'Fines',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _danger.withOpacity(0.85),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 1,
            height: 16,
            color: _danger.withOpacity(0.2),
            margin: const EdgeInsets.symmetric(horizontal: 12),
          ),
          Text(
            '\u20b9${_formatAmount(_summary.totalAmount)}',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: _danger,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFineCard(FineItem fine) {
    final date = fine.parsedDate;
    final dateLabel = date != null
        ? DateFormat('d MMM yyyy').format(date)
        : fine.date;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _dangerSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.receipt_long_rounded, color: _danger, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Fine Issued',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_rounded, size: 11, color: _inkLight),
                        const SizedBox(width: 4),
                        Text(
                          dateLabel,
                          style: const TextStyle(fontSize: 11.5, color: _inkLight),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Text(
                '\u20b9${_formatAmount(fine.amount)}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: _danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 12),
          Row(
            children: const [
              Icon(Icons.notes_rounded, size: 14, color: _inkLight),
              SizedBox(width: 6),
              Text(
                'Reason',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            fine.reason.isNotEmpty ? fine.reason : '—',
            style: const TextStyle(fontSize: 13, color: _ink, height: 1.35),
          ),
        ],
      ),
    );
  }

  String _formatAmount(num amount) {
    final formatter = NumberFormat.decimalPattern('en_IN');
    return formatter.format(amount);
  }

  String _formatCreatedAt(String raw) {
    if (raw.isEmpty) return '';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return DateFormat('d MMM yyyy, hh:mm a').format(dt);
  }

  // ── Shimmer loading ─────────────────────────────────────────────────────
  Widget _buildShimmerList() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Container(
          height: 90,
          decoration: BoxDecoration(
            color: _border,
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        const SizedBox(height: 16),
        ...List.generate(
          3,
              (_) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            height: 150,
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
          ),
        ),
      ],
    );
  }

  // ── Error state ──────────────────────────────────────────────────────────
  Widget _buildError() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 100, horizontal: 32),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: _dangerSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.error_outline_rounded, color: _danger, size: 32),
              ),
              const SizedBox(height: 16),
              const Text(
                'Something went wrong',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: _inkLight),
              ),
              const SizedBox(height: 24),
              GestureDetector(
                onTap: _loadFines,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_accentGradientStart, _accentGradientEnd],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.refresh_rounded, color: _white, size: 16),
                      SizedBox(width: 6),
                      Text(
                        'Retry',
                        style: TextStyle(color: _white, fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Empty state ──────────────────────────────────────────────────────────
  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 100, horizontal: 32),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_accentSoft, _accent.withOpacity(0.08)],
                  ),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.verified_rounded, color: _accent, size: 36),
              ),
              const SizedBox(height: 16),
              const Text(
                'No fines found',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink),
              ),
              const SizedBox(height: 6),
              Text(
                'No fines for ${_filter.label.toLowerCase()}',
                style: const TextStyle(fontSize: 13, color: _inkLight),
              ),
            ],
          ),
        ),
      ],
    );
  }
}