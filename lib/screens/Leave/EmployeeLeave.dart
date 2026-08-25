// lib/screens/leave/user_leave.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// USER LEAVE SCREEN
//
// API used:
//   • get_leave      → paginated leave request list, grouped by status
//   • create_leave   → apply for new leave
//   • delete_leave   → cancel pending leave request
//
// UX (restructured to match reference layout):
//   • Top segmented control: "Apply Leave" | "History"
//   • Apply Leave tab   → inline form: Leave Type, Duration, Reason, Submit
//   • History tab       → "Leave History" heading + period filter, then a
//                          list of cards: type + status pill, date range,
//                          Reason, Applied on, Admin Remarks
//   • Colours/theme are unchanged from the original screen — only the
//     structure/layout has been restructured to match the reference image.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS — unchanged from original theme
// ─────────────────────────────────────────────────────────────────────────────
const Color _white = Color(0xFFFFFFFF);
const Color _surface = Color(0xFFF5F7FB);
const Color _ink = Color(0xFF111318);
const Color _inkLight = Color(0xFF6B7280);
const Color _inkLighter = Color(0xFFB0B8C8);
const Color _border = Color(0xFFE4E8F0);

const Color _primary = Color(0xFF4F46E5);
const Color _primaryDark = Color(0xFF4338CA);
const Color _primarySoft = Color(0xFFEEF2FF);

const Color _success = Color(0xFF10B981);
const Color _warning = Color(0xFFF59E0B);
const Color _danger = Color(0xFFEF4444);

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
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

  /// "Leave type" shown on the history card — derived, since the API only
  /// tracks an emergency flag + session, not a named leave-type field.
  String get leaveTypeLabel =>
      isEmergencyLeave ? 'Emergency Leave' : 'Regular Leave';

  IconData get leaveTypeIcon =>
      isEmergencyLeave ? Icons.bolt_rounded : Icons.beach_access_rounded;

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

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class UserLeaveScreen extends StatefulWidget {
  const UserLeaveScreen({super.key});

  @override
  State<UserLeaveScreen> createState() => _UserLeaveScreenState();
}

