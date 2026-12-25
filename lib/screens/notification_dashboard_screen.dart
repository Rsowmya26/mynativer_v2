// lib/screens/notification_dashboard_screen.dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../mixins/page_analytics_mixin.dart';
import '../services/api_service.dart';
import '../widgets/app_logo_avatar.dart';
import 'campaign_verify_send_screen.dart';
import 'notification_detail_screen.dart';
import 'smart_reach/smart_reach_filter_screen.dart';

class NotificationDashboardScreen extends StatefulWidget {
  const NotificationDashboardScreen({super.key});

  @override
  State<NotificationDashboardScreen> createState() =>
      _NotificationDashboardScreenState();
}

class _NotificationDashboardScreenState
    extends State<NotificationDashboardScreen>
    with PageAnalyticsMixin, SingleTickerProviderStateMixin {
  @override
  String getAnalyticsDepartment() => 'CRM';

  @override
  String getAnalyticsPageName() => 'Notifications';

  final ApiService _apiService = ApiService();

  // ── Design tokens ─────────────────────────────────────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _orange = Color(0xFFF97316);
  static const Color _orangeSoft = Color(0xFFFFF7ED);

  // The two apps shown as summary cards (order matters).
  static const List<String> _apps = ['velon', 'hyviun'];

  // ── State ─────────────────────────────────────────────────────────────────
  bool _isLoading = true;
  String? _error;

  Map<String, dynamic> _summary = {};
  Map<String, Map<String, dynamic>> _byApp = {};

  List<Map<String, dynamic>> _notifications = [];
  int _page = 1;
  int _total = 0;
  bool _hasNext = false;
  bool _loadingMore = false;
  static const int _perPage = 20;

  int _requestId = 0; // drops stale responses when the date changes quickly

  // ── Notifications tab (3rd tab) - notification_content API ───────────────
  List<Map<String, dynamic>> _contentList = [];
  bool _contentLoading = true;
  bool _contentLoadingMore = false;
  String? _contentError;
  int _contentPage = 1;
  int _contentTotal = 0;
  bool _contentHasNext = false;
  int _contentReqId = 0; // drops stale responses while typing / refreshing
  Timer? _searchDebounce;
  String? _businessType; // null = all, else 'hyviun' / 'velon'

  DateTime _dateFrom = DateTime.now().subtract(const Duration(days: 7));
  DateTime _dateTo = DateTime.now();

  final ScrollController _scroll = ScrollController(); // Notifications tab
  final ScrollController _campScroll = ScrollController(); // Campaigns tab

  // Search (Notifications tab)
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';

  // ── Audience tab (2nd tab) - audience API ────────────────────────────────
  List<Map<String, dynamic>> _audList = [];
  bool _audLoading = true;
  bool _audLoadingMore = false;
  String? _audError;
  int _audPage = 1;
  int _audTotal = 0;
  bool _audHasNext = false;
  int _audReqId = 0;
  Timer? _audDebounce;
  String _audSearch = '';
  String? _audEmployeeId; // null = all employees (created_by_id filter)
  final Set<String> _audExpanded = {};
  String? _audEmployeeName;
  Future<List<Map<String, dynamic>>>? _empFuture; // cached get_employees
  DateTime _audFrom = DateTime(DateTime.now().year, 1, 1);
  DateTime _audTo = DateTime.now();
  final TextEditingController _audSearchCtrl = TextEditingController();
  final ScrollController _audScroll = ScrollController();

  // Tabs: 0 = Campaigns, 1 = Audience, 2 = Notifications
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _scroll.addListener(_onContentScroll);
    _campScroll.addListener(() => _onScroll(_campScroll));
    _audScroll.addListener(_onAudienceScroll);
    _loadAll();
    _loadContent();
    _loadAudience();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _audDebounce?.cancel();
    _audSearchCtrl.dispose();
    _audScroll.dispose();
    _tabController.dispose();
    _searchCtrl.dispose();
    _scroll.dispose();
    _campScroll.dispose();
    super.dispose();
  }

  String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ── Data loading ──────────────────────────────────────────────────────────
  Map<String, dynamic> _dataOf(dynamic response) {
    if (response is Map && response['error'] == true) {
      throw Exception(response['message']?.toString() ?? 'Request failed');
    }
    final data = response['data'] ?? response['content']?['data'] ?? {};
    return Map<String, dynamic>.from(data);
  }

  Future<void> _loadAll() async {
    if (!mounted) return;
    final id = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await Future.wait([_loadOverview(id), _loadNotifications(id)]);
    } catch (e) {
      if (mounted && id == _requestId) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    }
    if (!mounted || id != _requestId) return;
    setState(() => _isLoading = false);
  }

  Future<void> _loadOverview(int id) async {
    final response = await _apiService.callApi(
      requestTag: 'notification_dashboard',
      vcon: {
        'view': 'overview',
        'date_from': _ymd(_dateFrom),
        'date_to': _ymd(_dateTo),
      },
      requireAuth: true,
    );
    if (!mounted || id != _requestId) return;
    final data = _dataOf(response);
    final byApp = <String, Map<String, dynamic>>{};
    for (final item in (data['by_target_app'] as List? ?? [])) {
      final m = Map<String, dynamic>.from(item as Map);
      byApp[(m['target_app'] ?? '').toString().toLowerCase()] = m;
    }
    setState(() {
      _summary = Map<String, dynamic>.from(data['summary'] ?? {});
      _byApp = byApp;
    });
  }

  Future<void> _loadNotifications(int id, {bool more = false}) async {
    final page = more ? _page + 1 : 1;
    final response = await _apiService.callApi(
      requestTag: 'notification_dashboard',
      vcon: {
        'view': 'notification_list',
        'date_from': _ymd(_dateFrom),
        'date_to': _ymd(_dateTo),
        'page': page,
        'per_page': _perPage,
      },
      requireAuth: true,
    );
    if (!mounted || id != _requestId) return;
    final data = _dataOf(response);
    final list = List<Map<String, dynamic>>.from(
      (data['notifications'] as List? ?? []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    final pg = Map<String, dynamic>.from(data['pagination'] ?? {});
    setState(() {
      _notifications = more ? [..._notifications, ...list] : list;
      _page = page;
      _total = _toInt(pg['total']);
      _hasNext = pg['has_next'] == true;
    });
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasNext) return;
    setState(() => _loadingMore = true);
    try {
      await _loadNotifications(_requestId, more: true);
    } catch (e) {
      debugPrint('Load more error: $e');
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  // ── Notification Content API (3rd tab) ───────────────────────────────────
  Future<void> _loadContent({bool more = false}) async {
    if (!mounted) return;
    final id = ++_contentReqId;
    final page = more ? _contentPage + 1 : 1;
    if (!more) {
      setState(() {
        _contentLoading = true;
        _contentError = null;
      });
    }
    try {
      final vcon = <String, dynamic>{
        'action': 'list',
        'page': page,
        'per_page': _perPage,
      };
      final q = _search.trim();
      if (q.isNotEmpty) vcon['search'] = q;
      if (_businessType != null) vcon['business_type'] = _businessType;

      final response = await _apiService.callApi(
        requestTag: 'notification_content',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted || id != _contentReqId) return;
      final data = _dataOf(response);
      final list = List<Map<String, dynamic>>.from(
        (data['notification_content'] as List? ?? []).map(
          (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
      final pg = Map<String, dynamic>.from(data['pagination'] ?? {});
      setState(() {
        _contentList = more ? [..._contentList, ...list] : list;
        _contentPage = page;
        _contentTotal = _toInt(pg['total']);
        _contentHasNext = pg['has_next'] == true;
        _contentLoading = false;
        _contentLoadingMore = false;
      });
    } catch (e) {
      if (!mounted || id != _contentReqId) return;
      if (more) {
        debugPrint('Load more content error: $e');
        setState(() => _contentLoadingMore = false);
      } else {
        setState(() {
          _contentError = e.toString().replaceFirst('Exception: ', '');
          _contentLoading = false;
        });
      }
    }
  }

  Future<void> _loadMoreContent() async {
    if (_contentLoadingMore || _contentLoading || !_contentHasNext) return;
    setState(() => _contentLoadingMore = true);
    await _loadContent(more: true);
  }

  void _onContentScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      _loadMoreContent();
    }
  }

  void _onSearchChanged(String v) {
    setState(() => _search = v);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), _loadContent);
  }

  void _toggleBusinessType(String type) {
    setState(() => _businessType = _businessType == type ? null : type);
    _loadContent();
  }

  void _clearSearch() {
    _searchCtrl.clear();
    _searchDebounce?.cancel();
    setState(() => _search = '');
    _loadContent();
  }

  void _onScroll(ScrollController c) {
    if (!c.hasClients) return;
    if (c.position.pixels >= c.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  // ── Date handling ─────────────────────────────────────────────────────────
  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _dateFrom : _dateTo,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _accent,
                onPrimary: _white,
                surface: _white,
                onSurface: _ink,
              ),
              textButtonTheme: TextButtonThemeData(
                style: TextButton.styleFrom(foregroundColor: _accent),
              ),
            ),
            child: child!,
          ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _dateFrom = picked;
        if (_dateTo.isBefore(_dateFrom)) _dateTo = _dateFrom;
      } else {
        _dateTo = picked;
        if (_dateFrom.isAfter(_dateTo)) _dateFrom = _dateTo;
      }
    });
    _loadAll();
  }

  void _stepDate(bool isFrom, bool forward) {
    final delta = Duration(days: forward ? 1 : -1);
    final today = DateTime.now();
    setState(() {
      if (isFrom) {
        final next = _dateFrom.add(delta);
        if (next.isAfter(today)) return;
        _dateFrom = next;
        if (_dateTo.isBefore(_dateFrom)) _dateTo = _dateFrom;
      } else {
        final next = _dateTo.add(delta);
        if (next.isAfter(today)) return;
        _dateTo = next;
        if (_dateFrom.isAfter(_dateTo)) _dateFrom = _dateTo;
      }
    });
    _loadAll();
  }

  // ── Create notification content (bottom sheet) ───────────────────────────
  Future<void> _openCreateSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _CreateNotificationSheet(
            api: _apiService,
            initialBusinessType: _businessType,
          ),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notification content added')),
      );
      _loadContent();
    }
  }

  // ── New campaign (select notification → audience → Verify & send screen) ─
  Future<void> _openNewCampaign() async {
    FocusScope.of(context).unfocus();
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => _NewCampaignScreen(api: _apiService)),
    );
    if (sent == true && mounted) _loadAll();
  }

  // ── Add audience (filters → name → create) ───────────────────────────────
  Future<void> _openAddAudienceSheet() async {
    FocusScope.of(context).unfocus();
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AudienceBuilderSheet(api: _apiService),
    );
    if (added == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Audience added')));
      _loadAudience();
    }
  }

  // ── Edit (clone) notification content ────────────────────────────────────
  Future<void> _openEditContent(Map<String, dynamic> n) async {
    FocusScope.of(context).unfocus();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _CreateNotificationSheet(
            api: _apiService,
            initialBusinessType: _businessType,
            editing: n,
          ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved as a new copy')));
      _loadContent();
    }
  }

  // ── Edit (clone) audience ─────────────────────────────────────────────────
  Future<void> _openEditAudience(Map<String, dynamic> a) async {
    FocusScope.of(context).unfocus();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AudienceBuilderSheet(api: _apiService, editing: a),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved as a new copy')));
      _loadAudience();
    }
  }

  void _openDetail(Map<String, dynamic> n) {
    final id = n['notification_id']?.toString() ?? '';
    if (id.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => NotificationDetailScreen(
              notificationId: id,
              titleHint: n['title']?.toString(),
            ),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: _white,
        appBar: AppBar(
          backgroundColor: _white,
          elevation: 0,
          scrolledUnderElevation: 1,
          shadowColor: _border,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: _ink),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text(
            'Campaign Manager',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _ink,
              letterSpacing: -0.3,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(kTextTabBarHeight + 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(height: 1, color: _border),
                TabBar(
                  controller: _tabController,
                  labelColor: _accent,
                  unselectedLabelColor: _inkLight,
                  indicatorColor: _accent,
                  indicatorWeight: 3,
                  dividerColor: Colors.transparent,
                  labelStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  tabs: const [
                    Tab(text: 'Campaigns'),
                    Tab(text: 'Audience'),
                    Tab(text: 'Notifications'),
                  ],
                ),
                Container(height: 1, color: _border),
              ],
            ),
          ),
        ),
        // + button: Campaigns tab (index 0) opens the New campaign screen,
        // Audience tab (index 1) adds an audience,
        // Notifications tab (index 2) adds notification content.
        floatingActionButton: AnimatedBuilder(
          animation: _tabController,
          builder: (_, __) {
            final i = _tabController.index;
            if (i != 0 && i != 1 && i != 2) return const SizedBox.shrink();
            return FloatingActionButton(
              key: ValueKey('fab-$i'),
              onPressed:
                  i == 0
                      ? _openNewCampaign
                      : i == 1
                      ? _openAddAudienceSheet
                      : _openCreateSheet,
              backgroundColor: _accent,
              elevation: 4,
              shape: const CircleBorder(),
              child: const Icon(Icons.add_rounded, color: _white, size: 30),
            );
          },
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            // Campaigns tab: date filter + summary cards
            _KeepAlive(child: _buildCampaignsTab()),
            // Audience tab
            _KeepAlive(child: _buildAudienceTab()),
            // Notifications tab: search + notification content cards
            _KeepAlive(child: _buildNotificationsTab()),
          ],
        ),
      ),
    );
  }

  // ── Audience tab ─────────────────────────────────────────────────────────
  Future<void> _loadAudience({bool more = false}) async {
    if (!mounted) return;
    final id = ++_audReqId;
    final page = more ? _audPage + 1 : 1;
    if (!more) {
      setState(() {
        _audLoading = true;
        _audError = null;
      });
    }
    try {
      final vcon = <String, dynamic>{
        'action': 'list',
        'date_from': _ymd(_audFrom),
        'date_to': _ymd(_audTo),
        'page': page,
        'per_page': _perPage,
      };
      final q = _audSearch.trim();
      if (q.isNotEmpty) vcon['search'] = q;
      if (_audEmployeeId != null && _audEmployeeId!.isNotEmpty) {
        vcon['created_by_id'] = _audEmployeeId;
      }

      final response = await _apiService.callApi(
        requestTag: 'audience',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted || id != _audReqId) return;
      final data = _dataOf(response);
      final list = List<Map<String, dynamic>>.from(
        (data['audience'] as List? ?? []).map(
          (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
      final pg = Map<String, dynamic>.from(data['pagination'] ?? {});
      setState(() {
        _audList = more ? [..._audList, ...list] : list;
        _audPage = page;
        _audTotal = _toInt(pg['total']);
        _audHasNext = pg['has_next'] == true;
        _audLoading = false;
        _audLoadingMore = false;
      });
    } catch (e) {
      if (!mounted || id != _audReqId) return;
      if (more) {
        debugPrint('Load more audience error: $e');
        setState(() => _audLoadingMore = false);
      } else {
        setState(() {
          _audError = e.toString().replaceFirst('Exception: ', '');
          _audLoading = false;
        });
      }
    }
  }

  Future<void> _loadMoreAudience() async {
    if (_audLoadingMore || _audLoading || !_audHasNext) return;
    setState(() => _audLoadingMore = true);
    await _loadAudience(more: true);
  }

  void _onAudienceScroll() {
    if (!_audScroll.hasClients) return;
    if (_audScroll.position.pixels >=
        _audScroll.position.maxScrollExtent - 300) {
      _loadMoreAudience();
    }
  }

  void _onAudSearchChanged(String v) {
    setState(() => _audSearch = v);
    _audDebounce?.cancel();
    _audDebounce = Timer(const Duration(milliseconds: 450), _loadAudience);
  }

  void _clearAudSearch() {
    _audSearchCtrl.clear();
    _audDebounce?.cancel();
    setState(() => _audSearch = '');
    _loadAudience();
  }

  Future<void> _pickAudDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _audFrom : _audTo,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(
                primary: _accent,
                onPrimary: _white,
                surface: _white,
                onSurface: _ink,
              ),
              textButtonTheme: TextButtonThemeData(
                style: TextButton.styleFrom(foregroundColor: _accent),
              ),
            ),
            child: child!,
          ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _audFrom = picked;
        if (_audTo.isBefore(_audFrom)) _audTo = _audFrom;
      } else {
        _audTo = picked;
        if (_audFrom.isAfter(_audTo)) _audFrom = _audTo;
      }
    });
    _loadAudience();
  }

  void _stepAudDate(bool isFrom, bool forward) {
    final delta = Duration(days: forward ? 1 : -1);
    final today = DateTime.now();
    setState(() {
      if (isFrom) {
        final next = _audFrom.add(delta);
        if (next.isAfter(today)) return;
        _audFrom = next;
        if (_audTo.isBefore(_audFrom)) _audTo = _audFrom;
      } else {
        final next = _audTo.add(delta);
        if (next.isAfter(today)) return;
        _audTo = next;
        if (_audFrom.isAfter(_audTo)) _audFrom = _audTo;
      }
    });
    _loadAudience();
  }

  // Same call as expense_add_screen (get_employees); cached after first load.
  Future<List<Map<String, dynamic>>> _fetchEmployees() async {
    try {
      final res = await _apiService.callApi(
        requestTag: 'get_employees',
        vcon: {'app': 'base_access', 'is_web_console': 'true'},
        requireAuth: true,
      );
      final data = res['content']?['data'] as List? ?? [];
      return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (e) {
      _empFuture = null; // allow retry next time the sheet opens
      rethrow;
    }
  }

  Future<void> _openAudienceFilter() async {
    FocusScope.of(context).unfocus();
    _empFuture ??= _fetchEmployees();
    final res = await showModalBottomSheet<Map<String, String?>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _AudienceFilterSheet(
            employeesFuture: _empFuture!,
            selectedId: _audEmployeeId,
          ),
    );
    if (res == null || !mounted) return;
    setState(() {
      _audEmployeeId = res['id'];
      _audEmployeeName = res['name'];
    });
    _loadAudience();
  }

  Widget _buildAudienceTab() {
    return Column(
      children: [
        _buildAudienceFilterBar(),
        Expanded(child: _audienceStateWrapper()),
      ],
    );
  }

  Widget _buildAudienceFilterBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      color: _white,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border),
                  ),
                  child: TextField(
                    controller: _audSearchCtrl,
                    onChanged: _onAudSearchChanged,
                    style: const TextStyle(fontSize: 14, color: _ink),
                    decoration: InputDecoration(
                      hintText: 'Search audience',
                      hintStyle: const TextStyle(
                        fontSize: 14,
                        color: _inkLighter,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: _inkLight,
                      ),
                      suffixIcon:
                          _audSearch.isEmpty
                              ? null
                              : IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: _inkLight,
                                ),
                                onPressed: _clearAudSearch,
                              ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _openAudienceFilter,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _audEmployeeId != null ? _accent : _surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _audEmployeeId != null ? _accent : _border,
                    ),
                  ),
                  child: Icon(
                    Icons.tune_rounded,
                    size: 20,
                    color: _audEmployeeId != null ? _white : _inkLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // From / To date fields – same as the Campaigns tab
          Row(
            children: [
              Expanded(
                child: _datePicker(
                  _audFrom,
                  true,
                  onPick: () => _pickAudDate(true),
                  onStep: _stepAudDate,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _datePicker(
                  _audTo,
                  false,
                  onPick: () => _pickAudDate(false),
                  onStep: _stepAudDate,
                ),
              ),
            ],
          ),
          if (_audEmployeeId != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    _audEmployeeId = null;
                    _audEmployeeName = null;
                  });
                  _loadAudience();
                },
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Employee: ${_audEmployeeName ?? _audEmployeeId}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _accent,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.close_rounded, size: 14, color: _accent),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _audienceStateWrapper() {
    if (_audLoading) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            valueColor: AlwaysStoppedAnimation<Color>(_accent),
          ),
        ),
      );
    }
    if (_audError != null) {
      return _buildError(onRetry: _loadAudience, message: _audError);
    }
    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadAudience,
      child: CustomScrollView(
        controller: _audScroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_audList.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildAudienceEmpty(),
            )
          else ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
                child: Text(
                  '$_audTotal ${_audTotal == 1 ? 'audience' : 'audiences'}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _inkLight,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _buildAudienceCard(_audList[i]),
                  ),
                  childCount: _audList.length,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child:
                      _audLoadingMore
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                _accent,
                              ),
                            ),
                          )
                          : const SizedBox.shrink(),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ],
      ),
    );
  }

  Widget _buildAudienceEmpty() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(Icons.groups_rounded, size: 40, color: _accent),
        ),
        const SizedBox(height: 16),
        const Text(
          'No audiences found',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Try changing the search or date range, or tap + to create one',
          style: TextStyle(fontSize: 13, color: _inkLight),
        ),
      ],
    );
  }

  /// "last_login_days_gt" + 30  ->  ("Last login days >", "30")
  (String, String, bool) _fmtFilter(String k, dynamic v) {
    var key = k;
    var op = '';
    const ops = {'_gte': '≥', '_lte': '≤', '_gt': '>', '_lt': '<', '_neq': '≠'};
    for (final e in ops.entries) {
      if (key.endsWith(e.key)) {
        key = key.substring(0, key.length - e.key.length);
        op = e.value;
        break;
      }
    }
    final label = _capitalize(key.replaceAll('_', ' '));
    final val = v is List ? v.join(', ') : v.toString();
    return (op.isEmpty ? label : '$label $op', val, op.isNotEmpty);
  }

  Widget _filterChip(String label, String value, bool hasOp) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: _accentSoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 11.5),
          children: [
            TextSpan(
              text: hasOp ? '$label ' : '$label: ',
              style: const TextStyle(
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(
                color: _accent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAudienceCard(Map<String, dynamic> a) {
    final name = (a['audience_name'] ?? '').toString();
    final audId = (a['audience_id'] ?? '').toString();
    final statement = (a['filter_statement'] ?? '').toString();
    final by = (a['created_by_name'] ?? '').toString();
    final createdAt = (a['created_at'] ?? '').toString();

    final key = (a['id'] ?? audId).toString();
    final expanded = _audExpanded.contains(key);

    return GestureDetector(
      onTap: () => _openEditAudience(a),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.groups_rounded,
                      size: 22,
                      color: _accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'Untitled audience' : name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                            letterSpacing: -0.2,
                          ),
                          maxLines: expanded ? 3 : 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap:
                        () => setState(() {
                          if (!_audExpanded.remove(key)) _audExpanded.add(key);
                        }),
                    behavior: HitTestBehavior.opaque,
                    child: Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: _inkLight,
                      size: 24,
                    ),
                  ),
                ],
              ),
              if (expanded && statement.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.code_rounded,
                            size: 14,
                            color: _inkLight,
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              'FILTER STATEMENT',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: _inkLight,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: statement));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Filter statement copied'),
                                  duration: Duration(seconds: 1),
                                ),
                              );
                            },
                            child: const Icon(
                              Icons.copy_rounded,
                              size: 15,
                              color: _accent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        statement,
                        style: const TextStyle(
                          fontSize: 12,
                          color: _ink,
                          height: 1.45,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Divider(height: 1, color: _border),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.person_outline_rounded,
                    size: 14,
                    color: _inkLight,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      by.isEmpty ? '-' : by,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.access_time_rounded,
                    size: 13,
                    color: _inkLight,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    _formatDateTime(createdAt),
                    style: const TextStyle(fontSize: 11.5, color: _inkLight),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stateWrapper({required Widget Function() content}) {
    if (_isLoading) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            valueColor: AlwaysStoppedAnimation<Color>(_accent),
          ),
        ),
      );
    }
    if (_error != null) return _buildError();
    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadAll,
      child: content(),
    );
  }

  // ── Campaigns tab: date filter + overview + app cards ────────────────────
  Widget _buildCampaignsTab() {
    return Column(
      children: [
        _buildDateFilterBar(),
        Expanded(child: _stateWrapper(content: _buildCampaignsBody)),
      ],
    );
  }

  Widget _buildCampaignsBody() {
    return CustomScrollView(
      controller: _campScroll,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _buildOverviewCard(),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int i = 0; i < _apps.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: _buildAppCard(_apps[i])),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              _buildSectionHeader(
                'Notification History',
                Icons.history_rounded,
              ),
              const SizedBox(height: 6),
            ]),
          ),
        ),
        ..._notificationSlivers(_notifications),
      ],
    );
  }

  List<Widget> _notificationSlivers(List<Map<String, dynamic>> list) {
    return [
      if (list.isEmpty)
        SliverFillRemaining(hasScrollBody: false, child: _buildEmptyState())
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildNotificationCard(list[i]),
              ),
              childCount: list.length,
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child:
                _loadingMore
                    ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(_accent),
                      ),
                    )
                    : const SizedBox.shrink(),
          ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 80)),
    ];
  }

  // ── Notifications tab: search + history cards ────────────────────────────
  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      color: _white,
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border),
              ),
              child: TextField(
                controller: _searchCtrl,
                onChanged: _onSearchChanged,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: InputDecoration(
                  hintText: 'Search',
                  hintStyle: const TextStyle(fontSize: 14, color: _inkLighter),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: _inkLight,
                  ),
                  suffixIcon:
                      _search.isEmpty
                          ? null
                          : IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: _inkLight,
                            ),
                            onPressed: _clearSearch,
                          ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _businessChip('hyviun', 'Hyviun'),
          const SizedBox(width: 6),
          _businessChip('velon', 'Velon'),
        ],
      ),
    );
  }

  Widget _businessChip(String value, String label) {
    final selected = _businessType == value;
    return GestureDetector(
      onTap: () => _toggleBusinessType(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? _accent : _surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? _accent : _border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? _white : _inkLight,
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationsTab() {
    return Column(
      children: [_buildSearchBar(), Expanded(child: _contentStateWrapper())],
    );
  }

  Widget _contentStateWrapper() {
    if (_contentLoading) {
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            valueColor: AlwaysStoppedAnimation<Color>(_accent),
          ),
        ),
      );
    }
    if (_contentError != null) {
      return _buildError(onRetry: _loadContent, message: _contentError);
    }
    return RefreshIndicator(
      color: _accent,
      onRefresh: _loadContent,
      child: _buildNotificationsBody(),
    );
  }

  List<Widget> _contentSlivers(List<Map<String, dynamic>> list) {
    return [
      if (list.isEmpty)
        SliverFillRemaining(hasScrollBody: false, child: _buildEmptyState())
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildContentCard(list[i]),
              ),
              childCount: list.length,
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child:
                _contentLoadingMore
                    ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(_accent),
                      ),
                    )
                    : const SizedBox.shrink(),
          ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 80)),
    ];
  }

  Widget _buildNotificationsBody() {
    return CustomScrollView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 6)),
        ..._contentSlivers(_contentList),
      ],
    );
  }

  // ── Date bar ──────────────────────────────────────────────────────────────
  Widget _buildDateFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: _white,
      child: Row(
        children: [
          Expanded(child: _datePicker(_dateFrom, true)),
          const SizedBox(width: 8),
          Expanded(child: _datePicker(_dateTo, false)),
        ],
      ),
    );
  }

  Widget _datePicker(
    DateTime date,
    bool isFrom, {
    VoidCallback? onPick,
    void Function(bool isFrom, bool forward)? onStep,
  }) {
    final pick = onPick ?? () => _pickDate(isFrom);
    final step = onStep ?? _stepDate;
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => step(isFrom, false),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Icon(Icons.chevron_left_rounded, size: 18, color: _accent),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: pick,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 12,
                    color: _accent,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _fmtDisplay(date),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => step(isFrom, true),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: _accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Segment colours ───────────────────────────────────────────────────────
  static const Color _segSuccessLight = Color(0xFF34D399); // on gradient
  static const Color _segFailedLight = Color(0xFFF87171);
  static const Color _segSkippedLight = Color(0xFFFBBF24);
  static const Color _segSuccess = Color(0xFF10B981); // on white
  static const Color _segFailed = Color(0xFFEF4444);
  static const Color _segSkipped = Color(0xFFD97706);

  /// Proportional multi-colour bar. Zero-count segments are skipped; when
  /// everything is zero an empty track is drawn.
  Widget _segmentedBar(
    List<MapEntry<int, Color>> segs, {
    required double height,
    required Color track,
  }) {
    final visible = segs.where((e) => e.key > 0).toList();
    final radius = BorderRadius.circular(height / 2);
    if (visible.isEmpty) {
      return Container(
        height: height,
        decoration: BoxDecoration(color: track, borderRadius: radius),
      );
    }
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            for (int i = 0; i < visible.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                flex: visible[i].key,
                child: Container(color: visible[i].value),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Overview card (from overview → summary) ──────────────────────────────
  Widget _buildOverviewCard() {
    final s = _summary;
    final success = _toInt(s['success_count']);
    final failed = _toInt(s['failure_count']);
    final skipped = _toInt(s['skipped_count']);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: _accent.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: _pctNum(s['success_rate_percent']),
                              style: const TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.w800,
                                color: _white,
                                height: 1.05,
                                letterSpacing: -1,
                              ),
                            ),
                            const TextSpan(
                              text: '%',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Delivered successfully',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withOpacity(0.8),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withOpacity(0.16),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.28),
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.notifications_rounded,
                          size: 24,
                          color: Color(0xFFFBBF24),
                        ),
                      ),
                      Positioned(
                        top: -4,
                        right: -6,
                        child: Container(
                          constraints: const BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4A6B),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.9),
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            _toInt(s['total_notifications']).toString(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: _white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'notifications',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withOpacity(0.8),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          _segmentedBar(
            [
              MapEntry(success, _segSuccessLight),
              MapEntry(failed, _segFailedLight),
              MapEntry(skipped, _segSkippedLight),
            ],
            height: 8,
            track: Colors.white.withOpacity(0.2),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _outcomePill(
                Icons.check_rounded,
                success,
                'succeeded',
                const Color(0xFF4ADE80),
              ),
              const SizedBox(width: 8),
              _outcomePill(
                Icons.close_rounded,
                failed,
                'failed',
                const Color(0xFFF87171),
              ),
              const SizedBox(width: 8),
              _outcomePill(
                Icons.remove_rounded,
                skipped,
                'skipped',
                const Color(0xFFFBBF24),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: Colors.white.withOpacity(0.18)),
          const SizedBox(height: 10),
          Row(
            children: [
              _footStat('Unique users', _toInt(s['unique_users']).toString()),
              _footStat('Open rate', _pctStr(s['open_rate_percent'])),
              _footStat('Read rate', _pctStr(s['read_rate_percent'])),
            ],
          ),
        ],
      ),
    );
  }

  Widget _outcomePill(IconData icon, int value, String label, Color iconColor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.2)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 5),
              Text(
                '$value',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _white,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withOpacity(0.85),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footStat(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _white,
              ),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withOpacity(0.75),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ── App summary cards (from overview → by_target_app) ────────────────────
  Widget _buildAppCard(String app) {
    final d = _byApp[app] ?? {};
    final success = _toInt(d['success_count']);
    final failed = _toInt(d['failure_count']);
    final skipped = _toInt(d['skipped_count']);
    final openRate = _toDouble(d['open_rate_percent']);
    final readRate = _toDouble(d['read_rate_percent']);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AppLogoAvatar(app: app, size: 30),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _capitalize(app),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _toInt(d['notifications']).toString(),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                      height: 1.05,
                    ),
                  ),
                  const Text(
                    'notifications',
                    style: TextStyle(fontSize: 9.5, color: _inkLight),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          _segmentedBar(
            [
              MapEntry(skipped, _segSkipped),
              MapEntry(failed, _segFailed),
              MapEntry(success, _segSuccess),
            ],
            height: 7,
            track: _surface,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _countChip(
                'Skipped',
                skipped,
                const Color(0xFFB45309),
                const Color(0xFFFFF1CC),
              ),
              const SizedBox(width: 4),
              _countChip(
                'Failed',
                failed,
                const Color(0xFFDC2626),
                const Color(0xFFFFE4E4),
              ),
              const SizedBox(width: 4),
              _countChip(
                'Success',
                success,
                const Color(0xFF059669),
                const Color(0xFFDCFCE7),
              ),
            ],
          ),
          const SizedBox(height: 2),
          _rateRow(
            'Success rate',
            _pctStr(d['success_rate_percent']),
            const Color(0xFF059669),
            const Color(0xFFDCFCE7),
            highlight: _toDouble(d['success_rate_percent']) > 0,
          ),
          _rateRow(
            'Open rate',
            _pctStr(d['open_rate_percent']),
            _accent,
            _accentSoft,
            highlight: openRate > 0,
          ),
          _rateRow(
            'Read rate',
            _pctStr(d['read_rate_percent']),
            _purple,
            const Color(0xFFF5F3FF),
            highlight: readRate > 0,
            showDivider: false,
          ),
        ],
      ),
    );
  }

  /// "Skipped 2" style chip. Coloured when count > 0, grey when 0.
  Widget _countChip(String label, int count, Color fg, Color bg) {
    final active = count > 0;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        decoration: BoxDecoration(
          color: active ? bg : const Color(0xFFEEF0F6),
          borderRadius: BorderRadius.circular(10),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$label $count',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: active ? fg : _inkLight,
            ),
          ),
        ),
      ),
    );
  }

  Widget _rateRow(
    String label,
    String value,
    Color fg,
    Color bg, {
    required bool highlight,
    bool showDivider = true,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        border:
            showDivider
                ? const Border(bottom: BorderSide(color: _border, width: 1))
                : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: _inkLight),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: highlight ? bg : const Color(0xFFEEF0F6),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              value,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: highlight ? fg : _inkLight,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Notification content card (3rd tab) ───────────────────────────────────
  String _typeLabel(String t) {
    switch (t.toLowerCase()) {
      case 'product':
        return 'Product';
      case 'shop_products':
        return 'Shop Products';
      case 'shops':
        return 'Shops';
      case 'news':
        return 'News';
      case 'cattle':
        return 'Cattle';
      default:
        return t.isEmpty ? '' : _capitalize(t.replaceAll('_', ' '));
    }
  }

  (Color, Color, IconData) _typeStyle(String t) {
    switch (t.toLowerCase()) {
      case 'product':
        return (_accentSoft, _accent, Icons.inventory_2_rounded);
      case 'news':
        return (const Color(0xFFFFF7ED), _orange, Icons.newspaper_rounded);
      case 'cattle':
        return (
          const Color(0xFFDCFCE7),
          const Color(0xFF059669),
          Icons.pets_rounded,
        );
      case 'shops':
        return (const Color(0xFFF5F3FF), _purple, Icons.storefront_rounded);
      default:
        return (_accentSoft, _accent, Icons.shopping_bag_rounded);
    }
  }

  Widget _pill(String text, Color bg, Color fg, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  // ── Notification image via PHP proxy (avoids CORS) ────────────────────────
  static const String _imgProxyHost = 'ni.nativer.in';
  static const String _imgProxyPath =
      '/ac/gamma/crista/api/Notification/getnotificationimage.php';

  // url -> in-flight / finished request, so each image is fetched only once
  final Map<String, Future<Uint8List?>> _imageFutures = {};

  Future<Uint8List?> _getNotificationImage(String url) =>
      _imageFutures.putIfAbsent(url, () => _fetchNotificationImage(url));

  Future<Uint8List?> _fetchNotificationImage(String url) async {
    try {
      final res = await http
          .get(
            // Uri.https url-encodes the image url into ?url=...
            Uri.https(_imgProxyHost, _imgProxyPath, {'url': url}),
            headers: const {'Accept': 'image/*'},
          )
          .timeout(const Duration(seconds: 20));
      debugPrint(
        'IMG ${res.statusCode} ${res.headers['content-type']} '
        '${res.bodyBytes.length}B  $url',
      );
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
        _imageFutures.remove(url); // allow retry on next build
        return null;
      }
      return res.bodyBytes;
    } catch (e) {
      debugPrint('IMG load failed: $e  ->  $url');
      _imageFutures.remove(url);
      return null;
    }
  }

  // ids of content cards that are expanded (cards with an image only)
  final Set<String> _expandedContent = {};

  Widget _contentImage(String url) {
    return FutureBuilder<Uint8List?>(
      future: _getNotificationImage(url),
      builder: (_, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Container(
            color: _surface,
            alignment: Alignment.center,
            child: const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(_accent),
              ),
            ),
          );
        }
        final bytes = snap.data;
        if (bytes == null) {
          return Container(
            color: _surface,
            alignment: Alignment.center,
            child: const Icon(
              Icons.image_not_supported_rounded,
              size: 24,
              color: _inkLighter,
            ),
          );
        }
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder:
              (_, __, ___) => Container(
                color: _surface,
                alignment: Alignment.center,
                child: const Icon(
                  Icons.broken_image_rounded,
                  size: 24,
                  color: _inkLighter,
                ),
              ),
        );
      },
    );
  }

  Widget _buildContentCard(Map<String, dynamic> n) {
    final title = (n['title'] ?? '').toString();
    final content = (n['content'] ?? '').toString();
    final app = (n['business_type'] ?? '').toString().toLowerCase();
    final type = (n['type'] ?? '').toString();
    final by = (n['created_by_name'] ?? '').toString();
    final date = (n['date'] ?? '').toString();
    // Backend sends the full https URL in "image"; the PHP proxy serves it.
    final rawImage = (n['image'] ?? '').toString().trim();
    final hasImage =
        rawImage.startsWith('https://') || rawImage.startsWith('http://');

    final key = (n['notification_id'] ?? n['id'] ?? title).toString();
    final expanded = hasImage && _expandedContent.contains(key);
    final (typeBg, typeFg, typeIcon) = _typeStyle(type);

    void toggle() {
      if (!hasImage) return;
      setState(() {
        if (!_expandedContent.remove(key)) _expandedContent.add(key);
      });
    }

    return GestureDetector(
      onTap: () => _openEditContent(n),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLogoAvatar(app: app, size: 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title.isEmpty ? 'No Title' : title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                            letterSpacing: -0.2,
                          ),
                          maxLines: expanded ? 3 : 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (content.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            content,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _inkLight,
                              height: 1.35,
                            ),
                            maxLines: expanded ? null : (hasImage ? 2 : 3),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  // Top-right corner: thumbnail + chevron (only with image)
                  if (hasImage) ...[
                    const SizedBox(width: 10),
                    if (!expanded)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 84,
                          height: 64,
                          child: _contentImage(rawImage),
                        ),
                      ),
                    GestureDetector(
                      onTap: toggle,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: 4,
                          top: expanded ? 0 : 20,
                        ),
                        child: Icon(
                          expanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: _inkLight,
                          size: 24,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (expanded) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    height: 190,
                    width: double.infinity,
                    child: _contentImage(rawImage),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              // Fixed last row: employee | category | date & time
              Row(
                children: [
                  const Icon(
                    Icons.person_outline_rounded,
                    size: 14,
                    color: _inkLight,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      by.isEmpty ? '-' : by,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (type.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Icon(typeIcon, size: 13, color: typeFg),
                    const SizedBox(width: 4),
                    Text(
                      _typeLabel(type),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: typeFg,
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.access_time_rounded,
                    size: 13,
                    color: _inkLight,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    _formatDateTime(date),
                    style: const TextStyle(fontSize: 11.5, color: _inkLight),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Notification card ─────────────────────────────────────────────────────
  Widget _buildNotificationCard(Map<String, dynamic> n) {
    final title = n['title']?.toString() ?? 'No Title';
    final content = n['content']?.toString() ?? '';
    final app = n['target_app']?.toString() ?? '';
    final sentBy = n['sent_by_name']?.toString() ?? '';
    final sentAt = n['sent_at']?.toString() ?? '';

    final total = _toInt(n['target_users']);
    final success = _toInt(n['success_count']);
    final failed = _toInt(n['failure_count']);
    final skipped = _toInt(n['skipped_count']);
    final opened = _toInt(n['opened_count']);
    final read = _toInt(n['read_count']);

    return GestureDetector(
      onTap: () => _openDetail(n),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title row
            Row(
              children: [
                AppLogoAvatar(app: app, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: _inkLight,
                ),
              ],
            ),
            if (content.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                content,
                style: const TextStyle(
                  fontSize: 12,
                  color: _inkLight,
                  height: 1.3,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 8),

            // Count tiles
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 20,
                    child: _countTile(
                      total,
                      'Total',
                      const Color(0xFFE3ECFF),
                      const Color(0xFF2563EB),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    flex: 42,
                    child: _successTile(success, opened, read),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    flex: 20,
                    child: _countTile(
                      failed,
                      'Failed',
                      const Color(0xFFFFE4E4),
                      const Color(0xFFDC2626),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    flex: 20,
                    child: _countTile(
                      skipped,
                      'Skipped',
                      const Color(0xFFEBEDF2),
                      const Color(0xFF4B5563),
                      labelColor: const Color(0xFF6B7280),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Footer: sender + time
            Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    color: _accentSoft,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    sentBy.isNotEmpty ? sentBy[0].toUpperCase() : '?',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: _accent,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    sentBy,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(
                  Icons.access_time_rounded,
                  size: 12,
                  color: _inkLight,
                ),
                const SizedBox(width: 4),
                Text(
                  _formatDateTime(sentAt),
                  style: const TextStyle(fontSize: 11, color: _inkLight),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _countTile(
    int value,
    String label,
    Color bg,
    Color valueColor, {
    Color? labelColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$value',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: valueColor,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: labelColor ?? valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Success tile: success count on the left, opened / read counts on the right.
  Widget _successTile(int success, int opened, int read) {
    const green = Color(0xFF059669);
    const fg = green;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFDCFCE7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$success',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: fg,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Success',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 1,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: fg.withOpacity(0.35),
          ),
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _miniStat(Icons.visibility_outlined, '$opened opened', fg),
                const SizedBox(height: 3),
                _miniStat(Icons.done_all_rounded, '$read read', fg),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(IconData icon, String text, Color color) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ── Misc widgets ──────────────────────────────────────────────────────────
  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 16, color: _accent),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _ink,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(
            Icons.notifications_off_rounded,
            size: 40,
            color: _accent,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'No notifications found',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Try changing the search or date range',
          style: TextStyle(fontSize: 13, color: _inkLight),
        ),
      ],
    );
  }

  Widget _buildError({VoidCallback? onRetry, String? message}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F1),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: _danger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Failed to load data',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message ?? _error ?? '',
              style: const TextStyle(fontSize: 12, color: _inkLight),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: onRetry ?? _loadAll,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  static const List<String> _months = [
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

  String _fmtDisplay(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

  String _formatDateTime(String dt) {
    if (dt.isEmpty) return '';
    try {
      final p = DateTime.parse(dt.replaceFirst(' ', 'T'));
      final hour = p.hour % 12 == 0 ? 12 : p.hour % 12;
      final ampm = p.hour < 12 ? 'AM' : 'PM';
      final min = p.minute.toString().padLeft(2, '0');
      return '${p.day} ${_months[p.month - 1]}, $hour:$min $ampm';
    } catch (_) {
      return dt;
    }
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  int _toInt(dynamic v) =>
      v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;

  double _toDouble(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0;

  /// 72.73 -> "72.7", 50.0 -> "50", 0 -> "0"  (no % sign)
  String _pctNum(dynamic v) {
    final d = _toDouble(v).clamp(0, 100).toDouble();
    return d == d.roundToDouble() ? d.toInt().toString() : d.toStringAsFixed(1);
  }

  String _pctStr(dynamic v) => '${_pctNum(v)}%';
}

/// Keeps a tab's state alive when swiping between tabs (no reload).
class _KeepAlive extends StatefulWidget {
  final Widget child;
  const _KeepAlive({required this.child});

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Bottom sheet: create notification content (notification_content → add).
/// Image is uploaded first (multipart) and the returned `image_url` is sent
/// as `image`, same flow as the Smart Reach notify screen.
class _CreateNotificationSheet extends StatefulWidget {
  final ApiService api;
  final String? initialBusinessType;

  /// When set, the sheet edits this notification_content row. Saving does NOT
  /// update it: it calls the clone API, which creates a new copy.
  final Map<String, dynamic>? editing;
  const _CreateNotificationSheet({
    required this.api,
    this.initialBusinessType,
    this.editing,
  });

  @override
  State<_CreateNotificationSheet> createState() =>
      _CreateNotificationSheetState();
}

class _CreateNotificationSheetState extends State<_CreateNotificationSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _danger = Color(0xFFEF4444);

  static const String _imgUploadHyviun =
      'https://ni.nativer.in/ac/gamma/crista/api/Notification/notification_image_upload.php';
  static const String _imgUploadVelon =
      'https://ni.nativer.in/ac/gamma/crista/api/Notification/velon_notification_image_upload.php';

  // label → value sent to the API. 'cattle' is velon-only.
  static const List<(String, String)> _types = [
    ('Product', 'product'),
    ('Shops', 'shops'),
    ('Shop Products', 'shop_products'),
    ('News', 'news'),
    ('Cattle', 'cattle'),
  ];

  final _title = TextEditingController();
  final _content = TextEditingController();

  late String _businessType;
  String?
  _type; // nothing selected by default; 'product' is the only selectable one for now

  // selected product (get_app_product_list): {id, name, spu_id}
  Map<String, String>? _product;

  Uint8List? _imgBytes;
  String _imgName = '';
  String? _uploadedUrl; // reused if the add call fails and is retried

  bool _saving = false;
  String _stage = '';
  String? _error;

  // edit (clone) mode
  String? _existingImage; // image url of the row being edited
  String? _origProductId; // product_id of the row being edited

  @override
  void initState() {
    super.initState();
    _businessType = widget.initialBusinessType ?? 'hyviun';
    final e = widget.editing;
    if (e != null) {
      final bt = (e['business_type'] ?? '').toString().toLowerCase();
      if (bt == 'hyviun' || bt == 'velon') _businessType = bt;
      _title.text = (e['title'] ?? '').toString();
      _content.text = (e['content'] ?? '').toString();
      final t = (e['type'] ?? '').toString();
      if (t.isNotEmpty) _type = t;
      final img = (e['image'] ?? '').toString().trim();
      if (img.startsWith('http://') || img.startsWith('https://')) {
        _existingImage = img;
      }
      final pid = (e['product_id'] ?? '').toString();
      if (pid.isNotEmpty) {
        _origProductId = pid;
        _product = {
          'id': pid,
          'name':
              (e['product_name'] ?? '').toString().isNotEmpty
                  ? e['product_name'].toString()
                  : 'Loading product…',
          // hyviun rows store the spu_id in product_id
          'spu_id':
              (e['spu_id'] ?? '').toString().isNotEmpty
                  ? e['spu_id'].toString()
                  : (_businessType == 'hyviun' && pid.startsWith('SPU_')
                      ? pid
                      : ''),
        };
        _type ??= 'product';
        if ((e['product_name'] ?? '').toString().isEmpty) {
          _resolveProductName(pid);
        }
      }
    }
  }

  /// The saved row only has one id: hyviun → spu_id, velon → product_id.
  /// Look the product up in the product list (same API as the picker) by
  /// matching that value against product_id OR active_price.spu_id.
  Future<void> _resolveProductName(String stored) async {
    bool matches(Map e) {
      if ('${e['product_id']}' == stored) return true;
      final ap = e['active_price'];
      return ap is Map && '${ap['spu_id']}' == stored;
    }

    Future<({Map<String, dynamic>? hit, bool hasNext})> fetch(
      String orderType,
      int page,
      Map<String, dynamic> extra,
    ) async {
      final dynamic res = await widget.api.callApi(
        requestTag: 'get_app_product_list',
        vcon: {
          'order_type': orderType,
          'business_type': _businessType,
          'type': '',
          'search_term': '',
          'current_date': DateTime.now().toIso8601String().substring(0, 10),
          'page': page,
          'per_page': 20,
          ...extra,
        },
        requireAuth: true,
      );
      final content =
          (res is Map && res['content'] is Map)
              ? Map<String, dynamic>.from(res['content'] as Map)
              : <String, dynamic>{};
      final pg =
          content['pagination'] is Map
              ? Map<String, dynamic>.from(content['pagination'] as Map)
              : <String, dynamic>{};
      for (final e in (content['list'] as List? ?? [])) {
        if (e is Map && matches(e)) {
          return (hit: Map<String, dynamic>.from(e), hasNext: false);
        }
      }
      return (hit: null, hasNext: pg['has_next'] == true);
    }

    Map<String, dynamic>? hit;
    try {
      // 1) cheap lookups: by product_id filter, then by search term
      hit = (await fetch('Regular Order', 1, {'product_id': stored})).hit;
      hit ??= (await fetch('Regular Order', 1, {'search_term': stored})).hit;
      // 2) the list API may not search by spu_id → scan the pages
      for (final order in const ['Regular Order', 'Preorder']) {
        if (hit != null) break;
        for (var page = 1; page <= 20 && hit == null; page++) {
          if (!mounted || _product?['id'] != stored) return;
          final r = await fetch(order, page, const {});
          hit = r.hit;
          if (!r.hasNext) break;
        }
      }
    } catch (_) {}
    if (!mounted || _product?['id'] != stored) return; // user changed product
    final name = (hit?['product_name'] ?? '').toString();
    final ap =
        hit?['active_price'] is Map
            ? Map<String, dynamic>.from(hit!['active_price'] as Map)
            : <String, dynamic>{};
    setState(() {
      _product = {
        // the real product_id (hyviun: stored value was the spu_id)
        'id': (hit?['product_id'] ?? stored).toString(),
        'name': name.isEmpty ? stored : name, // fall back to the id
        'spu_id': (ap['spu_id'] ?? _product!['spu_id'] ?? '').toString(),
      };
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  List<(String, String)> get _typeOptions =>
      _types
          .where((t) => t.$2 != 'cattle' || _businessType == 'velon')
          .toList();

  void _setBusiness(String b) {
    if (_saving) return;
    setState(() {
      _businessType = b;
      _uploadedUrl = null; // different upload endpoint per business type
      _product = null; // product list differs per business type
      if (b != 'velon' && _type == 'cattle') _type = null;
    });
  }

  Future<void> _pickImage() async {
    FocusScope.of(context).unfocus();
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imgBytes = bytes;
        _imgName = x.name;
        _uploadedUrl = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not pick image');
    }
  }

  /// multipart (image, file, employee_id) → returns `image_url`
  Future<String> _uploadImage(String employeeId) async {
    final url = _businessType == 'velon' ? _imgUploadVelon : _imgUploadHyviun;
    final name = _imgName.isEmpty ? 'notification.jpg' : _imgName;
    final req = http.MultipartRequest('POST', Uri.parse(url));
    req.fields['employee_id'] = employeeId;
    req.files.add(
      http.MultipartFile.fromBytes('image', _imgBytes!, filename: name),
    );
    req.files.add(
      http.MultipartFile.fromBytes('file', _imgBytes!, filename: name),
    );

    final streamed = await req.send();
    final raw = await streamed.stream.bytesToString();
    if (streamed.statusCode != 200) {
      throw Exception('Image upload failed (HTTP ${streamed.statusCode})');
    }
    final a = raw.indexOf('{');
    final b = raw.lastIndexOf('}') + 1;
    final json = jsonDecode((a >= 0 && b > a) ? raw.substring(a, b) : raw);
    if (json is! Map || json['error'] == true || json['error'] == 1) {
      throw Exception(
        (json is Map ? json['message'] : null)?.toString() ??
            'Image upload failed',
      );
    }
    final imageUrl = json['image_url']?.toString() ?? '';
    if (imageUrl.isEmpty) {
      throw Exception('Upload succeeded but no image_url returned');
    }
    return imageUrl;
  }

  Future<void> _pickProduct() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _ProductPickerSheet(
            api: widget.api,
            selectedId: _product?['id'],
            businessType: _businessType, // business type chosen in this sheet
          ),
    );
    if (picked != null && mounted) {
      setState(() {
        _product = picked;
        if (_error == 'Select a product') _error = null;
      });
    }
  }

  Widget _productTile() {
    final p = _product;
    return GestureDetector(
      onTap: _pickProduct,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            const Icon(Icons.inventory_2_rounded, size: 18, color: _accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                p == null ? 'Select product' : p['name'] ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: p == null ? FontWeight.w500 : FontWeight.w700,
                  color: p == null ? _inkLighter : _ink,
                ),
              ),
            ),
            if (p != null)
              GestureDetector(
                onTap: () => setState(() => _product = null),
                child: const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(Icons.close_rounded, size: 18, color: _inkLight),
                ),
              ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 22,
              color: _inkLight,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final title = _title.text.trim();
    final content = _content.text.trim();
    if (title.isEmpty || content.isEmpty) {
      setState(() => _error = 'Title and content are required');
      return;
    }
    if (_type == 'product' && _product == null) {
      setState(() => _error = 'Select a product');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      // 1) upload image (optional)
      if (_imgBytes != null && _uploadedUrl == null) {
        setState(() => _stage = 'Uploading image…');
        final auth = await widget.api.getAuthContext();
        _uploadedUrl = await _uploadImage(auth['employee_id'] ?? '');
      }

      // 2) add notification content
      setState(() => _stage = 'Saving…');
      final editing = widget.editing;
      final vcon = <String, dynamic>{
        'title': title,
        'content': content,
        'business_type': _businessType,
      };
      if (editing != null) {
        // clone API: the original row stays untouched, a new copy is created
        vcon['clone'] = true;
        vcon['notification_id'] = editing['notification_id'];
      } else {
        vcon['action'] = 'add';
      }
      if (_type != null) vcon['type'] = _type; // type is optional
      if (_uploadedUrl != null && _uploadedUrl!.isNotEmpty) {
        vcon['image'] = _uploadedUrl;
      } else if (editing != null && _existingImage != null) {
        vcon['image'] = _existingImage; // unchanged image
      }
      if (_type == 'product' && _product != null) {
        // only product_id is sent:
        //   hyviun → the value is the spu_id
        //   velon  → the value is the product_id itself
        final pid = (_product!['id'] ?? '').toString();
        if (_businessType == 'velon') {
          vcon['product_id'] = pid;
        } else {
          final spu = (_product!['spu_id'] ?? '').toString();
          if (spu.isNotEmpty) {
            vcon['product_id'] = spu;
          } else if (editing != null && pid == _origProductId) {
            // unchanged product of a saved row: its product_id already
            // holds the spu_id
            vcon['product_id'] = pid;
          } else {
            throw Exception('This product has no SPU id. Pick another one.');
          }
        }
      }
      final res = await widget.api.callApi(
        requestTag: 'notification_content',
        vcon: vcon,
        requireAuth: true,
      );
      if (res is Map && res['error'] == true) {
        throw Exception(res['message']?.toString() ?? 'Request failed');
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _stage = '';
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ── UI ────────────────────────────────────────────────────────────────────
  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6, top: 14),
    child: Text(
      t,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: _ink,
      ),
    ),
  );

  Widget _chip(
    String label,
    bool selected,
    VoidCallback onTap, {
    bool enabled = true,
    bool compact = false,
  }) {
    final Color bg =
        !enabled ? const Color(0xFFF1F1F4) : (selected ? _accent : _surface);
    final Color borderC =
        !enabled ? const Color(0xFFE2E2E8) : (selected ? _accent : _border);
    final Color fg =
        !enabled ? const Color(0xFF9CA3AF) : (selected ? _white : _inkLight);
    final text = Text(
      label,
      maxLines: 1,
      style: TextStyle(
        fontSize: compact ? 11.5 : 12.5,
        fontWeight: FontWeight.w700,
        color: fg,
      ),
    );
    return GestureDetector(
      onTap: (_saving || !enabled) ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        alignment: compact ? Alignment.center : null,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 14,
          vertical: compact ? 9 : 10,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(compact ? 10 : 12),
          border: Border.all(color: borderC),
        ),
        child: compact ? FittedBox(fit: BoxFit.scaleDown, child: text) : text,
      ),
    );
  }

  Widget _field(
    TextEditingController c,
    String hint, {
    int maxLines = 1,
    int? maxLength,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: TextField(
        controller: c,
        enabled: !_saving,
        maxLines: maxLines,
        minLines: maxLines > 1 ? 3 : 1,
        maxLength: maxLength,
        style: const TextStyle(fontSize: 14, color: _ink),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 14, color: _inkLighter),
          border: InputBorder.none,
          counterText: '',
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
      ),
    );
  }

  Widget _existingImageTile() {
    final segs =
        Uri.tryParse(_existingImage!)?.pathSegments ?? const <String>[];
    final name = segs.isEmpty ? '' : segs.last;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          const Icon(Icons.image_rounded, size: 20, color: _accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name.isEmpty ? 'Current image' : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: _saving ? null : _pickImage,
            child: const Text('Change'),
          ),
          IconButton(
            onPressed:
                _saving ? null : () => setState(() => _existingImage = null),
            icon: const Icon(Icons.close_rounded, size: 18, color: _inkLight),
          ),
        ],
      ),
    );
  }

  Widget _imageTile() {
    if (_imgBytes == null && _existingImage != null) {
      return _existingImageTile();
    }
    if (_imgBytes == null) {
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _saving ? null : _pickImage,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.add_photo_alternate_rounded,
                size: 18,
                color: _inkLight,
              ),
              SizedBox(width: 10),
              Text(
                'Upload an image',
                style: TextStyle(fontSize: 13, color: _inkLighter),
              ),
            ],
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.memory(
              _imgBytes!,
              width: 52,
              height: 52,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _imgName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: _saving ? null : _pickImage,
            child: const Text('Change'),
          ),
          IconButton(
            onPressed:
                _saving
                    ? null
                    : () => setState(() {
                      _imgBytes = null;
                      _imgName = '';
                      _uploadedUrl = null;
                    }),
            icon: const Icon(Icons.close_rounded, size: 18, color: _inkLight),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(bottom: bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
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
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.notifications_active_rounded,
                      size: 20,
                      color: _accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.editing != null
                          ? 'Edit Notification'
                          : 'Create Notification',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: _inkLight),
                  ),
                ],
              ),
              _label('Business type'),
              Row(
                children: [
                  _chip(
                    'Hyviun',
                    _businessType == 'hyviun',
                    () => _setBusiness('hyviun'),
                  ),
                  const SizedBox(width: 8),
                  _chip(
                    'Velon',
                    _businessType == 'velon',
                    () => _setBusiness('velon'),
                  ),
                ],
              ),
              _label('Title'),
              _field(_title, 'Enter title', maxLength: 100),
              _label('Content'),
              _field(_content, 'Enter content', maxLines: 5),
              _label('Type'),
              Row(
                children: [
                  for (int i = 0; i < _typeOptions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Expanded(
                      child: _chip(
                        _typeOptions[i].$1,
                        _type == _typeOptions[i].$2,
                        () => setState(() {
                          final v = _typeOptions[i].$2;
                          // tap again on the selected type to unselect it
                          _type = _type == v ? null : v;
                          if (_type != 'product') _product = null;
                        }),
                        enabled: _typeOptions[i].$2 == 'product',
                        compact: true,
                      ),
                    ),
                  ],
                ],
              ),
              if (_type == 'product') ...[_label('Product'), _productTile()],
              _label('Image (optional)'),
              _imageTile(),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _danger,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: _white,
                    disabledBackgroundColor: _accent.withOpacity(0.6),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child:
                      _saving
                          ? Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    _white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(_stage.isEmpty ? 'Saving…' : _stage),
                            ],
                          )
                          : Text(
                            widget.editing != null ? 'Save changes' : 'Create',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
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

// ═══════════════════════════════════════════════════════════════════════════
// NEW CAMPAIGN SCREEN (selection only)
//   Tab 1 — Notification : notification_content list (search + paging).
//                          Pick one → the Audience tab unlocks.
//   Tab 2 — Audience     : audience list (search + paging). Tapping an
//                          audience opens CampaignVerifySendScreen
//                          (preview → audience summary → customers → send).
//   Sending is NOT done here any more; it lives in the verify screen.
// ═══════════════════════════════════════════════════════════════════════════
class _NewCampaignScreen extends StatefulWidget {
  final ApiService api;
  const _NewCampaignScreen({required this.api});

  @override
  State<_NewCampaignScreen> createState() => _NewCampaignScreenState();
}

class _NewCampaignScreenState extends State<_NewCampaignScreen>
    with SingleTickerProviderStateMixin {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  static const int _perPage = 20; // list paging

  late final TabController _tab;

  // ── notifications ──
  final _nSearch = TextEditingController();
  final _nScroll = ScrollController();
  Timer? _nDebounce;
  List<Map<String, dynamic>> _nList = [];
  int _nPage = 1;
  int _nReq = 0;
  bool _nHasNext = false;
  bool _nLoading = true;
  bool _nLoadingMore = false;
  String? _nError;
  Map<String, dynamic>? _selNotif;

  // ── audiences ──
  final _aSearch = TextEditingController();
  final _aScroll = ScrollController();
  Timer? _aDebounce;
  List<Map<String, dynamic>> _aList = [];
  int _aPage = 1;
  int _aReq = 0;
  bool _aHasNext = false;
  bool _aLoading = true;
  bool _aLoadingMore = false;
  String? _aError;
  Map<String, dynamic>? _selAud;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this)..addListener(() {
      if (mounted) setState(() {});
    });
    _nScroll.addListener(() {
      if (_nScroll.position.pixels >= _nScroll.position.maxScrollExtent - 200) {
        _loadNotifs(more: true);
      }
    });
    _aScroll.addListener(() {
      if (_aScroll.position.pixels >= _aScroll.position.maxScrollExtent - 200) {
        _loadAuds(more: true);
      }
    });
    _loadNotifs();
    _loadAuds();
  }

  @override
  void dispose() {
    _nDebounce?.cancel();
    _aDebounce?.cancel();
    _tab.dispose();
    _nSearch.dispose();
    _aSearch.dispose();
    _nScroll.dispose();
    _aScroll.dispose();
    super.dispose();
  }

  // ── helpers ───────────────────────────────────────────────────────────────
  String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Unwraps {content:{...}} or the top-level body and throws on error.
  Map<String, dynamic> _bodyOf(dynamic res) {
    if (res is! Map) throw Exception('Unexpected response');
    final root = Map<String, dynamic>.from(res);
    final inner =
        root['content'] is Map
            ? Map<String, dynamic>.from(root['content'] as Map)
            : root;
    if (root['error'] == true || inner['error'] == true) {
      throw Exception(
        (inner['message'] ?? root['message'] ?? 'Request failed').toString(),
      );
    }
    return inner;
  }

  Map<String, dynamic> _mapOf(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  List<Map<String, dynamic>> _listOf(dynamic v) =>
      v is List
          ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];

  String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).replaceAll('_', ' ');

  // ── load notifications ────────────────────────────────────────────────────
  Future<void> _loadNotifs({bool more = false}) async {
    if (more && (_nLoadingMore || _nLoading || !_nHasNext)) return;
    final id = ++_nReq;
    final page = more ? _nPage + 1 : 1;
    setState(() {
      if (more) {
        _nLoadingMore = true;
      } else {
        _nLoading = true;
        _nError = null;
      }
    });
    try {
      final vcon = <String, dynamic>{
        'action': 'list',
        'page': page,
        'per_page': _perPage,
      };
      final q = _nSearch.text.trim();
      if (q.isNotEmpty) vcon['search'] = q;
      final res = await widget.api.callApi(
        requestTag: 'notification_content',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted || id != _nReq) return;
      final body = _bodyOf(res);
      final data = _mapOf(body['data']);
      final list = _listOf(data['notification_content']);
      final pg = _mapOf(data['pagination']);
      setState(() {
        _nList = more ? [..._nList, ...list] : list;
        _nPage = page;
        _nHasNext = pg['has_next'] == true;
        _nLoading = false;
        _nLoadingMore = false;
      });
    } catch (e) {
      if (!mounted || id != _nReq) return;
      setState(() {
        _nLoading = false;
        _nLoadingMore = false;
        if (!more) _nError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ── load audiences ────────────────────────────────────────────────────────
  Future<void> _loadAuds({bool more = false}) async {
    if (more && (_aLoadingMore || _aLoading || !_aHasNext)) return;
    final id = ++_aReq;
    final page = more ? _aPage + 1 : 1;
    setState(() {
      if (more) {
        _aLoadingMore = true;
      } else {
        _aLoading = true;
        _aError = null;
      }
    });
    try {
      final vcon = <String, dynamic>{
        'action': 'list',
        'date_from': '2020-01-01',
        'date_to': _ymd(DateTime.now()),
        'page': page,
        'per_page': _perPage,
      };
      final q = _aSearch.text.trim();
      if (q.isNotEmpty) vcon['search'] = q;
      final res = await widget.api.callApi(
        requestTag: 'audience',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted || id != _aReq) return;
      final body = _bodyOf(res);
      final data = _mapOf(body['data']);
      final list = _listOf(data['audience']);
      final pg = _mapOf(data['pagination']);
      setState(() {
        _aList = more ? [..._aList, ...list] : list;
        _aPage = page;
        _aHasNext = pg['has_next'] == true;
        _aLoading = false;
        _aLoadingMore = false;
      });
    } catch (e) {
      if (!mounted || id != _aReq) return;
      setState(() {
        _aLoading = false;
        _aLoadingMore = false;
        if (!more) _aError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ── navigation ────────────────────────────────────────────────────────────
  /// The Audience tab is only reachable once a notification is selected.
  void _goTab(int i) {
    if (i == 1 && _selNotif == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Select a notification first')),
        );
      return;
    }
    _tab.animateTo(i);
  }

  /// Audience tapped → straight to the Verify & send screen.
  Future<void> _openVerify(Map<String, dynamic> a) async {
    final n = _selNotif;
    if (n == null) {
      _goTab(0);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _selAud = a);
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder:
            (_) => CampaignVerifySendScreen(
              api: widget.api,
              notification: n,
              audience: a,
            ),
      ),
    );
    if (!mounted) return;
    if (sent == true) {
      Navigator.pop(context, true); // campaign sent → back to the dashboard
    }
  }

  // ── small UI pieces ───────────────────────────────────────────────────────
  Widget _pill(String t, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      t,
      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg),
    ),
  );

  Widget _center(String msg, {VoidCallback? onRetry}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            msg,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _inkLight),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );

  Widget _spinner() => const Center(
    child: SizedBox(
      width: 26,
      height: 26,
      child: CircularProgressIndicator(
        strokeWidth: 2.5,
        valueColor: AlwaysStoppedAnimation<Color>(_accent),
      ),
    ),
  );

  Widget _footerSpinner() => const Padding(
    padding: EdgeInsets.all(14),
    child: Center(
      child: SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );

  Widget _searchBox(
    TextEditingController c,
    String hint,
    VoidCallback onChanged,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
    child: TextField(
      controller: c,
      onChanged: (_) => onChanged(),
      style: const TextStyle(fontSize: 14, color: _ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: _inkLight, fontSize: 14),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: _inkLight,
          size: 20,
        ),
        filled: true,
        fillColor: _white,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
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
          borderSide: const BorderSide(color: _accent),
        ),
      ),
    ),
  );

  BoxDecoration _cardDeco(bool selected) => BoxDecoration(
    color: selected ? _accentSoft : _white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(
      color: selected ? _accent : _border,
      width: selected ? 1.5 : 1,
    ),
  );

  // ── tab 1: notifications ──────────────────────────────────────────────────
  Widget _notifCard(Map<String, dynamic> n) {
    final title = (n['title'] ?? '').toString();
    final content = (n['content'] ?? '').toString();
    final type = (n['type'] ?? '').toString();
    final app = (n['business_type'] ?? '').toString();
    final selected =
        identical(n, _selNotif) ||
        (_selNotif != null &&
            (_selNotif!['notification_id'] ?? _selNotif!['id']) != null &&
            (_selNotif!['notification_id'] ?? _selNotif!['id']) ==
                (n['notification_id'] ?? n['id']));
    return GestureDetector(
      onTap: () => setState(() => _selNotif = n),
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: _cardDeco(selected),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.isEmpty ? 'Untitled' : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    content,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: _inkLight,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (type.isNotEmpty)
                        _pill(_cap(type), _accentSoft, _accent),
                      if (app.isNotEmpty) _pill(_cap(app), _surface, _inkLight),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? _accent : _inkLighter,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _notifTab() {
    return Column(
      children: [
        _searchBox(_nSearch, 'Search notifications', () {
          _nDebounce?.cancel();
          _nDebounce = Timer(
            const Duration(milliseconds: 450),
            () => _loadNotifs(),
          );
        }),
        Expanded(
          child:
              _nLoading
                  ? _spinner()
                  : _nError != null
                  ? _center(_nError!, onRetry: _loadNotifs)
                  : _nList.isEmpty
                  ? _center('No notifications found')
                  : ListView.builder(
                    controller: _nScroll,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: _nList.length + (_nLoadingMore ? 1 : 0),
                    itemBuilder:
                        (_, i) =>
                            i >= _nList.length
                                ? _footerSpinner()
                                : _notifCard(_nList[i]),
                  ),
        ),
      ],
    );
  }

  // ── tab 2: audience ───────────────────────────────────────────────────────
  Widget _audCard(Map<String, dynamic> a) {
    final name = (a['audience_name'] ?? '').toString();
    final audId = (a['audience_id'] ?? '').toString();
    final statement = (a['filter_statement'] ?? '').toString();
    final selected =
        _selAud != null &&
        audId.isNotEmpty &&
        (_selAud!['audience_id'] ?? '').toString() == audId;
    return GestureDetector(
      onTap: () => _openVerify(a),
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: _cardDeco(selected),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: selected ? _white : _accentSoft,
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(Icons.groups_rounded, size: 21, color: _accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? 'Untitled audience' : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  if (statement.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      statement,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _inkLight,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(
                Icons.chevron_right_rounded,
                color: _inkLighter,
                size: 22,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _audienceTab() {
    final n = _selNotif;
    return Column(
      children: [
        // the notification this campaign is built with
        if (n != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.notifications_active_rounded,
                  size: 16,
                  color: _accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    (n['title'] ?? '').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        _searchBox(_aSearch, 'Search audience', () {
          _aDebounce?.cancel();
          _aDebounce = Timer(
            const Duration(milliseconds: 450),
            () => _loadAuds(),
          );
        }),
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 0, 18, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Tap an audience to verify and send',
              style: TextStyle(fontSize: 12, color: _inkLight),
            ),
          ),
        ),
        Expanded(
          child:
              _aLoading
                  ? _spinner()
                  : _aError != null
                  ? _center(_aError!, onRetry: _loadAuds)
                  : _aList.isEmpty
                  ? _center('No audiences found')
                  : ListView.builder(
                    controller: _aScroll,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: _aList.length + (_aLoadingMore ? 1 : 0),
                    itemBuilder:
                        (_, i) =>
                            i >= _aList.length
                                ? _footerSpinner()
                                : _audCard(_aList[i]),
                  ),
        ),
      ],
    );
  }

  // ── step header (replaces TabBar so the locked tab can be blocked) ───────
  Widget _stepHeader() {
    Widget item(int i, String label, bool done, bool locked) {
      final on = _tab.index == i;
      final color = on ? _accent : (locked ? _inkLighter : _inkLight);
      return Expanded(
        child: InkWell(
          onTap: () => _goTab(i),
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: on ? _accent : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (done)
                  Icon(Icons.check_circle_rounded, size: 15, color: color)
                else if (locked)
                  Icon(Icons.lock_outline_rounded, size: 14, color: color),
                if (done || locked) const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            item(0, 'Notification', _selNotif != null, false),
            item(1, 'Audience', false, _selNotif == null),
          ],
        ),
        Container(height: 1, color: _border),
      ],
    );
  }

  // ── bottom bar (only on the Notification tab) ─────────────────────────────
  Widget _bottomBar() {
    final n = _selNotif;
    final label = n == null ? 'Select a notification' : 'Next: choose audience';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(top: BorderSide(color: _border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (n != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.notifications_active_rounded,
                      size: 14,
                      color: _inkLight,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        (n['title'] ?? '').toString(),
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
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: n == null ? null : () => _goTab(1),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: _white,
                  disabledBackgroundColor: _border,
                  disabledForegroundColor: _inkLight,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: _ink),
        title: const Text(
          'New campaign',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(49),
          child: _stepHeader(),
        ),
      ),
      body: TabBarView(
        controller: _tab,
        // swiping to the Audience tab is blocked until a notification is picked
        physics:
            _selNotif == null ? const NeverScrollableScrollPhysics() : null,
        children: [_notifTab(), _audienceTab()],
      ),
      bottomNavigationBar: _tab.index == 0 ? _bottomBar() : null,
    );
  }
}

/// Product picker (bottom sheet) for the Create notification sheet.
/// get_app_product_list — search + 20 per page, loads more on scroll.
/// Pops with {'id': product_id, 'name': product_name, 'spu_id': spu_id}.
class _ProductPickerSheet extends StatefulWidget {
  final ApiService api;
  final String? selectedId;
  final String businessType; // 'hyviun' / 'velon' from the create sheet
  const _ProductPickerSheet({
    required this.api,
    required this.businessType,
    this.selectedId,
  });

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const int _perPage = 20;

  final _searchCtrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  List<Map<String, dynamic>> _items = [];
  int _page = 1;
  int _total = 0;
  bool _hasNext = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _reqId = 0;

  // filters (get_app_product_list: order_type / type)
  static const List<(String, String)> _orderTypes = [
    ('Regular Order', 'Regular Order'),
    ('Preorder', 'Preorder'),
  ];
  static const List<(String, String)> _types = [
    ('All', ''),
    ('Regular', 'Regular'),
    ('Deals', 'Deals'),
    ('Package', 'Package'),
    ('Combo', 'Combo'),
  ];
  String _orderType = 'Regular Order';
  String _type = ''; // '' = all

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
        _load(more: true);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _today() {
    final d = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () => _load());
  }

  Future<void> _load({bool more = false}) async {
    if (more && (_loadingMore || _loading || !_hasNext)) return;
    final id = ++_reqId;
    final page = more ? _page + 1 : 1;
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    try {
      final dynamic res = await widget.api.callApi(
        requestTag: 'get_app_product_list',
        vcon: {
          'order_type': _orderType,
          'business_type': widget.businessType,
          'type': _type,
          'search_term': _searchCtrl.text.trim(),
          'current_date': _today(),
          'page': page,
          'per_page': _perPage,
        },
        requireAuth: true,
      );
      if (!mounted || id != _reqId) return;
      final content =
          (res is Map && res['content'] is Map)
              ? Map<String, dynamic>.from(res['content'] as Map)
              : <String, dynamic>{};
      if (content['error'] == true) {
        throw Exception(content['message']?.toString() ?? 'Request failed');
      }
      final list = List<Map<String, dynamic>>.from(
        (content['list'] as List? ?? []).map(
          (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
      final pg =
          content['pagination'] is Map
              ? Map<String, dynamic>.from(content['pagination'] as Map)
              : <String, dynamic>{};
      setState(() {
        _items = more ? [..._items, ...list] : list;
        _page = page;
        _total = int.tryParse('${pg['total_records'] ?? 0}') ?? 0;
        _hasNext = pg['has_next'] == true;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || id != _reqId) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (!more) _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String _price(dynamic v) {
    final n = num.tryParse('${v ?? ''}');
    if (n == null) return '';
    return '₹${n % 1 == 0 ? n.toInt() : n}';
  }

  Widget _badge(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? _accent : _white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? _accent : _border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? _white : _inkLight,
          ),
        ),
      ),
    );
  }

  Widget _filterBadges() {
    Widget row(
      List<(String, String)> opts,
      String cur,
      void Function(String) set,
    ) {
      return SizedBox(
        height: 34,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            for (final o in opts)
              _badge(o.$1, cur == o.$2, () {
                if (cur == o.$2) return;
                setState(() => set(o.$2));
                _load();
              }),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          row(_orderTypes, _orderType, (v) => _orderType = v),
          const SizedBox(height: 6),
          row(_types, _type, (v) => _type = v),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> p) {
    final id = (p['product_id'] ?? '').toString();
    final name = (p['product_name'] ?? '').toString();
    final ap =
        p['active_price'] is Map
            ? Map<String, dynamic>.from(p['active_price'] as Map)
            : <String, dynamic>{};
    final spu = (ap['spu_id'] ?? '').toString();
    final price = _price(ap['nativer_price']);
    final mrp = _price(ap['mrp_price']);
    final selected = id == widget.selectedId;

    return GestureDetector(
      onTap:
          () => Navigator.pop(context, {'id': id, 'name': name, 'spu_id': spu}),
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? _accentSoft : _white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? _accent : _border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  if ((p['type'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      (p['type'] ?? '').toString(),
                      style: const TextStyle(fontSize: 11.5, color: _inkLight),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (price.isNotEmpty)
                  Text(
                    price,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _accent,
                    ),
                  ),
                if (mrp.isNotEmpty && mrp != price)
                  Text(
                    mrp,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: _inkLight,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
              ],
            ),
            if (selected) ...[
              const SizedBox(width: 8),
              const Icon(Icons.check_circle_rounded, color: _accent, size: 20),
            ],
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            valueColor: AlwaysStoppedAnimation<Color>(_accent),
          ),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: _inkLight),
              ),
              const SizedBox(height: 10),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(
        child: Text(
          'No products found',
          style: TextStyle(fontSize: 13, color: _inkLight),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      itemBuilder: (_, i) {
        if (i >= _items.length) {
          return const Padding(
            padding: EdgeInsets.all(14),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        return _row(_items[i]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        height: h * 0.8,
        decoration: const BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _total > 0
                          ? 'Select product · $_total'
                          : 'Select product',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: _inkLight),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: TextField(
                controller: _searchCtrl,
                onChanged: _onSearch,
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: InputDecoration(
                  hintText: 'Search products',
                  hintStyle: const TextStyle(color: _inkLight, fontSize: 14),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: _inkLight,
                    size: 20,
                  ),
                  filled: true,
                  fillColor: _white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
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
                    borderSide: const BorderSide(color: _accent),
                  ),
                ),
              ),
            ),
            _filterBadges(),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }
}

/// Bottom filter sheet for the Audience tab.
/// Left: filter title ("Employee"). Right: the options (employees from
/// get_employees, same API as expense_add_screen) with search.
/// Pops with {'id': ..., 'name': ...}; id == null means "All employees".
class _AudienceFilterSheet extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> employeesFuture;
  final String? selectedId;
  const _AudienceFilterSheet({
    required this.employeesFuture,
    required this.selectedId,
  });

  @override
  State<_AudienceFilterSheet> createState() => _AudienceFilterSheetState();
}

class _AudienceFilterSheetState extends State<_AudienceFilterSheet> {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  String? _selId;
  String? _selName;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _selId = widget.selectedId;
  }

  String _nameOf(Map<String, dynamic> e) =>
      (e['employee_name'] ?? e['name'] ?? '').toString();
  String _idOf(Map<String, dynamic> e) => (e['employee_id'] ?? '').toString();

  Widget _option(String label, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? _accent : _ink,
                ),
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle_rounded, size: 20, color: _accent)
            else
              const Icon(
                Icons.radio_button_unchecked_rounded,
                size: 20,
                color: _inkLighter,
              ),
          ],
        ),
      ),
    );
  }

  Widget _rightPane() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: widget.employeesFuture,
      builder: (_, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation<Color>(_accent),
              ),
            ),
          );
        }
        if (snap.hasError) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Could not load employees.\nClose and try again.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: _inkLight),
              ),
            ),
          );
        }
        final all = snap.data ?? [];
        final q = _q.trim().toLowerCase();
        final list =
            q.isEmpty
                ? all
                : all
                    .where((e) => _nameOf(e).toLowerCase().contains(q))
                    .toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Container(
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _border),
                ),
                child: TextField(
                  onChanged: (v) => setState(() => _q = v),
                  style: const TextStyle(fontSize: 13.5, color: _ink),
                  decoration: const InputDecoration(
                    hintText: 'Search employee',
                    hintStyle: TextStyle(fontSize: 13.5, color: _inkLighter),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: _inkLight,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  if (q.isEmpty)
                    _option(
                      'All employees',
                      _selId == null,
                      () => setState(() {
                        _selId = null;
                        _selName = null;
                      }),
                    ),
                  for (final e in list)
                    if (_idOf(e).isNotEmpty)
                      _option(
                        _nameOf(e),
                        _selId == _idOf(e),
                        () => setState(() {
                          _selId = _idOf(e);
                          _selName = _nameOf(e);
                        }),
                      ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.65,
      decoration: const BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 6, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Filters',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: _inkLight),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: _border),
            Expanded(
              child: Row(
                children: [
                  // Left: filter title
                  Container(
                    width: 110,
                    color: _surface,
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          decoration: const BoxDecoration(
                            color: _white,
                            border: Border(
                              left: BorderSide(color: _accent, width: 3),
                            ),
                          ),
                          child: const Text(
                            'Employee',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: _accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const VerticalDivider(width: 1, color: _border),
                  // Right: options
                  Expanded(child: _rightPane()),
                ],
              ),
            ),
            const Divider(height: 1, color: _border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          () => Navigator.pop(context, <String, String?>{
                            'id': null,
                            'name': null,
                          }),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _inkLight,
                        side: const BorderSide(color: _border),
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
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
                      onPressed:
                          () => Navigator.pop(context, <String, String?>{
                            'id': _selId,
                            'name': _selName,
                          }),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: _white,
                        elevation: 0,
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Apply',
                        style: TextStyle(fontWeight: FontWeight.w800),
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
}

// ═══════════════════════════════════════════════════════════════════════════
// ADD AUDIENCE SHEET
//   Step 1 — same filter sheet as Smart Reach (left rail + right pane),
//            with a "Next" button instead of "Apply Filters".
//   Step 2 — Next calls get_notification_audience (get_audience), takes
//            statement.statement as the filter_statement, asks for the
//            audience name and creates it with the `audience` API (add).
// ═══════════════════════════════════════════════════════════════════════════

class _AudienceBuilderSheet extends StatefulWidget {
  final ApiService api;

  /// When set, edits this audience row. Saving calls the clone API and
  /// creates a new audience; the original is not changed.
  final Map<String, dynamic>? editing;
  const _AudienceBuilderSheet({required this.api, this.editing});

  @override
  State<_AudienceBuilderSheet> createState() => _AudienceBuilderSheetState();
}

class _AudienceBuilderSheetState extends State<_AudienceBuilderSheet> {
  ApiService get _api => widget.api;
  SmartReachFilters _f =
      SmartReachFilters(); // rebuilt from saved filters in edit mode

  int _resetGen = 0;
  final ScrollController _scroll = ScrollController(); // right pane
  final GlobalKey _noOrdersRowKey = GlobalKey();
  final GlobalKey _daysRowKey = GlobalKey();
  final TextEditingController _nameCtrl = TextEditingController();

  int _rail = 0; // selected rail item
  int _step = 0; // 0 = filters, 1 = name + create
  String? _sheetError; // message shown above the footer
  String? _nameError;
  bool _checking = false; // get_audience in flight (Next)
  bool _saving = false; // add audience in flight (Create)

  // result of get_audience (step 1)
  String _statement = ''; // statement.statement → filter_statement
  String _headline = '';
  int _audienceSize = 0;
  Map<String, dynamic> _filtersJson = {}; // every applied filter → filters
  bool _sizeUnknown = false; // edit mode, filters not re-checked yet

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _nameCtrl.text = (e['audience_name'] ?? '').toString();
      _statement = (e['filter_statement'] ?? '').toString();
      if (e['filters'] is Map) {
        _filtersJson = Map<String, dynamic>.from(e['filters'] as Map);
      }
      _sizeUnknown = true;
      _step = 0; // open on the (pre-filled) filter step; Next → name step
      try {
        _f = SmartReachFilters.fromVcon(_filtersJson);
      } catch (_) {
        _f = SmartReachFilters(); // unreadable filters: start empty
      }
      _hydrateLabels(_f); // saved filters hold ids only → fetch the names
    }
  }

  /// fromVcon() only knows ids, so every chip would show "PCID_00014" etc.
  /// Look the names up with the same loaders the dropdowns use and swap
  /// them in. Anything not found keeps its id.
  Future<void> _hydrateLabels(SmartReachFilters f) async {
    // get_product_with_price has 1100+ rows and no id filter, so product ids
    // are resolved through get_app_product_list's exact `product_id` filter.
    final idCache = <String, Future<SrLookup?>>{};
    Future<SrLookup?> productById(String id) => idCache.putIfAbsent(
      id,
      () async {
        try {
          final bt = await _businessType();
          final dynamic res = await _api.callApi(
            requestTag: 'get_app_product_list',
            vcon: {
              'order_type': 'Regular Order',
              if (bt.isNotEmpty) 'business_type': bt,
              'type': '',
              'search_term': '',
              'product_id': id,
              'current_date': DateTime.now().toIso8601String().substring(0, 10),
              'page': 1,
              'per_page': 20,
            },
            requireAuth: true,
          );
          final c =
              (res is Map && res['content'] is Map)
                  ? Map<String, dynamic>.from(res['content'] as Map)
                  : <String, dynamic>{};
          for (final e in (c['list'] as List? ?? [])) {
            if (e is Map && '${e['product_id']}' == id) {
              final n = (e['product_name'] ?? '').toString();
              if (n.isNotEmpty) return SrLookup(id: id, label: n);
            }
          }
        } catch (_) {}
        return null;
      },
    );

    Future<Map<String, SrLookup>> resolve(
      List<SrLookup> items,
      SrLoader loader, {
      Future<SrLookup?> Function(String id)? byId,
    }) async {
      final pending = {
        for (final i in items)
          if (i.label == i.id) i.id,
      };
      final found = <String, SrLookup>{};
      if (pending.isEmpty) return found;
      try {
        // 1) exact lookup by id (products)
        if (byId != null) {
          final ids = pending.toList().take(30).toList();
          final hits = await Future.wait(ids.map(byId));
          for (var k = 0; k < ids.length; k++) {
            final h = hits[k];
            if (h != null) {
              found[ids[k]] = h;
              pending.remove(ids[k]);
            }
          }
        }
        // 2) anything left: search by the id itself
        for (final id in pending.toList().take(10)) {
          final (list, _) = await loader(id, 1);
          for (final it in list) {
            if (it.id == id) {
              found[id] = it;
              pending.remove(id);
              break;
            }
          }
        }
        // 3) last resort: walk the list pages (cached lists end on page 1)
        for (var page = 1; page <= 15 && pending.isNotEmpty; page++) {
          final (list, hasNext) = await loader('', page);
          for (final it in list) {
            if (pending.remove(it.id)) found[it.id] = it;
          }
          if (!hasNext) break;
        }
      } catch (_) {}
      return found;
    }

    List<SrLookup> apply(List<SrLookup> cur, Map<String, SrLookup> m) => [
      for (final i in cur)
        m[i.id] ?? i, // use the *current* list (user may have edited)
    ];

    final cats = _loadCategories;
    final prods = _loadProducts;
    final r = await Future.wait([
      resolve(f.productCategories, cats), // 0
      resolve(f.qsProducts, _loadQsProducts), // 1
      resolve(f.productVariants, prods, byId: productById), // 2
      resolve(f.productBought, prods, byId: productById), // 3
      resolve(f.productNotBought, prods, byId: productById), // 4
      resolve(f.categoryBought, cats), // 5
      resolve(f.categoryNotBought, cats), // 6
      resolve(f.boughtTogether.products, prods, byId: productById), // 7
      resolve(f.notifProductIds, prods, byId: productById), // 8
      resolve(f.clusters, _loadClusters), // 9
      resolve(f.teams, _loadTeams), // 10
    ]);
    if (!mounted || !identical(f, _f)) return; // sheet closed / filters reset
    setState(() {
      f.productCategories = apply(f.productCategories, r[0]);
      f.qsProducts = apply(f.qsProducts, r[1]);
      f.productVariants = apply(f.productVariants, r[2]);
      f.productBought = apply(f.productBought, r[3]);
      f.productNotBought = apply(f.productNotBought, r[4]);
      f.categoryBought = apply(f.categoryBought, r[5]);
      f.categoryNotBought = apply(f.categoryNotBought, r[6]);
      f.boughtTogether.products = apply(f.boughtTogether.products, r[7]);
      f.notifProductIds = apply(f.notifProductIds, r[8]);
      f.clusters = apply(f.clusters, r[9]);
      f.teams = apply(f.teams, r[10]);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  /// Any change clears the old validation message.
  @override
  void setState(VoidCallback fn) {
    _sheetError = null;
    super.setState(fn);
  }

  // ── API helpers ─────────────────────────────────────────────────────────
  String? _apiError(dynamic res) {
    if (res is! Map) return null;
    if (res['error'] == true) {
      return res['message']?.toString() ?? 'Request failed';
    }
    final c = res['content'];
    if (c is Map && c['error'] == true) {
      return c['message']?.toString() ?? 'Request failed';
    }
    return null;
  }

  Map<String, dynamic> _contentOf(dynamic res) {
    if (res is Map && res['content'] is Map) {
      return Map<String, dynamic>.from(res['content'] as Map);
    }
    return res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
  }

  int? _asInt(dynamic v) =>
      v == null ? null : (int.tryParse('$v') ?? double.tryParse('$v')?.toInt());

  // ── Next: validate → get_audience → statement ───────────────────────────
  Future<void> _next() async {
    if (_checking) return;
    FocusScope.of(context).unfocus();
    final err =
        _f.validate() ??
        (_f.totalCount == 0
            ? 'Pick at least one filter to build an audience'
            : null);
    if (err != null) {
      setState(() => _sheetError = err);
      return;
    }
    setState(() => _checking = true);
    try {
      final vcon = _f.toVcon(page: 1, perPage: 20);
      final dynamic res = await _api.callApi(
        requestTag: 'get_notification_audience',
        vcon: vcon,
        requireAuth: true,
      );
      final apiErr = _apiError(res);
      if (apiErr != null) throw Exception(apiErr);

      final content = _contentOf(res);
      final st =
          content['statement'] is Map
              ? Map<String, dynamic>.from(content['statement'] as Map)
              : <String, dynamic>{};
      final text = (st['statement'] ?? '').toString().trim();
      if (text.isEmpty) {
        throw Exception(
          'Could not build the filter statement for these filters',
        );
      }
      final pg =
          content['pagination'] is Map
              ? Map<String, dynamic>.from(content['pagination'] as Map)
              : <String, dynamic>{};
      final size =
          _asInt(st['audience_size']) ?? _asInt(pg['total_records']) ?? 0;

      // every applied filter, without the request-only keys
      final filters =
          Map<String, dynamic>.from(vcon)
            ..remove('action')
            ..remove('page')
            ..remove('per_page');

      if (!mounted) return;
      setState(() {
        _statement = text;
        _headline = (st['headline'] ?? '').toString();
        _audienceSize = size;
        _sizeUnknown = false;
        _filtersJson = filters;
        _checking = false;
        _step = 1;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _sheetError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ── Create Audience ─────────────────────────────────────────────────────
  Future<void> _create() async {
    if (_saving) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Enter an audience name');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _nameError = null;
    });
    try {
      final editing = widget.editing;
      final dynamic res = await _api.callApi(
        requestTag: 'audience',
        vcon: {
          if (editing != null) ...{
            'clone': true,
            'audience_id': editing['audience_id'],
          } else
            'action': 'add',
          'audience_name': name,
          'filter_statement': _statement,
          'filters': _filtersJson,
        },
        requireAuth: true,
      );
      final apiErr = _apiError(res);
      if (apiErr != null) throw Exception(apiErr);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _sheetError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _resetAll() {
    setState(() {
      _f.reset();
      _resetGen++;
    });
  }

  /// Runs [change] inside setState while keeping the widget behind [key] at
  /// the same place on screen. Clearing filters / showing the banner changes
  /// the height of the cards above, which would otherwise make the page jump.
  void _keepAnchor(GlobalKey key, VoidCallback change) {
    double? yOf() {
      final ro = key.currentContext?.findRenderObject();
      if (ro is RenderBox && ro.attached) {
        return ro.localToGlobal(Offset.zero).dy;
      }
      return null;
    }

    final before = yOf();
    setState(change);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final after = yOf();
      if (before == null || after == null || !_scroll.hasClients) return;
      final d = after - before;
      if (d.abs() > 0.5) {
        final target = (_scroll.offset + d).clamp(
          0.0,
          _scroll.position.maxScrollExtent,
        );
        _scroll.jumpTo(target.toDouble());
      }
    });
  }

  int _linkGen = 0; // rebuilds Min Purchase Days / New Customer Days fields

  // ── option lists ────────────────────────────────────────────────────────
  static const _groups = [
    SrOption(
      '1',
      'Premium',
      icon: Icons.workspace_premium_rounded,
      color: SR.amber,
    ),
    SrOption('2', 'Elite', icon: Icons.star_rounded, color: SR.accentDeep),
    SrOption('3', 'Starter', icon: Icons.emoji_objects_rounded, color: SR.cyan),
  ];
  static const _freqBands = [
    SrOption('daily', 'Daily', icon: Icons.today_rounded, color: SR.success),
    SrOption(
      'weekly',
      'Weekly',
      icon: Icons.date_range_rounded,
      color: SR.accent,
    ),
    SrOption(
      'monthly',
      'Monthly',
      icon: Icons.calendar_month_rounded,
      color: SR.violet,
    ),
    SrOption(
      'occasional',
      'Occasional',
      icon: Icons.hourglass_bottom_rounded,
      color: SR.amber,
    ),
  ];
  static const _customerTypes = [
    SrOption('regular', 'Regular'),
    SrOption('combo', 'Combo'),
    SrOption('package', 'Package'),
  ];
  static const _categoryTypes = [
    SrOption('all', 'All Cat'),
    SrOption('milk', 'Milk'),
    SrOption('non_milk', 'Non-milk'),
    SrOption('specific', 'Specific'),
    SrOption('combo', 'Combo'),
  ];
  static const _dayPatterns = [
    SrOption('sunday', 'Sunday', icon: Icons.wb_sunny_rounded, color: SR.amber),
    SrOption(
      'saturday',
      'Saturday',
      icon: Icons.nightlight_round,
      color: SR.violet,
    ),
    SrOption(
      'weekend',
      'Weekend',
      icon: Icons.weekend_rounded,
      color: SR.accent,
    ),
    SrOption('weekday', 'Weekday', icon: Icons.work_rounded, color: SR.teal),
    SrOption(
      'month_start',
      'Month start (1–5)',
      icon: Icons.first_page_rounded,
      color: SR.success,
    ),
    SrOption(
      'month_end',
      'Month end (25+)',
      icon: Icons.last_page_rounded,
      color: SR.rose,
    ),
  ];
  static const _quantityOps = [
    SrOption('gt', '>'),
    SrOption('gte', '≥'),
    SrOption('lt', '<'),
    SrOption('lte', '≤'),
    SrOption('eq', '='),
  ];
  static const _trends = [
    SrOption(
      'increasing',
      'Increasing',
      icon: Icons.trending_up_rounded,
      color: SR.success,
    ),
    SrOption(
      'decreasing',
      'Decreasing',
      icon: Icons.trending_down_rounded,
      color: SR.danger,
    ),
  ];
  static const _signals = [
    SrOption('same_order', 'Same order'),
    SrOption('same_day', 'Same day'),
    SrOption('3_days', '≤ 3 days'),
    SrOption('7_days', '≤ 7 days'),
  ];

  // ── lookup loaders ──────────────────────────────────────────────────────
  List<SrLookup>? _categoryCache;
  Future<(List<SrLookup>, bool)> _loadCategories(
    String search,
    int page,
  ) async {
    if (page > 1) return (const <SrLookup>[], false);
    if (_categoryCache == null) {
      final res = await _api.callApi(
        requestTag: 'get_product_category_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      _categoryCache =
          (content['product_category'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e))
              .map(
                (j) => SrLookup(
                  id: j['category_id']?.toString() ?? '',
                  label: j['category_name']?.toString() ?? '',
                ),
              )
              .toList();
    }
    final t = search.toLowerCase();
    return (
      t.isEmpty
          ? _categoryCache!
          : _categoryCache!
              .where((c) => c.label.toLowerCase().contains(t))
              .toList(),
      false,
    );
  }

  /// Current business type ('hyviun' | 'velon' | '') saved by ApiService at
  /// login / toggle. Read fresh on every call so a toggle is picked up.
  Future<String> _businessType() async {
    final profile = await _api.getEmployeeProfile();
    return profile['current_business_type']?.toString().trim() ?? '';
  }

  /// QS Product dropdown (qs_product_id field ONLY).
  /// → get_quick_store_product_list_pagination
  /// Filtered by the categories picked in "Product Category" (category_id).
  Future<(List<SrLookup>, bool)> _loadQsProducts(
    String search,
    int page,
  ) async {
    final bt = await _businessType();
    final res = await _api.callApi(
      requestTag: 'get_quick_store_product_list_pagination',
      vcon: {
        'page': page,
        'per_page': 20,
        'search_term': search,
        'status_filter': 'active',
        'shelf_life_filter': const [],
        'stock_filter': const [],
        'category_id': _f.productCategories.map((e) => e.id).toList(),
        'sort_filter': 'default',
        if (bt.isNotEmpty) 'business_type': bt,
      },
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    final list =
        (content['products'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .map((j) {
              final dn = j['display_name']?.toString().trim() ?? '';
              final cat = j['category_name']?.toString() ?? '';
              return SrLookup(
                id: j['product_id']?.toString() ?? '',
                label:
                    dn.isNotEmpty ? dn : (j['product_name']?.toString() ?? ''),
                subtitle: cat.isEmpty ? null : cat,
              );
            })
            .toList();
    final pg = content['pagination'] as Map<String, dynamic>?;
    return (list, pg?['has_next_page'] == true);
  }

  /// All other product dropdowns → get_product_with_price.
  /// When [qsProducts] is non-empty, qs_product_id is sent so only the
  /// variants of those QS products are listed.
  Future<(List<SrLookup>, bool)> _loadProductsWithPrice(
    String search,
    int page, {
    List<SrLookup> qsProducts = const [],
  }) async {
    final vcon = <String, dynamic>{'page': page, 'per_page': 20};
    if (search.isNotEmpty) vcon['search'] = search;
    final bt = await _businessType();
    if (bt.isNotEmpty) vcon['business_type'] = bt;
    if (qsProducts.length == 1) {
      vcon['qs_product_id'] = qsProducts.first.id; // same as pinned request
    } else if (qsProducts.length > 1) {
      vcon['qs_product_id'] = qsProducts.map((e) => e.id).toList();
    }
    final res = await _api.callApi(
      requestTag: 'get_product_with_price',
      vcon: vcon,
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    if (content['error'] == true) {
      throw Exception(content['message']?.toString() ?? 'Failed to load');
    }
    final list =
        (content['products'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .map((j) {
              final cat = j['category_name']?.toString() ?? '';
              final status = j['listing_status']?.toString() ?? '';
              final sub = [cat, status].where((e) => e.isNotEmpty).join(' • ');
              return SrLookup(
                id: j['product_id']?.toString() ?? '',
                label: j['product_name']?.toString() ?? '',
                subtitle: sub.isEmpty ? null : sub,
              );
            })
            .toList();
    final pg = content['pagination'] as Map<String, dynamic>?;
    return (list, pg?['has_next'] == true);
  }

  // Unfiltered (bought / not bought / bought together / notif products)
  Future<(List<SrLookup>, bool)> _loadProducts(String search, int page) =>
      _loadProductsWithPrice(search, page);

  // Product Variant (product_id) — filtered by the selected QS products
  Future<(List<SrLookup>, bool)> _loadVariants(String search, int page) =>
      _loadProductsWithPrice(search, page, qsProducts: _f.qsProducts);

  List<SrLookup>? _clusterCache;
  Future<(List<SrLookup>, bool)> _loadClusters(String search, int page) async {
    if (page > 1) return (const <SrLookup>[], false);
    if (_clusterCache == null) {
      final res = await _api.callApi(
        requestTag: 'get_cluster_list',
        vcon: const {},
        requireAuth: true,
      );
      final content = res['content'] as Map<String, dynamic>? ?? {};
      _clusterCache =
          (content['clusters'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e))
              .map((j) {
                final loc = j['location']?.toString() ?? '';
                return SrLookup(
                  id: j['id']?.toString() ?? '',
                  label: j['name']?.toString() ?? '',
                  subtitle: loc.isEmpty ? null : loc,
                );
              })
              .toList();
    }
    final t = search.toLowerCase();
    return (
      t.isEmpty
          ? _clusterCache!
          : _clusterCache!
              .where(
                (c) =>
                    c.label.toLowerCase().contains(t) ||
                    (c.subtitle?.toLowerCase().contains(t) ?? false),
              )
              .toList(),
      false,
    );
  }

  Future<(List<SrLookup>, bool)> _loadTeams(String search, int page) async {
    final res = await _api.callApi(
      requestTag: 'get_team',
      vcon: {
        'page': page,
        'per_page': 20,
        'search': search,
        'sort_by': 'created_at',
        'sort_order': 'DESC',
      },
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    final list =
        (content['teams'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .map(
              (j) => SrLookup(
                id: j['team_id']?.toString() ?? '',
                label: j['team_name']?.toString() ?? '',
              ),
            )
            .toList();
    final pg = content['pagination'] as Map<String, dynamic>?;
    return (list, pg?['has_next_page'] == true);
  }

  Widget _noOrdersBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SR.warningSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SR.warning.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: SR.warning, size: 18),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'No-orders filters are active. Purchase filters are disabled '
              '(the API rejects the combination).',
              style: TextStyle(fontSize: 12, color: SR.ink, height: 1.35),
            ),
          ),
          TextButton(
            onPressed:
                () => setState(() {
                  _f.noOrders = false;
                  _f.noOrdersInDays = null;
                }),
            child: const Text(
              'Undo',
              style: TextStyle(color: SR.warning, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  /// Label above, control below (the sheet's right pane is narrow).
  Widget _compactRow(String label, Widget control) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [SrLabel(label), control],
    );
  }

  // 1 ── Category & Product (§5.1) ──────────────────────────────────────────
  Widget _productSection({required bool disabled}) {
    return _AudSection(
      icon: Icons.category_rounded,
      color: SR.accent,
      title: 'Category & Product',
      subtitle: 'Who bought (or skipped) what',
      count: _f.productCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Category Group'),
          _AudSegment(
            expand: true,
            options: _categoryTypes,
            selected: {if (_f.categoryType != null) _f.categoryType!},
            onTap:
                (v) => setState(
                  () => _f.categoryType = _f.categoryType == v ? null : v,
                ),
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Product Category',
            hint: 'Select categories',
            icon: Icons.category_rounded,
            color: SR.accent,
            selected: _f.productCategories,
            loader: _loadCategories,
            onChanged: (v) => setState(() => _f.productCategories = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'QS Product',
            hint: 'Search products',
            icon: Icons.inventory_2_rounded,
            color: SR.violet,
            selected: _f.qsProducts,
            loader: _loadQsProducts,
            onChanged: (v) => setState(() => _f.qsProducts = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Product Variant',
            hint: 'Search variants',
            icon: Icons.qr_code_2_rounded,
            color: SR.teal,
            selected: _f.productVariants,
            loader: _loadVariants,
            onChanged: (v) => setState(() => _f.productVariants = v),
            enabled: !disabled,
          ),
          const SrDivider(),
          _compactRow(
            'Customer Type',
            _AudSegment(
              options: _customerTypes,
              selected: _f.customerType,
              onTap:
                  (v) => setState(() {
                    _f.customerType.contains(v)
                        ? _f.customerType.remove(v)
                        : _f.customerType.add(v);
                  }),
            ),
          ),
          const SizedBox(height: 10),
          _compactRow(
            'Purchase Status',
            _AudSegment(
              options: const [
                SrOption('bought', 'Bought', color: SR.success),
                SrOption('not_bought', 'Not Bought', color: SR.danger),
              ],
              selected: {_f.purchaseStatus},
              onTap: (v) => setState(() => _f.purchaseStatus = v),
            ),
          ),
        ],
      ),
    );
  }

  // Last card ── Match settings (match_mode / purchase_status_mode)
  Widget _matchSection() {
    return _AudSection(
      icon: Icons.tune_rounded,
      color: SR.amber,
      title: 'Match Settings',
      subtitle: 'How multiple selections are matched',
      count: _f.matchCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Match Mode'),
          _AudSegment(
            expand: true,
            options: const [SrOption('any', 'Any'), SrOption('all', 'All')],
            selected: {_f.matchMode},
            onTap: (v) => setState(() => _f.matchMode = v),
          ),
          const SizedBox(height: 10),
          const SrLabel('Purchase Status Mode'),
          _AudSegment(
            expand: true,
            options: const [SrOption('any', 'Any'), SrOption('all', 'All')],
            selected: {
              if (_f.purchaseStatusMode != null) _f.purchaseStatusMode!,
            },
            onTap:
                (v) => setState(
                  () =>
                      _f.purchaseStatusMode =
                          _f.purchaseStatusMode == v ? null : v,
                ),
          ),
        ],
      ),
    );
  }

  // 2 ── Bought / Not bought (§5.2) ────────────────────────────────────────
  Widget _boughtNotBoughtSection({required bool disabled}) {
    return _AudSection(
      icon: Icons.rule_rounded,
      color: SR.accentDeep,
      title: 'Bought / Not Bought',
      subtitle: 'Explicit inclusion & exclusion lists (max 40 ids total)',
      count: _f.boughtNotBoughtCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SrLookupField(
            label: 'Products Bought',
            hint: 'Select products',
            icon: Icons.check_circle_rounded,
            color: SR.success,
            selected: _f.productBought,
            trailing: _AudAnyAll(
              value: _f.productBoughtMode,
              enabled: !disabled,
              onChanged: (v) => setState(() => _f.productBoughtMode = v),
            ),
            loader: _loadProducts,
            onChanged: (v) => setState(() => _f.productBought = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Products NOT Bought',
            hint: 'Select products',
            icon: Icons.block_rounded,
            color: SR.danger,
            selected: _f.productNotBought,
            trailing: _AudAnyAll(
              value: _f.productNotBoughtMode,
              enabled: !disabled,
              onChanged: (v) => setState(() => _f.productNotBoughtMode = v),
            ),
            loader: _loadProducts,
            onChanged: (v) => setState(() => _f.productNotBought = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Categories Bought',
            hint: 'Select categories',
            icon: Icons.check_circle_rounded,
            color: SR.teal,
            selected: _f.categoryBought,
            trailing: _AudAnyAll(
              value: _f.categoryBoughtMode,
              enabled: !disabled,
              onChanged: (v) => setState(() => _f.categoryBoughtMode = v),
            ),
            loader: _loadCategories,
            onChanged: (v) => setState(() => _f.categoryBought = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Categories NOT Bought',
            hint: 'Select categories',
            icon: Icons.block_rounded,
            color: SR.rose,
            selected: _f.categoryNotBought,
            trailing: _AudAnyAll(
              value: _f.categoryNotBoughtMode,
              enabled: !disabled,
              onChanged: (v) => setState(() => _f.categoryNotBoughtMode = v),
            ),
            loader: _loadCategories,
            onChanged: (v) => setState(() => _f.categoryNotBought = v),
            enabled: !disabled,
          ),
          const SrDivider(),
          const SrLabel('Bought date range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.boughtDateFrom,
                  last: _f.boughtDateTo,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.boughtDateFrom = d),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.boughtDateTo,
                  first: _f.boughtDateFrom,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.boughtDateTo = d),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const SrLabel('Not-bought date range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.notBoughtDateFrom,
                  last: _f.notBoughtDateTo,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.notBoughtDateFrom = d),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.notBoughtDateTo,
                  first: _f.notBoughtDateFrom,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.notBoughtDateTo = d),
                ),
              ),
            ],
          ),
          const SrDivider(),
          // ── Bought together (§5.6) ──────────────────────────────────────
          const SrLabel('Bought Together'),
          SrLookupField(
            label: 'Products (choose at least 2)',
            hint: 'Select products',
            icon: Icons.link_rounded,
            color: SR.violet,
            selected: _f.boughtTogether.products,
            loader: _loadProducts,
            onChanged: (v) => setState(() => _f.boughtTogether.products = v),
            enabled: !disabled,
          ),
          const SizedBox(height: 10),
          const SrLabel('Signal'),
          _AudSegment(
            expand: true,
            options: _signals,
            selected: {_f.boughtTogether.signal},
            onTap: (v) => setState(() => _f.boughtTogether.signal = v),
          ),
          const SizedBox(height: 10),
          const SrLabel('Min frequency'),
          SrNumField(
            key: ValueKey('bt-freq-$_resetGen'),
            hint: '1',
            isInt: true,
            value: _f.boughtTogether.minFrequency,
            onChanged:
                (v) => setState(
                  () => _f.boughtTogether.minFrequency = v?.toInt() ?? 1,
                ),
          ),
          const SizedBox(height: 10),
          const SrLabel('Match'),
          _AudSegment(
            expand: true,
            options: const [
              SrOption('any', 'Any (≥2)'),
              SrOption('all', 'All'),
            ],
            selected: {_f.boughtTogether.match},
            onTap: (v) => setState(() => _f.boughtTogether.match = v),
          ),
          const SizedBox(height: 8),
          Text(
            'Selected ids across all bought / not-bought lists: '
            '${_f.boughtNotBoughtIdCount} / 40',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: _f.boughtNotBoughtIdCount > 40 ? SR.danger : SR.inkSoft,
            ),
          ),
        ],
      ),
    );
  }

  // 3 ── Time window ───────────────────────────────────────────────────────
  Widget _windowSection() {
    return _AudSection(
      icon: Icons.date_range_rounded,
      color: SR.violet,
      title: 'Time Window',
      subtitle: 'Period the purchase is checked in',
      count: _f.windowCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Quick Range'),
          _AudSegment(
            expand: true,
            options: const [
              SrOption('1', '1 Month', color: SR.violet),
              SrOption('3', '3 Months', color: SR.violet),
              SrOption('6', '6 Months', color: SR.violet),
              SrOption('12', '12 Months', color: SR.violet),
            ],
            selected: {
              if (!_f.hasCustomRange && _f.monthsBack != null)
                '${_f.monthsBack}',
            },
            onTap:
                (v) => setState(() {
                  _f.monthsBack = int.parse(v);
                  _f.dateFrom = null;
                  _f.dateTo = null;
                }),
          ),
          const SizedBox(height: 16),
          const SrLabel('Or Custom Range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.dateFrom,
                  last: _f.dateTo,
                  onChanged:
                      (d) => setState(() {
                        _f.dateFrom = d;
                        if (d != null) _f.monthsBack = null;
                        if (!_f.hasCustomRange) _f.monthsBack ??= 3;
                      }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.dateTo,
                  first: _f.dateFrom,
                  onChanged:
                      (d) => setState(() {
                        _f.dateTo = d;
                        if (d != null) _f.monthsBack = null;
                        if (!_f.hasCustomRange) _f.monthsBack ??= 3;
                      }),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 4 ── When (§5.3) ───────────────────────────────────────────────────────
  /// Dropdown (bottom-sheet multi-select) over a fixed list of options.
  Widget _optionDropdown({
    required String label,
    required String hint,
    required IconData icon,
    required Color color,
    required List<SrLookup> all,
    required Set<String> values,
    required ValueChanged<Set<String>> onChanged,
    required bool enabled,
    bool numericSort = false,
  }) {
    return SrLookupField(
      label: label,
      hint: hint,
      icon: icon,
      color: color,
      enabled: enabled,
      selected: all.where((o) => values.contains(o.id)).toList(),
      loader: (search, page) async {
        final t = search.toLowerCase();
        return (
          page > 1
              ? const <SrLookup>[]
              : all.where((o) => o.label.toLowerCase().contains(t)).toList(),
          false,
        );
      },
      onChanged: (list) {
        final ids = list.map((e) => e.id).toList();
        if (numericSort) {
          ids.sort((x, y) => int.parse(x).compareTo(int.parse(y)));
        }
        setState(() => onChanged(ids.toSet()));
      },
    );
  }

  Widget _whenSection({required bool disabled}) {
    const weekNames = [
      'Sunday',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
    ];
    return _AudSection(
      icon: Icons.calendar_today_rounded,
      color: SR.teal,
      title: 'When (Days)',
      subtitle: 'Day-of-week, month-day patterns',
      count: _f.whenCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _optionDropdown(
            label: 'Order Day Pattern',
            hint: 'Select patterns',
            icon: Icons.event_repeat_rounded,
            color: SR.teal,
            all: [
              for (final o in _dayPatterns)
                SrLookup(id: o.value, label: o.label),
            ],
            values: _f.orderDayPattern,
            onChanged: (v) => _f.orderDayPattern = v,
            enabled: !disabled,
          ),
          const SizedBox(height: 14),
          _optionDropdown(
            label: 'Day of Week',
            hint: 'Select days',
            icon: Icons.view_week_rounded,
            color: SR.accent,
            all: [
              for (var i = 0; i < 7; i++)
                SrLookup(id: '${i + 1}', label: weekNames[i]),
            ],
            values: _f.dayOfWeek,
            onChanged: (v) => _f.dayOfWeek = v,
            enabled: !disabled,
            numericSort: true,
          ),
          const SizedBox(height: 14),
          _optionDropdown(
            label: 'Day of Month',
            hint: 'Select dates',
            icon: Icons.calendar_month_rounded,
            color: SR.violet,
            all: [
              for (var d = 1; d <= 31; d++) SrLookup(id: '$d', label: '$d'),
            ],
            values: _f.dayOfMonth,
            onChanged: (v) => _f.dayOfMonth = v,
            enabled: !disabled,
            numericSort: true,
          ),
        ],
      ),
    );
  }

  // 5 ── How often / recently (§5.4) ───────────────────────────────────────
  Widget _frequencySection({required bool disabled}) {
    Widget single(
      String label,
      String hint,
      int? value,
      ValueChanged<int?> cb, {
      bool enabled = true,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SrLabel(label),
          SrNumField(
            key: ValueKey('$label-$_resetGen'),
            hint: hint,
            value: value,
            enabled: enabled,
            onChanged: (v) => setState(() => cb(v?.toInt())),
          ),
        ],
      );
    }

    return _AudSection(
      icon: Icons.timeline_rounded,
      color: SR.violet,
      title: 'How Often / How Recently',
      subtitle: 'Recency, loyalty and trend',
      count: _f.frequencyCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Purchase Frequency'),
          Opacity(
            opacity: disabled ? 0.55 : 1,
            child: IgnorePointer(
              ignoring: disabled,
              child: _AudSegment(
                expand: true,
                options: _freqBands,
                selected: _f.purchaseFrequency,
                onTap:
                    (v) => setState(() {
                      _f.purchaseFrequency.contains(v)
                          ? _f.purchaseFrequency.remove(v)
                          : _f.purchaseFrequency.add(v);
                    }),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: single(
                  'Days Since Purchase',
                  '0–3650',
                  _f.daysSincePurchase,
                  (v) => _f.daysSincePurchase = v,
                  enabled: !disabled,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: single(
                  'Min Days Since Purchase',
                  '0–3650',
                  _f.minDaysSincePurchase,
                  (v) => _f.minDaysSincePurchase = v,
                  enabled: !disabled,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const SrLabel('Last Purchase Date Range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.lastPurchaseDateFrom,
                  last: _f.lastPurchaseDateTo,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.lastPurchaseDateFrom = d),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.lastPurchaseDateTo,
                  first: _f.lastPurchaseDateFrom,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.lastPurchaseDateTo = d),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const SrLabel('First Purchase Date Range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.firstPurchaseDateFrom,
                  last: _f.firstPurchaseDateTo,
                  enabled: !disabled,
                  onChanged:
                      (d) => setState(() => _f.firstPurchaseDateFrom = d),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.firstPurchaseDateTo,
                  first: _f.firstPurchaseDateFrom,
                  enabled: !disabled,
                  onChanged: (d) => setState(() => _f.firstPurchaseDateTo = d),
                ),
              ),
            ],
          ),
          const SrDivider(),
          _AudSwitchRow(
            label: 'Repeat Customer (2+ orders)',
            value: _f.repeatCustomer,
            enabled: !disabled,
            onChanged: (v) => setState(() => _f.repeatCustomer = v),
          ),
          const SrDivider(),
          _compactRow(
            'Frequency Trend',
            Opacity(
              opacity: disabled ? 0.55 : 1,
              child: IgnorePointer(
                ignoring: disabled,
                child: _AudSegment(
                  expand: true,
                  showIcons: true,
                  options: _trends,
                  selected: {if (_f.frequencyTrend != null) _f.frequencyTrend!},
                  onTap:
                      (v) => setState(
                        () =>
                            _f.frequencyTrend =
                                _f.frequencyTrend == v ? null : v,
                      ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _compactRow(
            'Spend Trend',
            Opacity(
              opacity: disabled ? 0.55 : 1,
              child: IgnorePointer(
                ignoring: disabled,
                child: _AudSegment(
                  expand: true,
                  showIcons: true,
                  options: _trends,
                  selected: {if (_f.spendTrend != null) _f.spendTrend!},
                  onTap:
                      (v) => setState(
                        () => _f.spendTrend = _f.spendTrend == v ? null : v,
                      ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: single(
                  'Trend Days',
                  '1–180',
                  _f.trendDays,
                  (v) => _f.trendDays = v,
                  enabled: !disabled,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SrLabel('Min Change %'),
                    SrNumField(
                      key: ValueKey('mcp-$_resetGen'),
                      hint: 'e.g. 30',
                      isInt: false,
                      enabled: !disabled,
                      value: _f.minChangePct,
                      onChanged:
                          (v) =>
                              setState(() => _f.minChangePct = v?.toDouble()),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SrDivider(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SrLabel('Min Purchase Days'),
                    SrNumField(
                      key: ValueKey('mpd-$_resetGen-$_linkGen'),
                      hint: '2+',
                      value: _f.minPurchaseDays,
                      enabled: !disabled,
                      onChanged:
                          (v) =>
                              setState(() => _f.minPurchaseDays = v?.toInt()),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SrLabel('New Customer Days'),
                    SrNumField(
                      key: ValueKey('ncd-$_resetGen-$_linkGen'),
                      hint: '30',
                      value: _f.newCustomerDays,
                      enabled: !disabled,
                      onChanged:
                          (v) =>
                              setState(() => _f.newCustomerDays = v?.toInt()),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          single(
            'Subscription Ending In Days (0–365)',
            'e.g. 7',
            _f.subscriptionEndingInDays,
            (v) => _f.subscriptionEndingInDays = v,
          ),
        ],
      ),
    );
  }

  // 6 ── How much (§5.5) ───────────────────────────────────────────────────
  Widget _valueSection({required bool disabled}) {
    return _AudSection(
      icon: Icons.payments_rounded,
      color: SR.success,
      title: 'How Much',
      subtitle: 'Orders, spend, LTV, ARPU, quantity',
      count: _f.valueCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SrRangeRow(
            key: ValueKey('orders-$_resetGen'),
            label: 'Order Count',
            isInt: true,
            enabled: !disabled,
            min: _f.minOrderCount,
            max: _f.maxOrderCount,
            onMin: (v) => setState(() => _f.minOrderCount = v?.toInt()),
            onMax: (v) => setState(() => _f.maxOrderCount = v?.toInt()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('aov-$_resetGen'),
            label: 'Average Order Value',
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minAov,
            max: _f.maxAov,
            onMin: (v) => setState(() => _f.minAov = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxAov = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('spend-$_resetGen'),
            label: 'Total Spend in Window',
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minPurchaseValue,
            max: _f.maxPurchaseValue,
            onMin: (v) => setState(() => _f.minPurchaseValue = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxPurchaseValue = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('ltv-$_resetGen'),
            label: 'Lifetime Spend (LTV)',
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minLtv,
            max: _f.maxLtv,
            onMin: (v) => setState(() => _f.minLtv = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxLtv = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('l30-$_resetGen'),
            label: 'Last 30 Days Spend',
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minLast30DaysPurchase,
            max: _f.maxLast30DaysPurchase,
            onMin:
                (v) => setState(() => _f.minLast30DaysPurchase = v?.toDouble()),
            onMax:
                (v) => setState(() => _f.maxLast30DaysPurchase = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('lmp-$_resetGen'),
            label: "Last Month's Sales (CRM)",
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minTotalPurchase,
            max: _f.maxTotalPurchase,
            onMin: (v) => setState(() => _f.minTotalPurchase = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxTotalPurchase = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('arpu-$_resetGen'),
            label: 'Monthly Spend per User (ARPU)',
            prefix: '₹ ',
            enabled: !disabled,
            min: _f.minArpu,
            max: _f.maxArpu,
            onMin: (v) => setState(() => _f.minArpu = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxArpu = v?.toDouble()),
          ),
          const SrDivider(),
          const SrLabel('Total Quantity Bought'),
          Opacity(
            opacity: disabled ? 0.55 : 1,
            child: IgnorePointer(
              ignoring: disabled,
              child: _AudSegment(
                expand: true,
                options: _quantityOps,
                selected: {_f.quantityOperator ?? 'gte'},
                onTap: (v) => setState(() => _f.quantityOperator = v),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SrNumField(
            key: ValueKey('qty-$_resetGen'),
            hint: 'Quantity',
            isInt: false,
            enabled: !disabled,
            value: _f.quantityValue,
            onChanged: (v) => setState(() => _f.quantityValue = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('cat-$_resetGen'),
            label: 'Different Categories Bought',
            isInt: true,
            enabled: !disabled,
            min: _f.minCategoryCount,
            max: _f.maxCategoryCount,
            onMin: (v) => setState(() => _f.minCategoryCount = v?.toInt()),
            onMax: (v) => setState(() => _f.maxCategoryCount = v?.toInt()),
          ),
        ],
      ),
    );
  }

  /// Compact numeric field with a fixed two-line label area, so several can
  /// sit side by side and the inputs stay aligned.
  Widget _daysField(
    String label,
    String hint,
    String keyId,
    int? value,
    void Function(int?) cb, {
    GlobalKey? anchor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SrLabel(label),
        SrNumField(
          key: ValueKey('$keyId-$_resetGen'),
          hint: hint,
          value: value,
          onChanged:
              (v) =>
                  anchor == null
                      ? setState(() => cb(v?.toInt()))
                      : _keepAnchor(anchor, () => cb(v?.toInt())),
        ),
      ],
    );
  }

  // 7 ── Customer profile + App activity (§5.7, §5.8) ─────────────────────
  Widget _profileSection() {
    return _AudSection(
      icon: Icons.groups_rounded,
      color: SR.teal,
      title: 'Customer Profile & Activity',
      subtitle: 'Tier, app usage, no-orders',
      count: _f.profileCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Customer Group'),
          _AudSegment(
            expand: true,
            showIcons: true,
            options: _groups,
            selected: _f.customerGroup,
            onTap:
                (v) => setState(() {
                  _f.customerGroup.contains(v)
                      ? _f.customerGroup.remove(v)
                      : _f.customerGroup.add(v);
                }),
          ),
          const SizedBox(height: 10),
          const SrLabel('Customer Status'),
          _AudSegment(
            expand: true,
            showIcons: true,
            selected: {if (_f.customerStatus != null) _f.customerStatus!},
            onTap:
                (v) => setState(
                  () => _f.customerStatus = _f.customerStatus == v ? null : v,
                ),
            options: const [
              SrOption(
                'active',
                'Active',
                icon: Icons.bolt_rounded,
                color: SR.success,
              ),
              SrOption(
                'inactive',
                'Inactive',
                icon: Icons.pause_circle_rounded,
                color: SR.inkSoft,
              ),
            ],
          ),
          const SizedBox(height: 10),
          const SrLabel('User Type'),
          _AudSegment(
            expand: true,
            selected: {_f.userType},
            onTap: (v) => setState(() => _f.userType = v),
            options: const [
              SrOption('all_users', 'All Users'),
              SrOption('app_installed', 'App Installed', color: SR.success),
              SrOption('app_target', 'App NOT Installed', color: SR.amber),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            key: _noOrdersRowKey,
            children: [
              Expanded(
                child: _AudCheckRow(
                  label: 'App Orders Only',
                  value: _f.appOrdersOnly,
                  onChanged: (v) => setState(() => _f.appOrdersOnly = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _AudCheckRow(
                  label: 'No Orders',
                  value: _f.noOrders,
                  onChanged:
                      (v) => _keepAnchor(_noOrdersRowKey, () {
                        _f.noOrders = v;
                        if (v) _clearPurchaseFilters();
                      }),
                ),
              ),
            ],
          ),
          const SrDivider(gap: 6),
          Column(
            key: _daysRowKey,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _daysField(
                'App Inactive Days',
                '1–3650',
                'aid',
                _f.appInactiveDays,
                (v) => _f.appInactiveDays = v,
              ),
              const SizedBox(height: 12),
              _daysField(
                'Last Opened (Days)',
                '0–3650',
                'aod',
                _f.appOpenedWithinDays,
                (v) => _f.appOpenedWithinDays = v,
              ),
              const SizedBox(height: 12),
              _daysField(
                'No Orders In Days',
                '1–3650',
                'noid',
                _f.noOrdersInDays,
                (v) {
                  _f.noOrdersInDays = v;
                  if (v != null) _clearPurchaseFilters();
                },
                anchor: _daysRowKey,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 8 ── Notification engagement (§5.9) ────────────────────────────────────
  Widget _notifSection() {
    return _AudSection(
      icon: Icons.notifications_active_rounded,
      color: SR.rose,
      title: 'Notification Engagement',
      subtitle: 'Open rate, received count, campaign',
      count: _f.notifCount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SrLabel('Open Status'),
          _AudSegment(
            expand: true,
            showIcons: true,
            selected: {if (_f.notifOpenStatus != null) _f.notifOpenStatus!},
            onTap:
                (v) => setState(
                  () => _f.notifOpenStatus = _f.notifOpenStatus == v ? null : v,
                ),
            options: const [
              SrOption(
                'opened',
                'Opened',
                icon: Icons.mark_email_read_rounded,
                color: SR.success,
              ),
              SrOption(
                'not_opened',
                'Not Opened',
                icon: Icons.mark_email_unread_rounded,
                color: SR.danger,
              ),
            ],
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('or-$_resetGen'),
            label: 'Open Rate % (0–100)',
            prefix: '',
            min: _f.minOpenRate,
            max: _f.maxOpenRate,
            onMin: (v) => setState(() => _f.minOpenRate = v?.toDouble()),
            onMax: (v) => setState(() => _f.maxOpenRate = v?.toDouble()),
          ),
          const SizedBox(height: 14),
          SrRangeRow(
            key: ValueKey('nr-$_resetGen'),
            label: 'Notifications Received',
            isInt: true,
            min: _f.minNotifReceived,
            max: _f.maxNotifReceived,
            onMin: (v) => setState(() => _f.minNotifReceived = v?.toInt()),
            onMax: (v) => setState(() => _f.maxNotifReceived = v?.toInt()),
          ),
          const SrDivider(),
          const SrLabel('Notification Window'),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SrLabel('Notif Days (1–3650)'),
                    SrNumField(
                      key: ValueKey('nd-$_resetGen'),
                      hint: '30',
                      value: _f.notifDays,
                      enabled:
                          _f.notifDateFrom == null && _f.notifDateTo == null,
                      onChanged:
                          (v) => setState(() => _f.notifDays = v?.toInt()),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const SrLabel('Or explicit notification date range'),
          Row(
            children: [
              Expanded(
                child: SrDateChip(
                  hint: 'From',
                  value: _f.notifDateFrom,
                  last: _f.notifDateTo,
                  enabled: _f.notifDays == null,
                  onChanged:
                      (d) => setState(() {
                        _f.notifDateFrom = d;
                        if (d != null) _f.notifDays = null;
                      }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SrDateChip(
                  hint: 'To',
                  value: _f.notifDateTo,
                  first: _f.notifDateFrom,
                  enabled: _f.notifDays == null,
                  onChanged:
                      (d) => setState(() {
                        _f.notifDateTo = d;
                        if (d != null) _f.notifDays = null;
                      }),
                ),
              ),
            ],
          ),
          const SrDivider(),
          SrLookupField(
            label: 'Campaign IDs',
            hint: 'Type a BATCH… id',
            allowCustom: true,
            icon: Icons.campaign_rounded,
            color: SR.rose,
            selected: _f.uniqueNotificationIds,
            loader: (_, __) async => (const <SrLookup>[], false),
            onChanged: (v) => setState(() => _f.uniqueNotificationIds = v),
          ),
          const SizedBox(height: 12),
          SrLookupField(
            label: 'Notification Products',
            hint: 'Search products',
            icon: Icons.local_offer_rounded,
            color: SR.amber,
            selected: _f.notifProductIds,
            loader: _loadProducts,
            onChanged: (v) => setState(() => _f.notifProductIds = v),
          ),
        ],
      ),
    );
  }

  // 9 ── Assignment ────────────────────────────────────────────────────────
  Widget _assignmentSection() {
    return _AudSection(
      icon: Icons.map_rounded,
      color: SR.accentDeep,
      title: 'Assignment',
      subtitle: 'Cluster and sales team',
      count: _f.assignmentCount,
      child: Column(
        children: [
          SrLookupField(
            label: 'Cluster',
            hint: 'Select clusters',
            icon: Icons.location_on_rounded,
            color: SR.rose,
            selected: _f.clusters,
            loader: _loadClusters,
            onChanged: (v) => setState(() => _f.clusters = v),
          ),
          const SizedBox(height: 14),
          SrLookupField(
            label: 'Team',
            hint: 'Select teams',
            icon: Icons.badge_rounded,
            color: SR.amber,
            selected: _f.teams,
            loader: _loadTeams,
            onChanged: (v) => setState(() => _f.teams = v),
          ),
        ],
      ),
    );
  }

  static const _railLabels = [
    'Category & Product',
    'Bought / Not Bought',
    'How Often',
    'How Much',
    'Customer Profile',
    'Notification',
    'Time Window & Days',
    'Assignment',
    'Match Settings',
  ];

  int _railCount(int i) => switch (i) {
    0 => _f.productCount,
    1 => _f.boughtNotBoughtCount,
    2 => _f.frequencyCount,
    3 => _f.valueCount,
    4 => _f.profileCount,
    5 => _f.notifCount,
    6 => _f.windowCount + _f.whenCount,
    7 => _f.assignmentCount,
    _ => _f.matchCount,
  };

  Widget _railPane(int i, bool lock) => switch (i) {
    0 => _productSection(disabled: lock),
    1 => _boughtNotBoughtSection(disabled: lock),
    2 => _frequencySection(disabled: lock),
    3 => _valueSection(disabled: lock),
    4 => _profileSection(),
    5 => _notifSection(),
    6 => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _windowSection(),
        const SrDivider(gap: 14),
        _whenSection(disabled: lock),
      ],
    ),
    7 => _assignmentSection(),
    _ => _matchSection(),
  };

  void _clearPurchaseFilters() {
    _f.categoryType = null;
    _f.productCategories.clear();
    _f.qsProducts.clear();
    _f.productVariants.clear();
    _f.customerType.clear();
    _f.productBought.clear();
    _f.productNotBought.clear();
    _f.categoryBought.clear();
    _f.categoryNotBought.clear();
    _f.boughtTogether.reset();
    _f.purchaseFrequency.clear();
    _f.daysSincePurchase = null;
    _f.minDaysSincePurchase = null;
    _f.lastPurchaseDateFrom = null;
    _f.lastPurchaseDateTo = null;
    _f.firstPurchaseDateFrom = null;
    _f.firstPurchaseDateTo = null;
    _f.newCustomer = false;
    _f.newCustomerDays = null;
    _f.repeatCustomer = false;
    _f.frequencyTrend = null;
    _f.spendTrend = null;
    _f.trendDays = null;
    _f.minChangePct = null;
    _f.reorderDue = false;
    _f.minPurchaseDays = null;
    _f.minOrderCount = null;
    _f.maxOrderCount = null;
    _f.minAov = null;
    _f.maxAov = null;
    _f.minPurchaseValue = null;
    _f.maxPurchaseValue = null;
    _f.minLtv = null;
    _f.maxLtv = null;
    _f.minLast30DaysPurchase = null;
    _f.maxLast30DaysPurchase = null;
    _f.minTotalPurchase = null;
    _f.maxTotalPurchase = null;
    _f.minArpu = null;
    _f.maxArpu = null;
    _f.quantityOperator = null;
    _f.quantityValue = null;
    _f.minCategoryCount = null;
    _f.maxCategoryCount = null;
    _f.orderDayPattern.clear();
    _f.dayOfWeek.clear();
    _f.dayOfMonth.clear();
  }

  // ── Sheet UI ────────────────────────────────────────────────────────────
  Widget _railBadge(int n, bool on) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      gradient: on ? null : SR.gradient,
      color: on ? SR.white : null,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      '$n',
      style: TextStyle(
        color: on ? SR.accent : SR.white,
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  Widget _filterStep(MediaQueryData mq, bool lock) {
    final railW = (mq.size.width * 0.30).clamp(104.0, 150.0).toDouble();

    final rail = Container(
      width: railW,
      color: const Color(0xFFF8F9FC),
      child: ListView.builder(
        itemCount: _railLabels.length,
        itemBuilder: (_, i) {
          final on = _rail == i;
          final n = _railCount(i);
          return InkWell(
            onTap: () {
              if (_rail == i) return;
              setState(() => _rail = i);
              if (_scroll.hasClients) _scroll.jumpTo(0);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              decoration: BoxDecoration(
                color: on ? SR.accent : Colors.transparent,
                border: Border(
                  bottom: BorderSide(color: SR.border.withOpacity(0.7)),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _railLabels[i],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                        color: on ? SR.white : SR.ink,
                      ),
                    ),
                  ),
                  if (n > 0) ...[const SizedBox(width: 6), _railBadge(n, on)],
                ],
              ),
            ),
          );
        },
      ),
    );

    final pane = ListView(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        KeyedSubtree(
          key: ValueKey('pane-$_rail'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [if (lock) _noOrdersBanner(), _railPane(_rail, lock)],
          ),
        ),
      ],
    );

    return Row(
      children: [
        rail,
        const VerticalDivider(width: 1, color: SR.border),
        Expanded(child: pane),
      ],
    );
  }

  Widget _nameStep() {
    final empty = _audienceSize == 0 && !_sizeUnknown;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: empty ? SR.warningSoft : SR.accentSoft,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: (empty ? SR.warning : SR.accent).withOpacity(0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    empty ? Icons.person_off_rounded : Icons.groups_rounded,
                    size: 20,
                    color: empty ? SR.warning : SR.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      empty
                          ? 'No customers match these filters'
                          : _sizeUnknown
                          ? 'Saving creates a new copy. The original stays unchanged.'
                          : '$_audienceSize customer${_audienceSize == 1 ? '' : 's'} match',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: empty ? SR.amber : SR.accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _statement,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: SR.ink,
                ),
              ),
              if (empty) ...[
                const SizedBox(height: 8),
                const Text(
                  'Go back and change the filters to create this audience.',
                  style: TextStyle(fontSize: 12, color: SR.inkSoft),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        const SrLabel('Audience name'),
        TextField(
          controller: _nameCtrl,
          enabled: !_saving,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(100)],
          onChanged: (_) {
            if (_nameError != null) setState(() => _nameError = null);
          },
          onSubmitted: (_) => empty ? null : _create(),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: SR.ink,
          ),
          decoration: SR
              .input(
                hint: 'e.g. Milk buyers – last 3 months',
                icon: Icons.badge_rounded,
              )
              .copyWith(errorText: _nameError),
        ),
      ],
    );
  }

  Widget _gradientButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    required bool busy,
  }) {
    return SizedBox(
      height: 50,
      child: Opacity(
        opacity: onPressed == null && !busy ? 0.55 : 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: SR.gradient,
            borderRadius: BorderRadius.circular(14),
          ),
          child: ElevatedButton.icon(
            onPressed: busy ? null : onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              foregroundColor: SR.white,
              disabledForegroundColor: SR.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon:
                busy
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: SR.white,
                      ),
                    )
                    : Icon(icon, size: 18),
            label: Text(
              label,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final lock = _f.hasAnyNoOrdersFilter;
    final count = _f.totalCount;
    final busy = _checking || _saving;
    final onNameStep = _step == 1;

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SizedBox(
        height: mq.size.height * 0.88,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(
            color: SR.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: SR.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        gradient: SR.gradient,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        onNameStep ? Icons.groups_rounded : Icons.tune_rounded,
                        color: SR.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        onNameStep
                            ? (widget.editing != null
                                ? 'Edit Audience'
                                : 'Name Your Audience')
                            : 'Filter Customers',
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: SR.ink,
                        ),
                      ),
                    ),
                    if (!onNameStep && count > 0)
                      TextButton.icon(
                        onPressed: _resetAll,
                        icon: const Icon(
                          Icons.refresh_rounded,
                          size: 16,
                          color: SR.danger,
                        ),
                        label: const Text(
                          'Reset',
                          style: TextStyle(
                            color: SR.danger,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1, color: SR.border),
              Expanded(child: onNameStep ? _nameStep() : _filterStep(mq, lock)),
              if (_sheetError != null)
                Container(
                  width: double.infinity,
                  color: SR.dangerSoft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: SR.danger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _sheetError!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: SR.danger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  12 + mq.padding.bottom,
                ),
                decoration: const BoxDecoration(
                  color: SR.white,
                  border: Border(top: BorderSide(color: SR.border)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextButton(
                        onPressed:
                            busy
                                ? null
                                : onNameStep
                                ? () => setState(() => _step = 0)
                                : () => Navigator.pop(context, false),
                        child: Text(
                          onNameStep ? 'Back' : 'Cancel',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: SR.inkSoft,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child:
                          onNameStep
                              ? _gradientButton(
                                label:
                                    widget.editing != null
                                        ? 'Save changes'
                                        : 'Create Audience',
                                icon: Icons.check_rounded,
                                busy: _saving,
                                onPressed:
                                    (_audienceSize == 0 && !_sizeUnknown)
                                        ? null
                                        : _create,
                              )
                              : _gradientButton(
                                label: 'Next',
                                icon: Icons.arrow_forward_rounded,
                                busy: _checking,
                                onPressed: _next,
                              ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Section wrapper used inside the sheet: the rail already names the group,
/// so only the hint line + the fields are drawn (no card chrome).
class _AudSection extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final int count;
  final Widget child;

  const _AudSection({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.count,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            subtitle,
            style: const TextStyle(fontSize: 11.5, color: SR.inkSoft),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Small helper widgets (same as the Smart Reach filter screen)
// ─────────────────────────────────────────────────────────────────────────

/// Option chips shown as separate small rectangular cards with a light gap
/// between each one (single or multi — caller handles the logic).
class _AudSegment extends StatelessWidget {
  final List<SrOption> options;
  final Set<String> selected;
  final ValueChanged<String> onTap;
  final bool expand; // true → fills the row, cards share the width
  final bool showIcons; // show each option's icon before its label
  final int? perRow; // null → all options in one row; else wrap in grid rows

  const _AudSegment({
    required this.options,
    required this.selected,
    required this.onTap,
    this.expand = false,
    this.showIcons = false,
    this.perRow,
  });

  static const double _gap = 6; // light separation between cards

  @override
  Widget build(BuildContext context) {
    Widget card(SrOption o) {
      final on = selected.contains(o.value);
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => onTap(o.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: BoxDecoration(
            color: on ? o.color : SR.field,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: on ? o.color : SR.border, width: 1),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showIcons && o.icon != null) ...[
                  Icon(o.icon, size: 15, color: on ? SR.white : o.color),
                  const SizedBox(width: 5),
                ],
                Text(
                  o.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: on ? SR.white : SR.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Cards share the width equally. When the pane is narrow the cards wrap
    // into evenly balanced rows instead of getting squeezed.
    return LayoutBuilder(
      builder: (context, constraints) {
        var n = perRow ?? options.length;
        if (perRow == null && options.length > 1) {
          var longest = 0;
          for (final o in options) {
            if (o.label.length > longest) longest = o.label.length;
          }
          final minW =
              (longest * 6.6 + 16 + (showIcons ? 20 : 0))
                  .clamp(44.0, 96.0)
                  .toDouble();
          if (constraints.maxWidth.isFinite) {
            final fit = ((constraints.maxWidth + _gap) / (minW + _gap)).floor();
            n = fit.clamp(1, options.length).toInt();
          }
          final rowCount = (options.length / n).ceil();
          n = (options.length / rowCount).ceil();
        }
        final rows = <List<SrOption>>[];
        for (var i = 0; i < options.length; i += n) {
          rows.add(
            options.sublist(i, i + n > options.length ? options.length : i + n),
          );
        }
        return Column(
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              if (r > 0) const SizedBox(height: _gap),
              Row(
                children: [
                  for (var i = 0; i < n; i++) ...[
                    if (i > 0) const SizedBox(width: _gap),
                    Expanded(
                      child:
                          i < rows[r].length
                              ? card(rows[r][i])
                              : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Compact Any / All toggle that sits at the end of a field's label row.
class _AudAnyAll extends StatelessWidget {
  final String value; // 'any' | 'all'
  final ValueChanged<String> onChanged;
  final bool enabled;

  const _AudAnyAll({
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    Widget seg(String v, String label) {
      final on = value == v;
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: enabled ? () => onChanged(v) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: on ? SR.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: on ? SR.white : SR.inkSoft,
            ),
          ),
        ),
      );
    }

    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: SR.field,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [seg('any', 'Any'), seg('all', 'All')],
        ),
      ),
    );
  }
}

/// Tappable checkbox with a label (used for compact boolean filters).
class _AudCheckRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  const _AudCheckRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: enabled ? () => onChanged(!value) : null,
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: value,
              activeColor: SR.accent,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5),
              ),
              onChanged: enabled ? (v) => onChanged(v ?? false) : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: enabled ? SR.ink : SR.inkSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AudSwitchRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  const _AudSwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: enabled ? SR.ink : SR.inkSoft,
            ),
          ),
        ),
        Switch.adaptive(
          value: value,
          activeColor: SR.accent,
          onChanged: enabled ? onChanged : null,
        ),
      ],
    );
  }
}
