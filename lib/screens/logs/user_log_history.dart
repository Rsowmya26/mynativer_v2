// lib/screens/logs/user_log_history.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// MY LOG HISTORY SCREEN — v2
//
// API used:
//   • get_logs → paginated login/activity log list for the current employee
//
// Request shape (per backend contract):
//   {
//     "redir": { "for": "web", "request": "get_logs" },
//     "vcon": {
//       "employee_id": "...", "department": "...", "date": "YYYY-MM-DD",
//       "from_date": "YYYY-MM-DD", "to_date": "YYYY-MM-DD",
//       "page": 1, "limit": 20, "search": "..."
//     },
//     "acon": { ... auth context, attached automatically by ApiService ... }
//   }
//
// Response shape:
//   {
//     "content": {
//       "error": false, "message": "Logs List",
//       "logs": [ { id, log_id, employee_id, employee_name, date,
//                   department, description, created_at, device_id } ],
//       "pagination": { current_page, per_page, total_records,
//                        total_pages, has_next_page, has_previous_page },
//       "filters": { ... }
//     }
//   }
//
// UX (rebuilt to mirror StockEntryScreen's filter pattern):
//   • Slim always-visible search bar + a "tune" filter toggle chip
//     (no preset "Today/Yesterday/…" picker — removed per feedback)
//   • Tapping the filter toggle expands a From Date / To Date row —
//     exactly like Stock Entry's collapsible filter panel — with an
//     active-filter chip + "Clear all"
//   • Each log entry is a full-detail row: Employee Name, Department,
//     Created At, Device ID — ALL shown in full, never truncated with "…"
//   • Inline pagination in the AppBar, matching Stock Entry
//   • Shimmer loading, error + retry, empty state
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

// ─── Design Tokens (aligned with StockEntryScreen) ─────────────────────────
const Color _kBg = Color(0xFFF5F6FA);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kCard = Color(0xFFFFFFFF);
const Color _kBorder = Color(0xFFE8ECF2);
const Color _kInk = Color(0xFF0F1724);
const Color _kSubtext = Color(0xFF7A849A);
const Color _kPrimary = Color(0xFF2563EB);
const Color _kSuccess = Color(0xFF16A34A);
const Color _kDanger = Color(0xFFDC2626);
const Color _kWarning = Color(0xFFD97706);
const Color _kInfo = Color(0xFF0891B2);
const Color _kAccentBg = Color(0xFFEFF6FF);

const double _kRadius = 14.0;
const double _kCardRadius = 16.0;

// ─────────────────────────────────────────────────────────────────────────────
// MODEL
// ─────────────────────────────────────────────────────────────────────────────
class LogItem {
  final int id;
  final String logId;
  final String employeeId;
  final String employeeName;
  final String date;
  final String department;
  final String description;
  final String createdAt;
  final String deviceId;

  const LogItem({
    required this.id,
    required this.logId,
    required this.employeeId,
    required this.employeeName,
    required this.date,
    required this.department,
    required this.description,
    required this.createdAt,
    required this.deviceId,
  });

  IconData get icon {
    final d = description.toLowerCase();
    if (d.contains('logout') || d.contains('log out')) {
      return Icons.logout_rounded;
    }
    if (d.contains('break')) return Icons.free_breakfast_rounded;
    if (d.contains('login') || d.contains('logged in')) {
      return Icons.login_rounded;
    }
    return Icons.radio_button_checked_rounded;
  }

  Color get color {
    final d = description.toLowerCase();
    if (d.contains('logout') || d.contains('log out')) return _kDanger;
    if (d.contains('break')) return _kWarning;
    if (d.contains('login') || d.contains('logged in')) return _kSuccess;
    return _kInfo;
  }

  factory LogItem.fromJson(Map<String, dynamic> j) => LogItem(
    id: _numInt(j['id']),
    logId: _str(j['log_id']),
    employeeId: _str(j['employee_id']),
    employeeName: _str(j['employee_name']),
    date: _str(j['date']),
    department: _str(j['department']),
    description: _str(j['description']),
    createdAt: _str(j['created_at']),
    deviceId: _str(j['device_id']),
  );

  static String _str(dynamic v) => v?.toString() ?? '';
  static int _numInt(dynamic v) => int.tryParse(v?.toString() ?? '') ?? 0;
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class UserLogHistoryScreen extends StatefulWidget {
  const UserLogHistoryScreen({super.key});

  @override
  State<UserLogHistoryScreen> createState() => _UserLogHistoryScreenState();
}

class _UserLogHistoryScreenState extends State<UserLogHistoryScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<LogItem> _logs = [];
  bool _isLoading = false;
  String? _loadError;

