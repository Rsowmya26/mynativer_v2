// lib/screens/operations/manage_trip_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// MANAGE CLUSTERS SCREEN
//
// Manual Cluster management (create, filter, assign delivery boys).
//
// The "Delivery grouping" view that used to live here as a toggle now has
// its own menu entry ("Manage Deliveries") and opens AssignmentListScreen
// directly — see operations_department_screen.dart.
//
// Tapping a cluster card here opens the employee picker so you can
// assign/change the delivery employee for that cluster. Tapping the info
// icon opens a details modal instead of navigating anywhere.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS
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
// MODEL (ManualCluster)
// ─────────────────────────────────────────────────────────────────────────────
class ManualCluster {
  final int id;
  final String manualClusterId;
  final String manualClusterName;
  final String employeeId;
  final String employeeName;
  final String department;
  final String date;
  final String createdAt;
  final String createdById;
  final String createdByName;
  final int orderCount;
  final int itemCount;
  final int customerCount;
  final String updatedAt;
  final double? tat;
  final double? weight;
  final double? value;
  final double? distance;

  const ManualCluster({
    required this.id,
    required this.manualClusterId,
    required this.manualClusterName,
    this.employeeId = '',
    this.employeeName = '',
    this.department = '',
    this.date = '',
    this.createdAt = '',
    this.createdById = '',
    this.createdByName = '',
    this.orderCount = 0,
    this.itemCount = 0,
    this.customerCount = 0,
    this.updatedAt = '',
    this.tat,
    this.weight,
    this.value,
    this.distance,
  });

  bool get hasEmployee => employeeId.isNotEmpty;

  ManualCluster copyWith({
    String? employeeId,
    String? employeeName,
    String? manualClusterName,
    String? department,
    String? date,
  }) => ManualCluster(
    id: id,
    manualClusterId: manualClusterId,
    manualClusterName: manualClusterName ?? this.manualClusterName,
    employeeId: employeeId ?? this.employeeId,
    employeeName: employeeName ?? this.employeeName,
    department: department ?? this.department,
    date: date ?? this.date,
    createdAt: createdAt,
    createdById: createdById,
    createdByName: createdByName,
    orderCount: orderCount,
    itemCount: itemCount,
    customerCount: customerCount,
    updatedAt: updatedAt,
    tat: tat,
    weight: weight,
    value: value,
    distance: distance,
  );

