// lib/screens/sop_manager_screen.dart
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/sop_manager/sop_models.dart';
import '../../services/api_service.dart';
import '../../models/sop_models.dart' hide SopTask;
import '../../mixins/page_analytics_mixin.dart';

class SopManagerScreen extends StatefulWidget {
  const SopManagerScreen({super.key});

  @override
  State<SopManagerScreen> createState() => _SopManagerScreenState();
}

class _SopManagerScreenState extends State<SopManagerScreen>
    with TickerProviderStateMixin, PageAnalyticsMixin {
  // ✅ ADD PageAnalyticsMixin

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'HR';

  @override
  String getAnalyticsPageName() => 'SopManager';
  // ✅ Changed from SingleTickerProviderStateMixin
  final ApiService _apiService = ApiService();

  // State variables
  List<Employee> _employees = [];
  List<SopTask> _sops = [];
  Employee? _selectedEmployee;
  bool _isLoadingEmployees = true;
  bool _isLoadingSops = false;
  String? _errorMessage;
  String _selectedDepartment = 'All';

  // Search controllers
  final TextEditingController _taskSearchController = TextEditingController();
  final TextEditingController _employeeSearchController =
      TextEditingController();
  String _taskSearchQuery = '';
  String _employeeSearchQuery = '';

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalItems = 0;
  int _itemsPerPage = 100;

  // Animation controllers - multiple controllers are fine with TickerProviderStateMixin
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  late AnimationController _scaleController;
  late Animation<double> _scaleAnimation;

  // Available departments
  final List<String> _departments = [
    'All',
    'Sales',
    'HR',
    'Marketing',
    'CRM',
    'Operations',
    'Tech',
    'Admin',
  ];

  // Design tokens
  static const Color _primary = Color(0xFF3B6FFF);
  static const Color _primaryDark = Color(0xFF6C4EFF);
  static const Color _primaryLight = Color(0xFFEAEEFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this, // ✅ Now works with TickerProviderStateMixin
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _scaleController = AnimationController(
      vsync: this, // ✅ Now works with TickerProviderStateMixin
      duration: const Duration(milliseconds: 400),
    );
    _scaleAnimation = CurvedAnimation(
      parent: _scaleController,
      curve: Curves.easeOutBack,
    );
    _loadEmployees();
    _fadeController.forward();
    _scaleController.forward();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _scaleController.dispose();
    _taskSearchController.dispose();
    _employeeSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    setState(() => _isLoadingEmployees = true);
    try {
      final response = await _apiService.callApi(
        requestTag: 'get_employees',
        vcon: {},
        requireAuth: true,
      );

      if (response['content']?['error'] == false) {
        final List<dynamic> employeesData = response['content']?['data'] ?? [];
        setState(() {
          _employees =
              employeesData
                  .map((e) => Employee.fromJson(e as Map<String, dynamic>))
                  .toList();
          _isLoadingEmployees = false;
        });
      } else {
        throw Exception(
          response['content']?['message'] ?? 'Failed to load employees',
        );
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoadingEmployees = false;
      });
    }
  }

  Future<void> _loadSops() async {
    if (_selectedEmployee == null) return;

    setState(() => _isLoadingSops = true);
    try {
      final response = await _apiService.callApi(
        requestTag: 'get_employee_sop_task_list',
        vcon: {'employee_id': _selectedEmployee!.id},
        requireAuth: true,
      );

      if (response['content']?['error'] == false) {
        final List<dynamic> sopsData = response['content']?['data'] ?? [];
        setState(() {
          _sops =
              sopsData
                  .where((s) => (s as Map<String, dynamic>)['type'] == 'sop')
                  .map(
                    (s) => _sopTaskFromTaskListJson(s as Map<String, dynamic>),
                  )
                  .toList();
          _totalItems = response['content']?['pagination']?['total_items'] ?? 0;
          _totalPages = response['content']?['pagination']?['total_pages'] ?? 1;
          _isLoadingSops = false;
        });
      } else {
        throw Exception(
          response['content']?['message'] ?? 'Failed to load SOPs',
        );
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoadingSops = false;
      });
    }
  }

  /// Maps the `get_employee_sop_task_list` response item into a [SopTask].
  /// The new API uses `scheduled_time: {start, end}` and a flat `kras` list
  /// instead of the nested KRA/KPI structure used by the manager endpoint.
  SopTask _sopTaskFromTaskListJson(Map<String, dynamic> json) {
    final scheduledTime = json['scheduled_time'] as Map<String, dynamic>? ?? {};
    final startTime = scheduledTime['start'] as String? ?? '';
    final endTime = scheduledTime['end'] as String? ?? '';

    // Map flat kras [{kra_id, kra_name}] into KeyResultArea objects.
    final List<dynamic> rawKras = json['kras'] as List<dynamic>? ?? [];
    final List<KeyResultArea> kras =
        rawKras.map((k) {
          final kMap = k as Map<String, dynamic>;
          return KeyResultArea(
            id: kMap['kra_id'] as int? ?? 0,
            kraName: kMap['kra_name'] as String? ?? '',
            weightage: 0,
            department: '',
            kpiIndicators: [],
          );
        }).toList();

    return SopTask(
      id: json['id'] as int? ?? 0,
      employeeId: json['employee_id'] as String? ?? '',
      employeeName: json['employee_name'] as String? ?? '',
      designation: '',
      taskName: json['task_name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      objective: json['objective'] as String? ?? '',
      startTime: startTime,
      endTime: endTime,
      department: json['line_name'] as String? ?? '',
      frequencyType: json['frequency_type'] as String? ?? 'daily',
      frequencyConfig: null,
      isActive: json['is_active'] as bool? ?? true,
      totalWeightage: 0,
      bufferTime: 0,
      keyResultAreas: kras,
    );
  }

  List<SopTask> get _filteredSops {
    var sops = _sops;
    if (_selectedDepartment != 'All') {
      sops =
          sops.where((sop) => sop.department == _selectedDepartment).toList();
    }
    if (_taskSearchQuery.isNotEmpty) {
      final q = _taskSearchQuery.toLowerCase();
      sops =
          sops
              .where(
                (sop) =>
                    sop.taskName.toLowerCase().contains(q) ||
                    (sop.department?.toLowerCase().contains(q) ?? false),
              )
              .toList();
    }
    return sops;
  }

  List<Employee> get _filteredEmployees {
    if (_employeeSearchQuery.isEmpty) return _employees;
    final q = _employeeSearchQuery.toLowerCase();
    return _employees.where((e) => e.name.toLowerCase().contains(q)).toList();
  }

  void _selectEmployee(Employee employee) {
    HapticFeedback.lightImpact();
    setState(() {
      _selectedEmployee = employee;
      _currentPage = 1;
    });
    _loadSops();
  }

  void _resetSelection() {
    HapticFeedback.lightImpact();
    _taskSearchController.clear();
    setState(() {
      _selectedEmployee = null;
      _sops = [];
      _taskSearchQuery = '';
      _selectedDepartment = 'All';
    });
  }

  Future<void> _toggleSopStatus(SopTask sop, bool newStatus) async {
    HapticFeedback.lightImpact();
    try {
      final response = await _apiService.callApi(
        requestTag: 'edit_employee_sop',
        vcon: {'sop_id': sop.id, 'is_active': newStatus ? 1 : 0},
        requireAuth: true,
      );

      if (response['content']?['error'] == false) {
        setState(() {
          final index = _sops.indexWhere((s) => s.id == sop.id);
          if (index != -1) {
            _sops[index] = sop.copyWith(isActive: newStatus);
          }
        });
        _showSnackBar(
          newStatus
              ? 'Task enabled successfully'
              : 'Task disabled successfully',
          isSuccess: true,
        );
      } else {
        throw Exception(
          response['content']?['message'] ?? 'Failed to update status',
        );
      }
    } catch (e) {
      _showSnackBar(e.toString(), isSuccess: false);
    }
  }

  void _showSnackBar(String message, {required bool isSuccess}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isSuccess ? _success : _danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  String _getInitials(String name) {
    if (name.isEmpty) return '?';
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  // 8 distinct gradient pairs — colour is derived from employee name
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

  List<Color> _getAvatarGradient(String name) {
    final key = name.isNotEmpty ? name : '?';
    return _avatarGradients[key.hashCode.abs() % _avatarGradients.length];
  }

  String _formatTime(String? time) {
    if (time == null || time.isEmpty) return 'Not set';
    return time;
  }

  String _calculateDuration(String? start, String? end) {
    if (start == null || end == null || start.isEmpty || end.isEmpty) {
      return '';
    }
    try {
      final startTime = DateTime.parse('2000-01-01T$start');
      var endTime = DateTime.parse('2000-01-01T$end');
      if (endTime.isBefore(startTime)) {
        endTime = endTime.add(const Duration(days: 1));
      }
      final diff = endTime.difference(startTime);
      final hours = diff.inHours;
      final minutes = diff.inMinutes.remainder(60);
      return '${hours}h ${minutes}m';
    } catch (_) {
      return '';
    }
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
              child: FadeTransition(
                opacity: _fadeAnimation,
                child:
                    _isLoadingEmployees
                        ? _buildLoadingState()
                        : _errorMessage != null
                        ? _buildErrorState()
                        : _buildMainContent(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 20, 14),
      decoration: BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border, width: 1)),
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
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_primary, _primaryDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.assignment_turned_in_rounded,
              size: 18,
              color: _white,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'SOP Manager',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
          if (_employees.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: _primaryLight,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${_employees.length} members',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: _primary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ScaleTransition(
            scale: _scaleAnimation,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_primary, _primaryDark],
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: _primary.withOpacity(0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(_white),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          ShaderMask(
            shaderCallback:
                (bounds) => const LinearGradient(
                  colors: [_primary, _primaryDark],
                ).createShader(bounds),
            child: const Text(
              'Loading employees...',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: _white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: _danger.withOpacity(0.1),
              borderRadius: BorderRadius.circular(25),
            ),
            child: Icon(Icons.error_outline_rounded, size: 40, color: _danger),
          ),
          const SizedBox(height: 20),
          Text(
            _errorMessage!,
            style: const TextStyle(color: _inkLight),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          ScaleTransition(
            scale: _scaleAnimation,
            child: ElevatedButton.icon(
              onPressed: () {
                setState(() {
                  _errorMessage = null;
                  _loadEmployees();
                });
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: _white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent() {
    if (_selectedEmployee == null) {
      return _buildEmployeeSelectionGrid();
    }
    return _buildSopManagementView();
  }

  Widget _buildEmployeeSelectionGrid() {
    final filtered = _filteredEmployees;
    final noResults = filtered.isEmpty && _employeeSearchQuery.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Fixed search bar ──────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: _buildEmployeeSearchBar(),
        ),

        // ── Scrollable list ───────────────────────────────────────────────
        Expanded(
          child:
              noResults
                  ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: _primaryLight,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.search_off_rounded,
                            color: _primary,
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
                          '"$_employeeSearchQuery"',
                          style: const TextStyle(
                            fontSize: 13,
                            color: _inkLight,
                          ),
                        ),
                      ],
                    ),
                  )
                  : ListView.separated(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) => _buildEmployeeListCard(filtered[i]),
                  ),
        ),
      ],
    );
  }

  // ── Compact search bar (matches employee_screen style) ──────────────────
  Widget _buildEmployeeSearchBar() {
    return Container(
      height: 42,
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
          const Icon(Icons.search_rounded, size: 17, color: _inkLight),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: _employeeSearchController,
              style: const TextStyle(fontSize: 13.5, color: _ink),
              onChanged:
                  (val) => setState(() => _employeeSearchQuery = val.trim()),
              decoration: const InputDecoration(
                hintText: 'Search by name or ID…',
                hintStyle: TextStyle(fontSize: 13.5, color: _inkLight),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (_employeeSearchQuery.isNotEmpty)
            GestureDetector(
              onTap: () {
                _employeeSearchController.clear();
                setState(() => _employeeSearchQuery = '');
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

  // ── List-style employee card (matches employee_screen style) ────────────
  Widget _buildEmployeeListCard(Employee employee) {
    final initials = _getInitials(employee.name);
    final avatarGradient = _getAvatarGradient(employee.name);
    final hasDesignation = employee.designation.isNotEmpty;

    return GestureDetector(
      onTap: () => _selectEmployee(employee),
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
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(
            children: [
              // Avatar
              Container(
                width: 42,
                height: 42,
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
              const SizedBox(width: 12),

              // Name + designation + ID
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      employee.name,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasDesignation
                          ? employee.designation
                          : 'ID: ${employee.id}',
                      style: TextStyle(
                        fontSize: 11,
                        color: hasDesignation ? _inkLight : _primary,
                        fontWeight:
                            hasDesignation ? FontWeight.w400 : FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (hasDesignation)
                      Text(
                        'ID: ${employee.id}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: _inkLighter,
                        ),
                      ),
                  ],
                ),
              ),

              // Arrow chevron
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: _primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSopManagementView() {
    return Column(
      children: [
        // Selected employee — compact badge strip (single row)
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _primaryLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.person_outline_rounded,
                size: 15,
                color: _primary,
              ),
              const SizedBox(width: 6),
              // Name
              Flexible(
                child: Text(
                  _selectedEmployee!.name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _primary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // Designation chip (inline)
              if (_selectedEmployee!.designation.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _border),
                  ),
                  child: Text(
                    _selectedEmployee!.designation,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: _inkLight,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              // ID chip (inline)
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: _border),
                ),
                child: Text(
                  'ID: ${_selectedEmployee!.id}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _resetSelection,
                child: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: _inkLight,
                ),
              ),
            ],
          ),
        ),

        // Filters + Search + Add Task (single row)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              // Department dropdown
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedDepartment,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: _primary,
                      size: 18,
                    ),
                    style: const TextStyle(fontSize: 13, color: _ink),
                    items:
                        _departments.map((dept) {
                          return DropdownMenuItem(
                            value: dept,
                            child: Text(dept),
                          );
                        }).toList(),
                    onChanged: (value) {
                      setState(() => _selectedDepartment = value!);
                      HapticFeedback.lightImpact();
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Search box (task name / department)
              Expanded(
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: TextField(
                    controller: _taskSearchController,
                    onChanged:
                        (val) => setState(() => _taskSearchQuery = val.trim()),
                    style: const TextStyle(fontSize: 13, color: _ink),
                    decoration: InputDecoration(
                      hintText: 'Search tasks...',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: _inkLighter,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: _inkLighter,
                      ),
                      suffixIcon:
                          _taskSearchQuery.isNotEmpty
                              ? IconButton(
                                padding: EdgeInsets.zero,
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: _inkLighter,
                                ),
                                onPressed: () {
                                  _taskSearchController.clear();
                                  setState(() => _taskSearchQuery = '');
                                },
                              )
                              : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Add Task button
              ScaleTransition(
                scale: _scaleAnimation,
                child: GestureDetector(
                  onTap: () => _showAddEditSopModal(),
                  child: Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_rounded, size: 18, color: _white),
                        SizedBox(width: 4),
                        Text(
                          'Add',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _white,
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

        // SOP List
        Expanded(
          child:
              _isLoadingSops
                  ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircularProgressIndicator(color: _primary),
                        const SizedBox(height: 12),
                        Text(
                          'Loading tasks...',
                          style: TextStyle(color: _inkLight),
                        ),
                      ],
                    ),
                  )
                  : _filteredSops.isEmpty
                  ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: _primaryLight,
                            borderRadius: BorderRadius.circular(25),
                          ),
                          child: Icon(
                            Icons.assignment_outlined,
                            size: 40,
                            color: _primary.withOpacity(0.5),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'No Tasks Found',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Create your first task by tapping "Add New Task"',
                          style: TextStyle(fontSize: 13, color: _inkLight),
                        ),
                      ],
                    ),
                  )
                  : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: _filteredSops.length,
                    itemBuilder: (context, index) {
                      final sop = _filteredSops[index];
                      return _SopTaskCard(
                        sop: sop,
                        duration: _calculateDuration(
                          sop.startTime,
                          sop.endTime,
                        ),
                        startTime: _formatTime(sop.startTime),
                        endTime: _formatTime(sop.endTime),
                        onStatusToggle:
                            (newStatus) => _toggleSopStatus(sop, newStatus),
                        onEdit: () => _showAddEditSopModal(sop: sop),
                        primary: _primary,
                        primaryLight: _primaryLight,
                        success: _success,
                        danger: _danger,
                        white: _white,
                        ink: _ink,
                        inkLight: _inkLight,
                        border: _border,
                      );
                    },
                  ),
        ),
      ],
    );
  }

  void _showAddEditSopModal({SopTask? sop}) async {
    final isEditing = sop != null;

    if (!isEditing && _selectedEmployee == null) return;

    // For edit mode: fetch full task details from API before opening modal
    Map<String, dynamic>? taskDetailData;
    if (isEditing) {
      try {
        final response = await _apiService.callApi(
          requestTag: 'get_employee_task_details',
          vcon: {'id': sop!.id, 'type': 'sop'},
          requireAuth: true,
        );
        if (response['content']?['error'] == false) {
          taskDetailData =
              response['content']?['data'] as Map<String, dynamic>?;
        }
      } catch (_) {
        // Fall back to existing sop data if detail fetch fails
      }
    }

    // Get last end time for auto-fill in add mode
    String? suggestedStartTime;
    if (!isEditing) {
      suggestedStartTime = await _getLastEndTimeForEmployee(
        _selectedEmployee!.id,
      );
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder:
            (context) => _SopFormModal(
              employee: _selectedEmployee!,
              existingSop: sop,
              taskDetailData: taskDetailData,
              suggestedStartTime: suggestedStartTime,
              onSave: () {
                _loadSops();
                Navigator.pop(context);
              },
            ),
      ),
    );
  }

  Future<String?> _getLastEndTimeForEmployee(String employeeId) async {
    try {
      final response = await _apiService.callApi(
        requestTag: 'get_employee_sop_task_list',
        vcon: {'employee_id': employeeId},
        requireAuth: true,
      );

      final List<dynamic> tasks = response['content']?['data'] ?? [];

      // Extract end times from the nested scheduled_time object
      final endTimes =
          tasks
              .map((t) {
                final scheduledTime =
                    (t as Map<String, dynamic>)['scheduled_time']
                        as Map<String, dynamic>?;
                return scheduledTime?['end'] as String?;
              })
              .where((e) => e != null && e.isNotEmpty && e != '00:00')
              .cast<String>()
              .toList();

      if (endTimes.isNotEmpty) {
        // Sort descending to get the latest end time
        endTimes.sort((a, b) => b.compareTo(a));
        return endTimes.first;
      }
      return '09:00';
    } catch (_) {
      return '09:00';
    }
  }
}

