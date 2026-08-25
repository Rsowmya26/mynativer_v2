// lib/screens/leave/admin_leave.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// ADMIN LEAVE MANAGEMENT SCREEN
//
// API used:
//   • get_leave         → paginated leave list with summary
//   • update_leave      → approve/reject leave with availability check
//   • create_leave      → apply emergency leave for any employee
//   • get_employees     → fetch employees for emergency leave
//   • get_leave (with include_available) → check availability
//
// UX:
//   • Status tabs with live counters (All/Pending/Approved/Rejected)
//   • Multi-filter: status, date range, employee search, emergency filter
//   • Page-based pagination — inline "x/y" indicator + chevrons
//   • Each leave card with approve/reject actions
//   • Availability check shows employees with same designation
//   • Emergency leave application for any employee
//   • Rejection reason with character counter (max 75 chars)
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../mixins/page_analytics_mixin.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS — Modern Glass-Morphism Theme
// ─────────────────────────────────────────────────────────────────────────────
const Color _white = Color(0xFFFFFFFF);
const Color _surface = Color(0xFFF5F7FB);
const Color _ink = Color(0xFF111318);
const Color _inkLight = Color(0xFF6B7280);
const Color _inkLighter = Color(0xFFB0B8C8);
const Color _border = Color(0xFFE4E8F0);

const Color _primary = Color(0xFF4F46E5);
const Color _primaryLight = Color(0xFF818CF8);
const Color _primaryDark = Color(0xFF4338CA);
const Color _primarySoft = Color(0xFFEEF2FF);

const Color _success = Color(0xFF10B981);
const Color _warning = Color(0xFFF59E0B);
const Color _danger = Color(0xFFEF4444);
const Color _info = Color(0xFF3B82F6);
const Color _purple = Color(0xFF8B5CF6);

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

/// Leave Item - matches PHP response structure
class LeaveItem {
  final String leaveId;
  final String employeeId;
  final String employeeName;
  final String designationName;
  final String? dcmName;
  final String leaveDate;
  final String session;
  final String reason;
  final String status;
  final int isEmergency;
  final int daysNotice;
  final String createdAt;
  final String? approvedBy;
  final String? approverName;
  final String? rejectionReason;

  const LeaveItem({
    required this.leaveId,
    required this.employeeId,
    required this.employeeName,
    required this.designationName,
    this.dcmName,
    required this.leaveDate,
    required this.session,
    required this.reason,
    required this.status,
    required this.isEmergency,
    required this.daysNotice,
    required this.createdAt,
    this.approvedBy,
    this.approverName,
    this.rejectionReason,
  });

  bool get isPending => status.toLowerCase() == 'pending';
  bool get isApproved => status.toLowerCase() == 'approved';
  bool get isRejected => status.toLowerCase() == 'rejected';
  bool get isEmergencyLeave => isEmergency == 1;

  Color get statusColor {
    if (isPending) return _warning;
    if (isApproved) return _success;
    if (isRejected) return _danger;
    return _inkLight;
  }

  IconData get statusIcon {
    if (isPending) return Icons.hourglass_top_rounded;
    if (isApproved) return Icons.check_circle_rounded;
    if (isRejected) return Icons.cancel_rounded;
    return Icons.help_outline_rounded;
  }

  String get statusLabel {
    if (isPending) return 'Pending';
    if (isApproved) return 'Approved';
    if (isRejected) return 'Rejected';
    return status;
  }

  factory LeaveItem.fromJson(Map<String, dynamic> j) => LeaveItem(
    leaveId: _str(j['leave_id']),
    employeeId: _str(j['employee_id']),
    employeeName: _str(j['employee_name']),
    designationName: _str(j['designation_name']),
    dcmName: j['dcm_name']?.toString(),
    leaveDate: _str(j['leave_date']),
    session: _str(j['session']),
    reason: _str(j['reason']),
    status: _str(j['status']),
    isEmergency: _numInt(j['is_emergency']),
    daysNotice: _numInt(j['days_notice']),
    createdAt: _str(j['created_at']),
    approvedBy: j['approved_by']?.toString(),
    approverName: j['approver_name']?.toString(),
    rejectionReason: j['rejection_reason']?.toString(),
  );

  static String _str(dynamic v) => v?.toString() ?? '';
  static int _numInt(dynamic v) => int.tryParse(v?.toString() ?? '') ?? 0;
}

/// Leave Summary - aggregated counts
class LeaveSummary {
  final int pending;
  final int approved;
  final int rejected;
  final int total;

  const LeaveSummary({
    this.pending = 0,
    this.approved = 0,
    this.rejected = 0,
    this.total = 0,
  });

  factory LeaveSummary.fromJson(Map<String, dynamic> j) => LeaveSummary(
    pending: int.tryParse(j['pending']?.toString() ?? '') ?? 0,
    approved: int.tryParse(j['approved']?.toString() ?? '') ?? 0,
    rejected: int.tryParse(j['rejected']?.toString() ?? '') ?? 0,
    total: int.tryParse(j['total']?.toString() ?? '') ?? 0,
  );
}

/// Available Employee - for designation-based availability check
class AvailableEmployee {
  final String employeeId;
  final String employeeName;
  final String designationId;
  final String designationName;

  const AvailableEmployee({
    required this.employeeId,
    required this.employeeName,
    required this.designationId,
    required this.designationName,
  });

  factory AvailableEmployee.fromJson(Map<String, dynamic> j) =>
      AvailableEmployee(
        employeeId: _str(j['employee_id']),
        employeeName: _str(j['employee_name']),
        designationId: _str(j['designation_id']),
        designationName: _str(j['designation_name']),
      );

  static String _str(dynamic v) => v?.toString() ?? '';
}

