// lib/screens/operations/manage_trip_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// MANAGE TRIP SCREEN
//
// API used (web PHP endpoint, same acon/vcon/redir contract as the rest of
// the app — ApiService.callApi() injects `redir` + `acon` automatically):
//
//   • get_trip     → paginated trip list (defaults to today when no date
//                     filter is supplied — `filter_applied.defaulted_to_today`)
//   • create_trip  → creates a trip, employee_id is optional at creation time
//   • update_trip  → re-used purely to (re)assign the employee for a trip
//                     (vcon: { trip_id, employee_id })
//   • delivery_employee_list → dropdown source for the employee picker
//     (called directly via ApiService.callApi() with vcon: {}; parses
//     content.employees the same way get_trip parses content.trips_list)
//
// UX, deliberately mirrored from OrderReturnScreen / LiveOrdersListScreen so
// this screen feels native to the rest of the app:
//   • AppBar: back • icon • title • inline "x/y" page indicator + chevrons
//   • Filter bar: prev/today/next date arrows (trip_date) + debounced search
//   • Trip cards: name, date, order/item counts, assigned employee (or an
//     "Unassigned" pill) with a tap target to assign/change the employee
//   • FAB → "Create Trip" bottom sheet (name, date, optional employee)
//   • Assign/change flows through a shared searchable employee-picker sheet
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS (matches OrderReturnScreen / LiveOrdersListScreen)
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
// MODEL
// ─────────────────────────────────────────────────────────────────────────────
class Trip {
  final int id;
  final String tripName;
  final String employeeId;
  final String employeeName;
  final String departmentName;
  final String tripDate;
  final String createdAt;
  final int orderCount;
  final int itemCount;

  const Trip({
    required this.id,
    required this.tripName,
    this.employeeId = '',
    this.employeeName = '',
    this.departmentName = '',
    this.tripDate = '',
    this.createdAt = '',
    this.orderCount = 0,
    this.itemCount = 0,
  });

  bool get hasEmployee => employeeId.isNotEmpty;

  Trip copyWith({String? employeeId, String? employeeName}) => Trip(
    id: id,
    tripName: tripName,
    employeeId: employeeId ?? this.employeeId,
    employeeName: employeeName ?? this.employeeName,
    departmentName: departmentName,
    tripDate: tripDate,
    createdAt: createdAt,
    orderCount: orderCount,
    itemCount: itemCount,
  );

  factory Trip.fromJson(Map<String, dynamic> j) => Trip(
    id: int.tryParse(j['id']?.toString() ?? '') ?? 0,
    tripName: j['trip_name']?.toString() ?? '',
    employeeId:
        (j['employee_id']?.toString().isNotEmpty ?? false)
            ? j['employee_id'].toString()
            : '',
    employeeName:
        (j['employee_name']?.toString().isNotEmpty ?? false)
            ? j['employee_name'].toString()
            : '',
    departmentName: j['department_name']?.toString() ?? '',
    tripDate: j['trip_date']?.toString() ?? '',
    createdAt: j['created_at']?.toString() ?? '',
    orderCount: int.tryParse(j['order_count']?.toString() ?? '') ?? 0,
    itemCount: int.tryParse(j['item_count']?.toString() ?? '') ?? 0,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class ManageTripScreen extends StatefulWidget {
  const ManageTripScreen({super.key});

  @override
  State<ManageTripScreen> createState() => _ManageTripScreenState();
}

class _ManageTripScreenState extends State<ManageTripScreen> {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  // ── State ──────────────────────────────────────────────────────────────
  List<Trip> _trips = [];
  List<Map<String, dynamic>> _employeeList = [];
  bool _employeeListLoading = false;

  bool _isLoading = false;
  String _errorMessage = '';

  DateTime? _selectedDate = DateTime.now();
  String _search = '';

  // ── Filter sheet state (from/to date, employee, trip type) ──────────────
  DateTime? _filterFromDate;
  DateTime? _filterToDate;
  String _filterEmployeeId = '';
  String _filterEmployeeName = '';
  String _filterDepartment = 'All'; // All / Delivery / Purchase

  bool get _hasActiveFilters =>
      _filterFromDate != null ||
      _filterToDate != null ||
      _filterEmployeeId.isNotEmpty ||
      _filterDepartment != 'All';

  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 20;

  // trip.id currently being mutated (create / assign) — blocks double taps
  int? _processingTripId;

  @override
  void initState() {
    super.initState();
    _loadTrips();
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
  // API: get_trip
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _loadTrips() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final useDateRange = _filterFromDate != null && _filterToDate != null;
      final vcon = <String, dynamic>{
        if (_filterDepartment != 'All') 'department_name': _filterDepartment,
        if (useDateRange) ...{
          'from_date': _fmtApi(_filterFromDate!),
          'to_date': _fmtApi(_filterToDate!),
        } else if (_selectedDate != null)
          'trip_date': _fmtApi(_selectedDate!),
        if (_filterEmployeeId.isNotEmpty) 'employee_id': _filterEmployeeId,
        'search': _search,
        'page': _currentPage,
        'per_page': _perPage,
      };

      final res = await _apiService.callApi(
        requestTag: 'get_trip',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          _errorMessage =
              content['message']?.toString() ?? 'Failed to load trips';
          _isLoading = false;
          _trips = [];
        });
        return;
      }

      final rawTrips = content['trips_list'] as List? ?? [];
      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};
      final filterApplied =
          content['filter_applied'] as Map<String, dynamic>? ?? {};

