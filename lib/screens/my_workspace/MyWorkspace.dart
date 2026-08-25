// lib/screens/dashboard/workspace_dashboard.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// WORKSPACE DASHBOARD
//
// API used:
//   • get_employee_day_summary → employee attendance, hours, score, monthly
//     summary for a given employee and date
//
// Request format:
//   {
//     "redir": { "for": "web", "request": "get_employee_day_summary" },
//     "acon": { "employee_id": "EID_00065", "session_id": "..." },
//     "vcon": { "employee_id": "EID_00065", "date": "2026-06-30" }
//   }
//
// UX:
//   • Clean, modern design with gradient accents and glass-morphism cards
//   • Animated counters and smooth transitions
//   • Date picker to view any day's summary
//   • Quick stats cards with icons and color coding
//   • Attendance timeline with visual indicators
//   • Monthly summary with progress bars
//   • Pull-to-refresh support
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import 'fine_history_screen.dart';
import 'attendance_history_screen.dart';
import 'my_allowance_screen.dart';
import '../../mixins/page_analytics_mixin.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS
// ─────────────────────────────────────────────────────────────────────────────
const Color _white = Color(0xFFFFFFFF);
const Color _surface = Color(0xFFF0F2F8);
const Color _ink = Color(0xFF111318);
const Color _inkLight = Color(0xFF6B7280);
const Color _inkLighter = Color(0xFFB0B8C8);
const Color _border = Color(0xFFE4E8F0);

const Color _accent = Color(0xFF3B6FFF);
const Color _accentDeep = Color(0xFF6C4EFF);
const Color _accentSoft = Color(0xFFEAEEFF);
const Color _accentGradientStart = Color(0xFF3B6FFF);
const Color _accentGradientEnd = Color(0xFF8B5CF6);

const Color _success = Color(0xFF10B981);
const Color _warning = Color(0xFFF59E0B);
const Color _danger = Color(0xFFEF4444);
const Color _info = Color(0xFF3B82F6);
const Color _purple = Color(0xFF8B5CF6);
const Color _cyan = Color(0xFF06B6D4);
const Color _rose = Color(0xFFF43F5E);
const Color _amber = Color(0xFFD97706);

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
class AttendanceData {
  final String? checkInTime;
  final String? checkOutTime;
  final String scheduledInTime;
  final String scheduledOutTime;
  final bool isLate;
  final int lateByMins;
  final String currentStatus;
  final bool isFullDay;
  final bool isHalfDay;
  final bool isLeave;
  final bool isPermission;
  final int permissionMins;

  const AttendanceData({
    this.checkInTime,
    this.checkOutTime,
    required this.scheduledInTime,
    required this.scheduledOutTime,
    required this.isLate,
    required this.lateByMins,
    required this.currentStatus,
    required this.isFullDay,
    required this.isHalfDay,
    required this.isLeave,
    required this.isPermission,
    required this.permissionMins,
  });

  bool get isPresent =>
      checkInTime != null &&
      checkInTime!.isNotEmpty &&
      currentStatus != 'Absent';
  bool get isCheckedOut => checkOutTime != null && checkOutTime!.isNotEmpty;
  bool get isNotMarked => currentStatus.toLowerCase() == 'not marked';

  factory AttendanceData.fromJson(Map<String, dynamic> j) => AttendanceData(
    checkInTime: j['check_in_time']?.toString(),
    checkOutTime: j['check_out_time']?.toString(),
    scheduledInTime: j['scheduled_in_time']?.toString() ?? '08:00:00',
    scheduledOutTime: j['scheduled_out_time']?.toString() ?? '16:30:00',
    isLate: j['is_late'] ?? false,
    lateByMins: int.tryParse(j['late_by_mins']?.toString() ?? '') ?? 0,
    currentStatus: j['current_status']?.toString() ?? 'Not Marked',
    isFullDay: j['is_full_day'] ?? false,
    isHalfDay: j['is_half_day'] ?? false,
    isLeave: j['is_leave'] ?? false,
    isPermission: j['is_permission'] ?? false,
    permissionMins: int.tryParse(j['permission_mins']?.toString() ?? '') ?? 0,
  );
}

