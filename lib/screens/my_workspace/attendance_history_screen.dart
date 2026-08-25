// lib/screens/attendance/attendance_history_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// ATTENDANCE HISTORY SCREEN
//
// API used:
//   • get_employee_monthly_attendance → employee attendance for a given month
//
// Request format:
//   {
//     "redir": { "for": "web", "request": "get_employee_monthly_attendance" },
//     "acon": { "employee_id": "EID_00065", "session_id": "..." },
//     "vcon": {
//       "employee_id": "EID_00065",
//       "month": "2026-06"
//     }
//   }
//
// Note: ApiService.callApi(requireAuth: true) automatically injects the
// "acon" block (employee_id + session_id) from the stored session, exactly
// like MyWorkspace.dart / FineHistoryScreen. We only build "vcon" here.
//
// Response:
//   {
//     "content": {
//       "error": false,
//       "message": "Employee month attendance retrieved successfully",
//       "data": {
//         "employee_id": "...", "employee_name": "...",
//         "month": "2026-06", "month_start": "...", "month_end": "...",
//         "calendar_days_elapsed": 30,
//         "summary": {
//           "attendance": { present_count, absent_count, full_day_count,
//             half_day_count, leave_count, working_days, late_count,
//             total_late_minutes, total_late_hours, total_working_minutes,
//             total_working_hours, permission_mins, permission_hours },
//           "reported": { days_with_logged_hours, present_count, absent_count,
//             full_day_count, half_day_count, leave_day_count, working_days,
//             total_working_minutes, total_working_hours }
//         },
//         "daily_breakdown": [
//           { date, attendance: { check_in_time, check_out_time, status,
//               is_late, late_by_mins, working_minutes, working_hours,
//               permission_mins },
//             reported: { minutes, hours, status } }
//         ]
//       }
//     }
//   }
//
// UX:
//   • Same visual language as the rest of the app.
//   • Month selector defaults to the CURRENT month/year — left/right
//     chevrons step a month at a time, tapping the label opens a
//     month/year picker sheet. No manual "from/to date" pickers.
//   • Compact stat strip: Present / Absent / Leave / Hours worked
//     (from the "reported" summary, since that's what the daily
//     timeline below is driven by).
//   • Vertical timeline list (day name + day number + colored status
//     dot + status details), matching the provided UI reference.
//   • Pull-to-refresh, shimmer loading, error & empty states.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS (kept identical to MyWorkspace.dart / FineHistoryScreen)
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

const Color _success = Color(0xFF22C55E);
const Color _successSoft = Color(0xFFE8F9EE);

const Color _danger = Color(0xFFEF4444);
const Color _dangerSoft = Color(0xFFFDEDED);

const Color _amber = Color(0xFFF59E0B);
const Color _amberSoft = Color(0xFFFFF4E1);

const Color _purple = Color(0xFF8B5CF6);
const Color _purpleSoft = Color(0xFFF1EAFE);

const Color _gray = Color(0xFF9CA3AF);
const Color _graySoft = Color(0xFFF1F2F5);

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
class DayAttendance {
  final String? checkInTime;
  final String? checkOutTime;
  final String status;
  final bool isLate;
  final int lateByMins;
  final int workingMinutes;
  final String workingHours;
  final int permissionMins;

  const DayAttendance({
    this.checkInTime,
    this.checkOutTime,
    required this.status,
    required this.isLate,
    required this.lateByMins,
    required this.workingMinutes,
    required this.workingHours,
    required this.permissionMins,
  });

  factory DayAttendance.fromJson(Map<String, dynamic> j) => DayAttendance(
    checkInTime: j['check_in_time']?.toString(),
    checkOutTime: j['check_out_time']?.toString(),
    status: j['status']?.toString() ?? 'Not Marked',
    isLate: j['is_late'] == true,
    lateByMins: int.tryParse(j['late_by_mins']?.toString() ?? '') ?? 0,
    workingMinutes: int.tryParse(j['working_minutes']?.toString() ?? '') ?? 0,
    workingHours: j['working_hours']?.toString() ?? '0:00',
    permissionMins: int.tryParse(j['permission_mins']?.toString() ?? '') ?? 0,
  );
}