/// Employee for dropdown
class Employee {
  final String employeeId;
  final String employeeName;
  final String designationId;
  final String designationName;

  const Employee({
    required this.employeeId,
    required this.employeeName,
    required this.designationId,
    required this.designationName,
  });

  String get displayName => '$employeeName ($employeeId)';

  factory Employee.fromJson(Map<String, dynamic> j) => Employee(
    employeeId: _str(j['employee_id']),
    employeeName: _str(j['employee_name']),
    designationId: _str(j['designation_id']),
    designationName: _str(j['designation_name']),
  );

  static String _str(dynamic v) => v?.toString() ?? '';
}

/// Availability Result - from approve preview
class AvailabilityResult {
  final int availableCount;
  final List<AvailableEmployee> employees;
  final String designationName;
  final String designationId;

  const AvailabilityResult({
    this.availableCount = 0,
    this.employees = const [],
    this.designationName = '',
    this.designationId = '',
  });

  factory AvailabilityResult.fromJson(Map<String, dynamic> j) {
    final employees =
        (j['available_employees'] as List? ?? [])
            .whereType<Map>()
            .map(
              (e) => AvailableEmployee.fromJson(Map<String, dynamic>.from(e)),
            )
            .toList();

    // designation comes nested under applied_designation in the actual
    // API response, with a flat fallback just in case.
    final appliedDesignation =
        j['applied_designation'] as Map<String, dynamic>? ?? {};

    return AvailabilityResult(
      availableCount:
          int.tryParse(j['available_count']?.toString() ?? '') ??
          employees.length,
      employees: employees,
      designationName:
          appliedDesignation['designation_name']?.toString() ??
          j['designation_name']?.toString() ??
          '',
      designationId:
          appliedDesignation['designation_id']?.toString() ??
          j['designation_id']?.toString() ??
          '',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// STATUS TAB CONFIG
// ─────────────────────────────────────────────────────────────────────────────
class _StatusTab {
  final String actionType;
  final String label;
  final IconData icon;
  final Color color;
  final int Function(LeaveSummary) count;
  const _StatusTab(
    this.actionType,
    this.label,
    this.icon,
    this.color,
    this.count,
  );
}

final List<_StatusTab> _kStatusTabs = [
  _StatusTab('all', 'All', Icons.grid_view_rounded, _primary, (s) => s.total),
  _StatusTab(
    'Pending',
    'Pending',
    Icons.hourglass_top_rounded,
    _warning,
    (s) => s.pending,
  ),
  _StatusTab(
    'Approved',
    'Approved',
    Icons.check_circle_rounded,
    _success,
    (s) => s.approved,
  ),
  _StatusTab(
    'Rejected',
    'Rejected',
    Icons.cancel_rounded,
    _danger,
    (s) => s.rejected,
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class AdminLeaveScreen extends StatefulWidget {
  const AdminLeaveScreen({super.key});

  @override
  State<AdminLeaveScreen> createState() => _AdminLeaveScreenState();
}

class _AdminLeaveScreenState extends State<AdminLeaveScreen>
    with PageAnalyticsMixin {
  // ✅ ADD THIS

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'HR';

  @override
  String getAnalyticsPageName() => 'LeaveApproval';
  final ApiService _apiService = ApiService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  // ── State ──────────────────────────────────────────────────────────────────
  List<LeaveItem> _leaves = [];
  LeaveSummary _summary = const LeaveSummary();

  bool _isLoading = false;
  String _errorMessage = '';

  // Filters
  String _statusFilter = '';
  DateTime? _fromDate;
  DateTime? _toDate;
  String _emergencyFilter = '';
  String _search = '';
  String _actionType = 'all';

  int get _activeFilterCount =>
      (_statusFilter.isNotEmpty ? 1 : 0) +
      (_fromDate != null ? 1 : 0) +
      (_emergencyFilter.isNotEmpty ? 1 : 0);

  // Pagination
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 25;

  // ── Session Data ──────────────────────────────────────────────────────────
  String _adminId = '';
  String _sessionId = '';

  // ── Helpers ────────────────────────────────────────────────────────────────
  String _fmtApi(DateTime d) =>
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
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} ${d.year}';
  }

  String _formatDate(String? dateString) {
    if (dateString == null || dateString.isEmpty) return '';
    try {
      final date = DateTime.parse(dateString);
      return _fmtDisplay(date);
    } catch (_) {
      return dateString;
    }
  }

  String _formatDateTime(String? dateTimeString) {
    if (dateTimeString == null || dateTimeString.isEmpty) return '';
    try {
      final date = DateTime.parse(dateTimeString);
      return '${_fmtDisplay(date)} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return dateTimeString;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadSessionData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadSessionData() async {
    final authContext = await _apiService.getAuthContext();
    if (!mounted) return;
    setState(() {
      _adminId = authContext['employee_id'] ?? '';
      _sessionId = authContext['session_id'] ?? '';
    });
    _loadLeaves();
  }

  // ── API Calls ─────────────────────────────────────────────────────────────

  /// Load leave requests with filters
  Future<void> _loadLeaves() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final vcon = <String, dynamic>{
        'action_type': _actionType,
        if (_fromDate != null) 'from_date': _fmtApi(_fromDate!),
        if (_toDate != null) 'to_date': _fmtApi(_toDate!),
        if (_statusFilter.isNotEmpty) 'status': _statusFilter,
        if (_emergencyFilter.isNotEmpty) 'is_emergency': _emergencyFilter,
        'search': _search,
        'page': _currentPage,
        'per_page': _perPage,
        'include_available': 'true',
      };

      final res = await _apiService.callApi(
        requestTag: 'get_leave',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      // callApi returns the WHOLE raw envelope {acon, content} — unwrap
      // 'content' first before reading error/message/data from it.
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          _errorMessage =
              content['message']?.toString() ?? 'Failed to load leaves';
          _isLoading = false;
          _leaves = [];
        });
        return;
      }

      // Actual response shape: content.data.data (leaves), content.data.pagination
      final dataBlock = content['data'] as Map<String, dynamic>? ?? {};

      final rawLeaves = dataBlock['data'] as List? ?? [];
      final leaves =
          rawLeaves
              .whereType<Map>()
              .map((e) => LeaveItem.fromJson(Map<String, dynamic>.from(e)))
              .toList();

      // No 'summary' object in the API response — derive counts from the
      // leaves on this page (or wire this to a real summary endpoint/field
      // if you want totals across all pages, not just the current page).
      final summaryData = content['summary'] as Map<String, dynamic>?;
      final pagination = dataBlock['pagination'] as Map<String, dynamic>? ?? {};

      setState(() {
        _leaves = leaves;
        _summary =
            summaryData != null
                ? LeaveSummary.fromJson(summaryData)
                : LeaveSummary(
                  total: dataBlock['count'] as int? ?? leaves.length,
                  pending: leaves.where((l) => l.isPending).length,
                  approved: leaves.where((l) => l.isApproved).length,
                  rejected: leaves.where((l) => l.isRejected).length,
                );
        _currentPage =
            int.tryParse(pagination['page']?.toString() ?? '') ?? _currentPage;
        _totalPages =
            int.tryParse(pagination['total_pages']?.toString() ?? '') ?? 1;
        _totalRecords =
            int.tryParse(pagination['total_count']?.toString() ?? '') ??
            leaves.length;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _leaves = [];
      });
    }
  }

