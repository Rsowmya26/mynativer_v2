// lib/screens/projection/projection_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart'; // Add this
import '../../services/api_service.dart';
import 'CommercialScreen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// SLOT MODEL (mirrors PackingScreen.dart) — powers the slot dropdown, loaded
// via the `get_slots` API, replacing the old AM/PM session toggle.
// ─────────────────────────────────────────────────────────────────────────────
class Slot {
  final String id;
  final String slotId;
  final String slotName;
  final String startTime;
  final String endTime;
  final String startTimeFormatted;
  final String endTimeFormatted;

  const Slot({
    required this.id,
    required this.slotId,
    required this.slotName,
    required this.startTime,
    required this.endTime,
    required this.startTimeFormatted,
    required this.endTimeFormatted,
  });

  factory Slot.fromJson(Map<String, dynamic> j) {
    return Slot(
      id: j['id']?.toString() ?? '',
      slotId: j['slot_id']?.toString() ?? '',
      slotName: j['slot_name']?.toString() ?? '',
      startTime: j['start_time']?.toString() ?? '',
      endTime: j['end_time']?.toString() ?? '',
      startTimeFormatted: j['start_time_formatted']?.toString() ?? '',
      endTimeFormatted: j['end_time_formatted']?.toString() ?? '',
    );
  }

  /// Minutes-since-midnight for [startTime] (HH:MM:SS), used to figure out
  /// which slot the current time falls into.
  int get startMinutes => _hmsToMinutes(startTime);
  int get endMinutes => _hmsToMinutes(endTime);

  static int _hmsToMinutes(String hms) {
    final parts = hms.split(':');
    if (parts.length < 2) return 0;
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    return h * 60 + m;
  }
}

class ProjectionScreen extends StatefulWidget {
  final Map<String, dynamic> employee;

  const ProjectionScreen({super.key, required this.employee});

  @override
  State<ProjectionScreen> createState() => _ProjectionScreenState();
}

// ─────────────────────────────────────────────────────────────────────────────
// PER-CLUSTER-TAB STATE — "Routine Cluster" and "Manual Cluster" each keep
// their own date, slot, projection list (grouped by user) and search query,
// completely independent of one another. Nothing is shared across the two
// tabs except the raw list of available slots (fetched once) and the
// employee/session info.
// ─────────────────────────────────────────────────────────────────────────────
class _ClusterData {
  DateTime selectedDate = DateTime.now();
  String selectedSlotId = ''; // '' = All Slots
  bool slotsInitialized = false;

  List<_UserGroup> fullProjectionList = [];
  List<_UserGroup> filteredProjectionList = [];
  ProjectionSummary summary = const ProjectionSummary.empty();
  bool isLoading = true;
  bool hasLoadedOnce =
      false; // set true once a load finishes (success or error)
  String errorMessage = '';

  String searchQuery = '';

  // Which status tab is active: 'all' | 'delivered' | 'not_delivered' |
  // 'not_billed' | 'billed'. Drives the `delivered` / `projection_status`
  // filters sent to `get_projection_order`. Independent per cluster tab,
  // like everything else in this struct.
  String selectedStatusFilter = 'all';
}

// ─────────────────────────────────────────────────────────────────────────────
// GROUPED PROJECTION MODELS — mirror the `projection_by_user` response shape:
// one entry per customer, each holding that customer's individual orders.
// ─────────────────────────────────────────────────────────────────────────────
class _UserGroup {
  final String userId;
  final String username;
  final String lastName;
  final int ordersCount;
  final List<Map<String, dynamic>> orders;

  const _UserGroup({
    required this.userId,
    required this.username,
    required this.lastName,
    required this.ordersCount,
    required this.orders,
  });

  factory _UserGroup.fromJson(Map<String, dynamic> j) {
    final rawOrders = j['orders'];
    final orders =
        rawOrders is List
            ? List<Map<String, dynamic>>.from(rawOrders.whereType<Map>())
            : <Map<String, dynamic>>[];
    return _UserGroup(
      userId: j['user_id']?.toString() ?? '',
      username: j['username']?.toString() ?? '',
      lastName: j['last_name']?.toString() ?? '',
      ordersCount:
          int.tryParse(j['orders_count']?.toString() ?? '') ?? orders.length,
      orders: orders,
    );
  }
}

class ProjectionSummary {
  final int totalOrders;
  final double totalPaymentReceived;
  final double totalPaymentApproved;
  final int totalDelivered;
  final int totalNotDelivered;
  final int totalProjectionCompleted;
  final int totalNotBilled;

  const ProjectionSummary({
    required this.totalOrders,
    required this.totalPaymentReceived,
    required this.totalPaymentApproved,
    this.totalDelivered = 0,
    this.totalNotDelivered = 0,
    this.totalProjectionCompleted = 0,
    this.totalNotBilled = 0,
  });

  const ProjectionSummary.empty()
    : totalOrders = 0,
      totalPaymentReceived = 0,
      totalPaymentApproved = 0,
      totalDelivered = 0,
      totalNotDelivered = 0,
      totalProjectionCompleted = 0,
      totalNotBilled = 0;