class _UserLeaveScreenState extends State<UserLeaveScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();
  late final TabController _tabController;

  // ── History / list state ────────────────────────────────────────────────
  List<LeaveItem> _leaves = [];
  LeaveSummary _summary = const LeaveSummary();

  bool _isLoading = false;
  String _errorMessage = '';

  // Preset period filter for History (replaces manual date-range picking).
  static const List<String> _periodOptions = [
    'All Time',
    'Today',
    'Yesterday',
    'This Week',
    'Last Week',
    'This Month',
    'Last Month',
    'Last 3 Months',
  ];
  String _selectedPeriod = 'This Week';
  DateTime? _fromDate;
  DateTime? _toDate;

  int _currentPage = 1;
  int _totalPages = 1;
  static const int _perPage = 25;

  // ── Session Data ─────────────────────────────────────────────────────────
  String _employeeId = '';

  // ── Apply-leave form state ──────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  String? _selectedLeaveType; // 'Regular Leave' | 'Emergency Leave'
  DateTime? _selectedDate;
  String _selectedSession = 'Full time';
  final TextEditingController _reasonController = TextEditingController();
  bool _isSubmitting = false;

  static const List<String> _leaveTypes = ['Regular Leave', 'Emergency Leave'];
  static const List<String> _sessions = ['Full time', 'Morning', 'Evening'];

  bool get _isEmergency => _selectedLeaveType == 'Emergency Leave';

  // ── Helpers ──────────────────────────────────────────────────────────────
  String _fmtApi(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Maps a preset period label to a [from, to] date pair (both null for
  /// "All Time", meaning no date params are sent to the API at all).
  /// Weeks are treated as Monday–Sunday.
  List<DateTime?> _dateRangeForPeriod(String period) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    DateTime startOfWeek(DateTime d) {
      final diff = d.weekday - DateTime.monday; // Monday = 0
      return d.subtract(Duration(days: diff));
    }

    switch (period) {
      case 'All Time':
        return [null, null];

      case 'Today':
        return [today, today];

      case 'Yesterday':
        final y = today.subtract(const Duration(days: 1));
        return [y, y];

      case 'This Week':
        final start = startOfWeek(today);
        final end = start.add(const Duration(days: 6));
        return [start, end];

      case 'Last Week':
        final startThisWeek = startOfWeek(today);
        final start = startThisWeek.subtract(const Duration(days: 7));
        final end = start.add(const Duration(days: 6));
        return [start, end];

      case 'This Month':
        final start = DateTime(today.year, today.month, 1);
        final end = DateTime(today.year, today.month + 1, 0); // last day
        return [start, end];

      case 'Last Month':
        final start = DateTime(today.year, today.month - 1, 1);
        final end = DateTime(today.year, today.month, 0); // last day prev mo.
        return [start, end];

      case 'Last 3 Months':
        // Current month plus the two before it.
        final start = DateTime(today.year, today.month - 2, 1);
        final end = DateTime(today.year, today.month + 1, 0);
        return [start, end];

      default:
        return [null, null];
    }
  }

  void _applyPeriod(String period) {
    _selectedPeriod = period;
    final range = _dateRangeForPeriod(period);
    _fromDate = range[0];
    _toDate = range[1];
  }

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
      return _fmtDisplay(DateTime.parse(dateString));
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
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) setState(() {});
    });
    _applyPeriod(_selectedPeriod); // default: This Week
    _loadSessionData();
  }

  Future<void> _loadSessionData() async {
    final authContext = await _apiService.getAuthContext();
    if (!mounted) return;
    setState(() {
      _employeeId = authContext['employee_id'] ?? '';
    });
    _loadLeaves();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  // ── API Calls ────────────────────────────────────────────────────────────

  Future<void> _loadLeaves() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final vcon = <String, dynamic>{
        'action_type': 'all',
        if (_fromDate != null) 'from_date': _fmtApi(_fromDate!),
        if (_toDate != null) 'to_date': _fmtApi(_toDate!),
        'search': '',
        'page': _currentPage,
        'per_page': _perPage,
      };

      final res = await _apiService.callApi(
        requestTag: 'get_leave',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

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

      final dataBlock = content['data'] as Map<String, dynamic>? ?? {};
      final rawLeaves = dataBlock['data'] as List? ?? [];
      final leaves =
          rawLeaves
              .whereType<Map>()
              .map((e) => LeaveItem.fromJson(Map<String, dynamic>.from(e)))
              .toList();

      final pagination = dataBlock['pagination'] as Map<String, dynamic>? ?? {};

      final totalRecords =
          int.tryParse(pagination['total_count']?.toString() ?? '') ??
          int.tryParse(dataBlock['count']?.toString() ?? '') ??
          leaves.length;

      final totalPages =
          int.tryParse(pagination['total_pages']?.toString() ?? '') ??
          (totalRecords == 0 ? 1 : (totalRecords / _perPage).ceil());

      final serverPage =
          int.tryParse(pagination['page']?.toString() ?? '') ?? _currentPage;

      setState(() {
        _leaves = leaves;
        _summary = LeaveSummary(
          total: totalRecords,
          pending: leaves.where((l) => l.isPending).length,
          approved: leaves.where((l) => l.isApproved).length,
          rejected: leaves.where((l) => l.isRejected).length,
        );
        _currentPage = serverPage;
        _totalPages = totalPages;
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

  Future<void> _submitLeave() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedLeaveType == null) {
      _showSnack('Please select a leave type', success: false);
      return;
    }
    if (_selectedDate == null) {
      _showSnack('Please select the leave duration', success: false);
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final vcon = <String, dynamic>{
        'employee_id': _employeeId,
        'leave_date': _fmtApi(_selectedDate!),
        'session': _selectedSession,
        'reason': _reasonController.text.trim(),
        'is_emergency': _isEmergency ? 'true' : 'false',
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
          content['message']?.toString() ?? 'Failed to submit leave',
          success: false,
        );
        return;
      }

      _showSnack(
        content['message']?.toString() ?? 'Leave submitted successfully',
      );

      setState(() {
        _selectedLeaveType = null;
        _selectedDate = null;
        _selectedSession = 'Full time';
        _reasonController.clear();
      });

      _currentPage = 1;
      await _loadLeaves();
      _tabController.animateTo(1); // jump to History like a natural next step
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _cancelLeave(String leaveId) async {
    final confirmed = await _showCancelDialog();
    if (!confirmed || !mounted) return;

    try {
      final vcon = <String, dynamic>{
        'leave_id': leaveId,
        'employee_id': _employeeId,
      };

      final res = await _apiService.callApi(
        requestTag: 'delete_leave',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Failed to cancel leave',
          success: false,
        );
        return;
      }

      _showSnack(
        content['message']?.toString() ?? 'Leave cancelled successfully',
      );
      await _loadLeaves();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    }
  }

  // ── UI Helpers ───────────────────────────────────────────────────────────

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

  Future<bool> _showCancelDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: _white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              'Cancel Leave Request?',
              style: TextStyle(fontWeight: FontWeight.w800, color: _ink),
            ),
            content: const Text(
              'Are you sure you want to cancel this leave request? This action cannot be undone.',
              style: TextStyle(color: _inkLight, fontSize: 14),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep', style: TextStyle(color: _inkLight)),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _danger,
                  foregroundColor: _white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Cancel Leave'),
              ),
            ],
          ),
    );
    return result ?? false;
  }

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage || _isLoading) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _currentPage = page);
    _loadLeaves();
  }

  /// Opens the native date picker directly for the leave date (no custom
  /// bottom-sheet wrapper).
  Future<void> _pickDate() async {
    HapticFeedback.selectionClick();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
      builder:
          (dctx, child) => Theme(
            data: Theme.of(dctx).copyWith(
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
    if (picked != null) setState(() => _selectedDate = picked);
  }

  /// Period filter for the History tab — a simple dropdown-style bottom
  /// sheet listing preset ranges (All Time, Today, Yesterday, This Week,
  /// Last Week, This Month, Last Month, Last 3 Months).
  Future<void> _pickPeriod() async {
    HapticFeedback.selectionClick();
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final maxHeight = MediaQuery.of(ctx).size.height * 0.75;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Container(
            decoration: const BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  const Text(
                    'Filter by period',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 12),
                      children:
                          _periodOptions.map((period) {
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                period,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: _ink,
                                ),
                              ),
                              trailing:
                                  _selectedPeriod == period
                                      ? const Icon(
                                        Icons.check_rounded,
                                        color: _primary,
                                      )
                                      : null,
                              onTap: () => Navigator.pop(ctx, period),
                            );
                          }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (!mounted || result == null || result == _selectedPeriod) return;

    setState(() {
      _applyPeriod(result);
      _currentPage = 1;
    });
    _loadLeaves();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _white,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildSegmentedTabs(),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                physics: const NeverScrollableScrollPhysics(),
                children: [_buildApplyLeaveTab(), _buildHistoryTab()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ───────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _primarySoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: _primary,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            'My Leaves',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _ink,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }

  // ── Segmented tab control ("Apply Leave" | "History") ─────────────────────
  Widget _buildSegmentedTabs() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            _buildSegment('Apply Leave', 0),
            _buildSegment('History', 1),
          ],
        ),
      ),
    );
  }

  Widget _buildSegment(String label, int index) {
    final selected = _tabController.index == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          _tabController.animateTo(index);
          setState(() {});
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? _white : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
            boxShadow:
                selected
                    ? [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                    : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected ? _ink : _inkLight,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // APPLY LEAVE TAB
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildApplyLeaveTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _fieldLabel('Leave Type'),
            const SizedBox(height: 8),
            Row(
              children:
                  _leaveTypes.map((type) {
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: type == _leaveTypes.first ? 10 : 0,
                        ),
                        child: _buildRadioOption(
                          label: type,
                          selected: _selectedLeaveType == type,
                          onTap:
                              () => setState(() => _selectedLeaveType = type),
                        ),
                      ),
                    );
                  }).toList(),
            ),
            const SizedBox(height: 18),

            _fieldLabel('Date'),
            const SizedBox(height: 6),
            GestureDetector(
              onTap: _pickDate,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.calendar_month_outlined,
                      size: 18,
                      color: _primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _selectedDate != null
                            ? _fmtDisplay(_selectedDate!)
                            : 'Select the leave date',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              _selectedDate != null
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                          color: _selectedDate != null ? _ink : _inkLighter,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            _fieldLabel('Session'),
            const SizedBox(height: 8),
            Row(
              children:
                  _sessions.map((s) {
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: s == _sessions.last ? 0 : 8,
                        ),
                        child: _buildRadioOption(
                          label: s,
                          selected: _selectedSession == s,
                          onTap: () => setState(() => _selectedSession = s),
                        ),
                      ),
                    );
                  }).toList(),
            ),
            const SizedBox(height: 18),

            _fieldLabel('Reason'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _reasonController,
              maxLines: 5,
              maxLength: 200,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter a reason';
                }
                if (RegExp(r'^\d+$').hasMatch(value.trim())) {
                  return 'Reason cannot be just numbers';
                }
                return null;
              },
              style: const TextStyle(fontSize: 14, color: _ink),
              decoration: InputDecoration(
                hintText: 'Write here',
                hintStyle: const TextStyle(color: _inkLighter, fontSize: 14),
                filled: true,
                fillColor: _white,
                contentPadding: const EdgeInsets.all(14),
                counterStyle: const TextStyle(fontSize: 11, color: _inkLight),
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
            ),
            const SizedBox(height: 24),

            SizedBox(
              width: double.infinity,
              child: GestureDetector(
                onTap: _isSubmitting ? null : _submitLeave,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_primary, _primaryDark],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: _primary.withOpacity(0.3),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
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
                              'Apply for leave',
                              style: TextStyle(
                                color: _white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                  ),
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
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: _inkLight,
    ),
  );

  /// A single radio-style option — a filled/empty circle + label. Used for
  /// Leave Type and Session so both options sit inline in the same row
  /// instead of opening a separate picker.
  Widget _buildRadioOption({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(
          color: selected ? _primarySoft : _white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? _primary : _border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? _primary : _inkLighter,
                  width: 2,
                ),
              ),
              child:
                  selected
                      ? Center(
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: _primary,
                          ),
                        ),
                      )
                      : null,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? _primary : _ink,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HISTORY TAB
  // ─────────────────────────────────────────────────────────────────────────
  Widget _buildHistoryTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Leave History',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              GestureDetector(
                onTap: _pickPeriod,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _selectedPeriod,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: _inkLight,
                      ),
                    ],
                  ),
                ),
              ),
              if (_totalPages > 1) ...[
                const SizedBox(width: 8),
                _buildInlinePagination(),
              ],
            ],
          ),
        ),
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
    );
  }

  Widget _buildList() {
    return RefreshIndicator(
      color: _primary,
      onRefresh: _loadLeaves,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        itemCount: _leaves.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (ctx, i) {
          final leave = _leaves[i];
          return _HistoryCard(
            leave: leave,
            formatDate: _formatDate,
            formatDateTime: _formatDateTime,
            onCancel:
                leave.isPending ? () => _cancelLeave(leave.leaveId) : null,
          );
        },
      ),
    );
  }

  /// Compact inline pagination — sits next to the period filter chip in the
  /// "Leave History" header row, mirroring the Stock Entry appbar pagination.
  Widget _buildInlinePagination() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          icon: Icon(
            Icons.chevron_left_rounded,
            size: 28,
            color: _currentPage > 1 ? _primary : _inkLighter,
          ),
          onPressed:
              _currentPage > 1 && !_isLoading
                  ? () => _goToPage(_currentPage - 1)
                  : null,
        ),
        Text(
          '$_currentPage/$_totalPages',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          icon: Icon(
            Icons.chevron_right_rounded,
            size: 28,
            color: _currentPage < _totalPages ? _primary : _inkLighter,
          ),
          onPressed:
              _currentPage < _totalPages && !_isLoading
                  ? () => _goToPage(_currentPage + 1)
                  : null,
        ),
      ],
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      itemCount: 5,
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
                  color: _primary,
                  borderRadius: BorderRadius.circular(14),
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

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _primarySoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.inbox_rounded, color: _primary, size: 40),
            ),
            const SizedBox(height: 16),
            const Text(
              'No leave history',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _selectedPeriod,
              style: const TextStyle(fontSize: 14, color: _inkLight),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: () => _tabController.animateTo(0),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: _primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, color: _white, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'Apply for Leave',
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
}

