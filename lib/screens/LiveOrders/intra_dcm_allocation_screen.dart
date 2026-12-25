// lib/screens/LiveOrders/intra_dcm_allocation_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// INTER DELIVERY CENTER TRANSIT SCREEN
//
// Create & track internal stock-movement tasks between two DCMs
// (e.g. "Move 20 crates of curd from Thindal DCM to Therkkupalayam DCM").
//
// APIs used:
//   • get_intra_dcm_allocation      – paginated list + filters
//   • create_intra_dcm_allocation   – create a new allocation task
//   • get_dcm                       – DCM dropdown source (from / to)
//   • delivery_employee_list        – employee dropdown source (assignee)
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS (kept consistent with ManageClustersScreen)
// ─────────────────────────────────────────────────────────────────────────────
const Color _white = Color(0xFFFFFFFF);
const Color _surface = Color(0xFFF5F7FB);
const Color _ink = Color(0xFF111318);
const Color _inkLight = Color(0xFF6B7280);
const Color _inkLighter = Color(0xFFB0B8C8);
const Color _border = Color(0xFFE4E8F0);

const Color _accent = Color(0xFF3B6FFF);
const Color _accentDeep = Color(0xFF6C4EFF);
const Color _accentSoft = Color(0xFFEAEEFF);

const Color _success = Color(0xFF10B981);
const Color _warning = Color(0xFFF59E0B);
const Color _danger = Color(0xFFEF4444);

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
class DcmOption {
  final String dcmId;
  final String dcmName;
  final String dcmLocation;
  final String dcmPincode;
  final String zoneId;
  final String zoneName;

  const DcmOption({
    required this.dcmId,
    required this.dcmName,
    this.dcmLocation = '',
    this.dcmPincode = '',
    this.zoneId = '',
    this.zoneName = '',
  });

  factory DcmOption.fromJson(Map<String, dynamic> j) => DcmOption(
    dcmId: j['dcm_id']?.toString() ?? '',
    dcmName: j['dcm_name']?.toString() ?? '',
    dcmLocation: j['dcm_location']?.toString() ?? '',
    dcmPincode: j['dcm_pincode']?.toString() ?? '',
    zoneId: j['zone_id']?.toString() ?? '',
    zoneName: j['zone_name']?.toString() ?? '',
  );
}

bool _asBool(dynamic v) {
  if (v is bool) return v;
  final s = v?.toString().trim().toLowerCase() ?? '';
  return s == '1' || s == 'true';
}

class IntraDcmAllocation {
  final int id;
  final String allocationId;
  final String description;
  final String fromDcmId;
  final String fromDcmName;
  final String toDcmId;
  final String toDcmName;
  final String employeeId;
  final String employeeName;
  final String createdById;
  final String createdByName;
  final String date;
  final String createdAt;
  final String updatedAt;
  final bool isCompleted;
  final String? completedAt;
  final bool isReceived;
  final String? receivedEmployeeId;
  final String? receivedEmployeeName;
  final String? receivedAt;

  const IntraDcmAllocation({
    required this.id,
    required this.allocationId,
    required this.description,
    required this.fromDcmId,
    required this.fromDcmName,
    required this.toDcmId,
    required this.toDcmName,
    required this.employeeId,
    required this.employeeName,
    required this.createdById,
    required this.createdByName,
    required this.date,
    this.createdAt = '',
    this.updatedAt = '',
    this.isCompleted = false,
    this.completedAt,
    this.isReceived = false,
    this.receivedEmployeeId,
    this.receivedEmployeeName,
    this.receivedAt,
  });