  factory ManualCluster.fromJson(Map<String, dynamic> j) => ManualCluster(
    id: int.tryParse(j['id']?.toString() ?? '') ?? 0,
    manualClusterId: j['manual_cluster_id']?.toString() ?? '',
    manualClusterName: j['manual_cluster_name']?.toString() ?? '',
    employeeId:
        (j['employee_id']?.toString().isNotEmpty ?? false)
            ? j['employee_id'].toString()
            : '',
    employeeName:
        (j['employee_name']?.toString().isNotEmpty ?? false)
            ? j['employee_name'].toString()
            : '',
    department: j['department']?.toString() ?? '',
    date: j['date']?.toString() ?? '',
    createdAt: j['created_at']?.toString() ?? '',
    createdById: j['created_by_id']?.toString() ?? '',
    createdByName: j['created_by_name']?.toString() ?? '',
    orderCount:
        int.tryParse(j['assigned_order_count']?.toString() ?? '') ??
        int.tryParse(j['order_count']?.toString() ?? '') ??
        0,
    itemCount: int.tryParse(j['assigned_item_count']?.toString() ?? '') ?? 0,
    customerCount: int.tryParse(j['customer_count']?.toString() ?? '') ?? 0,
    updatedAt: j['updated_at']?.toString() ?? '',
    tat: double.tryParse(j['tat']?.toString() ?? ''),
    weight: double.tryParse(j['weight']?.toString() ?? ''),
    value: double.tryParse(j['value']?.toString() ?? ''),
    distance: double.tryParse(j['distance']?.toString() ?? ''),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MODEL (RoutineCluster)
// ─────────────────────────────────────────────────────────────────────────────
class RoutineCluster {
  final String department;
  final String clusterId;
  final String clusterName;
  final String location;
  final String pincode;
  final String groupId;
  final String zoneId;
  final String zoneName;
  final String dcmId;
  final String dcmName;
  final int distancePriority;
  final String status;

  const RoutineCluster({
    required this.department,
    required this.clusterId,
    required this.clusterName,
    this.location = '',
    this.pincode = '',
    this.groupId = '',
    this.zoneId = '',
    this.zoneName = '',
    this.dcmId = '',
    this.dcmName = '',
    this.distancePriority = 0,
    this.status = '',
  });

  bool get isActive => status.toLowerCase() == 'active';

  factory RoutineCluster.fromJson(Map<String, dynamic> j) => RoutineCluster(
    department: j['department']?.toString() ?? '',
    clusterId: j['cluster_id']?.toString() ?? '',
    clusterName: j['cluster_name']?.toString() ?? '',
    location: j['location']?.toString() ?? '',
    pincode: j['pincode']?.toString() ?? '',
    groupId: j['group_id']?.toString() ?? '',
    zoneId: j['zone_id']?.toString() ?? '',
    zoneName: j['zone_name']?.toString() ?? '',
    dcmId: j['dcm_id']?.toString() ?? '',
    dcmName: j['dcm_name']?.toString() ?? '',
    distancePriority:
        int.tryParse(j['distance_priority']?.toString() ?? '') ?? 0,
    status: j['status']?.toString() ?? '',
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// AUTO NAME GENERATION (Manual cluster names)
//
// Format: <prefix>_<employee name>_<last 3 chars of employee id>_dd_mm_yyyy_hh_mm_ss_am/pm
// Delivery -> D_...   e.g. D_Ravi_Kumar_042_04_09_2026_12_02_45_am
// Purchase -> P_...   e.g. P_Ravi_Kumar_042_04_09_2026_12_02_45_am
// ─────────────────────────────────────────────────────────────────────────────
String _autoClusterName(Map<String, dynamic> employee, String prefix) {
  final now = DateTime.now();

  final rawName = (employee['employee_name']?.toString() ?? '').trim();
  final safeName =
      rawName.isEmpty ? 'Employee' : rawName.replaceAll(RegExp(r'\s+'), '_');

  final empId = (employee['employee_id']?.toString() ?? '').trim();
  final last3 =
      empId.length >= 3
          ? empId.substring(empId.length - 3)
          : empId.padLeft(3, '0');

  final dd = now.day.toString().padLeft(2, '0');
  final mm = now.month.toString().padLeft(2, '0');
  final yyyy = now.year.toString();

  int hour12 = now.hour % 12;
  if (hour12 == 0) hour12 = 12;
  final hh = hour12.toString().padLeft(2, '0');
  final min = now.minute.toString().padLeft(2, '0');
  final sec = now.second.toString().padLeft(2, '0');
  final ampm = now.hour >= 12 ? 'pm' : 'am';

  return '${prefix}_${safeName}_${last3}_${dd}_${mm}_${yyyy}_${hh}_${min}_${sec}_$ampm';
}

String _autoDeliveryClusterName(Map<String, dynamic> employee) =>
    _autoClusterName(employee, 'D');

String _autoPurchaseClusterName(Map<String, dynamic> employee) =>
    _autoClusterName(employee, 'P');

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class ManageClustersScreen extends StatefulWidget {
  const ManageClustersScreen({super.key});

  @override
  State<ManageClustersScreen> createState() => _ManageClustersScreenState();
}

class _ManageClustersScreenState extends State<ManageClustersScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();

  // ── Tabs: Manual Clusters | Routine Clusters ─────────────────────────
  late final TabController _tabController;

  // ── Routine Clusters View State ──────────────────────────────────────
  List<RoutineCluster> _routineClusters = [];
  Map<String, int> _routineCountByDepartment = {};
  bool _routineLoading = false;
  bool _routineLoaded = false;
  String _routineErrorMessage = '';

  // ── Clusters View State ──────────────────────────────────────────────
  DateTime? _selectedDate = DateTime.now();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<ManualCluster> _clusters = [];
  List<Map<String, dynamic>> _employeeList = [];
  bool _employeeListLoading = false;

  bool _isLoading = false;
  String _errorMessage = '';

  String _search = '';

  DateTime? _filterFromDate;
  DateTime? _filterToDate;
  String _filterEmployeeId = '';
  String _filterEmployeeName = '';
  String _filterDepartment = 'All';

  bool get _hasActiveFilters =>
      _filterFromDate != null ||
      _filterToDate != null ||
      _filterEmployeeId.isNotEmpty ||
      _filterDepartment != 'All';

  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 20;

  int? _processingClusterId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this)..addListener(() {
      if (_tabController.indexIsChanging) return;
      setState(() {}); // refresh AppBar (e.g. hide/show create button)
      if (_tabController.index == 1 && !_routineLoaded) {
        _loadRoutineClusters();
      }
    });
    _loadManualClusters();
    _loadEmployees();
  }

  @override
  void dispose() {
    _tabController.dispose();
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

  bool _isToday(DateTime d) {
    final now = DateTime.now();
    return d.year == now.year && d.month == now.month && d.day == now.day;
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
  // API: get_manual_cluster
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _loadManualClusters() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final useDateRange = _filterFromDate != null && _filterToDate != null;
      final vcon = <String, dynamic>{
        if (_filterDepartment != 'All') 'department': _filterDepartment,
        if (useDateRange) ...{
          'from_date': _fmtApi(_filterFromDate!),
          'to_date': _fmtApi(_filterToDate!),
        } else if (_selectedDate != null) ...{
          'from_date': _fmtApi(_selectedDate!),
          'to_date': _fmtApi(_selectedDate!),
        },
        if (_filterEmployeeId.isNotEmpty) 'employee_id': _filterEmployeeId,
        'search': _search,
        'sort_order': 'recent',
        'page': _currentPage,
        'per_page': _perPage,
      };

      final res = await _apiService.callApi(
        requestTag: 'get_manual_cluster',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          _errorMessage =
              content['message']?.toString() ??
              'Failed to load manual clusters';
          _isLoading = false;
          _clusters = [];
        });
        return;
      }

      final rawClusters = content['manual_clusters_list'] as List? ?? [];
      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};
      final filterApplied =
          content['filter_applied'] as Map<String, dynamic>? ?? {};

      final clusters = <ManualCluster>[];
      for (final item in rawClusters) {
        if (item is Map) {
          clusters.add(ManualCluster.fromJson(Map<String, dynamic>.from(item)));
        }
      }

