// lib/screens/my_sop/my_sop_screen.dart
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class ScoreLabel {
  final int id;
  final String label;
  final double score;
  const ScoreLabel({
    required this.id,
    required this.label,
    required this.score,
  });

  factory ScoreLabel.fromJson(Map<String, dynamic> j) => ScoreLabel(
    id: (j['score_label_id'] as num).toInt(),
    label: j['label'] as String,
    score: (j['score'] as num).toDouble(),
  );
}

class Kpi {
  final int id;
  final String name;
  final double targetValue;
  final List<ScoreLabel> scoreLabels;
  const Kpi({
    required this.id,
    required this.name,
    required this.targetValue,
    required this.scoreLabels,
  });

  factory Kpi.fromJson(Map<String, dynamic> j) => Kpi(
    id: (j['kpi_id'] as num).toInt(),
    name: j['kpi_name'] as String,
    targetValue: (j['target_value'] as num? ?? 100).toDouble(),
    scoreLabels:
        (j['score_labels'] as List? ?? [])
            .map((e) => ScoreLabel.fromJson(e as Map<String, dynamic>))
            .toList(),
  );
}

class Kra {
  final int id;
  final String name;
  final String department;
  final double weightage;
  final List<Kpi> kpis;
  const Kra({
    required this.id,
    required this.name,
    required this.department,
    required this.weightage,
    required this.kpis,
  });

  factory Kra.fromJson(Map<String, dynamic> j) => Kra(
    id: (j['kra_id'] as num).toInt(),
    name: j['kra_name'] as String,
    department: j['department'] as String? ?? '',
    weightage: (j['weightage'] as num? ?? 0).toDouble(),
    kpis:
        (j['kpis'] as List? ?? [])
            .map((e) => Kpi.fromJson(e as Map<String, dynamic>))
            .toList(),
  );
}

class TaskDetail {
  final int id;
  final String type;
  final String taskName;
  final String description;
  final String objective;
  final String department;
  final String designation;
  final List<Kra> kras;
  final bool isCompleted;
  final bool isApproved;
  final String taskStatus;
  final String? taskTimeId;
  final double completionPercentage;
  final double approvedPercentage;
  final String actionRequired;
  final Map<int, Map<int, int>> submittedScoreLabelIds;
  // kraId → kpiId → admin-approved score_label_id
  final Map<int, Map<int, int>> approvedScoreLabelIds;
  final String? scheduledStart;
  final String? scheduledEnd;
  final String? actualStart;
  final String? actualEnd;
  final String tzDescription;
  final String remarks;
  final String adminComment;
  final String adminCommentBy;
  final String lineName;

  const TaskDetail({
    required this.id,
    required this.type,
    required this.taskName,
    required this.description,
    required this.objective,
    required this.department,
    required this.designation,
    required this.kras,
    required this.isCompleted,
    required this.isApproved,
    required this.taskStatus,
    this.taskTimeId,
    required this.completionPercentage,
    required this.approvedPercentage,
    required this.actionRequired,
    this.submittedScoreLabelIds = const {},
    this.approvedScoreLabelIds = const {},
    this.scheduledStart,
    this.scheduledEnd,
    this.actualStart,
    this.actualEnd,
    this.tzDescription = '',
    this.remarks = '',
    this.adminComment = '',
    this.adminCommentBy = '',
    this.lineName = '',
  });

  static double _parsePct(dynamic v) =>
      double.tryParse((v ?? '0').toString().replaceAll('%', '').trim()) ?? 0;

  static Map<int, Map<int, int>> _parseSubmittedScores(
    Map<String, dynamic> todayStatus,
  ) {
    final result = <int, Map<int, int>>{};
    final submitted =
        todayStatus['submitted_scores'] as Map<String, dynamic>? ?? {};
    final selfReported = submitted['self_reported'] as List? ?? [];
    for (final kraEntry in selfReported) {
      final kraMap = kraEntry as Map<String, dynamic>? ?? {};
      final kraId = (kraMap['kra_id'] as num?)?.toInt();
      if (kraId == null) continue;
      final kpiIndicators = kraMap['kpi_indicators'] as List? ?? [];
      for (final kpiEntry in kpiIndicators) {
        final kpiMap = kpiEntry as Map<String, dynamic>? ?? {};
        final kpiId = (kpiMap['kpi_id'] as num?)?.toInt();
        final scoreLabelId = (kpiMap['score_label_id'] as num?)?.toInt();
        if (kpiId != null && scoreLabelId != null) {
          result[kraId] ??= {};
          result[kraId]![kpiId] = scoreLabelId;
        }
      }
    }
    return result;
  }

  /// Parses admin-approved score_label_ids from submitted_scores.approved.
  /// Returns: kraId → kpiId → approved score_label_id
  static Map<int, Map<int, int>> _parseApprovedScores(
    Map<String, dynamic> todayStatus,
  ) {
    final result = <int, Map<int, int>>{};
    final submitted =
        todayStatus['submitted_scores'] as Map<String, dynamic>? ?? {};
    final approved = submitted['approved'] as List? ?? [];
    for (final kraEntry in approved) {
      final kraMap = kraEntry as Map<String, dynamic>? ?? {};
      final kraId = (kraMap['kra_id'] as num?)?.toInt();
      if (kraId == null) continue;
      final kpiIndicators = kraMap['kpi_indicators'] as List? ?? [];
      for (final kpiEntry in kpiIndicators) {
        final kpiMap = kpiEntry as Map<String, dynamic>? ?? {};
        final kpiId = (kpiMap['kpi_id'] as num?)?.toInt();
        final scoreLabelId = (kpiMap['score_label_id'] as num?)?.toInt();
        if (kpiId != null && scoreLabelId != null) {
          result[kraId] ??= {};
          result[kraId]![kpiId] = scoreLabelId;
        }
      }
    }
    return result;
  }

  factory TaskDetail.fromJson(Map<String, dynamic> j) {
    final todayStatus = j['today_status'] as Map<String, dynamic>? ?? {};
    final schedule = j['schedule'] as Map<String, dynamic>? ?? {};
    return TaskDetail(
      id: (j['id'] as num).toInt(),
      type: j['type'] as String? ?? 'sop',
      taskName: j['task_name'] as String? ?? '',
      description: j['description'] as String? ?? '',
      objective: j['objective'] as String? ?? '',
      department: j['department'] as String? ?? '',
      designation: j['designation'] as String? ?? '',
      kras:
          (j['key_result_areas'] as List? ?? [])
              .map((e) => Kra.fromJson(e as Map<String, dynamic>))
              .toList(),
      isCompleted: todayStatus['is_completed'] == true,
      isApproved: todayStatus['is_approved'] == true,
      taskStatus: todayStatus['task_status'] as String? ?? 'not_started',
      taskTimeId:
          (j['task_time_id'] ?? todayStatus['task_time_id'])?.toString(),
      completionPercentage: _parsePct(todayStatus['completion_percentage']),
      approvedPercentage: _parsePct(todayStatus['approved_percentage']),
      actionRequired: j['action_required'] as String? ?? 'view_only',
      submittedScoreLabelIds: _parseSubmittedScores(todayStatus),
      approvedScoreLabelIds: _parseApprovedScores(todayStatus),
      scheduledStart: schedule['scheduled_start'] as String?,
      scheduledEnd: schedule['scheduled_end'] as String?,
      actualStart:
          (() {
            final starts =
                (j['actual_time']?['start_times'] as List?)?.cast<String>();
            return (starts != null && starts.isNotEmpty) ? starts.first : null;
          })(),
      actualEnd:
          (() {
            final ends =
                (j['actual_time']?['end_times'] as List?)?.cast<String>();
            return (ends != null && ends.isNotEmpty) ? ends.first : null;
          })(),
      tzDescription: _parseUserDescription(todayStatus['tz_description']),
      remarks: todayStatus['remarks'] as String? ?? '',
      adminComment:
          _parseAdminComment(todayStatus['tz_description'])['comment'] ?? '',
      adminCommentBy:
          _parseAdminComment(todayStatus['tz_description'])['by'] ?? '',
      lineName: j['line_name'] as String? ?? '',
    );
  }

  /// Extracts the employee's (user's) description from tz_description.
  /// Handles two response types:
  ///   1. Plain string  → "Changes informed to hema. ..."   → returned as-is
  ///   2. JSON array    → [{"user":"Team stat..."}, {"admin":"good",...}]
  ///                      → returns the value of the first "user" key only
  static String _parseUserDescription(dynamic tzDesc) {
    if (tzDesc == null) return '';
    if (tzDesc is String) {
      if (tzDesc.isEmpty) return '';
      // Try to parse as JSON array first
      try {
        final list = jsonDecode(tzDesc) as List<dynamic>;
        for (final entry in list) {
          if (entry is Map && entry.containsKey('user')) {
            return (entry['user'] as String? ?? '').trim();
          }
        }
        return ''; // array but no user entry found
      } catch (_) {
        // Not JSON — plain string description
        return tzDesc.trim();
      }
    }
    if (tzDesc is List) {
      for (final entry in tzDesc) {
        if (entry is Map && entry.containsKey('user')) {
          return (entry['user'] as String? ?? '').trim();
        }
      }
    }
    return '';
  }

  /// Extracts the admin's comment and commenter name from tz_description.
  static String _parseAdminDescriptionText(dynamic tzDesc) {
    if (tzDesc == null) return '';
    List<dynamic> list;
    try {
      if (tzDesc is String) {
        if (tzDesc.isEmpty) return '';
        list = jsonDecode(tzDesc) as List<dynamic>;
      } else if (tzDesc is List) {
        list = tzDesc;
      } else {
        return '';
      }
      for (final entry in list) {
        if (entry is Map && entry.containsKey('admin')) {
          return (entry['admin'] as String? ?? '').trim();
        }
      }
    } catch (_) {}
    return '';
  }

  static Map<String, String> _parseAdminComment(dynamic tzDesc) {
    try {
      if (tzDesc == null) return {'comment': '', 'by': ''};
      List<dynamic> list;
      if (tzDesc is String) {
        if (tzDesc.isEmpty) return {'comment': '', 'by': ''};
        list = jsonDecode(tzDesc) as List<dynamic>;
      } else if (tzDesc is List) {
        list = tzDesc;
      } else {
        return {'comment': '', 'by': ''};
      }
      for (final entry in list) {
        if (entry is Map && entry.containsKey('admin')) {
          return {
            'comment': (entry['admin'] as String? ?? '').trim(),
            'by': (entry['added_by'] as String? ?? '').trim(),
          };
        }
      }
    } catch (_) {}
    return {'comment': '', 'by': ''};
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MY SOP SCREEN — Employee Task List
// ─────────────────────────────────────────────────────────────────────────────
class MySopScreen extends StatefulWidget {
  const MySopScreen({super.key});

  @override
  State<MySopScreen> createState() => _MySopScreenState();
}

class _MySopScreenState extends State<MySopScreen> {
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

  final ApiService _apiService = ApiService();
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _tasks = [];
  String _employeeId = '';
  String _employeeName = '';

  // Instance cards: taskId -> list of instances (each has startTime, endTime)
  // Using Map<int, List<Map<String,String?>>> for Flutter Web compatibility
  final Map<int, List<Map<String, String?>>> _instanceMap = {};

  DateTime _selectedDate = DateTime.now();

  static const List<String> _motivTemplates = [
    "You've got {n} tasks — let's crush them 💪",
    "{n} steps closer to done ✨",
    "Keep going! {n} tasks left 💥",
    "You're {n} tasks away from success 🎯",
    "{n} tasks — small wins, big progress 🚀",
    "Finish these {n} and you're on fire 🔥",
  ];
  late int _motivIndex;

  bool get _isPastDate {
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final selOnly = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    return selOnly.isBefore(todayOnly);
  }

  // True when today is selected but current time is past 20:00:00 → edits locked
  bool get _isEditLocked {
    if (_isPastDate) return true; // past dates are always locked
    final now = DateTime.now();
    final isToday =
        _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
    if (!isToday) return false;
    return now.hour >= 20; // 8:00 PM and beyond
  }

  String get _formattedDate {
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

  String _dateApiParam(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _motivIndex = Random().nextInt(_motivTemplates.length);
    _loadTasks();
  }

  Future<void> _loadTasks() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final profile = await _apiService.getEmployeeProfile();
      _employeeId = profile['employee_id'] ?? '';
      _employeeName = profile['name'] ?? '';

      final response = await _apiService.callApi(
        requestTag: 'get_employee_tasks_list',
        vcon: {
          'employee_id': _employeeId,
          'completion_date': _dateApiParam(_selectedDate),
          'is_active': 1,
        },
        requireAuth: true,
      );

      if (!mounted) return;
      final content = response['content'];
      if (content != null && content['error'] == false) {
        final data = content['data'] as List<dynamic>? ?? [];
        final newTasks = data.map((e) => Map<String, dynamic>.from(e)).toList();
        // Remove locally-created instance cards for tasks that now appear
        // in the API response — they have been submitted successfully and the
        // server has created real timezone records for them.
        final apiTaskIds = newTasks.map((t) => t['id'] as int? ?? 0).toSet();
        for (final id in apiTaskIds) {
          _instanceMap.remove(id);
        }
        setState(() {
          _tasks = newTasks;
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = content?['message'] ?? 'Failed to load tasks';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Something went wrong. Please try again.';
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
        _motivIndex = Random().nextInt(_motivTemplates.length);
      });
      _loadTasks();
    }
  }

  String _motivText(int pending) =>
      _motivTemplates[_motivIndex].replaceAll('{n}', pending.toString());

  // ── Navigate to task detail screen ───────────────────────────────────────
  Future<void> _openTaskDetail(Map<String, dynamic> task) async {
    HapticFeedback.lightImpact();
    final taskId = task['id'] as int? ?? 0;
    final taskType = task['type'] as String? ?? 'sop';
    final timezoneId = task['timezone_id'] as int?;

    final actStarts =
        (task['actual_time']?['start_times'] as List?)?.cast<String>() ?? [];
    final actEnds =
        (task['actual_time']?['end_times'] as List?)?.cast<String>() ?? [];
    final hasActual = actStarts.isNotEmpty || actEnds.isNotEmpty;
    final startTime =
        hasActual
            ? (actStarts.isNotEmpty ? actStarts.first : null)
            : task['scheduled_time']?['start'] as String?;
    final endTime =
        hasActual
            ? (actEnds.isNotEmpty ? actEnds.last : null)
            : task['scheduled_time']?['end'] as String?;

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder:
            (_) => TaskDetailScreen(
              taskId: taskId,
              taskType: taskType,
              completionDate: _dateApiParam(_selectedDate),
              isPastDate: _isEditLocked,
              employeeId: _employeeId,
              employeeName: _employeeName,
              apiService: _apiService,
              timezoneId: timezoneId,
              instanceStartTime: startTime,
              instanceEndTime: endTime,
            ),
      ),
    );

    // Reload if submitted / updated
    if (result == true && mounted) {
      _loadTasks();
    }
  }