// Employee Card Widget
class _EmployeeCard extends StatelessWidget {
  final Employee employee;
  final String initials;
  final VoidCallback onTap;
  final Color primary;
  final Color primaryLight;
  final Color white;
  final Color ink;
  final Color inkLight;
  final Color border;

  const _EmployeeCard({
    required this.employee,
    required this.initials,
    required this.onTap,
    required this.primary,
    required this.primaryLight,
    required this.white,
    required this.ink,
    required this.inkLight,
    required this.border,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Hero(
              tag: 'employee_${employee.id}',
              child: Container(
                width: 70,
                height: 70,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [primary, const Color(0xFF6C4EFF)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: primary.withOpacity(0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    initials,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              employee.name,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              employee.designation,
              style: TextStyle(fontSize: 11, color: inkLight),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: primaryLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'ID: ${employee.id}',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// SOP Task Card Widget
class _SopTaskCard extends StatefulWidget {
  final SopTask sop;
  final String duration;
  final String startTime;
  final String endTime;
  final Function(bool) onStatusToggle;
  final VoidCallback onEdit;
  final Color primary;
  final Color primaryLight;
  final Color success;
  final Color danger;
  final Color white;
  final Color ink;
  final Color inkLight;
  final Color border;

  const _SopTaskCard({
    required this.sop,
    required this.duration,
    required this.startTime,
    required this.endTime,
    required this.onStatusToggle,
    required this.onEdit,
    required this.primary,
    required this.primaryLight,
    required this.success,
    required this.danger,
    required this.white,
    required this.ink,
    required this.inkLight,
    required this.border,
  });

  @override
  State<_SopTaskCard> createState() => _SopTaskCardState();
}

class _SopTaskCardState extends State<_SopTaskCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _expandController;
  late Animation<double> _expandAnimation;
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    _expandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _expandAnimation = CurvedAnimation(
      parent: _expandController,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _expandController.dispose();
    super.dispose();
  }

  void _toggleExpand() {
    setState(() {
      _isExpanded = !_isExpanded;
      if (_isExpanded) {
        _expandController.forward();
      } else {
        _expandController.reverse();
      }
    });
    HapticFeedback.lightImpact();
  }

  void _showInfoPopup(BuildContext context) {
    HapticFeedback.lightImpact();
    final objective = widget.sop.objective.trim();
    final description = widget.sop.description.trim();
    final frequency = widget.sop.getFrequencyDisplay();
    final department = widget.sop.department ?? '';
    final totalWeightage = widget.sop.totalWeightage;
    const Color objColor = Color(0xFFE86339);
    const Color descColor = Color(0xFF5B5FEF);
    const Color freqColor = Color(0xFF10B981);
    const Color deptColor = Color(0xFF8B5CF6);
    const Color weightColor = Color(0xFF3B6FFF);
    const Color surface = Color(0xFFF2F4FA);
    const Color border = Color(0xFFE4E8F0);
    const Color ink = Color(0xFF111318);
    const Color inkLight = Color(0xFF6B7280);
    const Color white = Color(0xFFFFFFFF);
    const Color accent = Color(0xFF3B6FFF);
    const Color accentSoft = Color(0xFFEAEEFF);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (dCtx) => DraggableScrollableSheet(
            initialChildSize: 0.55,
            minChildSize: 0.35,
            maxChildSize: 0.92,
            expand: false,
            builder:
                (_, scrollCtrl) => Container(
                  decoration: const BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Drag handle
                      Center(
                        child: Container(
                          margin: const EdgeInsets.only(top: 10, bottom: 2),
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      // Title bar
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: accentSoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.info_outline_rounded,
                                size: 16,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                widget.sop.taskName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => Navigator.pop(dCtx),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: border),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 15,
                                  color: inkLight,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Scrollable content
                      Expanded(
                        child: ListView(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 32),
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                color: white,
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
                                            color: accentSoft,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.description_outlined,
                                            size: 14,
                                            color: accent,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text(
                                          'Task Info',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Divider(height: 1, color: border),
                                  // Objective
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
                                                  color: objColor,
                                                  borderRadius:
                                                      BorderRadius.circular(2),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              const Text(
                                                'Objective',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: objColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            objective,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: ink,
                                              height: 1.65,
                                            ),
                                          ),
                                          if (description.isNotEmpty)
                                            const SizedBox(height: 16),
                                        ],
                                      ),
                                    ),
                                  // Description
                                  if (description.isNotEmpty)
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
                                          if (objective.isNotEmpty) ...[
                                            const Divider(
                                              height: 1,
                                              color: border,
                                            ),
                                            const SizedBox(height: 14),
                                          ],
                                          Row(
                                            children: [
                                              Container(
                                                width: 3,
                                                height: 14,
                                                decoration: BoxDecoration(
                                                  color: descColor,
                                                  borderRadius:
                                                      BorderRadius.circular(2),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              const Text(
                                                'Description',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: descColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            description,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: inkLight,
                                              height: 1.65,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  // Department
                                  if (department.isNotEmpty) ...[
                                    const Divider(height: 1, color: border),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        12,
                                        14,
                                        12,
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 3,
                                            height: 14,
                                            decoration: BoxDecoration(
                                              color: deptColor,
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          const Text(
                                            'Department',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: deptColor,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: deptColor.withOpacity(0.1),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              department,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: deptColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  // Total Weightage
                                  const Divider(height: 1, color: border),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      12,
                                      14,
                                      12,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 3,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            color: weightColor,
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text(
                                          'Total Weightage',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: weightColor,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: weightColor.withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.percent_rounded,
                                                size: 10,
                                                color: weightColor,
                                              ),
                                              const SizedBox(width: 2),
                                              Text(
                                                '$totalWeightage',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: weightColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Frequency
                                  const Divider(height: 1, color: border),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      12,
                                      14,
                                      14,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 3,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            color: freqColor,
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text(
                                          'Frequency',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: freqColor,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: freqColor.withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            frequency,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: freqColor,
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
    return GestureDetector(
      onTap: widget.onEdit,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: widget.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: widget.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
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
                      // Task name + time badge column
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 2),
                            // Task name row — tap opens info popup only
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _showInfoPopup(context),
                              child: Row(
                                children: [
                                  // Status dot
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color:
                                          widget.sop.isActive
                                              ? widget.success
                                              : widget.danger,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      widget.sop.taskName,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: widget.ink,
                                        letterSpacing: -0.2,
                                        height: 1.3,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            // Time badge — bubbles up to outer card onEdit
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF2F4FA),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 11,
                                    color: widget.inkLight,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${widget.startTime} – ${widget.endTime}'
                                    '${widget.duration.isNotEmpty ? " · ${widget.duration}" : ""}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: widget.inkLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Toggle — intercepts tap, does not bubble to card
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                        child: Transform.scale(
                          scale: 0.75,
                          child: Switch(
                            value: widget.sop.isActive,
                            onChanged: (value) => widget.onStatusToggle(value),
                            activeColor: widget.success,
                            activeTrackColor: widget.success.withOpacity(0.4),
                            inactiveThumbColor: widget.danger,
                            inactiveTrackColor: widget.danger.withOpacity(0.4),
                          ),
                        ),
                      ),
                      // Expand arrow — intercepts tap, does not bubble to card
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _toggleExpand,
                        child: AnimatedRotation(
                          duration: const Duration(milliseconds: 300),
                          turns: _isExpanded ? 0.5 : 0,
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF2F4FA),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: widget.border),
                            ),
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: widget.inkLight,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Expandable area — KRA chips only
            SizeTransition(
              sizeFactor: _expandAnimation,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F4FA),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(18),
                  ),
                  border: Border(top: BorderSide(color: widget.border)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 10),
                    if (widget.sop.keyResultAreas.isNotEmpty) ...[
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: widget.primaryLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(
                              Icons.track_changes_rounded,
                              size: 11,
                              color: widget.primary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Key Result Areas',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: widget.inkLight,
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
                            widget.sop.keyResultAreas.map((kra) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: widget.primaryLight,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: widget.primary.withOpacity(0.25),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: widget.primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      kra.kraName,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: widget.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                      ),
                    ] else
                      Text(
                        'No KRAs defined',
                        style: TextStyle(fontSize: 11, color: widget.inkLight),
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
}

// SOP Form Modal
class _SopFormModal extends StatefulWidget {
  final Employee employee;
  final SopTask? existingSop;

  /// Full detail data from get_employee_task_details API (used in edit mode)
  final Map<String, dynamic>? taskDetailData;
  final String? suggestedStartTime;
  final VoidCallback onSave;

  const _SopFormModal({
    required this.employee,
    this.existingSop,
    this.taskDetailData,
    this.suggestedStartTime,
    required this.onSave,
  });

  @override
  State<_SopFormModal> createState() => _SopFormModalState();
}

class _SopFormModalState extends State<_SopFormModal>
    with TickerProviderStateMixin {
  final ApiService _apiService = ApiService();
  final _formKey = GlobalKey<FormState>();
  late AnimationController _slideController;
  late Animation<Offset> _slideAnimation;

  // Form controllers
  final _taskNameController = TextEditingController();
  final _startTimeController = TextEditingController();
  final _endTimeController = TextEditingController();
  final _weightageController = TextEditingController();
  final _bufferTimeController = TextEditingController();
  final _objectiveController = TextEditingController();
  final _descriptionController = TextEditingController();

  String _selectedDepartment = 'Sales';
  String _frequencyType = 'daily';
  List<int> _selectedDays = [];
  List<Map<String, int>> _selectedSegments = [];
  List<Map<String, dynamic>> _kras = [];

  bool _isLoading = false;
  bool _isEditing = false;

  static const Color _primary = Color(0xFF3B6FFF);
  static const Color _primaryDark = Color(0xFF6C4EFF);
  static const Color _primaryLight = Color(0xFFEAEEFF);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);

  final List<String> _departments = [
    'Sales',
    'HR',
    'Marketing',
    'CRM',
    'Operations',
    'Tech',
    'Admin',
  ];
  final List<String> _weekDays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];
  final List<String> _monthlySegments = [
    '1-3',
    '4-6',
    '7-9',
    '10-12',
    '13-15',
    '16-18',
    '19-21',
    '22-24',
    '25-27',
    '28-31',
  ];

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
    );

    _isEditing = widget.existingSop != null;
    _initializeForm();
    _slideController.forward();
  }

  @override
  void dispose() {
    _slideController.dispose();
    _taskNameController.dispose();
    _startTimeController.dispose();
    _endTimeController.dispose();
    _weightageController.dispose();
    _bufferTimeController.dispose();
    _objectiveController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _initializeForm() {
    if (_isEditing) {
      // Prefer full detail data from API; fall back to list-level SopTask fields
      final detail = widget.taskDetailData;
      final sop = widget.existingSop;

      if (detail != null) {
        // --- Populate from get_employee_task_details response ---
        _taskNameController.text = detail['task_name'] as String? ?? '';
        _objectiveController.text = detail['objective'] as String? ?? '';
        _descriptionController.text = detail['description'] as String? ?? '';
        _selectedDepartment = detail['department'] as String? ?? 'Sales';

        final schedule = detail['schedule'] as Map<String, dynamic>? ?? {};
        _startTimeController.text =
            schedule['scheduled_start'] as String? ?? '';
        _endTimeController.text = schedule['scheduled_end'] as String? ?? '';
        _bufferTimeController.text = (schedule['buffer_time'] ?? 0).toString();

        _weightageController.text = (detail['total_weightage'] ?? 0).toString();

        final freq = detail['frequency'] as Map<String, dynamic>? ?? {};
        _frequencyType = freq['type'] as String? ?? 'daily';
        final freqConfig = freq['config'] as Map<String, dynamic>?;
        if (freqConfig != null) {
          if (_frequencyType == 'weekly' && freqConfig['days'] != null) {
            _selectedDays = List<int>.from(freqConfig['days']);
          } else if (_frequencyType == 'monthly' &&
              freqConfig['segments'] != null) {
            _selectedSegments = List<Map<String, int>>.from(
              (freqConfig['segments'] as List).map(
                (s) => {'start': s['start'] as int, 'end': s['end'] as int},
              ),
            );
          }
        }

        // Build _kras from key_result_areas in detail response
        final rawKras = detail['key_result_areas'] as List<dynamic>? ?? [];
        _kras =
            rawKras.map((kraRaw) {
              final kra = kraRaw as Map<String, dynamic>;
              final rawKpis = kra['kpis'] as List<dynamic>? ?? [];
              return {
                'name': kra['kra_name'] ?? '',
                'weightage': (kra['weightage'] ?? 0) as num,
                'department': kra['department'] ?? _selectedDepartment,
                'kpis':
                    rawKpis.map((kpiRaw) {
                      final kpi = kpiRaw as Map<String, dynamic>;
                      final rawScores =
                          kpi['score_labels'] as List<dynamic>? ?? [];
                      return {
                        'name': kpi['kpi_name'] ?? '',
                        'target': (kpi['target_value'] ?? 100) as num,
                        'scores':
                            rawScores.map((sl) {
                              final s = sl as Map<String, dynamic>;
                              return {
                                'label': s['label'] ?? '',
                                'score': (s['score'] ?? 0) as num,
                              };
                            }).toList(),
                      };
                    }).toList(),
              };
            }).toList();
      } else if (sop != null) {
        // Fallback: use the SopTask from the list
        _taskNameController.text = sop.taskName;
        _startTimeController.text = sop.startTime ?? '';
        _endTimeController.text = sop.endTime ?? '';
        _weightageController.text = sop.totalWeightage.toString();
        _bufferTimeController.text = (sop.bufferTime ?? 0).toString();
        _objectiveController.text = sop.objective;
        _descriptionController.text = sop.description;
        _selectedDepartment = sop.department;
        _frequencyType = sop.frequencyType;
        _kras =
            sop.keyResultAreas
                .map(
                  (kra) => {
                    'name': kra.kraName,
                    'weightage': kra.weightage,
                    'department': kra.department,
                    'kpis':
                        kra.kpiIndicators
                            .map(
                              (kpi) => {
                                'name': kpi.kpiName,
                                'target': kpi.targetValue,
                                'scores':
                                    kpi.scoreLabels
                                        .map(
                                          (score) => {
                                            'label': score.label,
                                            'score': score.score,
                                          },
                                        )
                                        .toList(),
                              },
                            )
                            .toList(),
                  },
                )
                .toList();

        if (sop.frequencyConfig != null) {
          if (_frequencyType == 'weekly' &&
              sop.frequencyConfig!['days'] != null) {
            _selectedDays = List<int>.from(sop.frequencyConfig!['days']);
          } else if (_frequencyType == 'monthly' &&
              sop.frequencyConfig!['segments'] != null) {
            _selectedSegments = List<Map<String, int>>.from(
              (sop.frequencyConfig!['segments'] as List).map(
                (s) => {'start': s['start'] as int, 'end': s['end'] as int},
              ),
            );
          }
        }
      }
    } else {
      // Add mode - auto-fill start time
      if (widget.suggestedStartTime != null &&
          widget.suggestedStartTime!.isNotEmpty) {
        _startTimeController.text = widget.suggestedStartTime!;
        // Suggest default end time (1 hour later)
        final parts = widget.suggestedStartTime!.split(':');
        if (parts.length == 2) {
          int hour = int.parse(parts[0]);
          int minute = int.parse(parts[1]);
          hour = (hour + 1) % 24;
          _endTimeController.text =
              '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
        }
      }

      // Add initial KRA
      _addKra();
    }

    // Validate weightage after form loads
    WidgetsBinding.instance.addPostFrameCallback((_) => _validateWeightages());
  }

  void _addKra() {
    setState(() {
      _kras.add({
        'name': '',
        'weightage': 0.0,
        'department': _selectedDepartment,
        'kpis': [],
      });
    });
    _addKpiToKra(_kras.length - 1);
  }

  void _removeKra(int index) {
    setState(() {
      _kras.removeAt(index);
    });
    _validateWeightages();
  }

  void _addKpiToKra(int kraIndex) {
    setState(() {
      _kras[kraIndex]['kpis'].add({'name': '', 'target': 0.0, 'scores': []});
    });
    _addScoreToKpi(kraIndex, (_kras[kraIndex]['kpis'] as List).length - 1);
  }

  void _removeKpiFromKra(int kraIndex, int kpiIndex) {
    setState(() {
      _kras[kraIndex]['kpis'].removeAt(kpiIndex);
    });
  }

  void _addScoreToKpi(int kraIndex, int kpiIndex) {
    setState(() {
      _kras[kraIndex]['kpis'][kpiIndex]['scores'].add({
        'label': '',
        'score': 0.0,
      });
    });
  }

  void _removeScoreFromKpi(int kraIndex, int kpiIndex, int scoreIndex) {
    setState(() {
      _kras[kraIndex]['kpis'][kpiIndex]['scores'].removeAt(scoreIndex);
    });
  }

  double _calculateTotalKraWeightage() {
    double total = 0;
    for (var kra in _kras) {
      total += (kra['weightage'] as num).toDouble();
    }
    return total;
  }

  void _validateWeightages() {
    setState(() {});
  }

  // ---------- Required-field validators ----------
  String? _requiredValidator(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  String? _requiredNumberValidator(String? v) {
    if (v == null || v.trim().isEmpty) return 'Required';
    if (double.tryParse(v.trim()) == null) return 'Enter a number';
    return null;
  }

  /// Checks the parts of the form that are not plain text fields.
  /// Returns an error message, or null if everything is filled in.
  String? _validateStructure() {
    if (_frequencyType == 'weekly' && _selectedDays.isEmpty) {
      return 'Please select at least one day for weekly frequency';
    }
    if (_frequencyType == 'monthly' && _selectedSegments.isEmpty) {
      return 'Please select at least one date range for monthly frequency';
    }
    if (_kras.isEmpty) return 'Please add at least one Key Result Area';
    for (var k = 0; k < _kras.length; k++) {
      final kpis = _kras[k]['kpis'] as List;
      if (kpis.isEmpty) return 'KRA ${k + 1}: please add at least one KPI';
      for (var p = 0; p < kpis.length; p++) {
        if ((kpis[p]['scores'] as List).isEmpty) {
          return 'KRA ${k + 1}, KPI ${p + 1}: please add at least one score';
        }
      }
    }
    return null;
  }

  Future<void> _saveSop() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill in all the required fields'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final structureError = _validateStructure();
    if (structureError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(structureError),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final taskWeightage = double.tryParse(_weightageController.text) ?? 0;
    final totalKraWeightage = _calculateTotalKraWeightage();

    if ((taskWeightage - totalKraWeightage).abs() > 0.01) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Weightage mismatch!\nTask: $taskWeightage%, KRAs: $totalKraWeightage%',
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      Map<String, dynamic> payload;

      if (_isEditing) {
        payload = {
          'sop_id': widget.existingSop!.id,
          'employee_id': widget.employee.id,
          'employee_name': widget.employee.name,
          'designation': widget.employee.designation,
          'department': _selectedDepartment,
          'task_name': _taskNameController.text,
          'start_time':
              _startTimeController.text.isEmpty
                  ? null
                  : _startTimeController.text,
          'end_time':
              _endTimeController.text.isEmpty ? null : _endTimeController.text,
          'buffer_time': int.tryParse(_bufferTimeController.text) ?? 0,
          'description':
              _descriptionController.text.isEmpty
                  ? null
                  : _descriptionController.text,
          'objective':
              _objectiveController.text.isEmpty
                  ? null
                  : _objectiveController.text,
          'total_weightage': taskWeightage,
          'frequency_type': _frequencyType,
          'frequency_config': _buildFrequencyConfig(),
          'key_result_areas':
              _kras
                  .map(
                    (kra) => {
                      'kra_name': kra['name'],
                      'weightage': kra['weightage'],
                      'department': kra['department'],
                      'kpi_indicators':
                          (kra['kpis'] as List)
                              .map(
                                (kpi) => {
                                  'kpi_name': kpi['name'],
                                  'target_value': kpi['target'],
                                  'score_labels':
                                      (kpi['scores'] as List)
                                          .map(
                                            (score) => {
                                              'label': score['label'],
                                              'score': score['score'],
                                            },
                                          )
                                          .toList(),
                                },
                              )
                              .toList(),
                    },
                  )
                  .toList(),
        };

        await _apiService.callApi(
          requestTag: 'edit_employee_sop',
          vcon: payload,
          requireAuth: true,
        );
      } else {
        payload = {
          'employee_id': widget.employee.id,
          'employee_name': widget.employee.name,
          'designation': widget.employee.designation,
          'department': _selectedDepartment,
          'task_name': _taskNameController.text,
          'start_time':
              _startTimeController.text.isEmpty
                  ? null
                  : _startTimeController.text,
          'end_time':
              _endTimeController.text.isEmpty ? null : _endTimeController.text,
          'buffer_time': int.tryParse(_bufferTimeController.text) ?? 0,
          'description':
              _descriptionController.text.isEmpty
                  ? null
                  : _descriptionController.text,
          'objective':
              _objectiveController.text.isEmpty
                  ? null
                  : _objectiveController.text,
          'weightage': taskWeightage,
          'frequency_type': _frequencyType,
          'frequency_config': _buildFrequencyConfig(),
          'key_results_area':
              _kras
                  .map(
                    (kra) => {
                      'name': kra['name'],
                      'weightage': kra['weightage'],
                      'department': kra['department'],
                      'kpis':
                          (kra['kpis'] as List)
                              .map(
                                (kpi) => {
                                  'name': kpi['name'],
                                  'target_value': kpi['target'],
                                  'possible_scores':
                                      (kpi['scores'] as List)
                                          .map(
                                            (score) => {
                                              'label': score['label'],
                                              'score': score['score'],
                                            },
                                          )
                                          .toList(),
                                },
                              )
                              .toList(),
                    },
                  )
                  .toList(),
        };

        await _apiService.callApi(
          requestTag: 'create_employee_sop',
          vcon: payload,
          requireAuth: true,
        );
      }

      widget.onSave();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error saving SOP: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Map<String, dynamic>? _buildFrequencyConfig() {
    if (_frequencyType == 'daily') return null;
    if (_frequencyType == 'weekly') {
      if (_selectedDays.isEmpty) return null;
      return {'days': _selectedDays};
    }
    if (_selectedSegments.isEmpty) return null;
    return {'segments': _selectedSegments};
  }

  @override
  Widget build(BuildContext context) {
    final totalKraWeightage = _calculateTotalKraWeightage();
    final taskWeightage = double.tryParse(_weightageController.text) ?? 0;
    final weightageValid = (taskWeightage - totalKraWeightage).abs() <= 0.01;

    return Scaffold(
      backgroundColor: _white,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
          onPressed: () => Navigator.pop(context),
          padding: const EdgeInsets.only(left: 8),
        ),
        leadingWidth: 40,
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _isEditing ? Icons.edit_rounded : Icons.add_rounded,
                size: 18,
                color: _primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isEditing ? 'Edit Task' : 'Add New Task',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  Text(
                    widget.employee.name,
                    style: const TextStyle(fontSize: 11, color: _inkLight),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: _border),
        ),
      ),
      body: Column(
        children: [
          // Form content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Task Name
                    const Text(
                      'Task Name *',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _taskNameController,
                      decoration: InputDecoration(
                        hintText: 'Enter task name',
                        filled: true,
                        fillColor: _surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                      validator: _requiredValidator,
                    ),
                    const SizedBox(height: 16),

                    // Time Schedule
                    const Text(
                      'Time Schedule *',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _startTimeController,
                            validator: _requiredValidator,
                            decoration: InputDecoration(
                              hintText: 'Start time',
                              prefixIcon: const Icon(
                                Icons.access_time_rounded,
                                size: 18,
                              ),
                              filled: true,
                              fillColor: _surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text('to'),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _endTimeController,
                            validator: _requiredValidator,
                            decoration: InputDecoration(
                              hintText: 'End time',
                              prefixIcon: const Icon(
                                Icons.access_time_rounded,
                                size: 18,
                              ),
                              filled: true,
                              fillColor: _surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Department & Weightage
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Department *',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: _surface,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _selectedDepartment,
                                    isExpanded: true,
                                    icon: Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      color: _primary,
                                    ),
                                    items:
                                        _departments.map((dept) {
                                          return DropdownMenuItem(
                                            value: dept,
                                            child: Text(dept),
                                          );
                                        }).toList(),
                                    onChanged:
                                        (value) => setState(
                                          () => _selectedDepartment = value!,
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
                              const Text(
                                'Weightage (%) *',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _weightageController,
                                validator: _requiredNumberValidator,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  hintText: '0',
                                  filled: true,
                                  fillColor: _surface,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                onChanged: (_) => _validateWeightages(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Buffer Time
                    const Text(
                      'Buffer Time (minutes) *',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _bufferTimeController,
                      validator: _requiredNumberValidator,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: '0',
                        filled: true,
                        fillColor: _surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Objective & Description
                    const Text(
                      'Objective *',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _objectiveController,
                      validator: _requiredValidator,
                      decoration: InputDecoration(
                        hintText: 'Enter objective',
                        filled: true,
                        fillColor: _surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    const Text(
                      'Description *',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _descriptionController,
                      validator: _requiredValidator,
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: 'Enter description',
                        filled: true,
                        fillColor: _surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Frequency
                    const Text(
                      'Frequency *',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _frequencyType,
                          isExpanded: true,
                          icon: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: _primary,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'daily',
                              child: Text('Daily'),
                            ),
                            DropdownMenuItem(
                              value: 'weekly',
                              child: Text('Weekly'),
                            ),
                            DropdownMenuItem(
                              value: 'monthly',
                              child: Text('Monthly'),
                            ),
                          ],
                          onChanged:
                              (value) =>
                                  setState(() => _frequencyType = value!),
                        ),
                      ),
                    ),

                    if (_frequencyType == 'weekly') ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Select Days',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: _inkLight,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: List.generate(7, (index) {
                          final dayNum = index + 1;
                          final isSelected = _selectedDays.contains(dayNum);
                          return FilterChip(
                            label: Text(_weekDays[index]),
                            selected: isSelected,
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedDays.add(dayNum);
                                } else {
                                  _selectedDays.remove(dayNum);
                                }
                              });
                            },
                            backgroundColor: _surface,
                            selectedColor: _primaryLight,
                            checkmarkColor: _primary,
                            labelStyle: TextStyle(
                              color: isSelected ? _primary : _ink,
                              fontWeight:
                                  isSelected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                            ),
                          );
                        }),
                      ),
                    ],

                    if (_frequencyType == 'monthly') ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Select Date Ranges',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: _inkLight,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: List.generate(10, (index) {
                          final segment = _monthlySegments[index];
                          final isSelected = _selectedSegments.any(
                            (s) => '${s['start']}-${s['end']}' == segment,
                          );
                          final parts = segment.split('-');
                          return FilterChip(
                            label: Text(segment),
                            selected: isSelected,
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedSegments.add({
                                    'start': int.parse(parts[0]),
                                    'end': int.parse(parts[1]),
                                  });
                                } else {
                                  _selectedSegments.removeWhere(
                                    (s) =>
                                        '${s['start']}-${s['end']}' == segment,
                                  );
                                }
                              });
                            },
                            backgroundColor: _surface,
                            selectedColor: _primaryLight,
                            checkmarkColor: _primary,
                            labelStyle: TextStyle(
                              color: isSelected ? _primary : _ink,
                              fontWeight:
                                  isSelected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                            ),
                          );
                        }),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Key Result Areas Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: _primaryLight,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.timeline_rounded,
                                size: 16,
                                color: _primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Key Result Areas *',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                          ],
                        ),
                        // Weightage status
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color:
                                weightageValid
                                    ? Colors.green.withOpacity(0.1)
                                    : Colors.red.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                weightageValid
                                    ? Icons.check_circle_rounded
                                    : Icons.warning_rounded,
                                size: 14,
                                color:
                                    weightageValid ? Colors.green : Colors.red,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'KRA ${totalKraWeightage.toStringAsFixed(totalKraWeightage == totalKraWeightage.roundToDouble() ? 0 : 1)}% / ${taskWeightage.toStringAsFixed(taskWeightage == taskWeightage.roundToDouble() ? 0 : 1)}%',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      weightageValid
                                          ? Colors.green
                                          : Colors.red,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // KRAs List
                    ...List.generate(_kras.length, (kraIndex) {
                      final kra = _kras[kraIndex];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: _surface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [_primary, _primaryDark],
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Center(
                                      child: Text(
                                        '${kraIndex + 1}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: _white,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: kra['name'],
                                      validator: _requiredValidator,
                                      decoration: const InputDecoration(
                                        hintText: 'KRA Name',
                                        border: InputBorder.none,
                                        isDense: true,
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                      onChanged: (value) => kra['name'] = value,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 80,
                                    child: TextFormField(
                                      initialValue: kra['weightage'].toString(),
                                      validator: _requiredNumberValidator,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        hintText: 'Weight',
                                        border: InputBorder.none,
                                        suffixText: '%',
                                        isDense: true,
                                      ),
                                      textAlign: TextAlign.right,
                                      onChanged: (value) {
                                        kra['weightage'] =
                                            double.tryParse(value) ?? 0;
                                        _validateWeightages();
                                      },
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () => _removeKra(kraIndex),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    color: Colors.red,
                                  ),
                                ],
                              ),
                            ),

                            // KPIs
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              child: Column(
                                children: [
                                  ...List.generate((kra['kpis'] as List).length, (
                                    kpiIndex,
                                  ) {
                                    final kpi = kra['kpis'][kpiIndex];
                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 12),
                                      decoration: BoxDecoration(
                                        color: _white,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.all(10),
                                            child: Column(
                                              children: [
                                                Row(
                                                  children: [
                                                    Container(
                                                      width: 22,
                                                      height: 22,
                                                      decoration: BoxDecoration(
                                                        color: _primaryLight,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              6,
                                                            ),
                                                      ),
                                                      child: Center(
                                                        child: Text(
                                                          '${kpiIndex + 1}',
                                                          style: TextStyle(
                                                            fontSize: 10,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: _primary,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: TextFormField(
                                                        initialValue:
                                                            kpi['name'],
                                                        validator:
                                                            _requiredValidator,
                                                        decoration:
                                                            const InputDecoration(
                                                              hintText:
                                                                  'KPI Name',
                                                              border:
                                                                  InputBorder
                                                                      .none,
                                                              isDense: true,
                                                            ),
                                                        onChanged:
                                                            (value) =>
                                                                kpi['name'] =
                                                                    value,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    SizedBox(
                                                      width: 80,
                                                      child: TextFormField(
                                                        initialValue:
                                                            kpi['target']
                                                                .toString(),
                                                        validator:
                                                            _requiredNumberValidator,
                                                        keyboardType:
                                                            TextInputType
                                                                .number,
                                                        decoration:
                                                            const InputDecoration(
                                                              hintText:
                                                                  'Target',
                                                              border:
                                                                  InputBorder
                                                                      .none,
                                                              isDense: true,
                                                            ),
                                                        textAlign:
                                                            TextAlign.right,
                                                        onChanged:
                                                            (value) =>
                                                                kpi['target'] =
                                                                    double.tryParse(
                                                                      value,
                                                                    ) ??
                                                                    0,
                                                      ),
                                                    ),
                                                    IconButton(
                                                      icon: const Icon(
                                                        Icons.close_rounded,
                                                        size: 16,
                                                      ),
                                                      onPressed:
                                                          () =>
                                                              _removeKpiFromKra(
                                                                kraIndex,
                                                                kpiIndex,
                                                              ),
                                                      padding: EdgeInsets.zero,
                                                      constraints:
                                                          const BoxConstraints(),
                                                      color: Colors.red
                                                          .withOpacity(0.7),
                                                    ),
                                                  ],
                                                ),

                                                // Scores
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 8,
                                                      ),
                                                  child: Column(
                                                    children: [
                                                      ...List.generate(
                                                        (kpi['scores'] as List)
                                                            .length,
                                                        (scoreIndex) {
                                                          final score =
                                                              kpi['scores'][scoreIndex];
                                                          return Padding(
                                                            padding:
                                                                const EdgeInsets.only(
                                                                  bottom: 6,
                                                                ),
                                                            child: Row(
                                                              children: [
                                                                Container(
                                                                  width: 20,
                                                                  height: 20,
                                                                  decoration: BoxDecoration(
                                                                    color: Colors
                                                                        .green
                                                                        .withOpacity(
                                                                          0.1,
                                                                        ),
                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                          4,
                                                                        ),
                                                                  ),
                                                                  child: Center(
                                                                    child: Text(
                                                                      '${scoreIndex + 1}',
                                                                      style: TextStyle(
                                                                        fontSize:
                                                                            9,
                                                                        fontWeight:
                                                                            FontWeight.w700,
                                                                        color:
                                                                            Colors.green,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 6,
                                                                ),
                                                                Expanded(
                                                                  child: TextFormField(
                                                                    initialValue:
                                                                        score['label'],
                                                                    validator:
                                                                        _requiredValidator,
                                                                    decoration: const InputDecoration(
                                                                      hintText:
                                                                          'Label',
                                                                      border:
                                                                          InputBorder
                                                                              .none,
                                                                      isDense:
                                                                          true,
                                                                      contentPadding:
                                                                          EdgeInsets
                                                                              .zero,
                                                                    ),
                                                                    style: const TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                    ),
                                                                    onChanged:
                                                                        (
                                                                          value,
                                                                        ) =>
                                                                            score['label'] =
                                                                                value,
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 8,
                                                                ),
                                                                SizedBox(
                                                                  width: 60,
                                                                  child: TextFormField(
                                                                    initialValue:
                                                                        score['score']
                                                                            .toString(),
                                                                    validator:
                                                                        _requiredNumberValidator,
                                                                    keyboardType:
                                                                        TextInputType
                                                                            .number,
                                                                    decoration: const InputDecoration(
                                                                      hintText:
                                                                          'Score',
                                                                      border:
                                                                          InputBorder
                                                                              .none,
                                                                      suffixText:
                                                                          '%',
                                                                      isDense:
                                                                          true,
                                                                    ),
                                                                    textAlign:
                                                                        TextAlign
                                                                            .right,
                                                                    style: const TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                    ),
                                                                    onChanged:
                                                                        (
                                                                          value,
                                                                        ) =>
                                                                            score['score'] =
                                                                                double.tryParse(value) ??
                                                                                0,
                                                                  ),
                                                                ),
                                                                IconButton(
                                                                  icon: const Icon(
                                                                    Icons
                                                                        .close_rounded,
                                                                    size: 14,
                                                                  ),
                                                                  onPressed:
                                                                      () => _removeScoreFromKpi(
                                                                        kraIndex,
                                                                        kpiIndex,
                                                                        scoreIndex,
                                                                      ),
                                                                  padding:
                                                                      EdgeInsets
                                                                          .zero,
                                                                  constraints:
                                                                      const BoxConstraints(),
                                                                  color: Colors
                                                                      .red
                                                                      .withOpacity(
                                                                        0.5,
                                                                      ),
                                                                ),
                                                              ],
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                      Align(
                                                        alignment:
                                                            Alignment
                                                                .centerLeft,
                                                        child: TextButton.icon(
                                                          onPressed:
                                                              () =>
                                                                  _addScoreToKpi(
                                                                    kraIndex,
                                                                    kpiIndex,
                                                                  ),
                                                          icon: const Icon(
                                                            Icons.add_rounded,
                                                            size: 14,
                                                          ),
                                                          label: const Text(
                                                            'Add Score',
                                                            style: TextStyle(
                                                              fontSize: 11,
                                                            ),
                                                          ),
                                                          style: TextButton.styleFrom(
                                                            foregroundColor:
                                                                _primary,
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 8,
                                                                  vertical: 4,
                                                                ),
                                                            minimumSize:
                                                                Size.zero,
                                                            tapTargetSize:
                                                                MaterialTapTargetSize
                                                                    .shrinkWrap,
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
                                      ),
                                    );
                                  }),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      onPressed: () => _addKpiToKra(kraIndex),
                                      icon: const Icon(
                                        Icons.add_rounded,
                                        size: 14,
                                      ),
                                      label: const Text(
                                        'Add KPI',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      style: TextButton.styleFrom(
                                        foregroundColor: _primary,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),

                    // Add KRA button
                    Center(
                      child: TextButton.icon(
                        onPressed: _addKra,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text(
                          'Add Key Result Area',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: _primary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),

          // Bottom buttons
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: _border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _inkLight,
                      side: BorderSide(color: _border),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _saveSop,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primary,
                      foregroundColor: _white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child:
                        _isLoading
                            ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                            : const Text(
                              'Save',
                              style: TextStyle(fontWeight: FontWeight.w600),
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