  factory IntraDcmAllocation.fromJson(Map<String, dynamic> j) {
    String? _s(dynamic v) =>
        (v == null || v.toString().isEmpty) ? null : v.toString();
    return IntraDcmAllocation(
      id: int.tryParse(j['id']?.toString() ?? '') ?? 0,
      allocationId:
          j['intra_dcm_allocation_id']?.toString() ??
          j['allocation_id']?.toString() ??
          '',
      description: j['description']?.toString() ?? '',
      fromDcmId: j['from_dcm_id']?.toString() ?? '',
      fromDcmName: j['from_dcm_name']?.toString() ?? '',
      toDcmId: j['to_dcm_id']?.toString() ?? '',
      toDcmName: j['to_dcm_name']?.toString() ?? '',
      employeeId: j['employee_id']?.toString() ?? '',
      employeeName: j['employee_name']?.toString() ?? '',
      createdById: j['created_by_id']?.toString() ?? '',
      createdByName: j['created_by_name']?.toString() ?? '',
      date: j['date']?.toString() ?? '',
      createdAt: j['created_at']?.toString() ?? '',
      updatedAt: j['updated_at']?.toString() ?? '',
      isCompleted: _asBool(j['is_completed']),
      completedAt: _s(j['completed_at']),
      isReceived: _asBool(j['is_received']),
      receivedEmployeeId: _s(j['received_employee_id']),
      receivedEmployeeName: _s(j['received_employee_name']),
      receivedAt: _s(j['received_at']),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class IntraDcmAllocationScreen extends StatefulWidget {
  const IntraDcmAllocationScreen({super.key});

  @override
  State<IntraDcmAllocationScreen> createState() =>
      _IntraDcmAllocationScreenState();
}

class _IntraDcmAllocationScreenState extends State<IntraDcmAllocationScreen> {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<IntraDcmAllocation> _items = [];
  List<DcmOption> _dcmList = [];
  bool _dcmLoading = false;
  List<Map<String, dynamic>> _employeeList = [];
  bool _employeeListLoading = false;

  bool _isLoading = false;
  String _errorMessage = '';
  String _search = '';

  DateTime _filterDate = DateTime.now();
  String _filterEmployeeId = '';
  String _filterEmployeeName = '';
  DcmOption? _filterFromDcm;
  DcmOption? _filterToDcm;
  // '' = all, '0' = pending, '1' = completed
  String _filterCompleted = '';
  // '' = all, '0' = not received, '1' = received
  String _filterReceived = '';

  bool get _hasActiveFilters =>
      _filterEmployeeId.isNotEmpty ||
      _filterFromDcm != null ||
      _filterToDcm != null ||
      _filterCompleted.isNotEmpty ||
      _filterReceived.isNotEmpty;

  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 20;

  // Logged-in employee — loaded once via ApiService.getAuthContext(),
  // same session data every other screen reads for its acon block.
  String _currentEmployeeId = '';
  String _currentEmployeeName = '';

  @override
  void initState() {
    super.initState();
    _loadCurrentEmployee();
    _loadAllocations();
    _loadDcmList();
    _loadEmployees();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  // ── Helpers ────────────────────────────────────────────────────────────
  String _fmtApi(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtDisplay(String apiDate) {
    if (apiDate.isEmpty) return '—';
    final d = DateTime.tryParse(apiDate);
    if (d == null) return apiDate;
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

  void _showSnack(String message, {bool success = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? _success : _danger,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(12),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // Logged-in employee (for created_by fields)
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _loadCurrentEmployee() async {
    try {
      final authContext = await _apiService.getAuthContext();
      if (!mounted) return;
      setState(() {
        _currentEmployeeId = authContext['employee_id'] ?? '';
        _currentEmployeeName = authContext['employee_name'] ?? '';
      });
    } catch (_) {
      // Non-fatal — created_by will just be blank if this fails.
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: get_intra_dcm_allocation
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _loadAllocations() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final vcon = <String, dynamic>{
        'date_from': _fmtApi(_filterDate),
        'date_to': _fmtApi(_filterDate),
        'employee_id': _filterEmployeeId,
        'from_dcm_id': _filterFromDcm?.dcmId ?? '',
        'to_dcm_id': _filterToDcm?.dcmId ?? '',
        'created_by_id': '',
        'is_completed': _filterCompleted,
        'is_received': _filterReceived,
        'search': _search,
        'page': _currentPage,
        'limit': _perPage,
      };

      final res = await _apiService.callApi(
        requestTag: 'get_intra_dcm_allocation',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          _errorMessage =
              content['message']?.toString() ??
              'Failed to load inter delivery center transits';
          _isLoading = false;
          _items = [];
        });
        return;
      }

      final rawList =
          content['data'] as List? ?? content['allocations'] as List? ?? [];
      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};

      final items = <IntraDcmAllocation>[
        for (final item in rawList)
          if (item is Map)
            IntraDcmAllocation.fromJson(Map<String, dynamic>.from(item)),
      ];

      setState(() {
        _items = items;
        _currentPage =
            int.tryParse(pagination['current_page']?.toString() ?? '') ??
            _currentPage;
        _totalPages =
            int.tryParse(
              (pagination['last_page'] ?? pagination['total_pages'])
                      ?.toString() ??
                  '',
            ) ??
            1;
        _totalRecords =
            int.tryParse(
              (pagination['total'] ?? pagination['total_records'])
                      ?.toString() ??
                  '',
            ) ??
            items.length;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _items = [];
      });
    }
  }

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage) return;
    setState(() => _currentPage = page);
    _loadAllocations();
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: get_dcm
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _loadDcmList() async {
    if (_dcmLoading) return;
    setState(() => _dcmLoading = true);
    try {
      final res = await _apiService.callApi(
        requestTag: 'get_dcm',
        vcon: const {},
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          _dcmList = [];
          _dcmLoading = false;
        });
        return;
      }

      final rawList = content['data'] as List? ?? [];
      final dcms = <DcmOption>[
        for (final item in rawList)
          if (item is Map) DcmOption.fromJson(Map<String, dynamic>.from(item)),
      ];

      setState(() {
        _dcmList = dcms;
        _dcmLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _dcmList = [];
        _dcmLoading = false;
      });
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: delivery_employee_list
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _loadEmployees() async {
    if (_employeeListLoading) return;
    setState(() => _employeeListLoading = true);
    try {
      final res = await _apiService.callApi(
        requestTag: 'delivery_employee_list',
        vcon: const {},
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          _employeeList = [];
          _employeeListLoading = false;
        });
        return;
      }

      final rawEmployees = content['employees'] as List? ?? [];
      final employees = <Map<String, dynamic>>[
        for (final item in rawEmployees)
          if (item is Map) Map<String, dynamic>.from(item),
      ];

      setState(() {
        _employeeList = employees;
        _employeeListLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _employeeList = [];
        _employeeListLoading = false;
      });
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: create_intra_dcm_allocation
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _createAllocation({
    required DateTime date,
    required Map<String, dynamic> employee,
    required String description,
    required DcmOption fromDcm,
    required DcmOption toDcm,
  }) async {
    try {
      // Logged-in employee, cached from ApiService.getAuthContext().
      final createdById = _currentEmployeeId;
      final createdByName = _currentEmployeeName;

      final vcon = <String, dynamic>{
        'date': _fmtApi(date),
        'employee_id': employee['employee_id']?.toString() ?? '',
        'employee_name': employee['employee_name']?.toString() ?? '',
        'description': description,
        'from_dcm_id': fromDcm.dcmId,
        'from_dcm_name': fromDcm.dcmName,
        'to_dcm_id': toDcm.dcmId,
        'to_dcm_name': toDcm.dcmName,
        'created_by_id': createdById,
        'created_by_name': createdByName,
      };

      final res = await _apiService.callApi(
        requestTag: 'create_intra_dcm_allocation',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ??
              'Failed to create inter delivery center transit',
          success: false,
        );
        return;
      }

      _showSnack(
        content['message']?.toString() ??
            'Inter Delivery Center Transit task created successfully',
      );
      Navigator.pop(context);
      setState(() => _currentPage = 1);
      await _loadAllocations();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: update_intra_dcm_allocation
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _updateAllocation({
    required IntraDcmAllocation allocation,
    required Map<String, dynamic> employee,
    required String description,
    required DcmOption fromDcm,
    required DcmOption toDcm,
  }) async {
    try {
      // Logged-in employee, cached from ApiService.getAuthContext().
      final updatedStaffId = _currentEmployeeId;
      final updatedStaffName = _currentEmployeeName;

      final vcon = <String, dynamic>{
        'intra_dcm_allocation_id': allocation.allocationId,
        'employee_id': employee['employee_id']?.toString() ?? '',
        'employee_name': employee['employee_name']?.toString() ?? '',
        'from_dcm_id': fromDcm.dcmId,
        'from_dcm_name': fromDcm.dcmName,
        'to_dcm_id': toDcm.dcmId,
        'to_dcm_name': toDcm.dcmName,
        'description': description,
        'updated_staff_id': updatedStaffId,
        'updated_staff_name': updatedStaffName,
      };

      final res = await _apiService.callApi(
        requestTag: 'update_intra_dcm_allocation',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ??
              'Failed to update inter delivery center transit',
          success: false,
        );
        return;
      }

      _showSnack(
        content['message']?.toString() ?? 'Allocation updated successfully',
      );
      Navigator.pop(context);
      await _loadAllocations();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    }
  }

  void _onSearchChanged(String v) {
    _search = v;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadAllocations();
    });
  }

  // ═══════════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _white,
      floatingActionButton: _buildAddFab(),
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildFilterBar(),
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _errorMessage.isNotEmpty
                      ? _buildError()
                      : _items.isEmpty
                      ? _buildEmpty()
                      : _buildList(),
            ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ────────────────────────────────────────────────────────────
  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border, width: 1)),
      ),
      child: Row(
        children: [
          // Back button — plain arrow, no background card.
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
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
              Icons.swap_horiz_rounded,
              size: 18,
              color: _white,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Inter Delivery Center Transit',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Floating Add Button ──────────────────────────────────────────────
  Widget _buildAddFab() {
    return GestureDetector(
      onTap: _openCreateDialog,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_accent, _accentDeep],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: _accent.withOpacity(0.35),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Icon(Icons.add_rounded, color: _white, size: 26),
      ),
    );
  }

  // ── Filter Bar ────────────────────────────────────────────────────────
  Widget _buildFilterBar() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _dateRangeChip()),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _openFilterSheet,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _hasActiveFilters ? _accentSoft : _surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _hasActiveFilters ? _accent : _border,
                    ),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Center(
                        child: Icon(
                          Icons.tune_rounded,
                          size: 18,
                          color: _hasActiveFilters ? _accent : _inkLight,
                        ),
                      ),
                      if (_hasActiveFilters)
                        Positioned(
                          top: -2,
                          right: -2,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: _accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _searchController,
            style: const TextStyle(fontSize: 14, color: _ink),
            decoration: InputDecoration(
              hintText: 'Search description, DCM or ID…',
              hintStyle: const TextStyle(color: _inkLight, fontSize: 13),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: _inkLight,
                size: 18,
              ),
              suffixIcon:
                  _search.isNotEmpty
                      ? IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: _inkLight,
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _search = '');
                          _loadAllocations();
                        },
                      )
                      : null,
              filled: true,
              fillColor: _surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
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
                borderSide: const BorderSide(color: _accent, width: 1.5),
              ),
            ),
            onChanged: _onSearchChanged,
          ),
          const SizedBox(height: 10),
          _statusFilterRow(),
          if (_totalRecords > 0 && _currentPage < _totalPages) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Spacer(),
                GestureDetector(
                  onTap: () => _goToPage(_currentPage + 1),
                  child: const Row(
                    children: [
                      Text(
                        'Load more',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _accent,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 14,
                        color: _accent,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _applyCompletedFilter(String value) {
    if (_filterCompleted == value) return;
    HapticFeedback.selectionClick();
    setState(() {
      _filterCompleted = value;
      _currentPage = 1;
    });
    _loadAllocations();
  }

  Widget _statusFilterRow() {
    return Row(
      children: [
        Expanded(
          child: _statusFilterCard(
            label: 'All',
            icon: Icons.list_alt_rounded,
            color: _accent,
            value: '',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statusFilterCard(
            label: 'Completed',
            icon: Icons.check_circle_rounded,
            color: _success,
            value: '1',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statusFilterCard(
            label: 'Pending',
            icon: Icons.hourglass_bottom_rounded,
            color: _warning,
            value: '0',
          ),
        ),
      ],
    );
  }

  Widget _statusFilterCard({
    required String label,
    required IconData icon,
    required Color color,
    required String value,
  }) {
    final bool active = _filterCompleted == value;
    return GestureDetector(
      onTap: () => _applyCompletedFilter(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active ? color.withOpacity(0.12) : _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? color : _border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: active ? color : _inkLight),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: active ? color : _inkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _shiftFilterDate(int deltaDays) {
    HapticFeedback.selectionClick();
    setState(() {
      _filterDate = _filterDate.add(Duration(days: deltaDays));
      _currentPage = 1;
    });
    _loadAllocations();
  }

  Future<void> _pickFilterDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _filterDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 60)),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _accent,
                onPrimary: _white,
                surface: _white,
                onSurface: _ink,
              ),
            ),
            child: child!,
          ),
    );
    if (picked != null) {
      HapticFeedback.selectionClick();
      setState(() {
        _filterDate = picked;
        _currentPage = 1;
      });
      _loadAllocations();
    }
  }

  Widget _dateRangeChip() {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _shiftFilterDate(-1),
            child: const SizedBox(
              width: 36,
              height: 40,
              child: Icon(Icons.chevron_left_rounded, size: 20, color: _accent),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: _pickFilterDate,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 13,
                    color: _accent,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _fmtDisplay(_fmtApi(_filterDate)),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            onTap: () => _shiftFilterDate(1),
            child: const SizedBox(
              width: 36,
              height: 40,
              child: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: _accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── List ──────────────────────────────────────────────────────────────
  Widget _buildList() {
    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadAllocations,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 90),
        itemCount: _items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _allocationCard(_items[i]),
      ),
    );
  }

  Widget _statusChip({
    required String label,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _allocationCard(IntraDcmAllocation a) {
    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.lightImpact();
            if (!a.isCompleted) {
              _openEditDialog(a);
            } else {
              _showDetailsDialog(a);
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                        Icons.compare_arrows_rounded,
                        size: 16,
                        color: _white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.employeeName.isNotEmpty
                                ? a.employeeName
                                : 'Unassigned',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                              letterSpacing: -0.1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            a.description.isNotEmpty ? a.description : '—',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _inkLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (a.allocationId.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _accentSoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          a.allocationId,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: _accent,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          a.fromDcmName.isNotEmpty ? a.fromDcmName : '—',
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(
                          color: _accentSoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          size: 13,
                          color: _accent,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          a.toDcmName.isNotEmpty ? a.toDcmName : '—',
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _statusChip(
                      label: a.isCompleted ? 'Completed' : 'Pending',
                      color: a.isCompleted ? _success : _warning,
                      icon:
                          a.isCompleted
                              ? Icons.check_circle_rounded
                              : Icons.hourglass_bottom_rounded,
                    ),
                    const SizedBox(width: 8),
                    _statusChip(
                      label: a.isReceived ? 'Received' : 'Not Received',
                      color: a.isReceived ? _success : _inkLight,
                      icon:
                          a.isReceived
                              ? Icons.inventory_rounded
                              : Icons.local_shipping_outlined,
                    ),
                    const Spacer(),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.lightImpact();
                        _showDetailsDialog(a);
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Text(
                            'Details',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _accent,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 15,
                            color: _accent,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Details Dialog ────────────────────────────────────────────────────
  void _showDetailsDialog(IntraDcmAllocation a) {
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _inkLight,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isNotEmpty ? value : '—',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
          ),
        ],
      ),
    );

    showDialog(
      context: context,
      barrierDismissible: true,
      builder:
          (ctx) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.15),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              a.allocationId.isNotEmpty
                                  ? a.allocationId
                                  : 'Allocation Details',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _ink,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(ctx),
                            child: const Icon(
                              Icons.close_rounded,
                              color: _inkLight,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _statusChip(
                            label: a.isCompleted ? 'Completed' : 'Pending',
                            color: a.isCompleted ? _success : _warning,
                            icon:
                                a.isCompleted
                                    ? Icons.check_circle_rounded
                                    : Icons.hourglass_bottom_rounded,
                          ),
                          const SizedBox(width: 8),
                          _statusChip(
                            label: a.isReceived ? 'Received' : 'Not Received',
                            color: a.isReceived ? _success : _inkLight,
                            icon:
                                a.isReceived
                                    ? Icons.inventory_rounded
                                    : Icons.local_shipping_outlined,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(height: 1, color: _border),
                      const SizedBox(height: 16),
                      row('Description', a.description),
                      row('From DCM', a.fromDcmName),
                      row('To DCM', a.toDcmName),
                      row('Assigned To', a.employeeName),
                      row('Created By', a.createdByName),
                      row('Date', _fmtDisplay(a.date)),
                      if (a.isCompleted && (a.completedAt ?? '').isNotEmpty)
                        row('Completed At', a.completedAt!),
                      if (a.isReceived)
                        row('Received By', a.receivedEmployeeName ?? '—'),
                      if (a.isReceived && (a.receivedAt ?? '').isNotEmpty)
                        row('Received At', a.receivedAt!),
                      if (!a.isCompleted) ...[
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _openEditDialog(a);
                            },
                            icon: const Icon(
                              Icons.edit_rounded,
                              size: 16,
                              color: _accent,
                            ),
                            label: const Text(
                              'Edit Allocation',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _accent,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: _accent),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // CREATE DIALOG
  // ═══════════════════════════════════════════════════════════════════════
  void _openCreateDialog() {
    HapticFeedback.lightImpact();
    if (_dcmList.isEmpty && !_dcmLoading) _loadDcmList();
    if (_employeeList.isEmpty && !_employeeListLoading) _loadEmployees();

    DateTime taskDate = DateTime.now();
    Map<String, dynamic>? selectedEmployee;
    DcmOption? fromDcm;
    DcmOption? toDcm;
    final descController = TextEditingController();
    bool submitting = false;
    String? errorText;

    // Logged-in employee, cached from ApiService.getAuthContext().
    final createdByName = _currentEmployeeName;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              return Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 24,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    decoration: BoxDecoration(
                      color: _white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.15),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'New Inter Delivery Center Transit',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => Navigator.pop(ctx),
                                child: const Icon(
                                  Icons.close_rounded,
                                  color: _inkLight,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                          if (createdByName.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Requested by $createdByName',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _inkLighter,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),

                          // Row 1: Task Date + Assign Employee
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Task Date',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    GestureDetector(
                                      onTap: () async {
                                        final picked = await showDatePicker(
                                          context: ctx,
                                          initialDate: taskDate,
                                          firstDate: DateTime.now().subtract(
                                            const Duration(days: 7),
                                          ),
                                          lastDate: DateTime.now().add(
                                            const Duration(days: 60),
                                          ),
                                          builder:
                                              (dctx, child) => Theme(
                                                data: Theme.of(dctx).copyWith(
                                                  colorScheme:
                                                      const ColorScheme.light(
                                                        primary: _accent,
                                                        onPrimary: _white,
                                                        surface: _white,
                                                        onSurface: _ink,
                                                      ),
                                                ),
                                                child: child!,
                                              ),
                                        );
                                        if (picked != null) {
                                          setModal(() => taskDate = picked);
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _surface,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(color: _border),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.calendar_today_rounded,
                                              size: 14,
                                              color: _accent,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                _fmtDisplay(_fmtApi(taskDate)),
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: _ink,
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
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Assign Employee',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    _InlineAutocompleteField<
                                      Map<String, dynamic>
                                    >(
                                      hint: 'Search employee name or mobile…',
                                      icon: Icons.person_rounded,
                                      selected: selectedEmployee,
                                      options: _employeeList,
                                      loading: _employeeListLoading,
                                      keyOf:
                                          (e) =>
                                              e['employee_id']?.toString() ??
                                              '',
                                      labelOf:
                                          (e) =>
                                              e['employee_name']?.toString() ??
                                              '—',
                                      subtitleOf:
                                          (e) => [
                                                e['designation_name']
                                                        ?.toString() ??
                                                    '',
                                                e['employee_mobile_number']
                                                        ?.toString() ??
                                                    '',
                                              ]
                                              .where((s) => s.isNotEmpty)
                                              .join(' · '),
                                      matches: (e, q) {
                                        final query = q.toLowerCase();
                                        final name =
                                            (e['employee_name'] ?? '')
                                                .toString()
                                                .toLowerCase();
                                        final mobile =
                                            (e['employee_mobile_number'] ?? '')
                                                .toString();
                                        return name.contains(query) ||
                                            mobile.contains(q);
                                      },
                                      onChanged:
                                          (e) => setModal(
                                            () => selectedEmployee = e,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Row 2: From DCM + To DCM
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'From DCM',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    _InlineAutocompleteField<DcmOption>(
                                      hint: 'Search source DCM…',
                                      icon: Icons.warehouse_rounded,
                                      selected: fromDcm,
                                      options: _dcmList,
                                      loading: _dcmLoading,
                                      keyOf: (d) => d.dcmId,
                                      labelOf: (d) => d.dcmName,
                                      subtitleOf:
                                          (d) => [d.dcmLocation, d.zoneName]
                                              .where((s) => s.isNotEmpty)
                                              .join(' · '),
                                      matches: (d, q) {
                                        final query = q.toLowerCase();
                                        return d.dcmName.toLowerCase().contains(
                                              query,
                                            ) ||
                                            d.dcmLocation
                                                .toLowerCase()
                                                .contains(query) ||
                                            d.zoneName.toLowerCase().contains(
                                              query,
                                            );
                                      },
                                      onChanged:
                                          (d) => setModal(() => fromDcm = d),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'To DCM',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    _InlineAutocompleteField<DcmOption>(
                                      hint: 'Search destination DCM…',
                                      icon: Icons.warehouse_rounded,
                                      selected: toDcm,
                                      options:
                                          _dcmList
                                              .where(
                                                (d) =>
                                                    d.dcmId != fromDcm?.dcmId,
                                              )
                                              .toList(),
                                      loading: _dcmLoading,
                                      keyOf: (d) => d.dcmId,
                                      labelOf: (d) => d.dcmName,
                                      subtitleOf:
                                          (d) => [d.dcmLocation, d.zoneName]
                                              .where((s) => s.isNotEmpty)
                                              .join(' · '),
                                      matches: (d, q) {
                                        final query = q.toLowerCase();
                                        return d.dcmName.toLowerCase().contains(
                                              query,
                                            ) ||
                                            d.dcmLocation
                                                .toLowerCase()
                                                .contains(query) ||
                                            d.zoneName.toLowerCase().contains(
                                              query,
                                            );
                                      },
                                      onChanged:
                                          (d) => setModal(() => toDcm = d),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Row 3: Description
                          const Text(
                            'Description',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _inkLight,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: descController,
                            minLines: 2,
                            maxLines: 4,
                            style: const TextStyle(fontSize: 14, color: _ink),
                            decoration: InputDecoration(
                              hintText:
                                  'e.g. Move 20 crates of curd from A to B',
                              hintStyle: const TextStyle(
                                color: _inkLighter,
                                fontSize: 13,
                              ),
                              filled: true,
                              fillColor: _surface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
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
                                  color: _accent,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),

                          if (errorText != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              errorText!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),

                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed:
                                  submitting
                                      ? null
                                      : () async {
                                        final desc = descController.text.trim();
                                        if (fromDcm == null) {
                                          setModal(
                                            () =>
                                                errorText =
                                                    'Please select the source DCM',
                                          );
                                          return;
                                        }
                                        if (toDcm == null) {
                                          setModal(
                                            () =>
                                                errorText =
                                                    'Please select the destination DCM',
                                          );
                                          return;
                                        }
                                        if (fromDcm!.dcmId == toDcm!.dcmId) {
                                          setModal(
                                            () =>
                                                errorText =
                                                    'From and To DCM cannot be the same',
                                          );
                                          return;
                                        }
                                        if (selectedEmployee == null) {
                                          setModal(
                                            () =>
                                                errorText =
                                                    'Please assign an employee',
                                          );
                                          return;
                                        }
                                        if (desc.isEmpty) {
                                          setModal(
                                            () =>
                                                errorText =
                                                    'Description is required',
                                          );
                                          return;
                                        }
                                        setModal(() {
                                          errorText = null;
                                          submitting = true;
                                        });
                                        await _createAllocation(
                                          date: taskDate,
                                          employee: selectedEmployee!,
                                          description: desc,
                                          fromDcm: fromDcm!,
                                          toDcm: toDcm!,
                                        );
                                        if (ctx.mounted) {
                                          setModal(() => submitting = false);
                                        }
                                      },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _accent,
                                foregroundColor: _white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 0,
                              ),
                              child:
                                  submitting
                                      ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          color: _white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                      : const Text(
                                        'Create Allocation',
                                        style: TextStyle(
                                          fontSize: 14,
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
  }

  // ═══════════════════════════════════════════════════════════════════════
  // EDIT DIALOG (only available while is_completed == 0)
  // ═══════════════════════════════════════════════════════════════════════
  void _openEditDialog(IntraDcmAllocation a) {
    HapticFeedback.lightImpact();
    if (_dcmList.isEmpty && !_dcmLoading) _loadDcmList();
    if (_employeeList.isEmpty && !_employeeListLoading) _loadEmployees();

    Map<String, dynamic>? selectedEmployee = _employeeList.firstWhere(
      (e) => e['employee_id']?.toString() == a.employeeId,
      orElse:
          () => <String, dynamic>{
            'employee_id': a.employeeId,
            'employee_name': a.employeeName,
          },
    );
    DcmOption? fromDcm = _dcmList.firstWhere(
      (d) => d.dcmId == a.fromDcmId,
      orElse: () => DcmOption(dcmId: a.fromDcmId, dcmName: a.fromDcmName),
    );
    DcmOption? toDcm = _dcmList.firstWhere(
      (d) => d.dcmId == a.toDcmId,
      orElse: () => DcmOption(dcmId: a.toDcmId, dcmName: a.toDcmName),
    );
    final descController = TextEditingController(text: a.description);
    bool submitting = false;
    String? errorText;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              return Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 24,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    decoration: BoxDecoration(
                      color: _white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.15),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Edit Inter Delivery Center Transit',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => Navigator.pop(ctx),
                                child: const Icon(
                                  Icons.close_rounded,
                                  color: _inkLight,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                          if (a.allocationId.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              a.allocationId,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _inkLighter,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),

                          // Assign Employee
                          const Text(
                            'Assign Employee',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _inkLight,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _InlineAutocompleteField<Map<String, dynamic>>(
                            hint: 'Search employee name or mobile…',
                            icon: Icons.person_rounded,
                            selected: selectedEmployee,
                            options: _employeeList,
                            loading: _employeeListLoading,
                            keyOf: (e) => e['employee_id']?.toString() ?? '',
                            labelOf:
                                (e) => e['employee_name']?.toString() ?? '—',
                            subtitleOf:
                                (e) => [
                                  e['designation_name']?.toString() ?? '',
                                  e['employee_mobile_number']?.toString() ?? '',
                                ].where((s) => s.isNotEmpty).join(' · '),
                            matches: (e, q) {
                              final query = q.toLowerCase();
                              final name =
                                  (e['employee_name'] ?? '')
                                      .toString()
                                      .toLowerCase();
                              final mobile =
                                  (e['employee_mobile_number'] ?? '')
                                      .toString();
                              return name.contains(query) || mobile.contains(q);
                            },
                            onChanged:
                                (e) => setModal(() => selectedEmployee = e),
                          ),
                          const SizedBox(height: 14),

                          // Row: From DCM + To DCM
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'From DCM',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    _InlineAutocompleteField<DcmOption>(
                                      hint: 'Search source DCM…',
                                      icon: Icons.warehouse_rounded,
                                      selected: fromDcm,
                                      options: _dcmList,
                                      loading: _dcmLoading,
                                      keyOf: (d) => d.dcmId,
                                      labelOf: (d) => d.dcmName,
                                      subtitleOf:
                                          (d) => [d.dcmLocation, d.zoneName]
                                              .where((s) => s.isNotEmpty)
                                              .join(' · '),
                                      matches: (d, q) {
                                        final query = q.toLowerCase();
                                        return d.dcmName.toLowerCase().contains(
                                              query,
                                            ) ||
                                            d.dcmLocation
                                                .toLowerCase()
                                                .contains(query) ||
                                            d.zoneName.toLowerCase().contains(
                                              query,
                                            );
                                      },
                                      onChanged:
                                          (d) => setModal(() => fromDcm = d),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'To DCM',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: _inkLight,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    _InlineAutocompleteField<DcmOption>(
                                      hint: 'Search destination DCM…',
                                      icon: Icons.warehouse_rounded,
                                      selected: toDcm,
                                      options:
                                          _dcmList
                                              .where(
                                                (d) =>
                                                    d.dcmId != fromDcm?.dcmId,
                                              )
                                              .toList(),
                                      loading: _dcmLoading,
                                      keyOf: (d) => d.dcmId,
                                      labelOf: (d) => d.dcmName,
                                      subtitleOf:
                                          (d) => [d.dcmLocation, d.zoneName]
                                              .where((s) => s.isNotEmpty)
                                              .join(' · '),
                                      matches: (d, q) {
                                        final query = q.toLowerCase();
                                        return d.dcmName.toLowerCase().contains(
                                              query,
                                            ) ||
                                            d.dcmLocation
                                                .toLowerCase()
                                                .contains(query) ||
                                            d.zoneName.toLowerCase().contains(
                                              query,
                                            );
                                      },
                                      onChanged:
                                          (d) => setModal(() => toDcm = d),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Description
                          const Text(
                            'Description',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _inkLight,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: descController,
                            minLines: 2,
                            maxLines: 4,
                            style: const TextStyle(fontSize: 14, color: _ink),
                            decoration: InputDecoration(
                              hintText:
                                  'e.g. Move 20 crates of curd from A to B',
                              hintStyle: const TextStyle(
                                color: _inkLighter,
                                fontSize: 13,
                              ),
                              filled: true,
                              fillColor: _surface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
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
                                  color: _accent,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),

                          if (errorText != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              errorText!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),

                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed:
                                  submitting
                                      ? null
                                      : () async {
                                        final desc = descController.text.trim();
                                        if (fromDcm == null) {
                                          setModal(
                                            () =>
                                                errorText =
                                                    'Please select the source DCM',
                                          );
                                          return;
                                        }
                                        if (toDcm == null) {
                                          setModal(
                                            () =>
                                                errorText =
                                                    'Please select the destination DCM',
                                          );
                                          return;
                                        }
                                        if (fromDcm!.dcmId == toDcm!.dcmId) {
                                          setModal(
                                            () =>
                                                errorText =
                                                    'From and To DCM cannot be the same',
                                          );
                                          return;
                                        }
                                        if (selectedEmployee == null) {
                                          setModal(
                                            () =>
                                                errorText =
                                                    'Please assign an employee',
                                          );
                                          return;
                                        }
                                        if (desc.isEmpty) {
                                          setModal(
                                            () =>
                                                errorText =
                                                    'Description is required',
                                          );
                                          return;
                                        }
                                        setModal(() {
                                          errorText = null;
                                          submitting = true;
                                        });
                                        await _updateAllocation(
                                          allocation: a,
                                          employee: selectedEmployee!,
                                          description: desc,
                                          fromDcm: fromDcm!,
                                          toDcm: toDcm!,
                                        );
                                        if (ctx.mounted) {
                                          setModal(() => submitting = false);
                                        }
                                      },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _accent,
                                foregroundColor: _white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 0,
                              ),
                              child:
                                  submitting
                                      ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          color: _white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                      : const Text(
                                        'Save Changes',
                                        style: TextStyle(
                                          fontSize: 14,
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
  }

  // ═══════════════════════════════════════════════════════════════════════
  // FILTER BOTTOM SHEET
  // ═══════════════════════════════════════════════════════════════════════
  void _openFilterSheet() {
    HapticFeedback.lightImpact();
    if (_dcmList.isEmpty && !_dcmLoading) _loadDcmList();
    if (_employeeList.isEmpty && !_employeeListLoading) _loadEmployees();

    Map<String, dynamic>? findEmployee(String id) {
      if (id.isEmpty) return null;
      for (final e in _employeeList) {
        if (e['employee_id']?.toString() == id) return e;
      }
      return null;
    }

    Map<String, dynamic>? employee =
        _filterEmployeeId.isNotEmpty
            ? (findEmployee(_filterEmployeeId) ??
                {
                  'employee_id': _filterEmployeeId,
                  'employee_name': _filterEmployeeName,
                })
            : null;
    DcmOption? fromDcm = _filterFromDcm;
    DcmOption? toDcm = _filterToDcm;
    String completed = _filterCompleted;
    String received = _filterReceived;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              Widget segButton({
                required String label,
                required bool selected,
                required VoidCallback onTap,
              }) {
                return Expanded(
                  child: GestureDetector(
                    onTap: onTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: selected ? _accentSoft : _surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: selected ? _accent : _border),
                      ),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selected ? _accent : _inkLight,
                        ),
                      ),
                    ),
                  ),
                );
              }

              return Container(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                    child: Column(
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
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Filter Allocations',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => Navigator.pop(ctx),
                              child: const Icon(
                                Icons.close_rounded,
                                color: _inkLight,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        const Text(
                          'Completion Status',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            segButton(
                              label: 'All',
                              selected: completed.isEmpty,
                              onTap: () => setModal(() => completed = ''),
                            ),
                            const SizedBox(width: 8),
                            segButton(
                              label: 'Pending',
                              selected: completed == '0',
                              onTap: () => setModal(() => completed = '0'),
                            ),
                            const SizedBox(width: 8),
                            segButton(
                              label: 'Completed',
                              selected: completed == '1',
                              onTap: () => setModal(() => completed = '1'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        const Text(
                          'Received Status',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            segButton(
                              label: 'All',
                              selected: received.isEmpty,
                              onTap: () => setModal(() => received = ''),
                            ),
                            const SizedBox(width: 8),
                            segButton(
                              label: 'Not Received',
                              selected: received == '0',
                              onTap: () => setModal(() => received = '0'),
                            ),
                            const SizedBox(width: 8),
                            segButton(
                              label: 'Received',
                              selected: received == '1',
                              onTap: () => setModal(() => received = '1'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        const Text(
                          'From DCM',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _InlineAutocompleteField<DcmOption>(
                          hint: 'Search source DCM…',
                          icon: Icons.warehouse_rounded,
                          selected: fromDcm,
                          options: _dcmList,
                          loading: _dcmLoading,
                          keyOf: (d) => d.dcmId,
                          labelOf: (d) => d.dcmName,
                          subtitleOf:
                              (d) => [
                                d.dcmLocation,
                                d.zoneName,
                              ].where((s) => s.isNotEmpty).join(' · '),
                          matches: (d, q) {
                            final query = q.toLowerCase();
                            return d.dcmName.toLowerCase().contains(query) ||
                                d.dcmLocation.toLowerCase().contains(query) ||
                                d.zoneName.toLowerCase().contains(query);
                          },
                          onChanged: (d) => setModal(() => fromDcm = d),
                        ),
                        const SizedBox(height: 16),

                        const Text(
                          'To DCM',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _InlineAutocompleteField<DcmOption>(
                          hint: 'Search destination DCM…',
                          icon: Icons.warehouse_rounded,
                          selected: toDcm,
                          options: _dcmList,
                          loading: _dcmLoading,
                          keyOf: (d) => d.dcmId,
                          labelOf: (d) => d.dcmName,
                          subtitleOf:
                              (d) => [
                                d.dcmLocation,
                                d.zoneName,
                              ].where((s) => s.isNotEmpty).join(' · '),
                          matches: (d, q) {
                            final query = q.toLowerCase();
                            return d.dcmName.toLowerCase().contains(query) ||
                                d.dcmLocation.toLowerCase().contains(query) ||
                                d.zoneName.toLowerCase().contains(query);
                          },
                          onChanged: (d) => setModal(() => toDcm = d),
                        ),
                        const SizedBox(height: 16),

                        const Text(
                          'Assigned Employee',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _InlineAutocompleteField<Map<String, dynamic>>(
                          hint: 'Search employee name or mobile…',
                          icon: Icons.person_rounded,
                          selected: employee,
                          options: _employeeList,
                          loading: _employeeListLoading,
                          keyOf: (e) => e['employee_id']?.toString() ?? '',
                          labelOf: (e) => e['employee_name']?.toString() ?? '—',
                          subtitleOf:
                              (e) => [
                                e['designation_name']?.toString() ?? '',
                                e['employee_mobile_number']?.toString() ?? '',
                              ].where((s) => s.isNotEmpty).join(' · '),
                          matches: (e, q) {
                            final query = q.toLowerCase();
                            final name =
                                (e['employee_name'] ?? '')
                                    .toString()
                                    .toLowerCase();
                            final mobile =
                                (e['employee_mobile_number'] ?? '').toString();
                            return name.contains(query) || mobile.contains(q);
                          },
                          onChanged: (e) => setModal(() => employee = e),
                        ),
                        const SizedBox(height: 22),

                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  setModal(() {
                                    employee = null;
                                    fromDcm = null;
                                    toDcm = null;
                                    completed = '';
                                    received = '';
                                  });
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _inkLight,
                                  side: const BorderSide(color: _border),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text(
                                  'Clear',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton(
                                onPressed: () {
                                  setState(() {
                                    _filterEmployeeId =
                                        employee?['employee_id']?.toString() ??
                                        '';
                                    _filterEmployeeName =
                                        employee?['employee_name']
                                            ?.toString() ??
                                        '';
                                    _filterFromDcm = fromDcm;
                                    _filterToDcm = toDcm;
                                    _filterCompleted = completed;
                                    _filterReceived = received;
                                    _currentPage = 1;
                                  });
                                  Navigator.pop(ctx);
                                  _loadAllocations();
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _accent,
                                  foregroundColor: _white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 0,
                                ),
                                child: const Text(
                                  'Apply Filters',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
    );
  }

  // ── Empty / Error / Shimmer ───────────────────────────────────────────
  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: _accentSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.compare_arrows_rounded,
              size: 32,
              color: _accent,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'No inter delivery center transits found',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Create a task to move stock between DCMs',
            style: TextStyle(fontSize: 12, color: _inkLight),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, size: 40, color: _danger),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _loadAllocations,
            style: ElevatedButton.styleFrom(
              backgroundColor: _accent,
              foregroundColor: _white,
              elevation: 0,
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 90),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER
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
          height: 150,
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
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      height: 13,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                height: 36,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const Spacer(),
              Container(
                width: 200,
                height: 10,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const Spacer(),
              Container(
                width: double.infinity,
                height: 22,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(8),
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
// INLINE AUTOCOMPLETE FIELD (single-select, overlay dropdown under the field)
//
// A text field that opens a floating suggestions list right below itself
// (like a typical web autocomplete) instead of a full dropdown menu or a
// bottom-sheet picker. Typing filters `options` locally via `matches`. The
// current pick is shown as a small dismissible chip under the field — there
// is no "Any…" item in the list; the field just stays empty until the user
// searches and picks something.
// ─────────────────────────────────────────────────────────────────────────────
class _InlineAutocompleteField<T> extends StatefulWidget {
  final String hint;
  final IconData icon;
  final T? selected;
  final List<T> options;
  final bool loading;
  final String Function(T item) labelOf;
  final String? Function(T item)? subtitleOf;
  final Object Function(T item) keyOf;
  final bool Function(T item, String query) matches;
  final ValueChanged<T?> onChanged;

  const _InlineAutocompleteField({
    super.key,
    required this.hint,
    required this.icon,
    required this.selected,
    required this.options,
    required this.labelOf,
    required this.keyOf,
    required this.matches,
    required this.onChanged,
    this.subtitleOf,
    this.loading = false,
  });

  @override
  State<_InlineAutocompleteField<T>> createState() =>
      _InlineAutocompleteFieldState<T>();
}

class _InlineAutocompleteFieldState<T>
    extends State<_InlineAutocompleteField<T>> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _fieldBoxKey = GlobalKey();
  OverlayEntry? _overlayEntry;
  String _query = '';

  bool get _isOpen => _overlayEntry != null;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    _syncDisplayText();
  }

  @override
  void didUpdateWidget(covariant _InlineAutocompleteField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep the field's text in sync if the selection changes from outside
    // (e.g. a parent "Clear" button), as long as the user isn't mid-search.
    if (!_focusNode.hasFocus) {
      final oldKey =
          oldWidget.selected == null
              ? null
              : oldWidget.keyOf(oldWidget.selected as T);
      final newKey =
          widget.selected == null ? null : widget.keyOf(widget.selected as T);
      if (oldKey != newKey) _syncDisplayText();
    }
  }

  void _syncDisplayText() {
    _ctrl.text =
        widget.selected != null ? widget.labelOf(widget.selected as T) : '';
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      // Clear to a blank search box so the user can type freely; the
      // previously selected label reappears if focus is lost without a
      // new pick.
      _ctrl.clear();
      _query = '';
      _showOverlay();
    } else {
      _syncDisplayText();
      setState(() {}); // refresh field text + suffix icon right away
      // Small delay so a tap on a suggestion registers before the overlay
      // is torn down (losing focus fires before the tap's onTap runs).
      Future.delayed(const Duration(milliseconds: 150), () {
        if (!_focusNode.hasFocus) _removeOverlay();
      });
    }
  }

  List<T> get _filtered {
    if (_query.trim().isEmpty) return widget.options;
    return widget.options.where((o) => widget.matches(o, _query)).toList();
  }

  void _onTextChanged(String v) {
    setState(() => _query = v);
    _overlayEntry?.markNeedsBuild();
  }

  void _select(T item) {
    widget.onChanged(item);
    _query = '';
    _ctrl.text = widget.labelOf(item);
    _closeDropdown();
  }

  void _clearSelection() {
    widget.onChanged(null);
    _ctrl.clear();
    setState(() {});
  }

  void _closeDropdown() {
    _removeOverlay();
    if (_focusNode.hasFocus) _focusNode.unfocus();
  }

  void _toggleDropdown() {
    if (_isOpen) {
      _closeDropdown();
    } else {
      _focusNode.requestFocus();
    }
  }

  void _showOverlay() {
    _removeOverlay();
    final overlay = Overlay.of(context);
    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        final renderObject = _fieldBoxKey.currentContext?.findRenderObject();
        final size =
            renderObject is RenderBox ? renderObject.size : const Size(0, 46);
        return Stack(
          children: [
            // Full-screen invisible barrier so tapping anywhere outside the
            // field/list closes the dropdown.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeDropdown,
                child: const SizedBox.shrink(),
              ),
            ),
            Positioned(
              width: size.width,
              child: CompositedTransformFollower(
                link: _layerLink,
                showWhenUnlinked: false,
                offset: Offset(0, size.height + 6),
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.transparent,
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 220),
                    decoration: BoxDecoration(
                      color: _white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _border),
                      boxShadow: [
                        BoxShadow(
                          color: _ink.withOpacity(0.08),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: _buildDropdownContent(),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    overlay.insert(_overlayEntry!);
    setState(() {}); // refresh the arrow icon (expand_more <-> expand_less)
  }

  Widget _buildDropdownContent() {
    if (widget.loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: _accent),
          ),
        ),
      );
    }
    final filtered = _filtered;
    if (filtered.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'No results',
          style: TextStyle(color: _inkLight, fontSize: 12.5),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      shrinkWrap: true,
      itemCount: filtered.length,
      itemBuilder: (context, i) {
        final item = filtered[i];
        final active =
            widget.selected != null &&
            widget.keyOf(item) == widget.keyOf(widget.selected as T);
        return InkWell(
          onTap: () => _select(item),
          child: Container(
            color: active ? _accentSoft : Colors.transparent,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.labelOf(item),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w600,
                          color: active ? _accentDeep : _ink,
                        ),
                      ),
                      if ((widget.subtitleOf?.call(item) ?? '')!.isNotEmpty)
                        Text(
                          widget.subtitleOf!(item)!,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                          ),
                        ),
                    ],
                  ),
                ),
                if (active)
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: _accent,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _removeOverlay() {
    if (_overlayEntry == null) return;
    _overlayEntry?.remove();
    _overlayEntry = null;
    if (mounted) setState(() {}); // refresh the arrow icon
  }

  @override
  void dispose() {
    _removeOverlay();
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasSelection = widget.selected != null;
    final showClear = hasSelection && !_focusNode.hasFocus;
    return CompositedTransformTarget(
      link: _layerLink,
      child: Container(
        key: _fieldBoxKey,
        child: TextField(
          controller: _ctrl,
          focusNode: _focusNode,
          onChanged: _onTextChanged,
          style: TextStyle(
            fontSize: 13,
            fontWeight: showClear ? FontWeight.w700 : FontWeight.w500,
            color: _ink,
          ),
          decoration: InputDecoration(
            hintText: widget.loading ? 'Loading…' : widget.hint,
            hintStyle: const TextStyle(color: _inkLighter, fontSize: 13),
            prefixIcon: Icon(
              widget.icon,
              size: 16,
              color: hasSelection ? _accent : _inkLight,
            ),
            suffixIcon:
                showClear
                    ? GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _clearSelection,
                      child: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: _inkLight,
                      ),
                    )
                    : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _toggleDropdown,
                      child: Icon(
                        _isOpen
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                        color: _inkLight,
                      ),
                    ),
            filled: true,
            fillColor: _surface,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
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
              borderSide: const BorderSide(color: _accent, width: 1.4),
            ),
          ),
        ),
      ),
    );
  }
}
