// lib/screens/allowance/my_allowance_screen.dart

import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';
import 'add_allowance_screen.dart'; // ← Import the new screen

// ──────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS
// ──────────────────────────────────────────────────────────────────────────────

const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kCard = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF4F46E5);
const Color _kSuccess = Color(0xFF16A34A);
const Color _kDanger = Color(0xFFDC2626);
const Color _kWarning = Color(0xFFD97706);
const Color _kInfo = Color(0xFF2563EB);
const double _kRadius = 14.0;
const double _kCardRadius = 16.0;

// ──────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ──────────────────────────────────────────────────────────────────────────────

const List<String> _kMonthShort = [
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

String formatPrettyDate(String? raw) {
  if (raw == null || raw.isEmpty) return '-';
  try {
    final d = DateTime.parse(raw);
    return '${d.day} ${_kMonthShort[d.month - 1]} ${d.year}';
  } catch (_) {
    return raw;
  }
}

class AllowanceRecord {
  final String id;
  final String date;
  final String? session;
  final String? employeeName;
  final String? dcmType;
  final String? taskName;
  final String? lineName;
  final String? vehicleName;
  final double openingKm;
  final double closingKm;
  final double totalKm;
  final double totalAmount;
  final String? startingTime;
  final String? closingTime;
  final bool isApproved;
  final String? openingKmImage;
  final String? closingKmImage;
  final String? timeInterval;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  AllowanceRecord({
    required this.id,
    required this.date,
    this.session,
    this.employeeName,
    this.dcmType,
    this.taskName,
    this.lineName,
    this.vehicleName,
    this.openingKm = 0,
    this.closingKm = 0,
    this.totalKm = 0,
    this.totalAmount = 0,
    this.startingTime,
    this.closingTime,
    this.isApproved = false,
    this.openingKmImage,
    this.closingKmImage,
    this.timeInterval,
    this.createdAt,
    this.updatedAt,
  });

  factory AllowanceRecord.fromJson(Map<String, dynamic> json) {
    double parseDouble(dynamic v) =>
        double.tryParse(v?.toString() ?? '0') ?? 0.0;
    bool parseBool(dynamic v) => v == true || v == 1 || v == '1';
    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      try {
        return DateTime.parse(v.toString());
      } catch (_) {
        return null;
      }
    }

    return AllowanceRecord(
      id: json['id']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      session: json['session']?.toString(),
      employeeName: json['employee_name']?.toString(),
      dcmType: json['dcm_type']?.toString(),
      taskName: json['task_name']?.toString(),
      lineName: json['line_name']?.toString(),
      vehicleName: json['vehicle_name']?.toString(),
      openingKm: parseDouble(json['opening_km']),
      closingKm: parseDouble(json['closing_km']),
      totalKm: parseDouble(json['total_km']),
      totalAmount: parseDouble(json['total_amount']),
      startingTime: json['starting_time']?.toString(),
      closingTime: json['closing_time']?.toString(),
      isApproved: parseBool(json['is_approved']),
      openingKmImage: json['opening_km_image']?.toString(),
      closingKmImage: json['closing_km_image']?.toString(),
      timeInterval: json['time_interval']?.toString(),
      createdAt: parseDate(json['created_at']),
      updatedAt: parseDate(json['updated_at']),
    );
  }

  String get statusText => isApproved ? 'Approved' : 'Pending';
  Color get statusColor => isApproved ? _kSuccess : _kWarning;
  String get distance => (closingKm - openingKm).toStringAsFixed(2);
  String get formattedDate => formatPrettyDate(date);
}

// ──────────────────────────────────────────────────────────────────────────────
// API SERVICE (Only for fetching records, no create/upload)
// ──────────────────────────────────────────────────────────────────────────────

class AllowanceApiService {
  final ApiService _api = ApiService();

  String getImageUrl(String fileName) {
    return ApiService.allowanceImageProxyUrl(fileName);
  }

