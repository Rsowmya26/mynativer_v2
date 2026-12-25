// lib/screens/employee_sop/employee_screen.dart
import 'package:flutter/material.dart';
import '../../services/api_service.dart';

import 'employee_task_list_screen.dart';
import 'employee_daily_report_screen.dart';
import '../../mixins/page_analytics_mixin.dart';

class EmployeesScreen extends StatefulWidget {
  const EmployeesScreen({super.key});

  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'HR';

  @override
  String getAnalyticsPageName() => 'SopReview';
  final ApiService _apiService = ApiService();

  // Data
  Map<String, dynamic> _reportData = {};
  List<_EmployeePerf> _employees = [];
  List<_EmployeePerf> _filteredEmployees = [];

  // State
  bool _isLoading = true;
  String _errorMessage = '';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  // Date — navigable, defaults to today
  DateTime _selectedDate = DateTime.now();

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  // ── Design tokens ─────────────────────────────────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _primary = Color(0xFF6366F1);
  static const Color _primaryDark = Color(0xFF4F46E5);
  static const Color _grayLight = Color(0xFFE2E8F0);

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ─────────────────────────────────────────────────────────────────────────
  // DATA LOADING
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadAll() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      // Load both task report and employee list in parallel
      final results = await Future.wait([
        _apiService.getAllTaskReport(
          fromDate: _fmt(_selectedDate),
          toDate: _fmt(_selectedDate),
        ),
        _apiService.getEmployees(),
      ]);

      final reportContent = results[0] as Map<String, dynamic>;
      final allEmployees = results[1] as List<Map<String, dynamic>>;

      if (!mounted) return;

      // Get employee-wise data from task report with proper type checking
      final report = reportContent['report'] as Map<String, dynamic>?;
      final employeeWiseData = report?['employee_wise_report'];

      // Create a map of employee data from task report
      final Map<String, Map<String, dynamic>> taskEmployeeMap = {};

      // Handle different possible types for employee_wise_report
      if (employeeWiseData is Map<String, dynamic>) {
        // If it's a Map, use it directly
        employeeWiseData.forEach((empId, info) {
          taskEmployeeMap[empId] = info as Map<String, dynamic>;
        });
      } else if (employeeWiseData is List) {
        // If it's a List, convert it to a Map (assuming each item has employee_id)
        for (final item in employeeWiseData) {
          if (item is Map<String, dynamic>) {
            final empId = item['employee_id']?.toString();
            if (empId != null) {
              taskEmployeeMap[empId] = item;
            }
          }
        }
      } else if (employeeWiseData == null) {
        // No data, use empty map
        print('No employee_wise_report found in API response');
      } else {
        // Unexpected type
        print(
          'Unexpected type for employee_wise_report: ${employeeWiseData.runtimeType}',
        );
      }

      // Merge all employees with task data
      final List<_EmployeePerf> mergedList = [];

      for (final emp in allEmployees) {
        final employeeId = emp['employee_id']?.toString() ?? '';
        final employeeName = emp['employee_name']?.toString() ?? employeeId;

        // Check if this employee has task data
        final taskData = taskEmployeeMap[employeeId];

        if (taskData != null) {
          // Safe extraction of values with default values
          final totalTasks = _parseInt(taskData['total_tasks']);
          final totalApprovedTasks = _parseInt(
            taskData['total_approved_tasks'],
          );
          // employee-submitted count — matches "Reported X/Y" in task list screen
          final sopTasksCompleted = _parseInt(taskData['sop_tasks_completed']);

          // ── pending count from sop_tasks_pending ───────────────────────────
          final pendingTasks = _parseInt(taskData['sop_tasks_pending']);

          final totalHours = taskData['total_hours']?.toString() ?? '00:00';
          final avgReportedScore = _parseDouble(
            taskData['average_reported_score'],
          );
          final avgApprovedScore = _parseDouble(
            taskData['average_approved_score'],
          );
          final approvalRate = _parseDouble(taskData['approval_rate']);

          // Safe extraction of task details
          List<Map<String, dynamic>> taskDetails = [];
          final detailsList = taskData['task_details'];
          if (detailsList is List) {
            taskDetails =
                detailsList
                    .where((t) => t is Map)
                    .map((t) => Map<String, dynamic>.from(t as Map))
                    .toList();
          }

          mergedList.add(
            _EmployeePerf(
              employeeId: employeeId,
              employeeName: employeeName,
              totalTasks: totalTasks,
              nonSopTasks: _parseInt(taskData['non_sop_tasks_logged']),
              totalApprovedTasks: totalApprovedTasks,
              sopTasksCompleted: sopTasksCompleted,
              pendingTasks: pendingTasks,
              totalHours: totalHours,
              avgReportedScore: avgReportedScore,
              avgApprovedScore: avgApprovedScore,
              approvalRate: approvalRate,
              taskDetails: taskDetails,
            ),
          );
        } else {
          // Employee has NO task data - add with zeros
          mergedList.add(
            _EmployeePerf(
              employeeId: employeeId,
              employeeName: employeeName,
              totalTasks: 0,
              nonSopTasks: 0,
              totalApprovedTasks: 0,
              sopTasksCompleted: 0,
              pendingTasks: 0,
              totalHours: '00:00',
              avgReportedScore: 0.0,
              avgApprovedScore: 0.0,
              approvalRate: 0.0,
              taskDetails: [],
            ),
          );
        }
      }