class HoursData {
  final int totalWorkingMinutes;
  final String totalWorkingHours;
  final int productiveMinutes;
  final String productiveHours;
  final Map<String, BreakData> othersBreakdown;
  final int todayPermissionMinutes;
  final String todayPermissionHours;

  const HoursData({
    required this.totalWorkingMinutes,
    required this.totalWorkingHours,
    required this.productiveMinutes,
    required this.productiveHours,
    required this.othersBreakdown,
    required this.todayPermissionMinutes,
    required this.todayPermissionHours,
  });

  factory HoursData.fromJson(Map<String, dynamic> j) {
    final breakdown = <String, BreakData>{};
    final rawOthers = j['others_breakdown'];
    if (rawOthers is Map) {
      rawOthers.forEach((key, value) {
        if (value is Map) {
          breakdown[key.toString()] = BreakData.fromJson(
            Map<String, dynamic>.from(value),
          );
        }
      });
    }
    // If rawOthers is a List (e.g. PHP encodes an empty associative array
    // as `[]` instead of `{}`), there's nothing to parse — breakdown stays empty.
    return HoursData(
      totalWorkingMinutes:
          int.tryParse(j['total_working_minutes']?.toString() ?? '') ?? 0,
      totalWorkingHours: j['total_working_hours']?.toString() ?? '0:00',
      productiveMinutes:
          int.tryParse(j['productive_minutes']?.toString() ?? '') ?? 0,
      productiveHours: j['productive_hours']?.toString() ?? '0:00',
      othersBreakdown: breakdown,
      todayPermissionMinutes:
          int.tryParse(j['today_permission_minutes']?.toString() ?? '') ?? 0,
      todayPermissionHours: j['today_permission_hours']?.toString() ?? '0:00',
    );
  }
}

class BreakData {
  final int minutes;
  final String hours;

  const BreakData({required this.minutes, required this.hours});

  factory BreakData.fromJson(Map<String, dynamic> j) => BreakData(
    minutes: int.tryParse(j['minutes']?.toString() ?? '') ?? 0,
    hours: j['hours']?.toString() ?? '0:00',
  );
}

class ScoreData {
  final int totalReportedScore;
  final int totalApprovedScore;

  const ScoreData({
    required this.totalReportedScore,
    required this.totalApprovedScore,
  });

  factory ScoreData.fromJson(Map<String, dynamic> j) => ScoreData(
    totalReportedScore:
        int.tryParse(j['total_reported_score']?.toString() ?? '') ?? 0,
    totalApprovedScore:
        int.tryParse(j['total_approved_score']?.toString() ?? '') ?? 0,
  );
}

class MonthToDateData {
  final String monthStart;
  final int permissionMins;
  final String permissionHours;

  const MonthToDateData({
    required this.monthStart,
    required this.permissionMins,
    required this.permissionHours,
  });

  factory MonthToDateData.fromJson(Map<String, dynamic> j) => MonthToDateData(
    monthStart: j['month_start']?.toString() ?? '',
    permissionMins: int.tryParse(j['permission_mins']?.toString() ?? '') ?? 0,
    permissionHours: j['permission_hours']?.toString() ?? '0:00',
  );
}

class MonthlyAttendance {
  final int presentCount;
  final int absentCount;
  final int fullDayCount;
  final int halfDayCount;
  final int leaveCount;
  final int workingDays;
  final int lateCount;
  final int totalLateMinutes;
  final String totalLateHours;
  final int totalWorkingMinutes;
  final String totalWorkingHours;
  final int permissionMins;
  final String permissionHours;

  const MonthlyAttendance({
    required this.presentCount,
    required this.absentCount,
    required this.fullDayCount,
    required this.halfDayCount,
    required this.leaveCount,
    required this.workingDays,
    required this.lateCount,
    required this.totalLateMinutes,
    required this.totalLateHours,
    required this.totalWorkingMinutes,
    required this.totalWorkingHours,
    required this.permissionMins,
    required this.permissionHours,
  });