  Future<List<AllowanceRecord>> getAllowance({
    String? fromDate,
    String? toDate,
    String? dcmType,
    String? taskName,
    String? session,
    int? approved,
  }) async {
    // Always send the current session's employee_id in vcon.
    final prefs = SharedPreferencesAsync();
    final employeeId = await prefs.getString('employee_id') ?? '';

    final vcon = <String, dynamic>{'employee_id': employeeId};
    if (fromDate != null && fromDate.isNotEmpty) vcon['from_date'] = fromDate;
    if (toDate != null && toDate.isNotEmpty) vcon['to_date'] = toDate;
    if (dcmType != null && dcmType.isNotEmpty) vcon['dcm_type'] = dcmType;
    if (taskName != null && taskName.isNotEmpty) vcon['task_name'] = taskName;
    if (session != null && session.isNotEmpty) vcon['session'] = session;
    if (approved != null) vcon['approved'] = approved;

    final response = await _api.callApi(
      requestTag: 'get_allowance',
      vcon: vcon,
      requireAuth: true,
    );
    final content = response['content'] ?? {};
    final data = content['data'] as List? ?? [];
    return data
        .map((e) => AllowanceRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN
// ──────────────────────────────────────────────────────────────────────────────

class MyAllowanceScreen extends StatefulWidget {
  const MyAllowanceScreen({super.key, required String employeeId});

  @override
  State<MyAllowanceScreen> createState() => _MyAllowanceScreenState();
}

class _MyAllowanceScreenState extends State<MyAllowanceScreen> {
  final AllowanceApiService _api = AllowanceApiService();

  // ── Filter State ──────────────────────────────────────────────────────
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _fromDateCtrl = TextEditingController();
  final TextEditingController _toDateCtrl = TextEditingController();
  String _selectedDcmType = '';
  String _selectedTask = '';
  String _selectedSession = '';
  String _selectedStatus = '';

  // ── Data ──────────────────────────────────────────────────────────────
  List<AllowanceRecord> _records = [];
  bool _loading = false;
  bool _refreshing = false;
  String? _error;

  // ── Employee Profile ────────────────────────────────────────────────
  String _employeeId = '';
  String _employeeName = '';

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    final formatted =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    _fromDateCtrl.text = formatted;
    _toDateCtrl.text = formatted;

    _loadProfile();
    _loadRecords();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _fromDateCtrl.dispose();
    _toDateCtrl.dispose();
    super.dispose();
  }

  // ── Data Loading ──────────────────────────────────────────────────────

  Future<void> _loadProfile() async {
    final prefs = SharedPreferencesAsync();
    _employeeId = await prefs.getString('employee_id') ?? '';
    _employeeName = await prefs.getString('employee_name') ?? '';
  }

  Future<void> _loadRecords() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final records = await _api.getAllowance(
        fromDate: _fromDateCtrl.text,
        toDate: _toDateCtrl.text,
        dcmType: _selectedDcmType.isNotEmpty ? _selectedDcmType : null,
        taskName: _selectedTask.isNotEmpty ? _selectedTask : null,
        session: _selectedSession.isNotEmpty ? _selectedSession : null,
        approved:
        _selectedStatus.isNotEmpty ? int.parse(_selectedStatus) : null,
      );

      final search = _searchCtrl.text.trim().toLowerCase();
      final filtered =
      search.isEmpty
          ? records
          : records
          .where(
            (r) =>
        r.vehicleName?.toLowerCase().contains(search) == true ||
            r.dcmType?.toLowerCase().contains(search) == true ||
            r.taskName?.toLowerCase().contains(search) == true ||
            r.lineName?.toLowerCase().contains(search) == true ||
            r.vehicleName?.toLowerCase().contains(search) == true,
      )
          .toList();

      if (mounted) {
        setState(() {
          _records = filtered;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    await _loadRecords();
    if (mounted) setState(() => _refreshing = false);
  }

  // ── Filter Helpers ────────────────────────────────────────────────────

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return _FilterSheet(
              selectedDcmType: _selectedDcmType,
              selectedTask: _selectedTask,
              selectedSession: _selectedSession,
              selectedStatus: _selectedStatus,
              onChanged: (dcmType, task, session, status) {
                setSheetState(() {
                  _selectedDcmType = dcmType;
                  _selectedTask = task;
                  _selectedSession = session;
                  _selectedStatus = status;
                });
              },
              onApply: () {
                Navigator.pop(context);
                _applyFilters();
              },
              onReset: () {
                setSheetState(() {
                  _selectedDcmType = '';
                  _selectedTask = '';
                  _selectedSession = '';
                  _selectedStatus = '';
                });
              },
            );
          },
        );
      },
    ).then((_) => setState(() {}));
  }

  void _applyFilters() {
    setState(() {});
    _loadRecords();
  }

  void _resetFilters() {
    final today = DateTime.now();
    final formatted =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    setState(() {
      _fromDateCtrl.text = formatted;
      _toDateCtrl.text = formatted;
      _selectedDcmType = '';
      _selectedTask = '';
      _selectedSession = '';
      _selectedStatus = '';
      _searchCtrl.clear();
    });
    _loadRecords();
  }

  bool get _hasActiveFilters =>
      _selectedDcmType.isNotEmpty ||
          _selectedTask.isNotEmpty ||
          _selectedSession.isNotEmpty ||
          _selectedStatus.isNotEmpty;

  // ── Add Allowance ─────────────────────────────────────────────────────

  void _openAddScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddAllowanceScreen(
          employeeId: _employeeId,
          employeeName: _employeeName,
          onSaved: _refresh,
        ),
      ),
    );
  }

  // ── View Details ──────────────────────────────────────────────────────

  void _viewDetails(AllowanceRecord record, int serial) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (context) =>
          _AllowanceDetailSheet(record: record, api: _api, serial: serial),
    );
  }

  // ── BUILD ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildDateRangeBar(),
          _buildSearchBar(),
          _buildSummaryBar(),
          Expanded(child: _buildBody()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddScreen, // ← Now opens the full screen
        backgroundColor: _kPrimary,
        child: const Icon(Icons.add, color: _kWhite),
      ),
    );
  }

  // ── AppBar ────────────────────────────────────────────────────────────

  AppBar _buildAppBar() => AppBar(
    backgroundColor: _kWhite,
    elevation: 0,
    scrolledUnderElevation: 1,
    shadowColor: _kBorder,
    surfaceTintColor: Colors.transparent,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded, color: _kInk),
      onPressed: () => Navigator.pop(context),
    ),
    title: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF4F46E5), Color(0xFF4338CA)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(
            Icons.attach_money_rounded,
            size: 17,
            color: _kWhite,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'My Allowance',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _kInk,
            letterSpacing: -0.3,
          ),
        ),
      ],
    ),
    actions: [
      IconButton(
        icon: Icon(
          Icons.refresh_rounded,
          color: _loading ? _kSubtext : _kPrimary,
        ),
        onPressed: _loading ? null : _refresh,
        tooltip: 'Refresh',
      ),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Date Range Bar ───────────────────────────────────────────────────

  Widget _buildDateRangeBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
    child: Row(
      children: [
        Expanded(child: _buildDateField(_fromDateCtrl)),
        const SizedBox(width: 8),
        Expanded(child: _buildDateField(_toDateCtrl)),
      ],
    ),
  );

  // ── Search Bar ────────────────────────────────────────────────────────

  Widget _buildSearchBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 42,
            child: TextField(
              controller: _searchCtrl,
              style: const TextStyle(fontSize: 14, color: _kInk),
              decoration: InputDecoration(
                hintText: 'Search by vehicle, task, type…',
                hintStyle: const TextStyle(fontSize: 13, color: _kSubtext),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: _kSubtext,
                ),
                suffixIcon:
                _searchCtrl.text.isNotEmpty
                    ? IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: _kSubtext,
                  ),
                  onPressed: () {
                    _searchCtrl.clear();
                    _loadRecords();
                    setState(() {});
                  },
                )
                    : null,
                filled: true,
                fillColor: _kBg,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(_kRadius),
                  borderSide: const BorderSide(color: _kPrimary, width: 1.5),
                ),
              ),
              onSubmitted: (_) => _loadRecords(),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _openFilterSheet,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 42,
            width: 42,
            decoration: BoxDecoration(
              color: _hasActiveFilters ? _kPrimary : _kBg,
              borderRadius: BorderRadius.circular(_kRadius),
              border: Border.all(
                color: _hasActiveFilters ? _kPrimary : _kBorder,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: _hasActiveFilters ? _kWhite : _kSubtext,
                ),
                if (_selectedDcmType.isNotEmpty ||
                    _selectedTask.isNotEmpty ||
                    _selectedSession.isNotEmpty ||
                    _selectedStatus.isNotEmpty)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: _kDanger,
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
  );

  // ── Date Field ──────────────────────────────────────────────────────

  bool _canShiftDate(TextEditingController ctrl, int days) {
    DateTime base;
    try {
      base = DateTime.parse(ctrl.text);
    } catch (_) {
      base = DateTime.now();
    }
    final shifted = base.add(Duration(days: days));
    final first = DateTime(2020);
    final now = DateTime.now();
    final last = DateTime(now.year, now.month, now.day);
    final shiftedDay = DateTime(shifted.year, shifted.month, shifted.day);
    return !shiftedDay.isBefore(first) && !shiftedDay.isAfter(last);
  }

  void _shiftDate(TextEditingController ctrl, int days) {
    if (!_canShiftDate(ctrl, days)) return;
    DateTime base;
    try {
      base = DateTime.parse(ctrl.text);
    } catch (_) {
      base = DateTime.now();
    }
    final shifted = base.add(Duration(days: days));
    final formatted =
        '${shifted.year}-${shifted.month.toString().padLeft(2, '0')}-${shifted.day.toString().padLeft(2, '0')}';
    ctrl.text = formatted;
    _applyFilters();
  }

  Widget _buildDateField(TextEditingController ctrl) {
    final canPrev = _canShiftDate(ctrl, -1);
    final canNext = _canShiftDate(ctrl, 1);
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(_kRadius),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32),
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 22,
              color: canPrev ? _kPrimary : _kSubtext,
            ),
            onPressed: canPrev ? () => _shiftDate(ctrl, -1) : null,
          ),
          Expanded(
            child: GestureDetector(
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (date != null) {
                  final formatted =
                      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                  ctrl.text = formatted;
                  _applyFilters();
                }
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 14,
                    color: _kPrimary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      formatPrettyDate(ctrl.text),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _kInk,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32),
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: canNext ? _kPrimary : _kSubtext,
            ),
            onPressed: canNext ? () => _shiftDate(ctrl, 1) : null,
          ),
        ],
      ),
    );
  }

  // ── Summary Bar ──────────────────────────────────────────────────────

  Widget _buildSummaryBar() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          _SummaryTile('Total', _records.length, _kPrimary),
          _divider(),
          _SummaryTile(
            'Approved',
            _records.where((r) => r.isApproved).length,
            _kSuccess,
          ),
          _divider(),
          _SummaryTile(
            'Pending',
            _records.where((r) => !r.isApproved).length,
            _kWarning,
          ),
        ],
      ),
    ),
  );

  Widget _divider() => Container(width: 1, height: 28, color: _kBorder);

  // ── Body ─────────────────────────────────────────────────────────────

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: _kDanger),
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: _kSubtext)),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadRecords,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kPrimary,
                foregroundColor: _kWhite,
              ),
            ),
          ],
        ),
      );
    }
    if (_records.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _kBorder,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.inbox_rounded,
                color: _kSubtext,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No allowance records found',
              style: TextStyle(color: _kSubtext, fontSize: 14),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _openAddScreen,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add Allowance'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kPrimary,
                foregroundColor: _kWhite,
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 100),
        itemCount: _records.length,
        itemBuilder:
            (_, i) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _AllowanceCard(
            record: _records[i],
            serial: i + 1,
            onTap: () => _viewDetails(_records[i], i + 1),
          ),
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// FILTER BOTTOM SHEET
// ──────────────────────────────────────────────────────────────────────────────

