// lib/screens/employee_sop/employee_daily_report_screen.dart
// MERGED: Includes TimeSheet Progress UI as the first tab (Tab 0 = Progress).
// Tabs: Progress | Snapshot | History | Tasks | Merges | Exceeded | Stats
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

class EmployeeDailyReportScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  final String? initialReportDate;

  const EmployeeDailyReportScreen({
    super.key,
    required this.employee,
    String? reportDate,
  }) : initialReportDate = reportDate;

  @override
  State<EmployeeDailyReportScreen> createState() =>
      _EmployeeDailyReportScreenState();
}

class _EmployeeDailyReportScreenState extends State<EmployeeDailyReportScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();

  Map<String, dynamic>? _report;
  bool _isLoading = true;
  String _errorMessage = '';

  late TabController _tabController;
  late DateTime _selectedDate;

  // ── Date helpers ──────────────────────────────────────────────────────────
  String get _formattedDate =>
      '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';

  String get _displayDate {
    const months = [
      'Jan','Feb','Mar','Apr','May','Jun',
      'Jul','Aug','Sep','Oct','Nov','Dec',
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

  // ── Design tokens ─────────────────────────────────────────────────────────
  static const Color _white      = Color(0xFFFFFFFF);
  static const Color _accent     = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink        = Color(0xFF111318);
  static const Color _inkLight   = Color(0xFF6B7280);
  static const Color _surface    = Color(0xFFF2F4FA);
  static const Color _border     = Color(0xFFE4E8F0);
  static const Color _success    = Color(0xFF10B981);
  static const Color _successSoft= Color(0xFFD1FAE5);
  static const Color _danger     = Color(0xFFEF4444);
  static const Color _dangerSoft = Color(0xFFFFE4E4);
  static const Color _warning    = Color(0xFFF59E0B);
  static const Color _warningSoft= Color(0xFFFEF3C7);
  static const Color _gap        = Color(0xFFFFEA00);
  static const Color _gapSoft    = Color(0xFFFFFDE7);
  static const Color _orange     = Color(0xFFFF6B35);
  static const Color _teal       = Color(0xFF14B8A6);
  static const Color _purple     = Color(0xFF8B5CF6);
  static const Color _purpleSoft = Color(0xFFEDE9FE);
  static const Color _primary    = Color(0xFF6366F1);
  static const Color _skyBlue    = Color(0xFF87CEEB);

  static const double _fontSizeBase   = 13;
  static const double _fontSizeSmall  = 11;
  static const double _fontSizeMedium = 14;
  static const double _fontSizeLarge  = 16;

  // ── Timesheet-progress derived data ──────────────────────────────────────
  Map<String, dynamic> get _tsProgress =>
      (_report?['timesheet_progress'] as Map?)?.cast<String, dynamic>() ?? {};

  Map<String, dynamic> get _tsDailyAnalytics {
    final list = _tsProgress['daily_analytics'] as List?;
    if (list == null || list.isEmpty) return {};
    final first = list.first;
    return first is Map ? Map<String, dynamic>.from(first) : {};
  }

  Map<String, dynamic> get _tsOverallHours {
    final oa = _tsProgress['overall_analytics'];
    if (oa is Map) {
      final hs = oa['hours_summary'];
      if (hs is Map) return Map<String, dynamic>.from(hs);
    }
    return {};
  }

  List<Map<String, dynamic>> get _tsGoals =>
      (_tsProgress['goal_assignments'] as List?)
          ?.whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList() ?? [];

  @override
  void initState() {
    super.initState();
    final raw = widget.initialReportDate;
    if (raw != null && raw.isNotEmpty) {
      _selectedDate = DateTime.tryParse(raw) ?? DateTime.now();
    } else {
      _selectedDate = DateTime.now();
    }
    // 7 tabs: Progress | Snapshot | History | Tasks | Merges | Exceeded | Stats
    _tabController = TabController(length: 7, vsync: this);
    _loadReport();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ── Date navigation ───────────────────────────────────────────────────────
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
      setState(() => _selectedDate = picked);
      _loadReport();
    }
  }

  void _goToPreviousDate() {
    HapticFeedback.lightImpact();
    setState(() => _selectedDate = _selectedDate.subtract(const Duration(days: 1)));
    _loadReport();
  }

  void _goToNextDate() {
    if (_isToday) return;
    HapticFeedback.lightImpact();
    final next     = _selectedDate.add(const Duration(days: 1));
    final today    = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final nextOnly  = DateTime(next.year,  next.month,  next.day);
    if (nextOnly.isAfter(todayOnly)) return;
    setState(() => _selectedDate = next);
    _loadReport();
  }

  // ── API ───────────────────────────────────────────────────────────────────
  Future<void> _loadReport() async {
    if (!mounted) return;
    setState(() {
      _isLoading    = true;
      _errorMessage = '';
    });
    try {
      final response = await _apiService.callApi(
        requestTag: 'get_employee_daily_report',
        vcon: {
          'employee_id': widget.employee['employee_id'],
          'report_date': _formattedDate,
        },
        requireAuth: true,
      );
      if (!mounted) return;

      final content = response['content'];
      final report  = content is Map ? content['report'] : null;

      setState(() {
        _report       = report is Map ? Map<String, dynamic>.from(report) : null;
        _isLoading    = false;
        if (_report == null) _errorMessage = 'No report data available.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading    = false;
      });
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  Map<String, dynamic> get _summary =>
      (_report?['summary'] as Map?)?.cast<String, dynamic>() ?? {};

  List<Map<String, dynamic>> get _timeline =>
      ((_report?['timeline_ledger']?['worked_slots']) as List?)
          ?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];

  List<Map<String, dynamic>> get _gaps =>
      ((_report?['timeline_ledger']?['unreported_gaps']) as List?)
          ?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];

  List<Map<String, dynamic>> get _tasks =>
      ((_report?['task_breakdown']) as List?)
          ?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];

  List<Map<String, dynamic>> get _missedTasks =>
      ((_report?['missed_sop_tasks']) as List?)
          ?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];

  List<Map<String, dynamic>> get _lineBreakdown =>
      ((_report?['line_breakdown']) as List?)
          ?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];

  List<Map<String, dynamic>> get _scores =>
      ((_report?['score_ledger']) as List?)
          ?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];

  Map<String, dynamic> get _overlapAnalysis =>
      (_report?['overlap_analysis'] as Map?)?.cast<String, dynamic>() ?? {};

  List<Map<String, dynamic>> get _overlaps =>
      ((_overlapAnalysis['overlaps']) as List?)
          ?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];

  Map<String, dynamic> get _overrunAnalysis =>
      (_report?['overrun_analysis'] as Map?)?.cast<String, dynamic>() ?? {};

  List<Map<String, dynamic>> get _overruns =>
      ((_overrunAnalysis['overruns']) as List?)
          ?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() ?? [];

  int _toMin(String t) {
    final p = t.split(':');
    if (p.length < 2) return 0;
    return (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
  }

  Color _typeColor(String type) => type == 'sop' ? _accent : _orange;
  Color _typeBg(String type)    => type == 'sop' ? _accentSoft : _orange.withOpacity(0.1);

  String _formatHours(dynamic hours) {
    if (hours == null) return '0 hr 0 mins';
    final num h = (hours is num) ? hours : double.tryParse(hours.toString()) ?? 0;
    final hrs  = h.floor();
    final mins = ((h - hrs) * 60).round();
    if (mins == 60) return '${hrs + 1} hr 0 mins';
    return '$hrs hr $mins mins';
  }

  List<Color> _tsGenerateColors(int count) {
    const colors = [
      _skyBlue, _accent, _success, _warning, _danger,
      _purple, _teal, _orange, _primary,
    ];
    return List.generate(count, (i) => colors[i % colors.length]);
  }

  String _fmtMins(int mins) {
    if (mins <= 0) return '0m';
    final h = mins ~/ 60;
    final m = mins % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final empName =
        widget.employee['employee_name'] as String? ??
            widget.employee['employee_id'] as String? ??
            '';

    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(empName),
            if (!_isLoading && _errorMessage.isEmpty && _report != null)
              _buildTabBar(),
            Expanded(
              child: _isLoading
                  ? _buildShimmer()
                  : _errorMessage.isNotEmpty
                  ? _buildError()
                  : _report == null
                  ? _buildEmpty()
                  : TabBarView(
                controller: _tabController,
                physics: const BouncingScrollPhysics(),
                children: [
                  _buildProgressTab(),   // NEW — Tab 0
                  _buildOverviewTab(),   // Tab 1
                  _buildTimelineTab(),   // Tab 2
                  _buildTasksTab(),      // Tab 3
                  _buildOverlapsTab(),   // Tab 4
                  _buildOverrunsTab(),   // Tab 5
                  _buildScoresTab(),     // Tab 6
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── App Bar ───────────────────────────────────────────────────────────────
  Widget _buildAppBar(String empName) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 4),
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
            child: const Icon(Icons.bar_chart_rounded, color: _white, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Daily Report',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  empName,
                  style: const TextStyle(fontSize: 10.5, color: _inkLight),
                  overflow: TextOverflow.ellipsis,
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
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(Icons.chevron_left_rounded, size: 16, color: _accent),
                ),
              ),
              const SizedBox(width: 5),
              GestureDetector(
                onTap: _pickDate,
                child: Text(
                  _displayDate,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 5),
              if (!_isToday)
                GestureDetector(
                  onTap: _goToNextDate,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.chevron_right_rounded, size: 16, color: _accent),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              _loadReport();
            },
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.refresh_rounded, color: _accent, size: 17),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      color: _white,
      child: TabBar(
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        labelColor: _accent,
        unselectedLabelColor: _inkLight,
        indicatorColor: _accent,
        indicatorWeight: 2.5,
        labelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
        tabs: const [
          Tab(text: 'Progress'),  // NEW first tab
          Tab(text: 'Snapshot'),
          Tab(text: 'History'),
          Tab(text: 'Tasks'),
          Tab(text: 'Merges'),
          Tab(text: 'Exceeded'),
          Tab(text: 'Stats'),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 0: PROGRESS  (TimeSheet Progress UI — kept intact from original screen)
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildProgressTab() {
    final da = _tsDailyAnalytics;
    if (da.isEmpty) {
      return _buildEmpty();
    }

    final reportedHours      = da['reported_hours']   as num? ?? 0;
    final productiveHours    = da['productive_hours'] as num? ?? 0;
    final othersHours        = da['others_hours']     as num? ?? 0;
    final unreportedHours    = da['unreported_hours'] as num? ?? 0;
    final productivityPct    = _tsOverallHours['productive_percentage_of_8hrs'] ??
        _tsOverallHours['productivity_percentage'] ?? 0;
    final totalWorkingHours  = da['total_working_hours'] as num? ?? 9;

    // tasks map
    final tasksRaw = da['tasks'];
    Map<String, dynamic> tasksMap = {};
    if (tasksRaw is Map<String, dynamic>) {
      tasksMap = tasksRaw;
    } else if (tasksRaw is Map) {
      tasksMap = Map<String, dynamic>.from(tasksRaw);
    } else if (tasksRaw is List) {
      for (int i = 0; i < tasksRaw.length; i++) {
        final task = tasksRaw[i];
        if (task is Map) tasksMap['task_$i'] = Map<String, dynamic>.from(task);
      }
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _tsBuildStatsRow(
            reportedHours:     reportedHours,
            productiveHours:   productiveHours,
            productivityPct:   productivityPct,
            totalWorkingHours: totalWorkingHours,
            unreportedHours:   unreportedHours,
          ),
          const SizedBox(height: 16),
          if (reportedHours > 0 || productiveHours > 0 || othersHours > 0)
            _tsBuildHoursDistribution(
              productiveHours:   productiveHours,
              othersHours:       othersHours,
              unreportedHours:   unreportedHours,
              totalWorkingHours: totalWorkingHours,
            ),
          const SizedBox(height: 16),
          if (tasksMap.isNotEmpty) _tsBuildTaskDistribution(tasksMap),
          const SizedBox(height: 16),
          if (_tsGoals.isNotEmpty) _tsBuildGoals(),
        ],
      ),
    );
  }

  Widget _tsBuildStatsRow({
    required num reportedHours,
    required num productiveHours,
    required num productivityPct,
    required num totalWorkingHours,
    required num unreportedHours,
  }) {
    return Row(
      children: [
        Expanded(child: _tsStatCard(
          icon: Icons.access_time_rounded,
          label: 'Total',
          value: _formatHours(reportedHours),
          color: _accent,
          subText: 'of ${totalWorkingHours}h',
        )),
        const SizedBox(width: 8),
        Expanded(child: _tsStatCard(
          icon: Icons.work_rounded,
          label: 'Productive',
          value: _formatHours(productiveHours),
          color: _skyBlue,
          subText: '${totalWorkingHours > 0 ? ((productiveHours / totalWorkingHours) * 100).toStringAsFixed(0) : 0}%',
        )),
        const SizedBox(width: 8),
        Expanded(child: _tsStatCard(
          icon: Icons.trending_up_rounded,
          label: 'Score',
          value: '${(productivityPct as num?)?.toStringAsFixed(1) ?? '0'}%',
          color: _success,
          subText: '8h base',
        )),
        const SizedBox(width: 8),
        Expanded(child: _tsStatCard(
          icon: Icons.hourglass_empty_rounded,
          label: 'Unreported',
          value: _formatHours(unreportedHours),
          color: _danger,
          subText: '${totalWorkingHours > 0 ? ((unreportedHours / totalWorkingHours) * 100).toStringAsFixed(0) : 0}%',
        )),
      ],
    );
  }

  Widget _tsStatCard({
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
          Text(label,
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: _inkLight),
              maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(value,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color),
              maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
          Text(subText,
              style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w500, color: _inkLight),
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _tsBuildHoursDistribution({
    required num productiveHours,
    required num othersHours,
    required num unreportedHours,
    required num totalWorkingHours,
  }) {
    final chartData   = [productiveHours.toDouble(), othersHours.toDouble(), unreportedHours.toDouble()];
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
          const Text('Hours Distribution',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 100,
                height: 100,
                child: CustomPaint(
                  painter: _DoughnutPainter(data: chartData, colors: chartColors),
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
                          Container(width: 10, height: 10,
                              decoration: BoxDecoration(color: chartColors[i], shape: BoxShape.circle)),
                          const SizedBox(width: 8),
                          Expanded(child: Text(chartLabels[i],
                              style: const TextStyle(fontSize: _fontSizeSmall, fontWeight: FontWeight.w500, color: _inkLight))),
                          Text('${pct.toStringAsFixed(0)}%',
                              style: TextStyle(fontSize: _fontSizeSmall, fontWeight: FontWeight.w700, color: chartColors[i])),
                          const SizedBox(width: 8),
                          Text(_formatHours(chartData[i]),
                              style: const TextStyle(fontSize: _fontSizeSmall, fontWeight: FontWeight.w600, color: _ink)),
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

  Widget _tsBuildTaskDistribution(Map<String, dynamic> tasks) {
    final taskEntries = tasks.entries.toList();
    List<String> taskLabels = [];
    List<double> taskValues = [];

    for (var entry in taskEntries) {
      final task     = entry.value as Map<String, dynamic>;
      final lineName = task['line_name']?.toString() ?? '';
      final taskName = task['task_name']?.toString() ?? '';
      final label    = lineName.isNotEmpty ? lineName : taskName;
      final hours    = (task['total_hours'] as num?)?.toDouble() ?? 0.0;
      if (label.isNotEmpty && hours > 0) {
        taskLabels.add(label);
        taskValues.add(hours);
      }
    }

    if (taskValues.isEmpty || taskValues.every((v) => v == 0)) return const SizedBox.shrink();

    final taskColors = _tsGenerateColors(taskValues.length);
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
          const Text('Task Distribution',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 20),
          Center(
            child: SizedBox(
              width: 200, height: 200,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size(200, 200),
                    painter: _DoughnutPainter(data: taskValues, colors: taskColors, strokeWidth: 28),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${taskLabels.length}',
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: _ink, height: 1.0)),
                      const SizedBox(height: 2),
                      const Text('Tasks',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _inkLight, letterSpacing: 0.4)),
                      const SizedBox(height: 4),
                      Text(_formatHours(totalHours),
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: _inkLight)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          ...List.generate(taskLabels.length, (i) {
            final pct = totalHours > 0 ? (taskValues[i] / totalHours * 100) : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Container(width: 12, height: 12,
                      decoration: BoxDecoration(color: taskColors[i % taskColors.length], shape: BoxShape.circle)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(taskLabels[i],
                      style: const TextStyle(fontSize: _fontSizeSmall, fontWeight: FontWeight.w500, color: _ink),
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 8),
                  Text('${pct.toStringAsFixed(0)}%',
                      style: TextStyle(fontSize: _fontSizeSmall, fontWeight: FontWeight.w700, color: taskColors[i % taskColors.length])),
                  const SizedBox(width: 8),
                  Text(_formatHours(taskValues[i]),
                      style: const TextStyle(fontSize: _fontSizeSmall, fontWeight: FontWeight.w600, color: _inkLight)),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _tsBuildGoals() {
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
          const Text('Goals Progress',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 12),
          ..._tsGoals.map((goal) {
            final goalPct    = (goal['goal_percentage']    as num?)?.toDouble() ?? 0;
            final summaryPct = (goal['summary_percentage'] as num?)?.toDouble() ?? 0;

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
                    if (descs.isNotEmpty) goalText = descs.join(' • ');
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
                  Text(goalText,
                      style: const TextStyle(fontSize: _fontSizeBase, fontWeight: FontWeight.w600, color: _ink),
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Container(width: 8, height: 8,
                                  decoration: const BoxDecoration(color: _primary, shape: BoxShape.circle)),
                              const SizedBox(width: 6),
                              const Text('Goal',
                                  style: TextStyle(fontSize: _fontSizeSmall, fontWeight: FontWeight.w500, color: _inkLight)),
                              const SizedBox(width: 8),
                              Text('${goalPct.toStringAsFixed(0)}%',
                                  style: const TextStyle(fontSize: _fontSizeSmall, fontWeight: FontWeight.w700, color: _primary)),
                            ]),
                            const SizedBox(height: 2),
                            Container(
                              height: 4,
                              decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(2)),
                              child: FractionallySizedBox(
                                widthFactor: goalPct / 100,
                                child: Container(
                                    decoration: BoxDecoration(color: _primary, borderRadius: BorderRadius.circular(2))),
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
                            Row(children: [
                              Container(width: 8, height: 8,
                                  decoration: const BoxDecoration(color: _success, shape: BoxShape.circle)),
                              const SizedBox(width: 6),
                              const Text('Summary',
                                  style: TextStyle(fontSize: _fontSizeSmall, fontWeight: FontWeight.w500, color: _inkLight)),
                              const SizedBox(width: 8),
                              Text('${summaryPct.toStringAsFixed(0)}%',
                                  style: const TextStyle(fontSize: _fontSizeSmall, fontWeight: FontWeight.w700, color: _success)),
                            ]),
                            const SizedBox(height: 2),
                            Container(
                              height: 4,
                              decoration: BoxDecoration(color: _border, borderRadius: BorderRadius.circular(2)),
                              child: FractionallySizedBox(
                                widthFactor: summaryPct / 100,
                                child: Container(
                                    decoration: BoxDecoration(color: _success, borderRadius: BorderRadius.circular(2))),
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

  Widget _buildOverviewTab() {
    final s = _summary;
    final totalTasks = s['total_tasks'] as int? ?? 0;
    final sopTasks = s['total_sop_tasks'] as int? ?? 0;
    final nonSopTasks = s['total_non_sop_tasks'] as int? ?? 0;
    final approvedTasks = s['total_approved_tasks'] as int? ?? 0;
    final missedSop = s['total_missed_sop_tasks'] as int? ?? 0;
    final hoursWorked = s['total_hours_worked'] as String? ?? '0:00';
    final unreportedDuration =
        s['total_unreported_duration'] as String? ?? '0h';
    final approvalRate = (s['approval_rate_pct'] as num?)?.toDouble() ?? 0;
    final avgReportedScore = (s['avg_reported_score'] as num?)?.toDouble() ?? 0;
    final avgApprovedScore = (s['avg_approved_score'] as num?)?.toDouble() ?? 0;

    // Overlap + overrun summary
    final overlapCount = s['total_overlap_tasks'] as int? ?? 0;
    final overrunCount = s['total_overrun_tasks'] as int? ?? 0;
    final overrunMin = s['total_overrun_minutes'] as int? ?? 0;

    final shiftStart = _report?['shift_window']?['start'] as String? ?? '08:00';
    final shiftEnd = _report?['shift_window']?['end'] as String? ?? '20:00';
    final shiftDuration =
        _report?['shift_window']?['total_duration'] as String? ?? '12h';

    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      children: [
        // ── Shift Window ───────────────────────────────────────────────────
        _sectionLabel('Shift Window'),
        const SizedBox(height: 8),
        _buildShiftCard(
          shiftStart,
          shiftEnd,
          shiftDuration,
          hoursWorked,
          unreportedDuration,
        ),
        const SizedBox(height: 14),

        // ── Quick Stats ────────────────────────────────────────────────────
        _sectionLabel('Task Summary'),
        const SizedBox(height: 8),
        Row(
          children: [
            _statCard(
              'Total Tasks',
              totalTasks.toString(),
              Icons.task_alt_rounded,
              _accent,
              _accentSoft,
            ),
            const SizedBox(width: 8),
            _statCard(
              'SOP Tasks',
              sopTasks.toString(),
              Icons.checklist_rounded,
              _purple,
              _purpleSoft,
            ),
            const SizedBox(width: 8),
            _statCard(
              'Non-SOP',
              nonSopTasks.toString(),
              Icons.article_rounded,
              _orange,
              _orange.withOpacity(0.1),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _statCard(
              'Approved',
              approvedTasks.toString(),
              Icons.verified_rounded,
              _success,
              _successSoft,
            ),
            const SizedBox(width: 8),
            _statCard(
              'Missed SOP',
              missedSop.toString(),
              Icons.cancel_rounded,
              _danger,
              _dangerSoft,
            ),
            const SizedBox(width: 8),
            _statCard(
              'Approval %',
              '${approvalRate.toStringAsFixed(0)}%',
              Icons.percent_rounded,
              approvalRate >= 50 ? _success : _danger,
              approvalRate >= 50 ? _successSoft : _dangerSoft,
            ),
          ],
        ),
        const SizedBox(height: 8),
        // ── Overlap + Overrun row ──────────────────────────────────────────
        Row(
          children: [
            _statCard(
              'Overlaps',
              overlapCount.toString(),
              Icons.call_merge_rounded,
              _warning,
              _warningSoft,
            ),
            const SizedBox(width: 8),
            _statCard(
              'Overruns',
              overrunCount.toString(),
              Icons.timer_off_rounded,
              _danger,
              _dangerSoft,
            ),
            const SizedBox(width: 8),
            _statCard(
              'Overrun Time',
              '${overrunMin}m',
              Icons.hourglass_bottom_rounded,
              _orange,
              _orange.withOpacity(0.1),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // ── Score Summary ──────────────────────────────────────────────────
        _sectionLabel('Performance Scores'),
        const SizedBox(height: 8),
        _buildScoreSummaryCard(
          avgReportedScore,
          avgApprovedScore,
          approvalRate,
        ),
        const SizedBox(height: 14),

        // ── SOP vs Non-SOP Bar Chart ───────────────────────────────────────
        _sectionLabel('Task Type Breakdown'),
        const SizedBox(height: 8),
        _buildTypeBreakdownCard(sopTasks, nonSopTasks, totalTasks),
        const SizedBox(height: 14),

        // ── Line-wise Distribution ─────────────────────────────────────────
        _sectionLabel('Line-wise Time Distribution'),
        const SizedBox(height: 8),
        _buildLineDistributionCard(),
        const SizedBox(height: 14),

        // ── Missed SOP Tasks ───────────────────────────────────────────────
        if (_missedTasks.isNotEmpty) ...[
          _sectionLabel('Missed SOP Tasks'),
          const SizedBox(height: 8),
          _buildMissedTasksCard(),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _buildShiftCard(
      String start,
      String end,
      String duration,
      String worked,
      String unreported,
      ) {
    final workedMin = _summary['total_worked_minutes'] as int? ?? 0;
    final totalMin = _report?['shift_window']?['total_minutes'] as int? ?? 720;
    final workedPct = totalMin > 0 ? workedMin / totalMin : 0.0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(),
      child: Column(
        children: [
          Row(
            children: [
              _shiftPill(Icons.play_arrow_rounded, start, 'Start', _success),
              const Spacer(),
              _shiftPill(Icons.stop_rounded, end, 'End', _danger),
              const Spacer(),
              _shiftPill(Icons.timer_outlined, duration, 'Shift', _accent),
              const Spacer(),
              _shiftPill(Icons.work_outline_rounded, worked, 'Worked', _teal),
            ],
          ),
          const SizedBox(height: 12),
          // Progress bar
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Coverage',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _inkLight,
                    ),
                  ),
                  Text(
                    '${(workedPct * 100).toStringAsFixed(0)}% of shift reported',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Stack(
                  children: [
                    Container(height: 10, color: _gapSoft),
                    FractionallySizedBox(
                      widthFactor: workedPct.clamp(0.0, 1.0),
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_success, _teal],
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$unreported unreported',
                style: const TextStyle(fontSize: 10.5, color: _gap),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _shiftPill(IconData icon, String value, String label, Color color) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 9.5, color: _inkLight)),
      ],
    );
  }

  Widget _statCard(
      String label,
      String value,
      IconData icon,
      Color color,
      Color bg,
      ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: _cardDeco(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 14, color: color),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: color,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9.5,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScoreSummaryCard(
      double reported,
      double approved,
      double approvalRate,
      ) {
    final diff = approved - reported;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(),
      child: Column(
        children: [
          Row(
            children: [
              _scorePill('Avg Reported', reported, _accent),
              const SizedBox(width: 8),
              _scorePill('Avg Approved', approved, _success),
              const SizedBox(width: 8),
              _scorePill('Diff', diff, diff >= 0 ? _success : _danger),
            ],
          ),
          const SizedBox(height: 12),
          _buildHorizontalBar('Reported Score', reported, 100, _accent),
          const SizedBox(height: 6),
          _buildHorizontalBar('Approved Score', approved, 100, _success),
        ],
      ),
    );
  }

  Widget _scorePill(String label, double value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.07),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          children: [
            Text(
              value >= 0 ? value.toStringAsFixed(1) : value.toStringAsFixed(1),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: color,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 9.5,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHorizontalBar(
      String label,
      double value,
      double max,
      Color color,
      ) {
    final pct = (value / max).clamp(0.0, 1.0);
    return Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(
            label,
            style: const TextStyle(fontSize: 10.5, color: _inkLight),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: Stack(
              children: [
                Container(height: 8, color: _surface),
                FractionallySizedBox(
                  widthFactor: pct,
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${value.toStringAsFixed(1)}',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildTypeBreakdownCard(int sop, int nonSop, int total) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(),
      child: Column(
        children: [
          // Segmented bar
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: [
                if (sop > 0)
                  Flexible(
                    flex: sop,
                    child: Container(
                      height: 22,
                      color: _accent,
                      alignment: Alignment.center,
                      child: Text(
                        'SOP',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: _white,
                        ),
                      ),
                    ),
                  ),
                if (nonSop > 0)
                  Flexible(
                    flex: nonSop,
                    child: Container(
                      height: 22,
                      color: _orange,
                      alignment: Alignment.center,
                      child: Text(
                        'Non-SOP',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: _white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _legendDot(
                _accent,
                'SOP Tasks',
                '$sop (${total > 0 ? (sop * 100 ~/ total) : 0}%)',
              ),
              const SizedBox(width: 16),
              _legendDot(
                _orange,
                'Non-SOP Tasks',
                '$nonSop (${total > 0 ? (nonSop * 100 ~/ total) : 0}%)',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label, String value) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 10.5, color: _inkLight),
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLineDistributionCard() {
    final lines = _lineBreakdown;
    if (lines.isEmpty) return const SizedBox.shrink();
    final maxMin = lines
        .map((l) => l['total_minutes'] as int? ?? 0)
        .fold(0, max);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(),
      child: Column(
        children:
        lines.map((line) {
          final name = line['line_name'] as String? ?? '';
          final mins = line['total_minutes'] as int? ?? 0;
          final duration = line['duration'] as String? ?? '';
          final pct = maxMin > 0 ? mins / maxMin : 0.0;
          final color = _lineColor(name);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 95,
                  child: Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: _ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: Stack(
                      children: [
                        Container(height: 14, color: _surface),
                        FractionallySizedBox(
                          widthFactor: pct.clamp(0.0, 1.0),
                          child: Container(
                            height: 14,
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.85),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  duration,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Color _lineColor(String name) {
    final colors = [
      _accent,
      _orange,
      _teal,
      _purple,
      _success,
      _warning,
      _danger,
    ];
    return colors[name.hashCode.abs() % colors.length];
  }

  Widget _buildMissedTasksCard() {
    return Container(
      decoration: _cardDeco(),
      child: Column(
        children:
        _missedTasks.asMap().entries.map((entry) {
          final i = entry.key;
          final task = entry.value;
          final name = task['task_name'] as String? ?? '';
          final start = task['scheduled_start'] as String? ?? '';
          final end = task['scheduled_end'] as String? ?? '';
          final duration = task['duration'] as String? ?? '';
          final isLast = i == _missedTasks.length - 1;
          return Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 11,
            ),
            decoration: BoxDecoration(
              border:
              isLast
                  ? null
                  : const Border(
                bottom: BorderSide(color: _border, width: 0.5),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: _danger,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _dangerSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$start–$end · $duration',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: _danger,
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 2: TIMELINE
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildTimelineTab() {
    final shiftStart = _toMin(
      _report?['shift_window']?['start'] as String? ?? '08:00',
    );
    final shiftEnd = _toMin(
      _report?['shift_window']?['end'] as String? ?? '20:00',
    );
    final totalMin = shiftEnd - shiftStart;

    // merge worked slots + gaps for display
    final allSlots = <Map<String, dynamic>>[];
    for (final s in _timeline) {
      allSlots.add({...s, '_is_gap': false});
    }
    for (final g in _gaps) {
      final dur = g['duration_minutes'] as int? ?? 0;
      if (dur > 2) allSlots.add({...g, '_is_gap': true});
    }
    allSlots.sort(
          (a, b) => _toMin(
        a['start'] as String? ?? '',
      ).compareTo(_toMin(b['start'] as String? ?? '')),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      children: [
        // ── Visual timeline bar ─────────────────────────────────────────────
        _sectionLabel(
          'Visual Timeline (${_report?['shift_window']?['start']} – ${_report?['shift_window']?['end']})',
        ),
        const SizedBox(height: 8),
        _buildVisualTimelineBar(shiftStart, totalMin),
        const SizedBox(height: 14),

        // ── Slot-by-slot list ───────────────────────────────────────────────
        _sectionLabel('Chronological View'),
        const SizedBox(height: 8),
        ...allSlots.map((slot) {
          final isGap = slot['_is_gap'] as bool? ?? false;
          return _buildTimelineSlotCard(slot, isGap);
        }),
        const SizedBox(height: 8),
        // Gap summary
        _buildGapSummaryCard(),
      ],
    );
  }

  Widget _buildVisualTimelineBar(int shiftStart, int totalMin) {
    if (totalMin <= 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (ctx, constraints) {
              final width = constraints.maxWidth;
              return Column(
                children: [
                  // ── Main bar ───────────────────────────────────────────────
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      height: 46,
                      child: Stack(
                        children: [
                          // Background = grey (outside shift)
                          Container(color: _border.withOpacity(0.5)),
                          // Explicit yellow gap segments
                          ..._gaps.map((gap) {
                            final gapDur = gap['duration_minutes'] as int? ?? 0;
                            if (gapDur < 1) return const SizedBox.shrink();
                            final s = _toMin(gap['start'] as String? ?? '');
                            final e = _toMin(gap['end'] as String? ?? '');
                            final left = ((s - shiftStart) / totalMin * width)
                                .clamp(0.0, width);
                            final w = ((e - s) / totalMin * width).clamp(
                              1.5,
                              width,
                            );
                            return Positioned(
                              left: left,
                              width: w,
                              top: 0,
                              bottom: 0,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: _gap.withOpacity(0.55),
                                  border: Border(
                                    left: BorderSide(
                                      color: _gap.withOpacity(0.8),
                                      width: 1,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                          // Worked task segments
                          ..._timeline.map((slot) {
                            final s = _toMin(slot['start'] as String? ?? '');
                            final e = _toMin(slot['end'] as String? ?? '');
                            final left = ((s - shiftStart) / totalMin * width)
                                .clamp(0.0, width);
                            final w = ((e - s) / totalMin * width).clamp(
                              2.0,
                              width,
                            );
                            final type = slot['type'] as String? ?? 'non_sop';
                            final isOverlap =
                                slot['is_overlap'] as bool? ?? false;
                            final color = type == 'sop' ? _accent : _orange;
                            return Positioned(
                              left: left,
                              width: w,
                              top: 0,
                              bottom: 0,
                              child: Container(
                                decoration: BoxDecoration(
                                  color:
                                  isOverlap
                                      ? _warning.withOpacity(0.9)
                                      : color.withOpacity(0.88),
                                  border:
                                  isOverlap
                                      ? Border.all(
                                    color: _warning,
                                    width: 1,
                                  )
                                      : null,
                                ),
                              ),
                            );
                          }),
                          // Tick marks every hour
                          ...List.generate((totalMin ~/ 60) + 1, (i) {
                            final tickLeft = (i * 60 / totalMin * width).clamp(
                              0.0,
                              width,
                            );
                            return Positioned(
                              left: tickLeft,
                              top: 0,
                              bottom: 0,
                              width: 1,
                              child: Container(
                                color: Colors.white.withOpacity(0.35),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  // Hour markers
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(((totalMin / 60) + 1).ceil(), (i) {
                      final hour = (shiftStart ~/ 60) + i;
                      return Text(
                        '${hour.toString().padLeft(2, '0')}:00',
                        style: const TextStyle(fontSize: 8.5, color: _inkLight),
                      );
                    }),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          // ── Legend ─────────────────────────────────────────────────────
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _legendDotSmall(_accent, 'SOP Task'),
              _legendDotSmall(_orange, 'Non-SOP Task'),
              _legendDotSmall(_gap, 'Unreported Gap'),
              if (_overlapAnalysis['has_overlaps'] == true)
                _legendDotSmall(_warning.withOpacity(0.9), 'Overlap'),
            ],
          ),
          // ── Gap summary inline ─────────────────────────────────────────
          if (_gaps.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: _gapSoft,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _gap.withOpacity(0.5)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: _gap,
                    size: 14,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '${_gaps.length} unreported gaps · '
                          '${_summary['total_unreported_duration'] ?? '0m'} total '
                          '(${_summary['total_unreported_minutes'] ?? 0} mins)',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF9B8B00),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _legendDotSmall(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: _border, width: 0.5),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 10, color: _inkLight)),
      ],
    );
  }

  Widget _buildTimelineSlotCard(Map<String, dynamic> slot, bool isGap) {
    final start = slot['start'] as String? ?? '';
    final end = slot['end'] as String? ?? '';
    final duration =
        slot['duration'] as String? ??
            slot['duration_minutes']?.toString() ??
            '';
    final name =
    isGap ? 'Unreported Gap' : (slot['task_name'] as String? ?? '');
    final lineName = isGap ? '' : (slot['line_name'] as String? ?? '');
    final type = isGap ? 'gap' : (slot['type'] as String? ?? 'non_sop');

    final Color color =
    isGap
        ? _gap
        : type == 'sop'
        ? _accent
        : _orange;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isGap ? _gapSoft : _border,
          width: isGap ? 1.5 : 1,
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(12),
                  bottomLeft: Radius.circular(12),
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Time column
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  start,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                Container(width: 1, height: 12, color: color.withOpacity(0.3)),
                Text(
                  end,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isGap ? const Color(0xFF9B8B00) : _ink,
                      ),
                    ),
                    if (lineName.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        lineName,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: _inkLight,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  duration,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGapSummaryCard() {
    final gapCount = _report?['timeline_ledger']?['gap_count'] as int? ?? 0;
    final unreportedMin =
        _report?['timeline_ledger']?['total_unreported_minutes'] as int? ?? 0;
    final unreportedDur =
        _summary['total_unreported_duration'] as String? ?? '0h';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _gapSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _gap.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: _gap, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$gapCount unreported gaps detected',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF9B8B00),
                  ),
                ),
                Text(
                  'Total unreported: $unreportedDur ($unreportedMin mins)',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF9B8B00),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 3: TASKS
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildTasksTab() {
    final sopTasks = _tasks.where((t) => t['type'] == 'sop').toList();
    final nonSopTasks = _tasks.where((t) => t['type'] == 'non_sop').toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      children: [
        _sectionLabel('SOP Tasks (${sopTasks.length})'),
        const SizedBox(height: 8),
        ...sopTasks.map((t) => _buildTaskCard(t)),
        const SizedBox(height: 14),
        _sectionLabel('Non-SOP Tasks (${nonSopTasks.length})'),
        const SizedBox(height: 8),
        ...nonSopTasks.map((t) => _buildTaskCard(t)),
        if (_missedTasks.isNotEmpty) ...[
          const SizedBox(height: 14),
          _sectionLabel('Missed SOP Tasks (${_missedTasks.length})'),
          const SizedBox(height: 8),
          ..._missedTasks.map((t) => _buildMissedTaskCard(t)),
        ],
      ],
    );
  }

  Widget _buildTaskCard(Map<String, dynamic> task) {
    final name = task['task_name'] as String? ?? '';
    final lineName = task['line_name'] as String? ?? '';
    final type = task['type'] as String? ?? 'non_sop';
    final isApproved = task['scores']?['is_approved'] as bool? ?? false;
    final reportedScore =
        (task['scores']?['reported_score'] as num?)?.toDouble() ?? 0;
    final approvedScore =
        (task['scores']?['approved_score'] as num?)?.toDouble() ?? 0;
    final schedule = task['schedule'] as Map?;
    final actualTime = task['actual_time'] as Map?;
    final timePairs =
        (actualTime?['time_pairs'] as List?)?.whereType<Map>().toList() ?? [];
    final onTime = schedule?['on_time'] as bool?;
    final varianceMin = schedule?['variance_minutes'] as int?;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: _cardDeco(),
      child: Column(
        children: [
          // Header row
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 0),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _typeColor(type),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      if (lineName.isNotEmpty)
                        Text(
                          lineName,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: _inkLight,
                          ),
                        ),
                    ],
                  ),
                ),
                // Approval badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isApproved ? _successSoft : _dangerSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isApproved
                            ? Icons.check_circle_rounded
                            : Icons.pending_rounded,
                        size: 10,
                        color: isApproved ? _success : _danger,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        isApproved ? 'Approved' : 'Pending',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: isApproved ? _success : _danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Time info
          if (timePairs.isNotEmpty || schedule != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    if (schedule != null) ...[
                      _taskTimeChip(
                        Icons.access_time_rounded,
                        '${schedule['scheduled_start']}–${schedule['scheduled_end']}',
                        'Scheduled',
                        _purple,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (timePairs.isNotEmpty) ...[
                      _taskTimeChip(
                        Icons.play_circle_outline_rounded,
                        '${timePairs.first['start']}–${timePairs.last['end']}',
                        'Actual',
                        _teal,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (varianceMin != null)
                      _taskTimeChip(
                        varianceMin == 0
                            ? Icons.check_rounded
                            : varianceMin > 0
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        varianceMin == 0
                            ? 'On time'
                            : '${varianceMin > 0 ? '+' : ''}${varianceMin}m',
                        'Variance',
                        varianceMin == 0
                            ? _success
                            : varianceMin > 0
                            ? _warning
                            : _danger,
                      ),
                  ],
                ),
              ),
            ),
          // Score row
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 11),
            child: Row(
              children: [
                Expanded(
                  child: _buildHorizontalBar(
                    'Reported',
                    reportedScore,
                    100,
                    _accent,
                  ),
                ),
              ],
            ),
          ),
          if (isApproved)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 11),
              child: Row(
                children: [
                  Expanded(
                    child: _buildHorizontalBar(
                      'Approved',
                      approvedScore,
                      100,
                      _success,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _taskTimeChip(IconData icon, String value, String label, Color color) {
    return Expanded(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, size: 10, color: color),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  label,
                  style: const TextStyle(fontSize: 9, color: _inkLight),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMissedTaskCard(Map<String, dynamic> task) {
    final name = task['task_name'] as String? ?? '';
    final start = task['scheduled_start'] as String? ?? '';
    final end = task['scheduled_end'] as String? ?? '';
    final duration = task['duration'] as String? ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: _dangerSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _danger.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cancel_outlined, size: 16, color: _danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _danger,
              ),
            ),
          ),
          Text(
            '$start–$end · $duration',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: _danger,
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 4: OVERLAPS
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildOverlapsTab() {
    final analysis = _overlapAnalysis;
    final hasOverlaps = analysis['has_overlaps'] as bool? ?? false;
    final overlapCount = analysis['overlap_count'] as int? ?? 0;
    final totalOverlapMins = analysis['total_overlap_minutes'] as int? ?? 0;
    final overlaps = _overlaps;

    if (!hasOverlaps || overlaps.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: _successSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: _success,
                  size: 36,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'No Overlaps Detected',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'All tasks were reported in non-overlapping time slots.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: _inkLight),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      children: [
        // Summary banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _dangerSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _danger.withOpacity(0.25)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _danger.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.layers_rounded,
                  color: _danger,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$overlapCount overlap${overlapCount > 1 ? 's' : ''} found',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _danger,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Total overlapping time: ${_fmtMins(totalOverlapMins)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: _danger.withOpacity(0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _sectionLabel('Overlap Details'),
        const SizedBox(height: 8),
        ...overlaps.asMap().entries.map(
              (entry) => _buildOverlapCard(entry.key + 1, entry.value),
        ),
      ],
    );
  }

  Widget _buildOverlapCard(int index, Map<String, dynamic> overlap) {
    final task1 = overlap['task_1'] as Map? ?? {};
    final task2 = overlap['task_2'] as Map? ?? {};
    final overlapStart = overlap['overlap_start'] as String? ?? '';
    final overlapEnd = overlap['overlap_end'] as String? ?? '';
    final overlapMins = overlap['overlap_duration_minutes'] as int? ?? 0;

    final t1Name = task1['task_name'] as String? ?? '';
    final t1Line = task1['line_name'] as String? ?? '';
    final t1Start = task1['start'] as String? ?? '';
    final t1End = task1['end'] as String? ?? '';
    final t1Type = task1['type'] as String? ?? 'non_sop';

    final t2Name = task2['task_name'] as String? ?? '';
    final t2Line = task2['line_name'] as String? ?? '';
    final t2Start = task2['start'] as String? ?? '';
    final t2End = task2['end'] as String? ?? '';
    final t2Type = task2['type'] as String? ?? 'non_sop';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _danger.withOpacity(0.3), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _dangerSoft,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(13),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _danger,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '#$index',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: _white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.layers_rounded, size: 13, color: _danger),
                const SizedBox(width: 5),
                Text(
                  'Overlap: $overlapStart – $overlapEnd',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _danger,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _danger.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _fmtMins(overlapMins),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: _danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Task pair
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                _buildOverlapTaskRow(t1Name, t1Line, t1Start, t1End, t1Type),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _dangerSoft,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: const Text(
                            'overlaps with',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: _danger,
                            ),
                          ),
                        ),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                ),
                _buildOverlapTaskRow(t2Name, t2Line, t2Start, t2End, t2Type),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverlapTaskRow(
      String name,
      String line,
      String start,
      String end,
      String type,
      ) {
    final color = type == 'sop' ? _accent : _orange;
    final bg = type == 'sop' ? _accentSoft : _orange.withOpacity(0.1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              type == 'sop' ? 'SOP' : 'NON',
              style: const TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
                color: _white,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (line.isNotEmpty)
                  Text(
                    line,
                    style: const TextStyle(fontSize: 10, color: _inkLight),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$start – $end',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 5: OVERRUNS
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildOverrunsTab() {
    final analysis = _overrunAnalysis;
    final hasOverruns = analysis['has_overruns'] as bool? ?? false;
    final overrunCount = analysis['overrun_count'] as int? ?? 0;
    final totalOverrunMin = analysis['total_overrun_minutes'] as int? ?? 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      children: [
        // Summary banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: hasOverruns ? _danger.withOpacity(0.07) : _successSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color:
              hasOverruns
                  ? _danger.withOpacity(0.25)
                  : _success.withOpacity(0.3),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color:
                  hasOverruns
                      ? _danger.withOpacity(0.12)
                      : _success.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  hasOverruns
                      ? Icons.timer_off_rounded
                      : Icons.check_circle_rounded,
                  color: hasOverruns ? _danger : _success,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasOverruns
                          ? '$overrunCount tasks overran schedule'
                          : 'No overruns today',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: hasOverruns ? _danger : _success,
                      ),
                    ),
                    if (hasOverruns)
                      Text(
                        'Total extra time: ${totalOverrunMin}m',
                        style: TextStyle(
                          fontSize: 11,
                          color: _danger.withOpacity(0.8),
                        ),
                      ),
                  ],
                ),
              ),
              if (hasOverruns) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _danger.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${totalOverrunMin}m',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: _danger,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const Text(
                        'overrun',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: _danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (_overruns.isNotEmpty) ...[
          _sectionLabel('Overrun Details (${_overruns.length})'),
          const SizedBox(height: 8),
          ..._overruns.map((overrun) => _buildOverrunCard(overrun)),
        ],
      ],
    );
  }

  Widget _buildOverrunCard(Map<String, dynamic> overrun) {
    final taskName = overrun['task_name'] as String? ?? '';
    final lineName = overrun['line_name'] as String? ?? '';
    final scheduledEnd = overrun['scheduled_end'] as String? ?? '';
    final actualEnd = overrun['actual_end'] as String? ?? '';
    final overrunMin = overrun['overrun_minutes'] as int? ?? 0;
    final affects =
        (overrun['affects'] as List?)?.whereType<Map>().toList() ?? [];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _danger.withOpacity(0.25)),
        boxShadow: [
          BoxShadow(
            color: _danger.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
            decoration: BoxDecoration(
              color: _danger.withOpacity(0.05),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
              border: Border(
                bottom: BorderSide(color: _danger.withOpacity(0.15)),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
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
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        taskName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      if (lineName.isNotEmpty)
                        Text(
                          lineName,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: _inkLight,
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _danger.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '+${overrunMin}m',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: _danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Scheduled vs Actual end
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Row(
              children: [
                _overrunTimeChip(
                  Icons.schedule_rounded,
                  scheduledEnd,
                  'Sched. End',
                  _purple,
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: _inkLight,
                ),
                const SizedBox(width: 8),
                _overrunTimeChip(
                  Icons.play_circle_outline_rounded,
                  actualEnd,
                  'Actual End',
                  _danger,
                ),
              ],
            ),
          ),
          // Affected tasks
          if (affects.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _warning,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    'Affected Tasks (${affects.length})',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _warning,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Column(
                children:
                affects.map((aff) {
                  final affMap = Map<String, dynamic>.from(aff);
                  final affName = affMap['task_name'] as String? ?? '';
                  final affStart =
                      affMap['scheduled_start'] as String? ?? '';
                  final affEnd = affMap['scheduled_end'] as String? ?? '';
                  final impact = affMap['impact_minutes'] as int? ?? 0;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 5),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _warning.withOpacity(0.07),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: _warning.withOpacity(0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.subdirectory_arrow_right_rounded,
                          size: 13,
                          color: _warning,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                affName,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                              Text(
                                '$affStart – $affEnd',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: _inkLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _danger.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '+${impact}m',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ] else
            const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _overrunTimeChip(
      IconData icon,
      String value,
      String label,
      Color color,
      ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 5),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              Text(
                label,
                style: const TextStyle(fontSize: 9, color: _inkLight),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TAB 6: SCORES
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildScoresTab() {
    final sorted = List<Map<String, dynamic>>.from(_scores)..sort((a, b) {
      final aApproved = a['is_approved'] as bool? ?? false;
      final bApproved = b['is_approved'] as bool? ?? false;
      if (aApproved && !bApproved) return -1;
      if (!aApproved && bApproved) return 1;
      return 0;
    });

    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      children: [
        // Score overview cards
        _buildScoreOverviewCards(),
        const SizedBox(height: 14),
        _sectionLabel('Task-wise Score Breakdown'),
        const SizedBox(height: 8),
        ...sorted.map((s) => _buildScoreRow(s)),
      ],
    );
  }

  Widget _buildScoreOverviewCards() {
    final avgReported =
        (_summary['avg_reported_score'] as num?)?.toDouble() ?? 0;
    final avgApproved =
        (_summary['avg_approved_score'] as num?)?.toDouble() ?? 0;
    final diff = (_summary['score_diff'] as num?)?.toDouble() ?? 0;
    final approvalRate =
        (_summary['approval_rate_pct'] as num?)?.toDouble() ?? 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _scoreBigCard('Avg Reported', avgReported, _accent),
              const SizedBox(width: 8),
              _scoreBigCard('Avg Approved', avgApproved, _success),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _scoreBigCard('Score Diff', diff, diff >= 0 ? _success : _danger),
              const SizedBox(width: 8),
              _scoreBigCard(
                'Approval Rate',
                approvalRate,
                _accent,
                suffix: '%',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _scoreBigCard(
      String label,
      double value,
      Color color, {
        String suffix = '',
      }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.07),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${value >= 0 && suffix.isEmpty && label == 'Score Diff' ? '+' : ''}${value.toStringAsFixed(1)}$suffix',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: color,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScoreRow(Map<String, dynamic> score) {
    final name = score['task_name'] as String? ?? '';
    final lineName = score['line_name'] as String? ?? '';
    final type = score['type'] as String? ?? 'non_sop';
    final isApproved = score['is_approved'] as bool? ?? false;
    final reported = (score['reported_score'] as num?)?.toDouble() ?? 0;
    final approved = (score['approved_score'] as num?)?.toDouble() ?? 0;
    final diff = (score['score_diff'] as num?)?.toDouble() ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(12),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: _typeBg(type),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  type.toUpperCase(),
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: _typeColor(type),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isApproved ? _successSoft : _dangerSoft,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  isApproved ? '✓ Approved' : '⏳ Pending',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: isApproved ? _success : _danger,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (lineName.isNotEmpty)
            Text(
              lineName,
              style: const TextStyle(fontSize: 10, color: _inkLight),
            ),
          const SizedBox(height: 8),
          // Score bars
          _buildHorizontalBar('Reported', reported, 100, _accent),
          const SizedBox(height: 4),
          if (isApproved) ...[
            _buildHorizontalBar('Approved', approved, 100, _success),
            const SizedBox(height: 4),
            Row(
              children: [
                const SizedBox(width: 90),
                Text(
                  'Diff: ${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(1)}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: diff >= 0 ? _success : _danger,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── States ────────────────────────────────────────────────────────────────
  Widget _buildShimmer() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 5,
      itemBuilder:
          (_, __) => const Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: _ShimmerCard(),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _dangerSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: _danger,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: _loadReport,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Retry',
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

  Widget _buildEmpty() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bar_chart_rounded, size: 40, color: _inkLight),
          SizedBox(height: 8),
          Text(
            'No report data available',
            style: TextStyle(fontSize: 13, color: _inkLight),
          ),
        ],
      ),
    );
  }

  // ── Shared helpers ────────────────────────────────────────────────────────
  BoxDecoration _cardDeco() => BoxDecoration(
    color: _white,
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: _border),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.03),
        blurRadius: 8,
        offset: const Offset(0, 2),
      ),
    ],
  );

  Widget _sectionLabel(String label) => Text(
    label,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w800,
      color: _inkLight,
      letterSpacing: 0.3,
    ),
  );
}
// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER CARD (same as task list)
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
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 11,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 9,
                width: 180,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 9,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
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