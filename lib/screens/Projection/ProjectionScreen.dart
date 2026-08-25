// lib/screens/projection/projection_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart'; // Add this
import '../../services/api_service.dart';
import 'CommercialScreen.dart';

class ProjectionScreen extends StatefulWidget {
  final Map<String, dynamic> employee;

  const ProjectionScreen({super.key, required this.employee});

  @override
  State<ProjectionScreen> createState() => _ProjectionScreenState();
}

class _ProjectionScreenState extends State<ProjectionScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();
  final SharedPreferencesAsync _prefs = SharedPreferencesAsync(); // Add this

  // Add these local employee data variables
  String _employeeId = '';
  String _employeeName = '';
  String _sessionId = '';

  // Data
  List<Map<String, dynamic>> _fullProjectionList = [];
  List<Map<String, dynamic>> _filteredProjectionList = [];
  bool _isLoading = true;
  String _errorMessage = '';

  // Date & Time
  late DateTime _selectedDate;
  String _selectedNoon = 'AM';

  // Tab & Search
  late TabController _tabController;
  String _selectedTab = 'Delivered';
  String _searchQuery = '';

  // Complete button state
  bool _isCompleting = false;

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
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${days[_selectedDate.weekday - 1]}, ${months[_selectedDate.month - 1]} ${_selectedDate.day}';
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
    _selectedDate = DateTime.now();
    _selectedNoon = _selectedDate.hour < 12 ? 'AM' : 'PM';
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        setState(() {
          _selectedTab =
              _tabController.index == 0
                  ? 'Delivered'
                  : _tabController.index == 1
                  ? 'Not Delivered'
                  : 'Completed';
          _searchQuery = '';
        });
        _applyFilter();
      }
    });
    _loadEmployeeData();
    _loadProjections();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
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

  // 1. Get Projection Order List
  Future<void> _loadProjections() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final response = await _apiService.callApi(
        requestTag: 'get_projection_order',
        vcon: {
          'projection_date': _formattedDate,
          'projection_noon': _selectedNoon,
        },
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
          _errorMessage = content['message'] ?? 'Failed to load projections';
          _isLoading = false;
        });
        return;
      }

      final rawData = content['projection'];
      final fullList =
          rawData is List
              ? List<Map<String, dynamic>>.from(rawData.whereType<Map>())
              : <Map<String, dynamic>>[];

      setState(() {
        _fullProjectionList = fullList;
        _isLoading = false;
      });

      _applyFilter();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  // 2. Complete Projection
  Future<void> _completeProjection() async {
    if (_isCompleting) return;

    setState(() {
      _isCompleting = true;
    });

    // Re-read from SharedPreferences at call time — guaranteed to be current.
    final auth = await _apiService.getAuthContext();
    final staffId =
        auth['employee_id']?.isNotEmpty == true
            ? auth['employee_id']!
            : _employeeId;
    final staffName =
        auth['employee_name']?.isNotEmpty == true
            ? auth['employee_name']!
            : _employeeName;

    try {
      final response = await _apiService.callApi(
        requestTag: 'complete_projection',
        vcon: {
          'projection_date': _formattedDate,
          'projection_bill_date': _formattedDate,
          'projection_noon': _selectedNoon,
          'status': 'Start',
          'delivered': 'true',
          'staff_id': staffId,
          'staff_name': staffName,
        },
        requireAuth: true,
      );

      if (!mounted) return;

      Map<String, dynamic> content = {};
      final rawContent = response['content'];
      if (rawContent is Map<String, dynamic>) {
        content = rawContent;
      }

      if (content['error'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(content['message'] ?? 'Completion failed')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Projection Completed Successfully!')),
        );
        // Refresh data after completion
        await _loadProjections();
      }

      setState(() {
        _isCompleting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCompleting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  // 3. Get Bills (called after completion or manually)
  Future<void> _getBills() async {
    try {
      final response = await _apiService.callApi(
        requestTag: 'get_bills',
        vcon: {'bill_date': _formattedDate, 'bill_noon': _selectedNoon},
        requireAuth: true,
      );

      // Bills data can be used for verification
      debugPrint('Bills response: $response');
    } catch (e) {
      debugPrint('Error getting bills: $e');
    }
  }

  // ==================== FILTER LOGIC ====================

  // Create UI list (remove Combo_Product rows)
  List<Map<String, dynamic>> get _uiList {
    return _fullProjectionList
        .where((item) => item['type'] != 'Combo_Product')
        .toList();
  }

  void _applyFilter() {
    // First filter by tab
    List<Map<String, dynamic>> filtered = [];

    switch (_selectedTab) {
      case 'Delivered':
        filtered =
            _uiList.where((item) {
              final delivered =
                  item['delivered']?.toString().trim().toLowerCase() ?? '';
              final status =
                  item['projection_status']?.toString().trim().toLowerCase() ??
                  '';
              return delivered == 'true' && status == 'open';
            }).toList();
        break;

      case 'Not Delivered':
        filtered =
            _uiList.where((item) {
              final delivered =
                  item['delivered']?.toString().trim().toLowerCase() ?? '';
              final status =
                  item['projection_status']?.toString().trim().toLowerCase() ??
                  '';
              return delivered == 'false' && status == 'open';
            }).toList();
        break;

      case 'Completed':
        filtered =
            _uiList.where((item) {
              final status =
                  item['projection_status']?.toString().trim().toLowerCase() ??
                  '';
              return status == 'close' || status == 'closed';
            }).toList();
        break;
    }

    // Then apply search filter
    if (_searchQuery.isNotEmpty) {
      filtered =
          filtered.where((item) {
            final userId = item['user_id']?.toString().toLowerCase() ?? '';
            final username = item['username']?.toString().toLowerCase() ?? '';
            final productName =
                item['product_name']?.toString().toLowerCase() ?? '';
            final query = _searchQuery.toLowerCase();
            return userId.contains(query) ||
                username.contains(query) ||
                productName.contains(query);
          }).toList();
    }

    setState(() {
      _filteredProjectionList = filtered;
    });
  }

  // ==================== UI HELPERS ====================

  String _getCustomerName(Map<String, dynamic> item) {
    final userId = item['user_id']?.toString() ?? '';
    final userIdShort =
        userId.contains('_')
            ? userId.substring(userId.lastIndexOf('_') + 1)
            : userId;
    final firstName = item['username']?.toString() ?? '';
    final lastName = item['last_name']?.toString() ?? '';
    final name = [firstName, lastName].where((s) => s.isNotEmpty).join(' ');
    return name.isNotEmpty ? '$name ($userIdShort)' : userIdShort;
  }

  String _getAppNameAndCluster(Map<String, dynamic> item) {
    final appFirst = item['app_first_name']?.toString() ?? '';
    final appMiddle = item['app_middle_name']?.toString() ?? '';
    final appLast = item['app_last_name']?.toString() ?? '';
    final cluster = item['cluster_name']?.toString() ?? '';

    final appName = [
      appFirst,
      appMiddle,
      appLast,
    ].where((s) => s.isNotEmpty).join(' ');

    if (appName.isNotEmpty && cluster.isNotEmpty) {
      return '$appName ($cluster)';
    } else if (appName.isNotEmpty) {
      return appName;
    } else if (cluster.isNotEmpty) {
      return cluster;
    }
    return '-';
  }

  Color _getCardColor(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? '';
    final status = item['status']?.toString() ?? '';
    final projectionStatus = item['projection_status']?.toString() ?? '';

    if (type == 'Sample' && status == 'Start') {
      return _sampleCardBg;
    }
    if (projectionStatus == 'open' && status == 'Start') {
      return _white;
    }
    return _surface;
  }

  bool _showCompleteButton() {
    return _selectedTab == 'Delivered' && _filteredProjectionList.isNotEmpty;
  }

  // ==================== BUILD ====================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildDateSelector(),
            _buildTabBar(),
            if (_showCompleteButton()) _buildCompleteButton(),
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

  Widget _buildDateSelector() {
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final selectedOnly = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    final canGoNext = selectedOnly.isBefore(todayOnly);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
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
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        size: 20,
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
                            size: 15,
                            color: _accent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _displayDate,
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
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: canGoNext ? _accent : _border,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          // ── AM / PM toggle ──────────────────────────────────────────────────
          Container(
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border),
            ),
            child: Row(
              children:
                  ['AM', 'PM'].map((noon) {
                    final selected = _selectedNoon == noon;
                    return GestureDetector(
                      onTap: () {
                        if (_selectedNoon != noon) {
                          setState(() => _selectedNoon = noon);
                          _loadProjections();
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: selected ? _accent : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          noon,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: selected ? _white : _inkLight,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      color: _white,
      child: Column(
        children: [
          TabBar(
            controller: _tabController,
            indicatorColor: _accent,
            labelColor: _accent,
            unselectedLabelColor: _inkLight,
            labelStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
            tabs: const [
              Tab(text: 'Delivered'),
              Tab(text: 'Not Delivered'),
              Tab(text: 'Completed'),
            ],
          ),
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search by name, ID or product...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                filled: true,
                fillColor: _surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
              onChanged: (value) {
                setState(() => _searchQuery = value);
                _applyFilter();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompleteButton() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      color: _white,
      child: GestureDetector(
        onTap: _isCompleting ? null : _completeProjection,
        child: Container(
          height: 50,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(
            child:
                _isCompleting
                    ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(_white),
                      ),
                    )
                    : const Text(
                      'Complete Projection',
                      style: TextStyle(
                        color: _white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
          ),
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
        final item = _filteredProjectionList[index];
        return _ProjectionCard(
          item: item,
          fullList: _fullProjectionList,
          onRefresh: _loadProjections,
          index: index + 1,
        );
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _InfoSheet(
            projectionList: _fullProjectionList,
            employeeId: widget.employee['employee_id'],
            sessionId: widget.employee['session_id'],
            date: _formattedDate,
            noon: _selectedNoon,
          ),
    );
  }
}

// ==================== PROJECTION CARD ====================

class _ProjectionCard extends StatefulWidget {
  final Map<String, dynamic> item;
  final List<Map<String, dynamic>> fullList;
  final VoidCallback onRefresh;
  final int index;

  const _ProjectionCard({
    required this.item,
    required this.fullList,
    required this.onRefresh,
    required this.index,
  });

  @override
  State<_ProjectionCard> createState() => _ProjectionCardState();
}

class _ProjectionCardState extends State<_ProjectionCard> {
  bool _expanded = false;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _cowMilkBg = Color(0xFFE8F5E9);
  static const Color _buffaloMilkBg = Color(0xFFFFF3E0);
  static const Color _sampleCardBg = Color(0xFFFFF8E7);

  String get _customerName {
    final userId = widget.item['user_id']?.toString() ?? '';
    final userIdShort =
        userId.contains('_')
            ? userId.substring(userId.lastIndexOf('_') + 1)
            : userId;
    final firstName = widget.item['username']?.toString() ?? '';
    final lastName = widget.item['last_name']?.toString() ?? '';
    final name = [firstName, lastName].where((s) => s.isNotEmpty).join(' ');
    return name.isNotEmpty ? '$name ($userIdShort)' : userIdShort;
  }

  String get _appNameAndCluster {
    final appFirst = widget.item['app_first_name']?.toString() ?? '';
    final appMiddle = widget.item['app_middle_name']?.toString() ?? '';
    final appLast = widget.item['app_last_name']?.toString() ?? '';
    final cluster = widget.item['cluster_name']?.toString() ?? '';

    final appName = [
      appFirst,
      appMiddle,
      appLast,
    ].where((s) => s.isNotEmpty).join(' ');

    if (appName.isNotEmpty && cluster.isNotEmpty) return '$appName ($cluster)';
    if (appName.isNotEmpty) return appName;
    if (cluster.isNotEmpty) return cluster;
    return '-';
  }

  Color get _cardColor {
    final type = widget.item['type']?.toString() ?? '';
    final status = widget.item['status']?.toString() ?? '';
    final projectionStatus = widget.item['projection_status']?.toString() ?? '';

    if (type == 'Sample' && status == 'Start') return _sampleCardBg;
    if (projectionStatus == 'open' && status == 'Start') return _white;
    return _surface;
  }

  bool get _isCombo => widget.item['type'] == 'Combo';

  List<Map<String, dynamic>> get _comboChildren {
    return widget.fullList
        .where((item) {
          return item['user_id'] == widget.item['user_id'] &&
              item['guoru_id'] == widget.item['guoru_id'] &&
              item['type'] == 'Combo_Product';
        })
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(16),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Main Content
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Row
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: () {
                          final cat =
                              widget.item['product_category_id']?.toString() ??
                              '';
                          final pid =
                              widget.item['product_id']?.toString() ?? '';
                          final name =
                              widget.item['product_name']?.toString() ?? '';
                          final isMilk =
                              cat == 'PCID_00001' || cat == 'PCID_00024';
                          final isCow = pid == 'PID_00001';
                          final isBuffalo = pid == 'PID_00002';
                          if (!isMilk) return _accentSoft;
                          if (isCow) return _cowMilkBg;
                          if (isBuffalo) return _buffaloMilkBg;
                          return _accentSoft; // Fallback
                        }(),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: () {
                          final cat =
                              widget.item['product_category_id']?.toString() ??
                              '';
                          final pid =
                              widget.item['product_id']?.toString() ?? '';
                          final name =
                              widget.item['product_name']?.toString() ?? '';
                          final isMilk =
                              cat == 'PCID_00001' || cat == 'PCID_00024';
                          final isCow = pid == 'PID_00001';
                          final isBuffalo = pid == 'PID_00002';
                          if (!isMilk) {
                            return const Icon(
                              Icons.shopping_bag_outlined,
                              size: 18,
                              color: _accent,
                            );
                          }
                          if (isCow) {
                            return const Text(
                              '🐄',
                              style: TextStyle(fontSize: 20),
                            );
                          }
                          if (isBuffalo) {
                            return const Text(
                              '🐃',
                              style: TextStyle(fontSize: 20),
                            );
                          }
                          return const Icon(
                            Icons.shopping_bag_outlined,
                            size: 18,
                            color: _accent,
                          );
                        }(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _customerName,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _appNameAndCluster,
                            style: TextStyle(fontSize: 11, color: _inkLight),
                          ),
                        ],
                      ),
                    ),
                    // Expand button for Combo
                    if (_isCombo && _comboChildren.isNotEmpty)
                      GestureDetector(
                        onTap: () => setState(() => _expanded = !_expanded),
                        child: Icon(
                          _expanded ? Icons.expand_less : Icons.expand_more,
                          color: _accent,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(color: _border, height: 1),
                const SizedBox(height: 12),

                // Product Section
                if (_isCombo) ...[
                  _buildComboSection(),
                ] else ...[
                  _buildNormalProductSection(),
                ],
              ],
            ),
          ),

          // Expanded Combo Items
          if (_isCombo && _expanded)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(16),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Combo Items',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _inkLight,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._comboChildren.map(
                    (child) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              child['product_name']?.toString() ?? '',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            child['qty']?.toString() ?? '',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildComboSection() {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: _accentSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.grid_view_rounded, size: 20, color: _accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Combo',
                style: TextStyle(fontSize: 10, color: _inkLight),
              ),
              Text(
                widget.item['product_name']?.toString() ?? '',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: _comboChildren.isNotEmpty ? _success : _inkLight,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '${_comboChildren.length} items',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: _white,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNormalProductSection() {
    final productCategoryId =
        widget.item['product_category_id']?.toString() ?? '';
    final productId = widget.item['product_id']?.toString() ?? '';
    final isMilk =
        productCategoryId == 'PCID_00001' || productCategoryId == 'PCID_00024';
    final isMilkCategory = productCategoryId == 'PCID_00001';
    final isCowMilk =
        productId == 'PID_00001' ||
        (widget.item['product_name']?.toString().contains('Regular') ?? false);

    final iconColor =
        isMilk ? (isCowMilk ? Colors.green : Colors.orange) : _accent;

    // Packet counts (only relevant for PCID_00001)
    final int packetQ =
        int.tryParse(widget.item['packet_quarter']?.toString() ?? '0') ?? 0;
    final int packetH =
        int.tryParse(widget.item['packet_half']?.toString() ?? '0') ?? 0;
    final int packetF =
        int.tryParse(widget.item['packet_full']?.toString() ?? '0') ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Top row: icon + product name + qty ──────────────────────
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Product',
                    style: TextStyle(fontSize: 10, color: _inkLight),
                  ),
                  Text(
                    widget.item['product_name']?.toString() ?? '',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Text(
                  'Qty',
                  style: TextStyle(fontSize: 10, color: _inkLight),
                ),
                Text(
                  widget.item['qty']?.toString() ?? '0',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _accent,
                  ),
                ),
              ],
            ),
          ],
        ),

        // ── Packet breakdown row (milk category only) ────────────────
        if (isMilkCategory) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isCowMilk ? _cowMilkBg : _buffaloMilkBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _packetBadge('¼ Ltr', packetQ, iconColor),
                Container(
                  width: 1,
                  height: 30,
                  color: iconColor.withOpacity(0.2),
                ),
                _packetBadge('½ Ltr', packetH, iconColor),
                Container(
                  width: 1,
                  height: 30,
                  color: iconColor.withOpacity(0.2),
                ),
                _packetBadge('1 Ltr', packetF, iconColor),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Inline packet count badge shown on the card.
  Widget _packetBadge(String label, int count, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: color.withOpacity(0.7),
          ),
        ),
      ],
    );
  }
}

// ==================== INFO SHEET ====================

class _InfoSheet extends StatefulWidget {
  final List<Map<String, dynamic>> projectionList;
  final String? employeeId;
  final String? sessionId;
  final String date;
  final String noon;

  const _InfoSheet({
    required this.projectionList,
    this.employeeId,
    this.sessionId,
    required this.date,
    required this.noon,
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
      final response = await _apiService.callApi(
        requestTag: 'cluster_milk_packet_count',
        vcon: {'projection_date': widget.date, 'projection_noon': widget.noon},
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
    // ── packet counts ONLY for milk category (PCID_00001) ──────────
    // key = product_name, value = {quarter, half, full}
    final Map<String, Map<String, int>> milkPackets = {};

    for (final item in widget.projectionList) {
      final productName = item['product_name']?.toString() ?? '';
      final categoryId = item['product_category_id']?.toString() ?? '';
      final qty = double.tryParse(item['qty']?.toString() ?? '0') ?? 0;

      if (productName.isNotEmpty && qty > 0) {
        productQtys[productName] = (productQtys[productName] ?? 0) + qty;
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
                              '${entry.value} Ltr',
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
                        _packetChip('¼ Ltr', counts['quarter']!, headerText),
                        Container(width: 1, height: 36, color: _border),
                        _packetChip('½ Ltr', counts['half']!, headerText),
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
            q: '¼ Ltr',
            h: '½ Ltr',
            f: '1 Ltr',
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