      final trips = <Trip>[];
      for (final item in rawTrips) {
        if (item is Map) {
          trips.add(Trip.fromJson(Map<String, dynamic>.from(item)));
        }
      }

      setState(() {
        _trips = trips;
        _currentPage =
            int.tryParse(pagination['current_page']?.toString() ?? '') ??
            _currentPage;
        _totalPages =
            int.tryParse(pagination['total_pages']?.toString() ?? '') ?? 1;
        _totalRecords =
            int.tryParse(pagination['total_records']?.toString() ?? '') ??
            trips.length;

        // Server defaults to "today" the first time no date is chosen —
        // reflect that back into the date picker so the UI + query line up.
        if (_selectedDate == null &&
            filterApplied['trip_date']?.toString().isNotEmpty == true) {
          _selectedDate = DateTime.tryParse(
            filterApplied['trip_date'].toString(),
          );
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _trips = [];
      });
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: delivery_employee_list (dropdown source)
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
  // API: create_trip
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _createTrip({
    required String tripName,
    required DateTime tripDate,
    required String departmentName,
    String? employeeId,
  }) async {
    setState(() => _processingTripId = -1); // -1 = "creating" sentinel
    try {
      final vcon = <String, dynamic>{
        'trip_name': tripName,
        'department_name': departmentName,
        'trip_date': _fmtApi(tripDate),
        if (employeeId != null && employeeId.isNotEmpty)
          'employee_id': employeeId,
      };

      final res = await _apiService.callApi(
        requestTag: 'create_trip',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        _showSnack(
          content['message']?.toString() ?? 'Failed to create trip',
          success: false,
        );
        return;
      }

      _showSnack('Trip "${content['trip_name'] ?? tripName}" created');
      Navigator.pop(context); // close the create sheet
      setState(() => _currentPage = 1);
      await _loadTrips();
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    } finally {
      if (mounted) setState(() => _processingTripId = null);
    }
  }

  // ═══════════════════════════════════════════════════════════════════════
  // API: update_trip  (assign / change the employee for a trip)
  // ═══════════════════════════════════════════════════════════════════════
  Future<void> _assignEmployee(Trip trip, Map<String, dynamic> employee) async {
    final employeeId = employee['employee_id']?.toString() ?? '';
    setState(() => _processingTripId = trip.id);
    try {
      final res = await _apiService.callApi(
        requestTag: 'update_trip',
        vcon: {'trip_id': trip.id, 'employee_id': employeeId},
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
        final idx = _trips.indexWhere((t) => t.id == trip.id);
        if (idx != -1) {
          _trips[idx] = _trips[idx].copyWith(
            employeeId: updatedId,
            employeeName: updatedName,
          );
        }
      });
      _showSnack('Assigned $updatedName to "${trip.tripName}"');
    } catch (e) {
      if (!mounted) return;
      _showSnack(e.toString().replaceFirst('Exception: ', ''), success: false);
    } finally {
      if (mounted) setState(() => _processingTripId = null);
    }
  }