class _FilterSheet extends StatelessWidget {
  final String selectedDcmType;
  final String selectedTask;
  final String selectedSession;
  final String selectedStatus;
  final void Function(
      String dcmType,
      String task,
      String session,
      String status,
      )
  onChanged;
  final VoidCallback onApply;
  final VoidCallback onReset;

  const _FilterSheet({
    required this.selectedDcmType,
    required this.selectedTask,
    required this.selectedSession,
    required this.selectedStatus,
    required this.onChanged,
    required this.onApply,
    required this.onReset,
  });

  static const Map<String, String> _dcmTypes = {
    '': 'All',
    'Milk': 'Milk',
    'Non-Milk': 'Non-Milk',
    'Others': 'Others',
  };
  static const Map<String, String> _tasks = {
    '': 'All',
    'Purchase': 'Purchase',
    'Delivery': 'Delivery',
    'Others': 'Others',
  };
  static const Map<String, String> _sessions = {
    '': 'All',
    'AM': 'AM',
    'PM': 'PM',
  };
  static const Map<String, String> _statuses = {
    '': 'All',
    '1': 'Approved',
    '0': 'Pending',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(24),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: _kBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _kPrimary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: _kPrimary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Filter Records',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onReset,
                    icon: const Icon(Icons.undo_rounded, size: 15),
                    label: const Text('Reset'),
                    style: TextButton.styleFrom(foregroundColor: _kSubtext),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _radioGroup(
                      'DCM Type',
                      Icons.category_rounded,
                      _dcmTypes,
                      selectedDcmType,
                          (v) => onChanged(
                        v,
                        selectedTask,
                        selectedSession,
                        selectedStatus,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _radioGroup(
                      'Task',
                      Icons.assignment_rounded,
                      _tasks,
                      selectedTask,
                          (v) => onChanged(
                        selectedDcmType,
                        v,
                        selectedSession,
                        selectedStatus,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _radioGroup(
                      'Session',
                      Icons.schedule_rounded,
                      _sessions,
                      selectedSession,
                          (v) => onChanged(
                        selectedDcmType,
                        selectedTask,
                        v,
                        selectedStatus,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _radioGroup(
                      'Status',
                      Icons.verified_rounded,
                      _statuses,
                      selectedStatus,
                          (v) => onChanged(
                        selectedDcmType,
                        selectedTask,
                        selectedSession,
                        v,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: onApply,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text(
                    'Apply Filters',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimary,
                    foregroundColor: _kWhite,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _radioGroup(
      String title,
      IconData icon,
      Map<String, String> options,
      String selected,
      ValueChanged<String> onSelect,
      ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: _kSubtext),
            const SizedBox(width: 6),
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 4,
          runSpacing: 0,
          crossAxisAlignment: WrapCrossAlignment.center,
          children:
          options.entries.map((entry) {
            final isSelected = selected == entry.key;
            return InkWell(
              onTap: () => onSelect(entry.key),
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 2,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Radio<String>(
                      value: entry.key,
                      groupValue: selected,
                      activeColor: _kPrimary,
                      materialTapTargetSize:
                      MaterialTapTargetSize.shrinkWrap,
                      visualDensity: const VisualDensity(
                        horizontal: -4,
                        vertical: -4,
                      ),
                      onChanged: (v) => onSelect(v ?? ''),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      entry.value,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? _kPrimary : _kInk,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// ALLOWANCE CARD
// ──────────────────────────────────────────────────────────────────────────────

class _AllowanceCard extends StatelessWidget {
  final AllowanceRecord record;
  final int serial;
  final VoidCallback onTap;

  const _AllowanceCard({
    required this.record,
    required this.serial,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(_kCardRadius),
          border: Border.all(
            color: record.isApproved ? _kSuccess.withOpacity(0.28) : _kBorder,
            width: record.isApproved ? 1.4 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.045),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF4F46E5), Color(0xFF4338CA)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$serial',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _kWhite,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.employeeName ?? 'N/A',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _kInk,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${record.dcmType ?? 'N/A'} • ${record.taskName ?? 'N/A'}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: _kSubtext,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: record.statusColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: record.statusColor.withOpacity(0.35),
                      ),
                    ),
                    child: Text(
                      record.statusText,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: record.statusColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.alt_route_rounded,
                    size: 13,
                    color: _kSubtext.withOpacity(0.8),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      record.lineName ?? '-',
                      style: const TextStyle(
                        fontSize: 12,
                        color: _kSubtext,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 12,
                    color: _kSubtext.withOpacity(0.8),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    record.formattedDate,
                    style: const TextStyle(
                      fontSize: 12,
                      color: _kSubtext,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              decoration: BoxDecoration(
                color: _kBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  _statChip(
                    Icons.trip_origin_rounded,
                    'Starting KM',
                    record.openingKm.toStringAsFixed(0),
                  ),
                  _statDivider(),
                  _statChip(
                    Icons.flag_rounded,
                    'Closing KM',
                    record.closingKm.toStringAsFixed(0),
                  ),
                  _statDivider(),
                  _statChip(
                    Icons.access_time_rounded,
                    'Start',
                    record.startingTime?.substring(
                      0,
                      record.startingTime!.length >= 5 ? 5 : null,
                    ) ??
                        '-',
                  ),
                  _statDivider(),
                  _statChip(
                    Icons.access_time_filled_rounded,
                    'End',
                    record.closingTime?.substring(
                      0,
                      record.closingTime!.length >= 5 ? 5 : null,
                    ) ??
                        '-',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statDivider() => Container(width: 1, height: 30, color: _kBorder);

  Widget _statChip(IconData icon, String label, String value) => Expanded(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: _kPrimary),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12.5,
            color: _kInk,
            fontWeight: FontWeight.w700,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: _kSubtext,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}

// ──────────────────────────────────────────────────────────────────────────────
// ALLOWANCE DETAIL SHEET
// ──────────────────────────────────────────────────────────────────────────────

class _AllowanceDetailSheet extends StatelessWidget {
  final AllowanceRecord record;
  final AllowanceApiService api;
  final int serial;

  const _AllowanceDetailSheet({
    required this.record,
    required this.api,
    required this.serial,
  });

  @override
  Widget build(BuildContext context) {
    final maxSheetHeight = MediaQuery.of(context).size.height * 0.75;

    return Container(
      margin: const EdgeInsets.all(12),
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(24),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _kBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF4F46E5), Color(0xFF4338CA)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$serial',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _kWhite,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.employeeName ?? 'N/A',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _kInk,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatPrettyDate(record.date),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _kSubtext,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: record.statusColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: record.statusColor.withOpacity(0.35),
                      ),
                    ),
                    child: Text(
                      record.statusText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: record.statusColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 4,
                ),
                decoration: BoxDecoration(
                  color: _kBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _kBorder),
                ),
                child: Row(
                  children: [
                    _highlightTile(
                      Icons.route_rounded,
                      'Distance',
                      '${record.distance} km',
                      _kPrimary,
                    ),
                    _highlightDivider(),
                    _highlightTile(
                      Icons.currency_rupee_rounded,
                      'Amount',
                      '₹${record.totalAmount.toStringAsFixed(2)}',
                      _kSuccess,
                    ),
                    _highlightDivider(),
                    _highlightTile(
                      Icons.schedule_rounded,
                      'Session',
                      record.session ?? '-',
                      _kInfo,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'General',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _kInk,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    _infoRow('DCM Type', record.dcmType ?? '-'),
                    _infoRow('Task Name', record.taskName ?? '-'),
                    _infoRow('Line Name', record.lineName ?? '-'),
                    _infoRow('Vehicle', record.vehicleName ?? '-'),
                    _infoRow('Starting KM', record.openingKm.toString()),
                    _infoRow('Closing KM', record.closingKm.toString()),
                    _infoRow('Start Time', record.startingTime ?? '-'),
                    _infoRow(
                      'End Time',
                      record.closingTime ?? '-',
                      isLast: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Images',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _kInk,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildImageTile(
                      context,
                      'Opening',
                      record.openingKmImage,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildImageTile(
                      context,
                      'Closing',
                      record.closingKmImage,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kBg,
                    foregroundColor: _kSubtext,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Close',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool isLast = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration:
      isLast
          ? null
          : const BoxDecoration(
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: _kSubtext,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 5,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13.5,
                color: _kInk,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _highlightTile(
      IconData icon,
      String label,
      String value,
      Color color,
      ) => Expanded(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: color,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: _kSubtext,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  Widget _highlightDivider() =>
      Container(width: 1, height: 34, color: _kBorder);

  Widget _buildImageTile(
      BuildContext context,
      String label,
      String? imageName,
      ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12, color: _kSubtext)),
      const SizedBox(height: 4),
      GestureDetector(
        onTap:
        imageName != null
            ? () {
          showDialog(
            context: context,
            builder:
                (_) => Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(
                  api.getImageUrl(imageName),
                  fit: BoxFit.contain,
                  errorBuilder:
                      (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(32),
                    child: Icon(
                      Icons.broken_image,
                      size: 48,
                      color: _kSubtext,
                    ),
                  ),
                ),
              ),
            ),
          );
        }
            : null,
        child: Container(
          height: 120,
          width: double.infinity,
          decoration: BoxDecoration(
            color: _kBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _kBorder),
          ),
          child:
          imageName != null
              ? ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(
              api.getImageUrl(imageName),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _emptyImage(),
            ),
          )
              : _emptyImage(),
        ),
      ),
    ],
  );

  Widget _emptyImage() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.image_outlined, size: 32, color: _kSubtext.withOpacity(0.4)),
        const SizedBox(height: 4),
        Text(
          'No image',
          style: TextStyle(fontSize: 11, color: _kSubtext.withOpacity(0.6)),
        ),
      ],
    ),
  );
}

// ──────────────────────────────────────────────────────────────────────────────
// SUMMARY TILE
// ──────────────────────────────────────────────────────────────────────────────

class _SummaryTile extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _SummaryTile(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}