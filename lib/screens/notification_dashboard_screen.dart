// lib/screens/notification_dashboard_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../mixins/page_analytics_mixin.dart';
import '../services/api_service.dart';

class NotificationDashboardScreen extends StatefulWidget {
  const NotificationDashboardScreen({super.key});

  @override
  State<NotificationDashboardScreen> createState() =>
      _NotificationDashboardScreenState();
}

class _NotificationDashboardScreenState
    extends State<NotificationDashboardScreen>
    with PageAnalyticsMixin, TickerProviderStateMixin {
  // ✅ ADD PageAnalyticsMixin

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'CRM';

  @override
  String getAnalyticsPageName() => 'Notifications';
  final ApiService _apiService = ApiService();

  // ── Design tokens (matched to home_screen.dart) ───────────────────────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _successSoft = Color(0xFFECFDF5);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _warningSoft = Color(0xFFFFFBEB);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _dangerSoft = Color(0xFFFFF1F1);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _purpleSoft = Color(0xFFF5F3FF);
  static const Color _teal = Color(0xFF14B8A6);
  static const Color _tealSoft = Color(0xFFF0FDFA);
  static const Color _orange = Color(0xFFF97316);
  static const Color _orangeSoft = Color(0xFFFFF7ED);

  // ── State ─────────────────────────────────────────────────────────────────
  bool _isLoading = true;
  String? _error;

  // Overview data
  Map<String, dynamic> _overviewData = {};

  // Notification list
  List<Map<String, dynamic>> _notificationList = [];
  Map<String, dynamic> _notificationListPagination = {};
  int _notifPage = 1;
  static const int _notifPerPage = 25;
  bool _notifListLoading = false;

  // Date filter
  DateTime _dateFrom = DateTime.now().subtract(const Duration(days: 7));
  DateTime _dateTo = DateTime.now();

  // Tab controller
  late TabController _tabController;
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  // User detail drawer
  String? _selectedUserId;
  bool _isLoadingUserDetail = false;
  Map<String, dynamic> _userDetailData = {};

  // User search / dropdown
  List<Map<String, dynamic>> _userDropdownList = [];
  bool _isLoadingUserDropdown = false;

  // ── Employee filter for notification list ─────────────────────────────────
  String? _selectedEmployeeId; // null = all employees
  String? _selectedEmployeeName;
  List<Map<String, dynamic>> _employeeList = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  String get _dateFromStr =>
      '${_dateFrom.year}-${_dateFrom.month.toString().padLeft(2, '0')}-${_dateFrom.day.toString().padLeft(2, '0')}';
  String get _dateToStr =>
      '${_dateTo.year}-${_dateTo.month.toString().padLeft(2, '0')}-${_dateTo.day.toString().padLeft(2, '0')}';

  Future<void> _loadAll() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
      _notifPage = 1;
    });

    // Step 1: Wait for overview first — screen will appear as soon as this completes
    await _loadOverview().catchError((e) {
      debugPrint('Overview error: $e');
    });

    if (!mounted) return;
    _fadeController.forward(from: 0);
    setState(() => _isLoading = false); // ← Screen is now visible

    // Step 2: Load notification list in the background after screen is shown
    // _notifListLoading flag handles the shimmer/loading state inside the list UI
    _loadNotificationList().catchError((e) {
      debugPrint('Notification list error: $e');
    });
  }

  Future<void> _loadOverview() async {
    final response = await _apiService.callApi(
      requestTag: 'notification_dashboard',
      vcon: {
        'view': 'overview',
        'date_from': _dateFromStr,
        'date_to': _dateToStr,
      },
    );
    if (!mounted) return;
    final data = response['data'] ?? response['content']?['data'] ?? {};
    setState(() => _overviewData = Map<String, dynamic>.from(data));
  }

  Future<void> _loadNotificationList({bool pageChange = false}) async {
    if (!mounted) return;
    // Always show loading indicator — on initial background load AND on page change
    setState(() => _notifListLoading = true);
    final vcon = <String, dynamic>{
      'view': 'notification_list',
      'date_from': _dateFromStr,
      'date_to': _dateToStr,
      'page': _notifPage,
      'per_page': _notifPerPage,
    };
    // Apply employee filter if selected
    if (_selectedEmployeeId != null && _selectedEmployeeId!.isNotEmpty) {
      vcon['employee_id'] = _selectedEmployeeId;
    }
    final response = await _apiService.callApi(
      requestTag: 'notification_dashboard',
      vcon: vcon,
      requireAuth: true,
    );
    if (!mounted) return;
    final data = response['data'] ?? response['content']?['data'] ?? {};
    setState(() {
      _notificationList = List<Map<String, dynamic>>.from(
        data['notifications'] ?? [],
      );
      _notificationListPagination = Map<String, dynamic>.from(
        data['pagination'] ?? {},
      );
      _notifListLoading = false;
    });
  }

  Future<void> _loadUserDetail(String userId) async {
    if (!mounted) return;
    setState(() {
      _isLoadingUserDetail = true;
      _userDetailData = {};
    });
    try {
      final response = await _apiService.callApi(
        requestTag: 'notification_dashboard',
        vcon: {
          'view': 'user_detail',
          'date_from': _dateFromStr,
          'date_to': _dateToStr,
          'user_id': userId,
        },
      );
      if (!mounted) return;
      final data = response['data'] ?? response['content']?['data'] ?? {};
      setState(() => _userDetailData = Map<String, dynamic>.from(data));
    } catch (e) {
      debugPrint('Error loading user detail: $e');
    } finally {
      if (mounted) setState(() => _isLoadingUserDetail = false);
    }
  }

  // ── Employee Dropdown (for notification list filter) ─────────────────────────
  /// Show employee filter bottom sheet and refresh list on selection.
  ///
  /// Uses ValueNotifiers — same pattern as _showUserDetail below — so the
  /// sheet rebuilds reactively when data arrives. The sheet is a separate
  /// widget tree pushed via showModalBottomSheet; it won't respond to
  /// setState() on this State object. Routing the load through this
  /// screen's setState() (an earlier version of this code did that) also
  /// risks calling setState() synchronously while the sheet is still in
  /// its own build phase, which Flutter disallows and can silently drop
  /// the update — which is why the list could stay empty on first open.
  void _showEmployeeFilterSheet() {
    final employeesNotifier = ValueNotifier<List<Map<String, dynamic>>>(
      _employeeList,
    );
    final loadingNotifier = ValueNotifier<bool>(_employeeList.isEmpty);

    if (_employeeList.isEmpty) {
      _apiService
          .getEmployees()
          .then((employees) {
            _employeeList =
                employees; // cache for next time (no setState needed)
            employeesNotifier.value = employees;
          })
          .catchError((e) {
            debugPrint('Employee list error: $e');
          })
          .whenComplete(() {
            loadingNotifier.value = false;
          });
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => AnimatedBuilder(
            animation: Listenable.merge([employeesNotifier, loadingNotifier]),
            builder:
                (context, _) => _EmployeeFilterSheet(
                  employees: employeesNotifier.value,
                  isLoading: loadingNotifier.value,
                  selectedEmployeeId: _selectedEmployeeId,
                  accent: _accent,
                  accentSoft: _accentSoft,
                  ink: _ink,
                  inkLight: _inkLight,
                  inkLighter: _inkLighter,
                  surface: _surface,
                  border: _border,
                  white: _white,
                  onEmployeeSelected: (employeeId, employeeName) {
                    Navigator.pop(context);
                    setState(() {
                      _selectedEmployeeId = employeeId;
                      _selectedEmployeeName = employeeName;
                      _notifPage = 1;
                    });
                    _loadNotificationList();
                  },
                  onClearFilter: () {
                    Navigator.pop(context);
                    setState(() {
                      _selectedEmployeeId = null;
                      _selectedEmployeeName = null;
                      _notifPage = 1;
                    });
                    _loadNotificationList();
                  },
                ),
          ),
    );
  }

  // ── User Dropdown (autocomplete search) ──────────────────────────────────────
  Future<void> _loadUserDropdown() async {
    if (_userDropdownList.isNotEmpty) return;
    if (!mounted) return;
    setState(() => _isLoadingUserDropdown = true);
    try {
      final users = await _apiService.getUserDropdownList();
      if (!mounted) return;
      setState(() => _userDropdownList = users);
    } catch (e) {
      debugPrint('User dropdown error: $e');
    } finally {
      if (mounted) setState(() => _isLoadingUserDropdown = false);
    }
  }

  void _showUserSearchSheet() {
    _loadUserDropdown();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _UserSearchSheet(
            users: _userDropdownList,
            isLoading: _isLoadingUserDropdown,
            accent: _accent,
            accentSoft: _accentSoft,
            ink: _ink,
            inkLight: _inkLight,
            inkLighter: _inkLighter,
            surface: _surface,
            border: _border,
            white: _white,
            onUserSelected: (userId) {
              Navigator.pop(context); // close search sheet
              _showUserDetail(userId);
            },
          ),
    );
  }

  // ── Date Picker (single day — used by both the "from" and "to" chips) ──────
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
              dialogBackgroundColor: _white,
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
    await _loadAll();
  }

  // ── Date Stepper (prev/next day arrows on each chip) ────────────────────────
  void _stepDate(bool isFrom, bool forward) {
    setState(() {
      if (isFrom) {
        _dateFrom =
            forward
                ? _dateFrom.add(const Duration(days: 1))
                : _dateFrom.subtract(const Duration(days: 1));
        if (_dateTo.isBefore(_dateFrom)) _dateTo = _dateFrom;
      } else {
        _dateTo =
            forward
                ? _dateTo.add(const Duration(days: 1))
                : _dateTo.subtract(const Duration(days: 1));
        if (_dateFrom.isAfter(_dateTo)) _dateFrom = _dateTo;
      }
    });
    _loadAll();
  }

  // ── User Detail Bottom Sheet ─────────────────────────────────────────────────
  void _showUserDetail(String userId) {
    // Use ValueNotifiers so the bottom sheet rebuilds reactively
    // when data arrives — the sheet is a separate widget tree and
    // won't respond to setState() on this State object.
    final loadingNotifier = ValueNotifier<bool>(true);
    final dataNotifier = ValueNotifier<Map<String, dynamic>>({});

    // Load data and push updates into the notifiers
    _apiService
        .callApi(
          requestTag: 'notification_dashboard',
          vcon: {
            'view': 'user_detail',
            'date_from': _dateFromStr,
            'date_to': _dateToStr,
            'user_id': userId,
          },
        )
        .then((response) {
          final data = response['data'] ?? response['content']?['data'] ?? {};
          dataNotifier.value = Map<String, dynamic>.from(data);
        })
        .catchError((e) {
          debugPrint('Error loading user detail: $e');
        })
        .whenComplete(() {
          loadingNotifier.value = false;
        });

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _UserDetailSheet(
            userId: userId,
            loadingNotifier: loadingNotifier,
            dataNotifier: dataNotifier,
            accent: _accent,
            accentSoft: _accentSoft,
            ink: _ink,
            inkLight: _inkLight,
            surface: _surface,
            border: _border,
            white: _white,
            success: _success,
            successSoft: _successSoft,
            danger: _danger,
            dangerSoft: _dangerSoft,
            warning: _warning,
            warningSoft: _warningSoft,
            purple: _purple,
            purpleSoft: _purpleSoft,
            teal: _teal,
            tealSoft: _tealSoft,
          ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final totalPages = (_notificationListPagination['total_pages'] ?? 1) as int;
    final hasPrev = _notifPage > 1;
    final hasNext = _notifPage < totalPages;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: _surface,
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
            'Notifications',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _ink,
              letterSpacing: -0.3,
            ),
          ),
          actions: [
            if (!_isLoading && totalPages > 1) ...[
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32),
                icon: Icon(
                  Icons.chevron_left_rounded,
                  size: 30,
                  color: hasPrev ? _accent : _inkLighter,
                ),
                onPressed:
                    hasPrev && !_notifListLoading
                        ? () {
                          setState(() => _notifPage--);
                          _loadNotificationList(pageChange: true);
                        }
                        : null,
              ),
              _notifListLoading
                  ? const SizedBox(
                    width: 36,
                    child: Center(
                      child: SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Color(0xFF3B6FFF),
                          ),
                        ),
                      ),
                    ),
                  )
                  : Text(
                    '$_notifPage/$totalPages',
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
                  size: 30,
                  color: hasNext ? _accent : _inkLighter,
                ),
                onPressed:
                    hasNext && !_notifListLoading
                        ? () {
                          setState(() => _notifPage++);
                          _loadNotificationList(pageChange: true);
                        }
                        : null,
              ),
              const SizedBox(width: 2),
            ],
            IconButton(
              icon: const Icon(Icons.person_search_rounded, color: _purple),
              onPressed: _showUserSearchSheet,
              tooltip: 'Search user',
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: _border),
          ),
        ),
        body: Column(
          children: [
            _buildDateFilterBar(),
            if (_isLoading)
              const Expanded(child: _LoadingView())
            else if (_error != null)
              Expanded(child: _ErrorView(error: _error!, onRetry: _loadAll))
            else
              Expanded(
                child: FadeTransition(
                  opacity: _fadeAnimation,
                  child: _buildBody(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    return NestedScrollView(
      headerSliverBuilder:
          (_, __) => [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildOverviewSection(),
                    const SizedBox(height: 24),
                    _buildChannelCards(),
                    const SizedBox(height: 24),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: _buildSectionHeader(
                            'Notification History',
                            Icons.history_rounded,
                            subtitle:
                                '${_notificationListPagination['total'] ?? _notificationList.length} notifications',
                          ),
                        ),
                        const SizedBox(width: 10),
                        _buildEmployeeFilterChip(),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ],
      body: _buildNotificationList(),
    );
  }

  // ── Date Filter Bar — separate "From" / "To" chips ──────────────────────────
  Widget _buildDateFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: _white,
      child: Row(
        children: [
          Expanded(
            child: _datePicker(_dateFrom, () => _pickDate(true), isFrom: true),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _datePicker(_dateTo, () => _pickDate(false), isFrom: false),
          ),
        ],
      ),
    );
  }

  // Date picker chip — calendar icon + date value, with day-stepper arrows.
  Widget _datePicker(
    DateTime date,
    VoidCallback onTap, {
    required bool isFrom,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => _stepDate(isFrom, false),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: const Icon(
                Icons.chevron_left_rounded,
                size: 18,
                color: _accent,
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: onTap,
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
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          GestureDetector(
            onTap: () => _stepDate(isFrom, true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: const Icon(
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

  // Short display format for the date chips, e.g. "22 Jul 2026".
  String _fmtDisplay(DateTime d) {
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
    return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year}';
  }

  // ── Employee Filter Chip ─────────────────────────────────────────────────
  Widget _buildEmployeeFilterChip() {
    final isFiltered = _selectedEmployeeId != null;
    return Row(
      children: [
        GestureDetector(
          onTap: _showEmployeeFilterSheet,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: const BoxConstraints(maxWidth: 150),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isFiltered ? _accent : _surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: isFiltered ? _accent : _border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.person_search_rounded,
                  size: 14,
                  color: isFiltered ? _white : _inkLight,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    isFiltered
                        ? (_selectedEmployeeName ?? _selectedEmployeeId!)
                        : 'All Employees',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isFiltered ? _white : _inkLight,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 14,
                  color: isFiltered ? _white : _inkLight,
                ),
              ],
            ),
          ),
        ),
        if (isFiltered) ...[
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () {
              setState(() {
                _selectedEmployeeId = null;
                _selectedEmployeeName = null;
                _notifPage = 1;
              });
              _loadNotificationList();
            },
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _dangerSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.close_rounded, size: 13, color: _danger),
            ),
          ),
        ],
      ],
    );
  }

  // ── Overview Section ─────────────────────────────────────────────────────
  Widget _buildOverviewSection() {
    final summary = _overviewData['summary'] as Map<String, dynamic>? ?? {};
    final totalNotifs = summary['total_notifications'] ?? 0;
    final uniqueUsers = summary['unique_users'] ?? 0;
    final opened = summary['opened'] ?? 0;
    final unopened = summary['unopened'] ?? 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: _accent.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          _buildHeroStat(
            label: 'Total Sent',
            value: totalNotifs.toString(),
            icon: Icons.send_rounded,
            light: true,
          ),
          Container(width: 1, height: 56, color: Colors.white24),
          _buildHeroStat(
            label: 'Unique Users',
            value: uniqueUsers.toString(),
            icon: Icons.person_pin_rounded,
            light: true,
          ),
          Container(width: 1, height: 56, color: Colors.white24),
          _buildHeroStat(
            label: 'Opened',
            value: opened.toString(),
            icon: Icons.mark_email_read_rounded,
            light: true,
          ),
          Container(width: 1, height: 56, color: Colors.white24),
          _buildHeroStat(
            label: 'Unopened',
            value: unopened.toString(),
            icon: Icons.mark_email_unread_rounded,
            light: true,
          ),
        ],
      ),
    );
  }

  Widget _buildHeroStat({
    required String label,
    required String value,
    required IconData icon,
    bool light = false,
  }) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 18, color: Colors.white70),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: Colors.white.withOpacity(0.7),
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildHeroStatBadge({
    required String label,
    required String value,
    required IconData icon,
    required Color badgeColor,
  }) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 18, color: Colors.white70),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: badgeColor.withOpacity(0.25),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: badgeColor.withOpacity(0.5)),
            ),
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              color: Colors.white.withOpacity(0.7),
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ── Channel Cards (FCM + Email) ───────────────────────────────────────────
  Widget _buildChannelCards() {
    final fcm = _overviewData['fcm'] as Map<String, dynamic>? ?? {};
    final email = _overviewData['email'] as Map<String, dynamic>? ?? {};

    return Row(
      children: [
        Expanded(
          child: _buildChannelCard(
            label: 'Push (FCM)',
            icon: Icons.phone_android_rounded,
            gradientColors: const [Color(0xFF10B981), Color(0xFF059669)],
            softColor: _successSoft,
            success: (fcm['success'] ?? 0).toString(),
            failed: (fcm['failed'] ?? 0).toString(),
            skipped: (fcm['skipped'] ?? 0).toString(),
            total: (fcm['total'] ?? 0).toString(),
            rate: (fcm['success_rate'] ?? 0).toString(),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: _buildChannelCard(
            label: 'Email',
            icon: Icons.email_rounded,
            gradientColors: const [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
            softColor: _purpleSoft,
            success: (email['success'] ?? 0).toString(),
            failed: (email['failed'] ?? 0).toString(),
            skipped: (email['skipped'] ?? 0).toString(),
            total: (email['total'] ?? 0).toString(),
            rate: (email['success_rate'] ?? 0).toString(),
          ),
        ),
      ],
    );
  }

  Widget _buildChannelCard({
    required String label,
    required IconData icon,
    required List<Color> gradientColors,
    required Color softColor,
    required String success,
    required String failed,
    required String skipped,
    required String total,
    required String rate,
  }) {
    final successRate = int.tryParse(rate) ?? 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: _white, size: 16),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Rate pill
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color:
                      successRate == 100
                          ? _successSoft
                          : (successRate > 80 ? _warningSoft : _dangerSoft),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$rate% success',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color:
                        successRate == 100
                            ? _success
                            : (successRate > 80 ? _warning : _danger),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildChannelRow(
            Icons.check_circle_rounded,
            'Sent',
            success,
            _success,
          ),
          const SizedBox(height: 5),
          _buildChannelRow(Icons.cancel_rounded, 'Failed', failed, _danger),
          const SizedBox(height: 5),
          _buildChannelRow(
            Icons.skip_next_rounded,
            'Skipped',
            skipped,
            _inkLighter,
          ),
        ],
      ),
    );
  }

  Widget _buildChannelRow(
    IconData icon,
    String label,
    String value,
    Color color,
  ) {
    return Row(
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11.5, color: _inkLight)),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  // ── Notification List ─────────────────────────────────────────────────────
  Widget _buildNotificationList() {
    // Never blank out the list during page changes — only show empty state
    // when the list is truly empty (initial load or filter change).
    if (!_notifListLoading && _notificationList.isEmpty) {
      return _buildEmptyState();
    }

    return Stack(
      children: [
        ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          itemCount: _notificationList.length,
          itemBuilder:
              (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildNotificationCard(_notificationList[i]),
              ),
        ),
        // Subtle top-of-list loading stripe — only visible during page change
        if (_notifListLoading)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 2.5,
              backgroundColor: _border,
              valueColor: AlwaysStoppedAnimation<Color>(_accent),
            ),
          ),
      ],
    );
  }

  Widget _buildNotificationCard(Map<String, dynamic> n) {
    final fcmSuccess = int.tryParse(n['fcm_success']?.toString() ?? '0') ?? 0;
    final emailSuccess =
        int.tryParse(n['email_success']?.toString() ?? '0') ?? 0;
    final categoryType = n['category_type']?.toString() ?? '';
    final sentByName = n['sent_by_name']?.toString() ?? 'Unknown';
    final isBot = sentByName.toLowerCase().contains('bot');
    final title = n['title']?.toString() ?? 'No Title';
    final createdAt = n['created_at']?.toString() ?? '';
    final usersTargeted = n['users_targeted'] ?? 0;

    return GestureDetector(
      onTap: () => _showNotificationDetail(n),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.025),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // Left icon
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: _orangeSoft,
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.notifications_rounded,
                color: _orange,
                size: 15,
              ),
            ),
            const SizedBox(width: 10),
            // Title + meta
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title row
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _accentSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          categoryType,
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: _accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // Row 2 — Stats only
                  Row(
                    children: [
                      _inlineStat(usersTargeted.toString(), 'Target', _accent),
                      _inlineDot(),
                      _inlineStat(fcmSuccess.toString(), 'FCM', _success),
                      _inlineDot(),
                      _inlineStat(emailSuccess.toString(), 'Email', _purple),
                    ],
                  ),
                  const SizedBox(height: 3),
                  // Row 3 — Employee name + datetime
                  Row(
                    children: [
                      Icon(
                        isBot ? Icons.smart_toy_rounded : Icons.person_rounded,
                        size: 10,
                        color: isBot ? _teal : _inkLight,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          sentByName,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isBot ? _teal : _inkLight,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.access_time_rounded,
                        size: 9,
                        color: _inkLighter,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        _formatDateTime(createdAt),
                        style: const TextStyle(
                          fontSize: 9.5,
                          color: _inkLighter,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: _inkLighter,
            ),
          ],
        ),
      ),
    );
  }

  Widget _inlineStat(String value, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        const SizedBox(width: 2),
        Text(label, style: const TextStyle(fontSize: 9.5, color: _inkLight)),
      ],
    );
  }

  Widget _inlineDot() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 5),
      child: Text('·', style: TextStyle(fontSize: 10, color: _inkLighter)),
    );
  }

  // ── Notification Detail Bottom Sheet ────────────────────────────────────
  void _showNotificationDetail(Map<String, dynamic> n) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _NotificationDetailSheet(
            notification: n,
            apiService: _apiService,
            accent: _accent,
            accentSoft: _accentSoft,
            ink: _ink,
            inkLight: _inkLight,
            inkLighter: _inkLighter,
            surface: _surface,
            border: _border,
            white: _white,
            success: _success,
            successSoft: _successSoft,
            danger: _danger,
            dangerSoft: _dangerSoft,
            warning: _warning,
            warningSoft: _warningSoft,
            orange: _orange,
            orangeSoft: _orangeSoft,
            purple: _purple,
            purpleSoft: _purpleSoft,
            teal: _teal,
            tealSoft: _tealSoft,
            onViewUserDetail: _showUserDetail,
          ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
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
            'Try changing the date range',
            style: TextStyle(fontSize: 13, color: _inkLight),
          ),
        ],
      ),
    );
  }

  // ── Section Header ────────────────────────────────────────────────────────
  Widget _buildSectionHeader(
    String title,
    IconData icon, {
    String subtitle = '',
  }) {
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
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                  letterSpacing: -0.2,
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11.5, color: _inkLight),
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  String _formatDate(String d) {
    if (d.isEmpty) return '';
    try {
      final dt = DateTime.parse(d);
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
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return d;
    }
  }

  String _formatDateTime(String dt) {
    if (dt.isEmpty) return '';
    try {
      final parsed = DateTime.parse(dt.replaceFirst(' ', 'T'));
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
      final hour = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
      final ampm = parsed.hour < 12 ? 'AM' : 'PM';
      final min = parsed.minute.toString().padLeft(2, '0');
      return '${parsed.day} ${months[parsed.month - 1]}, $hour:$min $ampm';
    } catch (_) {
      return dt;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// NOTIFICATION DETAIL BOTTOM SHEET  (fetches targets from API)
// ─────────────────────────────────────────────────────────────────────────────
class _NotificationDetailSheet extends StatefulWidget {
  final Map<String, dynamic> notification;
  final ApiService apiService;
  final Color accent,
      accentSoft,
      ink,
      inkLight,
      inkLighter,
      surface,
      border,
      white;
  final Color success, successSoft, danger, dangerSoft, warning, warningSoft;
  final Color orange, orangeSoft, purple, purpleSoft, teal, tealSoft;
  final void Function(String userId) onViewUserDetail;

  const _NotificationDetailSheet({
    required this.notification,
    required this.apiService,
    required this.accent,
    required this.accentSoft,
    required this.ink,
    required this.inkLight,
    required this.inkLighter,
    required this.surface,
    required this.border,
    required this.white,
    required this.success,
    required this.successSoft,
    required this.danger,
    required this.dangerSoft,
    required this.warning,
    required this.warningSoft,
    required this.orange,
    required this.orangeSoft,
    required this.purple,
    required this.purpleSoft,
    required this.teal,
    required this.tealSoft,
    required this.onViewUserDetail,
  });

  @override
  State<_NotificationDetailSheet> createState() =>
      _NotificationDetailSheetState();
}

class _NotificationDetailSheetState extends State<_NotificationDetailSheet> {
  bool _isLoading = true;
  Map<String, dynamic> _detailData = {};

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    // Prefer unique_notification_id (batch), fall back to notification_id
    final rawUnique = widget.notification["unique_notification_id"];
    final rawNotifId = widget.notification["notification_id"];

    String? resolvedId;
    if (rawUnique != null &&
        rawUnique.toString().isNotEmpty &&
        rawUnique.toString() != "null") {
      resolvedId = rawUnique.toString();
    } else if (rawNotifId != null &&
        rawNotifId.toString().isNotEmpty &&
        rawNotifId.toString() != "null") {
      resolvedId = rawNotifId.toString();
    }

    if (resolvedId == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final response = await widget.apiService.callApi(
        requestTag: 'get_notification_targets',
        vcon: {'unique_notification_id': resolvedId},
        requireAuth: true,
      );
      if (!mounted) return;
      // Top-level response: {"error": false, "data": {...}}
      if (response['error'] == true) {
        debugPrint('Notification targets error: ${response["message"]}');
        return;
      }
      final data = response['data'] ?? response['content']?['data'] ?? {};
      setState(() => _detailData = Map<String, dynamic>.from(data));
    } catch (e) {
      debugPrint('Error loading notification targets: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.notification['title']?.toString() ?? 'No Title';
    final categoryType = widget.notification['category_type']?.toString() ?? '';
    final frequencyType =
        widget.notification['frequency_type']?.toString() ?? '';
    final createdAt = widget.notification['created_at']?.toString() ?? '';
    final sentByName = widget.notification['sent_by_name']?.toString() ?? '';
    final sentById = widget.notification['sent_by_id']?.toString() ?? '';
    final isBot = sentByName.toLowerCase().contains('bot');

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder:
          (_, controller) => Container(
            decoration: BoxDecoration(
              color: widget.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 30,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: Column(
              children: [
                // Handle
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: widget.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: widget.orangeSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.notifications_active_rounded,
                          color: widget.orange,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: widget.ink,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              _formatDateTimeShort(createdAt),
                              style: TextStyle(
                                fontSize: 10,
                                color: widget.inkLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  height: 1,
                  color: widget.border,
                ),
                Expanded(
                  child: ListView(
                    controller: controller,
                    padding: const EdgeInsets.all(20),
                    children: [
                      // Meta chips — always visible immediately
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _chip(
                            Icons.category_rounded,
                            categoryType,
                            widget.accent,
                            widget.accentSoft,
                          ),
                          _chip(
                            Icons.autorenew_rounded,
                            frequencyType,
                            widget.teal,
                            widget.tealSoft,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      // Sender row — always visible immediately
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: widget.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: widget.border),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color:
                                    isBot ? widget.tealSoft : widget.purpleSoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                isBot
                                    ? Icons.smart_toy_rounded
                                    : Icons.person_rounded,
                                size: 16,
                                color: isBot ? widget.teal : widget.purple,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Sent by',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: widget.inkLight,
                                  ),
                                ),
                                Text(
                                  sentByName,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: widget.ink,
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              sentById,
                              style: TextStyle(
                                fontSize: 11,
                                color: widget.inkLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // ── Dynamic section: fades in when data arrives ────────
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: Curves.easeIn,
                        child:
                            _isLoading
                                ? Padding(
                                  key: const ValueKey('loading'),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 32,
                                  ),
                                  child: Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                              widget.accent,
                                            ),
                                      ),
                                    ),
                                  ),
                                )
                                : _detailData.isNotEmpty
                                ? Column(
                                  key: const ValueKey('data'),
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildSummarySection(),
                                    const SizedBox(height: 20),
                                    _buildUsersSection(),
                                  ],
                                )
                                : Padding(
                                  key: const ValueKey('empty'),
                                  padding: const EdgeInsets.all(24),
                                  child: Center(
                                    child: Text(
                                      'No batch details available for this notification.',
                                      style: TextStyle(
                                        color: widget.inkLight,
                                        fontSize: 13,
                                      ),
                                      textAlign: TextAlign.center,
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

  // ── Summary Section ────────────────────────────────────────────────────────
  Widget _buildSummarySection() {
    final notif = _detailData['notification'] as Map<String, dynamic>? ?? {};
    final summary = _detailData['summary'] as Map<String, dynamic>? ?? {};

    final content = notif['content']?.toString() ?? '';
    final totalUsers = summary['total_users'] ?? 0;
    final fcmSent = summary['fcm_sent'] ?? 0;
    final fcmFailed = summary['fcm_failed'] ?? 0;
    final fcmSkipped = summary['fcm_skipped'] ?? 0;
    final emailSent = summary['email_sent'] ?? 0;
    final emailFailed = summary['email_failed'] ?? 0;
    final emailSkipped = summary['email_skipped'] ?? 0;
    final opened = summary['opened'] ?? 0;
    final unopened = summary['unopened'] ?? 0;
    final openRate = summary['open_rate_percent'] ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Content body if available
        if (content.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: widget.accentSoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: widget.accent.withOpacity(0.15)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Message',
                  style: TextStyle(
                    fontSize: 11,
                    color: widget.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  content,
                  style: TextStyle(fontSize: 13, color: widget.ink),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Text(
          'Summary',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: widget.ink,
          ),
        ),
        const SizedBox(height: 10),
        // Targeted / Opened / Unopened
        Row(
          children: [
            _summaryTile(
              'Targeted',
              totalUsers.toString(),
              widget.accent,
              widget.accentSoft,
            ),
            const SizedBox(width: 8),
            _summaryTile(
              'Opened',
              opened.toString(),
              widget.success,
              widget.successSoft,
            ),
            const SizedBox(width: 8),
            _summaryTile(
              'Unopened',
              unopened.toString(),
              widget.warning,
              widget.warningSoft,
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Open Rate
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color:
                openRate > 50
                    ? widget.successSoft
                    : (openRate > 20 ? widget.warningSoft : widget.dangerSoft),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: (openRate > 50
                      ? widget.success
                      : (openRate > 20 ? widget.warning : widget.danger))
                  .withOpacity(0.2),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.open_in_new_rounded,
                size: 14,
                color:
                    openRate > 50
                        ? widget.success
                        : (openRate > 20 ? widget.warning : widget.danger),
              ),
              const SizedBox(width: 8),
              Text(
                'Open Rate',
                style: TextStyle(fontSize: 12, color: widget.inkLight),
              ),
              const Spacer(),
              Text(
                '$openRate%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color:
                      openRate > 50
                          ? widget.success
                          : (openRate > 20 ? widget.warning : widget.danger),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // FCM row
        _channelSummaryRow(
          icon: Icons.phone_android_rounded,
          label: 'Push (FCM)',
          sent: fcmSent,
          failed: fcmFailed,
          skipped: fcmSkipped,
        ),
        const SizedBox(height: 8),
        // Email row
        _channelSummaryRow(
          icon: Icons.email_rounded,
          label: 'Email',
          sent: emailSent,
          failed: emailFailed,
          skipped: emailSkipped,
        ),
      ],
    );
  }

  Widget _summaryTile(String label, String value, Color color, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 10.5, color: color.withOpacity(0.8)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _channelSummaryRow({
    required IconData icon,
    required String label,
    required int sent,
    required int failed,
    required int skipped,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: widget.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: widget.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: widget.inkLight),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: widget.ink,
            ),
          ),
          const Spacer(),
          _miniPill('$sent sent', widget.success, widget.successSoft),
          const SizedBox(width: 6),
          if (failed > 0) ...[
            _miniPill('$failed failed', widget.danger, widget.dangerSoft),
            const SizedBox(width: 6),
          ],
          if (skipped > 0)
            _miniPill('$skipped skipped', widget.inkLighter, widget.surface),
        ],
      ),
    );
  }

  Widget _miniPill(String text, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  // ── Users Section ──────────────────────────────────────────────────────────
  Widget _buildUsersSection() {
    final users = _detailData['users'] as List<dynamic>? ?? [];
    if (users.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Users',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: widget.ink,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: widget.accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${users.length}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: widget.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...users.map((u) => _buildUserRow(Map<String, dynamic>.from(u as Map))),
      ],
    );
  }

  Widget _buildUserRow(Map<String, dynamic> u) {
    final userName = u['user_name']?.toString() ?? 'Unknown';
    final userId = u['user_id']?.toString() ?? '';
    final fcmStatus = u['fcm_status']?.toString() ?? '';
    final fcmErrorRaw = u['fcm_error']?.toString() ?? '';
    String fcmError = fcmErrorRaw;
    if (fcmErrorRaw.isNotEmpty) {
      try {
        final parsed = Map<String, dynamic>.from(
          (fcmErrorRaw.contains('"error"'))
              ? ((() {
                // ignore: avoid_dynamic_calls
                final decoded = jsonDecode(fcmErrorRaw) as Map<String, dynamic>;
                return decoded;
              })())
              : {},
        );
        fcmError =
            (parsed['error'] as Map<String, dynamic>?)?['message']
                ?.toString() ??
            fcmErrorRaw;
      } catch (_) {
        fcmError = fcmErrorRaw;
      }
    }
    final emailStatus = u['email_status']?.toString() ?? '';
    final emailError = u['email_error']?.toString() ?? '';
    final isOpened = (u['is_opened'] ?? 0) == 1;
    final notifiedAt = u['notified_at']?.toString() ?? '';
    final fcmOpenedAt = u['fcm_opened_at']?.toString() ?? '';
    final emailSentAt = u['email_sent_at']?.toString() ?? '';

    final initials =
        userName.isNotEmpty
            ? userName
                .trim()
                .split(' ')
                .map((w) => w.isNotEmpty ? w[0] : '')
                .take(2)
                .join()
                .toUpperCase()
            : '?';

    Color _statusColor(String status) {
      switch (status) {
        case 'success':
          return widget.success;
        case 'failed':
          return widget.danger;
        case 'skipped':
          return widget.inkLighter;
        default:
          return widget.inkLighter;
      }
    }

    Color _statusBg(String status) {
      switch (status) {
        case 'success':
          return widget.successSoft;
        case 'failed':
          return widget.dangerSoft;
        case 'skipped':
          return widget.surface;
        default:
          return widget.surface;
      }
    }

    return GestureDetector(
      onTap: () => widget.onViewUserDetail(userId),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: widget.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: widget.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // User name row
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [widget.accent, widget.purple],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Center(
                    child: Text(
                      initials,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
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
                        userName,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: widget.ink,
                        ),
                      ),
                      Text(
                        userId,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: widget.inkLight,
                        ),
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
                    color: isOpened ? widget.successSoft : widget.warningSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOpened
                            ? Icons.done_all_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 11,
                        color: isOpened ? widget.success : widget.warning,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        isOpened ? 'Opened' : 'Unread',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isOpened ? widget.success : widget.warning,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Delivery details
            Row(
              children: [
                // FCM status
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _statusBg(fcmStatus),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.phone_android_rounded,
                              size: 12,
                              color: _statusColor(fcmStatus),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'FCM',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _statusColor(fcmStatus),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              fcmStatus.isEmpty ? 'N/A' : fcmStatus,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: _statusColor(fcmStatus),
                              ),
                            ),
                          ],
                        ),
                        if (fcmError.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            fcmError,
                            style: TextStyle(
                              fontSize: 9.5,
                              color: widget.inkLight,
                            ),
                          ),
                        ],
                        if (fcmOpenedAt.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Opened: ${_formatDateTimeShort(fcmOpenedAt)}',
                            style: TextStyle(
                              fontSize: 9.5,
                              color: widget.inkLight,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Email status
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _statusBg(emailStatus),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.email_rounded,
                              size: 12,
                              color: _statusColor(emailStatus),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Email',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _statusColor(emailStatus),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              emailStatus.isEmpty ? 'N/A' : emailStatus,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: _statusColor(emailStatus),
                              ),
                            ),
                          ],
                        ),
                        if (emailError != null && emailError.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            emailError,
                            style: TextStyle(
                              fontSize: 9.5,
                              color: widget.inkLight,
                            ),
                          ),
                        ],
                        if (emailSentAt.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Sent: ${_formatDateTimeShort(emailSentAt)}',
                            style: TextStyle(
                              fontSize: 9.5,
                              color: widget.inkLight,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (notifiedAt.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 11,
                    color: widget.inkLighter,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Notified: ${_formatDateTimeShort(notifiedAt)}',
                    style: TextStyle(fontSize: 10.5, color: widget.inkLight),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 14,
                    color: widget.inkLighter,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String label, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTimeShort(String dt) {
    if (dt.isEmpty) return '';
    try {
      final parsed = DateTime.parse(dt.replaceFirst(' ', 'T'));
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
      final hour = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
      final ampm = parsed.hour < 12 ? 'AM' : 'PM';
      final min = parsed.minute.toString().padLeft(2, '0');
      return '${parsed.day} ${months[parsed.month - 1]}, $hour:$min $ampm';
    } catch (_) {
      return dt;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// USER DETAIL BOTTOM SHEET  (reactive via ValueNotifier)
// ─────────────────────────────────────────────────────────────────────────────
class _UserDetailSheet extends StatelessWidget {
  final String userId;
  final ValueNotifier<bool> loadingNotifier;
  final ValueNotifier<Map<String, dynamic>> dataNotifier;
  final Color accent, accentSoft, ink, inkLight, surface, border, white;
  final Color success, successSoft, danger, dangerSoft, warning, warningSoft;
  final Color purple, purpleSoft, teal, tealSoft;

  const _UserDetailSheet({
    required this.userId,
    required this.loadingNotifier,
    required this.dataNotifier,
    required this.accent,
    required this.accentSoft,
    required this.ink,
    required this.inkLight,
    required this.surface,
    required this.border,
    required this.white,
    required this.success,
    required this.successSoft,
    required this.danger,
    required this.dangerSoft,
    required this.warning,
    required this.warningSoft,
    required this.purple,
    required this.purpleSoft,
    required this.teal,
    required this.tealSoft,
  });

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder:
          (_, controller) => Container(
            decoration: BoxDecoration(
              color: white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 30,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: Column(
              children: [
                // Handle
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: accentSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.person_search_rounded,
                          color: accent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'User Notifications',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: ink,
                              ),
                            ),
                            Text(
                              userId,
                              style: TextStyle(fontSize: 11, color: inkLight),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(height: 1, color: border),
                // Reactive body — rebuilds when loading/data changes
                Expanded(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: loadingNotifier,
                    builder: (_, isLoading, __) {
                      if (isLoading) return const _LoadingView();
                      return ValueListenableBuilder<Map<String, dynamic>>(
                        valueListenable: dataNotifier,
                        builder: (_, data, __) {
                          final summary =
                              data['summary'] as Map<String, dynamic>? ?? {};
                          final notifications =
                              data['notifications'] as List<dynamic>? ?? [];
                          return ListView(
                            controller: controller,
                            padding: const EdgeInsets.all(20),
                            children: [
                              if (summary.isNotEmpty) ...[
                                Row(
                                  children: [
                                    _summaryChip(
                                      'Total',
                                      (summary['total'] ?? 0).toString(),
                                      accent,
                                      accentSoft,
                                    ),
                                    const SizedBox(width: 8),
                                    _summaryChip(
                                      'Opened',
                                      (summary['opened'] ?? 0).toString(),
                                      success,
                                      successSoft,
                                    ),
                                    const SizedBox(width: 8),
                                    _summaryChip(
                                      'Unopened',
                                      (summary['unopened'] ?? 0).toString(),
                                      warning,
                                      warningSoft,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    _summaryChip(
                                      'FCM ✓',
                                      (summary['fcm_success'] ?? 0).toString(),
                                      teal,
                                      tealSoft,
                                    ),
                                    const SizedBox(width: 8),
                                    _summaryChip(
                                      'Email ✓',
                                      (summary['email_success'] ?? 0)
                                          .toString(),
                                      purple,
                                      purpleSoft,
                                    ),
                                    const SizedBox(width: 8),
                                    _summaryChip(
                                      'Failed',
                                      ((summary['fcm_failed'] ?? 0) +
                                              (summary['email_failed'] ?? 0))
                                          .toString(),
                                      danger,
                                      dangerSoft,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  'Notification History',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: ink,
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                              ...notifications.map(
                                (n) => _buildUserNotifItem(
                                  Map<String, dynamic>.from(n as Map),
                                ),
                              ),
                              if (notifications.isEmpty)
                                Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(
                                      'No notifications for this user',
                                      style: TextStyle(
                                        color: inkLight,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Widget _summaryChip(String label, String value, Color color, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 10.5, color: color.withOpacity(0.8)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserNotifItem(Map<String, dynamic> n) {
    final title = n['title']?.toString() ?? '(No Title)';
    final content = n['content']?.toString();
    final createdAt = n['created_at']?.toString() ?? '';
    final isOpened = (n['is_opened'] ?? 0) == 1;
    final fcmStatus = n['fcm_status']?.toString() ?? '';
    final emailStatus = n['email_status']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isOpened ? successSoft : warningSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isOpened
                          ? Icons.done_all_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 11,
                      color: isOpened ? success : warning,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      isOpened ? 'Opened' : 'Unread',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isOpened ? success : warning,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (content != null && content.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              content,
              style: TextStyle(fontSize: 12, color: inkLight),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              _miniChip(
                fcmStatus == 'success'
                    ? Icons.check_rounded
                    : Icons.close_rounded,
                'FCM',
                fcmStatus == 'success' ? success : danger,
              ),
              const SizedBox(width: 6),
              _miniChip(
                emailStatus == 'success'
                    ? Icons.check_rounded
                    : Icons.close_rounded,
                'Email',
                emailStatus == 'success' ? success : danger,
              ),
              const Spacer(),
              Text(
                _formatDateTimeShort(createdAt),
                style: TextStyle(fontSize: 10.5, color: inkLight),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniChip(IconData icon, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  String _formatDateTimeShort(String dt) {
    if (dt.isEmpty) return '';
    try {
      final parsed = DateTime.parse(dt.replaceFirst(' ', 'T'));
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
      final hour = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
      final ampm = parsed.hour < 12 ? 'AM' : 'PM';
      final min = parsed.minute.toString().padLeft(2, '0');
      return '${parsed.day} ${months[parsed.month - 1]}, $hour:$min $ampm';
    } catch (_) {
      return dt;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// USER SEARCH BOTTOM SHEET  (autocomplete + user list)
// ─────────────────────────────────────────────────────────────────────────────
class _UserSearchSheet extends StatefulWidget {
  final List<Map<String, dynamic>> users;
  final bool isLoading;
  final Color accent,
      accentSoft,
      ink,
      inkLight,
      inkLighter,
      surface,
      border,
      white;
  final void Function(String userId) onUserSelected;

  const _UserSearchSheet({
    required this.users,
    required this.isLoading,
    required this.accent,
    required this.accentSoft,
    required this.ink,
    required this.inkLight,
    required this.inkLighter,
    required this.surface,
    required this.border,
    required this.white,
    required this.onUserSelected,
  });

  @override
  State<_UserSearchSheet> createState() => _UserSearchSheetState();
}

class _UserSearchSheetState extends State<_UserSearchSheet> {
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _filtered = [];

  @override
  void initState() {
    super.initState();
    _filtered = widget.users;
    _searchController.addListener(_onSearch);
  }

  @override
  void didUpdateWidget(covariant _UserSearchSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.users != widget.users) {
      _applyFilter(_searchController.text);
    }
  }

  void _onSearch() => _applyFilter(_searchController.text);

  void _applyFilter(String query) {
    final q = query.toLowerCase().trim();
    setState(() {
      _filtered =
          q.isEmpty
              ? widget.users
              : widget.users.where((u) {
                final name = (u['first_name'] ?? '').toString().toLowerCase();
                final id = (u['user_id'] ?? '').toString().toLowerCase();
                return name.contains(q) || id.contains(q);
              }).toList();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder:
          (_, controller) => Container(
            decoration: BoxDecoration(
              color: widget.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 30,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: Column(
              children: [
                // Handle
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: widget.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F3FF),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.person_search_rounded,
                          color: Color(0xFF8B5CF6),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Search User',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: widget.ink,
                            ),
                          ),
                          Text(
                            'View notification history for a user',
                            style: TextStyle(
                              fontSize: 11,
                              color: widget.inkLight,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Search bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Container(
                    decoration: BoxDecoration(
                      color: widget.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: widget.border),
                    ),
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 14),
                          child: Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: widget.inkLighter,
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            autofocus: true,
                            style: TextStyle(
                              fontSize: 14,
                              color: widget.ink,
                              fontWeight: FontWeight.w500,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Search by name or user ID...',
                              hintStyle: TextStyle(
                                fontSize: 13,
                                color: widget.inkLighter,
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 13,
                              ),
                            ),
                          ),
                        ),
                        if (_searchController.text.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              _applyFilter('');
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: widget.inkLighter,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Count badge
                if (!widget.isLoading)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: widget.accentSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${_filtered.length} user${_filtered.length == 1 ? '' : 's'}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: widget.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Container(height: 1, color: widget.border),
                // List
                Expanded(
                  child:
                      widget.isLoading
                          ? const _LoadingView()
                          : _filtered.isEmpty
                          ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.search_off_rounded,
                                  size: 40,
                                  color: widget.inkLighter,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'No users found',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: widget.inkLight,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          )
                          : ListView.builder(
                            controller: controller,
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                            itemCount: _filtered.length,
                            itemBuilder: (_, i) {
                              final u = _filtered[i];
                              final name = u['first_name']?.toString() ?? '';
                              final uid = u['user_id']?.toString() ?? '';
                              final initials =
                                  name.isNotEmpty
                                      ? name
                                          .trim()
                                          .split(' ')
                                          .map((w) => w.isNotEmpty ? w[0] : '')
                                          .take(2)
                                          .join()
                                          .toUpperCase()
                                      : '?';
                              return GestureDetector(
                                onTap: () => widget.onUserSelected(uid),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: widget.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: widget.border),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.02),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              widget.accent,
                                              const Color(0xFF6C4EFF),
                                            ],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Center(
                                          child: Text(
                                            initials,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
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
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: widget.ink,
                                              ),
                                            ),
                                            Text(
                                              uid,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: widget.inkLight,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: widget.inkLighter,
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
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EMPLOYEE FILTER SHEET
// ─────────────────────────────────────────────────────────────────────────────
class _EmployeeFilterSheet extends StatefulWidget {
  final List<Map<String, dynamic>> employees;
  final bool isLoading;
  final String? selectedEmployeeId;
  final Color accent,
      accentSoft,
      ink,
      inkLight,
      inkLighter,
      surface,
      border,
      white;
  final void Function(String employeeId, String employeeName)
  onEmployeeSelected;
  final VoidCallback onClearFilter;

  const _EmployeeFilterSheet({
    required this.employees,
    required this.isLoading,
    required this.selectedEmployeeId,
    required this.accent,
    required this.accentSoft,
    required this.ink,
    required this.inkLight,
    required this.inkLighter,
    required this.surface,
    required this.border,
    required this.white,
    required this.onEmployeeSelected,
    required this.onClearFilter,
  });

  @override
  State<_EmployeeFilterSheet> createState() => _EmployeeFilterSheetState();
}

class _EmployeeFilterSheetState extends State<_EmployeeFilterSheet> {
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _filtered = [];

  @override
  void initState() {
    super.initState();
    _filtered = widget.employees;
    _searchController.addListener(_onSearch);
  }

  @override
  void didUpdateWidget(_EmployeeFilterSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.employees != widget.employees) {
      _applyFilter(_searchController.text);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearch() => _applyFilter(_searchController.text);

  void _applyFilter(String query) {
    final q = query.toLowerCase().trim();
    setState(() {
      _filtered =
          q.isEmpty
              ? widget.employees
              : widget.employees.where((e) {
                final name =
                    (e['employee_name'] ?? '').toString().toLowerCase();
                final id = (e['employee_id'] ?? '').toString().toLowerCase();
                final designation =
                    (e['designation_name'] ?? '').toString().toLowerCase();
                return name.contains(q) ||
                    id.contains(q) ||
                    designation.contains(q);
              }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder:
          (_, controller) => Container(
            decoration: BoxDecoration(
              color: widget.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: widget.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Icon(
                        Icons.person_search_rounded,
                        color: widget.accent,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Filter by Employee',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: widget.ink,
                        ),
                      ),
                      const Spacer(),
                      if (widget.selectedEmployeeId != null)
                        GestureDetector(
                          onTap: widget.onClearFilter,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF1F1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Clear',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.red.shade400,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    decoration: BoxDecoration(
                      color: widget.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: widget.border),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: TextStyle(fontSize: 14, color: widget.ink),
                      decoration: InputDecoration(
                        hintText: 'Search by name, ID or designation...',
                        hintStyle: TextStyle(
                          color: widget.inkLighter,
                          fontSize: 13,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: widget.inkLight,
                          size: 18,
                        ),
                        suffixIcon:
                            _searchController.text.isNotEmpty
                                ? GestureDetector(
                                  onTap: () {
                                    _searchController.clear();
                                    _applyFilter('');
                                  },
                                  child: Icon(
                                    Icons.close_rounded,
                                    color: widget.inkLight,
                                    size: 16,
                                  ),
                                )
                                : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child:
                      widget.isLoading
                          ? Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  widget.accent,
                                ),
                              ),
                            ),
                          )
                          : _filtered.isEmpty
                          ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.person_off_rounded,
                                  size: 36,
                                  color: widget.inkLighter,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'No employees found',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: widget.inkLight,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          )
                          : ListView.builder(
                            controller: controller,
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                            itemCount: _filtered.length,
                            itemBuilder: (_, i) {
                              final e = _filtered[i];
                              final name = e['employee_name']?.toString() ?? '';
                              final eid = e['employee_id']?.toString() ?? '';
                              final designation =
                                  e['designation_name']?.toString() ?? '';
                              final isSelected =
                                  eid == widget.selectedEmployeeId;
                              final initials =
                                  name
                                      .trim()
                                      .split(' ')
                                      .map((w) => w.isNotEmpty ? w[0] : '')
                                      .take(2)
                                      .join()
                                      .toUpperCase();

                              return GestureDetector(
                                onTap:
                                    () => widget.onEmployeeSelected(eid, name),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        isSelected
                                            ? widget.accentSoft
                                            : widget.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color:
                                          isSelected
                                              ? widget.accent
                                              : widget.border,
                                      width: isSelected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              widget.accent,
                                              const Color(0xFF6C4EFF),
                                            ],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Center(
                                          child: Text(
                                            initials.isNotEmpty
                                                ? initials
                                                : '?',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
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
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: widget.ink,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '$eid${designation.isNotEmpty ? '  •  $designation' : ''}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: widget.inkLight,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isSelected)
                                        Icon(
                                          Icons.check_circle_rounded,
                                          color: widget.accent,
                                          size: 18,
                                        )
                                      else
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          color: widget.inkLighter,
                                          size: 18,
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
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED WIDGETS
// ─────────────────────────────────────────────────────────────────────────────
class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF3B6FFF)),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _ErrorView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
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
                color: Color(0xFFEF4444),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Failed to load data',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF111318),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              error,
              style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: onRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B6FFF),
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
}
