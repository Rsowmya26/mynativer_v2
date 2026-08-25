// lib/screens/employee_sop/employee_timesheet_progress_screen.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

class EmployeeTimeSheetProgressScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  final DateTime? initialDate;

  const EmployeeTimeSheetProgressScreen({
    super.key,
    required this.employee,
    this.initialDate,
  });

  @override
  State<EmployeeTimeSheetProgressScreen> createState() =>
      _EmployeeTimeSheetProgressScreenState();
}

class _EmployeeTimeSheetProgressScreenState
    extends State<EmployeeTimeSheetProgressScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();

  Map<String, dynamic>? _employeeData;
  Map<String, dynamic> _dailyAnalytics = {};
  Map<String, dynamic> _overallAnalytics = {};
  List<Map<String, dynamic>> _goalAssignments = [];
  Map<String, dynamic> _employeeInfo = {};
  bool _isLoading = true;
  String _errorMessage = '';
  late DateTime _selectedDate;

  // ── Design tokens ──────────────────────────────────────────────────────────
  static const double _fontSizeBase = 13;
  static const double _fontSizeSmall = 11;
  static const double _fontSizeMedium = 14;
  static const double _fontSizeLarge = 16;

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
  static const Color _skyBlue = Color(0xFF87CEEB);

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
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final employeeId = widget.employee['employee_id']?.toString() ?? '';
      if (employeeId.isEmpty) {
        throw Exception('Employee ID not found');
      }

      final response = await _apiService.callApi(
        requestTag: 'get_timesheet_progress',
        vcon: {
          'employee_id': employeeId,
          'date': _formattedDate,
        },
        requireAuth: true,
      );

      if (!mounted) return;

      // Handle the response properly
      final content = response['content'];
      if (content == null) {
        throw Exception('Invalid response format');
      }

      // Check if content is a Map
      Map<String, dynamic> contentMap;
      if (content is Map<String, dynamic>) {
        contentMap = content;
      } else if (content is Map) {
        contentMap = Map<String, dynamic>.from(content);
      } else {
        throw Exception('Unexpected response format');
      }

      if (contentMap['error'] == true) {
        throw Exception(contentMap['message'] ?? 'Failed to load progress');
      }

      final data = contentMap['data'];
      if (data == null) {
        throw Exception('No data available');
      }

      Map<String, dynamic> dataMap;
      if (data is Map<String, dynamic>) {
        dataMap = data;
      } else if (data is Map) {
        dataMap = Map<String, dynamic>.from(data);
      } else {
        throw Exception('Unexpected data format');
      }

      // Get employees list - it should be a List
      final employeesData = dataMap['employees'];
      List<dynamic> employeesList;
      if (employeesData is List) {
        employeesList = employeesData;
      } else {
        employeesList = [];
      }

      if (employeesList.isEmpty) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'No data found for this employee';
        });
        return;
      }

      // Get the first employee (should be only one since we filtered by employee_id)
      final firstEmployee = employeesList.first;
      Map<String, dynamic> empData;
      if (firstEmployee is Map<String, dynamic>) {
        empData = firstEmployee;
      } else if (firstEmployee is Map) {
        empData = Map<String, dynamic>.from(firstEmployee);
      } else {
        throw Exception('Invalid employee data format');
      }

      // Parse employee info
      final employeeInfo = empData['employee_info'];
      if (employeeInfo != null) {
        if (employeeInfo is Map<String, dynamic>) {
          _employeeInfo = employeeInfo;
        } else if (employeeInfo is Map) {
          _employeeInfo = Map<String, dynamic>.from(employeeInfo);
        } else {
          _employeeInfo = {};
        }
      }

      // Parse daily analytics
      final dailyAnalyticsData = empData['daily_analytics'];
      if (dailyAnalyticsData is List && dailyAnalyticsData.isNotEmpty) {
        final firstDaily = dailyAnalyticsData.first;
        if (firstDaily is Map<String, dynamic>) {
          _dailyAnalytics = firstDaily;
        } else if (firstDaily is Map) {
          _dailyAnalytics = Map<String, dynamic>.from(firstDaily);
        } else {
          _dailyAnalytics = {};
        }
      } else {
        _dailyAnalytics = {};
      }

      // Parse overall analytics
      final overallAnalytics = empData['overall_analytics'];
      if (overallAnalytics != null) {
        if (overallAnalytics is Map<String, dynamic>) {
          _overallAnalytics = overallAnalytics['hours_summary'] as Map<String, dynamic>? ?? {};
        } else if (overallAnalytics is Map) {
          final Map<String, dynamic> overallMap = Map<String, dynamic>.from(overallAnalytics);
          _overallAnalytics = overallMap['hours_summary'] as Map<String, dynamic>? ?? {};
        } else {
          _overallAnalytics = {};
        }
      }

      // Parse goal assignments
      final goalAssignments = empData['goal_assignments'];
      if (goalAssignments is List) {
        _goalAssignments = goalAssignments
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      } else {
        _goalAssignments = [];
      }

      setState(() {
        _employeeData = empData;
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
      _loadProgress();
    }
  }

  void _goToPreviousDate() {
    HapticFeedback.lightImpact();
    setState(() {
      _selectedDate = _selectedDate.subtract(const Duration(days: 1));
    });
    _loadProgress();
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
    _loadProgress();
  }

  String _formatHours(dynamic hours) {
    if (hours == null) return '0 hr 0 mins';
    final num h = (hours is num) ? hours : double.tryParse(hours.toString()) ?? 0;
    final hrs = h.floor();
    final mins = ((h - hrs) * 60).round();
    if (mins == 60) {
      return '${hrs + 1} hr 0 mins';
    }
    return '$hrs hr $mins mins';
  }

  List<Color> _generateColors(int count) {
    const colors = [
      _skyBlue, _accent, _success, _warning, _danger,
      _purple, _teal, _orange, _primary,
    ];
    return List.generate(count, (i) => colors[i % colors.length]);
  }

  // ── UI ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: _isLoading
                  ? _buildShimmer()
                  : _errorMessage.isNotEmpty
                  ? _buildError()
                  : _employeeData == null
                  ? _buildEmpty()
                  : _buildContent(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    final empName = _employeeInfo['employee_name']?.toString() ??
        widget.employee['employee_name']?.toString() ?? '';
    final empId = _employeeInfo['employee_id']?.toString() ??
        widget.employee['employee_id']?.toString() ?? '';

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
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'TimeSheet Progress',
                  style: TextStyle(
                    fontSize: _fontSizeLarge,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.3,
                  ),
                ),
                if (empName.isNotEmpty || empId.isNotEmpty)
                  Text(
                    empName.isNotEmpty ? empName : empId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
              GestureDetector(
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
            ],
          ),
        ],
      ),
    );
  }


  Widget _buildContent() {
    final reportedHours = _dailyAnalytics['reported_hours'] as num? ?? 0;
    final productiveHours = _dailyAnalytics['productive_hours'] as num? ?? 0;
    final othersHours = _dailyAnalytics['others_hours'] as num? ?? 0;
    final unreportedHours = _dailyAnalytics['unreported_hours'] as num? ?? 0;
    final productivityPct = _overallAnalytics['productive_percentage_of_8hrs'] ??
        _overallAnalytics['productivity_percentage'] ??
        0;
    final tasks = _dailyAnalytics['tasks'];
    final totalWorkingHours = _dailyAnalytics['total_working_hours'] as num? ?? 9;

    // Handle tasks - it could be a Map or List
    Map<String, dynamic> tasksMap = {};
    if (tasks is Map<String, dynamic>) {
      tasksMap = tasks;
    } else if (tasks is Map) {
      tasksMap = Map<String, dynamic>.from(tasks);
    } else if (tasks is List) {
      // Convert list to map with index keys
      for (int i = 0; i < tasks.length; i++) {
        final task = tasks[i];
        if (task is Map) {
          tasksMap['task_$i'] = Map<String, dynamic>.from(task);
        }
      }
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stats row — 4 cards in a single row
          _buildStatsRow(
            reportedHours: reportedHours,
            productiveHours: productiveHours,
            productivityPct: productivityPct,
            totalWorkingHours: totalWorkingHours,
            unreportedHours: unreportedHours,
          ),

          const SizedBox(height: 16),

          // Hours Distribution Doughnut Chart
          if (reportedHours > 0 || productiveHours > 0 || othersHours > 0)
            _buildHoursDistribution(
              productiveHours: productiveHours,
              othersHours: othersHours,
              unreportedHours: unreportedHours,
              totalWorkingHours: totalWorkingHours,
            ),

          const SizedBox(height: 16),

          // Task Distribution
          if (tasksMap.isNotEmpty) _buildTaskDistribution(tasksMap),

          const SizedBox(height: 16),

          // Goals section
          if (_goalAssignments.isNotEmpty) _buildGoals(),
        ],
      ),
    );
  }

  Widget _buildStatsRow({
    required num reportedHours,
    required num productiveHours,
    required num productivityPct,
    required num totalWorkingHours,
    required num unreportedHours,
  }) {
    return Row(
      children: [
        Expanded(
          child: _statCard(
            icon: Icons.access_time_rounded,
            label: 'Total',
            value: _formatHours(reportedHours),
            color: _accent,
            subText: 'of ${totalWorkingHours}h',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statCard(
            icon: Icons.work_rounded,
            label: 'Productive',
            value: _formatHours(productiveHours),
            color: _skyBlue,
            subText: '${totalWorkingHours > 0 ? ((productiveHours / totalWorkingHours) * 100).toStringAsFixed(0) : 0}%',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statCard(
            icon: Icons.trending_up_rounded,
            label: 'Score',
            value: '${(productivityPct as num?)?.toStringAsFixed(1) ?? '0'}%',
            color: _success,
            subText: '8h base',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statCard(
            icon: Icons.hourglass_empty_rounded,
            label: 'Unreported',
            value: _formatHours(unreportedHours),
            color: _danger,
            subText: '${totalWorkingHours > 0 ? ((unreportedHours / totalWorkingHours) * 100).toStringAsFixed(0) : 0}%',
          ),
        ),
      ],
    );
  }
  Widget _statCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required String subText,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border.withOpacity(0.5)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: _inkLight,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
          Text(
            subText,
            style: const TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w500,
              color: _inkLight,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildHoursDistribution({
    required num productiveHours,
    required num othersHours,
    required num unreportedHours,
    required num totalWorkingHours,
  }) {
    final chartData = [
      productiveHours.toDouble(),
      othersHours.toDouble(),
      unreportedHours.toDouble(),
    ];
    final chartLabels = ['Productive', 'Others', 'Unreported'];
    final chartColors = [_skyBlue, _warning, _danger];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Hours Distribution',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 100,
                height: 100,
                child: CustomPaint(
                  painter: _DoughnutPainter(
                    data: chartData,
                    colors: chartColors,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: List.generate(chartData.length, (i) {
                    final pct = totalWorkingHours > 0 ? chartData[i] / totalWorkingHours * 100 : 0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: chartColors[i],
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              chartLabels[i],
                              style: const TextStyle(
                                fontSize: _fontSizeSmall,
                                fontWeight: FontWeight.w500,
                                color: _inkLight,
                              ),
                            ),
                          ),
                          Text(
                            '${pct.toStringAsFixed(0)}%',
                            style: TextStyle(
                              fontSize: _fontSizeSmall,
                              fontWeight: FontWeight.w700,
                              color: chartColors[i],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _formatHours(chartData[i]),
                            style: const TextStyle(
                              fontSize: _fontSizeSmall,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTaskDistribution(Map<String, dynamic> tasks) {
    final taskEntries = tasks.entries.toList();

    List<String> taskLabels = [];
    List<double> taskValues = [];

    for (var entry in taskEntries) {
      final task = entry.value as Map<String, dynamic>;
      final lineName = task['line_name']?.toString() ?? '';
      final taskName = task['task_name']?.toString() ?? '';
      final label = lineName.isNotEmpty ? lineName : taskName;
      final hours = (task['total_hours'] as num?)?.toDouble() ?? 0.0;

      if (label.isNotEmpty && hours > 0) {
        taskLabels.add(label);
        taskValues.add(hours);
      }
    }

    if (taskValues.isEmpty || taskValues.every((v) => v == 0)) {
      return const SizedBox.shrink();
    }

    final taskColors = _generateColors(taskValues.length);
    final totalHours = taskValues.fold(0.0, (a, b) => a + b);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Task Distribution',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 20),

          // ── Big pie chart centred ────────────────────────────────────────
          Center(
            child: SizedBox(
              width: 200,
              height: 200,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size(200, 200),
                    painter: _DoughnutPainter(
                      data: taskValues,
                      colors: taskColors,
                      strokeWidth: 28,
                    ),
                  ),
                  // Centre label — total hours
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${taskLabels.length}',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: _ink,
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Tasks',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _inkLight,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatHours(totalHours),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: _inkLight,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // ── Line-name list below ─────────────────────────────────────────
          ...List.generate(taskLabels.length, (i) {
            final pct = totalHours > 0
                ? (taskValues[i] / totalHours * 100)
                : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: taskColors[i % taskColors.length],
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      taskLabels[i],
                      style: const TextStyle(
                        fontSize: _fontSizeSmall,
                        fontWeight: FontWeight.w500,
                        color: _ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${pct.toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: _fontSizeSmall,
                      fontWeight: FontWeight.w700,
                      color: taskColors[i % taskColors.length],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatHours(taskValues[i]),
                    style: const TextStyle(
                      fontSize: _fontSizeSmall,
                      fontWeight: FontWeight.w600,
                      color: _inkLight,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildGoals() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Goals Progress',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 12),
          ..._goalAssignments.map((goal) {
            final goalPct = (goal['goal_percentage'] as num?)?.toDouble() ?? 0;
            final summaryPct = (goal['summary_percentage'] as num?)?.toDouble() ?? 0;

            // Parse goal description
            String goalText = 'No goal specified';
            try {
              if (goal['goal'] != null) {
                final goalData = goal['goal'];
                if (goalData is String && goalData.isNotEmpty) {
                  final parsed = jsonDecode(goalData);
                  if (parsed is List && parsed.isNotEmpty) {
                    final descs = parsed
                        .whereType<Map>()
                        .map((e) => e['goal_data']?['description']?.toString() ?? '')
                        .where((d) => d.isNotEmpty)
                        .toList();
                    if (descs.isNotEmpty) {
                      goalText = descs.join(' • ');
                    }
                  }
                }
              }
            } catch (_) {
              goalText = goal['goal']?.toString() ?? 'No goal specified';
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    goalText,
                    style: const TextStyle(
                      fontSize: _fontSizeBase,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: _primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  'Goal',
                                  style: TextStyle(
                                    fontSize: _fontSizeSmall,
                                    fontWeight: FontWeight.w500,
                                    color: _inkLight,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${goalPct.toStringAsFixed(0)}%',
                                  style: TextStyle(
                                    fontSize: _fontSizeSmall,
                                    fontWeight: FontWeight.w700,
                                    color: _primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Container(
                              height: 4,
                              decoration: BoxDecoration(
                                color: _border,
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: FractionallySizedBox(
                                widthFactor: goalPct / 100,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: _primary,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: _success,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  'Summary',
                                  style: TextStyle(
                                    fontSize: _fontSizeSmall,
                                    fontWeight: FontWeight.w500,
                                    color: _inkLight,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${summaryPct.toStringAsFixed(0)}%',
                                  style: TextStyle(
                                    fontSize: _fontSizeSmall,
                                    fontWeight: FontWeight.w700,
                                    color: _success,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Container(
                              height: 4,
                              decoration: BoxDecoration(
                                color: _border,
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: FractionallySizedBox(
                                widthFactor: summaryPct / 100,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: _success,
                                    borderRadius: BorderRadius.circular(2),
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
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildShimmer() => const Center(
    child: CircularProgressIndicator(
      valueColor: AlwaysStoppedAnimation<Color>(_accent),
    ),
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
              onTap: _loadProgress,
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
            child: const Icon(
              Icons.assignment_outlined,
              color: _accent,
              size: 40,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'No Data Available',
            style: TextStyle(
              fontSize: _fontSizeLarge,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'No timesheet data for $_displayDate',
            style: const TextStyle(fontSize: _fontSizeSmall, color: _inkLight),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DOUGHNUT PAINTER
// ─────────────────────────────────────────────────────────────────────────────
class _DoughnutPainter extends CustomPainter {
  final List<double> data;
  final List<Color> colors;
  final double strokeWidth;

  _DoughnutPainter({
    required this.data,
    required this.colors,
    this.strokeWidth = 14.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final total = data.reduce((a, b) => a + b);
    if (total == 0) return;

    final rect = Offset.zero & size;

    double startAngle = -90 * (3.14159265 / 180);

    for (int i = 0; i < data.length; i++) {
      final sweepAngle = (data[i] / total) * 2 * 3.14159265;
      final paint = Paint()
        ..color = colors[i % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        rect,
        startAngle,
        sweepAngle,
        false,
        paint,
      );
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}