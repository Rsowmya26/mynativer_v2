// lib/screens/sop_manager_screen.dart
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/sop_manager/sop_models.dart';
import '../../services/api_service.dart';
import '../../models/sop_models.dart' hide SopTask;

class SopManagerScreen extends StatefulWidget {
  const SopManagerScreen({super.key});

  @override
  State<SopManagerScreen> createState() => _SopManagerScreenState();
}

class _SopManagerScreenState extends State<SopManagerScreen>
    with TickerProviderStateMixin {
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
  final TextEditingController _employeeSearchController = TextEditingController();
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
        requestTag: 'get_employee_sop_manager',
        vcon: {
          'employee_id': _selectedEmployee!.id,
          'page': _currentPage,
          'limit': _itemsPerPage,
          'sort_by': 'start_time',
          'sort_order': 'ASC',
        },
        requireAuth: true,
      );

      if (response['content']?['error'] == false) {
        final List<dynamic> sopsData = response['content']?['data'] ?? [];
        setState(() {
          _sops =
              sopsData
                  .map((s) => SopTask.fromJson(s as Map<String, dynamic>))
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

  List<SopTask> get _filteredSops {
    var sops = _sops;
    if (_selectedDepartment != 'All') {
      sops = sops.where((sop) => sop.department == _selectedDepartment).toList();
    }
    if (_taskSearchQuery.isNotEmpty) {
      final q = _taskSearchQuery.toLowerCase();
      sops = sops
          .where((sop) =>
      sop.taskName.toLowerCase().contains(q) ||
          (sop.department?.toLowerCase().contains(q) ?? false))
          .toList();
    }
    return sops;
  }

  List<Employee> get _filteredEmployees {
    if (_employeeSearchQuery.isEmpty) return _employees;
    final q = _employeeSearchQuery.toLowerCase();
    return _employees
        .where((e) => e.name.toLowerCase().contains(q))
        .toList();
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
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _primaryLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 16,
                color: _primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_purple, Color(0xFF6D28D9)],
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.people_alt_rounded,
                  size: 16,
                  color: _primary,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Select Employee',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    Text(
                      'Choose an employee to manage their SOPs',
                      style: TextStyle(fontSize: 12, color: _inkLight),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Employee search box
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Container(
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: _employeeSearchController,
              onChanged: (val) =>
                  setState(() => _employeeSearchQuery = val.trim()),
              style: const TextStyle(fontSize: 14, color: _ink),
              decoration: InputDecoration(
                hintText: 'Search by employee name...',
                hintStyle: const TextStyle(fontSize: 14, color: _inkLighter),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: _inkLighter,
                ),
                suffixIcon: _employeeSearchQuery.isNotEmpty
                    ? IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: _inkLighter,
                  ),
                  onPressed: () {
                    _employeeSearchController.clear();
                    setState(() => _employeeSearchQuery = '');
                  },
                )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
            ),
          ),
        ),

        Expanded(
          child: filtered.isEmpty
              ? Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.person_search_rounded,
                  size: 48,
                  color: _inkLighter,
                ),
                const SizedBox(height: 12),
                Text(
                  'No employees match "$_employeeSearchQuery"',
                  style: const TextStyle(
                    fontSize: 14,
                    color: _inkLight,
                  ),
                ),
              ],
            ),
          )
              : GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            gridDelegate:
            const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.9,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
            ),
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final employee = filtered[index];
              return _EmployeeCard(
                employee: employee,
                initials: _getInitials(employee.name),
                onTap: () => _selectEmployee(employee),
                primary: _primary,
                primaryLight: _primaryLight,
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

  Widget _buildSopManagementView() {
    return Column(
      children: [
        // Selected employee header
        Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [_primary, _primaryDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: _primary.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: _white.withOpacity(0.2),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _white.withOpacity(0.4),
                        width: 2,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        _getInitials(_selectedEmployee!.name),
                        style: const TextStyle(
                          fontSize: 20,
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
                          _selectedEmployee!.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: _white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _selectedEmployee!.designation,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: _white.withOpacity(0.9),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'ID: ${_selectedEmployee!.id}',
                              style: TextStyle(
                                fontSize: 10,
                                color: _white.withOpacity(0.7),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: _resetSelection,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: _white,
                        size: 18,
                      ),
                    ),
                  ),
                ],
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
                    items: _departments.map((dept) {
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
                    onChanged: (val) =>
                        setState(() => _taskSearchQuery = val.trim()),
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
                      suffixIcon: _taskSearchQuery.isNotEmpty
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

    // Get last end time for auto-fill in add mode
    String? suggestedStartTime;
    if (!isEditing) {
      suggestedStartTime = await _getLastEndTimeForEmployee(
        _selectedEmployee!.id,
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) => _SopFormModal(
        employee: _selectedEmployee!,
        existingSop: sop,
        suggestedStartTime: suggestedStartTime,
        onSave: () {
          _loadSops();
          Navigator.pop(context);
        },
      ),
    );
  }

  Future<String?> _getLastEndTimeForEmployee(String employeeId) async {
    try {
      final response = await _apiService.callApi(
        requestTag: 'get_employee_sop_manager',
        vcon: {
          'employee_id': employeeId,
          'page': 1,
          'limit': 100,
          'sort_by': 'end_time',
          'sort_order': 'DESC',
        },
        requireAuth: true,
      );

      final List<dynamic> tasks = response['content']?['data'] ?? [];
      final tasksWithEndTime =
      tasks.where((t) {
        final endTime = t['end_time'];
        return endTime != null && endTime.isNotEmpty && endTime != '00:00';
      }).toList();

      if (tasksWithEndTime.isNotEmpty) {
        return tasksWithEndTime.first['end_time'];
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

  @override
  Widget build(BuildContext context) {
    return Container(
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _toggleExpand,
          borderRadius: BorderRadius.circular(18),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        // Status indicator
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color:
                            widget.sop.isActive
                                ? widget.success
                                : widget.danger,
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Task name
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.sop.taskName,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: widget.ink,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 10,
                                    color: widget.inkLight,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    '${widget.startTime} - ${widget.endTime}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: widget.inkLight,
                                    ),
                                  ),
                                  if (widget.duration.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      width: 3,
                                      height: 3,
                                      decoration: BoxDecoration(
                                        color: widget.inkLight,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      widget.duration,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: widget.inkLight,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        // Weightage badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: widget.primaryLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.percent_rounded,
                                size: 10,
                                color: Color(0xFF3B6FFF),
                              ),
                              const SizedBox(width: 2),
                              Text(
                                '${widget.sop.totalWeightage}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: widget.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Expand icon
                        AnimatedRotation(
                          duration: const Duration(milliseconds: 300),
                          turns: _isExpanded ? 0.5 : 0,
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: widget.inkLight,
                          ),
                        ),
                      ],
                    ),

                    // Department row
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: widget.primaryLight,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.business_rounded,
                                size: 10,
                                color: widget.primary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                widget.sop.department,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: widget.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        // Status toggle
                        Transform.scale(
                          scale: 0.8,
                          child: Switch(
                            value: widget.sop.isActive,
                            onChanged: (value) => widget.onStatusToggle(value),
                            activeColor: widget.success,
                            activeTrackColor: widget.success.withOpacity(0.4),
                            inactiveThumbColor: widget.danger,
                            inactiveTrackColor: widget.danger.withOpacity(0.4),
                          ),
                        ),
                        const SizedBox(width: 4),
                        // Edit button
                        GestureDetector(
                          onTap: widget.onEdit,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: widget.primaryLight,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.edit_rounded,
                              size: 16,
                              color: widget.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Expanded content
              SizeTransition(
                sizeFactor: _expandAnimation,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: widget.border.withOpacity(0.5)),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),
                      if (widget.sop.objective.isNotEmpty) ...[
                        Row(
                          children: [
                            Icon(
                              Icons.flag_rounded,
                              size: 14,
                              color: widget.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Objective',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: widget.inkLight,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.sop.objective,
                          style: TextStyle(fontSize: 12, color: widget.ink),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (widget.sop.description.isNotEmpty) ...[
                        Row(
                          children: [
                            Icon(
                              Icons.description_rounded,
                              size: 14,
                              color: widget.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Description',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: widget.inkLight,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.sop.description,
                          style: TextStyle(fontSize: 12, color: widget.ink),
                        ),
                        const SizedBox(height: 10),
                      ],
                      // Frequency info
                      Row(
                        children: [
                          Icon(
                            Icons.repeat_rounded,
                            size: 14,
                            color: widget.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Frequency: ',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: widget.inkLight,
                            ),
                          ),
                          Text(
                            widget.sop.getFrequencyDisplay(),
                            style: TextStyle(
                              fontSize: 11,
                              color: widget.primary,
                            ),
                          ),
                        ],
                      ),
                      if (widget.sop.keyResultAreas.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Icon(
                              Icons.timeline_rounded,
                              size: 14,
                              color: widget.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Key Result Areas (${widget.sop.keyResultAreas.length})',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: widget.inkLight,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ...widget.sop.keyResultAreas
                            .take(2)
                            .map(
                              (kra) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: widget.primaryLight,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    kra.kraName,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: widget.ink,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: widget.white,
                                      borderRadius: BorderRadius.circular(
                                        6,
                                      ),
                                    ),
                                    child: Text(
                                      '${kra.weightage}%',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: widget.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (widget.sop.keyResultAreas.length > 2)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '+${widget.sop.keyResultAreas.length - 2} more',
                              style: TextStyle(
                                fontSize: 11,
                                color: widget.primary,
                              ),
                            ),
                          ),
                      ],
                    ],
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

// SOP Form Modal
class _SopFormModal extends StatefulWidget {
  final Employee employee;
  final SopTask? existingSop;
  final String? suggestedStartTime;
  final VoidCallback onSave;

  const _SopFormModal({
    required this.employee,
    this.existingSop,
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
    if (_isEditing && widget.existingSop != null) {
      final sop = widget.existingSop!;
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

      // Parse frequency config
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

  Future<void> _saveSop() async {
    if (!_formKey.currentState!.validate()) return;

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

    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: _border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _primaryLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    _isEditing ? Icons.edit_rounded : Icons.add_rounded,
                    size: 20,
                    color: _primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isEditing ? 'Edit Task' : 'Add New Task',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      Text(
                        widget.employee.name,
                        style: TextStyle(fontSize: 12, color: _inkLight),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: _inkLight,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Form content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Task Name
                    const Text(
                      'Task Name',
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
                      validator: (v) => v?.isEmpty == true ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),

                    // Time Schedule
                    const Text(
                      'Time Schedule',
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
                                'Department',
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
                                'Weightage (%)',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _weightageController,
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
                      'Buffer Time (minutes)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _bufferTimeController,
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
                      'Objective',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _objectiveController,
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
                      'Description',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _descriptionController,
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
                      'Frequency',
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
                              'Key Result Areas',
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
                                '$totalKraWeightage% / $taskWeightage%',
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