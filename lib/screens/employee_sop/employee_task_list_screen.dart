// lib/screens/employee_sop/employee_task_list_screen.dart
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import 'employee_task_detail_screen.dart';
import 'employee_daily_report_screen.dart';
import 'task_info_sheet.dart';

class EmployeeTaskListScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  final DateTime? initialDate;

  /// Logged-in reviewer (manager/admin). Sent as reviewed_by_id / reviewed_by_name
  /// when saving attendance. If null they are simply omitted from the request.
  final String? reviewerId;
  final String? reviewerName;

  const EmployeeTaskListScreen({
    super.key,
    required this.employee,
    this.initialDate,
    this.reviewerId,
    this.reviewerName,
  });

  @override
  State<EmployeeTaskListScreen> createState() => _EmployeeTaskListScreenState();
}

class _EmployeeTaskListScreenState extends State<EmployeeTaskListScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();

  List<Map<String, dynamic>> _tasks = [];
  Map<String, dynamic> _summary = {};
  Map<String, dynamic>? _attendance;
  bool _savingAttendance = false;
  bool _isLoading = true;
  String _errorMessage = '';
  late DateTime _selectedDate;

  // ── Design tokens ──────────────────────────────────────────────────────────
  static const double _fontSizeBase = 14;
  static const double _fontSizeSmall = 12;
  static const double _fontSizeMedium = 15;
  static const double _fontSizeLarge = 16;
  static const double _fontSizeTitle = 18;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _primary = Color(0xFF6366F1);
  static const Color _orange = Color(0xFFF97316);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _teal = Color(0xFF14B8A6);

  String get _formattedDate =>
      '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';

  String get _displayDate {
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
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${days[_selectedDate.weekday - 1]}, ${months[_selectedDate.month - 1]} ${_selectedDate.day}';
  }

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDate ?? DateTime.now();
    _loadTasks();
  }

  Future<void> _loadTasks({bool silent = false}) async {
    if (!mounted) return;
    setState(() {
      // Silent reloads (e.g. after popping back from the task detail screen)
      // keep the current list mounted instead of swapping to the shimmer,
      // which is what preserves scroll position and any expanded KRA state.
      if (!silent) _isLoading = true;
      _errorMessage = '';
    });
    try {
      final response = await _apiService.callApi(
        requestTag: 'get_employee_tasks_list',
        vcon: {
          'employee_id': widget.employee['employee_id'],
          'is_active': 1,
          'completion_date': _formattedDate,
        },
        requireAuth: true,
      );
      if (!mounted) return;

      Map<String, dynamic> content = {};
      final rawContent = response['content'];
      if (rawContent is Map<String, dynamic>) {
        content = rawContent;
      } else if (rawContent is Map) {
        content = Map<String, dynamic>.from(rawContent);
      } else if (rawContent is List &&
          rawContent.isNotEmpty &&
          rawContent.first is Map) {
        content = Map<String, dynamic>.from(rawContent.first as Map);
      }

      final rawData = content['data'];
      final rawSummary = content['summary'];
      final rawAttendance = content['attendance'];
      setState(() {
        _attendance =
            rawAttendance is Map
                ? Map<String, dynamic>.from(rawAttendance)
                : null;
        _tasks =
        rawData is List
            ? List<Map<String, dynamic>>.from(
          rawData.whereType<Map>().map(
                (e) => Map<String, dynamic>.from(e),
          ),
        )
            : [];
        _summary =
        rawSummary is Map ? Map<String, dynamic>.from(rawSummary) : {};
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

  Future<void> _pickDate() async {
    HapticFeedback.lightImpact();
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _accent,
              onPrimary: _white,
              surface: _white,
              onSurface: _ink,
            ),
            dialogBackgroundColor: _white,
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate && mounted) {
      setState(() {
        _selectedDate = picked;
      });
      _loadTasks();
    }
  }

  void _goToPreviousDate() {
    HapticFeedback.lightImpact();
    setState(() {
      _selectedDate = _selectedDate.subtract(const Duration(days: 1));
    });
    _loadTasks();
  }

  void _goToNextDate() {
    if (_isToday) return;
    HapticFeedback.lightImpact();
    final next = _selectedDate.add(const Duration(days: 1));
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final nextOnly = DateTime(next.year, next.month, next.day);
    if (nextOnly.isAfter(todayOnly)) return;
    setState(() {
      _selectedDate = next;
    });
    _loadTasks();
  }

  // ── UI ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final empName = widget.employee['employee_name'] as String? ?? '';
    final empId = widget.employee['employee_id'] as String? ?? '';

    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(empName, empId),
            if (!_isLoading && _errorMessage.isEmpty) _buildAttendanceCard(),
            Expanded(
              child:
              _isLoading
                  ? _buildShimmer()
                  : _errorMessage.isNotEmpty
                  ? _buildError()
                  : _tasks.isEmpty
                  ? _buildEmpty()
                  : _buildTaskList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(String empName, String empId) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 26),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  empName.isNotEmpty ? empName : empId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: _fontSizeLarge,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  empId,
                  style: const TextStyle(
                    fontSize: _fontSizeSmall,
                    fontWeight: FontWeight.w500,
                    color: _inkLight,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: _goToPreviousDate,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.chevron_left_rounded,
                    size: 18,
                    color: _accent,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: GestureDetector(
                  onTap: _pickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _displayDate,
                      style: const TextStyle(
                        fontSize: _fontSizeSmall,
                        fontWeight: FontWeight.w700,
                        color: _accent,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: _isToday ? null : _goToNextDate,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: _isToday ? const Color(0xFFF0F0F0) : _accentSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: _isToday ? const Color(0xFFB0B7C3) : _accent,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => EmployeeDailyReportScreen(
                        employee: widget.employee,
                        reportDate: _formattedDate,
                      ),
                    ),
                  );
                },
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.bar_chart_rounded,
                    color: _accent,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── ATTENDANCE ─────────────────────────────────────────────────────────────
  bool _attFlag(String key) {
    final v = _attendance?[key];
    return v == true || v == 1 || v == '1';
  }

  String _hm(dynamic t) {
    final s = t?.toString() ?? '';
    if (s.isEmpty) return '--:--';
    final p = s.split(':');
    if (p.length < 2) return s;
    return '${p[0].padLeft(2, '0')}:${p[1].padLeft(2, '0')}';
  }

  Widget _badge(IconData icon, String label, Color color, {bool soft = false}) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: soft ? _surface : color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: soft ? _border : color.withOpacity(0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: _fontSizeSmall,
              fontWeight: FontWeight.w700,
              color: color,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceCard() {
    final a = _attendance;
    final hasData = a != null && a.isNotEmpty;

    final status = a?['current_status']?.toString() ?? 'No record';
    final isFull = _attFlag('is_full_day');
    final isHalf = _attFlag('is_half_day');
    final isLeave = _attFlag('is_leave');
    final isPerm = _attFlag('is_permission');
    final permMins = (a?['permission_mins'] as num?)?.toInt() ?? 0;
    final isLate = _attFlag('is_late');
    final lateMins = (a?['late_by_mins'] as num?)?.toInt() ?? 0;
    final sessions = (a?['sessions_count'] as num?)?.toInt() ?? 0;

    final monthLabel = a?['month_label']?.toString() ?? '';
    final monthLateMins = (a?['month_late_mins'] as num?)?.toInt() ?? 0;
    final monthLateDays = (a?['month_late_days'] as num?)?.toInt() ?? 0;
    final monthPermMins = (a?['month_permission_mins'] as num?)?.toInt() ?? 0;
    final monthPermDays = (a?['month_permission_days'] as num?)?.toInt() ?? 0;

    final Color statusColor =
        isLeave
            ? _purple
            : status.toLowerCase() == 'present'
            ? _success
            : hasData
            ? _warning
            : _inkLight;
    final IconData statusIcon =
        isLeave
            ? Icons.beach_access_rounded
            : status.toLowerCase() == 'present'
            ? Icons.check_circle_rounded
            : status.toLowerCase() == 'late'
            ? Icons.schedule_rounded
            : Icons.cancel_rounded;

    final sessionList = a?['sessions'];
    bool? withinRadius;
    if (sessionList is List && sessionList.isNotEmpty && sessionList.last is Map) {
      final v = (sessionList.last as Map)['is_within_office_radius'];
      if (v is bool) withinRadius = v;
    }

    final checkOut = a?['check_out_time'];

    // Badges only appear once they carry information (no "not set" placeholder).
    final badges = <Widget>[
      if (isFull) _badge(Icons.wb_sunny_rounded, 'Full Day', _success),
      if (isHalf) _badge(Icons.timelapse_rounded, 'Half Day', _teal),
      if (isLeave) _badge(Icons.beach_access_rounded, 'Leave', _purple),
      if (isLate) _badge(Icons.alarm_rounded, 'Late ${_fmtDur(lateMins)}', _orange),
      if (isPerm)
        _badge(Icons.timer_rounded, 'Permission ${_fmtDur(permMins)}', _primary),
      if (sessions > 0)
        _badge(
          Icons.repeat_rounded,
          '$sessions session${sessions > 1 ? 's' : ''}',
          _inkLight,
          soft: true,
        ),
      if (withinRadius != null)
        _badge(
          withinRadius ? Icons.location_on_rounded : Icons.location_off_rounded,
          withinRadius ? 'In office radius' : 'Outside radius',
          withinRadius ? _success : _danger,
        ),
    ];

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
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
          // ── Header: title · status · review ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.fingerprint_rounded, size: 18, color: statusColor),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Attendance',
                  style: TextStyle(
                    fontSize: _fontSizeBase,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              _badge(statusIcon, status, statusColor),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _savingAttendance ? null : _openAttendanceReview,
                child: Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [_accent, _accentDeep]),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child:
                        _savingAttendance
                            ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _white,
                              ),
                            )
                            : const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.rate_review_rounded, size: 13, color: _white),
                                SizedBox(width: 5),
                                Text(
                                  'Review',
                                  style: TextStyle(
                                    fontSize: _fontSizeSmall,
                                    fontWeight: FontWeight.w700,
                                    color: _white,
                                    height: 1,
                                  ),
                                ),
                              ],
                            ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // ── Times: four equal cells ──
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  _attStat('Check-in', _hm(a?['check_in_time'])),
                  _attDivider(),
                  _attStat('Check-out', checkOut == null ? '--:--' : _hm(checkOut)),
                  _attDivider(),
                  _attStat(
                    'Shift',
                    '${_hm(a?['scheduled_in_time'])}–${_hm(a?['scheduled_out_time'])}',
                  ),
                  _attDivider(),
                  _attStat('Worked', a?['total_working_hours']?.toString() ?? '0:00'),
                ],
              ),
            ),
          ),

          if (badges.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: badges),
          ],

          // ── This month: late + permission ──
          if (hasData) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.calendar_month_rounded, size: 12, color: _inkLight),
                const SizedBox(width: 5),
                Text(
                  monthLabel.isNotEmpty ? 'This month · $monthLabel' : 'This month',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _MonthTile(
                    icon: Icons.alarm_rounded,
                    label: 'Late · $monthLateDays day${monthLateDays == 1 ? '' : 's'}',
                    value: _fmtDur(monthLateMins),
                    color: _orange,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MonthTile(
                    icon: Icons.timer_rounded,
                    label:
                        'Permission · $monthPermDays day${monthPermDays == 1 ? '' : 's'}',
                    value: _fmtDur(monthPermMins),
                    color: _primary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _attDivider() => Container(width: 1, color: _border);

  Widget _attStat(String label, String value) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: _inkLight,
              ),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: _fontSizeBase,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAttendanceReview() async {
    HapticFeedback.lightImpact();
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _AttendanceReviewSheet(
            dateLabel: _displayDate,
            initialFullDay: _attFlag('is_full_day'),
            initialHalfDay: _attFlag('is_half_day'),
            initialLeave: _attFlag('is_leave'),
            initialPermission: _attFlag('is_permission'),
            initialPermissionMins:
                (_attendance?['permission_mins'] as num?)?.toInt() ?? 0,
            lateMins:
                _attFlag('is_late')
                    ? ((_attendance?['late_by_mins'] as num?)?.toInt() ?? 0)
                    : 0,
            monthLabel: _attendance?['month_label']?.toString() ?? '',
            monthLateMins: (_attendance?['month_late_mins'] as num?)?.toInt() ?? 0,
            monthLateDays: (_attendance?['month_late_days'] as num?)?.toInt() ?? 0,
            monthPermMins:
                (_attendance?['month_permission_mins'] as num?)?.toInt() ?? 0,
            monthPermDays:
                (_attendance?['month_permission_days'] as num?)?.toInt() ?? 0,
          ),
    );
    if (result != null && mounted) {
      await _saveAttendance(result);
    }
  }

  Future<void> _saveAttendance(Map<String, dynamic> r) async {
    setState(() => _savingAttendance = true);
    try {
      // Only fields update_employee_attendance.php actually reads.
      // check_in/out time + lat/long are intentionally NOT sent: this is a
      // review, and sending check_in_time would create/alter a session.
      final vcon = <String, dynamic>{
        'target_employee_id': widget.employee['employee_id'],
        'target_employee_name': widget.employee['employee_name'],
        'date': _formattedDate,
        'is_full_day': r['is_full_day'],
        'is_half_day': r['is_half_day'],
        'is_leave': r['is_leave'],
        'is_permission': r['is_permission'],
        'permission_mins': r['permission_mins'],
        if (widget.reviewerId != null && widget.reviewerId!.isNotEmpty)
          'reviewed_by_id': widget.reviewerId,
        if (widget.reviewerName != null && widget.reviewerName!.isNotEmpty)
          'reviewed_by_name': widget.reviewerName,
      };

      final response = await _apiService.callApi(
        requestTag: 'update_employee_attendance',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted) return;

      final raw = response['content'];
      final content =
          raw is Map
              ? Map<String, dynamic>.from(raw)
              : (raw is List && raw.isNotEmpty && raw.first is Map)
              ? Map<String, dynamic>.from(raw.first as Map)
              : <String, dynamic>{};
      if (content['error'] == true) {
        throw Exception(content['message'] ?? 'Failed to update attendance');
      }

      // Optimistic local update, then silent refresh from the server.
      setState(() {
        _attendance = {
          ...?_attendance,
          'is_full_day': r['is_full_day'] == 1,
          'is_half_day': r['is_half_day'] == 1,
          'is_leave': r['is_leave'] == 1,
          'is_permission': r['is_permission'] == 1,
          'permission_mins': r['permission_mins'],
        };
      });
      _showSnack('Attendance updated', _success);
      _loadTasks(silent: true);
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), _danger);
    } finally {
      if (mounted) setState(() => _savingAttendance = false);
    }
  }

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _headerChip(String label, Color color, Color bg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: _fontSizeSmall,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );

  List<Map<String, dynamic>> get _sortedTasks {
    int toMin(String? t) {
      if (t == null || t.isEmpty) return 9999;
      final p = t.split(':');
      if (p.length < 2) return 9999;
      return (int.tryParse(p[0]) ?? 99) * 60 + (int.tryParse(p[1]) ?? 99);
    }

    final sorted = List<Map<String, dynamic>>.from(_tasks);
    sorted.sort((a, b) {
      final aAct =
      ((a['actual_time']?['start_times']) as List?)?.firstOrNull
          ?.toString();
      final bAct =
      ((b['actual_time']?['start_times']) as List?)?.firstOrNull
          ?.toString();
      final aT = aAct ?? a['scheduled_time']?['start']?.toString();
      final bT = bAct ?? b['scheduled_time']?['start']?.toString();
      return toMin(aT).compareTo(toMin(bT));
    });
    return sorted;
  }

  Widget _buildStatsStrip() {
    final total = (_summary['total_tasks'] as num?)?.toInt() ?? _tasks.length;
    final empDone = (_summary['employee_completed'] as num?)?.toInt() ?? 0;
    final empPending =
        (_summary['employee_pending'] as num?)?.toInt() ?? (total - empDone);
    final admApproved = (_summary['admin_approved'] as num?)?.toInt() ?? 0;
    final admPending = (_summary['admin_pending'] as num?)?.toInt() ?? 0;

    String message;
    Color msgColor;
    if (total == 0) {
      message = '📭 No tasks scheduled for this date.';
      msgColor = const Color(0xFF6B7280);
    } else if (admApproved == total) {
      message = '✅ All $total tasks approved — fully reviewed! 🎉';
      msgColor = _success;
    } else if (empPending > 0 && admPending > 0) {
      message =
      '⏳ $empPending not submitted · 📋 $admPending awaiting admin review.';
      msgColor = _warning;
    } else if (admPending > 0) {
      message =
      '✍️ $admPending task${admPending > 1 ? 's' : ''} ready for your review.';
      msgColor = _accent;
    } else if (empPending > 0) {
      message =
      '⏰ $empPending task${empPending > 1 ? 's' : ''} not yet submitted by employee.';
      msgColor = _danger;
    } else {
      message =
      '📊 $admApproved of $total approved · pending review to finalise.';
      msgColor = _primary;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: _fontSizeSmall,
                fontWeight: FontWeight.w500,
                color: msgColor,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Reported ',
                  style: TextStyle(
                    fontSize: _fontSizeSmall,
                    fontWeight: FontWeight.w500,
                    color: _inkLight,
                  ),
                ),
                Text(
                  '$empDone',
                  style: TextStyle(
                    fontSize: _fontSizeMedium,
                    fontWeight: FontWeight.w800,
                    color: empDone == total ? _success : _ink,
                  ),
                ),
                Text(
                  '/$total',
                  style: const TextStyle(
                    fontSize: _fontSizeMedium,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskList() {
    return Column(
      children: [
        _buildStatsStrip(),
        Expanded(
          child: ListView.separated(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            itemCount: _sortedTasks.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder:
                (_, i) => _TaskCard(
              task: _sortedTasks[i],
              employeeId: widget.employee['employee_id']?.toString() ?? '',
              completionDate: _formattedDate,
              onRefresh: () => _loadTasks(silent: true),
              index: i + 1,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildShimmer() => ListView.separated(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
    itemCount: 6,
    separatorBuilder: (_, __) => const SizedBox(height: 10),
    itemBuilder: (_, __) => const _ShimmerCard(),
  );

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: _danger,
                size: 40,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: _fontSizeBase, color: _inkLight),
            ),
            const SizedBox(height: 22),
            GestureDetector(
              onTap: _loadTasks,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Try Again',
                  style: TextStyle(
                    color: _white,
                    fontWeight: FontWeight.w700,
                    fontSize: _fontSizeBase,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: const BoxDecoration(
              color: _accentSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.task_alt_rounded, color: _accent, size: 40),
          ),
          const SizedBox(height: 18),
          const Text(
            'No tasks for this date',
            style: TextStyle(
              fontSize: _fontSizeLarge,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _displayDate,
            style: const TextStyle(fontSize: _fontSizeSmall, color: _inkLight),
          ),
        ],
      ),
    );
  }
}

String _fmtDur(int m) {
  if (m <= 0) return '0m';
  final h = m ~/ 60;
  final r = m % 60;
  if (h == 0) return '${r}m';
  return r == 0 ? '${h}h' : '${h}h ${r}m';
}

/// Small tinted tile: icon · label (small) · value (bold). Used on the
/// attendance card and inside the review sheet.
class _MonthTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _MonthTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                ),
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ATTENDANCE REVIEW SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _AttendanceReviewSheet extends StatefulWidget {
  final String dateLabel;
  final bool initialFullDay;
  final bool initialHalfDay;
  final bool initialLeave;
  final bool initialPermission;
  final int initialPermissionMins;
  final int lateMins;
  final String monthLabel;
  final int monthLateMins;
  final int monthLateDays;
  final int monthPermMins;
  final int monthPermDays;

  const _AttendanceReviewSheet({
    required this.dateLabel,
    required this.initialFullDay,
    required this.initialHalfDay,
    required this.initialLeave,
    required this.initialPermission,
    required this.initialPermissionMins,
    required this.lateMins,
    required this.monthLabel,
    required this.monthLateMins,
    required this.monthLateDays,
    required this.monthPermMins,
    required this.monthPermDays,
  });

  @override
  State<_AttendanceReviewSheet> createState() => _AttendanceReviewSheetState();
}

class _AttendanceReviewSheetState extends State<_AttendanceReviewSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);

  // 'none' | 'full' | 'half' | 'leave'
  late String _dayType;
  late bool _permission;
  late TextEditingController _minsCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _dayType =
        widget.initialLeave
            ? 'leave'
            : widget.initialHalfDay
            ? 'half'
            : widget.initialFullDay
            ? 'full'
            : 'none';
    _permission = widget.initialPermission;
    _minsCtrl = TextEditingController(
      text: widget.initialPermissionMins > 0 ? '${widget.initialPermissionMins}' : '',
    );
  }

  @override
  void dispose() {
    _minsCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final mins = int.tryParse(_minsCtrl.text.trim()) ?? 0;
    if (_permission && mins <= 0) {
      setState(() => _error = 'Enter permission minutes (greater than 0)');
      return;
    }
    Navigator.pop(context, {
      'is_full_day': _dayType == 'full' ? 1 : 0,
      'is_half_day': _dayType == 'half' ? 1 : 0,
      'is_leave': _dayType == 'leave' ? 1 : 0,
      'is_permission': _permission ? 1 : 0,
      'permission_mins': _permission ? mins : 0,
    });
  }

  Widget _dayOption(String value, String label, IconData icon, Color color) {
    final selected = _dayType == value;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _dayType = selected ? 'none' : value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? color : _border, width: selected ? 1.5 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: selected ? color : _inkLight),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? color : _inkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      decoration: const BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Review Attendance',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _ink),
              ),
              const SizedBox(height: 2),
              Text(
                widget.dateLabel,
                style: const TextStyle(fontSize: 12, color: _inkLight),
              ),
              if (widget.lateMins > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFFF97316)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Employee was late by ${widget.lateMins} min. '
                          'Use Permission below to excuse it.',
                          style: const TextStyle(fontSize: 12, color: Color(0xFFC2410C)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(Icons.calendar_month_rounded, size: 13, color: _inkLight),
                  const SizedBox(width: 5),
                  Text(
                    widget.monthLabel.isNotEmpty
                        ? 'This month · ${widget.monthLabel}'
                        : 'This month',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _inkLight,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _MonthTile(
                      icon: Icons.alarm_rounded,
                      label:
                          'Late · ${widget.monthLateDays} day${widget.monthLateDays == 1 ? '' : 's'}',
                      value: _fmtDur(widget.monthLateMins),
                      color: const Color(0xFFF97316),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MonthTile(
                      icon: Icons.timer_rounded,
                      label:
                          'Permission · ${widget.monthPermDays} day${widget.monthPermDays == 1 ? '' : 's'}',
                      value: _fmtDur(widget.monthPermMins),
                      color: const Color(0xFF6366F1),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                'Day type',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _ink),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _dayOption('full', 'Full Day', Icons.wb_sunny_rounded, const Color(0xFF10B981)),
                  _dayOption('half', 'Half Day', Icons.timelapse_rounded, const Color(0xFF14B8A6)),
                  _dayOption('leave', 'Leave', Icons.beach_access_rounded, const Color(0xFF8B5CF6)),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Permission',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _ink),
                          ),
                        ),
                        Switch(
                          value: _permission,
                          activeColor: _accent,
                          onChanged: (v) => setState(() {
                            _permission = v;
                            _error = null;
                          }),
                        ),
                      ],
                    ),
                    if (_permission) ...[
                      Row(
                        children: [
                          SizedBox(
                            width: 110,
                            child: TextField(
                              controller: _minsCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              onChanged: (_) => setState(() => _error = null),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: 'Minutes',
                                filled: true,
                                fillColor: _white,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(color: _border),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final m in [15, 30, 60, 120])
                                  GestureDetector(
                                    onTap: () => setState(() {
                                      _minsCtrl.text = '$m';
                                      _error = null;
                                    }),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                      decoration: BoxDecoration(
                                        color: _accentSoft,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '${m}m',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: _accent,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: const TextStyle(fontSize: 12, color: _danger),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              GestureDetector(
                onTap: _submit,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [_accent, _accentDeep]),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Center(
                    child: Text(
                      'Save Attendance',
                      style: TextStyle(
                        color: _white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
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
}

// ─────────────────────────────────────────────────────────────────────────────
// TASK CARD with Progress Bars (Updated to match employee_screen style)
// ─────────────────────────────────────────────────────────────────────────────
class _TaskCard extends StatefulWidget {
  final Map<String, dynamic> task;
  final String employeeId;
  final String completionDate;
  final VoidCallback onRefresh;
  final int index;

  const _TaskCard({
    required this.task,
    required this.employeeId,
    required this.completionDate,
    required this.onRefresh,
    required this.index,
  });

  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard>
    with SingleTickerProviderStateMixin {
  static const double _fontSizeBase = 14;
  static const double _fontSizeSmall = 12;
  static const double _fontSizeMedium = 15;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _orange = Color(0xFFFF6B35);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _teal = Color(0xFF14B8A6);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _primary = Color(0xFF6366F1);

  bool _expanded = false;
  late AnimationController _ctrl;
  late Animation<double> _expandAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _expandAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _isSop => widget.task['type'] == 'sop';
  bool get _isActive => widget.task['is_active'] == true;
  bool get _isScheduledOverlap => widget.task['scheduled_overlap'] == true;
  bool get _isActualOverlap => widget.task['actual_overlap'] == true;
  bool get _isOverlapped => _isScheduledOverlap || _isActualOverlap;
  bool get _isOverrun => widget.task['overrun_into_next'] == true;
  int get _overrunMinutes =>
      (widget.task['overrun_minutes'] as num?)?.toInt() ?? 0;
  List<dynamic> get _overrunAffects =>
      widget.task['overrun_affects'] as List<dynamic>? ?? [];

  String get _taskName {
    final name = (widget.task['task_name'] ?? '').toString().trim();
    if (!_isSop) {
      final line = widget.task['line_name']?.toString().trim() ?? '';
      if (line.isNotEmpty) return '$name – $line';
    }
    return name;
  }

  Map<String, dynamic> get _cs =>
      Map<String, dynamic>.from(widget.task['completion_status'] ?? {});
  Map<String, dynamic> get _sched =>
      Map<String, dynamic>.from(widget.task['scheduled_time'] ?? {});
  Map<String, dynamic> get _actual =>
      Map<String, dynamic>.from(widget.task['actual_time'] ?? {});
  List<dynamic> get _kras => widget.task['kras'] as List<dynamic>? ?? [];

  bool get _isCompleted => _cs['is_completed'] == true;
  bool get _isApproved => _cs['is_approved'] == true;

  String get _scheduledDuration {
    final s = _sched['start']?.toString() ?? '';
    final e = _sched['end']?.toString() ?? '';
    if (s.isEmpty || e.isEmpty) return '';
    try {
      final sParts = s.split(':');
      final eParts = e.split(':');
      final startMin = int.parse(sParts[0]) * 60 + int.parse(sParts[1]);
      final endMin = int.parse(eParts[0]) * 60 + int.parse(eParts[1]);
      final diff = endMin - startMin;
      if (diff <= 0) return '';
      final h = diff ~/ 60;
      final m = diff % 60;
      if (h == 0) return '${m}m';
      if (m == 0) return '${h}h';
      return '${h}h ${m}m';
    } catch (_) {
      return '';
    }
  }

  double get _selfScore {
    final raw = _cs['completion_score']?.toString() ?? '0%';
    return (double.tryParse(raw.replaceAll('%', '').trim()) ?? 0.0).clamp(
      0.0,
      100.0,
    );
  }

  String get _selfScoreRaw => _cs['completion_score']?.toString() ?? '0%';
  bool get _isNegSelf => _selfScoreRaw.contains('-');

  double? get _approvedScore {
    final raw = _cs['approved_score']?.toString();
    if (raw == null || raw.isEmpty) return null;
    return double.tryParse(raw.replaceAll('%', '').trim())?.clamp(0.0, 100.0);
  }

  String get _approvedScoreRaw => _cs['approved_score']?.toString() ?? '0%';

  Color _scoreColor(double score, bool isNeg) {
    if (isNeg) return _danger;
    if (score >= 90) return _success;
    if (score >= 50) return _warning;
    if (score == 0) return _inkLight;
    return _danger;
  }

  Color get _avatarColor => _isSop ? _accent : _orange;

  int get _taskId {
    final id = widget.task['id'] ?? widget.task['task_id'];
    if (id is int) return id;
    if (id is String) return int.tryParse(id) ?? 0;
    return 0;
  }

  String get _taskType => widget.task['type'] ?? 'sop';

  void _toggleExpand() {
    HapticFeedback.selectionClick();
    setState(() => _expanded = !_expanded);
    _expanded ? _ctrl.forward() : _ctrl.reverse();
  }

  void _navigateToDetail() {
    final taskId = _taskId;
    final taskType = _taskType;
    if (taskId == 0) return;

    final timezoneId = _resolveTimezoneId();
    final taskTimeId = _resolveTaskTimeId();

    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => EmployeeTaskDetailScreen(
          taskId: taskId,
          taskType: taskType,
          employeeId: widget.employeeId,
          completionDate: widget.completionDate,
          timezoneId: timezoneId,
          taskTimeId: taskTimeId,
        ),
      ),
    ).then((_) => widget.onRefresh());
  }

  int? _resolveTimezoneId() {
    final v = widget.task['timezone_id'];
    if (v is int) return v;
    if (v is String) return int.tryParse(v);
    final cs = widget.task['completion_status'] as Map?;
    if (cs != null) {
      final cv = cs['timezone_id'];
      if (cv is int) return cv;
      if (cv is String) return int.tryParse(cv);
    }
    return null;
  }

  String? _resolveTaskTimeId() {
    final v = widget.task['task_time_id'];
    if (v != null && v.toString().isNotEmpty) {
      final s = v.toString();
      if (!RegExp(r'^\d+$').hasMatch(s)) return s;
    }
    final cs = widget.task['completion_status'] as Map?;
    if (cs != null) {
      final cv = cs['task_time_id'];
      if (cv != null && cv.toString().isNotEmpty) {
        final s = cv.toString();
        if (!RegExp(r'^\d+$').hasMatch(s)) return s;
      }
    }
    return null;
  }

  bool get _isPending => !_isCompleted;
  bool get _isCompletedNotApproved => _isCompleted && !_isApproved;
  bool get _isPendingAdminReviewed =>
      _isPending && widget.task['snapshot_approved_percentage'] != null;

  @override
  Widget build(BuildContext context) {
    final bool hasKras = _isSop && _kras.isNotEmpty;

    final Color leftBar =
    _isPendingAdminReviewed
        ? _purple
        : _isPending
        ? _danger
        : _isCompletedNotApproved
        ? _warning
        : Colors.transparent;

    return GestureDetector(
      onTap: _navigateToDetail,
      child: Opacity(
        opacity: (_isSop && !_isActive) ? 0.50 : 1.0,
        child: Container(
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color:
              _isPendingAdminReviewed
                  ? const Color(0xFFDDD6FE)
                  : _isCompletedNotApproved
                  ? const Color(0xFFFDE68A)
                  : _border,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (leftBar != Colors.transparent)
                    Container(width: 4, color: leftBar),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Row 1: Avatar + Name + Overlap icons + Expand
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            leftBar != Colors.transparent ? 12 : 14,
                            12,
                            12,
                            0,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              GestureDetector(
                                onTap: () => _showInfoDialog(),
                                child: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: _avatarColor,
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: [
                                      BoxShadow(
                                        color: _avatarColor.withOpacity(0.25),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Center(
                                    child: Text(
                                      '${widget.index}',
                                      style: const TextStyle(
                                        color: _white,
                                        fontSize: _fontSizeMedium,
                                        fontWeight: FontWeight.w800,
                                      ),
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
                                      _taskName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: _fontSizeBase,
                                        fontWeight: FontWeight.w700,
                                        color: _ink,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _isSop ? 'SOP Task' : 'Non-SOP Task',
                                      style: const TextStyle(
                                        fontSize: _fontSizeSmall,
                                        fontWeight: FontWeight.w500,
                                        color: _inkLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_isOverlapped) ...[
                                const SizedBox(width: 5),
                                Tooltip(
                                  message:
                                  _isScheduledOverlap && _isActualOverlap
                                      ? 'Scheduled & Actual Overlap'
                                      : _isScheduledOverlap
                                      ? 'Scheduled Overlap'
                                      : 'Actual Overlap',
                                  child: Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: _warning.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: _warning.withOpacity(0.35),
                                        width: 1,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.call_merge_rounded,
                                      size: 14,
                                      color: _warning,
                                    ),
                                  ),
                                ),
                              ],
                              if (_isOverrun) ...[
                                const SizedBox(width: 5),
                                Tooltip(
                                  message: 'Overrun: +${_overrunMinutes}m',
                                  child: Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: _danger.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.timer_off_rounded,
                                      size: 14,
                                      color: _danger,
                                    ),
                                  ),
                                ),
                              ],
                              if (hasKras) ...[
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: _toggleExpand,
                                  child: AnimatedRotation(
                                    turns: _expanded ? 0.5 : 0.0,
                                    duration: const Duration(milliseconds: 240),
                                    child: Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: _surface,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: _border),
                                      ),
                                      child: const Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        size: 18,
                                        color: _inkLight,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        // Row 2: Time chips
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            leftBar != Colors.transparent ? 12 : 14,
                            8,
                            12,
                            10,
                          ),
                          child: _buildTimeChips(),
                        ),
                        // Row 3: Progress Bars (UPDATED to match employee_screen style)
                        _buildProgressBars(),
                        // KRA expandable section
                        if (hasKras)
                          SizeTransition(
                            sizeFactor: _expandAnim,
                            child: _buildKraSection(),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showInfoDialog() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (_) => TaskInfoSheet(
        taskName: _taskName,
        description: widget.task['description']?.toString() ?? '',
        objective: widget.task['objective']?.toString() ?? '',
        isSop: _isSop,
        accentColor: _avatarColor,
        scheduledStart: _sched['start']?.toString() ?? '',
        scheduledEnd: _sched['end']?.toString() ?? '',
        actualStarts: List<String>.from(
          (_actual['start_times'] as List<dynamic>? ?? []).map(
                (e) => e.toString(),
          ),
        ),
        actualEnds: List<String>.from(
          (_actual['end_times'] as List<dynamic>? ?? []).map(
                (e) => e.toString(),
          ),
        ),
        totalHours: _actual['total_hours']?.toString() ?? '',
        isCompleted: _isCompleted,
        isApproved: _isApproved,
        selfScoreRaw: _selfScoreRaw,
        approvedScoreRaw: _approvedScoreRaw,
        taskStatus: _cs['task_status']?.toString() ?? '',
        department: widget.task['department']?.toString() ?? '',
        designation: widget.task['designation']?.toString() ?? '',
        lineName: widget.task['line_name']?.toString() ?? '',
        frequencyType: widget.task['frequency_type']?.toString() ?? '',
        totalWeightage: widget.task['total_weightage'],
        isScheduledOverlap: _isScheduledOverlap,
        isActualOverlap: _isActualOverlap,
        isOverrun: _isOverrun,
        overrunMinutes: _overrunMinutes,
        overrunAffects: _overrunAffects,
        kras: _kras,
        adminComment: widget.task['snapshot_description']?.toString(),
        snapshotApprovedPct:
        widget.task['snapshot_approved_percentage']?.toString(),
      ),
    );
  }

  // ── UPDATED: Progress Bars matching employee_screen style ──────────────────
  Widget _buildProgressBars() {
    final selfPct = _selfScore / 100;
    final approvedPct = (_approvedScore ?? 0) / 100;
    final selfColor = _scoreColor(_selfScore, _isNegSelf);
    final approvedColor = _isApproved ? _success : _warning;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _surface,
        border: Border(
          top: BorderSide(color: _border),
          bottom: BorderSide(color: _border),
        ),
      ),
      child: Column(
        children: [
          // Reported Score Bar (matches employee_screen style)
          Row(
            children: [
              Icon(
                Icons.person_rounded,
                size: 12,
                color: _primary,
              ),
              const SizedBox(width: 5),
              Text(
                'Reported',
                style: const TextStyle(
                  fontSize: _fontSizeSmall,
                  fontWeight: FontWeight.w600,
                  color: _inkLight,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _isCompleted ? selfPct : 0,
                    minHeight: 6,
                    backgroundColor: _primary.withOpacity(0.12),
                    valueColor: AlwaysStoppedAnimation<Color>(selfColor),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 48,
                child: Text(
                  _isCompleted ? _selfScoreRaw : '0%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: _fontSizeSmall,
                    fontWeight: FontWeight.w700,
                    color: _isCompleted ? selfColor : _inkLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Approved Score Bar (matches employee_screen style)
          Row(
            children: [
              Icon(
                Icons.admin_panel_settings_rounded,
                size: 12,
                color: _teal,
              ),
              const SizedBox(width: 5),
              Text(
                'Approved',
                style: const TextStyle(
                  fontSize: _fontSizeSmall,
                  fontWeight: FontWeight.w600,
                  color: _inkLight,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value:
                    _isApproved
                        ? approvedPct
                        : (_isCompletedNotApproved ? selfPct : 0),
                    minHeight: 6,
                    backgroundColor: _warning.withOpacity(0.12),
                    valueColor: AlwaysStoppedAnimation<Color>(approvedColor),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 48,
                child: Text(
                  _isApproved
                      ? _approvedScoreRaw
                      : (_isCompletedNotApproved ? 'Pending' : '0%'),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: _fontSizeSmall,
                    fontWeight: FontWeight.w700,
                    color:
                    _isApproved
                        ? _success
                        : (_isCompletedNotApproved ? _warning : _inkLight),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimeChips() {
    final actStarts = _actual['start_times'] as List<dynamic>? ?? [];
    final actEnds = _actual['end_times'] as List<dynamic>? ?? [];
    final schedStart = _sched['start']?.toString() ?? '';
    final schedEnd = _sched['end']?.toString() ?? '';
    final actualStart =
    actStarts.isNotEmpty ? actStarts.first.toString() : null;
    final actualEnd = actEnds.isNotEmpty ? actEnds.last.toString() : null;
    final totalHours = _actual['total_hours']?.toString();

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        if (_isSop && _scheduledDuration.isNotEmpty)
          _chip(
            icon: Icons.schedule_rounded,
            label: _scheduledDuration,
            color: const Color(0xFF6B7280),
            bg: const Color(0xFFF3F4F6),
          ),
        if (actualStart != null)
          _chip(
            icon: Icons.play_circle_outline_rounded,
            label: actualEnd != null ? '$actualStart–$actualEnd' : actualStart,
            color: const Color(0xFF0EA5E9),
            bg: const Color(0xFFE0F2FE),
          )
        else if (_isSop && schedStart.isNotEmpty && schedEnd.isNotEmpty)
          _chip(
            icon: Icons.access_time_rounded,
            label: '$schedStart–$schedEnd',
            color: _accent,
            bg: _accentSoft,
            dashed: true,
          ),
        if (totalHours != null && totalHours.isNotEmpty)
          _chip(
            icon: Icons.timer_outlined,
            label: totalHours,
            color: _orange,
            bg: const Color(0xFFFFF0EB),
          ),
      ],
    );
  }

  Widget _chip({
    required IconData icon,
    required String label,
    required Color color,
    required Color bg,
    bool dashed = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: dashed ? Border.all(color: color.withOpacity(0.3)) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: _fontSizeSmall,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKraSection() {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
        border: Border(top: BorderSide(color: _border)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  Icons.track_changes_rounded,
                  size: 12,
                  color: _accent,
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'Key Result Areas',
                style: TextStyle(
                  fontSize: _fontSizeSmall,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(width: 5),
              const Text(
                '· tap to review',
                style: TextStyle(
                  fontSize: _fontSizeSmall,
                  fontWeight: FontWeight.w500,
                  color: _inkLight,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
            _kras.asMap().entries.map((entry) {
              final index = entry.key;
              final kra = entry.value;
              final name = kra['kra_name']?.toString() ?? '';
              final isCompleted = kra['completed'] == true;

              final chipColor = isCompleted ? _success : _danger;
              final chipBgColor =
              isCompleted
                  ? const Color(0xFFF0FDF4)
                  : const Color(0xFFFEF2F2);
              final chipBorderColor =
              isCompleted
                  ? const Color(0xFFBBF7D0)
                  : const Color(0xFFFECACA);

              return GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  final taskId = _taskId;
                  if (taskId == 0) return;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder:
                          (_) => EmployeeTaskDetailScreen(
                        taskId: taskId,
                        taskType: _taskType,
                        employeeId: widget.employeeId,
                        completionDate: widget.completionDate,
                        timezoneId: _resolveTimezoneId(),
                        taskTimeId: _resolveTaskTimeId(),
                        initialKraIndex: index,
                      ),
                    ),
                  ).then((_) => widget.onRefresh());
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: chipBgColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: chipBorderColor),
                    boxShadow: [
                      BoxShadow(
                        color: chipColor.withOpacity(0.06),
                        blurRadius: 5,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: chipColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        name,
                        style: TextStyle(
                          fontSize: _fontSizeSmall,
                          fontWeight: FontWeight.w600,
                          color: chipColor,
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 9,
                        color: _accent,
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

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
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      height: 13,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 11,
                      width: 140,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}