  factory MonthlyAttendance.fromJson(Map<String, dynamic> j) =>
      MonthlyAttendance(
        presentCount: int.tryParse(j['present_count']?.toString() ?? '') ?? 0,
        absentCount: int.tryParse(j['absent_count']?.toString() ?? '') ?? 0,
        fullDayCount: int.tryParse(j['full_day_count']?.toString() ?? '') ?? 0,
        halfDayCount: int.tryParse(j['half_day_count']?.toString() ?? '') ?? 0,
        leaveCount: int.tryParse(j['leave_count']?.toString() ?? '') ?? 0,
        workingDays: int.tryParse(j['working_days']?.toString() ?? '') ?? 0,
        lateCount: int.tryParse(j['late_count']?.toString() ?? '') ?? 0,
        totalLateMinutes:
            int.tryParse(j['total_late_minutes']?.toString() ?? '') ?? 0,
        totalLateHours: j['total_late_hours']?.toString() ?? '0:00',
        totalWorkingMinutes:
            int.tryParse(j['total_working_minutes']?.toString() ?? '') ?? 0,
        totalWorkingHours: j['total_working_hours']?.toString() ?? '0:00',
        permissionMins:
            int.tryParse(j['permission_mins']?.toString() ?? '') ?? 0,
        permissionHours: j['permission_hours']?.toString() ?? '0:00',
      );
}

class MonthlyReported {
  final int daysWithLoggedHours;
  final int presentCount;
  final int absentCount;
  final int fullDayCount;
  final int halfDayCount;
  final int leaveDayCount;
  final int workingDays;
  final int totalWorkingMinutes;
  final String totalWorkingHours;

  const MonthlyReported({
    required this.daysWithLoggedHours,
    required this.presentCount,
    required this.absentCount,
    required this.fullDayCount,
    required this.halfDayCount,
    required this.leaveDayCount,
    required this.workingDays,
    required this.totalWorkingMinutes,
    required this.totalWorkingHours,
  });

  factory MonthlyReported.fromJson(Map<String, dynamic> j) => MonthlyReported(
    daysWithLoggedHours:
        int.tryParse(j['days_with_logged_hours']?.toString() ?? '') ?? 0,
    presentCount: int.tryParse(j['present_count']?.toString() ?? '') ?? 0,
    absentCount: int.tryParse(j['absent_count']?.toString() ?? '') ?? 0,
    fullDayCount: int.tryParse(j['full_day_count']?.toString() ?? '') ?? 0,
    halfDayCount: int.tryParse(j['half_day_count']?.toString() ?? '') ?? 0,
    leaveDayCount: int.tryParse(j['leave_day_count']?.toString() ?? '') ?? 0,
    workingDays: int.tryParse(j['working_days']?.toString() ?? '') ?? 0,
    totalWorkingMinutes:
        int.tryParse(j['total_working_minutes']?.toString() ?? '') ?? 0,
    totalWorkingHours: j['total_working_hours']?.toString() ?? '0:00',
  );
}

class MonthlySummary {
  final String monthStart;
  final String monthEnd;
  final int calendarDaysElapsed;
  final MonthlyAttendance attendance;
  final MonthlyReported reported;

  const MonthlySummary({
    required this.monthStart,
    required this.monthEnd,
    required this.calendarDaysElapsed,
    required this.attendance,
    required this.reported,
  });

  factory MonthlySummary.fromJson(Map<String, dynamic> j) => MonthlySummary(
    monthStart: j['month_start']?.toString() ?? '',
    monthEnd: j['month_end']?.toString() ?? '',
    calendarDaysElapsed:
        int.tryParse(j['calendar_days_elapsed']?.toString() ?? '') ?? 0,
    attendance: MonthlyAttendance.fromJson(
      j['attendance'] as Map<String, dynamic>? ?? {},
    ),
    reported: MonthlyReported.fromJson(
      j['reported'] as Map<String, dynamic>? ?? {},
    ),
  );
}

class EmployeeDaySummary {
  final String employeeId;
  final String employeeName;
  final String date;
  final AttendanceData attendance;
  final HoursData hours;
  final ScoreData score;
  final MonthToDateData monthToDate;
  final MonthlySummary monthlySummary;

  const EmployeeDaySummary({
    required this.employeeId,
    required this.employeeName,
    required this.date,
    required this.attendance,
    required this.hours,
    required this.score,
    required this.monthToDate,
    required this.monthlySummary,
  });