  /// Check availability for approval preview
  Future<AvailabilityResult?> _checkAvailability(LeaveItem leave) async {
    try {
      final vcon = <String, dynamic>{
        'leave_id': leave.leaveId,
        'approved_by': _adminId,
        'status': 'Approved',
        'check_availability': true,
        'exclude_employee': leave.employeeId,
      };

      final res = await _apiService.callApi(
        requestTag: 'update_leave',
        vcon: vcon,
        requireAuth: true,
      );

      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Failed to check availability',
          success: false,
        );
        return null;
      }

      // available_employees/available_count/applied_designation sit
      // directly on content — there is no nested 'data' wrapper here.
      return AvailabilityResult.fromJson(content);
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
      return null;
    }
  }

  /// Approve leave request
  Future<void> _approveLeave(LeaveItem leave) async {
    // First check availability
    final availability = await _checkAvailability(leave);
    if (!mounted) return;

    // Show availability dialog before confirming
    final confirmed = await _showApprovalDialog(leave, availability);
    if (!confirmed || !mounted) return;

    try {
      final vcon = <String, dynamic>{
        'leave_id': leave.leaveId,
        'approved_by': _adminId,
        'status': 'Approved',
        'confirm': 'true',
      };

      final res = await _apiService.callApi(
        requestTag: 'update_leave',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Failed to approve leave',
          success: false,
        );
        return;
      }

      _showSnack(
        content['message']?.toString() ?? 'Leave approved successfully',
      );
      await _loadLeaves();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    }
  }

  /// Reject leave request
  Future<void> _rejectLeave(LeaveItem leave) async {
    final reason = await _showRejectionDialog(leave);
    if (reason == null || !mounted) return;

    try {
      final vcon = <String, dynamic>{
        'leave_id': leave.leaveId,
        'approved_by': _adminId,
        'status': 'Rejected',
        'rejection_reason': reason,
      };

      final res = await _apiService.callApi(
        requestTag: 'update_leave',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Failed to reject leave',
          success: false,
        );
        return;
      }

      _showSnack(
        content['message']?.toString() ?? 'Leave rejected successfully',
      );
      await _loadLeaves();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    }
  }

  /// Fetch employees for emergency leave dropdown
  Future<List<Employee>> _fetchEmployees() async {
    try {
      final vcon = <String, dynamic>{'status': 'active'};

      final res = await _apiService.callApi(
        requestTag: 'get_employees',
        vcon: vcon,
        requireAuth: true,
      );

      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        return [];
      }

      // Adjust if get_employees nests the list further, e.g. data.data
      final rawEmployees = content['data'] as List? ?? [];
      return rawEmployees
          .whereType<Map>()
          .map((e) => Employee.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      return [];
    }
  }

  /// Apply emergency leave for an employee
  Future<void> _applyEmergencyLeave({
    required String employeeId,
    required DateTime leaveDate,
    required String session,
    required String reason,
  }) async {
    try {
      final vcon = <String, dynamic>{
        'employee_id': employeeId,
        'leave_date': _fmtApi(leaveDate),
        'session': session,
        'reason': reason,
        'is_emergency': 'true',
        'status': 'Approved', // Auto-approve emergency leaves
      };

      final res = await _apiService.callApi(
        requestTag: 'create_leave',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Failed to apply emergency leave',
          success: false,
        );
        return;
      }

      _showSnack(
        content['message']?.toString() ??
            'Emergency leave applied successfully',
      );
      await _loadLeaves();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    }
  }

  // ── UI Helpers ─────────────────────────────────────────────────────────────

  void _showSnack(String message, {bool success = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? _success : _danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<bool> _showApprovalDialog(
    LeaveItem leave,
    AvailabilityResult? availability,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: _white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: _success,
                  size: 24,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Approve Leave',
                  style: TextStyle(fontWeight: FontWeight.w800, color: _ink),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Leave info
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _InfoRow(
                          label: 'Employee',
                          value: leave.employeeName,
                          alignRight: false,
                        ),
                        const Divider(height: 12, color: _border),
                        _InfoRow(
                          label: 'Date / Session',
                          value:
                              '${_formatDate(leave.leaveDate)} / ${leave.session}',
                          alignRight: false,
                        ),
                        if (leave.reason.isNotEmpty) ...[
                          const Divider(height: 12, color: _border),
                          _InfoRow(
                            label: 'Reason',
                            value: leave.reason,
                            alignRight: false,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Availability section
                  if (availability != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color:
                            availability.availableCount > 0
                                ? _success.withOpacity(0.08)
                                : _warning.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              availability.availableCount > 0
                                  ? _success
                                  : _warning,
                          width: 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                availability.availableCount > 0
                                    ? Icons.people_rounded
                                    : Icons.people_outline_rounded,
                                color:
                                    availability.availableCount > 0
                                        ? _success
                                        : _warning,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Available Employees in ${availability.designationName}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        availability.availableCount > 0
                                            ? _success
                                            : _warning,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (availability.employees.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            ...availability.employees.map(
                              (emp) => Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: _success,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      emp.employeeName,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: _inkLight,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _warning.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          color: _warning,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Approving this leave will mark it as confirmed',
                            style: TextStyle(fontSize: 11, color: _inkLight),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel', style: TextStyle(color: _inkLight)),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _success,
                  foregroundColor: _white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Confirm Approve'),
              ),
            ],
          ),
    );
    return result ?? false;
  }

  Future<String?> _showRejectionDialog(LeaveItem leave) async {
    final controller = TextEditingController();
    String reason = '';
    int charCount = 0;
    const maxChars = 75;

    final result = await showDialog<String>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setDialogState) => AlertDialog(
                  backgroundColor: _white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  title: Row(
                    children: [
                      Icon(Icons.cancel_outlined, color: _danger, size: 24),
                      const SizedBox(width: 8),
                      const Text(
                        'Reject Leave',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                    ],
                  ),
                  content: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _surface,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _InfoRow(
                                label: 'Employee',
                                value: leave.employeeName,
                                alignRight: false,
                              ),
                              const Divider(height: 12, color: _border),
                              _InfoRow(
                                label: 'Date / Session',
                                value:
                                    '${_formatDate(leave.leaveDate)} / ${leave.session}',
                                alignRight: false,
                              ),
                              const Divider(height: 12, color: _border),
                              _InfoRow(
                                label: 'Reason',
                                value: leave.reason,
                                alignRight: false,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Rejection Reason *',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: controller,
                          autofocus: true,
                          maxLines: 3,
                          maxLength: maxChars,
                          onChanged: (value) {
                            setDialogState(() {
                              reason = value;
                              charCount = value.length;
                            });
                          },
                          decoration: InputDecoration(
                            hintText:
                                'Please provide a reason for rejection...',
                            hintStyle: const TextStyle(
                              color: _inkLight,
                              fontSize: 13,
                            ),
                            filled: true,
                            fillColor: _surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            counterText: '',
                            suffixText: '$charCount/$maxChars',
                            suffixStyle: TextStyle(
                              fontSize: 11,
                              color:
                                  charCount > 60
                                      ? (charCount >= maxChars
                                          ? _danger
                                          : _warning)
                                      : _inkLight,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(color: _inkLight),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () {
                        if (reason.trim().isEmpty) {
                          _showSnack(
                            'Please provide a rejection reason',
                            success: false,
                          );
                          return;
                        }
                        Navigator.pop(ctx, reason.trim());
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _danger,
                        foregroundColor: _white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Confirm Reject'),
                    ),
                  ],
                ),
          ),
    );
    return result;
  }

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage || _isLoading)
      return;
    HapticFeedback.selectionClick();
    setState(() => _currentPage = page);
    _loadLeaves();
  }

  void _onSearchChanged(String v) {
    _search = v;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadLeaves();
    });
  }

  void _showEmergencyLeaveSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => _EmergencyLeaveSheet(
            onSubmit: _applyEmergencyLeave,
            fetchEmployees: _fetchEmployees,
            adminId: _adminId,
          ),
    );
  }

  void _showFilters() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => _FilterSheet(
            initialStatus: _statusFilter,
            initialFromDate: _fromDate,
            initialToDate: _toDate,
            initialEmergency: _emergencyFilter,
            onApply: (status, fromDate, toDate, emergency) {
              setState(() {
                _statusFilter = status;
                _fromDate = fromDate;
                _toDate = toDate;
                _emergencyFilter = emergency;
                _currentPage = 1;
              });
              _loadLeaves();
            },
            onClear: () {
              setState(() {
                _statusFilter = '';
                _fromDate = null;
                _toDate = null;
                _emergencyFilter = '';
                _currentPage = 1;
              });
              _loadLeaves();
            },
          ),
    );
  }

  void _showLeaveDetail(LeaveItem leave) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => _AdminLeaveDetailSheet(
            leave: leave,
            onApprove: leave.isPending ? () => _approveLeave(leave) : null,
            onReject: leave.isPending ? () => _rejectLeave(leave) : null,
            adminId: _adminId,
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final showPagination =
        !_isLoading &&
        _errorMessage.isEmpty &&
        _leaves.isNotEmpty &&
        _totalPages > 1;

    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _buildAppBar(),
                _buildFilterBar(),
                _buildSummaryCards(),
                Expanded(
                  child:
                      _isLoading
                          ? _buildShimmer()
                          : _errorMessage.isNotEmpty
                          ? _buildError()
                          : _leaves.isEmpty
                          ? _buildEmpty()
                          : _buildList(),
                ),
              ],
            ),
            // Floating Pagination
            if (showPagination)
              Positioned(
                bottom: 24,
                right: 16,
                child: _buildFloatingPagination(),
              ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ──────────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: _white,
        border: const Border(bottom: BorderSide(color: _border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    _primary.withOpacity(0.1),
                    _primaryDark.withOpacity(0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: _primary,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Leave Management',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(width: 6),
          // Add Emergency Leave Button
          GestureDetector(
            onTap: _showEmergencyLeaveSheet,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_danger, Color(0xFFDC2626)],
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: _danger.withOpacity(0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.emergency_rounded,
                color: _white,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Summary Cards ──────────────────────────────────────────────────────────
  Widget _buildSummaryCards() {
    final stats = [
      {'label': 'Total', 'count': _summary.total, 'color': _primary},
      {'label': 'Pending', 'count': _summary.pending, 'color': _warning},
      {'label': 'Approved', 'count': _summary.approved, 'color': _success},
      {'label': 'Rejected', 'count': _summary.rejected, 'color': _danger},
    ];

    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children:
            stats.map((stat) {
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: (stat['color'] as Color).withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${stat['count']}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: stat['color'] as Color,
                        ),
                      ),
                      Text(
                        stat['label'] as String,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: _inkLight,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
      ),
    );
  }

  // ── Filter Bar ─────────────────────────────────────────────────────────────
  Widget _buildFilterBar() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 44,
              child: TextField(
                controller: _searchController,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: InputDecoration(
                  hintText: 'Search by employee or ID...',
                  hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: _primary,
                    size: 20,
                  ),
                  suffixIcon:
                      _search.isNotEmpty
                          ? IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: _inkLight,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                          )
                          : null,
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: _border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: _border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: _primary, width: 1.5),
                  ),
                ),
                onChanged: _onSearchChanged,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Filter Button (moved from header)
          Stack(
            clipBehavior: Clip.none,
            children: [
              GestureDetector(
                onTap: _showFilters,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color:
                        (_statusFilter.isNotEmpty ||
                                _fromDate != null ||
                                _emergencyFilter.isNotEmpty)
                            ? _primary
                            : _surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border),
                  ),
                  child: Icon(
                    Icons.filter_list_rounded,
                    color:
                        (_statusFilter.isNotEmpty ||
                                _fromDate != null ||
                                _emergencyFilter.isNotEmpty)
                            ? _white
                            : _inkLighter,
                    size: 20,
                  ),
                ),
              ),
              if (_activeFilterCount > 0)
                Positioned(
                  top: -4,
                  right: -4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    decoration: BoxDecoration(
                      color: _danger,
                      shape: BoxShape.circle,
                      border: Border.all(color: _white, width: 1.5),
                    ),
                    child: Center(
                      child: Text(
                        '$_activeFilterCount',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _white,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── List ───────────────────────────────────────────────────────────────────
  Widget _buildList() {
    return RefreshIndicator(
      color: _primary,
      onRefresh: _loadLeaves,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        itemCount: _leaves.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          final leave = _leaves[i];
          final serial = (_currentPage - 1) * _perPage + i + 1;
          return _AdminLeaveCard(
            leave: leave,
            serialNo: serial,
            onTap: () => _showLeaveDetail(leave),
            onApprove: leave.isPending ? () => _approveLeave(leave) : null,
            onReject: leave.isPending ? () => _rejectLeave(leave) : null,
          );
        },
      ),
    );
  }

  // ── Floating Pagination ────────────────────────────────────────────────────
  Widget _buildFloatingPagination() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: _border.withOpacity(0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PaginationButton(
            icon: Icons.chevron_left_rounded,
            enabled: _currentPage > 1 && !_isLoading,
            onTap: () => _goToPage(_currentPage - 1),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: _primarySoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              '$_currentPage / $_totalPages',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _primary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _PaginationButton(
            icon: Icons.chevron_right_rounded,
            enabled: _currentPage < _totalPages && !_isLoading,
            onTap: () => _goToPage(_currentPage + 1),
          ),
        ],
      ),
    );
  }

  // ── Shimmer ────────────────────────────────────────────────────────────────
  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }

  // ── Error ──────────────────────────────────────────────────────────────────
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
                gradient: LinearGradient(
                  colors: [_danger.withOpacity(0.1), _warning.withOpacity(0.1)],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: _danger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Could not load leaves',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: _inkLight),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: _loadLeaves,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_primary, _primaryDark],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: _primary.withOpacity(0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: _white, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: _white,
                        fontSize: 14,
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

  // ── Empty ──────────────────────────────────────────────────────────────────
  Widget _buildEmpty() {
    final tab = _kStatusTabs.firstWhere(
      (t) => t.actionType == _actionType,
      orElse: () => _kStatusTabs.first,
    );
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
                  colors: [_primarySoft, _primary.withOpacity(0.1)],
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.inbox_rounded, color: _primary, size: 40),
            ),
            const SizedBox(height: 16),
            Text(
              'No ${tab.label.toLowerCase()} leave requests',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            if (_statusFilter.isNotEmpty ||
                _fromDate != null ||
                _emergencyFilter.isNotEmpty)
              const Text(
                'Try clearing your filters',
                style: TextStyle(fontSize: 14, color: _primary),
              ),
            if (_search.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Filtered by: "$_search"',
                style: const TextStyle(fontSize: 13, color: _primary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PAGINATION BUTTON
// ─────────────────────────────────────────────────────────────────────────────
class _PaginationButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _PaginationButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: enabled ? _primary : _surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Icon(icon, size: 20, color: enabled ? _white : _inkLighter),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// INFO ROW - for dialogs
// ─────────────────────────────────────────────────────────────────────────────
class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool alignRight;

  const _InfoRow({
    required this.label,
    required this.value,
    this.alignRight = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: _inkLight,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
              textAlign: alignRight ? TextAlign.right : TextAlign.left,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ADMIN LEAVE CARD
// ─────────────────────────────────────────────────────────────────────────────
class _AdminLeaveCard extends StatelessWidget {
  final LeaveItem leave;
  final int serialNo;
  final VoidCallback onTap;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  const _AdminLeaveCard({
    required this.leave,
    required this.serialNo,
    required this.onTap,
    this.onApprove,
    this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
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
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Row(
                children: [
                  // Serial Number Badge
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_primary, _primaryDark],
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Text(
                        '$serialNo',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          leave.employeeName,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          leave.designationName,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  // Status
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        leave.statusLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: leave.statusColor,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        leave.statusIcon,
                        size: 14,
                        color: leave.statusColor,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: Divider(height: 1, color: _border),
            ),
            // Content
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.calendar_month_rounded,
                              size: 14,
                              color: _inkLight,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatDate(leave.leaveDate),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _ink,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Icon(
                              Icons.access_time_rounded,
                              size: 14,
                              color: _inkLight,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              leave.session,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _inkLight,
                              ),
                            ),
                            if (leave.isEmergencyLeave) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _danger.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'Emergency',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: _danger,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          leave.reason,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _primarySoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'Notice',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w600,
                            color: _inkLight,
                          ),
                        ),
                        Text(
                          '${leave.daysNotice}d',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: _primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Actions - Only for pending leaves
            if (leave.isPending)
              Container(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: onReject,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _danger.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.close_rounded,
                                  color: _danger,
                                  size: 16,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Reject',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _danger,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: onApprove,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [_success, Color(0xFF059669)],
                            ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: _success.withOpacity(0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_rounded,
                                  color: _white,
                                  size: 16,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Approve',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _white,
                                  ),
                                ),
                              ],
                            ),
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
    );
  }

  String _formatDate(String? dateString) {
    if (dateString == null || dateString.isEmpty) return '';
    try {
      final date = DateTime.parse(dateString);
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
      return '${date.day} ${m[date.month - 1]} ${date.year}';
    } catch (_) {
      return dateString;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ADMIN LEAVE DETAIL SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _AdminLeaveDetailSheet extends StatelessWidget {
  final LeaveItem leave;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final String adminId;

  const _AdminLeaveDetailSheet({
    required this.leave,
    this.onApprove,
    this.onReject,
    required this.adminId,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        leave.employeeName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      leave.statusLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: leave.statusColor,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(leave.statusIcon, size: 16, color: leave.statusColor),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          _DetailRow(
                            icon: Icons.calendar_month_rounded,
                            label: 'Leave Date',
                            value: _formatDate(leave.leaveDate),
                          ),
                          const Divider(height: 16, color: _border),
                          _DetailRow(
                            icon: Icons.access_time_rounded,
                            label: 'Session',
                            value: leave.session,
                          ),
                          const Divider(height: 16, color: _border),
                          _DetailRow(
                            icon: Icons.work_outline_rounded,
                            label: 'Designation',
                            value: leave.designationName,
                          ),
                          const Divider(height: 16, color: _border),
                          _DetailRow(
                            icon: Icons.calendar_today_rounded,
                            label: 'Applied On',
                            value: _formatDateTime(leave.createdAt),
                          ),
                          const Divider(height: 16, color: _border),
                          _DetailRow(
                            icon: Icons.timer_outlined,
                            label: 'Days Notice',
                            value: '${leave.daysNotice} days',
                          ),
                          if (leave.isEmergencyLeave) ...[
                            const Divider(height: 16, color: _border),
                            _DetailRow(
                              icon: Icons.warning_rounded,
                              label: 'Type',
                              value: 'Emergency',
                              valueColor: _danger,
                            ),
                          ],
                          if (leave.approverName != null) ...[
                            const Divider(height: 16, color: _border),
                            _DetailRow(
                              icon: Icons.check_circle_outline_rounded,
                              label: 'Approved By',
                              value: leave.approverName!,
                            ),
                          ],
                          if (leave.rejectionReason != null) ...[
                            const Divider(height: 16, color: _border),
                            _DetailRow(
                              icon: Icons.info_outline_rounded,
                              label: 'Rejection Reason',
                              value: leave.rejectionReason!,
                              valueColor: _danger,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (leave.reason.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _primarySoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Reason',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              leave.reason,
                              style: const TextStyle(fontSize: 14, color: _ink),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Actions - Only for pending leaves
            if (leave.isPending && onReject != null && onApprove != null)
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: onReject,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: _danger.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.close_rounded,
                                color: _danger,
                                size: 18,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Reject',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: GestureDetector(
                      onTap: onApprove,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_success, Color(0xFF059669)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: _success.withOpacity(0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_rounded,
                                color: _white,
                                size: 18,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Approve',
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
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _formatDate(String? dateString) {
    if (dateString == null || dateString.isEmpty) return '';
    try {
      final date = DateTime.parse(dateString);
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
      return '${date.day} ${m[date.month - 1]} ${date.year}';
    } catch (_) {
      return dateString;
    }
  }

  String _formatDateTime(String? dateTimeString) {
    if (dateTimeString == null || dateTimeString.isEmpty) return '';
    try {
      final date = DateTime.parse(dateTimeString);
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
      return '${date.day} ${m[date.month - 1]} ${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return dateTimeString;
    }
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: _inkLight),
        const SizedBox(width: 8),
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _inkLight,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: valueColor ?? _ink,
            ),
            textAlign: TextAlign.left,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EMERGENCY LEAVE SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _EmergencyLeaveSheet extends StatefulWidget {
  final Future<void> Function({
    required String employeeId,
    required DateTime leaveDate,
    required String session,
    required String reason,
  })
  onSubmit;
  final Future<List<Employee>> Function() fetchEmployees;
  final String adminId;

  const _EmergencyLeaveSheet({
    required this.onSubmit,
    required this.fetchEmployees,
    required this.adminId,
  });

  @override
  State<_EmergencyLeaveSheet> createState() => _EmergencyLeaveSheetState();
}

class _EmergencyLeaveSheetState extends State<_EmergencyLeaveSheet> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _reasonController = TextEditingController();
  final TextEditingController _charCountController = TextEditingController();

  DateTime? _selectedDate;
  String _selectedSession = 'Full time';
  Employee? _selectedEmployee;
  bool _isSubmitting = false;
  bool _isLoadingEmployees = true;
  List<Employee> _employees = [];

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _loadEmployees();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _charCountController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    setState(() => _isLoadingEmployees = true);
    final employees = await widget.fetchEmployees();
    if (mounted) {
      setState(() {
        _employees = employees;
        _isLoadingEmployees = false;
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedEmployee == null) {
      _showSnack('Please select an employee', false);
      return;
    }
    if (_selectedDate == null) {
      _showSnack('Please select a leave date', false);
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      await widget.onSubmit(
        employeeId: _selectedEmployee!.employeeId,
        leaveDate: _selectedDate!,
        session: _selectedSession,
        reason: _reasonController.text.trim(),
      );
      Navigator.pop(context);
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), false);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnack(String message, bool success) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? _success : _danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_danger, Color(0xFFDC2626)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.emergency_rounded,
                    color: _white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Apply Emergency Leave',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Auto-approved leave for any employee',
              style: TextStyle(fontSize: 13, color: _inkLight),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Employee Select
                      const Text(
                        'Employee *',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _isLoadingEmployees
                          ? Container(
                            height: 50,
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _primary,
                                ),
                              ),
                            ),
                          )
                          : Autocomplete<Employee>(
                            displayStringForOption: (emp) => emp.displayName,
                            optionsBuilder: (
                              TextEditingValue textEditingValue,
                            ) {
                              if (textEditingValue.text.isEmpty) {
                                return _employees;
                              }
                              final query = textEditingValue.text.toLowerCase();
                              return _employees.where((emp) {
                                return emp.employeeName.toLowerCase().contains(
                                      query,
                                    ) ||
                                    emp.employeeId.toLowerCase().contains(
                                      query,
                                    );
                              });
                            },
                            onSelected: (emp) {
                              setState(() => _selectedEmployee = emp);
                            },
                            fieldViewBuilder: (
                              context,
                              controller,
                              focusNode,
                              onFieldSubmitted,
                            ) {
                              return TextFormField(
                                controller: controller,
                                focusNode: focusNode,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: _ink,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Search employee by name or ID',
                                  hintStyle: const TextStyle(
                                    color: _inkLight,
                                    fontSize: 13,
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    size: 18,
                                    color: _inkLight,
                                  ),
                                  suffixIcon:
                                      _selectedEmployee != null
                                          ? IconButton(
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              size: 18,
                                              color: _inkLight,
                                            ),
                                            onPressed: () {
                                              controller.clear();
                                              setState(
                                                () => _selectedEmployee = null,
                                              );
                                            },
                                          )
                                          : null,
                                  filled: true,
                                  fillColor: _surface,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide.none,
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 14,
                                  ),
                                ),
                              );
                            },
                            optionsViewBuilder: (context, onSelected, options) {
                              return Align(
                                alignment: Alignment.topLeft,
                                child: Material(
                                  elevation: 4,
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    width:
                                        MediaQuery.of(context).size.width - 40,
                                    constraints: const BoxConstraints(
                                      maxHeight: 220,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: _border),
                                    ),
                                    child:
                                        options.isEmpty
                                            ? const Padding(
                                              padding: EdgeInsets.all(14),
                                              child: Text(
                                                'No employees found',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: _inkLight,
                                                ),
                                              ),
                                            )
                                            : ListView.separated(
                                              padding: EdgeInsets.zero,
                                              shrinkWrap: true,
                                              itemCount: options.length,
                                              separatorBuilder:
                                                  (_, __) => Divider(
                                                    height: 1,
                                                    color: _border,
                                                  ),
                                              itemBuilder: (context, index) {
                                                final emp = options.elementAt(
                                                  index,
                                                );
                                                return InkWell(
                                                  onTap: () => onSelected(emp),
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 14,
                                                          vertical: 12,
                                                        ),
                                                    child: Text(
                                                      emp.displayName,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        color: _ink,
                                                      ),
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
                      const SizedBox(height: 16),

                      // Leave Date & Session
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Leave Date *',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: () async {
                                    final date = await showDatePicker(
                                      context: context,
                                      initialDate:
                                          _selectedDate ?? DateTime.now(),
                                      firstDate: DateTime.now(),
                                      lastDate: DateTime(2030),
                                      builder:
                                          (ctx, child) => Theme(
                                            data: Theme.of(ctx).copyWith(
                                              colorScheme:
                                                  const ColorScheme.light(
                                                    primary: _primary,
                                                    onPrimary: _white,
                                                    surface: _white,
                                                    onSurface: _ink,
                                                  ),
                                            ),
                                            child: child!,
                                          ),
                                    );
                                    if (date != null) {
                                      setState(() => _selectedDate = date);
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 14,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _surface,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: _border),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.calendar_month_rounded,
                                          color: _primary,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            _selectedDate != null
                                                ? _formatDate(_selectedDate!)
                                                : 'Select',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: _ink,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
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
                                const Text(
                                  'Session *',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  decoration: BoxDecoration(
                                    color: _surface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: _border),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: _selectedSession,
                                      isExpanded: true,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      items:
                                          const [
                                            'Full time',
                                            'Morning',
                                            'Evening',
                                          ].map((session) {
                                            return DropdownMenuItem(
                                              value: session,
                                              child: Text(
                                                session,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  color: _ink,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            );
                                          }).toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(
                                            () => _selectedSession = val,
                                          );
                                        }
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Reason
                      const Text(
                        'Reason *',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _reasonController,
                        maxLength: 50,
                        maxLines: 3,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter a reason';
                          }
                          if (RegExp(r'^\d+$').hasMatch(value.trim())) {
                            return 'Reason cannot be just numbers';
                          }
                          return null;
                        },
                        onChanged: (value) {
                          // Update character count
                        },
                        decoration: InputDecoration(
                          hintText: 'Provide reason for emergency leave...',
                          hintStyle: const TextStyle(color: _inkLight),
                          filled: true,
                          fillColor: _surface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.all(14),
                          counterStyle: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => Navigator.pop(context),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: _surface,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Center(
                                  child: Text(
                                    'Cancel',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: _inkLight,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GestureDetector(
                              onTap: _isSubmitting ? null : _submit,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [_danger, Color(0xFFDC2626)],
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [
                                    BoxShadow(
                                      color: _danger.withOpacity(0.3),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Center(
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
                                            'Apply',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: _white,
                                            ),
                                          ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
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
    return '${date.day} ${m[date.month - 1]} ${date.year}';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _FilterSheet extends StatefulWidget {
  final String initialStatus;
  final DateTime? initialFromDate;
  final DateTime? initialToDate;
  final String initialEmergency;
  final void Function(String, DateTime?, DateTime?, String) onApply;
  final VoidCallback onClear;

  const _FilterSheet({
    required this.initialStatus,
    required this.initialFromDate,
    required this.initialToDate,
    required this.initialEmergency,
    required this.onApply,
    required this.onClear,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String _status;
  late DateTime? _fromDate;
  late DateTime? _toDate;
  late String _emergency;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _fromDate = widget.initialFromDate;
    _toDate = widget.initialToDate;
    _emergency = widget.initialEmergency;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Filters',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: widget.onClear,
                  child: const Text(
                    'Clear All',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _inkLight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Status Filter
                    const Text(
                      'Status',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 16,
                      runSpacing: 4,
                      children:
                          const [
                            MapEntry('', 'All Status'),
                            MapEntry('Pending', 'Pending'),
                            MapEntry('Approved', 'Approved'),
                            MapEntry('Rejected', 'Rejected'),
                          ].map((entry) {
                            return _FilterRadioTile(
                              label: entry.value,
                              value: entry.key,
                              groupValue: _status,
                              onChanged: (val) => setState(() => _status = val),
                            );
                          }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // Date Range
                    const Text(
                      'Date Range',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _DatePickerField(
                            label: 'From',
                            selectedDate: _fromDate,
                            onSelected: (date) {
                              setState(() => _fromDate = date);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _DatePickerField(
                            label: 'To',
                            selectedDate: _toDate,
                            onSelected: (date) {
                              setState(() => _toDate = date);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Emergency Filter
                    const Text(
                      'Leave Type',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 16,
                      runSpacing: 4,
                      children:
                          const [
                            MapEntry('', 'All'),
                            MapEntry('1', 'Emergency'),
                            MapEntry('0', 'Regular'),
                          ].map((entry) {
                            return _FilterRadioTile(
                              label: entry.value,
                              value: entry.key,
                              groupValue: _emergency,
                              onChanged:
                                  (val) => setState(() => _emergency = val),
                            );
                          }).toList(),
                    ),
                    const SizedBox(height: 16),

                    GestureDetector(
                      onTap: () {
                        widget.onApply(_status, _fromDate, _toDate, _emergency);
                        Navigator.pop(context);
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_primary, _primaryDark],
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: _primary.withOpacity(0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Text(
                            'Apply Filters',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _white,
                            ),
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
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER RADIO TILE
// ─────────────────────────────────────────────────────────────────────────────
class _FilterRadioTile extends StatelessWidget {
  final String label;
  final String value;
  final String groupValue;
  final void Function(String) onChanged;

  const _FilterRadioTile({
    required this.label,
    required this.value,
    required this.groupValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value == groupValue;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => onChanged(value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 17,
              color: selected ? _primary : _inkLighter,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? _ink : _inkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DATE PICKER FIELD
// ─────────────────────────────────────────────────────────────────────────────
class _DatePickerField extends StatelessWidget {
  final String label;
  final DateTime? selectedDate;
  final void Function(DateTime?) onSelected;

  const _DatePickerField({
    required this.label,
    required this.selectedDate,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final date = await showDatePicker(
          context: context,
          initialDate: selectedDate ?? DateTime.now(),
          firstDate: DateTime(2024),
          lastDate: DateTime(2030),
          builder:
              (ctx, child) => Theme(
                data: Theme.of(ctx).copyWith(
                  colorScheme: const ColorScheme.light(
                    primary: _primary,
                    onPrimary: _white,
                    surface: _white,
                    onSurface: _ink,
                  ),
                ),
                child: child!,
              ),
        );
        if (date != null) onSelected(date);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_month_rounded,
              size: 16,
              color: selectedDate != null ? _primary : _inkLighter,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                selectedDate != null ? _formatDate(selectedDate!) : label,
                style: TextStyle(
                  fontSize: 12,
                  color: selectedDate != null ? _ink : _inkLight,
                  fontWeight:
                      selectedDate != null ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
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
    return '${date.day} ${m[date.month - 1]} ${date.year}';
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
          height: 130,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 140,
                          height: 13,
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 180,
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
                    height: 22,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(width: double.infinity, height: 1, color: c),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 100,
                    height: 10,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: 50,
                    height: 10,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 120,
                    height: 10,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: 70,
                    height: 10,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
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