  // ── Pagination / filter actions ──────────────────────────────────────
  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage || _isLoading) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _currentPage = page);
    _loadTrips();
  }

  void _changeDate(DateTime? d) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedDate = d;
      _filterFromDate = null;
      _filterToDate = null;
      _currentPage = 1;
    });
    _loadTrips();
  }

  void _onSearchChanged(String v) {
    _search = v;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadTrips();
    });
  }

  // ═══════════════════════════════════════════════════════════════════════
  // EMPLOYEE PICKER (shared by Create + Assign flows)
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
  // CREATE TRIP POPUP (small centered dialog, not a bottom sheet)
  // ═══════════════════════════════════════════════════════════════════════
  void _openCreateTripDialog() {
    HapticFeedback.lightImpact();
    final nameController = TextEditingController();
    DateTime tripDate = DateTime.now();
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
                                  'Create Trip',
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

                          // Department: Delivery / Purchase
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

                          // Trip name
                          const Text(
                            'Trip Name',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _inkLight,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: nameController,
                            style: const TextStyle(fontSize: 14, color: _ink),
                            decoration: InputDecoration(
                              hintText: 'e.g. Morning Delivery Round 1',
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
                          const SizedBox(height: 14),

                          // Trip date
                          const Text(
                            'Trip Date',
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
                                initialDate: tripDate,
                                firstDate: DateTime.now().subtract(
                                  const Duration(days: 7),
                                ),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 60),
                                ),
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
                                setModal(() => tripDate = picked);
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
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
                                    size: 16,
                                    color: _accent,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    _fmtDisplay(_fmtApi(tripDate)),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: _ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Employee — dropdown with autocomplete
                          Row(
                            children: const [
                              Text(
                                'Assign Employee',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _inkLight,
                                ),
                              ),
                              SizedBox(width: 6),
                              Text(
                                '(optional)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _inkLighter,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          _employeeAutocompleteField(
                            selectedEmployee: selectedEmployee,
                            onChanged:
                                (e) => setModal(() => selectedEmployee = e),
                          ),
                          const SizedBox(height: 20),

                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed:
                                  submitting
                                      ? null
                                      : () async {
                                        final name = nameController.text.trim();
                                        if (name.isEmpty) {
                                          _showSnack(
                                            'Trip name is required',
                                            success: false,
                                          );
                                          return;
                                        }
                                        setModal(() => submitting = true);
                                        await _createTrip(
                                          tripName: name,
                                          tripDate: tripDate,
                                          departmentName: selectedDepartment,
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
                                        'Create Trip',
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

  // Small pill-style radio option used for the Delivery / Purchase choice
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

  // Employee field: tap-to-open text box with live autocomplete suggestions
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
  // BUILD
  // ═══════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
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
                      : _trips.isEmpty
                      ? _buildEmpty()
                      : _buildList(),
            ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────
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
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    _accent.withOpacity(0.1),
                    _accentDeep.withOpacity(0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: _accent,
                size: 19,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Manage Trips',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
          if (_totalPages > 1) ...[
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_left_rounded,
                size: 24,
                color: _currentPage > 1 ? _accent : _inkLighter,
              ),
              onPressed:
                  _currentPage > 1 && !_isLoading
                      ? () => _goToPage(_currentPage - 1)
                      : null,
            ),
            Text(
              '$_currentPage/$_totalPages',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32),
              icon: Icon(
                Icons.chevron_right_rounded,
                size: 24,
                color: _currentPage < _totalPages ? _accent : _inkLighter,
              ),
              onPressed:
                  _currentPage < _totalPages && !_isLoading
                      ? () => _goToPage(_currentPage + 1)
                      : null,
            ),
            const SizedBox(width: 8),
          ],
          GestureDetector(
            onTap: _openCreateTripDialog,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_accent, _accentDeep],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.add_rounded, color: _white, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // FILTER BOTTOM SHEET — from/to date, employee, trip type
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
                                'Filter Trips',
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

                        // Trip type filter
                        const Text(
                          'Trip Type',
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
                                  _loadTrips();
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

  // ── Filter bar: prev/today/next date + search ────────────────────────
  Widget _buildFilterBar() {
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
              hintText: 'Search trip name or employee…',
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
                          _loadTrips();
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
        ],
      ),
    );
  }

  // ── List ──────────────────────────────────────────────────────────────
  Widget _buildList() {
    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadTrips,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 90),
        itemCount: _trips.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _tripCard(_trips[i]),
      ),
    );
  }

  Widget _tripCard(Trip trip) {
    final isProcessing = _processingTripId == trip.id;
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
                  trip.tripName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.2,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (trip.departmentName.isNotEmpty)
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
                    trip.departmentName,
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
                _fmtDisplay(trip.tripDate),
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
                '${trip.orderCount} orders',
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
                '${trip.itemCount} items',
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
                        currentEmployeeId: trip.employeeId,
                      );
                      if (picked != null) await _assignEmployee(trip, picked);
                    },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color:
                    trip.hasEmployee
                        ? const Color(0xFFD1FAE5)
                        : const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    trip.hasEmployee
                        ? Icons.person_rounded
                        : Icons.person_add_alt_1_rounded,
                    size: 15,
                    color: trip.hasEmployee ? _success : _warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      trip.hasEmployee
                          ? trip.employeeName
                          : 'Unassigned — tap to assign',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color:
                            trip.hasEmployee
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
                      trip.hasEmployee ? 'Change' : 'Assign',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: trip.hasEmployee ? _success : _warning,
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
            'No trips found',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Create a trip to get started',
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
            onPressed: _loadTrips,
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
// EMPLOYEE PICKER FIELD — search box with an inline (non-overlay) dropdown.
// Renders its options directly in the widget tree instead of a positioned
// overlay, so it always shows correctly even inside a scrollable bottom
// sheet where an overlay can end up clipped or positioned off-screen.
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
  Map<String, dynamic>? _selected;
  bool _showOptions = false;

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
        setState(() => _showOptions = true);
      } else {
        // Give an onTap on the options list time to register before hiding.
        Future.delayed(const Duration(milliseconds: 150), () {
          if (mounted) setState(() => _showOptions = false);
        });
      }
    });
  }

  @override
  void dispose() {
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
      _showOptions = false;
    });
    _focusNode.unfocus();
    widget.onChanged(e);
  }

  void _clear() {
    setState(() {
      _selected = null;
      _controller.clear();
    });
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          style: const TextStyle(fontSize: 13, color: _ink),
          onChanged: (_) => setState(() => _showOptions = true),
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
                    : const Icon(
                      Icons.arrow_drop_down_rounded,
                      color: _inkLight,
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
              borderSide: const BorderSide(color: _accent, width: 1.5),
            ),
          ),
        ),
        if (_showOptions) ...[
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child:
                widget.loading
                    ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: Center(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _accent,
                          ),
                        ),
                      ),
                    )
                    : _filtered.isEmpty
                    ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'No employees found',
                        style: TextStyle(fontSize: 12.5, color: _inkLight),
                      ),
                    )
                    : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      shrinkWrap: true,
                      itemCount: _filtered.length,
                      itemBuilder: (_, i) {
                        final e = _filtered[i];
                        final name = e['employee_name']?.toString() ?? '';
                        final designation =
                            e['designation_name']?.toString() ?? '';
                        final mobile =
                            e['employee_mobile_number']?.toString() ?? '';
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
                          subtitle: Text(
                            [
                              designation,
                              mobile,
                            ].where((s) => s.isNotEmpty).join(' · '),
                            style: const TextStyle(
                              fontSize: 11,
                              color: _inkLight,
                            ),
                          ),
                          onTap: () => _select(e),
                        );
                      },
                    ),
          ),
        ],
      ],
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