  Future<void> _openTaskDetailAtKra(
    Map<String, dynamic> task,
    int kraIndex,
  ) async {
    HapticFeedback.lightImpact();
    final taskId = task['id'] as int? ?? 0;
    final taskType = task['type'] as String? ?? 'sop';
    final timezoneId = task['timezone_id'] as int?;

    final actStarts =
        (task['actual_time']?['start_times'] as List?)?.cast<String>() ?? [];
    final actEnds =
        (task['actual_time']?['end_times'] as List?)?.cast<String>() ?? [];
    final hasActual = actStarts.isNotEmpty || actEnds.isNotEmpty;
    final startTime =
        hasActual
            ? (actStarts.isNotEmpty ? actStarts.first : null)
            : task['scheduled_time']?['start'] as String?;
    final endTime =
        hasActual
            ? (actEnds.isNotEmpty ? actEnds.last : null)
            : task['scheduled_time']?['end'] as String?;

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder:
            (_) => TaskDetailScreen(
              taskId: taskId,
              taskType: taskType,
              completionDate: _dateApiParam(_selectedDate),
              isPastDate: _isEditLocked,
              employeeId: _employeeId,
              employeeName: _employeeName,
              apiService: _apiService,
              initialKraIndex: kraIndex,
              timezoneId: timezoneId,
              instanceStartTime: startTime,
              instanceEndTime: endTime,
            ),
      ),
    );
    if (result == true && mounted) _loadTasks();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _errorMessage != null
                      ? _buildError()
                      : _buildTaskList(),
            ),
          ],
        ),
      ),
    );
  }

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  void _goToPreviousDate() {
    HapticFeedback.lightImpact();
    setState(() {
      _selectedDate = _selectedDate.subtract(const Duration(days: 1));
      _motivIndex = Random().nextInt(_motivTemplates.length);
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
      _motivIndex = Random().nextInt(_motivTemplates.length);
    });
    _loadTasks();
  }

  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          // ── Brand icon ─────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_accent, _accentDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.verified_user_rounded,
              color: _white,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          // ── "My Tasks" title ────────────────────────────────────────
          const Text(
            'My Tasks',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _ink,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(width: 10),
          // ── ← date → navigator — inline next to title ───────────────
          Expanded(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Left arrow — always shown
                GestureDetector(
                  onTap: _goToPreviousDate,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(
                      Icons.chevron_left_rounded,
                      size: 16,
                      color: _accent,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                // Date label — tappable for calendar picker
                Flexible(
                  child: GestureDetector(
                    onTap: _pickDate,
                    child: Text(
                      _formattedDate,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: _inkLight,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                // Right arrow — always shown; greyed-out + disabled on today
                GestureDetector(
                  onTap: _isToday ? null : _goToNextDate,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: _isToday ? const Color(0xFFF0F0F0) : _accentSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: _isToday ? const Color(0xFFBDBDBD) : _accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // ── Add Task button — today only ────────────────────────────
          if (!_isPastDate) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _openAddTaskScreen,
              child: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: _accent.withOpacity(0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(Icons.add_rounded, size: 18, color: _white),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openAddTaskScreen() async {
    HapticFeedback.lightImpact();

    // Filter out non_sop tasks
    final filteredTasks =
        _tasks.where((task) => task['type'] != 'non_sop').toList();

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder:
          (_) => _AddTaskPopup(
            tasks: filteredTasks, // Use filtered list instead of _tasks
            onCustomSelected: () async {
              if (!mounted) return;
              final result = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder:
                      (_) => AddTaskScreen(
                        employeeId: _employeeId,
                        employeeName: _employeeName,
                        completionDate: _dateApiParam(_selectedDate),
                        apiService: _apiService,
                      ),
                ),
              );
              if (result == true && mounted) _loadTasks();
            },
            onTaskSelected: (task) {
              if (!mounted) return;
              final taskId = task['id'] as int? ?? 0;
              setState(() {
                _instanceMap[taskId] ??= [];
                _instanceMap[taskId]!.add({'startTime': null, 'endTime': null});
              });
            },
          ),
    );
  }

  Widget _buildTaskList() {
    if (_tasks.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: _accentSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.task_alt_rounded,
                color: _accent,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No tasks found',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Nothing scheduled for $_formattedDate',
              style: const TextStyle(fontSize: 15, color: _inkLight),
            ),
          ],
        ),
      );
    }

    final completed =
        _tasks
            .where((t) => t['completion_status']?['is_completed'] == true)
            .length;
    final pending = _tasks.length - completed;

    // Group tasks by sop id to detect multiple instances from API
    // Build an ordered list of (sopId, [task, task, ...]) preserving
    // first-seen order so the list renders top-to-bottom correctly.
    final seenOrder = <int>[];
    final grouped = <int, List<Map<String, dynamic>>>{};
    for (final task in _tasks) {
      final id = task['id'] as int? ?? 0;
      if (!grouped.containsKey(id)) {
        seenOrder.add(id);
        grouped[id] = [];
      }
      grouped[id]!.add(task);
    }

    // Flat list of display items, each carrying its global card index
    // and the instance number within its sop group (1-based).
    final displayItems = <Map<String, dynamic>>[];
    int globalIndex = 0;
    for (final id in seenOrder) {
      final group = grouped[id]!;
      for (int g = 0; g < group.length; g++) {
        globalIndex++;
        displayItems.add({
          'task': group[g],
          'cardIndex': globalIndex,
          // instanceNumber > 0 only when the same sop_id has multiple entries
          'instanceNumber': group.length > 1 ? g + 1 : 0,
        });
      }
    }

    return Column(
      children: [
        // ── Summary Card ──────────────────────────────────────────────────────
        _SummaryCard(
          total: _tasks.length,
          completed: completed,
          isPastDate: _isPastDate,
          motivText:
              pending > 0
                  ? _motivText(pending)
                  : "All tasks done! You're amazing 🎉",
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            itemCount: displayItems.length,
            itemBuilder: (_, i) {
              final item = displayItems[i];
              final task = item['task'] as Map<String, dynamic>;
              final cardIndex = item['cardIndex'] as int;
              final instanceNumber = item['instanceNumber'] as int;
              final taskId = task['id'] as int? ?? 0;
              final localInstances = _instanceMap[taskId] ?? [];
              return Column(
                children: [
                  if (i > 0) const SizedBox(height: 10),
                  _TaskCard(
                    task: task,
                    isPastDate: _isPastDate,
                    onTap: () => _openTaskDetail(task),
                    index: cardIndex,
                    instanceNumber: instanceNumber,
                    onKraTap:
                        (kraIndex) => _openTaskDetailAtKra(task, kraIndex),
                  ),
                  // Only show local instance cards for the LAST item in
                  // this group — avoids rendering them under every duplicate.
                  if (i == displayItems.length - 1 ||
                      (displayItems[i + 1]['task']
                              as Map<String, dynamic>)['id'] !=
                          taskId)
                    ...localInstances.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final instance = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _InstanceCard(
                          task: task,
                          instanceNumber: idx + 1,
                          instance: instance,
                          onTimeUpdated: () => setState(() {}),
                          onSubmitted: _loadTasks,
                          completionDate: _dateApiParam(_selectedDate),
                          isPastDate: _isPastDate,
                          employeeId: _employeeId,
                          employeeName: _employeeName,
                          apiService: _apiService,
                        ),
                      );
                    }),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                color: _danger,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: _inkLight),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _loadTasks,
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
                child: const Text(
                  'Try Again',
                  style: TextStyle(
                    color: _white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShimmer() => ListView.separated(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
    itemCount: 6,
    separatorBuilder: (_, __) => const SizedBox(height: 10),
    itemBuilder: (_, __) => const _ShimmerCard(),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SUMMARY CARD — simple for past, motivational for today
// ─────────────────────────────────────────────────────────────────────────────
class _SummaryCard extends StatelessWidget {
  final int total;
  final int completed;
  final bool isPastDate;
  final String motivText;

  const _SummaryCard({
    required this.total,
    required this.completed,
    required this.isPastDate,
    required this.motivText,
  });

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);

  @override
  Widget build(BuildContext context) {
    if (isPastDate) {
      // ── Past date: simple completed/total count card ──────────────────────
      final pct = total > 0 ? (completed / total * 100).round() : 0;
      return Container(
        margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Icon
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_accent, _accentDeep],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.history_rounded, color: _white, size: 18),
            ),
            const SizedBox(width: 14),
            // Labels
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tasks Completed',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: _inkLight,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '$completed',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color:
                              completed == total && total > 0 ? _success : _ink,
                          height: 1,
                        ),
                      ),
                      Text(
                        ' / $total',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: _inkLight,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Completion badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color:
                    completed == total && total > 0
                        ? _success.withOpacity(0.12)
                        : _accent.withOpacity(0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: completed == total && total > 0 ? _success : _accent,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // ── Today: motivational streak card ──────────────────────────────────────
    return _StreakSummaryCard(
      total: total,
      completed: completed,
      motivText: motivText,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STREAK SUMMARY CARD (today only)
// ─────────────────────────────────────────────────────────────────────────────
class _StreakSummaryCard extends StatefulWidget {
  final int total;
  final int completed;
  final String motivText;

  const _StreakSummaryCard({
    required this.total,
    required this.completed,
    required this.motivText,
  });

  @override
  State<_StreakSummaryCard> createState() => _StreakSummaryCardState();
}

class _StreakSummaryCardState extends State<_StreakSummaryCard> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);

  late final ScrollController _scrollCtrl;

  @override
  void initState() {
    super.initState();
    _scrollCtrl = ScrollController();
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.motivText,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${widget.completed} / ${widget.total}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Listener(
            onPointerMove: (event) {
              if (event.delta.dx.abs() > event.delta.dy.abs()) {
                _scrollCtrl.position.pointerScroll(-event.delta.dx * 1.5);
              }
            },
            child: SingleChildScrollView(
              controller: _scrollCtrl,
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              child: Row(
                children: List.generate(widget.total, (i) {
                  return Padding(
                    padding: EdgeInsets.only(
                      right: i < widget.total - 1 ? 8 : 0,
                    ),
                    child: _StreakDot(isDone: i < widget.completed, index: i),
                  );
                }),
              ),
            ),
          ),
          if (widget.total > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                _legendDot(true),
                const SizedBox(width: 5),
                Text(
                  'Completed',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: _inkLight,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 14),
                _legendDot(false),
                const SizedBox(width: 5),
                Text(
                  'Pending',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: _inkLight,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _legendDot(bool isDone) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient:
          isDone
              ? const LinearGradient(
                colors: [Color(0xFFFF8C42), Color(0xFFFF4500)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
              : null,
      color: isDone ? null : const Color(0xFFF2F4FA),
      border: Border.all(
        color:
            isDone
                ? const Color(0xFFFF6B35).withOpacity(0.4)
                : const Color(0xFFE4E8F0),
      ),
    ),
  );
}

class _StreakDot extends StatelessWidget {
  final bool isDone;
  final int index;

  const _StreakDot({required this.isDone, required this.index});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Duration(milliseconds: 280 + index * 25),
      curve: Curves.easeOutBack,
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient:
            isDone
                ? const LinearGradient(
                  colors: [Color(0xFFFF8C42), Color(0xFFFF4500)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
                : null,
        color: isDone ? null : const Color(0xFFF2F4FA),
        border: Border.all(
          color:
              isDone
                  ? const Color(0xFFFF6B35).withOpacity(0.5)
                  : const Color(0xFFE4E8F0),
          width: 1.5,
        ),
        boxShadow:
            isDone
                ? [
                  BoxShadow(
                    color: const Color(0xFFFF4500).withOpacity(0.28),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
                : null,
      ),
      child: Center(
        child:
            isDone
                ? const Text('🔥', style: TextStyle(fontSize: 18))
                : Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFCDD2DC),
                  ),
                ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TASK CARD (list item — tappable, navigates to detail screen)
// ─────────────────────────────────────────────────────────────────────────────
class _TaskCard extends StatefulWidget {
  final Map<String, dynamic> task;
  final bool isPastDate;
  final VoidCallback onTap;
  final void Function(int kraIndex)? onKraTap;
  final int index;
  // > 0 when this card is one of multiple instances of the same sop_id
  final int instanceNumber;

  const _TaskCard({
    required this.task,
    required this.isPastDate,
    required this.onTap,
    required this.index,
    this.instanceNumber = 0,
    this.onKraTap,
  });

  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard>
    with SingleTickerProviderStateMixin {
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

  bool _expanded = false;
  late AnimationController _ctrl;
  late Animation<double> _expandAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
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
  bool get _isOverlapped => widget.task['is_overlapped'] == true;

  String get _taskName {
    final name = (widget.task['task_name'] ?? '').toString().trim();
    if (!_isSop) {
      final line = widget.task['line_name']?.toString().trim() ?? '';
      if (line.isNotEmpty) return '$name – $line';
    }
    return name;
  }

  String get _firstLetter {
    final n = widget.task['task_name']?.toString() ?? '';
    return n.isNotEmpty ? n[0].toUpperCase() : '?';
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

  bool get _hasActual {
    final s = _actual['start_times'] as List<dynamic>? ?? [];
    final e = _actual['end_times'] as List<dynamic>? ?? [];
    // Require at least one start AND end to consider actual time present
    return s.isNotEmpty && e.isNotEmpty;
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

  double get _approvedScore {
    final raw = _cs['approved_score']?.toString() ?? '0%';
    return (double.tryParse(raw.replaceAll('%', '').trim()) ?? 0.0).clamp(
      0.0,
      100.0,
    );
  }

  String get _approvedScoreRaw => _cs['approved_score']?.toString() ?? '0%';

  Color _barColor(double score, bool isNeg) {
    if (isNeg) return _danger;
    if (score >= 90) return _success;
    if (score >= 50) return _warning;
    return _danger;
  }

  // Pending task = is_completed is false → red avatar
  bool get _isPending => _cs['is_completed'] != true;

  Color get _avatarColor {
    if (_isPending) return _danger;
    return _isSop ? _accent : _orange;
  }

  void _toggleExpand() {
    HapticFeedback.selectionClick();
    setState(() => _expanded = !_expanded);
    _expanded ? _ctrl.forward() : _ctrl.reverse();
  }

  /// Parses the raw description field from the list-screen task map.
  /// For non_sop tasks the list API puts the description in `description`
  /// which can be either:
  ///   • A plain string  → "Changes informed to hema..."
  ///   • A JSON array    → [{"user":"Team stat..."}, {"admin":"good",...}]
  /// Returns a map with keys 'employee' and 'admin'.
  static Map<String, String> _parseListDescription(dynamic raw) {
    if (raw == null) return {'employee': '', 'admin': ''};
    final str = raw.toString().trim();
    if (str.isEmpty) return {'employee': '', 'admin': ''};
    try {
      final list = jsonDecode(str) as List<dynamic>;
      String employee = '';
      String admin = '';
      for (final entry in list) {
        if (entry is Map) {
          if (entry.containsKey('user') && employee.isEmpty) {
            employee = (entry['user'] as String? ?? '').trim();
          }
          if (entry.containsKey('admin') && admin.isEmpty) {
            admin = (entry['admin'] as String? ?? '').trim();
          }
        }
      }
      return {'employee': employee, 'admin': admin};
    } catch (_) {
      // Plain string — treat as employee description
      return {'employee': str, 'admin': ''};
    }
  }

  void _showInfoPopup(BuildContext context) {
    HapticFeedback.lightImpact();
    final objective = widget.task['objective']?.toString().trim() ?? '';
    final isNonSop = widget.task['type'] == 'non_sop';

    String employeeDesc = '';
    String adminDesc = '';
    String simpleDescription = '';

    if (isNonSop) {
      final parsed = _parseListDescription(widget.task['description']);
      employeeDesc = parsed['employee'] ?? '';
      adminDesc = parsed['admin'] ?? '';
    } else {
      simpleDescription = widget.task['description']?.toString().trim() ?? '';
    }

    // Admin review: shown when task is pending (not completed) AND approved
    final snapshotDesc =
        widget.task['snapshot_description']?.toString().trim() ?? '';
    final showAdminReview =
        _isPending && _isApproved && snapshotDesc.isNotEmpty;

    final hasContent =
        objective.isNotEmpty ||
        simpleDescription.isNotEmpty ||
        employeeDesc.isNotEmpty ||
        adminDesc.isNotEmpty ||
        showAdminReview;
    if (!hasContent) return;

    // Orange accent for Objective, accent-blue for Description — matching reference
    const Color _objColor = Color(0xFFE86339);
    const Color _descColor = Color(0xFF5B5FEF);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (dCtx) => DraggableScrollableSheet(
            initialChildSize: 0.60,
            minChildSize: 0.38,
            maxChildSize: 0.92,
            expand: false,
            builder:
                (_, scrollCtrl) => Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFFF2F4FA),
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Drag handle ───────────────────────────────────────────
                      Center(
                        child: Container(
                          margin: const EdgeInsets.only(top: 10, bottom: 2),
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: _border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      // ── Title bar ─────────────────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: _accentSoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.info_outline_rounded,
                                size: 16,
                                color: _accent,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Task Details',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: _ink,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const Spacer(),
                            GestureDetector(
                              onTap: () => Navigator.pop(dCtx),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: _white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _border),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 15,
                                  color: _inkLight,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // ── Scrollable content ────────────────────────────────────
                      Expanded(
                        child: ListView(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 32),
                          children: [
                            // ── Task Info card ──────────────────────────────────
                            Container(
                              decoration: BoxDecoration(
                                color: _white,
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.05),
                                    blurRadius: 12,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Card header — "Task Info"
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      14,
                                      14,
                                      10,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: _accentSoft,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.description_outlined,
                                            size: 14,
                                            color: _accent,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text(
                                          'Task Info',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: _accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Divider(height: 1, color: _border),

                                  // ── Objective section ───────────────────────
                                  if (objective.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        14,
                                        14,
                                        0,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                width: 3,
                                                height: 14,
                                                decoration: BoxDecoration(
                                                  color: _objColor,
                                                  borderRadius:
                                                      BorderRadius.circular(2),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                'Objective',
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                  color: _objColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            objective,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              color: _ink,
                                              height: 1.65,
                                            ),
                                          ),
                                          if (simpleDescription.isNotEmpty ||
                                              employeeDesc.isNotEmpty ||
                                              adminDesc.isNotEmpty)
                                            const SizedBox(height: 16),
                                        ],
                                      ),
                                    ),

                                  // ── SOP plain description ────────────────────
                                  if (!isNonSop && simpleDescription.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        0,
                                        14,
                                        14,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (objective.isNotEmpty)
                                            Divider(height: 1, color: _border),
                                          if (objective.isNotEmpty)
                                            const SizedBox(height: 14),
                                          Row(
                                            children: [
                                              Container(
                                                width: 3,
                                                height: 14,
                                                decoration: BoxDecoration(
                                                  color: _descColor,
                                                  borderRadius:
                                                      BorderRadius.circular(2),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                'Description',
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                  color: _descColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            simpleDescription,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              color: _inkLight,
                                              height: 1.65,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                  // ── Non-SOP: Employee description ────────────
                                  if (isNonSop && employeeDesc.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        14,
                                        14,
                                        0,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                width: 3,
                                                height: 14,
                                                decoration: BoxDecoration(
                                                  color: _descColor,
                                                  borderRadius:
                                                      BorderRadius.circular(2),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                'Employee Description',
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                  color: _descColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            employeeDesc,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              color: _inkLight,
                                              height: 1.65,
                                            ),
                                          ),
                                          if (adminDesc.isNotEmpty)
                                            const SizedBox(height: 14),
                                        ],
                                      ),
                                    ),

                                  // ── Non-SOP: Admin description ───────────────
                                  if (isNonSop && adminDesc.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        14,
                                        14,
                                        14,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                width: 3,
                                                height: 14,
                                                decoration: BoxDecoration(
                                                  color: _objColor,
                                                  borderRadius:
                                                      BorderRadius.circular(2),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                'Admin Description',
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                  color: _objColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            adminDesc,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              color: _inkLight,
                                              height: 1.65,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            // ── Admin Review card (pending + approved) ──────────
                            if (showAdminReview) ...[
                              const SizedBox(height: 14),
                              Container(
                                decoration: BoxDecoration(
                                  color: _white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: _danger.withOpacity(0.25),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: _danger.withOpacity(0.08),
                                      blurRadius: 12,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Card header
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        14,
                                        14,
                                        10,
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: _danger.withOpacity(0.10),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Icon(
                                              Icons.rate_review_rounded,
                                              size: 14,
                                              color: _danger,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            'Admin Review',
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              color: _danger,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Divider(
                                      height: 1,
                                      color: _danger.withOpacity(0.15),
                                    ),
                                    // Message bubble
                                    Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            width: 32,
                                            height: 32,
                                            decoration: BoxDecoration(
                                              color: _danger.withOpacity(0.10),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              Icons
                                                  .admin_panel_settings_rounded,
                                              size: 16,
                                              color: _danger,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Container(
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(
                                                color: _danger.withOpacity(
                                                  0.05,
                                                ),
                                                borderRadius: BorderRadius.only(
                                                  topRight: Radius.circular(14),
                                                  bottomLeft: Radius.circular(
                                                    14,
                                                  ),
                                                  bottomRight: Radius.circular(
                                                    14,
                                                  ),
                                                ),
                                                border: Border.all(
                                                  color: _danger.withOpacity(
                                                    0.15,
                                                  ),
                                                ),
                                              ),
                                              child: Text(
                                                snapshotDesc,
                                                style: TextStyle(
                                                  fontSize: 14.5,
                                                  color: _ink,
                                                  height: 1.55,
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
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasKras = _isSop && _kras.isNotEmpty;

    return Opacity(
      opacity: (_isSop && !_isActive) ? 0.50 : 1.0,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _isCompleted ? _success.withOpacity(0.35) : _border,
            ),
            boxShadow: [
              BoxShadow(
                color: _avatarColor.withOpacity(0.06),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Avatar — tap to preview objective & description
                        GestureDetector(
                          onTap: () => _showInfoPopup(context),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: _avatarColor,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: _avatarColor.withOpacity(0.28),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                widget.index.toString(),
                                style: const TextStyle(
                                  color: _white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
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
                              const SizedBox(height: 2),
                              Text(
                                _taskName,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                  letterSpacing: -0.2,
                                  height: 1.3,
                                ),
                              ),
                              if (widget.instanceNumber > 0) ...[
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _accentSoft,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(
                                      color: _accent.withOpacity(0.3),
                                    ),
                                  ),
                                  child: Text(
                                    'Instance ${widget.instanceNumber}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _accent,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              _buildTimeBadge(),
                            ],
                          ),
                        ),
                        // Overlap icon
                        if (_isOverlapped) ...[
                          const SizedBox(width: 5),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: _warning.withOpacity(0.14),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: const Icon(
                                Icons.call_merge_rounded,
                                size: 14,
                                color: _warning,
                              ),
                            ),
                          ),
                        ],
                        // KRA expand arrow
                        if (hasKras) ...[
                          const SizedBox(width: 4),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: GestureDetector(
                              onTap: _toggleExpand,
                              child: AnimatedRotation(
                                turns: _expanded ? 0.5 : 0.0,
                                duration: const Duration(milliseconds: 260),
                                child: Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: _surface,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(color: _border),
                                  ),
                                  child: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 16,
                                    color: _inkLight,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    _buildProgressSection(),
                  ],
                ),
              ),
              if (hasKras)
                SizeTransition(
                  sizeFactor: _expandAnim,
                  child: _buildKraSection(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Converts "HH:MM" 24-hour string → "H:MM AM/PM" for display.
  /// Returns the original string unchanged if it can't be parsed.
  String _fmt12Display(String t) {
    final parts = t.split(':');
    if (parts.length < 2) return t;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return t;
    final period = h < 12 ? 'AM' : 'PM';
    int h12 = h % 12;
    if (h12 == 0) h12 = 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  Widget _buildTimeBadge() {
    final actStarts = _actual['start_times'] as List<dynamic>? ?? [];
    final actEnds = _actual['end_times'] as List<dynamic>? ?? [];

    String start = '–', end = '–';

    if (_hasActual) {
      start =
          actStarts.isNotEmpty
              ? _fmt12Display(actStarts.first.toString())
              : '–';
      end = actEnds.isNotEmpty ? _fmt12Display(actEnds.last.toString()) : '–';
    } else {
      final s = _sched['start']?.toString() ?? '';
      final e = _sched['end']?.toString() ?? '';
      if (s.isNotEmpty) start = _fmt12Display(s);
      if (e.isNotEmpty) end = _fmt12Display(e);
    }

    if (start == '–' && end == '–') return const SizedBox.shrink();

    const color = _success;
    final bg = _success.withOpacity(0.10);
    const icon = Icons.play_circle_outline_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            '$start – $end',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressSection() {
    if (widget.isPastDate) {
      return Row(
        children: [
          Expanded(
            child: _singleBar(
              label: 'Self Reported',
              icon: Icons.person_outline_rounded,
              scoreRaw: _selfScoreRaw,
              score: _selfScore,
              isNeg: _isNegSelf,
              color: _barColor(_selfScore, _isNegSelf),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _singleBar(
              label: 'Approved',
              icon: Icons.verified_outlined,
              scoreRaw: _approvedScoreRaw,
              score: _approvedScore,
              isNeg: false,
              color: _isApproved ? _success : _barColor(_approvedScore, false),
            ),
          ),
        ],
      );
    }
    return _singleBar(
      label: 'Self Reported',
      icon: Icons.person_outline_rounded,
      scoreRaw: _selfScoreRaw,
      score: _selfScore,
      isNeg: _isNegSelf,
      color: _barColor(_selfScore, _isNegSelf),
    );
  }

  Widget _singleBar({
    required String label,
    required IconData icon,
    required String scoreRaw,
    required double score,
    required bool isNeg,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 10, color: _inkLight),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _inkLight,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Text(
              scoreRaw,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: score / 100,
            backgroundColor: _border,
            valueColor: AlwaysStoppedAnimation<Color>(color),
            minHeight: 5,
          ),
        ),
      ],
    );
  }

  Widget _buildKraSection() {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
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
                  size: 11,
                  color: _accent,
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'Key Result Areas',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children:
                _kras.asMap().entries.map((entry) {
                  final kraIndex = entry.key;
                  final kra = entry.value;
                  final name = kra['kra_name']?.toString() ?? '';
                  final isCompleted = kra['completed'] == true;
                  final tappable = widget.onKraTap != null;

                  // Green for completed, red for not completed
                  final chipColor =
                      isCompleted
                          ? const Color(0xFF16A34A)
                          : const Color(0xFFDC2626);
                  final chipBg =
                      isCompleted
                          ? const Color(0xFFF0FDF4)
                          : const Color(0xFFFEF2F2);
                  final chipBorder =
                      isCompleted
                          ? const Color(0xFFBBF7D0)
                          : const Color(0xFFFECACA);

                  return GestureDetector(
                    onTap:
                        tappable
                            ? () {
                              HapticFeedback.lightImpact();
                              widget.onKraTap!(kraIndex);
                            }
                            : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: chipBg,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: chipBorder),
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
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: chipColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            name,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: chipColor,
                            ),
                          ),
                          if (tappable) ...[
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 8,
                              color: chipColor,
                            ),
                          ],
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

// ─────────────────────────────────────────────────────────────────────────────
// TASK DETAIL SCREEN — full screen with back button, KRA/KPI scoring
// ─────────────────────────────────────────────────────────────────────────────
class TaskDetailScreen extends StatefulWidget {
  final int taskId;
  final String taskType;
  final String completionDate;
  final bool isPastDate;
  final String employeeId;
  final String employeeName;
  final ApiService apiService;
  final int initialKraIndex;
  // When true, this is a new instance of an existing task:
  // KRA/KPI structure loads normally but pre-filled answers are cleared
  // and submission always creates a new record (add_task_report).
  final bool isNewInstance;
  // timezone_id from the task list — sent to get_employee_task_details API
  // so the server returns the correct instance's KRA/KPI data.
  final int? timezoneId;
  // Time already selected by the user in the _InstanceCard before opening
  // this screen. Sent with add_task_report / edit_task_report so the server
  // always receives a time even on the very first KPI tap.
  final String? instanceStartTime;
  final String? instanceEndTime;

  const TaskDetailScreen({
    super.key,
    required this.taskId,
    required this.taskType,
    required this.completionDate,
    required this.isPastDate,
    required this.employeeId,
    required this.employeeName,
    required this.apiService,
    this.initialKraIndex = 0,
    this.isNewInstance = false,
    this.timezoneId,
    this.instanceStartTime,
    this.instanceEndTime,
  });

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  TaskDetail? _task;

  // KPI selections: kraId → kpiId → ScoreLabel
  final Map<int, Map<int, ScoreLabel>> _selections = {};
  int _activeKraIndex = 0;

  // Instant-save state: kraId_kpiId → true while saving
  final Map<String, bool> _savingLabel = {};
  // Tracks the task_time_id returned after first submission (for edits)
  String? _submittedTaskTimeId;
  // Whether we're in "edit mode" after a completed submission
  bool _isEditMode = false;
  // Track if any KPI/time update was made so list refreshes on back
  bool _hasMadeChanges = false;
  // True while the very first add_task_report for a new instance is in-flight.
  // Prevents a race condition where tapping a 2nd option before the first
  // response arrives would create a duplicate record.
  bool _isFirstSavePending = false;
  // Mutable copy of the instance time — updated when user edits time inside
  // this screen so subsequent KRI saves use the corrected time.
  String? _instanceStartTime;
  String? _instanceEndTime;

  @override
  void initState() {
    super.initState();
    _activeKraIndex = widget.initialKraIndex;
    // Copy widget time into mutable state so edits inside this screen are
    // reflected in subsequent KRI saves without needing immutable widget params.
    _instanceStartTime = widget.instanceStartTime;
    _instanceEndTime = widget.instanceEndTime;
    _loadTaskDetail();
  }

  Future<void> _loadTaskDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final response = await widget.apiService.callApi(
        requestTag: 'get_employee_task_details_random',
        vcon: {
          'id': widget.taskId,
          if (widget.timezoneId != null) 'timezone_id': widget.timezoneId,
          'type': widget.taskType,
          'completion_date': widget.completionDate,
        },
        requireAuth: true,
      );

      final content = response['content'] as Map<String, dynamic>?;
      if (content != null && content['error'] == false) {
        final data = content['data'] as Map<String, dynamic>?;
        if (data != null) {
          final task = TaskDetail.fromJson(data);
          // Pre-fill selections from submitted scores — skipped for new
          // instances because they are independent submissions even though
          // they share the same task/KRA/KPI structure.
          final selections = <int, Map<int, ScoreLabel>>{};
          if (!widget.isNewInstance) {
            for (final kra in task.kras) {
              final kraSubmitted = task.submittedScoreLabelIds[kra.id];
              if (kraSubmitted != null) {
                for (final kpi in kra.kpis) {
                  final labelId = kraSubmitted[kpi.id];
                  if (labelId != null) {
                    final found =
                        kpi.scoreLabels
                            .where((sl) => sl.id == labelId)
                            .firstOrNull;
                    if (found != null) {
                      selections[kra.id] ??= {};
                      selections[kra.id]![kpi.id] = found;
                    }
                  }
                }
              }
            }
          }
          setState(() {
            _task = task;
            _selections.addAll(selections);
            // For a new instance, don't inherit the existing task_time_id —
            // the submission must always create a fresh record.
            _submittedTaskTimeId =
                widget.isNewInstance ? null : task.taskTimeId;
            _isLoading = false;
          });
          // For non-SOP (custom) tasks, fetch task list to populate dropdowns
          if (task.type == 'non_sop') _fetchCtTaskList();
        } else {
          setState(() {
            _errorMessage = 'No task data found';
            _isLoading = false;
          });
        }
      } else {
        setState(() {
          _errorMessage = content?['message'] ?? 'Failed to load task details';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Something went wrong. Please try again.';
        _isLoading = false;
      });
    }
  }

  bool get _canEdit {
    if (_isEditMode) return true;
    if (widget.isPastDate) return false;
    if (widget.isNewInstance) return true; // new instances are always editable
    final action = _task?.actionRequired ?? '';
    // 'view_only' is the only value that explicitly locks editing.
    // All other values — including 'start_task', 'edit_task',
    // 'submit_overdue', 'add_task', or any unrecognised/empty string
    // returned by the detail API — allow the user to select KPI options.
    return action != 'view_only';
  }

  int get _totalKpis {
    final task = _task;
    if (task == null) return 0;
    return task.kras.fold(0, (sum, kra) => sum + kra.kpis.length);
  }

  int get _doneKpis {
    int count = 0;
    for (final kraEntry in _selections.entries) {
      count += kraEntry.value.length;
    }
    return count;
  }

  bool _kraComplete(Kra kra) {
    final kraMap = _selections[kra.id];
    if (kraMap == null) return false;
    return kra.kpis.every((kpi) => kraMap.containsKey(kpi.id));
  }

  Future<void> _submit() async {
    final task = _task;
    if (task == null) return;

    if (_selections.isEmpty) {
      _snack('Please select at least one KPI score', success: false);
      return;
    }

    // For new instances, time is required before submission.
    if (widget.isNewInstance &&
        (_instanceStartTime == null || _instanceStartTime!.isEmpty)) {
      _snack(
        'Please select a start & end time for this instance first',
        success: false,
      );
      if (mounted && _task != null) {
        await _showEditTimeDescPopup(_task!);
      }
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final kraDetails = <Map<String, dynamic>>[];
      for (final kra in task.kras) {
        final kraMap = _selections[kra.id];
        if (kraMap == null) continue;
        final kpis = <Map<String, dynamic>>[];
        for (final entry in kraMap.entries) {
          kpis.add({
            'kpi_id': entry.key,
            'score_label_id': entry.value.id,
            'selected_score': entry.value.score.toInt(),
          });
        }
        kraDetails.add({'kra_id': kra.id, 'kpi_indicators': kpis});
      }

      // For a new instance, only use _submittedTaskTimeId (never inherit
      // the parent task's task_time_id) so the submit button also switches
      // to edit_task_report once the first add has returned a time_id.
      final existingTimeId =
          widget.isNewInstance
              ? _submittedTaskTimeId
              : (_submittedTaskTimeId ?? task.taskTimeId);
      final isEdit =
          widget.isNewInstance
              ? existingTimeId != null
              : (_isEditMode ||
                  _submittedTaskTimeId != null ||
                  task.actionRequired == 'edit_task');
      final tag = isEdit ? 'edit_task_report' : 'add_task_report';

      // Use the time passed from the list screen (actual if exists, else scheduled).
      final sStart = _instanceStartTime ?? task.scheduledStart ?? '';
      final sEnd = _instanceEndTime ?? task.scheduledEnd ?? '';

      final vcon = <String, dynamic>{
        'kra_details': kraDetails,
        'start_time': [sStart],
        'close_time': [sEnd],
        if (isEdit && existingTimeId != null)
          'task_time_id': existingTimeId
        else ...{
          'employee_id': widget.employeeId,
          'employee_name': widget.employeeName,
          'sop_id': task.id,
          'task_name': task.taskName,
          'department': task.department,
          'date': widget.completionDate,
          'description': task.description,
        },
      };

      final response = await widget.apiService.callApi(
        requestTag: tag,
        vcon: vcon,
        requireAuth: true,
      );

      final content = response['content'] as Map<String, dynamic>?;
      if (content != null && content['error'] == false) {
        final data = content['data'] as Map<String, dynamic>?;
        if (data != null && data['task_time_id'] != null && mounted) {
          setState(() {
            _submittedTaskTimeId = data['task_time_id'].toString();
            _isEditMode = false;
          });
        }
      }

      _snack(
        isEdit ? 'Task updated successfully!' : 'Task submitted successfully!',
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      _snack(e.toString(), success: false);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Called immediately when a score label is tapped.
  /// Sends the full current selection to the API for instant persistence.
  Future<void> _instantSaveLabel(Kra kra, Kpi kpi, ScoreLabel sl) async {
    final task = _task;
    if (task == null) return;

    // For new instances, require time to be selected before saving KRIs.
    if (widget.isNewInstance &&
        (_instanceStartTime == null || _instanceStartTime!.isEmpty)) {
      _snack(
        'Please select a start & end time for this instance first',
        success: false,
      );
      // Open the time picker directly so the user can set the time right away.
      if (mounted && _task != null) {
        await _showEditTimeDescPopup(_task!);
      }
      return;
    }

    final key = '${kra.id}_${kpi.id}';

    // Update selection immediately for instant UI feedback
    setState(() {
      _selections[kra.id] ??= {};
      _selections[kra.id]![kpi.id] = sl;
      _savingLabel[key] = true;
    });

    try {
      final kraDetails = <Map<String, dynamic>>[];
      for (final k in task.kras) {
        final kraMap = _selections[k.id];
        if (kraMap == null || kraMap.isEmpty) continue;
        final kpis = <Map<String, dynamic>>[];
        for (final entry in kraMap.entries) {
          kpis.add({
            'kpi_id': entry.key,
            'score_label_id': entry.value.id,
            'selected_score': entry.value.score.toInt(),
          });
        }
        kraDetails.add({'kra_id': k.id, 'kpi_indicators': kpis});
      }

      // For a new instance: use _submittedTaskTimeId only (never inherit the
      // parent task's task_time_id). Once the first add_task_report succeeds and
      // _submittedTaskTimeId is set, subsequent taps must use edit_task_report.
      //
      // Race-condition guard: if the very first add is still in-flight and the
      // user taps another option, skip — the in-flight save will include all
      // current selections because kraDetails is built from _selections which
      // was already updated above via setState.
      if (widget.isNewInstance && _isFirstSavePending) return;

      final existingTimeId =
          widget.isNewInstance
              ? _submittedTaskTimeId
              : (_submittedTaskTimeId ?? task.taskTimeId);
      final isEdit = existingTimeId != null;
      final tag = isEdit ? 'edit_task_report' : 'add_task_report';

      // Mark first save as pending so concurrent taps are dropped.
      if (widget.isNewInstance && !isEdit) {
        setState(() => _isFirstSavePending = true);
      }

      // Use the time the user already picked in the instance card (if any).
      // Falls back to empty string so the server can still save — the user
      // Use the time passed from the list screen (actual if exists, else scheduled).
      final iStart = _instanceStartTime ?? task.scheduledStart ?? '';
      final iEnd = _instanceEndTime ?? task.scheduledEnd ?? '';

      final vcon = <String, dynamic>{
        'kra_details': kraDetails,
        'start_time': [iStart],
        'close_time': [iEnd],
        if (isEdit)
          'task_time_id': existingTimeId
        else ...{
          'employee_id': widget.employeeId,
          'employee_name': widget.employeeName,
          'sop_id': task.id,
          'task_name': task.taskName,
          'department': task.department,
          'date': widget.completionDate,
          'description': task.description,
        },
      };

      Map<String, dynamic>? responseContent;
      try {
        final response = await widget.apiService.callApi(
          requestTag: tag,
          vcon: vcon,
          requireAuth: true,
        );
        responseContent = response['content'] as Map<String, dynamic>?;
      } catch (e) {
        // callApi may throw on non-2xx HTTP status codes.
        final errMsg = e.toString();
        if (mounted) {
          setState(() {
            _isFirstSavePending = false;
            _selections[kra.id]?.remove(kpi.id);
            if (_selections[kra.id]?.isEmpty ?? false)
              _selections.remove(kra.id);
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted)
              _snack(
                errMsg.isNotEmpty
                    ? errMsg
                    : 'Failed to save. Please try again.',
                success: false,
              );
          });
        }
        return;
      }

      if (responseContent != null && responseContent['error'] == false) {
        final data = responseContent['data'] as Map<String, dynamic>?;
        if (data != null && data['task_time_id'] != null && mounted) {
          setState(() {
            _submittedTaskTimeId = data['task_time_id'].toString();
            _isFirstSavePending =
                false; // first add complete; subsequent taps use edit
            _hasMadeChanges = true;
          });
        }
      } else if (responseContent != null && responseContent['error'] == true) {
        // Server rejected the save (e.g. time conflict). Show the error,
        // clear the pending flag and undo the optimistic UI selection so the
        // user knows they must fix the time before retrying.
        final msg =
            responseContent['message'] as String? ??
            'Failed to save. Please try again.';
        if (mounted) {
          setState(() {
            _isFirstSavePending = false;
            // Remove the optimistically-added selection so it doesn't appear saved.
            _selections[kra.id]?.remove(kpi.id);
            if (_selections[kra.id]?.isEmpty ?? false)
              _selections.remove(kra.id);
          });
          // Show snack after setState so the scaffold is fully rebuilt first.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _snack(msg, success: false);
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isFirstSavePending = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted)
            _snack(
              e.toString().isNotEmpty ? e.toString() : 'Failed to save.',
              success: false,
            );
        });
      }
    } finally {
      if (mounted) setState(() => _savingLabel.remove(key));
    }
  }

  void _snack(String msg, {bool success = true}) {
    if (!mounted) return;
    // Use clearSnackBars to avoid stacking multiple error messages
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: success ? _success : _danger,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 4),
        ),
      );
  }

  // ── Helper: parse "HH:MM" 24h → (hour 1-12, minute, isAm) ──────────────────
  Map<String, dynamic> _parse24h(String? t) {
    if (t == null || t.isEmpty) return {'hour': 9, 'minute': 0, 'isAm': true};
    final parts = t.split(':');
    int h = int.tryParse(parts[0]) ?? 9;
    int m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    final isAm = h < 12;
    int h12 = h % 12;
    if (h12 == 0) h12 = 12;
    return {'hour': h12, 'minute': m, 'isAm': isAm};
  }

  String _fmt24h(int hour, int minute, bool isAm) {
    int h = hour % 12;
    if (!isAm) h += 12;
    return '${h.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  String _fmtLabel(int hour, int minute, bool isAm) =>
      '$hour:${minute.toString().padLeft(2, '0')} ${isAm ? 'AM' : 'PM'}';

  bool _timeAfter(int sh, int sm, bool sAm, int eh, int em, bool eAm) {
    final startMins = (sAm ? (sh % 12) : (sh % 12 + 12)) * 60 + sm;
    final endMins = (eAm ? (eh % 12) : (eh % 12 + 12)) * 60 + em;
    return endMins > startMins;
  }

  Future<void> _showEditTimeDescPopup(TaskDetail task) async {
    HapticFeedback.lightImpact();

    // For new instances, pre-fill with the time already chosen in the instance
    // card (or the corrected time if they edited it here previously).
    // This lets the user see and fix their current time rather than starting blank.
    final String? rawStart =
        widget.isNewInstance
            ? _instanceStartTime // show current instance time (may be null if none)
            : ((task.actualStart != null && task.actualStart!.isNotEmpty)
                ? task.actualStart
                : task.scheduledStart);
    final String? rawEnd =
        widget.isNewInstance
            ? _instanceEndTime
            : ((task.actualEnd != null && task.actualEnd!.isNotEmpty)
                ? task.actualEnd
                : task.scheduledEnd);

    final s = _parse24h(rawStart);
    final e = _parse24h(rawEnd);

    int startHour = s['hour'] as int;
    int startMinute = s['minute'] as int;
    bool startIsAm = s['isAm'] as bool;
    int endHour = e['hour'] as int;
    int endMinute = e['minute'] as int;
    bool endIsAm = e['isAm'] as bool;

    final descCtrl = TextEditingController(
      text:
          task.tzDescription.isNotEmpty
              ? task.tzDescription
              : (task.remarks.isNotEmpty ? task.remarks : task.description),
    );

    // Scroll controllers for drum rollers
    final List<int> hours = List.generate(12, (i) => i + 1);
    final List<int> minutes = List.generate(60, (i) => i + 1);

    final sHourCtrl = FixedExtentScrollController(
      initialItem: hours.indexOf(startHour).clamp(0, 11),
    );
    final sMinCtrl = FixedExtentScrollController(
      initialItem: (startMinute - 1).clamp(0, 59),
    );
    final eHourCtrl = FixedExtentScrollController(
      initialItem: hours.indexOf(endHour).clamp(0, 11),
    );
    final eMinCtrl = FixedExtentScrollController(
      initialItem: (endMinute - 1).clamp(0, 59),
    );

    bool timeError = false;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      enableDrag: false,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setSt) {
              Widget _drumRoller({
                required List<String> items,
                required FixedExtentScrollController ctrl,
                required void Function(int index) onChanged,
              }) {
                return SizedBox(
                  height: 140,
                  child: Stack(
                    children: [
                      // Selection highlight band
                      Positioned(
                        top: 48,
                        left: 0,
                        right: 0,
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            color: _accent.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _accent.withOpacity(0.25),
                            ),
                          ),
                        ),
                      ),
                      // Top fade
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 44,
                        child: IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [_white, _white.withOpacity(0)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Bottom fade
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        height: 44,
                        child: IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [_white, _white.withOpacity(0)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      ListWheelScrollView.useDelegate(
                        controller: ctrl,
                        itemExtent: 44,
                        diameterRatio: 2.0,
                        perspective: 0.003,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: onChanged,
                        childDelegate: ListWheelChildBuilderDelegate(
                          childCount: items.length,
                          builder: (ctx2, i) {
                            final selected =
                                ctrl.hasClients
                                    ? false // will be highlighted by band
                                    : false;
                            return Center(
                              child: Text(
                                items[i],
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              }

              Widget _amPmToggle({
                required bool isAm,
                required void Function(bool) onChanged,
                bool hasError = false,
              }) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children:
                      ['AM', 'PM'].map((p) {
                        final chosen = (p == 'AM') == isAm;
                        return GestureDetector(
                          onTap: () => setSt(() => onChanged(p == 'AM')),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  chosen
                                      ? (hasError ? _danger : _accent)
                                      : _surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    chosen
                                        ? (hasError ? _danger : _accent)
                                        : (hasError
                                            ? _danger.withOpacity(0.4)
                                            : _border),
                              ),
                            ),
                            child: Text(
                              p,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color:
                                    chosen
                                        ? _white
                                        : (hasError ? _danger : _inkLight),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                );
              }

              Widget _timeRow({
                required String label,
                required int hour,
                required int minute,
                required bool isAm,
                required FixedExtentScrollController hourCtrl,
                required FixedExtentScrollController minCtrl,
                required void Function(int) onHourChanged,
                required void Function(int) onMinChanged,
                required void Function(bool) onAmChanged,
                bool hasError = false,
              }) {
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 6,
                  ),
                  decoration: BoxDecoration(
                    color:
                        hasError
                            ? _danger.withOpacity(0.05)
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color:
                          hasError
                              ? _danger.withOpacity(0.4)
                              : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: hasError ? _danger : _inkLight,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _amPmToggle(
                        isAm: isAm,
                        onChanged: onAmChanged,
                        hasError: hasError,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Expanded(
                            child: _drumRoller(
                              items: List.generate(12, (i) => '${i + 1}'),
                              ctrl: hourCtrl,
                              onChanged: onHourChanged,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              ':',
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: hasError ? _danger : _ink,
                              ),
                            ),
                          ),
                          Expanded(
                            child: _drumRoller(
                              items: List.generate(
                                60,
                                (i) => (i + 1).toString().padLeft(2, '0'),
                              ),
                              ctrl: minCtrl,
                              onChanged: onMinChanged,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }

              return AnimatedPadding(
                duration: const Duration(milliseconds: 150),
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.88,
                  ),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: _white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Drag handle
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
                          const SizedBox(height: 14),
                          // Header
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: _accentSoft,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: const Icon(
                                  Icons.edit_calendar_rounded,
                                  size: 16,
                                  color: _accent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Edit Time & Description',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => Navigator.pop(ctx),
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: _surface,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(color: _border),
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: _inkLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          // Both time rows side by side
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _timeRow(
                                  label: 'START TIME',
                                  hour: startHour,
                                  minute: startMinute,
                                  isAm: startIsAm,
                                  hourCtrl: sHourCtrl,
                                  minCtrl: sMinCtrl,
                                  hasError: timeError,
                                  onHourChanged:
                                      (i) => setSt(() {
                                        startHour = hours[i];
                                        timeError = false;
                                      }),
                                  onMinChanged:
                                      (i) => setSt(() {
                                        startMinute = minutes[i];
                                        timeError = false;
                                      }),
                                  onAmChanged:
                                      (v) => setSt(() {
                                        startIsAm = v;
                                        timeError = false;
                                      }),
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 220,
                                color: _border,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              Expanded(
                                child: _timeRow(
                                  label: 'END TIME',
                                  hour: endHour,
                                  minute: endMinute,
                                  isAm: endIsAm,
                                  hourCtrl: eHourCtrl,
                                  minCtrl: eMinCtrl,
                                  hasError: timeError,
                                  onHourChanged:
                                      (i) => setSt(() {
                                        endHour = hours[i];
                                        timeError = false;
                                      }),
                                  onMinChanged:
                                      (i) => setSt(() {
                                        endMinute = minutes[i];
                                        timeError = false;
                                      }),
                                  onAmChanged:
                                      (v) => setSt(() {
                                        endIsAm = v;
                                        timeError = false;
                                      }),
                                ),
                              ),
                            ],
                          ),
                          // Inline validation error
                          if (timeError) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: _danger.withOpacity(0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _danger.withOpacity(0.3),
                                ),
                              ),
                              child: Row(
                                children: const [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    size: 15,
                                    color: _danger,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'End time must be later than start time. Please correct the highlighted fields.',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: _danger,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          // Description
                          const Text(
                            'DESCRIPTION',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _inkLight,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _border),
                            ),
                            child: TextField(
                              controller: descCtrl,
                              maxLines: 3,
                              style: const TextStyle(fontSize: 15, color: _ink),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.all(12),
                                hintText: 'Enter description...',
                                hintStyle: TextStyle(
                                  color: _inkLighter,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: StatefulBuilder(
                              builder: (ctx2, setBtn) {
                                bool isSaving = false;
                                return ElevatedButton(
                                  onPressed:
                                      isSaving
                                          ? null
                                          : () async {
                                            if (!_timeAfter(
                                              startHour,
                                              startMinute,
                                              startIsAm,
                                              endHour,
                                              endMinute,
                                              endIsAm,
                                            )) {
                                              setSt(() => timeError = true);
                                              return;
                                            }
                                            setBtn(() => isSaving = true);
                                            try {
                                              final newStart = _fmt24h(
                                                startHour,
                                                startMinute,
                                                startIsAm,
                                              );
                                              final newEnd = _fmt24h(
                                                endHour,
                                                endMinute,
                                                endIsAm,
                                              );
                                              final newDesc =
                                                  descCtrl.text.trim();

                                              // Determine whether a task record
                                              // already exists on the server.
                                              final existingTimeId =
                                                  widget.isNewInstance
                                                      ? _submittedTaskTimeId
                                                      : (_submittedTaskTimeId ??
                                                          task.taskTimeId);

                                              // ── No task record yet ───────────
                                              // The user is changing the time
                                              // before submitting even one KPI.
                                              // Just update local state — the
                                              // correct time will be sent when
                                              // the first KPI is submitted.
                                              if (existingTimeId == null) {
                                                if (mounted) {
                                                  setState(() {
                                                    _instanceStartTime =
                                                        newStart;
                                                    _instanceEndTime = newEnd;
                                                  });
                                                  Navigator.pop(ctx);
                                                  _snack(
                                                    'Time updated — will be saved with your first submission',
                                                    success: true,
                                                  );
                                                }
                                                return;
                                              }

                                              // ── Task record exists ───────────
                                              // Send an edit_task_report to
                                              // persist the new time on the server.
                                              final kraDetails =
                                                  <Map<String, dynamic>>[];
                                              for (final kra in task.kras) {
                                                final kraMap =
                                                    _selections[kra.id];
                                                if (kraMap == null ||
                                                    kraMap.isEmpty)
                                                  continue;
                                                final kpis =
                                                    <Map<String, dynamic>>[];
                                                for (final entry
                                                    in kraMap.entries) {
                                                  kpis.add({
                                                    'kpi_id': entry.key,
                                                    'score_label_id':
                                                        entry.value.id,
                                                    'selected_score':
                                                        entry.value.score
                                                            .toInt(),
                                                  });
                                                }
                                                kraDetails.add({
                                                  'kra_id': kra.id,
                                                  'kpi_indicators': kpis,
                                                });
                                              }
                                              final vcon = <String, dynamic>{
                                                'kra_details': kraDetails,
                                                'start_time': [newStart],
                                                'close_time': [newEnd],
                                                'task_time_id': existingTimeId,
                                                if (newDesc.isNotEmpty)
                                                  'description': newDesc,
                                              };
                                              final response = await widget
                                                  .apiService
                                                  .callApi(
                                                    requestTag:
                                                        'edit_task_report',
                                                    vcon: vcon,
                                                    requireAuth: true,
                                                  );
                                              final respContent =
                                                  response['content']
                                                      as Map<String, dynamic>?;
                                              if (respContent != null &&
                                                  respContent['error'] ==
                                                      false) {
                                                final data =
                                                    respContent['data']
                                                        as Map<
                                                          String,
                                                          dynamic
                                                        >?;
                                                if (data != null &&
                                                    data['task_time_id'] !=
                                                        null &&
                                                    mounted) {
                                                  setState(() {
                                                    _submittedTaskTimeId =
                                                        data['task_time_id']
                                                            .toString();
                                                  });
                                                }
                                                // Always keep local time in sync.
                                                if (mounted) {
                                                  setState(() {
                                                    _instanceStartTime =
                                                        newStart;
                                                    _instanceEndTime = newEnd;
                                                  });
                                                }
                                                if (mounted) {
                                                  Navigator.pop(ctx);
                                                  _snack(
                                                    'Time & description updated',
                                                    success: true,
                                                  );
                                                  WidgetsBinding.instance
                                                      .addPostFrameCallback((
                                                        _,
                                                      ) {
                                                        if (mounted)
                                                          _loadTaskDetail();
                                                      });
                                                }
                                              } else {
                                                final msg =
                                                    respContent?['message']
                                                        as String? ??
                                                    'Update failed';
                                                _snack(msg, success: false);
                                                setBtn(() => isSaving = false);
                                              }
                                            } catch (e) {
                                              _snack(
                                                e.toString(),
                                                success: false,
                                              );
                                              setBtn(() => isSaving = false);
                                            }
                                          },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _accent,
                                    foregroundColor: _white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    elevation: 0,
                                  ),
                                  child:
                                      isSaving
                                          ? const SizedBox(
                                            height: 18,
                                            width: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                          : const Text(
                                            'Save Changes',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ), // SingleChildScrollView
                  ),
                ),
              );
            },
          ),
    );

    sHourCtrl.dispose();
    sMinCtrl.dispose();
    eHourCtrl.dispose();
    eMinCtrl.dispose();
    descCtrl.dispose();
  }

  void _showAdminCommentPopup(TaskDetail task) {
    HapticFeedback.lightImpact();
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder:
          (dCtx) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 32),
            child: Container(
              decoration: BoxDecoration(
                color: _white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.10),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: _accentSoft,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.admin_panel_settings_rounded,
                          size: 15,
                          color: _accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Admin Comment',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.pop(dCtx),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: _inkLight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _accentSoft.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _accent.withOpacity(0.18)),
                    ),
                    child: Text(
                      task.adminComment,
                      style: const TextStyle(
                        fontSize: 15,
                        color: _ink,
                        height: 1.5,
                      ),
                    ),
                  ),
                  if (task.adminCommentBy.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.person_outline_rounded,
                          size: 12,
                          color: _inkLight,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          task.adminCommentBy,
                          style: const TextStyle(
                            fontSize: 13,
                            color: _inkLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _hasMadeChanges);
      },
      child: Scaffold(
        backgroundColor: _surface,
        body: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              Expanded(
                child:
                    _isLoading
                        ? _buildShimmer()
                        : _errorMessage != null
                        ? _buildError()
                        : _buildContent(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _task?.taskName ?? 'Task Details',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (_task != null)
                  Text(
                    _task!.department.isNotEmpty
                        ? _task!.department
                        : 'SOP Task',
                    style: const TextStyle(fontSize: 13, color: _inkLight),
                  ),
              ],
            ),
          ),
          if (_task != null &&
              _task!.type != 'non_sop' &&
              !widget.isPastDate) ...[
            GestureDetector(
              onTap: () => _showEditTimeDescPopup(_task!),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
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
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.edit_calendar_rounded, size: 13, color: _white),
                    SizedBox(width: 5),
                    Text(
                      'Edit Time',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusBadge(TaskDetail task) {
    Color color;
    String label;
    IconData icon;

    switch (task.taskStatus) {
      case 'submitted_pending_approval':
        color = _warning;
        label = 'Pending';
        icon = Icons.hourglass_top_rounded;
        break;
      case 'completed':
        if (task.isApproved) {
          color = _success;
          label = 'Approved';
          icon = Icons.verified_rounded;
        } else {
          color = _warning;
          label = 'Pending';
          icon = Icons.hourglass_top_rounded;
        }
        break;
      default:
        color = _inkLighter;
        label = 'Not Started';
        icon = Icons.radio_button_unchecked_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ── State for custom-task inline edit form ──────────────────────────────
  final TextEditingController _customTaskNameCtrl = TextEditingController();
  final TextEditingController _customSubTaskCtrl = TextEditingController();
  final TextEditingController _customDeptCtrl = TextEditingController();
  final TextEditingController _customDescCtrl = TextEditingController();
  String _customTaskNameVal = ''; // mirrors controller for dropdown
  String _customSubTaskVal = ''; // mirrors controller for dropdown
  double _customCompletion = 100;
  // Time fields (12hr) for custom task
  int _ctStartHour = 9;
  int _ctStartMin = 1;
  bool _ctStartAm = true;
  int _ctEndHour = 10;
  int _ctEndMin = 1;
  bool _ctEndAm = true;
  bool _customFormInited = false;
  bool _customSaving = false;
  // Task list for dropdowns (fetched same as add task screen)
  List<Map<String, dynamic>> _ctTaskListData = [];
  bool _ctTaskListLoading = false;

  void _initCustomForm(TaskDetail task) {
    if (_customFormInited) return;
    _customFormInited = true;
    _customTaskNameCtrl.text = task.taskName;
    _customSubTaskCtrl.text = task.lineName;
    _customDeptCtrl.text = task.department;
    // tzDescription holds the employee's description (parsed from tz_description).
    // Fall back to remarks, then the static task description if both are empty.
    _customDescCtrl.text =
        task.tzDescription.isNotEmpty
            ? task.tzDescription
            : (task.remarks.isNotEmpty ? task.remarks : task.description);
    _customCompletion = task.completionPercentage.clamp(0, 100);
    _customTaskNameVal = task.taskName;
    _customSubTaskVal = task.lineName;

    // For a new instance, start with blank times (no inherited times).
    final s = _parseTime24(
      widget.isNewInstance ? null : (task.actualStart ?? task.scheduledStart),
    );
    final e = _parseTime24(
      widget.isNewInstance ? null : (task.actualEnd ?? task.scheduledEnd),
    );
    _ctStartHour = s['h']!;
    _ctStartMin = s['m']!;
    _ctStartAm = s['am']! == 1;
    _ctEndHour = e['h']!;
    _ctEndMin = e['m']!;
    _ctEndAm = e['am']! == 1;
  }

  Map<String, int> _parseTime24(String? t) {
    if (t == null || t.isEmpty) return {'h': 9, 'm': 0, 'am': 1};
    final clean = t.replaceAll(RegExp(r'[^0-9:]'), '');
    final parts = clean.split(':');
    int h = int.tryParse(parts[0]) ?? 9;
    int m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    final isAm = h < 12;
    int h12 = h % 12;
    if (h12 == 0) h12 = 12;
    return {'h': h12, 'm': m, 'am': isAm ? 1 : 0};
  }

  Future<void> _fetchCtTaskList() async {
    if (_ctTaskListLoading || _ctTaskListData.isNotEmpty) return;
    setState(() => _ctTaskListLoading = true);
    try {
      final res = await widget.apiService.callApi(
        requestTag: 'get_task',
        vcon: {'employee_id': widget.employeeId},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      final data = List<Map<String, dynamic>>.from(
        (content['data'] as List? ?? []).map((e) => e as Map<String, dynamic>),
      );
      if (mounted)
        setState(() {
          _ctTaskListData = data;
          _ctTaskListLoading = false;
        });
    } catch (_) {
      if (mounted) setState(() => _ctTaskListLoading = false);
    }
  }

  String _to24(int h12, int m, bool am) {
    int h = h12 % 12;
    if (!am) h += 12;
    return "${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}";
  }

  String _fmtTime(int h, int m, bool am) =>
      "$h:${m.toString().padLeft(2, '0')} ${am ? 'AM' : 'PM'}";

  Future<void> _submitCustomTask(TaskDetail task) async {
    final startStr = _to24(_ctStartHour, _ctStartMin, _ctStartAm);
    final endStr = _to24(_ctEndHour, _ctEndMin, _ctEndAm);
    final sM =
        (_ctStartAm ? (_ctStartHour % 12) : (_ctStartHour % 12 + 12)) * 60 +
        _ctStartMin;
    final eM =
        (_ctEndAm ? (_ctEndHour % 12) : (_ctEndHour % 12 + 12)) * 60 +
        _ctEndMin;
    if (eM <= sM) {
      _snack('End time must be after start time', success: false);
      return;
    }
    // Require that task name and sub task were selected from the dropdown,
    // not just free-typed — _customTaskNameVal / _customSubTaskVal are only
    // set via onSelected, so an empty value means no valid selection exists.
    if (_customTaskNameVal.isEmpty) {
      _snack('Please select a task from the dropdown', success: false);
      return;
    }
    if (_customSubTaskVal.isEmpty) {
      _snack('Please select a sub task from the dropdown', success: false);
      return;
    }

    final taskTimeId = _submittedTaskTimeId ?? task.taskTimeId;
    if (taskTimeId == null) {
      _snack('Task time ID missing', success: false);
      return;
    }

    setState(() => _customSaving = true);
    try {
      final resp = await widget.apiService.callApi(
        requestTag: 'edit_task_report',
        vcon: {
          'task_time_id': taskTimeId,
          'employee_id': widget.employeeId,
          'employee_name': widget.employeeName,
          'task_name': _customTaskNameVal,
          'department': _customSubTaskVal,
          'date': widget.completionDate,
          'start_time': [startStr],
          'close_time': [endStr],
          'description': _customDescCtrl.text.trim(),
          'completion_percentage': _customCompletion.toInt(),
          'kra_details': null,
        },
        requireAuth: true,
      );
      final c = resp['content'] as Map<String, dynamic>?;
      if (c != null && c['error'] == false) {
        if (mounted) {
          _snack('Task updated successfully', success: true);
          setState(() => _hasMadeChanges = true);
          Navigator.pop(context, true);
        }
      } else {
        _snack(c?['message'] as String? ?? 'Update failed', success: false);
      }
    } catch (e) {
      _snack(e.toString(), success: false);
    } finally {
      if (mounted) setState(() => _customSaving = false);
    }
  }

  /// Shows the drum-roller time picker (same UI as SOP Edit Time modal)
  Future<void> _showCustomTimePicker(TaskDetail task) async {
    final List<int> hours = List.generate(12, (i) => i + 1);
    final List<int> minutes = List.generate(60, (i) => i + 1);

    int sH = _ctStartHour, sM = _ctStartMin;
    bool sAm = _ctStartAm;
    int eH = _ctEndHour, eM = _ctEndMin;
    bool eAm = _ctEndAm;

    final sHCtrl = FixedExtentScrollController(
      initialItem: hours.indexOf(sH).clamp(0, 11),
    );
    final sMCtrl = FixedExtentScrollController(
      initialItem: (sM - 1).clamp(0, 59),
    );
    final eHCtrl = FixedExtentScrollController(
      initialItem: hours.indexOf(eH).clamp(0, 11),
    );
    final eMCtrl = FixedExtentScrollController(
      initialItem: (eM - 1).clamp(0, 59),
    );
    bool timeError = false;
    bool typeMode = false;
    String typeErrorMsg = '';
    // Init controllers with 24hr format
    final int _sH24init = sAm ? (sH % 12) : (sH % 12 + 12);
    final int _eH24init = eAm ? (eH % 12) : (eH % 12 + 12);
    final startTypeCtrl = TextEditingController(
      text:
          '${_sH24init.toString().padLeft(2, '0')}:${sM.toString().padLeft(2, '0')}',
    );
    final endTypeCtrl = TextEditingController(
      text:
          '${_eH24init.toString().padLeft(2, '0')}:${eM.toString().padLeft(2, '0')}',
    );

    // Parse typed time string → {h(1-12), m(0-59), am} or null on invalid
    // 24-hr only parser: accepts "HH:MM" or "HHMM" (0–23 : 0–59)
    Map<String, dynamic>? _parseTypedTime(String raw) {
      final s = raw.trim();
      final re = RegExp(r'^(\d{1,2}):?(\d{2})$');
      final match = re.firstMatch(s);
      if (match == null) return null;
      int h = int.tryParse(match.group(1)!) ?? -1;
      int mn = int.tryParse(match.group(2)!) ?? -1;
      if (h < 0 || h > 23 || mn < 0 || mn > 59) return null;
      final bool am = h < 12;
      int h12 = h % 12;
      if (h12 == 0) h12 = 12;
      return {'h': h12, 'm': mn == 0 ? 1 : mn, 'am': am};
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      enableDrag: false,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setSt) {
              Widget drum({
                required List<String> items,
                required FixedExtentScrollController ctrl,
                required void Function(int) onChanged,
              }) {
                return SizedBox(
                  height: 140,
                  child: Stack(
                    children: [
                      Positioned(
                        top: 48,
                        left: 0,
                        right: 0,
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            color: _accent.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _accent.withOpacity(0.25),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 44,
                        child: IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [_white, _white.withOpacity(0)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        height: 44,
                        child: IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [_white, _white.withOpacity(0)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      ListWheelScrollView.useDelegate(
                        controller: ctrl,
                        itemExtent: 44,
                        diameterRatio: 2.0,
                        perspective: 0.003,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: onChanged,
                        childDelegate: ListWheelChildBuilderDelegate(
                          childCount: items.length,
                          builder:
                              (c2, i) => Center(
                                child: Text(
                                  items[i],
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                              ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              Widget amPm({
                required bool isAm,
                required void Function(bool) onChange,
                bool err = false,
              }) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children:
                      ['AM', 'PM'].map((p) {
                        final chosen = (p == 'AM') == isAm;
                        return GestureDetector(
                          onTap: () => setSt(() => onChange(p == 'AM')),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  chosen ? (err ? _danger : _accent) : _surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    chosen
                                        ? (err ? _danger : _accent)
                                        : (err
                                            ? _danger.withOpacity(0.4)
                                            : _border),
                              ),
                            ),
                            child: Text(
                              p,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color:
                                    chosen
                                        ? _white
                                        : (err ? _danger : _inkLight),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                );
              }

              Widget timeCol({
                required String label,
                required int h,
                required int m,
                required bool am,
                required FixedExtentScrollController hCtrl,
                required FixedExtentScrollController mCtrl,
                required void Function(int) onH,
                required void Function(int) onM,
                required void Function(bool) onAm,
                bool err = false,
              }) {
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 6,
                  ),
                  decoration: BoxDecoration(
                    color: err ? _danger.withOpacity(0.05) : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color:
                          err ? _danger.withOpacity(0.4) : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: err ? _danger : _inkLight,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      amPm(isAm: am, onChange: onAm, err: err),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Expanded(
                            child: drum(
                              items: List.generate(12, (i) => '${i + 1}'),
                              ctrl: hCtrl,
                              onChanged: onH,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              ':',
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: err ? _danger : _ink,
                              ),
                            ),
                          ),
                          Expanded(
                            child: drum(
                              items: List.generate(
                                60,
                                (i) => (i + 1).toString().padLeft(2, '0'),
                              ),
                              ctrl: mCtrl,
                              onChanged: onM,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }

              return AnimatedPadding(
                duration: const Duration(milliseconds: 150),
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.88,
                  ),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: _white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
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
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: _accentSoft,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: const Icon(
                                  Icons.edit_calendar_rounded,
                                  size: 16,
                                  color: _accent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Edit Time',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => Navigator.pop(ctx),
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: _surface,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(color: _border),
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: _inkLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // ── Scroll / Type toggle ──────────────────────────
                          Container(
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _border),
                            ),
                            padding: const EdgeInsets.all(3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap:
                                        () => setSt(() {
                                          typeMode = false;
                                          timeError = false;
                                          typeErrorMsg = '';
                                        }),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 150,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            !typeMode
                                                ? _white
                                                : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                        boxShadow:
                                            !typeMode
                                                ? [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withOpacity(0.07),
                                                    blurRadius: 4,
                                                  ),
                                                ]
                                                : [],
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.tune_rounded,
                                            size: 14,
                                            color:
                                                !typeMode ? _accent : _inkLight,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Scroll',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  !typeMode
                                                      ? _accent
                                                      : _inkLight,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap:
                                        () => setSt(() {
                                          typeMode = true;
                                          timeError = false;
                                          typeErrorMsg = '';
                                          // pre-fill as 24hr
                                          final sH24 =
                                              sAm ? (sH % 12) : (sH % 12 + 12);
                                          final eH24 =
                                              eAm ? (eH % 12) : (eH % 12 + 12);
                                          startTypeCtrl.text =
                                              '${sH24.toString().padLeft(2, '0')}:${sM.toString().padLeft(2, '0')}';
                                          endTypeCtrl.text =
                                              '${eH24.toString().padLeft(2, '0')}:${eM.toString().padLeft(2, '0')}';
                                        }),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 150,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            typeMode
                                                ? _white
                                                : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                        boxShadow:
                                            typeMode
                                                ? [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withOpacity(0.07),
                                                    blurRadius: 4,
                                                  ),
                                                ]
                                                : [],
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.keyboard_alt_outlined,
                                            size: 14,
                                            color:
                                                typeMode ? _accent : _inkLight,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Type',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  typeMode
                                                      ? _accent
                                                      : _inkLight,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          // ── Content: scroll drums OR text fields ──────────
                          if (!typeMode) ...[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: timeCol(
                                    label: 'START TIME',
                                    h: sH,
                                    m: sM,
                                    am: sAm,
                                    hCtrl: sHCtrl,
                                    mCtrl: sMCtrl,
                                    onH:
                                        (i) => setSt(() {
                                          sH = hours[i];
                                          timeError = false;
                                        }),
                                    onM:
                                        (i) => setSt(() {
                                          sM = minutes[i];
                                          timeError = false;
                                        }),
                                    onAm:
                                        (v) => setSt(() {
                                          sAm = v;
                                          timeError = false;
                                        }),
                                    err: timeError,
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 220,
                                  color: _border,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                Expanded(
                                  child: timeCol(
                                    label: 'END TIME',
                                    h: eH,
                                    m: eM,
                                    am: eAm,
                                    hCtrl: eHCtrl,
                                    mCtrl: eMCtrl,
                                    onH:
                                        (i) => setSt(() {
                                          eH = hours[i];
                                          timeError = false;
                                        }),
                                    onM:
                                        (i) => setSt(() {
                                          eM = minutes[i];
                                          timeError = false;
                                        }),
                                    onAm:
                                        (v) => setSt(() {
                                          eAm = v;
                                          timeError = false;
                                        }),
                                    err: timeError,
                                  ),
                                ),
                              ],
                            ),
                          ] else ...[
                            // ── Type Mode: two text fields ─────────────────
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Start Time',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _inkLight,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: startTypeCtrl,
                                  keyboardType: TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged:
                                      (_) => setSt(() {
                                        typeErrorMsg = '';
                                        timeError = false;
                                      }),
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 09:30 or 9:30',
                                    hintStyle: TextStyle(
                                      color: _inkLight.withOpacity(0.5),
                                      fontSize: 14,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.access_time_rounded,
                                      size: 18,
                                      color: _accent,
                                    ),
                                    filled: true,
                                    fillColor: _white,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 13,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: _accent,
                                        width: 1.5,
                                      ),
                                    ),
                                    errorBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: _danger,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'End Time',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _inkLight,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: endTypeCtrl,
                                  keyboardType: TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged:
                                      (_) => setSt(() {
                                        typeErrorMsg = '';
                                        timeError = false;
                                      }),
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 10:30 or 15:30',
                                    hintStyle: TextStyle(
                                      color: _inkLight.withOpacity(0.5),
                                      fontSize: 14,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.access_time_rounded,
                                      size: 18,
                                      color: _accent,
                                    ),
                                    filled: true,
                                    fillColor: _white,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 13,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: _accent,
                                        width: 1.5,
                                      ),
                                    ),
                                    errorBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: _danger,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '24-hour format only  ·  e.g. 09:30 · 14:00 · 9:05 (range 00:00 – 23:59)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _inkLight.withOpacity(0.7),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (typeErrorMsg.isNotEmpty || timeError) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: _danger.withOpacity(0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _danger.withOpacity(0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    size: 15,
                                    color: _danger,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      typeErrorMsg.isNotEmpty
                                          ? typeErrorMsg
                                          : 'End time must be after start time',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: _danger,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: () {
                                if (typeMode) {
                                  final sp = _parseTypedTime(
                                    startTypeCtrl.text,
                                  );
                                  final ep = _parseTypedTime(endTypeCtrl.text);
                                  if (sp == null) {
                                    setSt(
                                      () =>
                                          typeErrorMsg =
                                              'Invalid start time. Use 24-hr format like 09:30 or 14:00',
                                    );
                                    return;
                                  }
                                  if (ep == null) {
                                    setSt(
                                      () =>
                                          typeErrorMsg =
                                              'Invalid end time. Use 24-hr format like 10:30 or 15:00',
                                    );
                                    return;
                                  }
                                  sH = sp['h'];
                                  sM = sp['m'] == 0 ? 1 : sp['m'];
                                  sAm = sp['am'];
                                  eH = ep['h'];
                                  eM = ep['m'] == 0 ? 1 : ep['m'];
                                  eAm = ep['am'];
                                }
                                final sm2 =
                                    (sAm ? (sH % 12) : (sH % 12 + 12)) * 60 +
                                    sM;
                                final em2 =
                                    (eAm ? (eH % 12) : (eH % 12 + 12)) * 60 +
                                    eM;
                                if (em2 <= sm2) {
                                  setSt(() {
                                    timeError = true;
                                    typeErrorMsg = '';
                                  });
                                  return;
                                }
                                setState(() {
                                  _ctStartHour = sH;
                                  _ctStartMin = sM;
                                  _ctStartAm = sAm;
                                  _ctEndHour = eH;
                                  _ctEndMin = eM;
                                  _ctEndAm = eAm;
                                });
                                Navigator.pop(ctx);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _accent,
                                foregroundColor: _white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                elevation: 0,
                              ),
                              child: const Text(
                                'Confirm',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
    );
    startTypeCtrl.dispose();
    endTypeCtrl.dispose();
  }

  Widget _buildCustomTaskForm(TaskDetail task) {
    _initCustomForm(task);
    final canEdit = !widget.isPastDate;
    return Column(
      children: [
        // ── Past-date read-only banner ────────────────────────────────────────
        if (!canEdit)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              border: Border(
                bottom: BorderSide(
                  color: const Color(0xFFF59E0B).withOpacity(0.3),
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.lock_outline_rounded,
                    size: 14,
                    color: Color(0xFFF59E0B),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Past date — all fields are read-only',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Task Name (dropdown style) ────────────────────────────────────
                _ctLabel('Task Name'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: canEdit ? _white : _surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child:
                      canEdit
                          ? Autocomplete<String>(
                            initialValue: TextEditingValue(
                              text: _customTaskNameVal,
                            ),
                            optionsBuilder: (textEditingValue) {
                              final query =
                                  textEditingValue.text.trim().toLowerCase();
                              final names =
                                  _ctTaskListData
                                      .map(
                                        (t) => t['task_name'] as String? ?? '',
                                      )
                                      .where((s) => s.isNotEmpty)
                                      .toSet()
                                      .toList();
                              if (query.isEmpty) return names;
                              return names.where(
                                (s) => s.toLowerCase().contains(query),
                              );
                            },
                            fieldViewBuilder: (ctx2, ctrl2, fn, onSubmitted) {
                              // Clear selection when user edits text away from
                              // the previously selected dropdown value.
                              ctrl2.addListener(() {
                                if (_customTaskNameVal.isNotEmpty &&
                                    ctrl2.text != _customTaskNameVal) {
                                  setState(() {
                                    _customTaskNameVal = '';
                                    _customSubTaskVal = '';
                                    _customSubTaskCtrl.text = '';
                                  });
                                }
                              });
                              return TextField(
                                controller: ctrl2,
                                focusNode: fn,
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: _ink,
                                  fontWeight: FontWeight.w600,
                                ),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  hintText: '-- Search or select task --',
                                  hintStyle: TextStyle(
                                    color: _inkLighter,
                                    fontSize: 15,
                                  ),
                                  suffixIcon: Icon(
                                    Icons.search_rounded,
                                    color: _inkLight,
                                    size: 18,
                                  ),
                                ),
                              );
                            },
                            optionsViewBuilder: (ctx2, onSelected, options) {
                              return Align(
                                alignment: Alignment.topLeft,
                                child: Material(
                                  color: Colors.transparent,
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      maxHeight: 200,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: _border),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.08),
                                          blurRadius: 12,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: ListView(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                      shrinkWrap: true,
                                      children:
                                          options.map((item) {
                                            return InkWell(
                                              onTap: () => onSelected(item),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                      vertical: 10,
                                                    ),
                                                child: Text(
                                                  item,
                                                  style: const TextStyle(
                                                    fontSize: 15,
                                                    color: _ink,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                    ),
                                  ),
                                ),
                              );
                            },
                            onSelected:
                                (val) => setState(() {
                                  _customTaskNameVal = val;
                                  _customTaskNameCtrl.text = val;
                                  _customSubTaskVal = '';
                                  _customSubTaskCtrl.text = '';
                                }),
                          )
                          : Padding(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            child: SizedBox(
                              width: double.infinity,
                              child: Text(
                                _customTaskNameVal.isEmpty
                                    ? '\u2014'
                                    : _customTaskNameVal,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: _ink,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                ),
                const SizedBox(height: 16),

                // ── Sub Task Name (dropdown style) ───────────────────────────────
                _ctLabel('Sub Task'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: canEdit ? _white : _surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: () {
                    // get subtasks for selected task
                    final selectedTaskObj = _ctTaskListData.firstWhere(
                      (t) => t['task_name'] == _customTaskNameVal,
                      orElse: () => {},
                    );
                    final subtasks = List<Map<String, dynamic>>.from(
                      (selectedTaskObj['subtasks'] as List? ?? []).map(
                        (e) => e as Map<String, dynamic>,
                      ),
                    );
                    final subtaskNames =
                        subtasks
                            .map((s) => s['subtask_name'] as String? ?? '')
                            .where((s) => s.isNotEmpty)
                            .toList();
                    return canEdit
                        ? Autocomplete<String>(
                          key: ValueKey('subtask_$_customTaskNameVal'),
                          initialValue: TextEditingValue(
                            text: _customSubTaskVal,
                          ),
                          optionsBuilder: (textEditingValue) {
                            final query =
                                textEditingValue.text.trim().toLowerCase();
                            if (query.isEmpty) return subtaskNames;
                            return subtaskNames.where(
                              (s) => s.toLowerCase().contains(query),
                            );
                          },
                          fieldViewBuilder: (ctx2, ctrl2, fn, onSubmitted) {
                            // Clear selection when user edits text away from
                            // the previously selected dropdown value.
                            ctrl2.addListener(() {
                              if (_customSubTaskVal.isNotEmpty &&
                                  ctrl2.text != _customSubTaskVal) {
                                setState(() {
                                  _customSubTaskVal = '';
                                  _customSubTaskCtrl.text = '';
                                });
                              }
                            });
                            return TextField(
                              controller: ctrl2,
                              focusNode: fn,
                              enabled: _customTaskNameVal.isNotEmpty,
                              style: const TextStyle(
                                fontSize: 15,
                                color: _ink,
                                fontWeight: FontWeight.w600,
                              ),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                hintText:
                                    _customTaskNameVal.isEmpty
                                        ? '-- Select Task First --'
                                        : '-- Search or select sub task --',
                                hintStyle: const TextStyle(
                                  color: _inkLighter,
                                  fontSize: 15,
                                ),
                                suffixIcon:
                                    _customTaskNameVal.isNotEmpty
                                        ? const Icon(
                                          Icons.search_rounded,
                                          color: _inkLight,
                                          size: 18,
                                        )
                                        : null,
                              ),
                            );
                          },
                          optionsViewBuilder: (ctx2, onSelected, options) {
                            return Align(
                              alignment: Alignment.topLeft,
                              child: Material(
                                color: Colors.transparent,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    maxHeight: 200,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: _border),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.08),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: ListView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    shrinkWrap: true,
                                    children:
                                        options.map((item) {
                                          return InkWell(
                                            onTap: () => onSelected(item),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 10,
                                                  ),
                                              child: Text(
                                                item,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  color: _ink,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                  ),
                                ),
                              ),
                            );
                          },
                          onSelected:
                              (val) => setState(() {
                                _customSubTaskVal = val;
                                _customSubTaskCtrl.text = val;
                              }),
                        )
                        : Padding(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          child: SizedBox(
                            width: double.infinity,
                            child: Text(
                              _customSubTaskVal.isEmpty
                                  ? '\u2014'
                                  : _customSubTaskVal,
                              style: const TextStyle(
                                fontSize: 16,
                                color: _ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        );
                  }(),
                ),
                const SizedBox(height: 16),

                // ── Start Time + End Time (side by side tiles) ───────────────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _ctLabel('Start Time'),
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap:
                                canEdit
                                    ? () => _showCustomTimePicker(task)
                                    : null,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: canEdit ? _white : _surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _border),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.access_time_rounded,
                                    size: 16,
                                    color: _accent,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _fmtTime(
                                        _ctStartHour,
                                        _ctStartMin,
                                        _ctStartAm,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: _ink,
                                      ),
                                    ),
                                  ),
                                  if (canEdit)
                                    const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 18,
                                      color: _inkLight,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _ctLabel('End Time'),
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap:
                                canEdit
                                    ? () => _showCustomTimePicker(task)
                                    : null,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: canEdit ? _white : _surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _border),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.access_time_rounded,
                                    size: 16,
                                    color: _accent,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _fmtTime(_ctEndHour, _ctEndMin, _ctEndAm),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: _ink,
                                      ),
                                    ),
                                  ),
                                  if (canEdit)
                                    const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 18,
                                      color: _inkLight,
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
                const SizedBox(height: 16),

                // ── Description ─────────────────────────────────────────────────
                _ctLabel('Description'),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: canEdit ? _white : _surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: TextField(
                    controller: _customDescCtrl,
                    enabled: canEdit,
                    maxLines: 4,
                    style: const TextStyle(fontSize: 16, color: _ink),
                    onChanged:
                        canEdit
                            ? (val) {
                              if (val.trim().isNotEmpty &&
                                  RegExp(r'^\d+$').hasMatch(val.trim())) {
                                final prev = _customDescCtrl.text.substring(
                                  0,
                                  (_customDescCtrl.text.length - 1).clamp(
                                    0,
                                    _customDescCtrl.text.length,
                                  ),
                                );
                                _customDescCtrl.value = TextEditingValue(
                                  text: prev,
                                  selection: TextSelection.collapsed(
                                    offset: prev.length,
                                  ),
                                );
                              }
                            }
                            : null,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.all(14),
                      hintText: 'Enter description...',
                      hintStyle: TextStyle(color: _inkLighter),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── Completion % ────────────────────────────────────────────────
                Row(
                  children: [
                    _ctLabel('Completion'),
                    const Spacer(),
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
                        '${_customCompletion.toInt()}%',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                  decoration: BoxDecoration(
                    color: canEdit ? _white : _surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: _accent,
                      thumbColor: _accent,
                      inactiveTrackColor: _border,
                      overlayColor: _accent.withOpacity(0.1),
                      trackHeight: 4,
                    ),
                    child: Slider(
                      value: _customCompletion,
                      min: 0,
                      max: 100,
                      divisions: 20,
                      onChanged:
                          canEdit
                              ? (v) => setState(() => _customCompletion = v)
                              : null,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
        // ── Save bar ─────────────────────────────────────────────────────────
        if (canEdit)
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            decoration: BoxDecoration(
              color: _white,
              border: Border(top: BorderSide(color: _border)),
            ),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _customSaving ? null : () => _submitCustomTask(task),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: _white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child:
                    _customSaving
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : const Text(
                          'Update Task',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _ctLabel(String t) => Text(
    t,
    style: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: _inkLight,
      letterSpacing: 0.3,
    ),
  );

  Widget _buildContent() {
    final task = _task!;

    return Column(
      children: [
        if (task.kras.isNotEmpty) ...[
          _buildKraTabRow(task),
          Expanded(child: _buildActiveKra(task)),
          _buildSaveBar(task),
        ] else
          // Custom / non-SOP task — inline edit form
          Expanded(child: _buildCustomTaskForm(task)),
      ],
    );
  }

  Widget _buildKraTabRow(TaskDetail task) {
    return Container(
      height: 48,
      color: _white,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: task.kras.length,
        itemBuilder: (_, i) {
          final kra = task.kras[i];
          final done = _kraComplete(kra);
          final active = _activeKraIndex == i;
          return GestureDetector(
            onTap: () => setState(() => _activeKraIndex = i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color:
                    active
                        ? _accent
                        : done
                        ? _success
                        : _white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color:
                      active
                          ? _accent
                          : done
                          ? _success
                          : _border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (done) ...[
                    const Icon(Icons.check_rounded, size: 12, color: _white),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    'KRA ${i + 1}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: active || done ? _white : _inkLight,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildActiveKra(TaskDetail task) {
    if (task.kras.isEmpty) return const SizedBox();
    final kra = task.kras[_activeKraIndex];

    // KRA header widget — reused as pinned sliver
    final kraHeader = Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      color: _surface,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [_accent.withOpacity(0.08), _accentSoft.withOpacity(0.5)],
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _accent.withOpacity(0.2)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _accent.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.list_alt_rounded,
                size: 16,
                color: _accent,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    kra.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                      height: 1.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (kra.department.isNotEmpty)
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            kra.department,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _inkLight,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.isPastDate &&
                            (task.adminComment.isNotEmpty)) ...[
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: () => _showAdminCommentPopup(task),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: _accent.withOpacity(0.12),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.info_outline_rounded,
                                size: 13,
                                color: _accent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // KPI done counter
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color:
                    _kraComplete(kra)
                        ? _success.withOpacity(0.12)
                        : _accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${(_selections[kra.id]?.length ?? 0)} / ${kra.kpis.length}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _kraComplete(kra) ? _success : _accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return _KraHeaderScaffold(
      key: ValueKey('kra_scaffold_$_activeKraIndex'),
      header: kraHeader,
      body: SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (_, i) => _buildKpiCard(kra, kra.kpis[i]),
            childCount: kra.kpis.length,
          ),
        ),
      ),
    );
  }

  Widget _buildKpiCard(Kra kra, Kpi kpi) {
    final selected = _selections[kra.id]?[kpi.id];

    // ── Score label IDs from API ──────────────────────────────────────────────
    // Employee's submitted choice (self-reported)
    final employeeLabelId = _task?.submittedScoreLabelIds[kra.id]?[kpi.id];
    // Admin's approved choice
    final adminLabelId = _task?.approvedScoreLabelIds[kra.id]?[kpi.id];
    final hasApprovedData = _task?.isApproved == true && adminLabelId != null;

    // ── Hidden label detection ────────────────────────────────────────────────
    // Same filter used in the score label list below
    bool Function(ScoreLabel) isHiddenLabel = (sl) {
      final upper = sl.label.trim().toUpperCase();
      return upper == 'RD' ||
          upper == 'ING' ||
          upper == 'IND' ||
          upper.contains('INTENTIONAL NEGLIGENCE') ||
          upper.contains('REPORT DISCRIMINATION');
    };

    // Find admin's chosen ScoreLabel object (may be hidden from the list)
    ScoreLabel? adminChosenLabel;
    if (adminLabelId != null) {
      for (final sl in kpi.scoreLabels) {
        if (sl.id == adminLabelId) {
          adminChosenLabel = sl;
          break;
        }
      }
    }

    // Warning: admin picked a label that is currently hidden from the employee
    final adminPickedHiddenLabel =
        hasApprovedData &&
        adminChosenLabel != null &&
        isHiddenLabel(adminChosenLabel);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected != null ? _success.withOpacity(0.35) : _border,
          width: selected != null ? 1.5 : 1,
        ),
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
          // KPI header
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: selected != null ? _success.withOpacity(0.06) : _surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selected != null
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 16,
                  color: selected != null ? _success : _inkLighter,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    kpi.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ),
                // ⚠️ Warning: admin's approved label is hidden from this list
                if (adminPickedHiddenLabel) ...[
                  const SizedBox(width: 6),
                  Tooltip(
                    message:
                        'Admin approved a score label not shown in this list',
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: _warning.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _warning.withOpacity(0.35)),
                      ),
                      child: const Icon(
                        Icons.warning_amber_rounded,
                        size: 13,
                        color: _warning,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Score labels
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              children:
                  kpi.scoreLabels
                      .where((sl) {
                        final upper = sl.label.trim().toUpperCase();
                        // Hide: RD, ING, IND, and full-string variants
                        return upper != 'RD' &&
                            upper != 'ING' &&
                            upper != 'IND' &&
                            !upper.contains('INTENTIONAL NEGLIGENCE') &&
                            !upper.contains('REPORT DISCRIMINATION');
                      })
                      .map((sl) {
                        final isSelected = selected?.id == sl.id;

                        // Employee's submitted label (blue highlight)
                        final isEmployeeChosen =
                            hasApprovedData && sl.id == employeeLabelId;
                        // Admin's approved label (green highlight)
                        final isAdminChosen =
                            hasApprovedData && sl.id == adminLabelId;
                        // Admin picked a different label from the employee
                        final isAdminOverride =
                            isAdminChosen &&
                            employeeLabelId != null &&
                            adminLabelId != employeeLabelId;

                        // Determine background and border
                        Color bgColor;
                        Color borderColor;
                        double borderWidth;

                        if (isAdminChosen) {
                          bgColor = _success.withOpacity(0.10);
                          borderColor = _success.withOpacity(0.55);
                          borderWidth = 1.5;
                        } else if (isEmployeeChosen) {
                          bgColor = _accent.withOpacity(0.07);
                          borderColor = _accent.withOpacity(0.45);
                          borderWidth = 1.5;
                        } else if (isSelected && !hasApprovedData) {
                          bgColor = _success.withOpacity(0.10);
                          borderColor = _success.withOpacity(0.4);
                          borderWidth = 1.5;
                        } else {
                          bgColor = _surface;
                          borderColor = _border;
                          borderWidth = 1.0;
                        }

                        return GestureDetector(
                          onTap:
                              _canEdit
                                  ? () => _instantSaveLabel(kra, kpi, sl)
                                  : null,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: bgColor,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: borderColor,
                                width: borderWidth,
                              ),
                            ),
                            child: Row(
                              children: [
                                // Radio / check circle
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color:
                                        isAdminChosen
                                            ? _success
                                            : (isEmployeeChosen
                                                ? _accent
                                                : (isSelected &&
                                                        !hasApprovedData
                                                    ? _success
                                                    : _white)),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color:
                                          isAdminChosen
                                              ? _success
                                              : (isEmployeeChosen
                                                  ? _accent
                                                  : (isSelected &&
                                                          !hasApprovedData
                                                      ? _success
                                                      : _inkLighter)),
                                    ),
                                  ),
                                  child:
                                      (isAdminChosen ||
                                              isEmployeeChosen ||
                                              (isSelected && !hasApprovedData))
                                          ? const Icon(
                                            Icons.check_rounded,
                                            size: 12,
                                            color: Colors.white,
                                          )
                                          : null,
                                ),
                                const SizedBox(width: 10),

                                // Label text
                                Expanded(
                                  child: Text(
                                    sl.label,
                                    style: TextStyle(
                                      fontSize: 14,
                                      color:
                                          isAdminChosen
                                              ? _success
                                              : (isEmployeeChosen
                                                  ? _accent
                                                  : (isSelected &&
                                                          !hasApprovedData
                                                      ? _success
                                                      : _ink)),
                                      fontWeight:
                                          (isAdminChosen ||
                                                  isEmployeeChosen ||
                                                  (isSelected &&
                                                      !hasApprovedData))
                                              ? FontWeight.w600
                                              : FontWeight.normal,
                                    ),
                                  ),
                                ),

                                // Right-side indicator icons
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // 👤 Employee icon
                                    if (isEmployeeChosen)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: Tooltip(
                                          message: 'Employee submitted',
                                          child: Container(
                                            padding: const EdgeInsets.all(3),
                                            decoration: BoxDecoration(
                                              color: _accent.withOpacity(0.12),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: const Icon(
                                              Icons.person_rounded,
                                              size: 11,
                                              color: _accent,
                                            ),
                                          ),
                                        ),
                                      ),
                                    // ✅ Admin icon
                                    if (isAdminChosen)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: Tooltip(
                                          message:
                                              isAdminOverride
                                                  ? 'Admin overrode employee choice'
                                                  : 'Admin approved',
                                          child: Container(
                                            padding: const EdgeInsets.all(3),
                                            decoration: BoxDecoration(
                                              color:
                                                  isAdminOverride
                                                      ? _warning.withOpacity(
                                                        0.12,
                                                      )
                                                      : _success.withOpacity(
                                                        0.12,
                                                      ),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: Icon(
                                              isAdminOverride
                                                  ? Icons.swap_horiz_rounded
                                                  : Icons.verified_rounded,
                                              size: 11,
                                              color:
                                                  isAdminOverride
                                                      ? _warning
                                                      : _success,
                                            ),
                                          ),
                                        ),
                                      ),
                                    // ⏳ Saving spinner
                                    if (isSelected &&
                                        (_savingLabel['${kra.id}_${kpi.id}'] ==
                                            true))
                                      const Padding(
                                        padding: EdgeInsets.only(left: 4),
                                        child: SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 1.5,
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                  _success,
                                                ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      })
                      .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveBar(TaskDetail task) {
    // View-only: show close + optional edit button
    if (!_canEdit) {
      // For new instances, only consider the current-session submission.
      // task.taskTimeId comes from the parent task's API data — it must
      // not be treated as "this instance has been submitted".
      final hasSubmitted =
          _submittedTaskTimeId != null ||
          (!widget.isNewInstance && task.taskTimeId != null);
      final canEditTask =
          !widget.isPastDate &&
          hasSubmitted &&
          (task.actionRequired == 'edit_task' ||
              task.actionRequired == 'start_task' ||
              task.isCompleted);

      return Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        decoration: BoxDecoration(
          color: _white,
          border: Border(top: BorderSide(color: _border)),
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text(
                  'Close',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _inkLight,
                  side: BorderSide(color: _border),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            if (canEditTask) ...[
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    setState(() => _isEditMode = true);
                  },
                  icon: const Icon(Icons.edit_rounded, size: 14),
                  label: const Text(
                    'Edit',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: _white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final done = _doneKpis >= _totalKpis;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      decoration: BoxDecoration(
        color: _white,
        border: Border(top: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          // Prev KRA
          if (_activeKraIndex > 0) ...[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _activeKraIndex--),
                icon: const Icon(Icons.arrow_back_ios_rounded, size: 14),
                label: const Text('Prev'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _inkLight,
                  side: BorderSide(color: _border),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          // Next KRA or Submit
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed:
                  _isSubmitting
                      ? null
                      : () {
                        if (_activeKraIndex < task.kras.length - 1) {
                          setState(() => _activeKraIndex++);
                        } else {
                          _submit();
                        }
                      },
              style: ElevatedButton.styleFrom(
                backgroundColor: done ? _success : _accent,
                foregroundColor: _white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child:
                  _isSubmitting
                      ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                      : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _activeKraIndex < task.kras.length - 1
                                ? Icons.arrow_forward_ios_rounded
                                : Icons.save_rounded,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _activeKraIndex < task.kras.length - 1
                                ? 'Next KRA'
                                : (_isEditMode ? 'Update Task' : 'Submit Task'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: 4,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                color: _danger,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: _inkLight),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _loadTaskDetail,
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
                child: const Text(
                  'Try Again',
                  style: TextStyle(
                    color: _white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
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
// ADD TASK SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class AddTaskScreen extends StatefulWidget {
  final String employeeId;
  final String employeeName;
  final String completionDate;
  final ApiService apiService;

  const AddTaskScreen({
    super.key,
    required this.employeeId,
    required this.employeeName,
    required this.completionDate,
    required this.apiService,
  });

  @override
  State<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends State<AddTaskScreen> {
  // ── Design tokens ─────────────────────────────────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);

  // ── Data state ────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _taskListData = [];
  bool _isLoadingTasks = true;

  // Selected task / subtask
  Map<String, dynamic>? _selectedTask; // full task object
  String? _selectedSubTask; // subtask_name

  // Time pickers  (start & close)
  int _startHour = 9; // 1–12
  int _startMinute = 1; // 1–60
  bool _startIsAm = true;

  int _closeHour = 10;
  int _closeMinute = 1;
  bool _closeIsAm = true;

  final TextEditingController _descCtrl = TextEditingController();
  double _completion = 100;
  bool _isSubmitting = false;

  // ── Init ──────────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _fetchTaskList();
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  // ── API: load task list ───────────────────────────────────────────────────
  Future<void> _fetchTaskList() async {
    try {
      final res = await widget.apiService.callApi(
        requestTag: 'get_task',
        vcon: {'employee_id': widget.employeeId},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      final data = List<Map<String, dynamic>>.from(
        (content['data'] as List? ?? []).map((e) => e as Map<String, dynamic>),
      );
      if (mounted)
        setState(() {
          _taskListData = data;
          _isLoadingTasks = false;
        });
    } catch (_) {
      if (mounted) setState(() => _isLoadingTasks = false);
    }
  }

  // ── Time helpers ──────────────────────────────────────────────────────────
  // Converts 12-hr picker values → "HH:MM" 24hr string for API
  String _to24hr(int hour, int minute, bool isAm) {
    int h = hour % 12;
    if (!isAm) h += 12;
    return '${h.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  // Display label for the time picker button
  String _timeLabel(int hour, int minute, bool isAm) {
    final m = minute.toString().padLeft(2, '0');
    return '$hour:$m ${isAm ? 'AM' : 'PM'}';
  }

  // ── Snack ─────────────────────────────────────────────────────────────────
  void _snack(String msg, {bool success = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: success ? _success : _danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ── Submit ────────────────────────────────────────────────────────────────
  Future<void> _submit() async {
    // Guard: selection must come from the dropdown, not free-typed text.
    if (_selectedTask == null ||
        (_selectedTask!['task_name'] as String? ?? '').isEmpty) {
      _snack('Please select a task from the dropdown', success: false);
      return;
    }
    if (_selectedSubTask == null || _selectedSubTask!.isEmpty) {
      _snack('Please select a sub task from the dropdown', success: false);
      return;
    }
    if (_descCtrl.text.trim().isEmpty) {
      _snack('Please enter description', success: false);
      return;
    }

    final startTime = _to24hr(_startHour, _startMinute, _startIsAm);
    final closeTime = _to24hr(_closeHour, _closeMinute, _closeIsAm);

    // Time validation: end must be after start
    final startMins =
        (_startIsAm ? (_startHour % 12) : (_startHour % 12 + 12)) * 60 +
        _startMinute;
    final endMins =
        (_closeIsAm ? (_closeHour % 12) : (_closeHour % 12 + 12)) * 60 +
        _closeMinute;
    if (endMins <= startMins) {
      _snack('End time must be after start time', success: false);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await widget.apiService.callApi(
        requestTag: 'add_task_report',
        vcon: {
          'employee_id': widget.employeeId,
          'employee_name': widget.employeeName,
          'task_name': _selectedTask!['task_name'],
          'department': _selectedSubTask,
          'date': widget.completionDate,
          'start_time': [startTime],
          'close_time': [closeTime],
          'description': _descCtrl.text.trim(),
          'completion_percentage': _completion.toInt(),
          'kra_details': null,
        },
        requireAuth: true,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack(e.toString(), success: false);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // ── Time picker bottom sheet — drum-roller (same as edit custom task) ────
  Future<void> _pickTime({required bool isStart}) async {
    final List<int> hours = List.generate(12, (i) => i + 1);
    final List<int> minutes = List.generate(60, (i) => i + 1);

    int sH = _startHour, sM = _startMinute;
    bool sAm = _startIsAm;
    int eH = _closeHour, eM = _closeMinute;
    bool eAm = _closeIsAm;

    final sHCtrl = FixedExtentScrollController(
      initialItem: hours.indexOf(sH).clamp(0, 11),
    );
    final sMCtrl = FixedExtentScrollController(
      initialItem: (sM - 1).clamp(0, 59),
    );
    final eHCtrl = FixedExtentScrollController(
      initialItem: hours.indexOf(eH).clamp(0, 11),
    );
    final eMCtrl = FixedExtentScrollController(
      initialItem: (eM - 1).clamp(0, 59),
    );
    bool timeError = false;
    bool typeMode = false;
    String typeErrorMsg = '';
    final int _sH24init2 = sAm ? (sH % 12) : (sH % 12 + 12);
    final int _eH24init2 = eAm ? (eH % 12) : (eH % 12 + 12);
    final startTypeCtrl2 = TextEditingController(
      text:
          '${_sH24init2.toString().padLeft(2, '0')}:${sM.toString().padLeft(2, '0')}',
    );
    final endTypeCtrl2 = TextEditingController(
      text:
          '${_eH24init2.toString().padLeft(2, '0')}:${eM.toString().padLeft(2, '0')}',
    );

    // 24-hr only parser
    Map<String, dynamic>? parseTypedTime2(String raw) {
      final s = raw.trim();
      final re = RegExp(r'^(\d{1,2}):?(\d{2})$');
      final match = re.firstMatch(s);
      if (match == null) return null;
      int h = int.tryParse(match.group(1)!) ?? -1;
      int mn = int.tryParse(match.group(2)!) ?? -1;
      if (h < 0 || h > 23 || mn < 0 || mn > 59) return null;
      final bool am = h < 12;
      int h12 = h % 12;
      if (h12 == 0) h12 = 12;
      return {'h': h12, 'm': mn == 0 ? 1 : mn, 'am': am};
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      enableDrag: false,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setSt) {
              Widget drum({
                required List<String> items,
                required FixedExtentScrollController ctrl,
                required void Function(int) onChanged,
              }) {
                return SizedBox(
                  height: 140,
                  child: Stack(
                    children: [
                      Positioned(
                        top: 48,
                        left: 0,
                        right: 0,
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            color: _accent.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _accent.withOpacity(0.25),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 44,
                        child: IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [_white, _white.withOpacity(0)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        height: 44,
                        child: IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [_white, _white.withOpacity(0)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      ListWheelScrollView.useDelegate(
                        controller: ctrl,
                        itemExtent: 44,
                        diameterRatio: 2.0,
                        perspective: 0.003,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: onChanged,
                        childDelegate: ListWheelChildBuilderDelegate(
                          childCount: items.length,
                          builder:
                              (c2, i) => Center(
                                child: Text(
                                  items[i],
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                              ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              Widget amPm({
                required bool isAm,
                required void Function(bool) onChange,
                bool err = false,
              }) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children:
                      ['AM', 'PM'].map((p) {
                        final chosen = (p == 'AM') == isAm;
                        return GestureDetector(
                          onTap: () => setSt(() => onChange(p == 'AM')),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  chosen ? (err ? _danger : _accent) : _surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    chosen
                                        ? (err ? _danger : _accent)
                                        : (err
                                            ? _danger.withOpacity(0.4)
                                            : _border),
                              ),
                            ),
                            child: Text(
                              p,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color:
                                    chosen
                                        ? _white
                                        : (err ? _danger : _inkLight),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                );
              }

              Widget timeCol({
                required String label,
                required int h,
                required int m,
                required bool am,
                required FixedExtentScrollController hCtrl,
                required FixedExtentScrollController mCtrl,
                required void Function(int) onH,
                required void Function(int) onM,
                required void Function(bool) onAm,
                bool err = false,
              }) {
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 6,
                  ),
                  decoration: BoxDecoration(
                    color: err ? _danger.withOpacity(0.05) : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color:
                          err ? _danger.withOpacity(0.4) : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: err ? _danger : _inkLight,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      amPm(isAm: am, onChange: onAm, err: err),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Expanded(
                            child: drum(
                              items: List.generate(12, (i) => '${i + 1}'),
                              ctrl: hCtrl,
                              onChanged: onH,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              ':',
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: err ? _danger : _ink,
                              ),
                            ),
                          ),
                          Expanded(
                            child: drum(
                              items: List.generate(
                                60,
                                (i) => (i + 1).toString().padLeft(2, '0'),
                              ),
                              ctrl: mCtrl,
                              onChanged: onM,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }

              return AnimatedPadding(
                duration: const Duration(milliseconds: 150),
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.88,
                  ),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: _white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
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
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: _accentSoft,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: const Icon(
                                  Icons.edit_calendar_rounded,
                                  size: 16,
                                  color: _accent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Set Time',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => Navigator.pop(ctx),
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: _surface,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(color: _border),
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: _inkLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // ── Scroll / Type toggle ──────────────────────────
                          Container(
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _border),
                            ),
                            padding: const EdgeInsets.all(3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap:
                                        () => setSt(() {
                                          typeMode = false;
                                          timeError = false;
                                          typeErrorMsg = '';
                                        }),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 150,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            !typeMode
                                                ? _white
                                                : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                        boxShadow:
                                            !typeMode
                                                ? [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withOpacity(0.07),
                                                    blurRadius: 4,
                                                  ),
                                                ]
                                                : [],
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.tune_rounded,
                                            size: 14,
                                            color:
                                                !typeMode ? _accent : _inkLight,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Scroll',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  !typeMode
                                                      ? _accent
                                                      : _inkLight,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap:
                                        () => setSt(() {
                                          typeMode = true;
                                          timeError = false;
                                          typeErrorMsg = '';
                                          final sH24b =
                                              sAm ? (sH % 12) : (sH % 12 + 12);
                                          final eH24b =
                                              eAm ? (eH % 12) : (eH % 12 + 12);
                                          startTypeCtrl2.text =
                                              '${sH24b.toString().padLeft(2, '0')}:${sM.toString().padLeft(2, '0')}';
                                          endTypeCtrl2.text =
                                              '${eH24b.toString().padLeft(2, '0')}:${eM.toString().padLeft(2, '0')}';
                                        }),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 150,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            typeMode
                                                ? _white
                                                : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                        boxShadow:
                                            typeMode
                                                ? [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withOpacity(0.07),
                                                    blurRadius: 4,
                                                  ),
                                                ]
                                                : [],
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.keyboard_alt_outlined,
                                            size: 14,
                                            color:
                                                typeMode ? _accent : _inkLight,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Type',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  typeMode
                                                      ? _accent
                                                      : _inkLight,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (!typeMode) ...[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: timeCol(
                                    label: 'START TIME',
                                    h: sH,
                                    m: sM,
                                    am: sAm,
                                    hCtrl: sHCtrl,
                                    mCtrl: sMCtrl,
                                    onH:
                                        (i) => setSt(() {
                                          sH = hours[i];
                                          timeError = false;
                                        }),
                                    onM:
                                        (i) => setSt(() {
                                          sM = minutes[i];
                                          timeError = false;
                                        }),
                                    onAm:
                                        (v) => setSt(() {
                                          sAm = v;
                                          timeError = false;
                                        }),
                                    err: timeError,
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 220,
                                  color: _border,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                Expanded(
                                  child: timeCol(
                                    label: 'END TIME',
                                    h: eH,
                                    m: eM,
                                    am: eAm,
                                    hCtrl: eHCtrl,
                                    mCtrl: eMCtrl,
                                    onH:
                                        (i) => setSt(() {
                                          eH = hours[i];
                                          timeError = false;
                                        }),
                                    onM:
                                        (i) => setSt(() {
                                          eM = minutes[i];
                                          timeError = false;
                                        }),
                                    onAm:
                                        (v) => setSt(() {
                                          eAm = v;
                                          timeError = false;
                                        }),
                                    err: timeError,
                                  ),
                                ),
                              ],
                            ),
                          ] else ...[
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Start Time',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _inkLight,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: startTypeCtrl2,
                                  keyboardType: TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged:
                                      (_) => setSt(() {
                                        typeErrorMsg = '';
                                        timeError = false;
                                      }),
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 09:30 or 9:30',
                                    hintStyle: TextStyle(
                                      color: _inkLight.withOpacity(0.5),
                                      fontSize: 14,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.access_time_rounded,
                                      size: 18,
                                      color: _accent,
                                    ),
                                    filled: true,
                                    fillColor: _white,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 13,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: _accent,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'End Time',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _inkLight,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: endTypeCtrl2,
                                  keyboardType: TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged:
                                      (_) => setSt(() {
                                        typeErrorMsg = '';
                                        timeError = false;
                                      }),
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 10:30 or 15:30',
                                    hintStyle: TextStyle(
                                      color: _inkLight.withOpacity(0.5),
                                      fontSize: 14,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.access_time_rounded,
                                      size: 18,
                                      color: _accent,
                                    ),
                                    filled: true,
                                    fillColor: _white,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 13,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: _accent,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '24-hour format only  ·  e.g. 09:30 · 14:00 · 9:05 (range 00:00 – 23:59)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _inkLight.withOpacity(0.7),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (typeErrorMsg.isNotEmpty || timeError) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: _danger.withOpacity(0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _danger.withOpacity(0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    size: 15,
                                    color: _danger,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      typeErrorMsg.isNotEmpty
                                          ? typeErrorMsg
                                          : 'End time must be after start time',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: _danger,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: () {
                                if (typeMode) {
                                  final sp = parseTypedTime2(
                                    startTypeCtrl2.text,
                                  );
                                  final ep = parseTypedTime2(endTypeCtrl2.text);
                                  if (sp == null) {
                                    setSt(
                                      () =>
                                          typeErrorMsg =
                                              'Invalid start time. Use 24-hr format like 09:30 or 14:00',
                                    );
                                    return;
                                  }
                                  if (ep == null) {
                                    setSt(
                                      () =>
                                          typeErrorMsg =
                                              'Invalid end time. Use 24-hr format like 10:30 or 15:00',
                                    );
                                    return;
                                  }
                                  sH = sp['h'];
                                  sM = sp['m'] == 0 ? 1 : sp['m'];
                                  sAm = sp['am'];
                                  eH = ep['h'];
                                  eM = ep['m'] == 0 ? 1 : ep['m'];
                                  eAm = ep['am'];
                                }
                                final sm2 =
                                    (sAm ? (sH % 12) : (sH % 12 + 12)) * 60 +
                                    sM;
                                final em2 =
                                    (eAm ? (eH % 12) : (eH % 12 + 12)) * 60 +
                                    eM;
                                if (em2 <= sm2) {
                                  setSt(() {
                                    timeError = true;
                                    typeErrorMsg = '';
                                  });
                                  return;
                                }
                                setState(() {
                                  _startHour = sH;
                                  _startMinute = sM;
                                  _startIsAm = sAm;
                                  _closeHour = eH;
                                  _closeMinute = eM;
                                  _closeIsAm = eAm;
                                });
                                Navigator.pop(ctx);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _accent,
                                foregroundColor: _white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                elevation: 0,
                              ),
                              child: const Text(
                                'Confirm',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
    );
    startTypeCtrl2.dispose();
    endTypeCtrl2.dispose();
  }

  Widget _sectionLabel(String t) => Text(
    t,
    style: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: _inkLight,
      letterSpacing: 0.5,
    ),
  );

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            // ── App Bar ──────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: _white,
                border: Border(bottom: BorderSide(color: _border)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 12,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_accent, _accentDeep],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.add_task_rounded,
                      size: 18,
                      color: _white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Add Task',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
            ),

            // ── Body ─────────────────────────────────────────────────────
            Expanded(
              child:
                  _isLoadingTasks
                      ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [_accent, _accentDeep],
                                ),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Center(
                                child: SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    valueColor: AlwaysStoppedAnimation(_white),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Loading tasks...',
                              style: TextStyle(fontSize: 16, color: _inkLight),
                            ),
                          ],
                        ),
                      )
                      : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _fieldLabel('Select Task'),
                            const SizedBox(height: 8),
                            _autocompleteField(
                              value: _selectedTask?['task_name'] as String?,
                              hint: '-- Search or select a task --',
                              items:
                                  _taskListData
                                      .map(
                                        (t) => t['task_name'] as String? ?? '',
                                      )
                                      .toList(),
                              onChanged:
                                  (val) => setState(() {
                                    _selectedTask =
                                        val == null
                                            ? null
                                            : _taskListData.firstWhere(
                                              (t) => t['task_name'] == val,
                                              orElse: () => {},
                                            );
                                    _selectedSubTask = null;
                                  }),
                            ),
                            const SizedBox(height: 20),

                            // ── Sub Task ─────────────────────────────────────
                            _fieldLabel('Sub Task'),
                            const SizedBox(height: 8),
                            _autocompleteField(
                              key: ValueKey(
                                'subtask_${_selectedTask?['task_name'] ?? ''}',
                              ),
                              value: _selectedSubTask,
                              hint:
                                  _selectedTask == null
                                      ? '-- Select a Task First --'
                                      : '-- Search or select sub task --',
                              items: () {
                                if (_selectedTask == null) return <String>[];
                                final subtasks = List<
                                  Map<String, dynamic>
                                >.from(
                                  (_selectedTask!['subtasks'] as List? ?? [])
                                      .map((e) => e as Map<String, dynamic>),
                                );
                                return subtasks
                                    .map(
                                      (s) => s['subtask_name'] as String? ?? '',
                                    )
                                    .toList();
                              }(),
                              onChanged:
                                  _selectedTask == null
                                      ? null
                                      : (val) => setState(
                                        () => _selectedSubTask = val,
                                      ),
                            ),
                            const SizedBox(height: 20),

                            // ── Time row ──────────────────────────────────────
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _fieldLabel('Start Time'),
                                      const SizedBox(height: 8),
                                      GestureDetector(
                                        onTap: () => _pickTime(isStart: true),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 13,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _white,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(color: _border),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.access_time_rounded,
                                                size: 16,
                                                color: _accent,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  _timeLabel(
                                                    _startHour,
                                                    _startMinute,
                                                    _startIsAm,
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w600,
                                                    color: _ink,
                                                  ),
                                                ),
                                              ),
                                              const Icon(
                                                Icons
                                                    .keyboard_arrow_down_rounded,
                                                size: 18,
                                                color: _inkLight,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _fieldLabel('Close Time'),
                                      const SizedBox(height: 8),
                                      GestureDetector(
                                        onTap: () => _pickTime(isStart: false),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 13,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _white,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(color: _border),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.access_time_rounded,
                                                size: 16,
                                                color: _accent,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  _timeLabel(
                                                    _closeHour,
                                                    _closeMinute,
                                                    _closeIsAm,
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w600,
                                                    color: _ink,
                                                  ),
                                                ),
                                              ),
                                              const Icon(
                                                Icons
                                                    .keyboard_arrow_down_rounded,
                                                size: 18,
                                                color: _inkLight,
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
                            const SizedBox(height: 20),

                            // ── Description ───────────────────────────────────
                            _fieldLabel('Description'),
                            const SizedBox(height: 8),
                            Container(
                              decoration: BoxDecoration(
                                color: _white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _border),
                              ),
                              child: TextField(
                                controller: _descCtrl,
                                maxLines: 4,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: _ink,
                                ),
                                onChanged: (val) {
                                  // If pure numbers, revert to previous valid value
                                  if (val.trim().isNotEmpty &&
                                      RegExp(r'^\d+$').hasMatch(val.trim())) {
                                    final prev = _descCtrl.text.substring(
                                      0,
                                      _descCtrl.text.length - 1,
                                    );
                                    _descCtrl.value = TextEditingValue(
                                      text: prev,
                                      selection: TextSelection.collapsed(
                                        offset: prev.length,
                                      ),
                                    );
                                  }
                                },
                                decoration: const InputDecoration(
                                  hintText: 'Enter task description...',
                                  hintStyle: TextStyle(color: _inkLighter),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.all(14),
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),

                            // ── Completion % ──────────────────────────────────
                            Row(
                              children: [
                                _fieldLabel('Completion'),
                                const Spacer(),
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
                                    '${_completion.toInt()}%',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: _accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                              decoration: BoxDecoration(
                                color: _white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _border),
                              ),
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: _accent,
                                  thumbColor: _accent,
                                  inactiveTrackColor: _border,
                                  overlayColor: _accent.withOpacity(0.1),
                                  trackHeight: 4,
                                ),
                                child: Slider(
                                  value: _completion,
                                  min: 0,
                                  max: 100,
                                  divisions: 20,
                                  onChanged:
                                      (v) => setState(() => _completion = v),
                                ),
                              ),
                            ),
                            const SizedBox(height: 32),

                            // ── Submit ────────────────────────────────────────
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _isSubmitting ? null : _submit,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _accent,
                                  foregroundColor: _white,
                                  disabledBackgroundColor: _border,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  elevation: 0,
                                ),
                                child:
                                    _isSubmitting
                                        ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: _white,
                                          ),
                                        )
                                        : const Text(
                                          'Submit Task',
                                          style: TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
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
      ),
    );
  }

  Widget _fieldLabel(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: _ink,
    ),
  );

  Widget _timeTile({required String label, required VoidCallback onTap}) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              const Icon(Icons.access_time_rounded, size: 16, color: _accent),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
              const Spacer(),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: _inkLight,
              ),
            ],
          ),
        ),
      );

  Widget _autocompleteField({
    Key? key,
    required String? value,
    required String hint,
    required List<String> items,
    required ValueChanged<String?>? onChanged,
  }) {
    final enabled = onChanged != null;
    return Autocomplete<String>(
      key: key,
      initialValue: TextEditingValue(text: value ?? ''),
      optionsBuilder: (textEditingValue) {
        final query = textEditingValue.text.trim().toLowerCase();
        if (query.isEmpty) return items;
        return items.where((s) => s.toLowerCase().contains(query));
      },
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        // Clear the selected value whenever the typed text no longer
        // exactly matches the currently selected item — this prevents
        // submitting a stale dropdown selection after the user edits the field.
        controller.addListener(() {
          if (enabled && controller.text != (value ?? '')) {
            // Only notify if a value was previously selected and text changed
            final currentText = controller.text;
            final isExactMatch = items.contains(currentText);
            if (!isExactMatch && value != null && value!.isNotEmpty) {
              onChanged!(null);
            }
          }
        });
        return Container(
          decoration: BoxDecoration(
            color: enabled ? _white : _surface.withOpacity(0.7),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            style: const TextStyle(
              fontSize: 15,
              color: _ink,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 13,
              ),
              hintText: hint,
              hintStyle: const TextStyle(color: _inkLighter, fontSize: 15),
              suffixIcon:
                  enabled
                      ? const Icon(
                        Icons.search_rounded,
                        color: _inkLight,
                        size: 18,
                      )
                      : null,
            ),
          ),
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(maxHeight: 200),
              decoration: BoxDecoration(
                color: _white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                shrinkWrap: true,
                children:
                    options.map((item) {
                      return InkWell(
                        onTap: () => onSelected(item),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Text(
                            item,
                            style: const TextStyle(
                              fontSize: 15,
                              color: _ink,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
              ),
            ),
          ),
        );
      },
      onSelected: onChanged,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ADD TASK POPUP — dropdown with "Other / Custom Task" + tasks from screen list
// ─────────────────────────────────────────────────────────────────────────────
class _AddTaskPopup extends StatefulWidget {
  final List<Map<String, dynamic>> tasks;
  final VoidCallback onCustomSelected;
  final void Function(Map<String, dynamic> task) onTaskSelected;

  const _AddTaskPopup({
    required this.tasks,
    required this.onCustomSelected,
    required this.onTaskSelected,
  });

  @override
  State<_AddTaskPopup> createState() => _AddTaskPopupState();
}

class _AddTaskPopupState extends State<_AddTaskPopup> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  static const String _customKey = '__custom__';
  String? _selected; // key
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Map<String, String>> get _options => [
    {'key': _customKey, 'label': 'Other / Custom Task'},
    ...widget.tasks.map(
      (t) => {
        'key': (t['id'] ?? '').toString(),
        'label': (t['task_name'] ?? '').toString(),
      },
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.12),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_accent, _accentDeep],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.add_task_rounded,
                    size: 16,
                    color: _white,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Add Task',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _border),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: _inkLight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Select Task',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
            const SizedBox(height: 8),
            // Autocomplete
            Autocomplete<Map<String, String>>(
              optionsBuilder: (textEditingValue) {
                final query = textEditingValue.text.trim().toLowerCase();
                if (query.isEmpty) return _options;
                return _options.where(
                  (opt) => opt['label']!.toLowerCase().contains(query),
                );
              },
              displayStringForOption: (opt) => opt['label']!,
              fieldViewBuilder: (
                context,
                controller,
                focusNode,
                onFieldSubmitted,
              ) {
                // Sync external controller text when option is selected
                _searchCtrl.addListener(() {});
                return Container(
                  decoration: BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    style: const TextStyle(
                      fontSize: 15,
                      color: _ink,
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      hintText: '-- Search or select a task --',
                      hintStyle: const TextStyle(
                        color: _inkLighter,
                        fontSize: 15,
                      ),
                      suffixIcon: const Icon(
                        Icons.search_rounded,
                        color: _inkLight,
                        size: 18,
                      ),
                    ),
                  ),
                );
              },
              optionsViewBuilder: (context, onSelected, options) {
                return Align(
                  alignment: Alignment.topLeft,
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      constraints: const BoxConstraints(maxHeight: 220),
                      decoration: BoxDecoration(
                        color: _white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ListView(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        shrinkWrap: true,
                        children:
                            options.map((opt) {
                              final isCustom = opt['key'] == _customKey;
                              return InkWell(
                                onTap: () => onSelected(opt),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      if (isCustom) ...[
                                        Container(
                                          padding: const EdgeInsets.all(3),
                                          decoration: BoxDecoration(
                                            color: _accentSoft,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.edit_rounded,
                                            size: 10,
                                            color: _accent,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      Expanded(
                                        child: Text(
                                          opt['label']!,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight:
                                                isCustom
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                            color: isCustom ? _accent : _ink,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                      ),
                    ),
                  ),
                );
              },
              onSelected: (opt) {
                setState(() => _selected = opt['key']);
              },
            ),
            const SizedBox(height: 20),
            // Confirm button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed:
                    _selected == null
                        ? null
                        : () {
                          final sel = _selected!;
                          Navigator.pop(context);
                          if (sel == _customKey) {
                            widget.onCustomSelected();
                          } else {
                            final task = widget.tasks.firstWhere(
                              (t) => (t['id'] ?? '').toString() == sel,
                              orElse: () => {},
                            );
                            if (task.isNotEmpty) widget.onTaskSelected(task);
                          }
                        },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: _white,
                  disabledBackgroundColor: _border,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Confirm',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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
// INSTANCE CARD — cloned from existing task, own time, badge "Instance N"
// ─────────────────────────────────────────────────────────────────────────────
class _InstanceCard extends StatefulWidget {
  final Map<String, dynamic> task;
  final int instanceNumber;
  final Map<String, String?> instance;
  final VoidCallback onTimeUpdated;

  /// Called when the user submits answers inside TaskDetailScreen so the
  /// parent list can refresh and show the updated progress immediately.
  final VoidCallback onSubmitted;
  final String completionDate;
  final bool isPastDate;
  final String employeeId;
  final String employeeName;
  final ApiService apiService;

  const _InstanceCard({
    required this.task,
    required this.instanceNumber,
    required this.instance,
    required this.onTimeUpdated,
    required this.onSubmitted,
    required this.completionDate,
    required this.isPastDate,
    required this.employeeId,
    required this.employeeName,
    required this.apiService,
  });

  @override
  State<_InstanceCard> createState() => _InstanceCardState();
}

class _InstanceCardState extends State<_InstanceCard>
    with SingleTickerProviderStateMixin {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);

  bool _expanded = false;
  late AnimationController _ctrl;
  late Animation<double> _expandAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _expandAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String get _firstLetter {
    final n = widget.task['task_name']?.toString() ?? '';
    return n.isNotEmpty ? n[0].toUpperCase() : '?';
  }

  String get _taskName => (widget.task['task_name'] ?? '').toString().trim();
  List<dynamic> get _kras => widget.task['kras'] as List<dynamic>? ?? [];
  bool get _hasKras => _kras.isNotEmpty;

  // Instance cards do NOT inherit the parent task's completion score.
  // The score for this instance is only known after the API returns data
  // for it specifically (via TaskDetailScreen). Until then, show 0%.
  double get _selfScore => 0.0;
  String get _selfScoreRaw => '0%';

  Color _barColor(double score) {
    if (score >= 90) return _success;
    if (score >= 50) return _warning;
    return _danger;
  }

  void _toggleExpand() {
    HapticFeedback.selectionClick();
    setState(() => _expanded = !_expanded);
    _expanded ? _ctrl.forward() : _ctrl.reverse();
  }

  Future<void> _openDetail() async {
    HapticFeedback.lightImpact();

    // Guard: require the user to add a time before entering the detail screen.
    if (widget.instance['startTime'] == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add a time for this instance first'),
          backgroundColor: Color(0xFFEF4444),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final taskId = widget.task['id'] as int? ?? 0;
    final taskType = widget.task['type'] as String? ?? 'sop';
    // _InstanceCard only exists for locally-created (not yet submitted)
    // instances. Once submitted, _loadTasks() fires and the new instance
    // appears as a regular _TaskCard entry with its own timezone_id.
    // So timezone_id is always null here — the server has not assigned one yet.
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder:
            (_) => TaskDetailScreen(
              taskId: taskId,
              taskType: taskType,
              completionDate: widget.completionDate,
              isPastDate: widget.isPastDate,
              employeeId: widget.employeeId,
              employeeName: widget.employeeName,
              apiService: widget.apiService,
              timezoneId: null, // new instance — no timezone_id yet
              isNewInstance: true,
              instanceStartTime: widget.instance['startTime'],
              instanceEndTime: widget.instance['endTime'],
            ),
      ),
    );
    if (result == true && mounted) {
      widget
          .onSubmitted(); // triggers _loadTasks() in parent to refresh progress
    }
  }

  Future<void> _pickTime() async {
    final List<int> hours = List.generate(12, (i) => i + 1);
    final List<int> minutes = List.generate(60, (i) => i + 1);

    int sH = 9, sM = 1;
    bool sAm = true;
    int eH = 10, eM = 1;
    bool eAm = true;
    bool timeError = false;
    bool typeMode = false;
    String typeErrorMsg = '';
    final int _sH24init3 = sAm ? (sH % 12) : (sH % 12 + 12);
    final int _eH24init3 = eAm ? (eH % 12) : (eH % 12 + 12);
    final startTypeCtrl3 = TextEditingController(
      text:
          '${_sH24init3.toString().padLeft(2, '0')}:${sM.toString().padLeft(2, '0')}',
    );
    final endTypeCtrl3 = TextEditingController(
      text:
          '${_eH24init3.toString().padLeft(2, '0')}:${eM.toString().padLeft(2, '0')}',
    );

    // 24-hr only parser
    Map<String, dynamic>? parseTypedTime3(String raw) {
      final s = raw.trim();
      final re = RegExp(r'^(\d{1,2}):?(\d{2})$');
      final match = re.firstMatch(s);
      if (match == null) return null;
      int h = int.tryParse(match.group(1)!) ?? -1;
      int mn = int.tryParse(match.group(2)!) ?? -1;
      if (h < 0 || h > 23 || mn < 0 || mn > 59) return null;
      final bool am = h < 12;
      int h12 = h % 12;
      if (h12 == 0) h12 = 12;
      return {'h': h12, 'm': mn == 0 ? 1 : mn, 'am': am};
    }

    final sHCtrl = FixedExtentScrollController(
      initialItem: hours.indexOf(sH).clamp(0, 11),
    );
    final sMCtrl = FixedExtentScrollController(
      initialItem: (sM - 1).clamp(0, 59),
    );
    final eHCtrl = FixedExtentScrollController(
      initialItem: hours.indexOf(eH).clamp(0, 11),
    );
    final eMCtrl = FixedExtentScrollController(
      initialItem: (eM - 1).clamp(0, 59),
    );

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      enableDrag: false,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setSt) {
              Widget drumRoller({
                required List<String> items,
                required FixedExtentScrollController ctrl,
                required void Function(int) onChanged,
              }) {
                return SizedBox(
                  height: 140,
                  child: Stack(
                    children: [
                      Positioned(
                        top: 48,
                        left: 0,
                        right: 0,
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            color: _accent.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _accent.withOpacity(0.25),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 44,
                        child: IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [_white, _white.withOpacity(0)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        height: 44,
                        child: IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [_white, _white.withOpacity(0)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      ListWheelScrollView.useDelegate(
                        controller: ctrl,
                        itemExtent: 44,
                        diameterRatio: 2.0,
                        perspective: 0.003,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: onChanged,
                        childDelegate: ListWheelChildBuilderDelegate(
                          childCount: items.length,
                          builder:
                              (ctx2, i) => Center(
                                child: Text(
                                  items[i],
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                              ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              Widget amPmToggle({
                required bool isAm,
                required void Function(bool) onChanged,
                bool hasError = false,
              }) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children:
                      ['AM', 'PM'].map((p) {
                        final chosen = (p == 'AM') == isAm;
                        return GestureDetector(
                          onTap: () => setSt(() => onChanged(p == 'AM')),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  chosen
                                      ? (hasError ? _danger : _accent)
                                      : _surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    chosen
                                        ? (hasError ? _danger : _accent)
                                        : (hasError
                                            ? _danger.withOpacity(0.4)
                                            : _border),
                              ),
                            ),
                            child: Text(
                              p,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color:
                                    chosen
                                        ? _white
                                        : (hasError ? _danger : _inkLight),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                );
              }

              Widget timeCol({
                required String label,
                required int h,
                required int m,
                required bool am,
                required FixedExtentScrollController hCtrl,
                required FixedExtentScrollController mCtrl,
                required void Function(int) onH,
                required void Function(int) onM,
                required void Function(bool) onAm,
                bool err = false,
              }) {
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 6,
                  ),
                  decoration: BoxDecoration(
                    color: err ? _danger.withOpacity(0.05) : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color:
                          err ? _danger.withOpacity(0.4) : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: err ? _danger : _inkLight,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      amPmToggle(isAm: am, onChanged: onAm, hasError: err),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Expanded(
                            child: drumRoller(
                              items: List.generate(12, (i) => '${i + 1}'),
                              ctrl: hCtrl,
                              onChanged: onH,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              ':',
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: err ? _danger : _ink,
                              ),
                            ),
                          ),
                          Expanded(
                            child: drumRoller(
                              items: List.generate(
                                60,
                                (i) => (i + 1).toString().padLeft(2, '0'),
                              ),
                              ctrl: mCtrl,
                              onChanged: onM,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }

              return AnimatedPadding(
                duration: const Duration(milliseconds: 150),
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.88,
                  ),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: _white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Drag handle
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
                          const SizedBox(height: 14),
                          // Header
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: _accentSoft,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: const Icon(
                                  Icons.access_time_rounded,
                                  size: 16,
                                  color: _accent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Add Time',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => Navigator.pop(ctx),
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: _surface,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(color: _border),
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: _inkLight,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // ── Scroll / Type toggle ──────────────────────────
                          Container(
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _border),
                            ),
                            padding: const EdgeInsets.all(3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap:
                                        () => setSt(() {
                                          typeMode = false;
                                          timeError = false;
                                          typeErrorMsg = '';
                                        }),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 150,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            !typeMode
                                                ? _white
                                                : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                        boxShadow:
                                            !typeMode
                                                ? [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withOpacity(0.07),
                                                    blurRadius: 4,
                                                  ),
                                                ]
                                                : [],
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.tune_rounded,
                                            size: 14,
                                            color:
                                                !typeMode ? _accent : _inkLight,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Scroll',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  !typeMode
                                                      ? _accent
                                                      : _inkLight,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap:
                                        () => setSt(() {
                                          typeMode = true;
                                          timeError = false;
                                          typeErrorMsg = '';
                                          final sH24c =
                                              sAm ? (sH % 12) : (sH % 12 + 12);
                                          final eH24c =
                                              eAm ? (eH % 12) : (eH % 12 + 12);
                                          startTypeCtrl3.text =
                                              '${sH24c.toString().padLeft(2, '0')}:${sM.toString().padLeft(2, '0')}';
                                          endTypeCtrl3.text =
                                              '${eH24c.toString().padLeft(2, '0')}:${eM.toString().padLeft(2, '0')}';
                                        }),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 150,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            typeMode
                                                ? _white
                                                : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                        boxShadow:
                                            typeMode
                                                ? [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withOpacity(0.07),
                                                    blurRadius: 4,
                                                  ),
                                                ]
                                                : [],
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.keyboard_alt_outlined,
                                            size: 14,
                                            color:
                                                typeMode ? _accent : _inkLight,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Type',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  typeMode
                                                      ? _accent
                                                      : _inkLight,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (!typeMode) ...[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: timeCol(
                                    label: 'START TIME',
                                    h: sH,
                                    m: sM,
                                    am: sAm,
                                    hCtrl: sHCtrl,
                                    mCtrl: sMCtrl,
                                    err: timeError,
                                    onH:
                                        (i) => setSt(() {
                                          sH = hours[i];
                                          timeError = false;
                                        }),
                                    onM:
                                        (i) => setSt(() {
                                          sM = minutes[i];
                                          timeError = false;
                                        }),
                                    onAm:
                                        (v) => setSt(() {
                                          sAm = v;
                                          timeError = false;
                                        }),
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 220,
                                  color: _border,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                Expanded(
                                  child: timeCol(
                                    label: 'END TIME',
                                    h: eH,
                                    m: eM,
                                    am: eAm,
                                    hCtrl: eHCtrl,
                                    mCtrl: eMCtrl,
                                    err: timeError,
                                    onH:
                                        (i) => setSt(() {
                                          eH = hours[i];
                                          timeError = false;
                                        }),
                                    onM:
                                        (i) => setSt(() {
                                          eM = minutes[i];
                                          timeError = false;
                                        }),
                                    onAm:
                                        (v) => setSt(() {
                                          eAm = v;
                                          timeError = false;
                                        }),
                                  ),
                                ),
                              ],
                            ),
                          ] else ...[
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Start Time',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _inkLight,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: startTypeCtrl3,
                                  keyboardType: TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged:
                                      (_) => setSt(() {
                                        typeErrorMsg = '';
                                        timeError = false;
                                      }),
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 09:30 or 9:30',
                                    hintStyle: TextStyle(
                                      color: _inkLight.withOpacity(0.5),
                                      fontSize: 14,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.access_time_rounded,
                                      size: 18,
                                      color: _accent,
                                    ),
                                    filled: true,
                                    fillColor: _white,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 13,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: _accent,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'End Time',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _inkLight,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: endTypeCtrl3,
                                  keyboardType: TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged:
                                      (_) => setSt(() {
                                        typeErrorMsg = '';
                                        timeError = false;
                                      }),
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 10:30 or 15:30',
                                    hintStyle: TextStyle(
                                      color: _inkLight.withOpacity(0.5),
                                      fontSize: 14,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.access_time_rounded,
                                      size: 18,
                                      color: _accent,
                                    ),
                                    filled: true,
                                    fillColor: _white,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 13,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: _border),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(
                                        color: _accent,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '24-hour format only  ·  e.g. 09:30 · 14:00 · 9:05 (range 00:00 – 23:59)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _inkLight.withOpacity(0.7),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (typeErrorMsg.isNotEmpty || timeError) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: _danger.withOpacity(0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _danger.withOpacity(0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    size: 15,
                                    color: _danger,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      typeErrorMsg.isNotEmpty
                                          ? typeErrorMsg
                                          : 'End time must be after start time',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: _danger,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: () {
                                if (typeMode) {
                                  final sp = parseTypedTime3(
                                    startTypeCtrl3.text,
                                  );
                                  final ep = parseTypedTime3(endTypeCtrl3.text);
                                  if (sp == null) {
                                    setSt(
                                      () =>
                                          typeErrorMsg =
                                              'Invalid start time. Use 24-hr format like 09:30 or 14:00',
                                    );
                                    return;
                                  }
                                  if (ep == null) {
                                    setSt(
                                      () =>
                                          typeErrorMsg =
                                              'Invalid end time. Use 24-hr format like 10:30 or 15:00',
                                    );
                                    return;
                                  }
                                  sH = sp['h'];
                                  sM = sp['m'] == 0 ? 1 : sp['m'];
                                  sAm = sp['am'];
                                  eH = ep['h'];
                                  eM = ep['m'] == 0 ? 1 : ep['m'];
                                  eAm = ep['am'];
                                }
                                final sMins =
                                    (sAm ? (sH % 12) : (sH % 12 + 12)) * 60 +
                                    sM;
                                final eMins =
                                    (eAm ? (eH % 12) : (eH % 12 + 12)) * 60 +
                                    eM;
                                if (eMins <= sMins) {
                                  setSt(() {
                                    timeError = true;
                                    typeErrorMsg = '';
                                  });
                                  return;
                                }
                                final sl =
                                    '$sH:${sM.toString().padLeft(2, '0')} ${sAm ? 'AM' : 'PM'}';
                                final el =
                                    '$eH:${eM.toString().padLeft(2, '0')} ${eAm ? 'AM' : 'PM'}';
                                widget.instance['startTime'] = sl;
                                widget.instance['endTime'] = el;
                                Navigator.pop(ctx);
                                widget.onTimeUpdated();
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _accent,
                                foregroundColor: _white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                elevation: 0,
                              ),
                              child: const Text(
                                'Confirm',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
    );

    sHCtrl.dispose();
    sMCtrl.dispose();
    eHCtrl.dispose();
    eMCtrl.dispose();
    startTypeCtrl3.dispose();
    endTypeCtrl3.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasTime = widget.instance['startTime'] != null;

    return GestureDetector(
      onTap: _openDetail,
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _accent.withOpacity(0.25), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: _accent.withOpacity(0.07),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Avatar
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: _accent.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(
                            _firstLetter,
                            style: const TextStyle(
                              color: _accent,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Task name + instance badge + time — all in left column
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 2),
                            Text(
                              _taskName,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                                letterSpacing: -0.2,
                                height: 1.3,
                              ),
                            ),
                            const SizedBox(height: 5),
                            // Instance badge inline below name
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: _accentSoft,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: _accent.withOpacity(0.3),
                                ),
                              ),
                              child: Text(
                                'Instance ${widget.instanceNumber}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _accent,
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            // Time badge or Add Time button
                            if (hasTime)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _success.withOpacity(0.10),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.play_circle_outline_rounded,
                                      size: 11,
                                      color: _success,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${widget.instance['startTime']} – ${widget.instance['endTime']}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: _success,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              GestureDetector(
                                onTap: _pickTime,
                                behavior: HitTestBehavior.opaque,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _accentSoft,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: _accent.withOpacity(0.3),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: const [
                                      Icon(
                                        Icons.add_rounded,
                                        size: 11,
                                        color: _accent,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Add Time',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: _accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      // Expand arrow — top-right like original TaskCard
                      if (_hasKras) ...[
                        const SizedBox(width: 4),
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: GestureDetector(
                            onTap: _toggleExpand,
                            child: AnimatedRotation(
                              turns: _expanded ? 0.5 : 0.0,
                              duration: const Duration(milliseconds: 260),
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: _surface,
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(color: _border),
                                ),
                                child: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: _inkLight,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Progress bar
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.person_outline_rounded,
                                size: 10,
                                color: _inkLight,
                              ),
                              const SizedBox(width: 3),
                              const Text(
                                'Self Reported',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: _inkLight,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            _selfScoreRaw,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _barColor(_selfScore),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: _selfScore / 100,
                          backgroundColor: _border,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            _barColor(_selfScore),
                          ),
                          minHeight: 5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_hasKras)
              SizeTransition(
                sizeFactor: _expandAnim,
                child: _buildKraSection(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildKraSection() {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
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
                  size: 11,
                  color: _accent,
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'Key Result Areas',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _inkLight,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children:
                _kras.map((kra) {
                  final name = kra['kra_name']?.toString() ?? '';
                  final isCompleted = kra['completed'] == true;
                  final chipColor =
                      isCompleted
                          ? const Color(0xFF16A34A)
                          : const Color(0xFFDC2626);
                  final chipBgColor =
                      isCompleted
                          ? const Color(0xFFF0FDF4)
                          : const Color(0xFFFEF2F2);
                  final chipBorderColor =
                      isCompleted
                          ? const Color(0xFFBBF7D0)
                          : const Color(0xFFFECACA);
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: chipBgColor,
                      borderRadius: BorderRadius.circular(9),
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
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: chipColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          name,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: chipColor,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// KRA HEADER SCAFFOLD — measures header height then pins it properly
// ─────────────────────────────────────────────────────────────────────────────
class _KraHeaderScaffold extends StatefulWidget {
  final Widget header;
  final Widget body; // must be a Sliver

  const _KraHeaderScaffold({
    super.key,
    required this.header,
    required this.body,
  });

  @override
  State<_KraHeaderScaffold> createState() => _KraHeaderScaffoldState();
}

class _KraHeaderScaffoldState extends State<_KraHeaderScaffold> {
  final _headerKey = GlobalKey();
  double _headerHeight = 80;
  bool _measured = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(_KraHeaderScaffold old) {
    super.didUpdateWidget(old);
    if (old.header != widget.header) {
      _measured = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    }
  }

  void _measure() {
    final ctx = _headerKey.currentContext;
    if (ctx == null) return;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null) return;
    final h = box.size.height;
    if (h > 0 && h != _headerHeight) {
      setState(() {
        _headerHeight = h;
        _measured = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Invisible off-screen render to measure header height
        if (!_measured)
          Positioned(
            left: 0,
            right: 0,
            top: -9999,
            child: KeyedSubtree(key: _headerKey, child: widget.header),
          ),
        CustomScrollView(
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: _PinnedHeaderDelegate(
                child: widget.header,
                minHeight: _headerHeight,
                maxHeight: _headerHeight,
              ),
            ),
            widget.body,
          ],
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PINNED HEADER DELEGATE — keeps KRA name visible while KPI cards scroll
// ─────────────────────────────────────────────────────────────────────────────
class _PinnedHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _PinnedHeaderDelegate({
    required this.child,
    required this.minHeight,
    required this.maxHeight,
  });

  final Widget child;
  final double minHeight;
  final double maxHeight;

  @override
  double get minExtent => minHeight;

  @override
  double get maxExtent => maxHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox.expand(child: child);
  }

  @override
  bool shouldRebuild(_PinnedHeaderDelegate old) =>
      old.child != child ||
      old.minHeight != minHeight ||
      old.maxHeight != maxHeight;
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
      duration: const Duration(milliseconds: 1100),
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
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      height: 12,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 9,
                      width: 90,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 5,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(6),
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