      setState(() {
        _clusters = clusters;
        _currentPage =
            int.tryParse(pagination['current_page']?.toString() ?? '') ??
            _currentPage;
        _totalPages =
            int.tryParse(pagination['total_pages']?.toString() ?? '') ?? 1;
        _totalRecords =
            int.tryParse(pagination['total_records']?.toString() ?? '') ??
            clusters.length;

        if (_selectedDate == null &&
            filterApplied['defaulted_to_today'] == true &&
            filterApplied['from_date']?.toString().isNotEmpty == true) {
          _selectedDate = DateTime.tryParse(
            filterApplied['from_date'].toString(),
          );
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _clusters = [];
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
  // API: get_routine_cluster_list  (display-only)
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _loadRoutineClusters() async {
    if (!mounted) return;
    setState(() {
      _routineLoading = true;
      _routineErrorMessage = '';
    });

    try {
      final res = await _apiService.callApi(
        requestTag: 'get_routine_cluster_list',
        vcon: const {},
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          _routineErrorMessage =
              content['message']?.toString() ??
              'Failed to load routine clusters';
          _routineLoading = false;
          _routineClusters = [];
          _routineLoaded = true;
        });
        return;
      }

      final rawClusters = content['clusters'] as List? ?? [];
      final clusters = <RoutineCluster>[
        for (final item in rawClusters)
          if (item is Map)
            RoutineCluster.fromJson(Map<String, dynamic>.from(item)),
      ];

      final rawCountByDept =
          content['count_by_department'] as Map<String, dynamic>? ?? {};
      final countByDept = <String, int>{
        for (final e in rawCountByDept.entries)
          e.key: int.tryParse(e.value?.toString() ?? '') ?? 0,
      };

      setState(() {
        _routineClusters = clusters;
        _routineCountByDepartment = countByDept;
        _routineLoading = false;
        _routineLoaded = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _routineErrorMessage = e.toString().replaceFirst('Exception: ', '');
        _routineLoading = false;
        _routineClusters = [];
        _routineLoaded = true;
      });
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: create_manual_cluster
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _createManualCluster({
    required String clusterName,
    required DateTime date,
    required String department,
    String? employeeId,
  }) async {
    setState(() => _processingClusterId = -1);
    try {
      final vcon = <String, dynamic>{
        'manual_cluster_name': clusterName,
        'department': department,
        'date': _fmtApi(date),
        if (employeeId != null && employeeId.isNotEmpty)
          'employee_id': employeeId,
      };

      final res = await _apiService.callApi(
        requestTag: 'create_manual_cluster',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Failed to create manual cluster',
          success: false,
        );
        return;
      }

      _showSnack(
        'Manual cluster "${content['manual_cluster_name'] ?? clusterName}" created',
      );
      Navigator.pop(context);
      setState(() => _currentPage = 1);
      await _loadManualClusters();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    } finally {
      if (mounted) setState(() => _processingClusterId = null);
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: update_manual_cluster
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _assignEmployee(
    ManualCluster cluster,
    Map<String, dynamic> employee,
  ) async {
    final employeeId = employee['employee_id']?.toString() ?? '';
    setState(() => _processingClusterId = cluster.id);
    try {
      final res = await _apiService.callApi(
        requestTag: 'update_manual_cluster',
        vcon: {
          'cluster_id': cluster.manualClusterId,
          'employee_id': employeeId,
          'manual_cluster_name': cluster.manualClusterName,
          'department': cluster.department,
          'date': cluster.date,
        },
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Failed to assign employee',
          success: false,
        );
        return;
      }

      final updatedName =
          content['employee_name']?.toString() ??
          employee['employee_name']?.toString() ??
          '';
      final updatedId = content['employee_id']?.toString() ?? employeeId;

      setState(() {
        final idx = _clusters.indexWhere((c) => c.id == cluster.id);
        if (idx != -1) {
          _clusters[idx] = _clusters[idx].copyWith(
            employeeId: updatedId,
            employeeName: updatedName,
          );
        }
      });
      _showSnack('Assigned $updatedName to "${cluster.manualClusterName}"');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    } finally {
      if (mounted) setState(() => _processingClusterId = null);
    }
  }

  // ── Pagination / filter actions ──────────────────────────────────────
  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage || _isLoading) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _currentPage = page);
    _loadManualClusters();
  }

