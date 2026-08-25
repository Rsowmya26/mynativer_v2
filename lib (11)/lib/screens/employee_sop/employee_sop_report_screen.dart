// lib/screens/employee_sop/employee_sop_report_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

class EmployeeSopReportScreen extends StatefulWidget {
  const EmployeeSopReportScreen({super.key});

  @override
  State<EmployeeSopReportScreen> createState() =>
      _EmployeeSopReportScreenState();
}

class _EmployeeSopReportScreenState extends State<EmployeeSopReportScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();

  // ── Design tokens (same palette as daily report) ──────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _successSoft = Color(0xFFD1FAE5);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _dangerSoft = Color(0xFFFFE4E4);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _warningSoft = Color(0xFFFEF3C7);
  static const Color _orange = Color(0xFFFF6B35);
  static const Color _teal = Color(0xFF14B8A6);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _purpleSoft = Color(0xFFEDE9FE);

  // ── State ─────────────────────────────────────────────────────────────────
  Map<String, dynamic>? _reportData;
  bool _isLoading = false;
  String _errorMessage = '';

  // Form fields
  final _empIdController = TextEditingController();
  DateTime _fromDate = DateTime.now().subtract(const Duration(days: 6));
  DateTime _toDate = DateTime.now();

  // Employee dropdown
  List<Map<String, dynamic>> _employees = [];
  bool _employeesLoading = false;
  String? _selectedEmployeeName;

  // Tab controller (shown after data is loaded)
  late TabController _tabController;
  bool _tabsReady = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _fetchEmployees();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _empIdController.dispose();
    super.dispose();
  }

  // ── Fetch Employees ───────────────────────────────────────────────────────
  Future<void> _fetchEmployees() async {
    setState(() => _employeesLoading = true);
    try {
      final response = await _apiService.callApi(
        requestTag: 'get_employees',
        vcon: {},
        requireAuth: true,
      );
      if (!mounted) return;
      final content = response['content'];
      if (content is Map && content['error'] == false) {
        final data =
            (content['data'] as List?)
                ?.whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList() ??
                [];
        setState(() {
          _employees = data;
          _employeesLoading = false;
        });
      } else {
        setState(() => _employeesLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _employeesLoading = false);
    }
  }

  // ── API ───────────────────────────────────────────────────────────────────
  Future<void> _loadReport() async {
    final empId = _empIdController.text.trim();
    if (empId.isEmpty) {
      _showSnack('Please enter an Employee ID', isError: true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _reportData = null;
      _tabsReady = false;
    });
    try {
      final response = await _apiService.callApi(
        requestTag: 'get_employee_bulk_report',
        vcon: {
          'employee_id': empId,
          'from_date': _fmt(_fromDate),
          'to_date': _fmt(_toDate),
        },
        requireAuth: true,
      );
      if (!mounted) return;
      final content = response['content'];
      if (content is Map && content['error'] == false) {
        setState(() {
          _reportData = Map<String, dynamic>.from(content);
          _isLoading = false;
          _tabsReady = true;
          _tabController.index = 0;
        });
      } else {
        setState(() {
          _errorMessage =
              (content is Map ? content['message'] : null) ??
                  'Failed to load report.';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtDisplay(DateTime d) {
    const m = [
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
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  Map<String, dynamic> get _employee =>
      (_reportData?['employee'] as Map?)?.cast<String, dynamic>() ?? {};

  Map<String, dynamic> get _dateRange =>
      (_reportData?['date_range'] as Map?)?.cast<String, dynamic>() ?? {};

  Map<String, dynamic> get _aggregate =>
      (_reportData?['aggregate_summary'] as Map?)?.cast<String, dynamic>() ??
          {};

  List<Map<String, dynamic>> get _dailyReports =>
      ((_reportData?['daily_reports']) as List?)
          ?.whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList() ??
          [];

  // Task-wise progress distribution (pie/doughnut chart), same shape as
  // get_employee_daily_report.php's timesheet_progress.daily_analytics.tasks.
  List<Map<String, dynamic>> get _taskDistribution =>
      ((_reportData?['task_distribution']) as List?)
          ?.whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList() ??
          [];

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: isError ? _danger : _success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
  }

  Future<void> _pickDate(bool isFrom) async {
    final initial = isFrom ? _fromDate : _toDate;
    final first = DateTime(2024, 1, 1);
    final last = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      builder:
          (ctx, child) => Theme(
        data: ThemeData.light().copyWith(
          colorScheme: const ColorScheme.light(primary: _accent),
          dialogBackgroundColor: _white,
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isFrom) {
          _fromDate = picked;
          if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
        } else {
          _toDate = picked;
          if (_fromDate.isAfter(_toDate)) _fromDate = _toDate;
        }
      });
    }
  }

  Color _typeColor(String type) => type == 'sop' ? _accent : _orange;
  Color _typeBg(String type) =>
      type == 'sop' ? _accentSoft : _orange.withOpacity(0.1);

  String _formatHoursValue(dynamic hours) {
    if (hours == null) return '0 hr 0 mins';
    final num h = (hours is num) ? hours : double.tryParse(hours.toString()) ?? 0;
    final hrs = h.floor();
    final mins = ((h - hrs) * 60).round();
    if (mins == 60) return '${hrs + 1} hr 0 mins';
    return '$hrs hr $mins mins';
  }

  List<Color> _chartColors(int count) {
    const colors = [
      _accent, _teal, _warning, _danger,
      _purple, _orange, _success, _accentDeep,
    ];
    return List.generate(count, (i) => colors[i % colors.length]);
  }

  double _safeDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  int _safeInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            if (_tabsReady) _buildTabBar(),
            Expanded(
              child:
              _isLoading
                  ? _buildShimmer()
                  : _errorMessage.isNotEmpty
                  ? _buildError()
                  : !_tabsReady
                  ? _buildSearchForm()
                  : TabBarView(
                controller: _tabController,
                physics: const BouncingScrollPhysics(),
                children: [
                  _buildOverviewTab(),
                  _buildDailyTab(),
                  _buildTasksTab(),
                  _buildOverrunsTab(),
                  _buildScoresTab(),
                ],
              ),
            ),
          ],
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
          // Back button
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
            child: const Icon(
              Icons.bar_chart_rounded,
              color: _white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'SOP Report',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.3,
                  ),
                ),
                if (_tabsReady && _employee.isNotEmpty)
                  Text(
                    _employee['employee_name'] as String? ?? '',
                    style: const TextStyle(fontSize: 10.5, color: _inkLight),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                else
                  const Text(
                    'Bulk Performance Analysis',
                    style: TextStyle(fontSize: 10.5, color: _inkLight),
                  ),
              ],
            ),
          ),
          if (_tabsReady)
            GestureDetector(
              onTap: () {
                setState(() {
                  _reportData = null;
                  _tabsReady = false;
                  _errorMessage = '';
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _accent.withOpacity(0.25)),
                ),
                child: Row(
                  children: const [
                    Icon(Icons.tune_rounded, size: 13, color: _accent),
                    SizedBox(width: 4),
                    Text(
                      'Filter',
                      style: TextStyle(
                        fontSize: 11,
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
    );
  }

  // ── Tab Bar ───────────────────────────────────────────────────────────────
  Widget _buildTabBar() {
    return Container(
      color: _white,
      child: TabBar(
        controller: _tabController,
        labelColor: _accent,
        unselectedLabelColor: _inkLight,
        indicatorColor: _accent,
        indicatorWeight: 2.5,
        labelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
        tabs: const [
          Tab(text: 'Snap'),
          Tab(text: 'Daily'),
          Tab(text: 'Task'),
          Tab(text: 'Excd'),
          Tab(text: 'Stat'),
        ],
      ),
    );
  }

  // ── Search Form ───────────────────────────────────────────────────────────
  Widget _buildSearchForm() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Form card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: _cardDeco(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionLabel('Employee'),
                const SizedBox(height: 8),
                _employeesLoading
                    ? Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _purple,
                      ),
                    ),
                  ),
                )
                    : Autocomplete<Map<String, dynamic>>(
                  optionsBuilder: (TextEditingValue textEditingValue) {
                    if (textEditingValue.text.isEmpty) {
                      return _employees;
                    }
                    final query = textEditingValue.text.toLowerCase();
                    return _employees.where((emp) {
                      final name =
                      (emp['employee_name'] as String? ?? '')
                          .toLowerCase();
                      final id =
                      (emp['employee_id'] as String? ?? '')
                          .toLowerCase();
                      return name.contains(query) || id.contains(query);
                    });
                  },
                  displayStringForOption:
                      (emp) =>
                  '${emp['employee_name']} (${emp['employee_id']})',
                  onSelected: (emp) {
                    setState(() {
                      _empIdController.text =
                          emp['employee_id'] as String? ?? '';
                      _selectedEmployeeName =
                      emp['employee_name'] as String?;
                    });
                  },
                  fieldViewBuilder: (
                      context,
                      controller,
                      focusNode,
                      onSubmitted,
                      ) {
                    return TextField(
                      controller: controller,
                      focusNode: focusNode,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search by name or employee ID…',
                        hintStyle: const TextStyle(
                          color: _inkLight,
                          fontSize: 13,
                        ),
                        prefixIcon: Container(
                          margin: const EdgeInsets.all(10),
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: _purpleSoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.person_search_rounded,
                            size: 16,
                            color: _purple,
                          ),
                        ),
                        suffixIcon:
                        controller.text.isNotEmpty
                            ? IconButton(
                          icon: const Icon(
                            Icons.clear,
                            size: 16,
                            color: _inkLight,
                          ),
                          onPressed: () {
                            controller.clear();
                            setState(() {
                              _empIdController.clear();
                              _selectedEmployeeName = null;
                            });
                          },
                        )
                            : null,
                        filled: true,
                        fillColor: _surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: _purple,
                            width: 1.5,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                      ),
                      textInputAction: TextInputAction.done,
                    );
                  },
                  optionsViewBuilder: (context, onSelected, options) {
                    return Align(
                      alignment: Alignment.topLeft,
                      child: Material(
                        elevation: 8,
                        borderRadius: BorderRadius.circular(12),
                        color: _white,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 240),
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(
                              vertical: 6,
                            ),
                            shrinkWrap: true,
                            itemCount: options.length,
                            separatorBuilder:
                                (_, __) => Divider(
                              height: 1,
                              color: _border,
                              indent: 16,
                              endIndent: 16,
                            ),
                            itemBuilder: (context, index) {
                              final emp = options.elementAt(index);
                              final name =
                                  emp['employee_name'] as String? ?? '';
                              final id =
                                  emp['employee_id'] as String? ?? '';
                              final designation =
                                  emp['designation_name'] as String? ?? '';
                              return InkWell(
                                onTap: () => onSelected(emp),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: _purpleSoft,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: Text(
                                            _initials(name),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: _purple,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: _ink,
                                              ),
                                            ),
                                            Text(
                                              '$id${designation.isNotEmpty ? ' · $designation' : ''}',
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                color: _inkLight,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 20),
                _sectionLabel('Date Range'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _buildDateButton('From', _fromDate, true)),
                    const SizedBox(width: 10),
                    Expanded(child: _buildDateButton('To', _toDate, false)),
                  ],
                ),
                const SizedBox(height: 6),
                // Quick range chips
                Wrap(
                  spacing: 8,
                  children: [
                    _quickChip('Last 3d', 3),
                    _quickChip('Last 7d', 7),
                    _quickChip('Last 14d', 14),
                    _quickChip('Last 30d', 30),
                  ],
                ),
                const SizedBox(height: 24),
                GestureDetector(
                  onTap: _loadReport,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_accent, _accentDeep],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: _accent.withOpacity(0.35),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.search_rounded, color: _white, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Generate Report',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: _white,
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
      ),
    );
  }

  Widget _buildDateButton(String label, DateTime date, bool isFrom) {
    return GestureDetector(
      onTap: () => _pickDate(isFrom),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today_rounded, size: 14, color: _purple),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: _inkLight,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _fmtDisplay(date),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickChip(String label, int days) {
    final isSelected =
        _fmt(_fromDate) ==
            _fmt(DateTime.now().subtract(Duration(days: days - 1))) &&
            _fmt(_toDate) == _fmt(DateTime.now());
    return GestureDetector(
      onTap: () {
        setState(() {
          _toDate = DateTime.now();
          _fromDate = _toDate.subtract(Duration(days: days - 1));
        });
        HapticFeedback.selectionClick();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? _purple : _surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSelected ? _purple : _border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isSelected ? _white : _inkLight,
          ),
        ),
      ),
    );
  }

  // ── Overview Tab ──────────────────────────────────────────────────────────
  Widget _buildOverviewTab() {
    final agg = _aggregate;
    final emp = _employee;
    final dr = _dateRange;
    final approvalRate = _safeDouble(agg['approval_rate_pct']);
    final avgReported = _safeDouble(agg['avg_reported_score']);
    final avgApproved = _safeDouble(agg['avg_approved_score']);
    final scoreDiff = _safeDouble(agg['score_diff']);

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        // Employee card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_accent, _accentDeep],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: _accent.withOpacity(0.3),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    _initials(emp['employee_name'] as String? ?? '?'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      emp['employee_name'] as String? ?? '',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      emp['designation'] as String? ?? '',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withOpacity(0.8),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${emp['employee_id'] ?? ''} · ${emp['department'] ?? ''}',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.white.withOpacity(0.65),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Date range info
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: _cardDeco(),
          child: Row(
            children: [
              const Icon(Icons.date_range_rounded, size: 16, color: _purple),
              const SizedBox(width: 8),
              Text(
                '${_fmtDisplay(_fromDate)}  →  ${_fmtDisplay(_toDate)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _purpleSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${_safeInt(dr['total_days'])} days',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _purple,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Stats grid
        _sectionLabel('Aggregate Summary'),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.6,
          children: [
            _statCard(
              'Total Tasks',
              '${_safeInt(agg['total_tasks'])}',
              Icons.task_alt_rounded,
              _accent,
              _accentSoft,
            ),
            _statCard(
              'SOP Tasks',
              '${_safeInt(agg['total_sop_tasks'])}',
              Icons.verified_rounded,
              _success,
              _successSoft,
            ),
            _statCard(
              'Non-SOP Tasks',
              '${_safeInt(agg['total_non_sop_tasks'])}',
              Icons.assignment_rounded,
              _orange,
              _orange.withOpacity(0.1),
            ),
            _statCard(
              'Approved',
              '${_safeInt(agg['total_approved_tasks'])}',
              Icons.check_circle_rounded,
              _teal,
              _teal.withOpacity(0.1),
            ),
            _statCard(
              'Missed SOP',
              '${_safeInt(agg['total_missed_sop_tasks'])}',
              Icons.warning_rounded,
              _danger,
              _dangerSoft,
            ),
            _statCard(
              'Worked Time',
              agg['total_worked_duration'] as String? ?? '-',
              Icons.timer_rounded,
              _purple,
              _purpleSoft,
            ),
            _statCard(
              'Unreported',
              agg['total_unreported_duration'] as String? ?? '-',
              Icons.hourglass_empty_rounded,
              _warning,
              _warningSoft,
            ),
            _statCard(
              'Overlap',
              agg['total_overlap_duration'] as String? ?? '-',
              Icons.content_copy_rounded,
              _danger,
              _dangerSoft,
            ),
            _statCard(
              'Overrun Tasks',
              '${_safeInt(agg['total_overrun_tasks'])}',
              Icons.arrow_forward_rounded,
              _orange,
              _orange.withOpacity(0.1),
            ),
            _statCard(
              'Overrun Time',
              agg['total_overrun_duration'] as String? ?? '-',
              Icons.timer_off_rounded,
              _orange,
              _orange.withOpacity(0.1),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Score summary
        _sectionLabel('Score Summary'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: _cardDeco(),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _scorePill(
                      'Approval Rate',
                      '${approvalRate.toStringAsFixed(1)}%',
                      approvalRate / 100,
                      approvalRate >= 70
                          ? _success
                          : approvalRate >= 40
                          ? _warning
                          : _danger,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildHorizontalBar('Avg Reported', avgReported, 100, _accent),
              const SizedBox(height: 6),
              _buildHorizontalBar('Avg Approved', avgApproved, 100, _success),
              const SizedBox(height: 6),
              Row(
                children: [
                  const SizedBox(width: 90),
                  Text(
                    'Score Diff: ${scoreDiff >= 0 ? '+' : ''}${scoreDiff.toStringAsFixed(1)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: scoreDiff >= 0 ? _success : _danger,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Task-wise progress distribution (pie chart)
        if (_taskDistribution.isNotEmpty) ...[
          _buildTaskDistributionChart(),
          const SizedBox(height: 16),
        ],

        // Days with/without data
        _sectionLabel('Data Coverage'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _miniStatCard(
                'Days with Data',
                '${_safeInt(dr['days_with_data'])}',
                _success,
                _successSoft,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _miniStatCard(
                'Days No Data',
                '${_safeInt(dr['days_no_data'])}',
                _danger,
                _dangerSoft,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Daily Tab ─────────────────────────────────────────────────────────────
  Widget _buildDailyTab() {
    final reports = _dailyReports;
    if (reports.isEmpty) {
      return _buildEmpty('No daily reports available');
    }
    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: reports.length,
      itemBuilder:
          (_, i) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _buildDailyCard(reports[i]),
      ),
    );
  }

  Widget _buildDailyCard(Map<String, dynamic> day) {
    final hasData = day['has_data'] == true;
    final date = day['report_date'] as String? ?? '';
    final summary = (day['summary'] as Map?)?.cast<String, dynamic>() ?? {};
    final shift = (day['shift_window'] as Map?)?.cast<String, dynamic>() ?? {};

    final totalTasks = _safeInt(summary['total_tasks']);
    final approvedTasks = _safeInt(summary['total_approved_tasks']);
    final missedSop = _safeInt(summary['total_missed_sop_tasks']);
    final workedDur = summary['total_hours_worked'] as String? ?? '-';
    final unreported = summary['total_unreported_duration'] as String? ?? '-';
    final approvalRate = _safeDouble(summary['approval_rate_pct']);
    final avgReported = _safeDouble(summary['avg_reported_score']);
    final avgApproved = _safeDouble(summary['avg_approved_score']);
    final overrunTasks = _safeInt(summary['total_overrun_tasks']);
    final overrunMins = _safeInt(summary['total_overrun_minutes']);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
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
                  Icons.calendar_today_rounded,
                  size: 14,
                  color: _white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _formatDateStr(date),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    if (shift.isNotEmpty)
                      Text(
                        'Shift: ${shift['start']} – ${shift['end']}  ·  ${shift['total_duration'] ?? ''}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: _inkLight,
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: hasData ? _successSoft : _dangerSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  hasData ? '● Data' : '○ No Data',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: hasData ? _success : _danger,
                  ),
                ),
              ),
            ],
          ),

          if (!hasData) ...[
            const SizedBox(height: 8),
            const Text(
              'No activity recorded for this day.',
              style: TextStyle(fontSize: 12, color: _inkLight),
            ),
          ] else ...[
            const SizedBox(height: 14),
            const Divider(color: _border, height: 1),
            const SizedBox(height: 12),

            // Stat chips row
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chip('$totalTasks Tasks', _accent),
                _chip('$approvedTasks Approved', _success),
                _chip('$missedSop Missed', _danger),
                _chip('⏱ $workedDur', _purple),
                _chip('Gap: $unreported', _warning),
              ],
            ),
            const SizedBox(height: 14),

            // Score bars
            _buildHorizontalBar(
              'Approval Rate',
              approvalRate,
              100,
              _teal,
              suffix: '%',
            ),
            const SizedBox(height: 6),
            _buildHorizontalBar('Avg Reported', avgReported, 100, _accent),
            const SizedBox(height: 6),
            _buildHorizontalBar('Avg Approved', avgApproved, 100, _success),

            // Overlap info
            if (_safeInt(summary['total_overlap_tasks']) > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _dangerSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.content_copy_rounded,
                      size: 12,
                      color: _danger,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${_safeInt(summary['total_overlap_tasks'])} overlapping task(s) · ${summary['total_overlap_minutes'] ?? 0} min',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: _danger,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            // Overrun info
            if (overrunTasks > 0) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _orange.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _orange.withOpacity(0.25)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 12,
                      color: _orange,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '$overrunTasks task(s) ran over schedule · $overrunMins min total cascade impact',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: _orange,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  // ── Tasks Tab ─────────────────────────────────────────────────────────────
  Widget _buildTasksTab() {
    final reports = _dailyReports;
    final allTasks = <Map<String, dynamic>>[];
    for (final day in reports) {
      final date = day['report_date'] as String? ?? '';
      final tasks =
          (day['task_breakdown'] as List?)
              ?.whereType<Map>()
              .map((e) => {...Map<String, dynamic>.from(e), '_date': date})
              .toList() ??
              [];
      allTasks.addAll(tasks);
    }
    if (allTasks.isEmpty) {
      return _buildEmpty('No tasks available');
    }
    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: allTasks.length,
      itemBuilder:
          (_, i) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _buildTaskCard(allTasks[i]),
      ),
    );
  }

  // ── Task-wise progress distribution (doughnut chart) ────────────────────
  Widget _buildTaskDistributionChart() {
    final tasks = _taskDistribution;
    final labels = <String>[];
    final values = <double>[];

    for (final t in tasks) {
      final lineName = t['line_name']?.toString() ?? '';
      final taskName = t['task_name']?.toString() ?? '';
      final label = lineName.isNotEmpty ? lineName : taskName;
      final hours = _safeDouble(t['total_hours']);
      if (label.isNotEmpty && hours > 0) {
        labels.add(label);
        values.add(hours);
      }
    }

    if (values.isEmpty) return const SizedBox.shrink();

    final colors = _chartColors(values.length);
    final totalHours = values.fold(0.0, (a, b) => a + b);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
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
                      data: values,
                      colors: colors,
                      strokeWidth: 28,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${labels.length}',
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
                        _formatHoursValue(totalHours),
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
          ...List.generate(labels.length, (i) {
            final pct = totalHours > 0 ? (values[i] / totalHours * 100) : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: colors[i % colors.length],
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      labels[i],
                      style: const TextStyle(
                        fontSize: 12,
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
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors[i % colors.length],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatHoursValue(values[i]),
                    style: const TextStyle(
                      fontSize: 12,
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

  Widget _buildTaskCard(Map<String, dynamic> task) {
    final type = task['type'] as String? ?? 'sop';
    final name = task['task_name'] as String? ?? '';
    final lineName = task['line_name'] as String? ?? '';
    final date = task['_date'] as String? ?? '';
    final scores = (task['scores'] as Map?)?.cast<String, dynamic>() ?? {};
    final schedule = (task['schedule'] as Map?)?.cast<String, dynamic>();
    final actualTime =
        (task['actual_time'] as Map?)?.cast<String, dynamic>() ?? {};
    final overlap = (task['overlap'] as Map?)?.cast<String, dynamic>() ?? {};

    final isApproved = scores['is_approved'] == true;
    final reported = _safeDouble(scores['reported_score']);
    final approved = _safeDouble(scores['approved_score']);
    final diff = _safeDouble(scores['score_diff']);
    final isOverlap = overlap['is_overlapped'] == true;
    final overrunIntoNext = schedule?['overrun_into_next'] == true;
    final overrunMinutes = _safeInt(schedule?['overrun_minutes']);
    final overrunAffects = (schedule?['overrun_affects'] as List?)
        ?.whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList() ?? [];

    final timePairs =
        (actualTime['time_pairs'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
            [];
    final timeStr =
    timePairs.isNotEmpty
        ? '${timePairs.first['start']} – ${timePairs.last['end']} · ${actualTime['total_hours'] ?? ''}'
        : '';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isOverlap ? _danger.withOpacity(0.3) : _border,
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
          // Top row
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
                    fontSize: 12.5,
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
          Row(
            children: [
              if (lineName.isNotEmpty)
                Text(
                  lineName,
                  style: const TextStyle(fontSize: 10, color: _inkLight),
                ),
              if (lineName.isNotEmpty && date.isNotEmpty)
                const Text(
                  ' · ',
                  style: TextStyle(fontSize: 10, color: _inkLight),
                ),
              if (date.isNotEmpty)
                Text(
                  _formatDateStr(date),
                  style: const TextStyle(fontSize: 10, color: _inkLight),
                ),
            ],
          ),
          if (timeStr.isNotEmpty) ...[
            const SizedBox(height: 3),
            Row(
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 11,
                  color: _inkLight,
                ),
                const SizedBox(width: 4),
                Text(
                  timeStr,
                  style: const TextStyle(fontSize: 10, color: _inkLight),
                ),
                if (isOverlap) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: _dangerSoft,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'OVERLAP',
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        color: _danger,
                      ),
                    ),
                  ),
                ],
                if (overrunIntoNext) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: _orange.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '+${overrunMinutes}m OVERRUN',
                      style: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        color: _orange,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (schedule != null) ...[
            const SizedBox(height: 3),
            Row(
              children: [
                const Icon(Icons.schedule_rounded, size: 11, color: _inkLight),
                const SizedBox(width: 4),
                Text(
                  'Sched: ${schedule['scheduled_start']} – ${schedule['scheduled_end']}',
                  style: const TextStyle(fontSize: 10, color: _inkLight),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color:
                    schedule['on_time'] == true
                        ? _successSoft
                        : _warningSoft,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    schedule['on_time'] == true ? 'On Time' : 'Late',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      color: schedule['on_time'] == true ? _success : _warning,
                    ),
                  ),
                ),
              ],
            ),
          ],
          // Overrun affects detail
          if (overrunIntoNext && overrunAffects.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _orange.withOpacity(0.07),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _orange.withOpacity(0.2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.arrow_forward_rounded, size: 11, color: _orange),
                      const SizedBox(width: 5),
                      Text(
                        'Overran ${overrunMinutes}m — impacted ${overrunAffects.length} task(s)',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _orange,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ...overrunAffects.map((affect) {
                    final affectName = affect['task_name'] as String? ?? '';
                    final affectImpact = _safeInt(affect['impact_minutes']);
                    final affectStart = affect['scheduled_start'] as String? ?? '';
                    final affectEnd = affect['scheduled_end'] as String? ?? '';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          Container(
                            width: 4, height: 4,
                            decoration: BoxDecoration(
                              color: _orange,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '$affectName ($affectStart–$affectEnd)',
                              style: const TextStyle(
                                fontSize: 9.5,
                                color: _inkLight,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '${affectImpact}m',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: _orange,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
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

  // ── Overruns Tab ─────────────────────────────────────────────────────────
  Widget _buildOverrunsTab() {
    // Collect all overruns from all daily reports
    final allOverruns = <Map<String, dynamic>>[];
    for (final day in _dailyReports) {
      final date = day['report_date'] as String? ?? '';
      final overrunAnalysis = (day['overrun_analysis'] as Map?)?.cast<String, dynamic>() ?? {};
      final overruns = (overrunAnalysis['overruns'] as List?)
          ?.whereType<Map>()
          .map((e) => {...Map<String, dynamic>.from(e), '_date': date})
          .toList() ?? [];
      allOverruns.addAll(overruns);
    }

    if (allOverruns.isEmpty) {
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
                child: const Icon(Icons.check_circle_rounded, color: _success, size: 36),
              ),
              const SizedBox(height: 14),
              const Text('No Overruns Detected',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _ink)),
              const SizedBox(height: 6),
              const Text(
                'All tasks completed within their scheduled windows.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: _inkLight),
              ),
            ],
          ),
        ),
      );
    }

    // Summary banner
    final totalOverrunTasks = _safeInt(_aggregate['total_overrun_tasks']);
    final totalOverrunMins = _safeInt(_aggregate['total_overrun_minutes']);
    final totalOverrunDur = _aggregate['total_overrun_duration'] as String? ?? '-';

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        // Aggregate overrun banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _orange.withOpacity(0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _orange.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _orange.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.arrow_forward_rounded, color: _orange, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$totalOverrunTasks task(s) overran schedule',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w800, color: _orange),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Total cascade impact: $totalOverrunDur ($totalOverrunMins mins)',
                      style: TextStyle(fontSize: 11, color: _orange.withOpacity(0.8)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _sectionLabel('Overrun Details'),
        const SizedBox(height: 8),
        ...allOverruns.asMap().entries.map((entry) =>
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildOverrunCard(entry.key + 1, entry.value),
            )),
      ],
    );
  }

  Widget _buildOverrunCard(int index, Map<String, dynamic> overrun) {
    final taskName = overrun['task_name'] as String? ?? '';
    final lineName = overrun['line_name'] as String? ?? '';
    final date = overrun['_date'] as String? ?? '';
    final scheduledEnd = overrun['scheduled_end'] as String? ?? '';
    final actualEnd = overrun['actual_end'] as String? ?? '';
    final overrunMins = _safeInt(overrun['overrun_minutes']);
    final affects = (overrun['affects'] as List?)
        ?.whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList() ?? [];

    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _orange.withOpacity(0.25)),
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
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: _orange.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      '$index',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: _orange,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(taskName,
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w800, color: _ink),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (lineName.isNotEmpty || date.isNotEmpty)
                        Text(
                          [lineName, _formatDateStr(date)]
                              .where((s) => s.isNotEmpty).join(' · '),
                          style: const TextStyle(fontSize: 10, color: _inkLight),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _orange.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '+${overrunMins}m',
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w800, color: _orange),
                  ),
                ),
              ],
            ),
          ),
          // Scheduled vs actual end
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
                _timeChipSmall(Icons.schedule_rounded, 'Sched end: $scheduledEnd', _purple),
                const SizedBox(width: 8),
                _timeChipSmall(Icons.timer_off_rounded, 'Actual end: $actualEnd', _orange),
              ],
            ),
          ),
          // Affected tasks
          if (affects.isNotEmpty) ...[
            Container(height: 1, color: _border),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Impacted ${affects.length} task(s):',
                    style: const TextStyle(
                        fontSize: 10.5, fontWeight: FontWeight.w700, color: _inkLight),
                  ),
                  const SizedBox(height: 6),
                  ...affects.map((affect) {
                    final affectName = affect['task_name'] as String? ?? '';
                    final affectStart = affect['scheduled_start'] as String? ?? '';
                    final affectEnd = affect['scheduled_end'] as String? ?? '';
                    final impact = _safeInt(affect['impact_minutes']);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: _orange.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: const Icon(Icons.subdirectory_arrow_right_rounded,
                                size: 10, color: _orange),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(affectName,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: _ink),
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                                Text('$affectStart – $affectEnd',
                                    style: const TextStyle(
                                        fontSize: 9.5, color: _inkLight)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: _orange.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '${impact}m',
                              style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: _orange),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _timeChipSmall(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: color)),
        ],
      ),
    );
  }

  // ── Scores Tab ────────────────────────────────────────────────────────────
  Widget _buildScoresTab() {
    final reports = _dailyReports;
    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: reports.length,
      itemBuilder: (_, i) {
        final day = reports[i];
        final date = day['report_date'] as String? ?? '';
        final scores =
            (day['score_ledger'] as List?)
                ?.whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList() ??
                [];
        if (scores.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 16,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_accent, _accentDeep],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatDateStr(date),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            ),
            ...scores.map(
                  (s) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildScoreRow(s),
              ),
            ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }

  Widget _buildScoreRow(Map<String, dynamic> s) {
    final type = s['type'] as String? ?? 'sop';
    final name = s['task_name'] as String? ?? '';
    final lineName = s['line_name'] as String? ?? '';
    final isApproved = s['is_approved'] == true;
    final reported = _safeDouble(s['reported_score']);
    final approved = _safeDouble(s['approved_score']);
    final diff = _safeDouble(s['score_diff']);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.025),
            blurRadius: 6,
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
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: _typeBg(type),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  type.toUpperCase(),
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                    color: _typeColor(type),
                  ),
                ),
              ),
              const SizedBox(width: 6),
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
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: isApproved ? _successSoft : _dangerSoft,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  isApproved ? '✓' : '⏳',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: isApproved ? _success : _danger,
                  ),
                ),
              ),
            ],
          ),
          if (lineName.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              lineName,
              style: const TextStyle(fontSize: 9.5, color: _inkLight),
            ),
          ],
          const SizedBox(height: 8),
          _buildHorizontalBar('Reported', reported, 100, _accent),
          const SizedBox(height: 4),
          if (isApproved) ...[
            _buildHorizontalBar('Approved', approved, 100, _success),
            const SizedBox(height: 3),
            Row(
              children: [
                const SizedBox(width: 80),
                Text(
                  'Diff: ${diff >= 0 ? '+' : ''}${diff.toStringAsFixed(1)}',
                  style: TextStyle(
                    fontSize: 10,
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

  // ── Shared UI helpers ─────────────────────────────────────────────────────
  Widget _statCard(
      String label,
      String value,
      IconData icon,
      Color color,
      Color bgColor,
      ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 14, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: _inkLight,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _miniStatCard(String label, String value, Color color, Color bgColor) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  color == _success
                      ? Icons.check_circle_outline_rounded
                      : Icons.remove_circle_outline_rounded,
                  size: 14,
                  color: color,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: _inkLight,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _scorePill(String label, String value, double ratio, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 10.5, color: _inkLight),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: CircularProgressIndicator(
                  value: ratio.clamp(0.0, 1.0),
                  strokeWidth: 4,
                  backgroundColor: _surface,
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildHorizontalBar(
      String label,
      double value,
      double max,
      Color color, {
        String suffix = '',
      }) {
    final ratio = (value / max).clamp(0.0, 1.0).toDouble();
    return Row(
      children: [
        SizedBox(
          width: 88,
          child: Text(
            label,
            style: const TextStyle(fontSize: 10, color: _inkLight),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              backgroundColor: _surface,
              valueColor: AlwaysStoppedAnimation(color),
              minHeight: 6,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 40,
          child: Text(
            '${value.toStringAsFixed(1)}$suffix',
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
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
              onTap: () => setState(() => _errorMessage = ''),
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
                  'Try Again',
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

  Widget _buildEmpty(String msg) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.assessment_outlined, size: 40, color: _inkLight),
          const SizedBox(height: 8),
          Text(msg, style: const TextStyle(fontSize: 13, color: _inkLight)),
        ],
      ),
    );
  }

  // ── Shared utils ──────────────────────────────────────────────────────────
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

  String _initials(String name) {
    if (name.isEmpty) return '?';
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  String _formatDateStr(String dateStr) {
    try {
      final d = DateTime.parse(dateStr);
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
      return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';
    } catch (_) {
      return dateStr;
    }
  }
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
          height: 100,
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
              const SizedBox(height: 8),
              Container(
                height: 6,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DOUGHNUT PAINTER (task distribution chart)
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

      canvas.drawArc(rect, startAngle, sweepAngle, false, paint);
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}