  factory EmployeeDaySummary.fromJson(Map<String, dynamic> j) =>
      EmployeeDaySummary(
        employeeId: j['employee_id']?.toString() ?? '',
        employeeName: j['employee_name']?.toString() ?? '',
        date: j['date']?.toString() ?? '',
        attendance: AttendanceData.fromJson(
          j['attendance'] as Map<String, dynamic>? ?? {},
        ),
        hours: HoursData.fromJson(j['hours'] as Map<String, dynamic>? ?? {}),
        score: ScoreData.fromJson(j['score'] as Map<String, dynamic>? ?? {}),
        monthToDate: MonthToDateData.fromJson(
          j['month_to_date'] as Map<String, dynamic>? ?? {},
        ),
        monthlySummary: MonthlySummary.fromJson(
          j['monthly_summary'] as Map<String, dynamic>? ?? {},
        ),
      );

  // Helper to get attendance status color
  Color get statusColor {
    final status = attendance.currentStatus.toLowerCase();
    if (status == 'present') return _success;
    if (status == 'absent') return _danger;
    if (status == 'not marked') return _inkLighter;
    if (status == 'leave') return _warning;
    if (status == 'half day') return _amber;
    if (status == 'permission') return _info;
    return _inkLight;
  }

  // Helper to get attendance status icon
  IconData get statusIcon {
    final status = attendance.currentStatus.toLowerCase();
    if (status == 'present') return Icons.check_circle_rounded;
    if (status == 'absent') return Icons.cancel_rounded;
    if (status == 'not marked') return Icons.help_outline_rounded;
    if (status == 'leave') return Icons.beach_access_rounded;
    if (status == 'half day') return Icons.wb_sunny_rounded;
    if (status == 'permission') return Icons.access_time_rounded;
    return Icons.help_outline_rounded;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DASHBOARD SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class WorkspaceDashboardScreen extends StatefulWidget {
  final String employeeId;

  const WorkspaceDashboardScreen({super.key, required this.employeeId});

  @override
  State<WorkspaceDashboardScreen> createState() =>
      _WorkspaceDashboardScreenState();
}

class _WorkspaceDashboardScreenState extends State<WorkspaceDashboardScreen>
    with SingleTickerProviderStateMixin, PageAnalyticsMixin {
  // ✅ ADD PageAnalyticsMixin

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'HR';

  @override
  String getAnalyticsPageName() => 'MyWorkspace';
  final ApiService _apiService = ApiService();

  EmployeeDaySummary? _summary;
  bool _isLoading = false;
  String _errorMessage = '';
  DateTime _selectedDate = DateTime.now();

  // Animation controllers
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _loadDashboard();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _fadeController.reset();
    });