class DayReported {
  final int minutes;
  final String hours;
  final String status;

  const DayReported({
    required this.minutes,
    required this.hours,
    required this.status,
  });

  factory DayReported.fromJson(Map<String, dynamic> j) => DayReported(
    minutes: int.tryParse(j['minutes']?.toString() ?? '') ?? 0,
    hours: j['hours']?.toString() ?? '0:00',
    status: j['status']?.toString() ?? 'Not Marked',
  );
}

class AttendanceDay {
  final String date;
  final DayAttendance attendance;
  final DayReported reported;

  const AttendanceDay({
    required this.date,
    required this.attendance,
    required this.reported,
  });

  factory AttendanceDay.fromJson(Map<String, dynamic> j) => AttendanceDay(
    date: j['date']?.toString() ?? '',
    attendance: DayAttendance.fromJson(
      Map<String, dynamic>.from(j['attendance'] as Map? ?? {}),
    ),
    reported: DayReported.fromJson(
      Map<String, dynamic>.from(j['reported'] as Map? ?? {}),
    ),
  );

  DateTime? get parsedDate => DateTime.tryParse(date);

  /// The status actually used to drive the UI: prefer a marked attendance
  /// status, fall back to the reported status.
  String get effectiveStatus =>
      attendance.status != 'Not Marked' && attendance.status.isNotEmpty
          ? attendance.status
          : reported.status;
}

class MonthSummary {
  final int reportedPresent;
  final int reportedAbsent;
  final int reportedLeave;
  final int reportedFullDay;
  final int reportedHalfDay;
  final int reportedWorkingDays;
  final String reportedTotalHours;

  final int attendanceLateCount;
  final String attendanceTotalLateHours;
  final int attendancePermissionMins;

  const MonthSummary({
    required this.reportedPresent,
    required this.reportedAbsent,
    required this.reportedLeave,
    required this.reportedFullDay,
    required this.reportedHalfDay,
    required this.reportedWorkingDays,
    required this.reportedTotalHours,
    required this.attendanceLateCount,
    required this.attendanceTotalLateHours,
    required this.attendancePermissionMins,
  });

  factory MonthSummary.fromJson(Map<String, dynamic> j) {
    final reported = Map<String, dynamic>.from(j['reported'] as Map? ?? {});
    final attendance = Map<String, dynamic>.from(j['attendance'] as Map? ?? {});
    return MonthSummary(
      reportedPresent:
          int.tryParse(reported['present_count']?.toString() ?? '') ?? 0,
      reportedAbsent:
          int.tryParse(reported['absent_count']?.toString() ?? '') ?? 0,
      reportedLeave:
          int.tryParse(reported['leave_day_count']?.toString() ?? '') ?? 0,
      reportedFullDay:
          int.tryParse(reported['full_day_count']?.toString() ?? '') ?? 0,
      reportedHalfDay:
          int.tryParse(reported['half_day_count']?.toString() ?? '') ?? 0,
      reportedWorkingDays:
          int.tryParse(reported['working_days']?.toString() ?? '') ?? 0,
      reportedTotalHours: reported['total_working_hours']?.toString() ?? '0:00',
      attendanceLateCount:
          int.tryParse(attendance['late_count']?.toString() ?? '') ?? 0,
      attendanceTotalLateHours:
          attendance['total_late_hours']?.toString() ?? '0:00',
      attendancePermissionMins:
          int.tryParse(attendance['permission_mins']?.toString() ?? '') ?? 0,
    );
  }