  factory ProjectionSummary.fromJson(Map<String, dynamic> j) {
    return ProjectionSummary(
      totalOrders: int.tryParse(j['total_orders']?.toString() ?? '') ?? 0,
      totalPaymentReceived:
          double.tryParse(j['total_payment_received']?.toString() ?? '') ?? 0,
      totalPaymentApproved:
          double.tryParse(j['total_payment_approved']?.toString() ?? '') ?? 0,
      totalDelivered: int.tryParse(j['total_delivered']?.toString() ?? '') ?? 0,
      totalNotDelivered:
          int.tryParse(j['total_not_delivered']?.toString() ?? '') ?? 0,
      totalProjectionCompleted:
          int.tryParse(j['total_projection_completed']?.toString() ?? '') ?? 0,
      totalNotBilled:
          int.tryParse(j['total_not_billed']?.toString() ?? '') ?? 0,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PROJECTION STATUS TABS — mirrors the `_StatusTab` pattern used on the Order
// Return screen: the same rectangular counters double as the server-side
// filters sent back to `get_projection_order` as `delivered` /
// `projection_status`.
//
//   All               → delivered: ''      , projection_status: ''
//   Delivered         → delivered: 'true'  , projection_status: ''
//   Not Delivered     → delivered: 'false' , projection_status: ''
//   Not Billed        → delivered: 'true'  , projection_status: 'open'
//   Billed            → delivered: ''      , projection_status: 'close'
// ─────────────────────────────────────────────────────────────────────────────
class _ProjectionStatusTab {
  final String key;
  final String label;
  final IconData icon;
  final Color color;
  final String delivered;
  final String projectionStatus;
  final int Function(ProjectionSummary) count;

  const _ProjectionStatusTab(
    this.key,
    this.label,
    this.icon,
    this.color,
    this.delivered,
    this.projectionStatus,
    this.count,
  );
}

int _countAll(ProjectionSummary s) => s.totalOrders;
int _countDelivered(ProjectionSummary s) => s.totalDelivered;
int _countNotDelivered(ProjectionSummary s) => s.totalNotDelivered;
int _countNotBilled(ProjectionSummary s) => s.totalNotBilled;
int _countBilled(ProjectionSummary s) => s.totalProjectionCompleted;

const List<_ProjectionStatusTab> _kProjectionStatusTabs = [
  _ProjectionStatusTab(
    'all',
    'All',
    Icons.grid_view_rounded,
    Color(0xFF3B6FFF),
    '',
    '',
    _countAll,
  ),
  _ProjectionStatusTab(
    'delivered',
    'Delivered',
    Icons.check_circle_rounded,
    Color(0xFF10B981),
    'true',
    '',
    _countDelivered,
  ),
  _ProjectionStatusTab(
    'not_delivered',
    'Not Delivered',
    Icons.local_shipping_rounded,
    Color(0xFFF59E0B),
    'false',
    '',
    _countNotDelivered,
  ),
  _ProjectionStatusTab(
    'not_billed',
    'Not Billed',
    Icons.receipt_long_rounded,
    Color(0xFF14B8A6),
    'true',
    'open',
    _countNotBilled,
  ),
  _ProjectionStatusTab(
    'billed',
    'Billed',
    Icons.task_alt_rounded,
    Color(0xFF6366F1),
    '',
    'close',
    _countBilled,
  ),
];

class _ProjectionScreenState extends State<ProjectionScreen>
    with TickerProviderStateMixin {
  final ApiService _apiService = ApiService();
  final SharedPreferencesAsync _prefs = SharedPreferencesAsync(); // Add this

  // Add these local employee data variables
  String _employeeId = '';
  String _employeeName = '';
  String _sessionId = '';

  // Whether the "Complete Projection" call (shown only on the Not Billed
  // tab) is in flight.
  bool _isCompletingProjection = false;

  // Slot state (replaces the old AM/PM session toggle). The list of
  // available slots is shared; which slot is *selected* is per-cluster-tab.
  List<Slot> _slots = [];
  bool _slotsLoading = false;

  // ── Cluster tabs: "Routine Cluster" / "Manual Cluster" ─────────────────
  // Sent as `type` in get_projection_order / complete_projection. Each tab
  // owns a completely separate _ClusterData (own date filter, slot filter,
  // grouped list & search) so switching tabs never mixes data.
  static const List<String> _clusterTypes = [
    'Routine Cluster',
    'Manual Cluster',
  ];
  late final TabController _clusterTabController;
  late final List<_ClusterData> _clusterData = List.generate(
    _clusterTypes.length,
    (_) => _ClusterData(),
  );

  /// The data belonging to whichever cluster tab is currently on screen.
  _ClusterData get _current => _clusterData[_clusterTabController.index];
  String get _currentClusterType => _clusterTypes[_clusterTabController.index];

  final TextEditingController _searchController = TextEditingController();

  // Colors
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _sampleCardBg = Color(0xFFFFF8E7);
  static const Color _cowMilkBg = Color(0xFFE8F5E9);
  static const Color _buffaloMilkBg = Color(0xFFFFF3E0);

  // ── Proxies onto the *currently active* cluster's data ─────────────────
  // These keep the rest of the widget code (date selector, slot dropdown,
  // list rendering, etc.) exactly as before — they just now read/write
  // whichever cluster tab is on screen instead of one shared set of fields.
  DateTime get _selectedDate => _current.selectedDate;
  set _selectedDate(DateTime v) => _current.selectedDate = v;

  String get _selectedSlotId => _current.selectedSlotId;
  set _selectedSlotId(String v) => _current.selectedSlotId = v;

  List<_UserGroup> get _fullProjectionList => _current.fullProjectionList;
  List<_UserGroup> get _filteredProjectionList =>
      _current.filteredProjectionList;
  ProjectionSummary get _summary => _current.summary;

  bool get _isLoading => _current.isLoading;
  String get _errorMessage => _current.errorMessage;

  String get _searchQuery => _current.searchQuery;
  set _searchQuery(String v) => _current.searchQuery = v;

  String get _selectedStatusFilter => _current.selectedStatusFilter;
  set _selectedStatusFilter(String v) => _current.selectedStatusFilter = v;

  _ProjectionStatusTab get _activeStatusTab =>
      _kProjectionStatusTabs.firstWhere(
        (t) => t.key == _selectedStatusFilter,
        orElse: () => _kProjectionStatusTabs.first,
      );

  String get _selectedSlotName {
    final slotId = _current.selectedSlotId;
    if (slotId.isEmpty) return '';
    final match = _slots.where((s) => s.slotId == slotId);
    return match.isNotEmpty ? match.first.slotName : '';
  }

  String get _formattedDate =>
      '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';

  String get _displayDate {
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
    return '${_selectedDate.day} ${months[_selectedDate.month - 1]} ${_selectedDate.year}';
  }

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  @override
  void initState() {
    super.initState();

    _clusterTabController = TabController(
      length: _clusterTypes.length,
      vsync: this,
    );
    _clusterTabController.addListener(() {
      if (_clusterTabController.indexIsChanging) {
        _onClusterTabChanged();
      }
    });

    _loadEmployeeData();
    _loadSlots();
  }

  @override
  void dispose() {
    _clusterTabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Fired when the user switches between the "Routine Cluster" and "Manual
  /// Cluster" tabs. Each tab keeps its own date/slot/search state, so all
  /// this needs to do is reset the search UI and load this cluster's data.
  void _onClusterTabChanged() {
    setState(() {
      _searchController.clear();
    });

    if (!_current.slotsInitialized && _slots.isNotEmpty) {
      _current.selectedSlotId = _resolveCurrentSlotId(_slots);
      _current.slotsInitialized = true;
    }

    // Always refetch this cluster tab's data on every tap, so the list is
    // never stale.
    _loadProjections();
  }

  // ==================== LOAD EMPLOYEE DATA ====================

  /// Reads employee_id, employee_name, session_id from SharedPreferences
  /// (populated by saveSession() at login) — the source of truth.
  /// Falls back to widget.employee props if SharedPreferences is empty.
  Future<void> _loadEmployeeData() async {
    final auth = await _apiService.getAuthContext();
    if (!mounted) return;
    setState(() {
      _employeeId =
          (auth['employee_id']?.isNotEmpty == true)
              ? auth['employee_id']!
              : widget.employee['employee_id']?.toString() ?? '';
      _employeeName =
          (auth['employee_name']?.isNotEmpty == true)
              ? auth['employee_name']!
              : widget.employee['employee_name']?.toString() ?? '';
      _sessionId = auth['session_id'] ?? '';
    });
  }

  // ==================== API CALLS ====================

  // 0. Get Slots (dropdown replacing the old AM/PM toggle)
  Future<void> _loadSlots() async {
    if (!mounted) return;
    setState(() => _slotsLoading = true);
    try {
      final data = await _apiService.callApi(
        requestTag: 'get_slots',
        vcon: const {},
        requireAuth: true,
      );
      final contentMap = data['content'] as Map<String, dynamic>? ?? {};
      final rawList =
          (contentMap['data'] as List? ?? []).whereType<Map<String, dynamic>>();
      final slots = rawList.map((j) => Slot.fromJson(j)).toList();
      if (mounted) {
        setState(() {
          _slots = slots;
          // Each cluster tab defaults independently to "now"'s slot, the
          // first time the slot list becomes available to it.
          for (final c in _clusterData) {
            if (!c.slotsInitialized) {
              c.selectedSlotId = _resolveCurrentSlotId(slots);
              c.slotsInitialized = true;
            }
          }
          _slotsLoading = false;
        });
      }
    } catch (_) {
      // If slots fail to load, fall back to "All Slots" so projections still work.
      if (mounted) setState(() => _slotsLoading = false);
    }
    _loadProjections();
  }

  /// Picks the slot that "now" falls inside; if now is between slots, picks
  /// the most recently started one; if before every slot, picks the earliest.
  String _resolveCurrentSlotId(List<Slot> slots) {
    if (slots.isEmpty) return '';
    final now = DateTime.now();
    final nowMinutes = now.hour * 60 + now.minute;

    for (final s in slots) {
      if (nowMinutes >= s.startMinutes && nowMinutes < s.endMinutes) {
        return s.slotId;
      }
    }

    Slot? mostRecentlyStarted;
    for (final s in slots) {
      if (s.startMinutes <= nowMinutes) {
        if (mostRecentlyStarted == null ||
            s.startMinutes > mostRecentlyStarted.startMinutes) {
          mostRecentlyStarted = s;
        }
      }
    }
    if (mostRecentlyStarted != null) return mostRecentlyStarted.slotId;

    final sorted = [...slots]
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    return sorted.first.slotId;
  }

  // 1. Get Projection Order List
  // `target` is captured up-front (before any `await`) so that if the user
  // switches cluster tabs while this request is in flight, the response
  // still lands on the tab that actually asked for it, not whichever tab
  // happens to be showing when the reply arrives.
  Future<void> _loadProjections() async {
    if (!mounted) return;
    final target = _current;

    setState(() {
      target.isLoading = true;
      target.errorMessage = '';
    });

    try {
      final statusTab = _kProjectionStatusTabs.firstWhere(
        (t) => t.key == target.selectedStatusFilter,
        orElse: () => _kProjectionStatusTabs.first,
      );

      final vcon = <String, dynamic>{
        'projection_date': _formattedDate,
        'type': _currentClusterType, // "Routine Cluster" or "Manual Cluster"
        'delivered': statusTab.delivered,
        'projection_status': statusTab.projectionStatus,
        'search': target.searchQuery,
      };
      if (target.selectedSlotId.isNotEmpty) {
        vcon['slot_id'] = target.selectedSlotId;
        vcon['slot_name'] = _selectedSlotName;
      }

      final response = await _apiService.callApi(
        requestTag: 'get_projection_order',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      Map<String, dynamic> content = {};
      final rawContent = response['content'];
      if (rawContent is Map<String, dynamic>) {
        content = rawContent;
      }

      if (content['error'] == true) {
        setState(() {
          target.errorMessage =
              content['message'] ?? 'Failed to load projections';
          target.isLoading = false;
          target.hasLoadedOnce = true;
        });
        return;
      }

      final rawGroups = content['projection_by_user'];
      final fullList =
          rawGroups is List
              ? rawGroups
                  .whereType<Map>()
                  .map((g) => _UserGroup.fromJson(Map<String, dynamic>.from(g)))
                  .toList()
              : <_UserGroup>[];

      final rawSummary = content['summary'];
      final summary =
          rawSummary is Map<String, dynamic>
              ? ProjectionSummary.fromJson(rawSummary)
              : const ProjectionSummary.empty();

      setState(() {
        target.fullProjectionList = fullList;
        target.summary = summary;
        target.isLoading = false;
        target.hasLoadedOnce = true;
      });

      _applyFilter(target);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        target.errorMessage = e.toString().replaceFirst('Exception: ', '');
        target.isLoading = false;
        target.hasLoadedOnce = true;
      });
    }
  }

  // 1b. Complete Projection — only offered from the "Not Billed" tab. Closes
  // every open milk order for the current cluster/date/slot in one shot.
  Future<void> _completeProjection() async {
    if (_isCompletingProjection) return;
    final target = _current;
    final clusterType = _currentClusterType;
    final dateStr = _formattedDate;
    final slotId = target.selectedSlotId;

    // The API requires a specific slot — "All Slots" (empty id) isn't valid
    // for this call, so stop here with a clear message instead of round-
    // tripping to the server for a generic "missing field" error.
    if (slotId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a slot to complete the projection.'),
        ),
      );
      return;
    }

    setState(() => _isCompletingProjection = true);

    try {
      final vcon = <String, dynamic>{
        'projection_date': dateStr,
        'type': clusterType, // "Routine Cluster" or "Manual Cluster"
        'staff_id': _employeeId,
        'staff_name': _employeeName,
        'slot_id': slotId,
      };

      final response = await _apiService.callApi(
        requestTag: 'complete_projection',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      Map<String, dynamic> content = {};
      final rawContent = response['content'];
      if (rawContent is Map<String, dynamic>) {
        content = rawContent;
      }

      final message = content['message']?.toString();

      if (content['error'] == true) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message ?? 'Completion failed')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message ?? 'Projection completed')),
        );
        // Refresh so the Not Billed tab reflects the now-closed orders.
        await _loadProjections();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _isCompletingProjection = false);
    }
  }

  // 2. Get Bills (called after completion or manually)
  Future<void> _getBills() async {
    try {
      final vcon = <String, dynamic>{'bill_date': _formattedDate};
      if (_selectedSlotId.isNotEmpty) {
        vcon['slot_id'] = _selectedSlotId;
        vcon['slot_name'] = _selectedSlotName;
      }

      final response = await _apiService.callApi(
        requestTag: 'get_bills',
        vcon: vcon,
        requireAuth: true,
      );

      // Bills data can be used for verification
      debugPrint('Bills response: $response');
    } catch (e) {
      debugPrint('Error getting bills: $e');
    }
  }

  // ==================== FILTER LOGIC ====================

  // `forData` defaults to whichever cluster tab is on screen, but callers
  // that already hold a specific cluster's data (e.g. after an async load)
  // pass it explicitly so filtering always lands on the right tab. There are
  // no more Delivered/Not Delivered/Completed sub-tabs — every group for the
  // selected date/slot is shown, narrowed only by the search box.
  void _applyFilter([_ClusterData? forData]) {
    final data = forData ?? _current;

    List<_UserGroup> filtered = data.fullProjectionList;

    if (data.searchQuery.isNotEmpty) {
      final query = data.searchQuery.toLowerCase();
      filtered =
          filtered.where((group) {
            final userId = group.userId.toLowerCase();
            final username = group.username.toLowerCase();
            final lastName = group.lastName.toLowerCase();
            if (userId.contains(query) ||
                username.contains(query) ||
                lastName.contains(query)) {
              return true;
            }
            return group.orders.any((order) {
              final productName =
                  order['product_name']?.toString().toLowerCase() ?? '';
              return productName.contains(query);
            });
          }).toList();
    }

    setState(() {
      data.filteredProjectionList = filtered;
    });
  }

  // Switching a status tab re-queries the server with the new
  // delivered/projection_status filters — mirrors _selectTab() on the Order
  // Return screen.
  void _selectStatusTab(_ProjectionStatusTab tab) {
    if (tab.key == _current.selectedStatusFilter) return;
    HapticFeedback.selectionClick();
    setState(() {
      _current.selectedStatusFilter = tab.key;
    });
    _loadProjections();
  }

  // ==================== UI HELPERS ====================

  // ==================== BUILD ====================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildFilterCard(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: _buildSummaryRow(),
            ),
            Expanded(
              child:
                  _isLoading
                      ? _buildShimmer()
                      : _errorMessage.isNotEmpty
                      ? _buildError()
                      : _filteredProjectionList.isEmpty
                      ? _buildEmpty()
                      : _buildProjectionList(),
            ),
          ],
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton:
          _selectedStatusFilter == 'not_billed'
              ? _buildCompleteProjectionButton()
              : null,
    );
  }

  /// Floating action shown only on the "Not Billed" tab — closes every
  /// open milk order for the current cluster/date/slot in one call.
  /// Disabled (and visibly dimmed) whenever the current filter returned no
  /// projections — mirrors an empty `projection_by_user` in the response.
  Widget _buildCompleteProjectionButton() {
    final hasProjections = _fullProjectionList.isNotEmpty;
    final enabled = hasProjections && !_isCompletingProjection;
    return FloatingActionButton.extended(
      onPressed: enabled ? _completeProjection : null,
      backgroundColor: enabled ? _accent : _border,
      foregroundColor: enabled ? _white : _inkLight,
      elevation: enabled ? 3 : 0,
      icon:
          _isCompletingProjection
              ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  valueColor: AlwaysStoppedAnimation<Color>(_white),
                ),
              )
              : const Icon(Icons.task_alt_rounded, size: 20),
      label: const Text(
        'Complete Projection',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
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
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 26),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Projections',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
          ),
          // Commercial Button
          GestureDetector(
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CommercialScreen(employee: widget.employee),
                  ),
                ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.storefront_rounded, size: 15, color: _accent),
                  SizedBox(width: 5),
                  Text(
                    'Commercial',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Info Button
          GestureDetector(
            onTap: () => _showInfoDialog(),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.info_outline_rounded,
                size: 20,
                color: _accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _selectCluster(int i) {
    if (_clusterTabController.index != i) {
      HapticFeedback.selectionClick();
      _clusterTabController.animateTo(i);
    }
  }

  // ── Cluster choice: "Routine Cluster" / "Manual Cluster" as a segmented
  // bracket-style toggle — selected side gets a soft blue fill, a dot, and
  // blue text; the other side stays outlined and neutral. ──
  Widget _buildClusterSelectorRow() {
    return Row(
      children: [
        for (int i = 0; i < _clusterTypes.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _selectCluster(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color:
                      _clusterTabController.index == i
                          ? _accentSoft
                          : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _clusterTabController.index == i ? _accent : _border,
                    width: _clusterTabController.index == i ? 1.4 : 1,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_clusterTabController.index == i) ...[
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: _accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      _clusterTypes[i],
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color:
                            _clusterTabController.index == i
                                ? _accent
                                : _inkLight,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Everything needed to scope the list: the date field, the slot
  /// dropdown, the search icon, and the routine/manual cluster toggle —
  /// laid flat on the page background with a bottom divider, the same way
  /// manage_trip_screen.dart handles its filter bar (no outer card).
  Widget _buildFilterCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Column(
        children: [
          _buildDateSlotRow(),
          const SizedBox(height: 8),
          _buildSearchField(),
          const SizedBox(height: 10),
          _buildClusterSelectorRow(),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, size: 19, color: _inkLight),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                hintText: 'Search by name, ID or product...',
                border: InputBorder.none,
                isDense: true,
              ),
              style: const TextStyle(fontSize: 13, color: _ink),
              onChanged: (value) {
                setState(() => _searchQuery = value);
                _applyFilter();
              },
            ),
          ),
          if (_searchQuery.isNotEmpty)
            GestureDetector(
              onTap: () {
                setState(() {
                  _searchController.clear();
                  _searchQuery = '';
                });
                _applyFilter();
              },
              child: const Icon(
                Icons.close_rounded,
                size: 18,
                color: _inkLight,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDateSlotRow() {
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final selectedOnly = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    final canGoNext = selectedOnly.isBefore(todayOnly);

    return Row(
      children: [
        // ── Date with chevrons ──────────────────────────────────────────────
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(10),
              color: _surface,
            ),
            child: Row(
              children: [
                // ← prev day
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _prevDate();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 10,
                    ),
                    child: const Icon(
                      Icons.chevron_left_rounded,
                      size: 18,
                      color: _accent,
                    ),
                  ),
                ),
                // Centre: calendar icon + date (tappable → picker)
                Expanded(
                  child: GestureDetector(
                    onTap: _pickDate,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.calendar_today_rounded,
                          size: 14,
                          color: _accent,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _displayDate,
                            maxLines: 1,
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
                // → next day
                GestureDetector(
                  onTap:
                      canGoNext
                          ? () {
                            HapticFeedback.selectionClick();
                            _nextDate();
                          }
                          : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 10,
                    ),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: canGoNext ? _accent : _border,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        // ── Slot dropdown (replaces the old AM/PM toggle) ────────────────────
        Expanded(
          child: SizedBox(
            height: 42,
            child: PopupMenuButton<String>(
              enabled: !_slotsLoading,
              onSelected: (slotId) {
                if (_selectedSlotId != slotId) {
                  setState(() => _selectedSlotId = slotId);
                  _loadProjections();
                }
              },
              offset: const Offset(0, 42),
              color: _white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: _border),
              ),
              itemBuilder: (ctx) {
                return [
                  PopupMenuItem<String>(
                    value: '',
                    child: Text(
                      'All Slots',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            _selectedSlotId.isEmpty
                                ? FontWeight.w700
                                : FontWeight.w500,
                        color: _selectedSlotId.isEmpty ? _accent : _ink,
                      ),
                    ),
                  ),
                  for (final s in _slots)
                    PopupMenuItem<String>(
                      value: s.slotId,
                      child: Text(
                        '${s.slotName} (${s.startTimeFormatted} – ${s.endTimeFormatted})',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              _selectedSlotId == s.slotId
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                          color: _selectedSlotId == s.slotId ? _accent : _ink,
                        ),
                      ),
                    ),
                ];
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _slotsLoading
                        ? const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: _accent,
                          ),
                        )
                        : const Icon(
                          Icons.schedule_rounded,
                          size: 15,
                          color: _accent,
                        ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _selectedSlotId.isEmpty
                            ? 'All Slots'
                            : _selectedSlotName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.expand_more_rounded,
                      size: 16,
                      color: _inkLight,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Summary row — no outer card, just five compact chips side by side.
  // Active filter gets a solid fill in its own color, the rest keep their
  // soft tint (green for delivered, amber for not delivered, teal for not
  // billed, purple for billed) so the colors carry meaning even when
  // they aren't selected. ──
  Widget _buildSummaryRow() {
    final summary = _summary;
    return Row(
      children: [
        for (int i = 0; i < _kProjectionStatusTabs.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: _summaryTile(_kProjectionStatusTabs[i], summary)),
        ],
      ],
    );
  }

  Widget _summaryTile(_ProjectionStatusTab tab, ProjectionSummary summary) {
    final isActive = tab.key == _selectedStatusFilter;
    final count = tab.count(summary);
    return GestureDetector(
      onTap: () => _selectStatusTab(tab),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? tab.color : tab.color.withOpacity(0.10),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: isActive ? tab.color : tab.color.withOpacity(0.35),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: isActive ? _white : tab.color,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              tab.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w600,
                color: isActive ? _white : tab.color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProjectionList() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _filteredProjectionList.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final group = _filteredProjectionList[index];
        return _ProjectionGroupCard(group: group, serialNo: index + 1);
      },
    );
  }

  Widget _buildShimmer() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: 5,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline_rounded, size: 48, color: _danger),
          const SizedBox(height: 16),
          Text(_errorMessage, style: const TextStyle(color: _inkLight)),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: _loadProjections,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                color: _accent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('Retry', style: TextStyle(color: _white)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_rounded, size: 48, color: _inkLight),
          const SizedBox(height: 16),
          const Text(
            'No projections found',
            style: TextStyle(color: _inkLight),
          ),
        ],
      ),
    );
  }

  void _prevDate() {
    setState(
      () => _selectedDate = _selectedDate.subtract(const Duration(days: 1)),
    );
    _loadProjections();
  }

  void _nextDate() {
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final selectedOnly = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    if (selectedOnly.isBefore(todayOnly)) {
      setState(
        () => _selectedDate = _selectedDate.add(const Duration(days: 1)),
      );
      _loadProjections();
    }
  }

  void _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
      _loadProjections();
    }
  }

  void _showInfoDialog() {
    final flatOrders = <Map<String, dynamic>>[
      for (final group in _fullProjectionList) ...group.orders,
    ];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _InfoSheet(
            projectionList: flatOrders,
            employeeId: widget.employee['employee_id'],
            sessionId: widget.employee['session_id'],
            date: _formattedDate,
            slotId: _selectedSlotId,
            slotName: _selectedSlotName,
          ),
    );
  }
}
// ==================== PROJECTION GROUP CARD ====================
// One card per customer (per `projection_by_user` entry). Mirrors the
// reference `_ReturnOrderCard` layout: numbered avatar + name/user-id header,
// a cluster info row, a divider, an expandable list of that customer's
// individual orders (product + qty + packet breakdown), and a divider
// before the per-customer totals footer. There are no per-card action
// buttons.