      // Sort by name for consistent display
      mergedList.sort((a, b) => a.employeeName.compareTo(b.employeeName));

      setState(() {
        _reportData = reportContent;
        _employees = mergedList;
        _filteredEmployees = mergedList;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      print('Error loading data: $e');
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  // Helper methods for safe type conversion
  int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    if (value is num) return value.toInt();
    return 0;
  }

  double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    if (value is num) return value.toDouble();
    return 0.0;
  }

  Future<void> _loadReport() => _loadAll();

  void _goToPreviousDate() {
    setState(
      () => _selectedDate = _selectedDate.subtract(const Duration(days: 1)),
    );
    _loadAll();
  }

  void _goToNextDate() {
    if (_isToday) return;
    final next = _selectedDate.add(const Duration(days: 1));
    final today = DateTime.now();
    if (next.isAfter(DateTime(today.year, today.month, today.day))) return;
    setState(() => _selectedDate = next);
    _loadAll();
  }

  Future<void> _pickDate() async {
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
      _loadAll();
    }
  }

  void _filterEmployees(String query) {
    setState(() {
      _searchQuery = query;
      if (query.isEmpty) {
        _filteredEmployees = _employees;
      } else {
        final q = query.toLowerCase();
        _filteredEmployees =
            _employees
                .where(
                  (e) =>
                      e.employeeId.toLowerCase().contains(q) ||
                      e.employeeName.toLowerCase().contains(q),
                )
                .toList();
      }
    });
  }

  // 8 distinct gradient pairs — colour is derived from the employee name/id
  static const List<List<Color>> _avatarGradients = [
    [Color(0xFF3B6FFF), Color(0xFF6C4EFF)], // blue-purple
    [Color(0xFF10B981), Color(0xFF059669)], // green
    [Color(0xFFFF6B35), Color(0xFFEF4444)], // orange-red
    [Color(0xFF8B5CF6), Color(0xFF6D28D9)], // purple
    [Color(0xFF14B8A6), Color(0xFF0D9488)], // teal
    [Color(0xFFF59E0B), Color(0xFFD97706)], // amber
    [Color(0xFFEC4899), Color(0xFFDB2777)], // pink
    [Color(0xFF06B6D4), Color(0xFF0891B2)], // cyan
  ];

  List<Color> _getAvatarGradient(String employeeId) {
    final key = employeeId.isNotEmpty ? employeeId : '?';
    return _avatarGradients[key.hashCode.abs() % _avatarGradients.length];
  }

  // Get initials from full name (first name + last name)
  String _getInitials(String fullName, String employeeId) {
    if (fullName.trim().isEmpty || fullName == employeeId) {
      // Fallback to first 2 chars of ID if name is not available
      return employeeId.substring(0, 2).toUpperCase();
    }

    final parts = fullName.trim().split(' ');
    if (parts.length == 1) {
      // Only first name available
      return parts[0][0].toUpperCase();
    }
    // First letter of first name + First letter of last name
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // UI
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),

            // ── Fixed search bar — never scrolls ──────────────────────────
            if (!_isLoading && _errorMessage.isEmpty && _employees.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: _buildSearchBar(),
              ),

            // ── Scrollable content below ──────────────────────────────────
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _errorMessage.isNotEmpty
                      ? _buildError()
                      : _filteredEmployees.isEmpty && _employees.isEmpty
                      ? _buildEmpty()
                      : _buildList(),
            ),
          ],
        ),
      ),
    );
  }

  // ── App bar ────────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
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
    final dateStr =
        '${days[_selectedDate.weekday - 1]}, ${months[_selectedDate.month - 1]} ${_selectedDate.day}';

    final total = _employees.length;
    final withTasks =
        _employees.where((e) => e.totalTasks > 0 || e.nonSopTasks > 0).length;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          // Back button
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 8),
          // Title
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Team Progress',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.3,
                  ),
                ),
                if (!_isLoading && total > 0) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      _headerChip(
                        '$total',
                        _accent,
                        _accent.withOpacity(0.10),
                        Icons.person_rounded,
                      ),
                      const SizedBox(width: 4),
                      _headerChip(
                        '$withTasks',
                        _success,
                        _success.withOpacity(0.10),
                        Icons.check_circle_rounded,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          // ── Date navigator ──────────────────────────────────────────────
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: _goToPreviousDate,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAEEFF),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Icon(
                    Icons.chevron_left_rounded,
                    size: 16,
                    color: _accent,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              GestureDetector(
                onTap: _pickDate,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAEEFF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    dateStr,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              GestureDetector(
                onTap: _isToday ? null : _goToNextDate,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color:
                        _isToday
                            ? const Color(0xFFF0F0F0)
                            : const Color(0xFFEAEEFF),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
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

  Widget _headerChip(String label, Color color, Color bg, IconData icon) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(width: 3),
            Icon(icon, size: 12, color: color),
          ],
        ),
      );

  // ── List (search bar is fixed above — not inside the scroll) ─────────────
  Widget _buildList() {
    final noResults = _filteredEmployees.isEmpty && _searchQuery.isNotEmpty;

    if (noResults) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.only(top: 60),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _accent.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.search_off_rounded,
                  color: _accent,
                  size: 36,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'No employees match',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '"$_searchQuery"',
                style: const TextStyle(fontSize: 14, color: _inkLight),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      itemCount: _filteredEmployees.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) => _buildEmployeeCard(_filteredEmployees[i]),
    );
  }

  // ── Search bar ─────────────────────────────────────────────────────────────
  Widget _buildSearchBar() {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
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
          const SizedBox(width: 10),
          const Icon(Icons.search_rounded, size: 16, color: _inkLight),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _searchController,
              style: const TextStyle(fontSize: 14, color: _ink),
              onChanged: _filterEmployees,
              decoration: const InputDecoration(
                hintText: 'Search by name or ID…',
                hintStyle: TextStyle(fontSize: 14, color: _inkLight),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (_searchQuery.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchController.clear();
                _filterEmployees('');
              },
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Icon(Icons.close_rounded, size: 15, color: _inkLight),
              ),
            ),
        ],
      ),
    );
  }

  // ── Shimmer ────────────────────────────────────────────────────────────────
  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, __) => _ShimmerCard(),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // EMPLOYEE CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildEmployeeCard(_EmployeePerf emp) {
    final avatarGradient = _getAvatarGradient(emp.employeeId);
    final initials = _getInitials(emp.employeeName, emp.employeeId);
    final hasName =
        emp.employeeName.isNotEmpty && emp.employeeName != emp.employeeId;
    final hasTasks = emp.totalTasks > 0;
    // Pill label = employee-reported count → matches task list screen "Reported X/Y"
    // Pill colour = admin-approval ratio (approved / total)
    final approvalRatio =
        emp.totalTasks > 0 ? emp.totalApprovedTasks / emp.totalTasks : 0.0;
    final Color pillColor;
    if (!hasTasks) {
      pillColor = _inkLighter;
    } else if (approvalRatio >= 1.0) {
      pillColor = const Color(0xFF10B981); // green  — 100%
    } else if (approvalRatio >= 0.8) {
      pillColor = const Color(0xFF14B8A6); // teal   — 80–99%
    } else if (approvalRatio >= 0.6) {
      pillColor = const Color(0xFFF59E0B); // amber  — 60–79%
    } else if (approvalRatio >= 0.4) {
      pillColor = const Color(0xFFFF6B35); // orange — 40–59%
    } else {
      pillColor = const Color(0xFFEF4444); // red    — < 40%
    }

    // Clamp scores to 0–100 for progress bar
    final reportedPct = (emp.avgReportedScore.clamp(0, 100) / 100);
    final approvedPct = (emp.avgApprovedScore.clamp(0, 100) / 100);

    return GestureDetector(
      onTap:
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder:
                  (_) => EmployeeTaskListScreen(
                    employee: {
                      'employee_id': emp.employeeId,
                      'employee_name': emp.employeeName,
                    },
                    initialDate: _selectedDate,
                  ),
            ),
          ),
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── ROW 1: avatar · name + ID · pills · report icon ──────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Avatar
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: avatarGradient,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: avatarGradient[0].withOpacity(0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initials,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Name + ID inline on the same row
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (hasName) ...[
                          Flexible(
                            child: Text(
                              emp.employeeName,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                                letterSpacing: -0.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _accentSoft,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            emp.employeeId,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),

                  // Reported/Total pill: label = submitted count, colour = approval ratio
                  _taskPill(
                    label: '${emp.sopTasksCompleted}/${emp.totalTasks}',
                    icon: Icons.check_circle_rounded,
                    color: pillColor,
                    dimmed: !hasTasks,
                  ),
                  const SizedBox(width: 6),

                  // Daily report icon button
                  GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => EmployeeDailyReportScreen(
                                employee: {
                                  'employee_id': emp.employeeId,
                                  'employee_name': emp.employeeName,
                                },
                                reportDate: _fmt(_selectedDate),
                              ),
                        ),
                      );
                    },
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: _accentSoft,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.bar_chart_rounded,
                        color: _accent,
                        size: 16,
                      ),
                    ),
                  ),
                ],
              ),

              // ── ROW 2: score progress bars ───────────────────────────
              if (hasTasks) ...[
                const SizedBox(height: 10),
                Container(height: 1, color: _border),
                const SizedBox(height: 10),

                // Reported score bar
                _buildScoreBar(
                  label: 'Reported',
                  score: emp.avgReportedScore,
                  fraction: reportedPct,
                  color: _accent,
                  icon: Icons.person_rounded,
                ),
                const SizedBox(height: 7),

                // Approved score bar
                _buildScoreBar(
                  label: 'Approved',
                  score: emp.avgApprovedScore,
                  fraction: approvedPct,
                  color: _warning,
                  icon: Icons.admin_panel_settings_rounded,
                ),
              ] else if (emp.nonSopTasks > 0) ...[
                // No SOP tasks, but non-SOP tasks were logged for this date
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.assignment_outlined,
                      size: 14,
                      color: _accent,
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'Non SOP Tasks',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _inkLight,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _accentSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${emp.nonSopTasks}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 8),
                const Text(
                  'No tasks for this date',
                  style: TextStyle(
                    fontSize: 13,
                    color: _inkLighter,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── Reusable task count pill ───────────────────────────────────────────────
  // ── NEW helper used for both the approved badge and the pending badge ──────
  Widget _taskPill({
    required String label,
    required IconData icon,
    required Color color,
    bool dimmed = false,
    String? tooltip,
  }) {
    final bg = dimmed ? _surface : color.withOpacity(0.10);
    final border = dimmed ? _border : color.withOpacity(0.25);
    final fgColor = dimmed ? _inkLighter : color;

    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: fgColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: fgColor,
            ),
          ),
        ],
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip, child: pill);
    }
    return pill;
  }

  // ── Score progress bar helper ──────────────────────────────────────────────
  Widget _buildScoreBar({
    required String label,
    required double score,
    required double fraction,
    required Color color,
    required IconData icon,
  }) {
    return Row(
      children: [
        Icon(icon, size: 11, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _inkLight,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              backgroundColor: color.withOpacity(0.12),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 48,
          child: Text(
            '${score.toStringAsFixed(1)}%',
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ERROR / EMPTY
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: _danger,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _inkLight, fontSize: 14),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: _loadAll,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, size: 15, color: Colors.white),
                    SizedBox(width: 6),
                    Text(
                      'Retry',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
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

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _accent.withOpacity(0.10),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.people_outline_rounded,
              color: _accent,
              size: 36,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No employees found',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pull down to refresh',
            style: TextStyle(fontSize: 14, color: _inkLight),
          ),
        ],
      ),
    );
  }
} // end _EmployeesScreenState

