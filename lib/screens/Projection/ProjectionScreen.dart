// lib/screens/projection/projection_screen.dart
import 'dart:async';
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

// Slot returned by the API for the WHOLE filtered projection (not just the page
// currently loaded) — used by "Complete Projection" when All Slots is selected.
class _SlotRef {
  final String id;
  final String name;
  const _SlotRef(this.id, this.name);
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
  String selectedSlotId = ''; // '' = All Slots (the default)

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
  // like everything else in this struct. Defaults to 'not_billed' (with
  // All Slots) so the screen opens on what still needs completing.
  String selectedStatusFilter = 'not_billed';

  // ── Pagination: 20 customers per page, next page loads while scrolling ──
  int page = 0; // last page loaded (0 = nothing loaded yet)
  bool hasMore = false; // server says another page exists
  bool isLoadingMore = false; // a "next page" request is in flight
  bool isRefreshing = false; // a fresh page-1 request is in flight (any kind)
  bool loadMoreFailed = false; // last "next page" request failed
  int requestToken = 0; // bumped on every fresh load; stale replies are dropped

  // Whole-set aggregates (sent by the API with page 1 only), because the
  // screen now only holds one page of customers at a time.
  List<_SlotRef> slotInfo = [];
  List<Map<String, dynamic>> infoItems = [];

  /// True while any projection request for this tab is in flight.
  bool get busy => isLoading || isLoadingMore || isRefreshing;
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

  // Customers fetched per request. The next page is requested automatically
  // when the user scrolls near the bottom of the list.
  static const int _pageSize = 20;
  final ScrollController _listScrollController = ScrollController();
  Timer? _searchDebounce;

  // Colors
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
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

    _listScrollController.addListener(_onListScroll);

