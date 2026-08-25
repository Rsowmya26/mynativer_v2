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

  const EmployeeTaskListScreen({
    super.key,
    required this.employee,
    this.initialDate,
  });

  @override
  State<EmployeeTaskListScreen> createState() => _EmployeeTaskListScreenState();
}

class _EmployeeTaskListScreenState extends State<EmployeeTaskListScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();

  List<Map<String, dynamic>> _tasks = [];
  Map<String, dynamic> _summary = {};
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
      setState(() {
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