  bool _filtersExpanded = false;
  late AnimationController _filterAnim;
  late Animation<double> _filterHeight;

  // Date-range filter (no presets — plain From/To, like Stock Entry's
  // collapsible filter fields).
  DateTime? _fromDate;
  DateTime? _toDate;

  int _currentPage = 1;
  int _totalPages = 1;
  int _totalRecords = 0;
  static const int _perPage = 20;

  String _employeeId = '';
  String _department = '';
  String _search = '';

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

  String _fmtCreatedAt(String createdAt) {
    try {
      final d = DateTime.parse(createdAt);
      final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
      final ampm = d.hour >= 12 ? 'PM' : 'AM';
      final time =
          '${h.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} $ampm';
      return '${_fmtDisplay(d)} · $time';
    } catch (_) {
      return createdAt;
    }
  }

  @override
  void initState() {
    super.initState();
    _filterAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _filterHeight = CurvedAnimation(
      parent: _filterAnim,
      curve: Curves.easeOutCubic,
    );
    _loadSessionData();
  }

  Future<void> _loadSessionData() async {
    final authContext = await _apiService.getAuthContext();
    if (!mounted) return;
    setState(() {
      _employeeId = authContext['employee_id'] ?? '';
      _department = authContext['department'] ?? '';
    });
    _loadLogs();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _filterAnim.dispose();
    super.dispose();
  }

  // ── API Call ─────────────────────────────────────────────────────────────
  Future<void> _loadLogs() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final vcon = <String, dynamic>{
        'employee_id': _employeeId,
        'department': _department,
        if (_fromDate != null && _toDate != null && _fromDate == _toDate)
          'date': _fmtApi(_fromDate!),
        if (_fromDate != null) 'from_date': _fmtApi(_fromDate!),
        if (_toDate != null) 'to_date': _fmtApi(_toDate!),
        'page': _currentPage,
        'limit': _perPage,
        'search': _search,
      };

      final res = await _apiService.callApi(
        requestTag: 'get_logs',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      final content = res['content'] as Map<String, dynamic>? ?? {};

      if (content['error'] == true) {
        setState(() {
          _loadError = content['message']?.toString() ?? 'Failed to load logs';
          _isLoading = false;
          _logs = [];
        });
        return;
      }

      final rawLogs = content['logs'] as List? ?? [];
      final logs =
          rawLogs
              .whereType<Map>()
              .map((e) => LogItem.fromJson(Map<String, dynamic>.from(e)))
              .toList();

      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};