class _ProjectionGroupCard extends StatefulWidget {
  final _UserGroup group;
  final int serialNo;

  const _ProjectionGroupCard({required this.group, required this.serialNo});

  @override
  State<_ProjectionGroupCard> createState() => _ProjectionGroupCardState();
}

class _ProjectionGroupCardState extends State<_ProjectionGroupCard> {
  static const int _collapsedCount = 2;
  bool _expanded = false;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFF9AA1AC);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _cowMilkBg = Color(0xFFE8F5E9);
  static const Color _buffaloMilkBg = Color(0xFFFFF3E0);
  static const Color _sampleCardBg = Color(0xFFFFF8E7);

  _UserGroup get _group => widget.group;

  // Only the display drops the leading "TFMU_" style prefix — the raw
  // user_id is left untouched everywhere else (search, API calls, etc).
  String get _shortUserId {
    final id = _group.userId;
    return id.contains('_') ? id.substring(id.lastIndexOf('_') + 1) : id;
  }

  String get _displayName {
    final name = [
      _group.username,
      _group.lastName,
    ].where((s) => s.trim().isNotEmpty).join(' ');
    return name.trim().isNotEmpty ? name.trim() : '—';
  }

  /// Cluster shown in the header — the customer's orders normally all share
  /// one cluster, so the first non-empty one found is used.
  String get _headerCluster {
    for (final order in _group.orders) {
      final c = order['cluster_name']?.toString() ?? '';
      if (c.isNotEmpty) return c;
    }
    return '—';
  }

  /// Small icon reflecting the product: cow/buffalo emoji for milk SKUs,
  /// a generic bag icon for anything else (samples, non-milk products…).
  Widget _productIcon(Map<String, dynamic> order) {
    final cat = order['product_category_id']?.toString() ?? '';
    final pid = order['product_id']?.toString() ?? '';
    final isMilk = cat == 'PCID_00001' || cat == 'PCID_00024';
    final isCow = pid == 'PID_00001';
    final isBuffalo = pid == 'PID_00002';

    Color bg = _accentSoft;
    Widget child = const Icon(
      Icons.shopping_bag_outlined,
      size: 15,
      color: _accent,
    );
    if (isMilk && isCow) {
      bg = _cowMilkBg;
      child = const Text('🐄', style: TextStyle(fontSize: 15));
    } else if (isMilk && isBuffalo) {
      bg = _buffaloMilkBg;
      child = const Text('🐃', style: TextStyle(fontSize: 15));
    }
    if ((order['type']?.toString() ?? '') == 'Sample') {
      bg = _sampleCardBg;
    }

    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }

  Widget _orderRow(Map<String, dynamic> order) {
    final productName = order['product_name']?.toString() ?? '—';
    final qsQty = double.tryParse(order['qs_qty']?.toString() ?? '0') ?? 0;
    final qsUnit = order['qs_unit']?.toString().trim() ?? '';
    final packetQ = order['packet_quarter']?.toString() ?? '0';
    final packetH = order['packet_half']?.toString() ?? '0';
    final packetF = order['packet_full']?.toString() ?? '0';
    final categoryId = order['product_category_id']?.toString() ?? '';
    final isMilkCategory = categoryId == 'PCID_00001';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _productIcon(order),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  productName,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (isMilkCategory) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Quarter:$packetQ  Half:$packetH  Full:$packetF',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: _inkLight,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              qsUnit.isNotEmpty ? '${_fmtQty(qsQty)} $qsUnit' : _fmtQty(qsQty),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: _accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fmtQty(double qty) =>
      qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();

  Widget _buildItemsList() {
    final orders = _group.orders;
    final hasMore = orders.length > _collapsedCount;
    final visible =
        _expanded || !hasMore ? orders : orders.take(_collapsedCount).toList();
    final hiddenCount = orders.length - _collapsedCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final order in visible) _orderRow(order),
        if (hasMore)
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.add_circle_outline_rounded,
                    size: 14,
                    color: _accent,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _expanded ? 'Show less' : '$hiddenCount more',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border.withOpacity(0.6)),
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
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: serial avatar, name + user id, orders-count badge ──
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _displayName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(
                            Icons.store_mall_directory_outlined,
                            size: 12,
                            color: _inkLight,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '$_shortUserId · $_headerCluster',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _inkLight,
                                fontWeight: FontWeight.w500,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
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
                    '${_group.ordersCount} ${_group.ordersCount == 1 ? 'item' : 'items'}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: _accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Divider(height: 1, color: _border),
          ),
          // ── Orders for this customer ─────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: _buildItemsList(),
          ),
        ],
      ),
    );
  }
}