    try {
      // Request format matching your reference:
      // {
      //   "redir": { "for": "web", "request": "get_employee_day_summary" },
      //   "acon": { "employee_id": "EID_00065", "session_id": "..." },
      //   "vcon": { "employee_id": "EID_00065", "date": "2026-06-30" }
      // }
      //
      // Note: ApiService.callApi(requireAuth: true) automatically injects
      // the acon block with employee_id and session_id from stored session.
      // We just need to pass the vcon data.

      final vcon = <String, dynamic>{
        'employee_id': widget.employeeId,
        'date': _formatDate(_selectedDate),
      };

      // The ApiService will handle the acon block automatically
      // when requireAuth: true is set.
      final res = await _apiService.callApi(
        requestTag: 'get_employee_day_summary',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      if (res['error'] == true) {
        setState(() {
          _errorMessage =
              res['message']?.toString() ?? 'Failed to load dashboard data';
          _isLoading = false;
        });
        return;
      }

      // Check if response has content.data structure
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
              content['message']?.toString() ?? 'Failed to load dashboard data';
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

      setState(() {
        _summary = EmployeeDaySummary.fromJson(data);
        _isLoading = false;
        _fadeController.forward();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  String _formatDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _formatDisplayDate(DateTime d) {
    final formatter = DateFormat('EEEE, d MMM yyyy');
    return formatter.format(d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _errorMessage.isNotEmpty
                      ? _buildError()
                      : _summary == null
                      ? _buildEmpty()
                      : FadeTransition(
                        opacity: _fadeAnimation,
                        child: RefreshIndicator(
                          color: _accent,
                          onRefresh: _loadDashboard,
                          child: SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 8),
                                _buildAttendanceCard(_summary!),
                                const SizedBox(height: 12),
                                _buildBreakdownCard(_summary!),
                                const SizedBox(height: 12),
                                _buildReportedApprovedCard(_summary!),
                                const SizedBox(height: 12),
                                _buildPermissionMonthCard(_summary!),
                                const SizedBox(height: 12),
                                _buildQuickActionsRow(),
                              ],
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

  // ── Quick Actions ────────────────────────────────────────────────────────
  Widget _buildQuickActionsRow() {
    return Column(
      children: [
        _buildQuickActionButton(
          label: 'View Fines',
          icon: Icons.receipt_long_rounded,
          iconColor: _danger,
          iconBg: const Color(0xFFFDEDED),
          onTap: () {
            HapticFeedback.selectionClick();
            Navigator.push(
              context,
              MaterialPageRoute(
                builder:
                    (_) => FineHistoryScreen(employeeId: widget.employeeId),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        _buildQuickActionButton(
          label: 'Attendance',
          icon: Icons.event_available_rounded,
          iconColor: _accent,
          iconBg: const Color(0xFFEAEEFF),
          onTap: () {
            HapticFeedback.selectionClick();
            Navigator.push(
              context,
              MaterialPageRoute(
                builder:
                    (_) =>
                        AttendanceHistoryScreen(employeeId: widget.employeeId),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        _buildQuickActionButton(
          label: 'Allowance',
          icon: Icons.account_balance_wallet_rounded,
          iconColor: _success,
          iconBg: const Color(0xFFE8F9EE),
          onTap: () {
            HapticFeedback.selectionClick();
            Navigator.push(
              context,
              MaterialPageRoute(
                builder:
                    (_) => MyAllowanceScreen(employeeId: widget.employeeId),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildQuickActionButton({
    required String label,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: _inkLighter,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  // ── Header ─────────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: _white,
        border: const Border(bottom: BorderSide(color: _border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).maybePop();
            },
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: const Center(
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: _ink,
                  size: 16,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Workspace',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                Text(
                  _formatDisplayDate(_selectedDate),
                  style: const TextStyle(fontSize: 11, color: _inkLight),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (_summary != null) _buildStatusBadge(_summary!),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(EmployeeDaySummary summary) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color:
            summary.attendance.isPresent
                ? _success.withOpacity(0.12)
                : (summary.attendance.isNotMarked
                    ? _inkLighter.withOpacity(0.15)
                    : _danger.withOpacity(0.12)),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color:
              summary.attendance.isPresent
                  ? _success.withOpacity(0.3)
                  : (summary.attendance.isNotMarked
                      ? _inkLighter.withOpacity(0.3)
                      : _danger.withOpacity(0.3)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            summary.attendance.isPresent
                ? Icons.check_circle_rounded
                : (summary.attendance.isNotMarked
                    ? Icons.help_outline_rounded
                    : Icons.cancel_rounded),
            size: 14,
            color:
                summary.attendance.isPresent
                    ? _success
                    : (summary.attendance.isNotMarked ? _inkLighter : _danger),
          ),
          const SizedBox(width: 4),
          Text(
            summary.attendance.currentStatus,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color:
                  summary.attendance.isPresent
                      ? _success
                      : (summary.attendance.isNotMarked
                          ? _inkLighter
                          : _danger),
            ),
          ),
        ],
      ),
    );
  }

  // ── Attendance Card ──────────────────────────────────────────────────────
  Widget _buildAttendanceCard(EmployeeDaySummary summary) {
    final att = summary.attendance;
    final hasCheckIn = att.checkInTime != null && att.checkInTime!.isNotEmpty;
    final hasCheckOut =
        att.checkOutTime != null && att.checkOutTime!.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.access_time_rounded, color: _accent, size: 18),
              const SizedBox(width: 8),
              const Text(
                'Today\'s Attendance',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const Spacer(),
              if (att.isLate) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _danger.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.warning_rounded,
                        color: _danger,
                        size: 12,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Late ${att.lateByMins}m',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildTimeBlock(
                icon: Icons.login_rounded,
                label: 'Check In',
                time: hasCheckIn ? _formatTime(att.checkInTime!) : '--:--',
                isActive: hasCheckIn,
                color: _success,
              ),
              const SizedBox(width: 16),
              _buildTimeBlock(
                icon: Icons.logout_rounded,
                label: 'Check Out',
                time: hasCheckOut ? _formatTime(att.checkOutTime!) : '--:--',
                isActive: hasCheckOut,
                color: _danger,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildTimeBlock(
                  icon: Icons.schedule_rounded,
                  label: 'Working Hours',
                  time: summary.hours.totalWorkingHours,
                  isActive: summary.hours.totalWorkingMinutes > 0,
                  color: _info,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildMiniStat(
                label: 'Scheduled In',
                value: _formatTime(att.scheduledInTime),
                color: _inkLight,
              ),
              const SizedBox(width: 16),
              _buildMiniStat(
                label: 'Scheduled Out',
                value: _formatTime(att.scheduledOutTime),
                color: _inkLight,
              ),
              const SizedBox(width: 16),
              _buildMiniStat(
                label: 'Break Time',
                value: _formatBreakTime(summary.hours.othersBreakdown),
                color: _amber,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimeBlock({
    required IconData icon,
    required String label,
    required String time,
    required bool isActive,
    required Color color,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: isActive ? color : _inkLighter),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: _inkLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            time,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: isActive ? _ink : _inkLighter,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat({
    required String label,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: _inkLighter,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ── Breakdown Card (Today's Time Breakdown) ────────────────────────────
  Widget _buildBreakdownCard(EmployeeDaySummary summary) {
    final breakdown = summary.hours.othersBreakdown;
    final hasBreakdown = breakdown.isNotEmpty;
    final totalMins = summary.hours.totalWorkingMinutes;
    final productiveMins = summary.hours.productiveMinutes;
    final breakMins = breakdown.values.fold(0, (sum, b) => sum + b.minutes);
    final breakHours = _formatMinutes(breakMins);

    final double productivePct =
        totalMins > 0
            ? (productiveMins / totalMins * 100).clamp(0, 100).toDouble()
            : 0.0;
    final double breakPct =
        totalMins > 0
            ? (breakMins / totalMins * 100).clamp(0, 100).toDouble()
            : 0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accentGradientStart, _accentGradientEnd],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.pie_chart_rounded,
                  color: _white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  "Today's Time Breakdown",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── Stacked ratio bar (productive vs break vs remaining) ──────
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  Expanded(
                    flex: (productivePct * 10).round().clamp(1, 1000),
                    child: Container(color: _success),
                  ),
                  Expanded(
                    flex: (breakPct * 10).round().clamp(1, 1000),
                    child: Container(color: _amber),
                  ),
                  Expanded(
                    flex: ((100 - productivePct - breakPct).clamp(0, 100) * 10)
                        .round()
                        .clamp(1, 1000),
                    child: Container(color: _surface),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // ── Three headline stats: Total / Productive / Break ───────────
          Row(
            children: [
              Expanded(
                child: _buildHeadlineStat(
                  label: 'Total Working',
                  value: summary.hours.totalWorkingHours,
                  icon: Icons.schedule_rounded,
                  color: _accent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildHeadlineStat(
                  label: 'Productive',
                  value: summary.hours.productiveHours,
                  icon: Icons.trending_up_rounded,
                  color: _success,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildHeadlineStat(
                  label: 'Break',
                  value: breakHours,
                  icon: Icons.free_breakfast_rounded,
                  color: _amber,
                ),
              ),
            ],
          ),

          // ── Detail rows for each item inside "Others / Break" ─────────
          if (hasBreakdown) ...[
            const SizedBox(height: 14),
            const Text(
              'Break Details',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _inkLight,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(height: 8),
            ...breakdown.entries.map((entry) {
              final itemPct =
                  breakMins > 0
                      ? (entry.value.minutes / breakMins * 100).clamp(0, 100)
                      : 0.0;
              final itemColor = _breakItemColor(entry.key);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: itemColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: Text(
                        entry.key,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _ink,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: itemPct / 100,
                          minHeight: 5,
                          backgroundColor: _border,
                          valueColor: AlwaysStoppedAnimation<Color>(itemColor),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 44,
                      child: Text(
                        entry.value.hours,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: itemColor,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Color _breakItemColor(String key) {
    final k = key.toLowerCase();
    if (k.contains('lunch')) return _amber;
    if (k.contains('permission')) return _info;
    if (k.contains('break')) return _cyan;
    return _rose;
  }

  Widget _buildHeadlineStat({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    String? sublabel,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: _ink,
            ),
          ),
          if (sublabel != null)
            Text(
              sublabel,
              style: const TextStyle(
                fontSize: 9,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  // ── Reported / Approved Card ────────────────────────────────────────────
  // Employee-reported figures vs admin-approved (verified) figures, plus
  // this month's attendance breakdown as seen from the reported data.
  Widget _buildReportedApprovedCard(EmployeeDaySummary summary) {
    final rep = summary.monthlySummary.reported;
    final att = summary.monthlySummary.attendance;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _success.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.fact_check_rounded,
                  color: _success,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Reported / Approved',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  DateFormat('MMM yyyy').format(_selectedDate),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'What you reported vs what admin has verified',
            style: TextStyle(
              fontSize: 10.5,
              color: _inkLight,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),

          // Column headers
          Row(
            children: [
              const Expanded(flex: 3, child: SizedBox()),
              Expanded(
                flex: 2,
                child: _buildCompareHeaderChip(
                  label: 'Employee',
                  icon: Icons.person_rounded,
                  color: _info,
                ),
              ),
              const SizedBox(width: 6),
              const SizedBox(width: 14),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: _buildCompareHeaderChip(
                  label: 'Admin',
                  icon: Icons.verified_rounded,
                  color: _success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          _buildCompareRow(
            label: 'Present',
            employeeValue: rep.presentCount,
            adminValue: att.presentCount,
          ),
          _buildCompareRow(
            label: 'Absent',
            employeeValue: rep.absentCount,
            adminValue: att.absentCount,
          ),
          _buildCompareRow(
            label: 'Full Day',
            employeeValue: rep.fullDayCount,
            adminValue: att.fullDayCount,
          ),
          _buildCompareRow(
            label: 'Half Day',
            employeeValue: rep.halfDayCount,
            adminValue: att.halfDayCount,
          ),
          _buildCompareRow(
            label: 'Leave Day',
            employeeValue: rep.leaveDayCount,
            adminValue: att.leaveCount,
          ),
          _buildCompareRow(
            label: 'Working Days',
            employeeValue: rep.workingDays,
            adminValue: att.workingDays,
            isLast: true,
          ),
        ],
      ),
    );
  }

  Widget _buildCompareHeaderChip({
    required String label,
    required IconData icon,
    required Color color,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 11, color: color),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  // Side-by-side comparison of one attendance parameter as reported by the
  // employee vs recorded/verified by admin, with a match/mismatch indicator.
  Widget _buildCompareRow({
    required String label,
    required int employeeValue,
    required int adminValue,
    bool isLast = false,
  }) {
    final matches = employeeValue == adminValue;

    return Container(
      margin: EdgeInsets.only(bottom: isLast ? 0 : 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: _surface.withOpacity(0.6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: _buildCompareValuePill(employeeValue, _info),
          ),
          SizedBox(
            width: 26,
            child: Icon(
              matches
                  ? Icons.check_circle_rounded
                  : Icons.compare_arrows_rounded,
              size: 14,
              color: matches ? _success : _warning,
            ),
          ),
          Expanded(
            flex: 2,
            child: _buildCompareValuePill(adminValue, _success),
          ),
        ],
      ),
    );
  }

  Widget _buildCompareValuePill(int value, Color color) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          value.toString(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ),
    );
  }

  // ── Permission This Month Card ──────────────────────────────────────────
  // Employees get a 2 hour (120 min) permission allowance per month. Shows
  // a progress bar with a marker stripe at the 2 hr limit; fills green while
  // under the limit (showing minutes left), and turns red and keeps filling
  // past the marker once the limit is crossed.
  Widget _buildPermissionMonthCard(EmployeeDaySummary summary) {
    const int limitMins = 120; // 2 hrs allowed per month
    final usedMins = summary.monthToDate.permissionMins;
    final isOverLimit = usedMins > limitMins;
    final remainingMins = limitMins - usedMins;
    final overMins = usedMins - limitMins;
    final barColor = isOverLimit ? _danger : _accent;

    // The bar is scaled so the 2 hr limit always sits exactly at the
    // horizontal center. Left half = 0 → 2 hrs (normal). Right half =
    // 2 hrs → 4 hrs (over the allowance, shown in red).
    const int scaleMax = limitMins * 2; // 240 mins, keeps limit at 50%
    final normalMins =
        usedMins <= 0 ? 0 : (usedMins > limitMins ? limitMins : usedMins);
    final overFillMins =
        usedMins <= limitMins
            ? 0
            : (usedMins - limitMins > limitMins
                ? limitMins
                : usedMins - limitMins);
    final remainderMins = scaleMax - normalMins - overFillMins;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color:
              isOverLimit ? _danger.withOpacity(0.3) : _border.withOpacity(0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: barColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.timer_outlined, color: barColor, size: 16),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Permission This Month',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              Text(
                '${summary.monthToDate.permissionHours} / 2:00',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: barColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Progress bar with a fixed marker line at the exact center,
          // marking the 2 hr allowance. Fill is blue up to the center;
          // anything past the center (over the limit) fills in red.
          SizedBox(
            height: 20,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      children: [
                        if (normalMins > 0)
                          Expanded(
                            flex: normalMins,
                            child: Container(color: barColor),
                          ),
                        if (overFillMins > 0)
                          Expanded(
                            flex: overFillMins,
                            child: Container(color: _danger),
                          ),
                        if (remainderMins > 0)
                          Expanded(
                            flex: remainderMins,
                            child: Container(color: _surface),
                          ),
                      ],
                    ),
                  ),
                ),
                // Fixed marker line — always dead center = 2 hr mark
                Container(
                  width: 2.5,
                  height: 20,
                  decoration: BoxDecoration(
                    color: _ink.withOpacity(0.65),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '0 min',
                style: TextStyle(
                  fontSize: 9,
                  color: _inkLighter,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '2 hr limit',
                style: TextStyle(
                  fontSize: 9,
                  color: _inkLight,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Used vs Remaining — shown explicitly, side by side, so the
          // numbers never have to be inferred from a single sentence.
          Row(
            children: [
              Expanded(
                child: _buildPermissionStat(
                  label: 'Used',
                  minutes: usedMins,
                  color: barColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildPermissionStat(
                  label: isOverLimit ? 'Over Limit' : 'Remaining',
                  minutes: isOverLimit ? overMins : remainingMins,
                  color: isOverLimit ? _danger : _success,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionStat({
    required String label,
    required int minutes,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${_formatMinutes(minutes)} ($minutes min)',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: _ink,
            ),
          ),
        ],
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────
  String _formatTime(String time) {
    try {
      final parts = time.split(':');
      if (parts.length < 2) return time;
      final h = int.parse(parts[0]);
      final m = parts[1];
      final period = h >= 12 ? 'PM' : 'AM';
      final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
      return '$h12:$m $period';
    } catch (_) {
      return time;
    }
  }

  String _formatBreakTime(Map<String, BreakData> breakdown) {
    if (breakdown.isEmpty) return '0:00';
    final total = breakdown.values.fold(0, (sum, b) => sum + b.minutes);
    final hours = total ~/ 60;
    final minutes = total % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}';
  }

  String _formatMinutes(int totalMins) {
    final hours = totalMins ~/ 60;
    final minutes = totalMins % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}';
  }

  // ── Shimmer ──────────────────────────────────────────────────────────────
  Widget _buildShimmer() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
      child: Column(children: List.generate(6, (_) => _ShimmerDashboardCard())),
    );
  }

  // ── Error ────────────────────────────────────────────────────────────────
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
              'Could not load dashboard',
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
              onTap: _loadDashboard,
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

  // ── Empty ────────────────────────────────────────────────────────────────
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
              child: const Icon(
                Icons.dashboard_rounded,
                color: _accent,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No data available',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _formatDisplayDate(_selectedDate),
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: _loadDashboard,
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
                child: const Text(
                  'Refresh',
                  style: TextStyle(
                    color: _white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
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
// SHIMMER CARD
// ─────────────────────────────────────────────────────────────────────────────
class _ShimmerDashboardCard extends StatefulWidget {
  const _ShimmerDashboardCard();

  @override
  State<_ShimmerDashboardCard> createState() => _ShimmerDashboardCardState();
}

class _ShimmerDashboardCardState extends State<_ShimmerDashboardCard>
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
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 120,
                          height: 14,
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: 80,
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
                    height: 24,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: List.generate(3, (_) {
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      height: 50,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        );
      },
    );
  }
}

// TODO Implement this library.