      setState(() {
        _logs = logs;
        _currentPage =
            int.tryParse(pagination['current_page']?.toString() ?? '') ??
            _currentPage;
        _totalPages =
            int.tryParse(pagination['total_pages']?.toString() ?? '') ?? 1;
        _totalRecords =
            int.tryParse(pagination['total_records']?.toString() ?? '') ??
            logs.length;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _logs = [];
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() {
        _search = value.trim();
        _currentPage = 1;
      });
      _loadLogs();
    });
  }

  void _goToPage(int page) {
    if (page < 1 || page > _totalPages || page == _currentPage || _isLoading) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _currentPage = page);
    _loadLogs();
  }

  void _toggleFilters() {
    setState(() => _filtersExpanded = !_filtersExpanded);
    if (_filtersExpanded) {
      _filterAnim.forward();
    } else {
      _filterAnim.reverse();
    }
  }

  Future<void> _pickFromDate() async {
    HapticFeedback.selectionClick();
    final picked = await showDatePicker(
      context: context,
      initialDate: _fromDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder:
          (dctx, child) => Theme(
            data: Theme.of(dctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _kPrimary,
                onPrimary: _kWhite,
                surface: _kWhite,
                onSurface: _kInk,
              ),
            ),
            child: child!,
          ),
    );
    if (picked == null) return;
    setState(() {
      _fromDate = picked;
      if (_toDate != null && _toDate!.isBefore(_fromDate!)) {
        _toDate = _fromDate;
      }
      _currentPage = 1;
    });
    _loadLogs();
  }

  Future<void> _pickToDate() async {
    HapticFeedback.selectionClick();
    final picked = await showDatePicker(
      context: context,
      initialDate: _toDate ?? _fromDate ?? DateTime.now(),
      firstDate: _fromDate ?? DateTime(2020),
      lastDate: DateTime.now(),
      builder:
          (dctx, child) => Theme(
            data: Theme.of(dctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _kPrimary,
                onPrimary: _kWhite,
                surface: _kWhite,
                onSurface: _kInk,
              ),
            ),
            child: child!,
          ),
    );
    if (picked == null) return;
    setState(() {
      _toDate = picked;
      _currentPage = 1;
    });
    _loadLogs();
  }

  void _clearDateFilter() {
    setState(() {
      _fromDate = null;
      _toDate = null;
      _currentPage = 1;
    });
    _loadLogs();
  }

  bool get _hasDateFilter => _fromDate != null || _toDate != null;

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          _buildSearchBar(),
          SizeTransition(
            sizeFactor: _filterHeight,
            axisAlignment: -1,
            child: _buildExpandedFilters(),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  // ── AppBar ───────────────────────────────────────────────────────────────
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
              colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Icon(Icons.history_rounded, size: 17, color: _kWhite),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Log History',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _kInk,
                  letterSpacing: -0.3,
                ),
              ),
              if (!_isLoading && _loadError == null)
                Text(
                  '$_totalRecords record${_totalRecords == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _kSubtext,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
    actions: [
      if (_totalPages > 1) ...[
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_left_rounded,
            size: 28,
            color: _currentPage > 1 ? _kPrimary : _kSubtext,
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
            color: _kInk,
          ),
        ),
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32),
          icon: Icon(
            Icons.chevron_right_rounded,
            size: 28,
            color: _currentPage < _totalPages ? _kPrimary : _kSubtext,
          ),
          onPressed:
              _currentPage < _totalPages && !_isLoading
                  ? () => _goToPage(_currentPage + 1)
                  : null,
        ),
        const SizedBox(width: 4),
      ],
      IconButton(
        icon: Icon(
          Icons.refresh_rounded,
          color: _isLoading ? _kSubtext : _kPrimary,
        ),
        onPressed:
            _isLoading
                ? null
                : () {
                  _currentPage = 1;
                  _loadLogs();
                },
        tooltip: 'Refresh',
      ),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(height: 1, color: _kBorder),
    ),
  );

  // ── Search bar + filter toggle (mirrors StockEntryScreen) ────────────────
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
                hintText: 'Search by employee name…',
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
                            _onSearchChanged('');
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
              onChanged: (v) {
                _onSearchChanged(v);
                setState(() {});
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _toggleFilters,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 42,
            width: 42,
            decoration: BoxDecoration(
              color: _filtersExpanded ? _kPrimary : _kBg,
              borderRadius: BorderRadius.circular(_kRadius),
              border: Border.all(
                color: _filtersExpanded ? _kPrimary : _kBorder,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: _filtersExpanded ? _kWhite : _kSubtext,
                ),
                if (_hasDateFilter)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: _filtersExpanded ? _kWhite : _kDanger,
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

  // ── Expanded filters: From Date / To Date only ───────────────────────────
  Widget _buildExpandedFilters() => Container(
    color: _kWhite,
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 1,
          color: _kBorder,
          margin: const EdgeInsets.only(bottom: 10),
        ),
        Row(
          children: [
            Icon(Icons.event_rounded, size: 13, color: _kSubtext),
            const SizedBox(width: 5),
            const Text(
              'Date Range',
              style: TextStyle(
                fontSize: 11,
                color: _kSubtext,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _dateField(
                label: 'From Date',
                value: _fromDate,
                onTap: _pickFromDate,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _dateField(
                label: 'To Date',
                value: _toDate,
                onTap: _pickToDate,
              ),
            ),
          ],
        ),
        if (_hasDateFilter) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              _ActiveChip(
                label:
                    _fromDate != null && _toDate != null
                        ? '${_fmtDisplay(_fromDate!)} – ${_fmtDisplay(_toDate!)}'
                        : _fromDate != null
                        ? 'From ${_fmtDisplay(_fromDate!)}'
                        : 'Until ${_fmtDisplay(_toDate!)}',
                onRemove: _clearDateFilter,
              ),
              const Spacer(),
              GestureDetector(
                onTap: _clearDateFilter,
                child: const Text(
                  'Clear all',
                  style: TextStyle(
                    fontSize: 12,
                    color: _kPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );

  Widget _dateField({
    required String label,
    required DateTime? value,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: value != null ? _kAccentBg : _kBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: value != null ? _kPrimary.withOpacity(0.4) : _kBorder,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 14,
              color: value != null ? _kPrimary : _kSubtext,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: const TextStyle(fontSize: 9.5, color: _kSubtext),
                  ),
                  Text(
                    value != null ? _fmtDisplay(value) : 'Select',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: value != null ? _kInk : _kSubtext,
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

  // ── Body ─────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: _LoadingPulse());
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _kDanger.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wifi_off_rounded,
                  color: _kDanger,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _kSubtext, fontSize: 13),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _loadLogs,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kPrimary,
                  foregroundColor: _kWhite,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_logs.isEmpty) {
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
                Icons.history_toggle_off_rounded,
                color: _kSubtext,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No logs found',
              style: TextStyle(
                color: _kSubtext,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (_search.isNotEmpty || _hasDateFilter) ...[
              const SizedBox(height: 14),
              GestureDetector(
                onTap: () {
                  _searchCtrl.clear();
                  setState(() {
                    _search = '';
                    _fromDate = null;
                    _toDate = null;
                    _currentPage = 1;
                  });
                  _loadLogs();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _kPrimary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Clear Filters',
                    style: TextStyle(
                      color: _kWhite,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: _kPrimary,
      onRefresh: _loadLogs,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
        itemCount: _logs.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder:
            (_, i) => _LogCard(log: _logs[i], formatCreatedAt: _fmtCreatedAt),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LOG CARD — full detail rows, nothing truncated with "…"
// ─────────────────────────────────────────────────────────────────────────────
class _LogCard extends StatelessWidget {
  final LogItem log;
  final String Function(String) formatCreatedAt;

  const _LogCard({required this.log, required this.formatCreatedAt});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(_kCardRadius),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: icon + Description (headline) + Department (highlight) ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: log.color.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(log.icon, size: 18, color: log.color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      log.description.isNotEmpty
                          ? log.description
                          : 'Activity Log',
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.apartment_rounded,
                          size: 12,
                          color: _kPrimary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            log.department.isNotEmpty ? log.department : '—',
                            softWrap: true,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _kPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          Container(height: 1, color: _kAccentBg),
          const SizedBox(height: 14),

          // ── Body: Employee Name, Date, Device ID ──────────────────────
          _sectionLabel(Icons.person_outline_rounded, 'Employee Name'),
          const SizedBox(height: 3),
          _sectionValue(log.employeeName.isNotEmpty ? log.employeeName : '—'),

          const SizedBox(height: 12),
          _sectionLabel(Icons.calendar_today_rounded, 'Date'),
          const SizedBox(height: 3),
          _sectionValue(
            log.createdAt.isNotEmpty
                ? formatCreatedAt(log.createdAt)
                : (log.date.isNotEmpty ? log.date : '—'),
          ),

          const SizedBox(height: 12),
          _sectionLabel(Icons.devices_other_rounded, 'Device ID'),
          const SizedBox(height: 3),
          _sectionValue(log.deviceId.isNotEmpty ? log.deviceId : '—'),
        ],
      ),
    );
  }

  Widget _sectionLabel(IconData icon, String label) {
    return Row(
      children: [
        Icon(icon, size: 13, color: _kSubtext),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _kSubtext,
          ),
        ),
      ],
    );
  }

  Widget _sectionValue(String value) {
    return Text(
      value,
      softWrap: true,
      style: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: _kInk,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ACTIVE FILTER CHIP
// ─────────────────────────────────────────────────────────────────────────────
class _ActiveChip extends StatelessWidget {
  final String label;
  final VoidCallback onRemove;
  const _ActiveChip({required this.label, required this.onRemove});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
    decoration: BoxDecoration(
      color: _kPrimary.withOpacity(0.1),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _kPrimary.withOpacity(0.3)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: _kPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 4),
        GestureDetector(
          onTap: onRemove,
          child: const Icon(Icons.close_rounded, size: 14, color: _kPrimary),
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// LOADING PULSE
// ─────────────────────────────────────────────────────────────────────────────
class _LoadingPulse extends StatelessWidget {
  const _LoadingPulse();
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const CircularProgressIndicator(color: _kPrimary, strokeWidth: 2.5),
      const SizedBox(height: 14),
      Text('Loading logs…', style: TextStyle(color: _kSubtext, fontSize: 13)),
    ],
  );
}