// ─────────────────────────────────────────────────────────────────────────────
// PAGINATION BUTTON
// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// HISTORY CARD — matches the reference layout:
// icon + type title + status pill, date subtitle, Reason, Applied on,
// Admin Remarks
// ─────────────────────────────────────────────────────────────────────────────
class _HistoryCard extends StatelessWidget {
  final LeaveItem leave;
  final String Function(String?) formatDate;
  final String Function(String?) formatDateTime;
  final VoidCallback? onCancel;

  const _HistoryCard({
    required this.leave,
    required this.formatDate,
    required this.formatDateTime,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    // Admin remarks: only shown when the admin has actually left a
    // rejection reason. No reason → no Admin Remarks section at all.
    final String? adminRemarks =
        leave.rejectionReason?.isNotEmpty == true
            ? leave.rejectionReason
            : null;

    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header: icon + type + date, status pill
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: _primarySoft,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            leave.leaveTypeIcon,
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
                                leave.leaveTypeLabel,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 11,
                                    color: _primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${formatDate(leave.leaveDate)} • ${leave.session}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _primary,
                                    ),
                                  ),
                                ],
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

                    if (leave.reason.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(height: 1, color: _primarySoft),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Icon(
                            Icons.notes_rounded,
                            size: 13,
                            color: _primary,
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            'Reason',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        leave.reason,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _ink,
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: _primary,
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Applied on',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _inkLight,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      formatDateTime(leave.createdAt),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),

                    if (adminRemarks != null) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 13,
                            color: _primary,
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            'Admin Remarks',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        adminRemarks,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _ink,
                        ),
                      ),
                    ],

                    if (leave.isPending && onCancel != null) ...[
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: GestureDetector(
                          onTap: onCancel,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _danger.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Center(
                              child: Text(
                                'Cancel Leave',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _danger,
                                ),
                              ),
                            ),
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
    );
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
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 120,
                          height: 13,
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 80,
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
              const SizedBox(height: 14),
              Container(
                width: 60,
                height: 9,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 160,
                height: 12,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: 70,
                height: 9,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 100,
                height: 12,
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