  factory MonthSummary.empty() => const MonthSummary(
    reportedPresent: 0,
    reportedAbsent: 0,
    reportedLeave: 0,
    reportedFullDay: 0,
    reportedHalfDay: 0,
    reportedWorkingDays: 0,
    reportedTotalHours: '0:00',
    attendanceLateCount: 0,
    attendanceTotalLateHours: '0:00',
    attendancePermissionMins: 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// STATUS → VISUAL MAPPING
// ─────────────────────────────────────────────────────────────────────────────
class _StatusStyle {
  final String label;
  final Color color;
  final Color soft;
  const _StatusStyle(this.label, this.color, this.soft);
}

_StatusStyle _styleFor(String status) {
  switch (status.toLowerCase()) {
    case 'full day':
    case 'present':
      return const _StatusStyle('Present', _success, _successSoft);
    case 'half day':
      return const _StatusStyle('Half Day', _amber, _amberSoft);
    case 'absent':
      return const _StatusStyle('Absent', _danger, _dangerSoft);
    case 'leave':
      return const _StatusStyle('Leave', _purple, _purpleSoft);
    case 'holiday':
    case 'company holiday':
      return const _StatusStyle('Holiday', _gray, _graySoft);
    case 'week off':
    case 'weekoff':
      return const _StatusStyle('Week Off', _gray, _graySoft);
    default:
      return const _StatusStyle('Not Marked', _gray, _graySoft);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class AttendanceHistoryScreen extends StatefulWidget {
  final String employeeId;

  const AttendanceHistoryScreen({super.key, required this.employeeId});

  @override
  State<AttendanceHistoryScreen> createState() =>
      _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen> {
  final ApiService _apiService = ApiService();

  late DateTime _selectedMonth; // always day = 1
  List<AttendanceDay> _days = [];
  MonthSummary _summary = MonthSummary.empty();
  String _employeeName = '';

  bool _isLoading = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    _loadAttendance();
  }

  bool get _isCurrentOrFutureMonth {
    final now = DateTime.now();
    final thisMonth = DateTime(now.year, now.month, 1);
    return !_selectedMonth.isBefore(thisMonth);
  }

  String get _monthParam => DateFormat('yyyy-MM').format(_selectedMonth);

  Future<void> _loadAttendance() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      // Request format matching your reference:
      // {
      //   "redir": { "for": "web", "request": "get_employee_monthly_attendance" },
      //   "acon": { "employee_id": "...", "session_id": "..." },
      //   "vcon": { "employee_id": "...", "month": "2026-06" }
      // }
      //
      // The ApiService injects the acon block automatically when
      // requireAuth: true — we only build vcon.
      final vcon = <String, dynamic>{
        'employee_id': widget.employeeId,
        'month': _monthParam,
      };

      final res = await _apiService.callApi(
        requestTag: 'get_employee_monthly_attendance',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      if (res['error'] == true) {
        setState(() {
          _errorMessage =
              res['message']?.toString() ?? 'Failed to load attendance';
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
          _errorMessage =
              content['message']?.toString() ?? 'Failed to load attendance';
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

      final rawDays = (data['daily_breakdown'] as List?) ?? [];
      final days =
          rawDays
              .whereType<Map>()
              .map((e) => AttendanceDay.fromJson(Map<String, dynamic>.from(e)))
              .toList()
            ..sort((a, b) => b.date.compareTo(a.date)); // latest first

      final rawSummary = data['summary'] as Map<String, dynamic>?;
      final summary =
          rawSummary != null
              ? MonthSummary.fromJson(rawSummary)
              : MonthSummary.empty();

      setState(() {
        _days = days;
        _summary = summary;
        _employeeName = data['employee_name']?.toString() ?? '';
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

  void _shiftMonth(int delta) {
    final target = DateTime(
      _selectedMonth.year,
      _selectedMonth.month + delta,
      1,
    );
    final now = DateTime.now();
    final thisMonth = DateTime(now.year, now.month, 1);
    if (target.isAfter(thisMonth)) return; // don't allow future months
    HapticFeedback.selectionClick();
    setState(() => _selectedMonth = target);
    _loadAttendance();
  }

  Future<void> _pickMonth() async {
    HapticFeedback.selectionClick();
    final now = DateTime.now();
    int pickerYear = _selectedMonth.year;

    final picked = await showDialog<DateTime>(
      context: context,
      barrierColor: _ink.withOpacity(0.45),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final canGoNextYear = pickerYear < now.year;
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 28),
              child: Container(
                width: 340,
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: _ink.withOpacity(0.18),
                      blurRadius: 30,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Title row
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _accentSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.calendar_month_rounded,
                            color: _accent,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Select Month',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: const BoxDecoration(
                              color: _surface,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: _inkLight,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    // Year navigator
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _monthNavButton(
                          Icons.chevron_left_rounded,
                          enabled: true,
                          onTap: () => setDialogState(() => pickerYear -= 1),
                        ),
                        Text(
                          '$pickerYear',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                        _monthNavButton(
                          Icons.chevron_right_rounded,
                          enabled: canGoNextYear,
                          onTap:
                              canGoNextYear
                                  ? () => setDialogState(() => pickerYear += 1)
                                  : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Month grid
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 12,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 1.8,
                          ),
                      itemBuilder: (ctx, i) {
                        final month = i + 1;
                        final candidate = DateTime(pickerYear, month, 1);
                        final thisMonth = DateTime(now.year, now.month, 1);
                        final disabled = candidate.isAfter(thisMonth);
                        final selected =
                            candidate.year == _selectedMonth.year &&
                            candidate.month == _selectedMonth.month;

                        return GestureDetector(
                          onTap:
                              disabled
                                  ? null
                                  : () => Navigator.pop(ctx, candidate),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              gradient:
                                  selected
                                      ? const LinearGradient(
                                        colors: [
                                          _accentGradientStart,
                                          _accentGradientEnd,
                                        ],
                                      )
                                      : null,
                              color: selected ? null : _surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected ? Colors.transparent : _border,
                              ),
                            ),
                            child: Text(
                              DateFormat('MMM').format(candidate),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color:
                                    disabled
                                        ? _inkLighter
                                        : selected
                                        ? _white
                                        : _ink,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (picked != null &&
        (picked.year != _selectedMonth.year ||
            picked.month != _selectedMonth.month)) {
      setState(() => _selectedMonth = picked);
      _loadAttendance();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _white,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        surfaceTintColor: _white,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: _ink,
            size: 18,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Attendance History',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        // Month selector now lives in the header itself, right below the
        // title, instead of as a separate block in the body.
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(62),
          child: _buildMonthHeaderBar(),
        ),
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          color: _accent,
          onRefresh: _loadAttendance,
          child:
              _isLoading
                  ? _buildShimmerList()
                  : _errorMessage.isNotEmpty
                  ? _buildError()
                  : _days.isEmpty
                  ? _buildEmpty()
                  : _buildList(),
        ),
      ),
    );
  }

  // ── Month selector (in the AppBar header) ──────────────────────────────
  Widget _buildMonthHeaderBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          _monthNavButton(
            Icons.chevron_left_rounded,
            enabled: true,
            onTap: () => _shiftMonth(-1),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: _pickMonth,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_accentSoft, _accent.withOpacity(0.06)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _accent.withOpacity(0.18)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.calendar_month_rounded,
                      size: 16,
                      color: _accent,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('MMMM yyyy').format(_selectedMonth),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: _accent,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _monthNavButton(
            Icons.chevron_right_rounded,
            enabled: !_isCurrentOrFutureMonth,
            onTap: _isCurrentOrFutureMonth ? null : () => _shiftMonth(1),
          ),
        ],
      ),
    );
  }

  Widget _monthNavButton(
    IconData icon, {
    required bool enabled,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: const BoxDecoration(
          color: _surface,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 20, color: enabled ? _ink : _inkLighter),
      ),
    );
  }

  // ── Content list ────────────────────────────────────────────────────────
  Widget _buildList() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        _buildSummaryCard(),
        const SizedBox(height: 18),
        ..._buildTimeline(),
      ],
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: _ink.withOpacity(0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Hero strip — total hours worked, the headline number.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [_accentGradientStart, _accentGradientEnd],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.timer_rounded,
                    color: _white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _summary.reportedTotalHours,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: _white,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        'Hours worked · ${DateFormat('MMMM').format(_selectedMonth)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _white.withOpacity(0.88),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_summary.reportedWorkingDays > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${_summary.reportedWorkingDays} working days',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: _white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Stat tiles.
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: _summaryTile(
                    Icons.check_circle_rounded,
                    'Present',
                    '${_summary.reportedPresent}',
                    _success,
                    _successSoft,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _summaryTile(
                    Icons.cancel_rounded,
                    'Absent',
                    '${_summary.reportedAbsent}',
                    _danger,
                    _dangerSoft,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _summaryTile(
                    Icons.beach_access_rounded,
                    'Leave',
                    '${_summary.reportedLeave}',
                    _purple,
                    _purpleSoft,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _summaryTile(
                    Icons.schedule_rounded,
                    'Late',
                    '${_summary.attendanceLateCount}',
                    _amber,
                    _amberSoft,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryTile(
    IconData icon,
    String label,
    String value,
    Color color,
    Color soft,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: _inkLight,
            ),
          ),
        ],
      ),
    );
  }

  // ── Timeline ─────────────────────────────────────────────────────────────
  List<Widget> _buildTimeline() {
    return List.generate(_days.length, (i) {
      final day = _days[i];
      final isLast = i == _days.length - 1;
      return _buildTimelineRow(day, isLast: isLast);
    });
  }

  Widget _buildTimelineRow(AttendanceDay day, {required bool isLast}) {
    final date = day.parsedDate;
    final style = _styleFor(day.effectiveStatus);
    final dayName = date != null ? DateFormat('EEE').format(date) : '';
    final dayNum = date != null ? DateFormat('d').format(date) : '';

    final details = <String>[];
    if (day.reported.minutes > 0) {
      details.add('Worked ${day.reported.hours} hrs');
    }
    if (day.attendance.checkInTime != null ||
        day.attendance.checkOutTime != null) {
      final inT = day.attendance.checkInTime ?? '—';
      final outT = day.attendance.checkOutTime ?? '—';
      details.add('Check-in $inT • Check-out $outT');
    }
    if (day.attendance.permissionMins > 0) {
      details.add('Permission ${day.attendance.permissionMins} mins');
    }

    final isLate = day.attendance.isLate && day.attendance.lateByMins > 0;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Day name + number column
          SizedBox(
            width: 42,
            child: Column(
              children: [
                Text(
                  dayName,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _inkLight,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  dayNum,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Dot + connecting line
          Column(
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  color: style.color,
                  shape: BoxShape.circle,
                ),
              ),
              if (!isLast)
                Expanded(child: Container(width: 1.4, color: _border)),
            ],
          ),
          const SizedBox(width: 14),
          // Status card
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          style.label,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: style.color,
                          ),
                        ),
                        const Spacer(),
                        if (isLate)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _amberSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 11,
                                  color: _amber,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  'Late ${day.attendance.lateByMins}m',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _amber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (day.reported.minutes > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: style.soft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              day.reported.hours,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: style.color,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ...details.map(
                        (d) => Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            d,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _inkLight,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Shimmer loading ─────────────────────────────────────────────────────
  Widget _buildShimmerList() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Container(
          height: 70,
          decoration: BoxDecoration(
            color: _border,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        const SizedBox(height: 18),
        ...List.generate(
          6,
          (_) => Container(
            margin: const EdgeInsets.only(bottom: 14),
            height: 76,
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(14),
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
                child: const Icon(
                  Icons.error_outline_rounded,
                  color: _danger,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Something went wrong',
                style: TextStyle(
                  fontSize: 15,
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
                onTap: _loadAttendance,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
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
                child: const Icon(
                  Icons.event_busy_rounded,
                  color: _accent,
                  size: 36,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'No records found',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'No attendance data for ${DateFormat('MMMM yyyy').format(_selectedMonth)}',
                style: const TextStyle(fontSize: 13, color: _inkLight),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