    _loadEmployeeData();
    _loadSlots();
    // The default filter (All Slots + Not Billed) doesn't depend on the slot
    // list, so load the projections immediately, in parallel with the slots.
    _loadProjections();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _listScrollController.dispose();
    _clusterTabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Fired when the user switches between the "Routine Cluster" and "Manual
  /// Cluster" tabs. Each tab keeps its own date/slot/search state, so all
  /// this needs to do is reset the search UI and load this cluster's data.
  void _onClusterTabChanged() {
    _searchDebounce?.cancel();
    setState(() {
      _searchController.clear();
    });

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
          _slotsLoading = false;
        });
      }
    } catch (_) {
      // If slots fail to load the dropdown simply stays on "All Slots".
      if (mounted) setState(() => _slotsLoading = false);
    }
  }

  // 1. Get Projection Order List — paginated, 20 customers per request.
  //
  //   _loadProjections()                 → fresh load: page 1, replaces the list
  //   _loadProjections(loadMore: true)   → appends the next page (on scroll)
  //
  // `target` is captured up-front (before any `await`) so that if the user
  // switches cluster tabs while this request is in flight, the response
  // still lands on the tab that actually asked for it, not whichever tab
  // happens to be showing when the reply arrives. `token` does the same for
  // filter changes: if date / slot / status / search changes mid-flight, the
  // old reply is ignored instead of overwriting the new list.
  Future<void> _loadProjections({
    bool loadMore = false,
    bool showShimmer = true,
  }) async {
    if (!mounted) return;
    final target = _current;

    if (loadMore && (target.busy || !target.hasMore)) return;

    final int token = loadMore ? target.requestToken : ++target.requestToken;
    final int pageToLoad = loadMore ? target.page + 1 : 1;

    setState(() {
      if (loadMore) {
        target.isLoadingMore = true;
        target.loadMoreFailed = false;
      } else {
        if (showShimmer) target.isLoading = true;
        target.isRefreshing = true;
        target.isLoadingMore = false;
        target.loadMoreFailed = false;
        target.errorMessage = '';
      }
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
        'page': pageToLoad,
        'page_size': _pageSize,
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
      if (token != target.requestToken) return; // superseded by a newer load

      Map<String, dynamic> content = {};
      final rawContent = response['content'];
      if (rawContent is Map<String, dynamic>) {
        content = rawContent;
      }

      if (content['error'] == true) {
        setState(() {
          if (loadMore) {
            target.isLoadingMore = false;
            target.loadMoreFailed = true;
          } else {
            target.errorMessage =
                content['message'] ?? 'Failed to load projections';
            target.isLoading = false;
            target.isRefreshing = false;
            target.hasLoadedOnce = true;
          }
        });
        return;
      }

      final rawGroups = content['projection_by_user'];
      final pageGroups =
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

      // An API without pagination support returns everything in one go and
      // has no `pagination` block → hasMore stays false.
      final rawPagination = content['pagination'];
      final hasMore = rawPagination is Map && rawPagination['has_more'] == true;

      setState(() {
        if (loadMore) {
          // Skip any customer already on screen (guards against the list
          // shifting between two page requests).
          final seen = target.fullProjectionList.map((g) => g.userId).toSet();
          target.fullProjectionList = [
            ...target.fullProjectionList,
            ...pageGroups.where((g) => seen.add(g.userId)),
          ];
          target.isLoadingMore = false;
        } else {
          target.fullProjectionList = pageGroups;

          // Whole-set aggregates arrive with page 1 only.
          final rawSlots = content['slot_ids'];
          target.slotInfo =
              rawSlots is List
                  ? rawSlots
                      .whereType<Map>()
                      .map(
                        (m) => _SlotRef(
                          m['slot_id']?.toString() ?? '',
                          m['slot_name']?.toString() ?? '',
                        ),
                      )
                      .toList()
                  : <_SlotRef>[];
          final rawInfo = content['info_items'];
          target.infoItems =
              rawInfo is List
                  ? List<Map<String, dynamic>>.from(rawInfo.whereType<Map>())
                  : <Map<String, dynamic>>[];

          target.isLoading = false;
          target.isRefreshing = false;
          target.hasLoadedOnce = true;
        }
        target.summary = summary; // always the full filtered set
        target.page = pageToLoad;
        target.hasMore = hasMore;
      });

      _applyFilter(target);

      // If the page didn't fill the screen there is nothing to scroll, so the
      // scroll listener would never fire — pull the next page ourselves.
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadMoreIfShort());
    } catch (e) {
      if (!mounted) return;
      if (token != target.requestToken) return;
      setState(() {
        if (loadMore) {
          target.isLoadingMore = false;
          target.loadMoreFailed = true;
        } else {
          target.errorMessage = e.toString().replaceFirst('Exception: ', '');
          target.isLoading = false;
          target.isRefreshing = false;
          target.hasLoadedOnce = true;
        }
      });
    }
  }

  /// Fires the next-page request when the user scrolls close to the bottom.
  void _onListScroll() {
    if (!_listScrollController.hasClients) return;
    final pos = _listScrollController.position;
    if (pos.pixels < pos.maxScrollExtent - 300) return;
    final t = _current;
    if (t.hasMore && !t.busy && !t.loadMoreFailed) {
      _loadProjections(loadMore: true);
    }
  }

  /// Loads the next page when the current content is too short to scroll.
  void _loadMoreIfShort() {
    if (!mounted || !_listScrollController.hasClients) return;
    final t = _current;
    if (!t.hasMore || t.busy || t.loadMoreFailed) return;
    if (_listScrollController.position.maxScrollExtent <= 0) {
      _loadProjections(loadMore: true);
    }
  }

  // 1b. Complete Projection — only offered from the "Not Billed" tab. Closes
  // every open milk order for the current cluster/date/slot(s).
  //
  // A specific slot selected → that slot_id is sent. "All Slots" → the
  // slot_id of every order in the loaded response is used instead (one call
  // per distinct slot, since the API takes a single slot_id). The API's own
  // message is shown in a floating snackbar, same as Packing Approval.
  Future<void> _completeProjection() async {
    if (_isCompletingProjection) return;
    final target = _current;
    final clusterType = _currentClusterType;
    final dateStr = _formattedDate;

    final slotIds = _slotIdsToComplete(target);
    if (slotIds.isEmpty) {
      _showSnack('No slot found in the projection list to complete.', _danger);
      return;
    }

    setState(() => _isCompletingProjection = true);

    final completed = <String>[]; // slot labels that succeeded
    final successMessages = <String>[]; // API messages from those calls
    final failures = <String>[]; // "Slot: reason" (or just reason if 1 slot)

    try {
      for (final slotId in slotIds) {
        final label = _slotLabel(target, slotId);
        try {
          final response = await _apiService.callApi(
            requestTag: 'complete_projection',
            vcon: <String, dynamic>{
              'projection_date': dateStr,
              'type': clusterType, // "Routine Cluster" or "Manual Cluster"
              'staff_id': _employeeId,
              'staff_name': _employeeName,
              'slot_id': slotId,
            },
            requireAuth: true,
          );

          Map<String, dynamic> content = {};
          final rawContent = response['content'];
          if (rawContent is Map<String, dynamic>) content = rawContent;
          final message = content['message']?.toString() ?? '';

          if (content['error'] == true) {
            final reason = message.isNotEmpty ? message : 'Completion failed';
            failures.add(slotIds.length > 1 ? '$label: $reason' : reason);
          } else {
            completed.add(label);
            if (message.isNotEmpty) successMessages.add(message);
          }
        } catch (e) {
          final reason = e.toString().replaceFirst('Exception: ', '');
          failures.add(slotIds.length > 1 ? '$label: $reason' : reason);
        }
      }
    } finally {
      if (mounted) setState(() => _isCompletingProjection = false);
    }

    if (!mounted) return;

    if (failures.isEmpty) {
      // One slot (or identical replies) → show the API's message as-is.
      final unique = successMessages.toSet();
      final message =
          unique.length == 1
              ? unique.first
              : completed.length > 1
              ? 'Projection completed for ${completed.length} slots'
              : (successMessages.isNotEmpty
                  ? successMessages.first
                  : 'Projection completed');
      _showSnack(message, _success);
    } else if (completed.isEmpty) {
      _showSnack(failures.join('\n'), _danger, seconds: 4);
    } else {
      _showSnack(
        'Completed: ${completed.join(', ')}\nFailed: ${failures.join('; ')}',
        _danger,
        seconds: 4,
      );
    }

    // Refresh so the Not Billed tab reflects whatever was closed.
    if (completed.isNotEmpty) await _loadProjections();
  }

  /// The slot_id(s) to send to `complete_projection`: the selected slot if
  /// there is one, otherwise every distinct `slot_id` found on the orders in
  /// the loaded response (earliest slot first).
  List<String> _slotIdsToComplete(_ClusterData data) {
    if (data.selectedSlotId.isNotEmpty) return [data.selectedSlotId];

    final ids = <String>[];
    // Slots of the WHOLE filtered projection (the API sends them with page 1),
    // so slots that only appear on pages not yet scrolled to are not missed.
    for (final slot in data.slotInfo) {
      final id = slot.id.trim();
      if (id.isNotEmpty && !ids.contains(id)) ids.add(id);
    }
    // Also include slots found on the loaded orders (older API without slot_ids).
    for (final group in data.fullProjectionList) {
      for (final order in group.orders) {
        final id = order['slot_id']?.toString().trim() ?? '';
        if (id.isNotEmpty && !ids.contains(id)) ids.add(id);
      }
    }

    int startOf(String id) {
      final m = _slots.where((sl) => sl.slotId == id);
      return m.isNotEmpty ? m.first.startMinutes : 1 << 20;
    }

    ids.sort((a, b) {
      final c = startOf(a).compareTo(startOf(b));
      return c != 0 ? c : a.compareTo(b);
    });
    return ids;
  }

  /// Friendly name for a slot id — from the response's `slot_name`, falling
  /// back to the slot list, then the raw id.
  String _slotLabel(_ClusterData data, String slotId) {
    for (final slot in data.slotInfo) {
      if (slot.id == slotId && slot.name.trim().isNotEmpty) {
        return slot.name.trim();
      }
    }
    for (final group in data.fullProjectionList) {
      for (final order in group.orders) {
        if (order['slot_id']?.toString() == slotId) {
          final name = order['slot_name']?.toString().trim() ?? '';
          if (name.isNotEmpty) return name;
        }
      }
    }
    final m = _slots.where((sl) => sl.slotId == slotId);
    return m.isNotEmpty && m.first.slotName.isNotEmpty
        ? m.first.slotName
        : slotId;
  }

  // Floating, rounded, colour-coded snackbar — same look as the Packing /
  // Packing Approval screens (green = success, red = error).
  void _showSnack(String msg, Color color, {int seconds = 2}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(fontWeight: FontWeight.w600, color: _white),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          duration: Duration(seconds: seconds),
        ),
      );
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

  // Header — same layout as PreOrdersListScreen's shared AppBar: back arrow →
  // gradient icon tile → title → 34px-high action buttons (Commercial, Info).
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
            icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 10),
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
            child: const Icon(Icons.insights_rounded, color: _white, size: 18),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Projections',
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
          const SizedBox(width: 8),
          // Commercial Button
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CommercialScreen(employee: widget.employee),
                ),
              );
            },
            child: Container(
              height: 34,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 11),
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
            onTap: () {
              HapticFeedback.lightImpact();
              _showInfoDialog();
            },
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.info_outline_rounded,
                size: 18,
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
                _applyFilter(); // instant feedback on what is already loaded
                // ...then ask the server, so matches on unloaded pages appear.
                _searchDebounce?.cancel();
                _searchDebounce = Timer(const Duration(milliseconds: 400), () {
                  if (mounted) _loadProjections(showShimmer: false);
                });
              },
            ),
          ),
          if (_searchQuery.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchDebounce?.cancel();
                setState(() {
                  _searchController.clear();
                  _searchQuery = '';
                });
                _applyFilter();
                _loadProjections(showShimmer: false);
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
    final data = _current;
    final showFooter =
        data.hasMore || data.isLoadingMore || data.loadMoreFailed;
    final itemCount = _filteredProjectionList.length + (showFooter ? 1 : 0);
    return ListView.separated(
      controller: _listScrollController,
      padding: const EdgeInsets.all(16),
      itemCount: itemCount,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index >= _filteredProjectionList.length) {
          return _buildLoadMoreFooter(data);
        }
        final group = _filteredProjectionList[index];
        return _ProjectionGroupCard(
          group: group,
          serialNo: index + 1,
          isManualCluster: _currentClusterType == 'Manual Cluster',
        );
      },
    );
  }

  /// Bottom row of the list: spinner while the next page loads, or a retry
  /// button if that request failed.
  Widget _buildLoadMoreFooter(_ClusterData data) {
    if (data.loadMoreFailed) {
      return Center(
        child: TextButton.icon(
          onPressed: () => _loadProjections(loadMore: true),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Could not load more. Tap to retry'),
        ),
      );
    }
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      ),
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
    // Product totals for the WHOLE filtered projection (sent by the API with
    // page 1). Falls back to the loaded orders for an API without info_items.
    final flatOrders =
        _current.infoItems.isNotEmpty
            ? _current.infoItems
            : <Map<String, dynamic>>[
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

  /// True on the "Manual Cluster" tab — there each order's displayed quantity
  /// is `qty × qs_qty` (e.g. 0.50 × 0.500 Kg = 0.25 Kg).
  final bool isManualCluster;

  const _ProjectionGroupCard({
    required this.group,
    required this.serialNo,
    this.isManualCluster = false,
  });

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

  // ── Skip handling: status == 'Skip' → blurred / faded ────────────────
  bool _isSkipped(Map<String, dynamic> order) =>
      (order['status']?.toString().trim().toLowerCase() ?? '') == 'skip';

  /// Every order of this customer is skipped → the whole card is blurred.
  bool get _allSkipped =>
      _group.orders.isNotEmpty && _group.orders.every(_isSkipped);

  static const Color _skipGrey = Color(0xFFE9EBEF);
  static const Color _skipGreyBorder = Color(0xFFD3D7DE);

  Widget _skipBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF6B7280),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        'SKIPPED',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: Colors.white,
        ),
      ),
    );
  }

  // Mixed card (some orders skipped, some not): blur only the skipped rows.
  // If the whole card is skipped, the card itself is blurred instead.
  Widget _orderRow(Map<String, dynamic> order) {
    // Whole card already grey → plain rows. Mixed card → grey only the skipped rows.
    if (_isSkipped(order) && !_allSkipped) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: _skipGrey,
            borderRadius: BorderRadius.circular(10),
          ),
          child: _orderRowContent(order, bottomPad: 0),
        ),
      );
    }
    return _orderRowContent(order);
  }

  Widget _orderRowContent(Map<String, dynamic> order, {double bottomPad = 10}) {
    final productName = order['product_name']?.toString() ?? '—';
    // Default: qs_qty / qs_unit when present, else qty / unit_name.
    // Multiplied (qty × qs_qty, in qs_unit) when:
    //   • Manual cluster, or
    //   • Routine cluster with a Milk-category (PCID_00001) Package_Product.
    final hasQs = (order['qs_qty']?.toString().trim() ?? '').isNotEmpty;
    final rawQty = double.tryParse(order['qty']?.toString() ?? '') ?? 0;
    final rawQsQty = double.tryParse(order['qs_qty']?.toString() ?? '') ?? 0;
    final isMilkPackage =
        (order['product_category_id']?.toString() ?? '') == 'PCID_00001' &&
        (order['type']?.toString().trim() ?? '') == 'Package_Product';
    final showMultiplied = (widget.isManualCluster || isMilkPackage) && hasQs;
    final qsQty =
        showMultiplied
            ? double.parse((rawQty * rawQsQty).toStringAsFixed(3))
            : (double.tryParse(
                  (hasQs ? order['qs_qty'] : order['qty'])?.toString() ?? '0',
                ) ??
                0);
    final qsUnit =
        ((hasQs ? order['qs_unit'] : order['unit_name'])?.toString().trim()) ??
        '';
    final packetQ = order['packet_quarter']?.toString() ?? '0';
    final packetH = order['packet_half']?.toString() ?? '0';
    final packetF = order['packet_full']?.toString() ?? '0';
    final categoryId = order['product_category_id']?.toString() ?? '';
    final isMilkCategory = categoryId == 'PCID_00001';

    return Padding(
      padding: EdgeInsets.only(bottom: bottomPad),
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
  Widget build(BuildContext context) => _buildCard();

  Widget _buildCard() {
    return Container(
      decoration: BoxDecoration(
        color: _allSkipped ? _skipGrey : _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _allSkipped ? _skipGreyBorder : _border.withOpacity(0.6),
        ),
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
                if (_allSkipped) ...[_skipBadge(), const SizedBox(width: 6)],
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

      final rawData = content['cluster_wise'] ?? content['packet_count'];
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
                                'Cluster-wise Milk Summary',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _accent,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ..._buildClusterCards(),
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

    for (final item in widget.projectionList) {
      final productName = item['product_name']?.toString() ?? '';
      final qty = double.tryParse(item['qty']?.toString() ?? '0') ?? 0;

      if (productName.isNotEmpty && qty > 0) {
        productQtys[productName] = (productQtys[productName] ?? 0) + qty;
        productUnits.putIfAbsent(
          productName,
          () => item['unit_name']?.toString().trim() ?? '',
        );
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
      ],
    );
  }

  // ── Cluster-wise milk summary ─────────────────────────────────────────
  static String _fmtNum(num v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  double _toD(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;

  List<Widget> _buildClusterCards() {
    // cluster name -> product id -> {q,h,f (packets), ql,hl,fl (litres)}
    // Rows that share a cluster name are merged (summed).
    final Map<String, Map<String, Map<String, double>>> clusters = {};
    final Map<String, String> productNames = {};

    for (final r in _packetCounts) {
      final rawName = r['cluster_name']?.toString().trim() ?? '';
      final cluster = rawName.isEmpty ? 'No Cluster' : rawName;
      final pid = r['product_id']?.toString() ?? '';
      productNames.putIfAbsent(pid, () => r['product_name']?.toString() ?? '');

      final q = _toD(r['total_quarter']);
      final h = _toD(r['total_half']);
      final f = _toD(r['total_full']);
      // Litres come from the API; fall back to packets x size if absent.
      final ql =
          r['quarter_litre'] != null ? _toD(r['quarter_litre']) : q * 0.25;
      final hl = r['half_litre'] != null ? _toD(r['half_litre']) : h * 0.5;
      final fl = r['full_litre'] != null ? _toD(r['full_litre']) : f;

      final b = clusters
          .putIfAbsent(cluster, () => {})
          .putIfAbsent(
            pid,
            () => {'q': 0, 'h': 0, 'f': 0, 'ql': 0, 'hl': 0, 'fl': 0},
          );
      b['q'] = b['q']! + q;
      b['h'] = b['h']! + h;
      b['f'] = b['f']! + f;
      b['ql'] = b['ql']! + ql;
      b['hl'] = b['hl']! + hl;
      b['fl'] = b['fl']! + fl;
    }

    // Drop products with nothing in them, then clusters with no products.
    for (final products in clusters.values) {
      products.removeWhere(
        (_, b) => b['q']! == 0 && b['h']! == 0 && b['f']! == 0,
      );
    }
    clusters.removeWhere((_, products) => products.isEmpty);

    if (clusters.isEmpty) {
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

    final names =
        clusters.keys.toList()..sort((a, b) {
          if (a == 'No Cluster') return 1;
          if (b == 'No Cluster') return -1;
          return 0; // keep API order otherwise
        });

    return [
      for (final name in names)
        _buildClusterCard(name, clusters[name]!, productNames),
    ];
  }

  Widget _buildClusterCard(
    String clusterName,
    Map<String, Map<String, double>> products,
    Map<String, String> productNames,
  ) {
    double totalLitres = 0;
    for (final b in products.values) {
      totalLitres += b['ql']! + b['hl']! + b['fl']!;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cluster header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 16,
                  color: _accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    clusterName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${_fmtNum(double.parse(totalLitres.toStringAsFixed(2)))} Ltr',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: _accent,
                  ),
                ),
              ],
            ),
          ),
          for (final entry in products.entries)
            _buildClusterProductBlock(
              entry.key,
              productNames[entry.key] ?? '',
              entry.value,
            ),
        ],
      ),
    );
  }

  Widget _buildClusterProductBlock(
    String productId,
    String productName,
    Map<String, double> b,
  ) {
    final isBuffalo =
        productId == 'QPID_00002' ||
        productName.toLowerCase().contains('buffalo');
    final Color tagBg =
        isBuffalo ? const Color(0xFFFFF3E0) : const Color(0xFFE8F5E9);
    final Color tagText =
        isBuffalo ? const Color(0xFFE65100) : const Color(0xFF1B5E20);
    final String label =
        productId == 'QPID_00002'
            ? 'Buffalo Milk'
            : productId == 'QPID_00001'
            ? 'Regular Milk'
            : (productName.isNotEmpty ? productName : 'Milk');

    String ltr(double v) => _fmtNum(double.parse(v.toStringAsFixed(2)));

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: tagBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: tagText,
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Row 1: the three splits
          _splitRow(
            '',
            const ['Quarter', 'Half', 'Full'],
            tagText,
            header: true,
          ),
          const Divider(height: 1, color: _border),
          // Row 2: qty (litres)
          _splitRow('Qty (Ltr)', [
            ltr(b['ql']!),
            ltr(b['hl']!),
            ltr(b['fl']!),
          ], tagText),
          const Divider(height: 1, color: _border),
          // Row 3: packet counts
          _splitRow('Packets', [
            _fmtNum(b['q']!),
            _fmtNum(b['h']!),
            _fmtNum(b['f']!),
          ], tagText),
        ],
      ),
    );
  }

  Widget _splitRow(
    String label,
    List<String> values,
    Color accent, {
    bool header = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 66,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: _inkLight,
              ),
            ),
          ),
          for (final v in values)
            Expanded(
              child: Text(
                v,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: header ? 11.5 : 14,
                  fontWeight: header ? FontWeight.w700 : FontWeight.w800,
                  color: header ? accent : _ink,
                ),
              ),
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