// ==================== INFO SHEET ====================

class _InfoSheet extends StatefulWidget {
  final List<Map<String, dynamic>> projectionList;
  final String? employeeId;
  final String? sessionId;
  final String date;
  final String slotId;
  final String slotName;

  const _InfoSheet({
    required this.projectionList,
    this.employeeId,
    this.sessionId,
    required this.date,
    required this.slotId,
    required this.slotName,
  });

  @override
  State<_InfoSheet> createState() => _InfoSheetState();
}

class _InfoSheetState extends State<_InfoSheet> {
  final ApiService _apiService = ApiService();
  List<Map<String, dynamic>> _packetCounts = [];
  bool _isLoading = true;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  @override
  void initState() {
    super.initState();
    _loadPacketCounts();
  }

  Future<void> _loadPacketCounts() async {
    try {
      final vcon = <String, dynamic>{
        'projection_date': widget.date,
        'type': 'All',
      };
      if (widget.slotId.isNotEmpty) {
        vcon['slot_id'] = widget.slotId;
        vcon['slot_name'] = widget.slotName;
      }

      final response = await _apiService.callApi(
        requestTag: 'cluster_milk_packet_count',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      Map<String, dynamic> content = {};
      final rawContent = response['content'];
      if (rawContent is Map<String, dynamic>) {
        content = rawContent;
      }

      final rawData = content['packet_count'];
      setState(() {
        _packetCounts =
            rawData is List
                ? List<Map<String, dynamic>>.from(rawData.whereType<Map>())
                : <Map<String, dynamic>>[];
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder:
          (_, scrollCtrl) => Container(
            decoration: const BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 10),
                    width: 42,
                    height: 5,
                    decoration: BoxDecoration(
                      color: _border,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Projection Summary',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                const Divider(height: 1, color: _border),
                Expanded(
                  child:
                      _isLoading
                          ? const Center(child: CircularProgressIndicator())
                          : ListView(
                            controller: scrollCtrl,
                            padding: const EdgeInsets.all(16),
                            children: [
                              _buildProductSummary(),
                              const SizedBox(height: 20),
                              Text(
                                'Packet Count by Cluster',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _accent,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ..._buildGroupedProductTables(),
                            ],
                          ),
                ),
              ],
            ),
          ),
    );
  }

  Widget _buildProductSummary() {
    // ── totals for ALL products (qty sum) ──────────────────────────
    final Map<String, double> productQtys = {};
    final Map<String, String> productUnits = {};
    // ── packet counts ONLY for milk category (PCID_00001) ──────────
    // key = product_name, value = {quarter, half, full}
    final Map<String, Map<String, int>> milkPackets = {};

    for (final item in widget.projectionList) {
      final productName = item['product_name']?.toString() ?? '';
      final categoryId = item['product_category_id']?.toString() ?? '';
      final qty = double.tryParse(item['qty']?.toString() ?? '0') ?? 0;

      if (productName.isNotEmpty && qty > 0) {
        productQtys[productName] = (productQtys[productName] ?? 0) + qty;
        productUnits.putIfAbsent(
          productName,
          () => item['unit_name']?.toString().trim() ?? '',
        );
      }

      // Packet count only for Milk category
      if (categoryId == 'PCID_00001' && productName.isNotEmpty) {
        final q = int.tryParse(item['packet_quarter']?.toString() ?? '0') ?? 0;
        final h = int.tryParse(item['packet_half']?.toString() ?? '0') ?? 0;
        final f = int.tryParse(item['packet_full']?.toString() ?? '0') ?? 0;

        milkPackets.putIfAbsent(
          productName,
          () => {'quarter': 0, 'half': 0, 'full': 0},
        );
        milkPackets[productName]!['quarter'] =
            milkPackets[productName]!['quarter']! + q;
        milkPackets[productName]!['half'] =
            milkPackets[productName]!['half']! + h;
        milkPackets[productName]!['full'] =
            milkPackets[productName]!['full']! + f;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Section title ────────────────────────────────────────────
        Text(
          'Product Summary',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _accent,
          ),
        ),
        const SizedBox(height: 12),

        // ── Total qty per product ─────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children:
                productQtys.entries
                    .map(
                      (entry) => Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                entry.key,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Text(
                              productUnits[entry.key]?.isNotEmpty == true
                                  ? '${entry.value} ${productUnits[entry.key]}'
                                  : '${entry.value}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
          ),
        ),

        // ── Packet count breakdown (milk only) ───────────────────────
        if (milkPackets.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'Milk Packet Breakdown',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _accent,
            ),
          ),
          const SizedBox(height: 12),
          ...milkPackets.entries.map((entry) {
            final productName = entry.key;
            final counts = entry.value;
            final isRegular = productName.toLowerCase().contains('regular');
            final isBuffalo = productName.toLowerCase().contains('buffalo');

            final Color headerBg =
                isRegular
                    ? const Color(0xFFE8F5E9)
                    : isBuffalo
                    ? const Color(0xFFFFF3E0)
                    : const Color(0xFFEAEEFF);
            final Color headerText =
                isRegular
                    ? const Color(0xFF1B5E20)
                    : isBuffalo
                    ? const Color(0xFFE65100)
                    : _accent;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: _white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Product label
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: headerBg,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(12),
                      ),
                    ),
                    child: Text(
                      productName,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: headerText,
                      ),
                    ),
                  ),
                  // Packet counts row
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _packetChip(
                          'Quarter Ltr',
                          counts['quarter']!,
                          headerText,
                        ),
                        Container(width: 1, height: 36, color: _border),
                        _packetChip('Half Ltr', counts['half']!, headerText),
                        Container(width: 1, height: 36, color: _border),
                        _packetChip('1 Ltr', counts['full']!, headerText),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }

  /// Small count badge used in the milk packet breakdown.
  Widget _packetChip(String label, int count, Color color) {
    return Column(
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: Color(0xFF6B7280),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildGroupedProductTables() {
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (final row in _packetCounts) {
      final product = row['product_name']?.toString() ?? 'Other';
      grouped.putIfAbsent(product, () => []).add(row);
    }

    if (grouped.isEmpty) {
      return [
        const Center(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No packet data available.',
              style: TextStyle(color: _inkLight),
            ),
          ),
        ),
      ];
    }

    return grouped.entries
        .map((entry) => _buildProductTable(entry.key, entry.value))
        .toList();
  }

  Widget _buildProductTable(
    String productName,
    List<Map<String, dynamic>> rows,
  ) {
    final bool isRegular = productName.toLowerCase().contains('regular');
    final bool isBuffalo = productName.toLowerCase().contains('buffalo');

    final Color headerBg =
        isRegular
            ? const Color(0xFFE8F5E9)
            : isBuffalo
            ? const Color(0xFFFFF3E0)
            : const Color(0xFFEAEEFF);
    final Color headerText =
        isRegular
            ? const Color(0xFF1B5E20)
            : isBuffalo
            ? const Color(0xFFE65100)
            : _accent;

    int totQ = 0, totH = 0, totF = 0;
    for (final r in rows) {
      totQ += int.tryParse(r['total_quarter']?.toString() ?? '0') ?? 0;
      totH += int.tryParse(r['total_half']?.toString() ?? '0') ?? 0;
      totF += int.tryParse(r['total_full']?.toString() ?? '0') ?? 0;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: headerText.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Product banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: headerBg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
            ),
            child: Text(
              productName,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: headerText,
              ),
            ),
          ),
          // Column headers
          _tableRow(
            clusterName: 'Cluster Name',
            q: 'Qtr',
            h: 'Half',
            f: 'Full',
            isHeader: true,
            accentColor: headerText,
          ),
          const Divider(height: 1, color: _border),
          // Data rows
          ...rows.asMap().entries.map((entry) {
            final r = entry.value;
            return Column(
              children: [
                _tableRow(
                  clusterName: r['cluster_name']?.toString() ?? '-',
                  q: r['total_quarter']?.toString() ?? '0',
                  h: r['total_half']?.toString() ?? '0',
                  f: r['total_full']?.toString() ?? '0',
                  isEven: entry.key.isEven,
                  accentColor: headerText,
                ),
                if (entry.key < rows.length - 1)
                  const Divider(height: 1, color: _border),
              ],
            );
          }),
          // Totals row
          const Divider(height: 1, color: _border),
          _tableRow(
            clusterName: 'Total',
            q: totQ.toString(),
            h: totH.toString(),
            f: totF.toString(),
            isTotals: true,
            accentColor: headerText,
          ),
        ],
      ),
    );
  }

  Widget _tableRow({
    required String clusterName,
    required String q,
    required String h,
    required String f,
    required Color accentColor,
    bool isHeader = false,
    bool isTotals = false,
    bool isEven = false,
  }) {
    final bg =
        isHeader
            ? Colors.transparent
            : isTotals
            ? accentColor.withOpacity(0.07)
            : isEven
            ? _surface
            : _white;

    final labelStyle = TextStyle(
      fontSize: isHeader ? 11 : 13,
      fontWeight: (isHeader || isTotals) ? FontWeight.w700 : FontWeight.w500,
      color: (isHeader || isTotals) ? accentColor : _ink,
    );
    final numStyle = TextStyle(
      fontSize: isHeader ? 11 : 13,
      fontWeight: (isHeader || isTotals) ? FontWeight.w700 : FontWeight.w600,
      color: (isHeader || isTotals) ? accentColor : _ink,
    );

    return Container(
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          Expanded(flex: 5, child: Text(clusterName, style: labelStyle)),
          SizedBox(
            width: 48,
            child: Text(q, style: numStyle, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 48,
            child: Text(h, style: numStyle, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: 44,
            child: Text(f, style: numStyle, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

// ==================== SHIMMER CARD ====================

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
        final color =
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
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      height: 12,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 10,
                      width: 120,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 10,
                      width: 80,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 30,
                decoration: BoxDecoration(
                  color: color,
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