  void _changeDate(DateTime? d) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedDate = d;
      _filterFromDate = null;
      _filterToDate = null;
      _currentPage = 1;
    });
    _loadManualClusters();
  }

  void _onSearchChanged(String v) {
    _search = v;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadManualClusters();
    });
  }

  // ═══════════════════════════════════════════════════════════════════════
  // EMPLOYEE PICKER
  // ═══════════════════════════════════════════════════════════════════════
  Future<Map<String, dynamic>?> _showEmployeePicker({
    String currentEmployeeId = '',
  }) {
    String query = '';
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              final filtered =
                  _employeeList.where((e) {
                    if (query.isEmpty) return true;
                    final name =
                        (e['employee_name'] ?? '').toString().toLowerCase();
                    final mobile =
                        (e['employee_mobile_number'] ?? '').toString();
                    return name.contains(query.toLowerCase()) ||
                        mobile.contains(query);
                  }).toList();

              return Container(
                height: MediaQuery.of(ctx).size.height * 0.75,
                decoration: const BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: _border)),
                      ),
                      child: Column(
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
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Select Delivery Employee',
                                  style: TextStyle(
                                    fontSize: 15,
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
                                  size: 22,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: TextField(
                        autofocus: false,
                        style: const TextStyle(fontSize: 14, color: _ink),
                        decoration: InputDecoration(
                          hintText: 'Search by name or mobile…',
                          hintStyle: const TextStyle(
                            color: _inkLight,
                            fontSize: 14,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: _inkLight,
                            size: 18,
                          ),
                          filled: true,
                          fillColor: _surface,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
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
                        onChanged: (v) => setModal(() => query = v),
                      ),
                    ),
                    Expanded(
                      child:
                          _employeeListLoading
                              ? const Center(
                                child: CircularProgressIndicator(
                                  color: _accent,
                                  strokeWidth: 2,
                                ),
                              )
                              : filtered.isEmpty
                              ? const Center(
                                child: Text(
                                  'No employees found',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: _inkLight,
                                  ),
                                ),
                              )
                              : ListView.builder(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                itemCount: filtered.length,
                                itemBuilder: (_, i) {
                                  final e = filtered[i];
                                  final id = e['employee_id']?.toString() ?? '';
                                  final name =
                                      e['employee_name']?.toString() ?? '';
                                  final mobile =
                                      e['employee_mobile_number']?.toString() ??
                                      '';
                                  final designation =
                                      e['designation_name']?.toString() ?? '';
                                  final active = id == currentEmployeeId;
                                  return GestureDetector(
                                    onTap: () => Navigator.pop(ctx, e),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: active ? _accentSoft : _white,
                                        border: const Border(
                                          bottom: BorderSide(
                                            color: Color(0xFFF3F4F6),
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 18,
                                            backgroundColor:
                                                active ? _accent : _accentSoft,
                                            child: Text(
                                              name.isNotEmpty
                                                  ? name[0].toUpperCase()
                                                  : '?',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w800,
                                                color:
                                                    active ? _white : _accent,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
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
                                                const SizedBox(height: 2),
                                                Text(
                                                  [designation, mobile]
                                                      .where(
                                                        (s) => s.isNotEmpty,
                                                      )
                                                      .join(' · '),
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
                                              color: _accent,
                                              size: 20,
                                            ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                    ),
                  ],
                ),
              );
            },
          ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // CREATE MANUAL CLUSTER DIALOG
  // ═══════════════════════════════════════════════════════════════════════
  void _openCreateManualClusterDialog() {
    HapticFeedback.lightImpact();
    DateTime clusterDate = DateTime.now();
    String selectedDepartment = 'Delivery';
    Map<String, dynamic>? selectedEmployee;
    bool submitting = false;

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
                  constraints: const BoxConstraints(maxWidth: 380),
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
                                  'Create Manual Cluster',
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
                          const SizedBox(height: 16),

                          // Department
                          const Text(
                            'Department',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _inkLight,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: _radioOption(
                                  label: 'Delivery',
                                  selected: selectedDepartment == 'Delivery',
                                  onTap:
                                      () => setModal(
                                        () => selectedDepartment = 'Delivery',
                                      ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _radioOption(
                                  label: 'Purchase',
                                  selected: selectedDepartment == 'Purchase',
                                  onTap:
                                      () => setModal(
                                        () => selectedDepartment = 'Purchase',
                                      ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Cluster date  +  Assign employee (same row)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Cluster date
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Cluster Date',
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
                                          initialDate: clusterDate,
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
                                          setModal(() => clusterDate = picked);
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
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
                                              size: 16,
                                              color: _accent,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                _fmtDisplay(
                                                  _fmtApi(clusterDate),
                                                ),
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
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
                              const SizedBox(width: 10),
                              // Assign employee
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Text(
                                          'Employee',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: _inkLight,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Text(
                                          '(required)',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: _inkLighter,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    _employeeAutocompleteField(
                                      selectedEmployee: selectedEmployee,
                                      onChanged:
                                          (e) => setModal(() {
                                            selectedEmployee = e;
                                          }),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Cluster name — auto-generated for both
                          // departments, shown as plain text (not editable).
                          // D_ prefix for Delivery, P_ prefix for Purchase.
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: _accentSoft,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _accent.withOpacity(0.25),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Name : ',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: _inkLight,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    selectedEmployee != null
                                        ? (selectedDepartment == 'Delivery'
                                            ? _autoDeliveryClusterName(
                                              selectedEmployee!,
                                            )
                                            : _autoPurchaseClusterName(
                                              selectedEmployee!,
                                            ))
                                        : 'Select an employee to generate the name',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color:
                                          selectedEmployee != null
                                              ? _ink
                                              : _inkLighter,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed:
                                  submitting
                                      ? null
                                      : () async {
                                        if (selectedEmployee == null) {
                                          _showSnack(
                                            'Select an employee to generate the cluster name',
                                            success: false,
                                          );
                                          return;
                                        }
                                        // Re-generate right before submit
                                        // so the timestamp reflects the
                                        // actual creation time.
                                        final name =
                                            selectedDepartment == 'Delivery'
                                                ? _autoDeliveryClusterName(
                                                  selectedEmployee!,
                                                )
                                                : _autoPurchaseClusterName(
                                                  selectedEmployee!,
                                                );
                                        setModal(() => submitting = true);
                                        await _createManualCluster(
                                          clusterName: name,
                                          date: clusterDate,
                                          department: selectedDepartment,
                                          employeeId:
                                              selectedEmployee?['employee_id']
                                                  ?.toString(),
                                        );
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
                                        'Create Manual Cluster',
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

  Widget _radioOption({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? _accentSoft : _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? _accent : _border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 16,
              color: selected ? _accent : _inkLighter,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? _accent : _inkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _employeeAutocompleteField({
    required Map<String, dynamic>? selectedEmployee,
    required ValueChanged<Map<String, dynamic>?> onChanged,
    Key? resetKey,
  }) {
    return _EmployeePickerField(
      key: resetKey,
      employees: _employeeList,
      loading: _employeeListLoading,
      initialEmployee: selectedEmployee,
      onChanged: onChanged,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // FILTER BOTTOM SHEET
  // ═══════════════════════════════════════════════════════════════════════
  void _openFilterSheet() {
    HapticFeedback.lightImpact();
    DateTime? fromDate = _filterFromDate;
    DateTime? toDate = _filterToDate;
    String department = _filterDepartment;
    Map<String, dynamic>? employee =
        _filterEmployeeId.isNotEmpty
            ? {
              'employee_id': _filterEmployeeId,
              'employee_name': _filterEmployeeName,
            }
            : null;
    int employeeFieldResetKey = 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setModal) {
              Future<void> pickDate({required bool isFrom}) async {
                final initial = (isFrom ? fromDate : toDate) ?? DateTime.now();
                final picked = await showDatePicker(
                  context: ctx,
                  initialDate: initial,
                  firstDate: DateTime(2024),
                  lastDate: DateTime.now().add(const Duration(days: 60)),
                  builder:
                      (dctx, child) => Theme(
                        data: Theme.of(dctx).copyWith(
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
                  setModal(() {
                    if (isFrom) {
                      fromDate = picked;
                      if (toDate != null && toDate!.isBefore(picked)) {
                        toDate = picked;
                      }
                    } else {
                      toDate = picked;
                      if (fromDate != null && fromDate!.isAfter(picked)) {
                        fromDate = picked;
                      }
                    }
                  });
                }
              }

              Widget dateBox({
                required String label,
                required DateTime? value,
                required VoidCallback onTap,
              }) {
                return Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _inkLight,
                        ),
                      ),
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: onTap,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: _surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _border),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 14,
                                color: _accent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  value != null
                                      ? _fmtDisplay(_fmtApi(value))
                                      : 'Any',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: value != null ? _ink : _inkLighter,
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
                );
              }

              return Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.85,
                  ),
                  decoration: const BoxDecoration(
                    color: _white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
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
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Filter Manual Clusters',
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

                        // From / To date
                        Row(
                          children: [
                            dateBox(
                              label: 'From Date',
                              value: fromDate,
                              onTap: () => pickDate(isFrom: true),
                            ),
                            const SizedBox(width: 10),
                            dateBox(
                              label: 'To Date',
                              value: toDate,
                              onTap: () => pickDate(isFrom: false),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Department filter
                        const Text(
                          'Department',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: _radioOption(
                                label: 'All',
                                selected: department == 'All',
                                onTap: () => setModal(() => department = 'All'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _radioOption(
                                label: 'Delivery',
                                selected: department == 'Delivery',
                                onTap:
                                    () =>
                                        setModal(() => department = 'Delivery'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _radioOption(
                                label: 'Purchase',
                                selected: department == 'Purchase',
                                onTap:
                                    () =>
                                        setModal(() => department = 'Purchase'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Employee filter
                        const Text(
                          'Employee',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _employeeAutocompleteField(
                          resetKey: ValueKey(employeeFieldResetKey),
                          selectedEmployee: employee,
                          onChanged: (e) => setModal(() => employee = e),
                        ),
                        const SizedBox(height: 22),

                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  setModal(() {
                                    fromDate = null;
                                    toDate = null;
                                    employee = null;
                                    department = 'All';
                                    employeeFieldResetKey++;
                                  });
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _inkLight,
                                  side: const BorderSide(color: _border),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text(
                                  'Clear',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton(
                                onPressed: () {
                                  setState(() {
                                    _filterFromDate = fromDate;
                                    _filterToDate = toDate;
                                    _filterDepartment = department;
                                    _filterEmployeeId =
                                        employee?['employee_id']?.toString() ??
                                        '';
                                    _filterEmployeeName =
                                        employee?['employee_name']
                                            ?.toString() ??
                                        '';
                                    if (fromDate != null && toDate != null) {
                                      _selectedDate = null;
                                    }
                                    _currentPage = 1;
                                  });
                                  Navigator.pop(ctx);
                                  _loadManualClusters();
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
                                child: const Text(
                                  'Apply Filters',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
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
              );
            },
          ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _white,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildClusterTypeTabBar(),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                physics: const NeverScrollableScrollPhysics(),
                children: [_buildClustersView(), _buildRoutineClustersView()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Tab Bar: Manual Clusters | Routine Clusters ──────────────────────
  Widget _buildClusterTypeTabBar() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.all(3),
        child: TabBar(
          controller: _tabController,
          indicator: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 6,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          labelColor: _ink,
          unselectedLabelColor: _inkLight,
          labelStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          splashBorderRadius: BorderRadius.circular(10),
          tabs: const [
            Tab(text: 'Manual Clusters'),
            Tab(text: 'Routine Clusters'),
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
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            child: const Icon(Icons.arrow_back_rounded, color: _ink, size: 22),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Manage Clusters',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.4,
              ),
            ),
          ),
          // Create Cluster button — Manual Clusters tab only.
          // Routine Clusters is a display-only tab (no creation from app).
          // A fixed-size slot is always reserved here (even when empty) so
          // the app bar height stays the same across both tabs.
          SizedBox(
            width: 36,
            height: 36,
            child:
                _tabController.index == 0
                    ? GestureDetector(
                      onTap: _openCreateManualClusterDialog,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_accent, _accentDeep],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: _accent.withOpacity(0.28),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: _white,
                          size: 20,
                        ),
                      ),
                    )
                    : null,
          ),
        ],
      ),
    );
  }

  // ── Orders View ──────────────────────────────────────────────────────
  // ── Clusters View ─────────────────────────────────────────────────────
  Widget _buildClustersView() {
    return Column(
      children: [
        _buildClusterFilterBar(),
        Expanded(
          child:
              _isLoading
                  ? _buildShimmer()
                  : _errorMessage.isNotEmpty
                  ? _buildError()
                  : _clusters.isEmpty
                  ? _buildEmpty()
                  : _buildClusterList(),
        ),
      ],
    );
  }

  // ── Cluster Filter Bar ──────────────────────────────────────────────
  Widget _buildClusterFilterBar() {
    final date = _selectedDate ?? DateTime.now();
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap:
                            () => _changeDate(
                              date.subtract(const Duration(days: 1)),
                            ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            Icons.chevron_left_rounded,
                            size: 18,
                            color: _accent,
                          ),
                        ),
                      ),
                      Container(width: 1, height: 20, color: _border),
                      Expanded(
                        child: GestureDetector(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: date,
                              firstDate: DateTime(2024),
                              lastDate: DateTime.now().add(
                                const Duration(days: 60),
                              ),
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
                            if (picked != null) _changeDate(picked);
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 13,
                                color: _accent,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _fmtDisplay(_fmtApi(date)),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                              if (_isToday(date)) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _accentSoft,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'Today',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      color: _accent,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      Container(width: 1, height: 20, color: _border),
                      GestureDetector(
                        onTap:
                            () =>
                                _changeDate(date.add(const Duration(days: 1))),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: _accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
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
              hintText: 'Search cluster name or employee…',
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
                          _loadManualClusters();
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
          if (_currentPage < _totalPages) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: () => _goToPage(_currentPage + 1),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Load more',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _accent,
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 14, color: _accent),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Cluster List ─────────────────────────────────────────────────────
  Widget _buildClusterList() {
    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadManualClusters,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 90),
        itemCount: _clusters.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _clusterCard(_clusters[i]),
      ),
    );
  }

  Widget _clusterCard(ManualCluster cluster) {
    final isProcessing = _processingClusterId == cluster.id;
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
          onTap:
              isProcessing
                  ? null
                  : () async {
                    HapticFeedback.lightImpact();
                    // Tapping the card lets you assign/change the
                    // delivery employee — it no longer opens the
                    // assignment/orders screen.
                    final picked = await _showEmployeePicker(
                      currentEmployeeId: cluster.employeeId,
                    );
                    if (picked != null) await _assignEmployee(cluster, picked);
                  },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _accentSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.alt_route_rounded,
                        size: 16,
                        color: _accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        cluster.manualClusterName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                          letterSpacing: -0.2,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // Info icon — cluster details
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.lightImpact();
                        _showClusterDetailsDialog(cluster);
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: _inkLight,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (cluster.department.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_accent, _accentDeep],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          cluster.department,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: _white,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(height: 1, color: _border),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.event_rounded, size: 13, color: _inkLight),
                    const SizedBox(width: 4),
                    Text(
                      _fmtDisplay(cluster.date),
                      style: const TextStyle(fontSize: 11.5, color: _inkLight),
                    ),
                    const SizedBox(width: 12),
                    const Icon(
                      Icons.receipt_long_rounded,
                      size: 13,
                      color: _inkLight,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${cluster.orderCount} orders',
                      style: const TextStyle(fontSize: 11.5, color: _inkLight),
                    ),
                    const SizedBox(width: 12),
                    const Icon(
                      Icons.inventory_2_outlined,
                      size: 13,
                      color: _inkLight,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${cluster.itemCount} items',
                      style: const TextStyle(fontSize: 11.5, color: _inkLight),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap:
                      isProcessing
                          ? null
                          : () async {
                            HapticFeedback.lightImpact();
                            final picked = await _showEmployeePicker(
                              currentEmployeeId: cluster.employeeId,
                            );
                            if (picked != null)
                              await _assignEmployee(cluster, picked);
                          },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color:
                          cluster.hasEmployee
                              ? const Color(0xFFD1FAE5)
                              : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          cluster.hasEmployee
                              ? Icons.person_rounded
                              : Icons.person_add_alt_1_rounded,
                          size: 15,
                          color: cluster.hasEmployee ? _success : _warning,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            cluster.hasEmployee
                                ? cluster.employeeName
                                : 'Unassigned — tap to assign',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color:
                                  cluster.hasEmployee
                                      ? const Color(0xFF047857)
                                      : const Color(0xFF92400E),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isProcessing)
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _inkLight,
                            ),
                          )
                        else
                          Text(
                            cluster.hasEmployee ? 'Change' : 'Assign',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: cluster.hasEmployee ? _success : _warning,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Cluster Details Dialog ───────────────────────────────────────────
  String _fmtStat(double? v, {String suffix = ''}) {
    if (v == null) return '—';
    final isWhole = v == v.roundToDouble();
    final numStr = isWhole ? v.toInt().toString() : v.toStringAsFixed(1);
    return '$numStr$suffix';
  }

  void _showClusterDetailsDialog(ManualCluster cluster) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder:
          (ctx) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 26,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.18),
                      blurRadius: 28,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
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
                            Icons.alt_route_rounded,
                            size: 18,
                            color: _white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cluster.manualClusterName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                [
                                  cluster.department,
                                  _fmtDisplay(cluster.date),
                                ].where((s) => s.isNotEmpty).join(' · '),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: _inkLight,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: const Padding(
                            padding: EdgeInsets.only(left: 6, top: 2),
                            child: Icon(
                              Icons.close_rounded,
                              color: _inkLight,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color:
                            cluster.hasEmployee
                                ? const Color(0xFFD1FAE5)
                                : const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            cluster.hasEmployee
                                ? Icons.person_rounded
                                : Icons.person_off_rounded,
                            size: 14,
                            color: cluster.hasEmployee ? _success : _warning,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              cluster.hasEmployee
                                  ? cluster.employeeName
                                  : 'Unassigned',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color:
                                    cluster.hasEmployee
                                        ? const Color(0xFF047857)
                                        : const Color(0xFF92400E),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _statTile(
                            icon: Icons.timer_outlined,
                            label: 'TAT',
                            value: _fmtStat(cluster.tat, suffix: ' min'),
                            color: _accent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _statTile(
                            icon: Icons.scale_outlined,
                            label: 'Weight',
                            value: _fmtStat(cluster.weight, suffix: ' kg'),
                            color: _warning,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _statTile(
                            icon: Icons.currency_rupee_rounded,
                            label: 'Value',
                            value:
                                cluster.value == null
                                    ? '—'
                                    : '₹${_fmtStat(cluster.value)}',
                            color: _success,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _statTile(
                            icon: Icons.social_distance_outlined,
                            label: 'Distance',
                            value: _fmtStat(cluster.distance, suffix: ' km'),
                            color: _accentDeep,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _statTile(
                            icon: Icons.groups_outlined,
                            label: 'Customers',
                            value: '${cluster.customerCount}',
                            color: _accent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _statTile(
                            icon: Icons.receipt_long_rounded,
                            label: 'Orders',
                            value: '${cluster.orderCount}',
                            color: _accentDeep,
                          ),
                        ),
                      ],
                    ),
                    if (cluster.createdByName.isNotEmpty ||
                        cluster.updatedAt.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(height: 1, color: _border),
                      const SizedBox(height: 10),
                      if (cluster.createdByName.isNotEmpty)
                        Text(
                          'Created by ${cluster.createdByName}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                          ),
                        ),
                      if (cluster.updatedAt.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Updated ${cluster.updatedAt}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
    );
  }

  Widget _statTile({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: _inkLight,
            ),
          ),
        ],
      ),
    );
  }

  // ── Empty / Error / Shimmer ─────────────────────────────────────────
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
              Icons.alt_route_rounded,
              size: 32,
              color: _accent,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'No manual clusters found',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Create a manual cluster to get started',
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
            onPressed: _loadManualClusters,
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

  // ═══════════════════════════════════════════════════════════════════════
  // ROUTINE CLUSTERS — display-only tab (get_routine_cluster_list)
  // ═══════════════════════════════════════════════════════════════════════
  Widget _buildRoutineClustersView() {
    if (_routineLoading && !_routineLoaded) return _buildRoutineShimmer();
    if (_routineErrorMessage.isNotEmpty) return _buildRoutineError();
    if (_routineClusters.isEmpty && _routineLoaded) return _buildRoutineEmpty();
    if (!_routineLoaded) return _buildRoutineShimmer();

    // Group clusters by department, keeping "Delivery" then "Purchase"
    // first (as returned by count_by_department), then any others.
    final byDept = <String, List<RoutineCluster>>{};
    for (final c in _routineClusters) {
      final dept = c.department.isNotEmpty ? c.department : 'Other';
      byDept.putIfAbsent(dept, () => []).add(c);
    }

    const preferredOrder = ['Delivery', 'Purchase'];
    final deptKeys =
        byDept.keys.toList()..sort((a, b) {
          final ia = preferredOrder.indexOf(a);
          final ib = preferredOrder.indexOf(b);
          if (ia != -1 && ib != -1) return ia.compareTo(ib);
          if (ia != -1) return -1;
          if (ib != -1) return 1;
          return a.compareTo(b);
        });

    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadRoutineClusters,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          for (final dept in deptKeys) ...[
            _buildRoutineSectionHeader(
              dept,
              byDept[dept]!.length,
              _routineCountByDepartment[dept],
            ),
            const SizedBox(height: 8),
            ...byDept[dept]!.map(
              (c) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildRoutineClusterCard(c),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildRoutineSectionHeader(
    String department,
    int shownCount,
    int? apiCount,
  ) {
    final isDelivery = department.toLowerCase() == 'delivery';
    final color = isDelivery ? _accent : _accentDeep;
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(
            isDelivery
                ? Icons.local_shipping_rounded
                : Icons.shopping_bag_rounded,
            size: 15,
            color: color,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            department,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '${apiCount ?? shownCount}',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRoutineClusterCard(RoutineCluster c) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  c.clusterName.isNotEmpty ? c.clusterName : c.clusterId,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color:
                      c.isActive
                          ? _success.withOpacity(0.12)
                          : _inkLighter.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  c.status.isNotEmpty ? c.status : '—',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: c.isActive ? _success : _inkLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(width: double.infinity, height: 1, color: _border),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              _buildRoutineMeta(
                Icons.map_outlined,
                c.zoneName.isNotEmpty ? 'Zone: ${c.zoneName}' : '',
              ),
              _buildRoutineMeta(
                Icons.warehouse_outlined,
                c.dcmName.isNotEmpty ? 'DCM: ${c.dcmName}' : '',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRoutineMeta(IconData icon, String text) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: _inkLight),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            fontSize: 11.5,
            color: _inkLight,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildRoutineEmpty() {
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
              Icons.alt_route_rounded,
              size: 32,
              color: _accent,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'No routine clusters found',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoutineError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, size: 40, color: _danger),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              _routineErrorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _loadRoutineClusters,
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

  Widget _buildRoutineShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 90),
      itemCount: 6,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EMPLOYEE PICKER FIELD
// ─────────────────────────────────────────────────────────────────────────────
class _EmployeePickerField extends StatefulWidget {
  final List<Map<String, dynamic>> employees;
  final bool loading;
  final Map<String, dynamic>? initialEmployee;
  final ValueChanged<Map<String, dynamic>?> onChanged;

  const _EmployeePickerField({
    super.key,
    required this.employees,
    required this.loading,
    required this.initialEmployee,
    required this.onChanged,
  });

  @override
  State<_EmployeePickerField> createState() => _EmployeePickerFieldState();
}

class _EmployeePickerFieldState extends State<_EmployeePickerField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  final LayerLink _layerLink = LayerLink();
  Map<String, dynamic>? _selected;
  OverlayEntry? _overlayEntry;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialEmployee;
    _controller = TextEditingController(
      text: _selected?['employee_name']?.toString() ?? '',
    );
    _focusNode = FocusNode();
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        _showOverlay();
      } else {
        Future.delayed(const Duration(milliseconds: 150), () {
          if (mounted) _removeOverlay();
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant _EmployeePickerField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The dropdown list lives in a separate OverlayEntry, so when the
    // parent's employee list finishes loading (or the list itself changes)
    // we must explicitly tell that overlay to rebuild — otherwise it keeps
    // showing whatever it rendered (e.g. the loading spinner) the moment
    // it was opened.
    if (oldWidget.loading != widget.loading ||
        oldWidget.employees != widget.employees) {
      _overlayEntry?.markNeedsBuild();
    }
  }

  @override
  void dispose() {
    _removeOverlay();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _controller.text.trim().toLowerCase();
    if (q.isEmpty) return widget.employees;
    return widget.employees.where((e) {
      final name = (e['employee_name'] ?? '').toString().toLowerCase();
      final mobile = (e['employee_mobile_number'] ?? '').toString();
      return name.contains(q) || mobile.contains(q);
    }).toList();
  }

  void _select(Map<String, dynamic> e) {
    setState(() {
      _selected = e;
      _controller.text = e['employee_name']?.toString() ?? '';
    });
    _removeOverlay();
    _focusNode.unfocus();
    widget.onChanged(e);
  }

  void _clear() {
    setState(() {
      _selected = null;
      _controller.clear();
    });
    _overlayEntry?.markNeedsBuild();
    widget.onChanged(null);
  }

  // Shows the option list in the app-level Overlay via a
  // CompositedTransformFollower anchored to this field, so opening it
  // never resizes or pushes the surrounding layout (e.g. the dialog card).
  void _showOverlay() {
    _removeOverlay();
    final overlay = Overlay.of(context);
    final box = context.findRenderObject() as RenderBox?;
    final fieldWidth = box?.size.width ?? 260;

    _overlayEntry = OverlayEntry(
      builder: (context) {
        return Positioned(
          width: fieldWidth,
          child: CompositedTransformFollower(
            link: _layerLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomLeft,
            followerAnchor: Alignment.topLeft,
            offset: const Offset(0, 6),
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
                      color: Colors.black.withOpacity(0.12),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: _buildOptionsList(),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_overlayEntry!);
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  Widget _buildOptionsList() {
    if (widget.loading) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: _accent),
          ),
        ),
      );
    }
    final filtered = _filtered;
    if (filtered.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: Text(
          'No employees found',
          style: TextStyle(fontSize: 12.5, color: _inkLight),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      shrinkWrap: true,
      itemCount: filtered.length,
      itemBuilder: (_, i) {
        final e = filtered[i];
        final name = e['employee_name']?.toString() ?? '';
        final active =
            _selected != null &&
            _selected!['employee_id']?.toString() ==
                e['employee_id']?.toString();
        return ListTile(
          dense: true,
          tileColor: active ? _accentSoft : null,
          title: Text(
            name,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          onTap: () => _select(e),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        style: const TextStyle(fontSize: 13, color: _ink),
        onChanged: (_) => _overlayEntry?.markNeedsBuild(),
        decoration: InputDecoration(
          hintText:
              widget.loading
                  ? 'Loading employees…'
                  : 'Search employee by name or mobile…',
          hintStyle: const TextStyle(color: _inkLighter, fontSize: 12.5),
          prefixIcon: Icon(
            Icons.person_outline_rounded,
            size: 16,
            color: _selected != null ? _accent : _inkLight,
          ),
          suffixIcon:
              _selected != null
                  ? GestureDetector(
                    onTap: _clear,
                    child: const Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: _inkLight,
                    ),
                  )
                  : const Icon(Icons.arrow_drop_down_rounded, color: _inkLight),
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
            borderSide: const BorderSide(color: _accent, width: 1.5),
          ),
        ),
      ),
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
              const Spacer(),
              Container(width: double.infinity, height: 1, color: c),
              const SizedBox(height: 10),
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
                height: 32,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