// ─── Shimmer card ─────────────────────────────────────────────────────────────
class _ShimmerCard extends StatefulWidget {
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
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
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
        final shimmer =
            Color.lerp(
              const Color(0xFFE4E8F0),
              const Color(0xFFF8F9FC),
              _anim.value,
            )!;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: shimmer,
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 12,
                          width: 130,
                          decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 10,
                          width: 80,
                          decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    height: 24,
                    width: 60,
                    decoration: BoxDecoration(
                      color: shimmer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(height: 1, color: const Color(0xFFE4E8F0)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 9,
                          width: 60,
                          decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 5,
                          decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: BorderRadius.circular(4),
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
                        Container(
                          height: 9,
                          width: 60,
                          decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 5,
                          decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: BorderRadius.circular(4),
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
      },
    );
  }
}

// ─── Data model ───────────────────────────────────────────────────────────────
class _EmployeePerf {
  final String employeeId;
  final String employeeName;
  final int totalTasks;
  final int nonSopTasks; // non-SOP tasks logged for the date
  final int totalApprovedTasks;
  final int
  sopTasksCompleted; // employee-submitted (matches task list "Reported X/Y")
  final int pendingTasks;
  final String totalHours;
  final double avgReportedScore;
  final double avgApprovedScore;
  final double approvalRate;
  final List<Map<String, dynamic>> taskDetails;

  _EmployeePerf({
    required this.employeeId,
    required this.employeeName,
    required this.totalTasks,
    required this.nonSopTasks,
    required this.totalApprovedTasks,
    required this.sopTasksCompleted,
    required this.pendingTasks,
    required this.totalHours,
    required this.avgReportedScore,
    required this.avgApprovedScore,
    required this.approvalRate,
    required this.taskDetails,
  });
}