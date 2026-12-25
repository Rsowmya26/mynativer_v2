// lib/screens/line_up/line_up_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../mixins/page_analytics_mixin.dart';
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
// MODELS
// ─────────────────────────────────────────────────────────────────────────────
class LineUpUser {
  final String userId;
  final String userName;
  final String clusterId;
  final String clusterName;
  final String mobileNumber;
  final String emailId;
  final String address;
  final String latLong;
  final int newAmLineUp;
  final int newPmLineUp;
  final int? purchaseAmLineUp;
  final int? purchasePmLineUp;

  const LineUpUser({
    required this.userId,
    required this.userName,
    required this.clusterId,
    required this.clusterName,
    required this.mobileNumber,
    required this.emailId,
    required this.address,
    required this.latLong,
    required this.newAmLineUp,
    required this.newPmLineUp,
    this.purchaseAmLineUp,
    this.purchasePmLineUp,
  });

  int get amLineUp => purchaseAmLineUp ?? newAmLineUp;
  int get pmLineUp => purchasePmLineUp ?? newPmLineUp;

  LineUpUser copyWith({
    int? newAmLineUp,
    int? newPmLineUp,
    int? purchaseAmLineUp,
    int? purchasePmLineUp,
  }) => LineUpUser(
    userId: userId,
    userName: userName,
    clusterId: clusterId,
    clusterName: clusterName,
    mobileNumber: mobileNumber,
    emailId: emailId,
    address: address,
    latLong: latLong,
    newAmLineUp: newAmLineUp ?? this.newAmLineUp,
    newPmLineUp: newPmLineUp ?? this.newPmLineUp,
    purchaseAmLineUp: purchaseAmLineUp ?? this.purchaseAmLineUp,
    purchasePmLineUp: purchasePmLineUp ?? this.purchasePmLineUp,
  );

  factory LineUpUser.fromJson(Map<String, dynamic> j) => LineUpUser(
    userId: j['user_id']?.toString() ?? '',
    userName: j['user_name']?.toString() ?? '',
    clusterId: j['cluster_id']?.toString() ?? '',
    clusterName: j['cluster_name']?.toString() ?? '',
    mobileNumber: j['mobile_number']?.toString() ?? '',
    emailId: j['email_id']?.toString() ?? '',
    address: j['address']?.toString() ?? '',
    latLong: j['lat_long']?.toString() ?? '',
    newAmLineUp: int.tryParse(j['new_am_line_up']?.toString() ?? '0') ?? 0,
    newPmLineUp: int.tryParse(j['new_pm_line_up']?.toString() ?? '0') ?? 0,
    purchaseAmLineUp: int.tryParse(j['purchase_am_line_up']?.toString() ?? ''),
    purchasePmLineUp: int.tryParse(j['purchase_pm_line_up']?.toString() ?? ''),
  );
}

class LineUpCluster {
  final String clusterId;
  final String clusterName;
  final String department;

  const LineUpCluster({
    required this.clusterId,
    required this.clusterName,
    required this.department,
  });

  factory LineUpCluster.fromJson(Map<String, dynamic> j) => LineUpCluster(
    clusterId: j['cluster_id']?.toString() ?? '',
    clusterName: j['cluster_name']?.toString() ?? '',
    department: j['department']?.toString() ?? '',
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class LineUpScreen extends StatefulWidget {
  const LineUpScreen({super.key});

  @override
  State<LineUpScreen> createState() => _LineUpScreenState();
}

class _LineUpScreenState extends State<LineUpScreen> with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'Operations';

  @override
  String getAnalyticsPageName() => 'LineUp';

  final ApiService _apiService = ApiService();

  // ── State ──────────────────────────────────────────────────────────────────
  List<LineUpUser> _users = [];
  List<LineUpCluster> _clusters = [];

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String _errorMessage = '';

  int _currentPage = 1;
  static const int _perPage = 50;

  // Filters
  String _selectedDepartment = 'Delivery'; // 'Delivery' or 'Purchase'
  String _selectedClusterId = '';
  bool _isAM = true; // true = AM, false = PM

  // ── Initialization ────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _fetchClusters();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  final ScrollController _scrollController = ScrollController();

  // ── Helper to extract data from response ────────────────────────────────
  dynamic _getDataFromResponse(Map<String, dynamic> res, String key) {
    // Try direct access first
    if (res.containsKey(key)) {
      return res[key];
    }
    // Try content wrapper
    if (res['content'] != null && res['content'][key] != null) {
      return res['content'][key];
    }
    // Try data wrapper
    if (res['data'] != null && res['data'][key] != null) {
      return res['data'][key];
    }
    return null;
  }

  // ── API Calls ─────────────────────────────────────────────────────────────
  Future<void> _fetchClusters() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _clusters = [];
      _selectedClusterId = '';
    });

    try {
      final res = await _apiService.callApi(
        requestTag: 'get_routine_cluster_list',
        vcon: {'department': _selectedDepartment},
        requireAuth: true,
      );

      if (!mounted) return;

      print('🔵 Cluster Response: $res');

      if (res['error'] == true) {
        setState(() {
          _errorMessage =
              res['message']?.toString() ?? 'Failed to load clusters';
          _isLoading = false;
        });
        return;
      }

      // Get clusters from response
      List<dynamic> rawClusters = _getDataFromResponse(res, 'clusters') ?? [];

      print('🔵 Raw clusters count: ${rawClusters.length}');

      final clusters =
          rawClusters
              .whereType<Map>()
              .map((e) => LineUpCluster.fromJson(Map<String, dynamic>.from(e)))
              .where((c) => c.department == _selectedDepartment)
              .toList();

      print('🔵 Filtered clusters count: ${clusters.length}');

      setState(() {
        _clusters = clusters;
        _isLoading = false;
        if (_clusters.isNotEmpty) {
          _selectedClusterId = _clusters.first.clusterId;
          _loadUsers();
        } else {
          _errorMessage =
              'No clusters found for ${_selectedDepartment} department';
          _users = [];
        }
      });
    } catch (e) {
      if (!mounted) return;
      print('🔴 Error fetching clusters: $e');
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _clusters = [];
      });
    }
  }

  Future<void> _loadUsers({bool loadMore = false}) async {
    if (_isLoading || _isLoadingMore) return;
    if (loadMore && !_hasMore) return;
    if (_selectedClusterId.isEmpty) {
      setState(() {
        _isLoading = false;
        _users = [];
      });
      return;
    }

    setState(() {
      if (loadMore) {
        _isLoadingMore = true;
      } else {
        _isLoading = true;
        _errorMessage = '';
      }
    });

    try {
      final page = loadMore ? _currentPage + 1 : 1;
      final sortBy = _getSortBy();

      final vcon = <String, dynamic>{
        'page': page,
        'per_page': _perPage,
        'sort_by': [sortBy],
      };

      if (_selectedDepartment == 'Delivery') {
        vcon['customer'] = 1;
        vcon['cluster_id'] = _selectedClusterId;
      } else {
        vcon['supplier'] = 1;
        vcon['purchase_cluster_id'] = _selectedClusterId;
      }

      print('🔵 Loading users with: $vcon');

      final res = await _apiService.callApi(
        requestTag: 'user_line_up_list',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      print('🔵 User Response: $res');

      if (res['error'] == true) {
        setState(() {
          _errorMessage = res['message']?.toString() ?? 'Failed to load users';
          _isLoading = false;
          _isLoadingMore = false;
        });
        return;
      }

      // Get users from response - handle both direct and wrapped responses
      List<dynamic> rawUsers = _getDataFromResponse(res, 'users') ?? [];

      // Get total records - handle both direct and wrapped
      int totalRecords = 0;
      if (res.containsKey('total_records')) {
        totalRecords =
            int.tryParse(res['total_records']?.toString() ?? '0') ?? 0;
      } else if (res['content'] != null &&
          res['content']['total_records'] != null) {
        totalRecords =
            int.tryParse(res['content']['total_records']?.toString() ?? '0') ??
            0;
      } else if (res['data'] != null && res['data']['total_records'] != null) {
        totalRecords =
            int.tryParse(res['data']['total_records']?.toString() ?? '0') ?? 0;
      }

      print('🔵 Raw users count: ${rawUsers.length}');
      print('🔵 Total records: $totalRecords');

      final users =
          rawUsers
              .whereType<Map>()
              .map((e) => LineUpUser.fromJson(Map<String, dynamic>.from(e)))
              .toList();

      print('🔵 Parsed users count: ${users.length}');

      setState(() {
        if (loadMore) {
          _users.addAll(users);
          _currentPage = page;
        } else {
          _users = users;
          _currentPage = 1;
        }
        _hasMore = _users.length < totalRecords;
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      print('🔴 Error loading users: $e');
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  String _getSortBy() {
    if (_selectedDepartment == 'Delivery') {
      return _isAM ? 'new_am_line_up' : 'new_pm_line_up';
    } else {
      return _isAM ? 'purchase_am_line_up' : 'purchase_pm_line_up';
    }
  }

  // Same field naming as _getSortBy, kept separate so the meaning is clear
  // at each call site (which field to bump when persisting a reorder).
  String _lineUpFieldKey() => _getSortBy();

  // ── Drag & Drop reorder ───────────────────────────────────────────────────
  Future<void> _handleReorder(int oldIndex, int newIndex) async {
    if (newIndex > _users.length) newIndex = _users.length;
    if (newIndex > oldIndex) newIndex -= 1;
    if (oldIndex == newIndex) return;

    HapticFeedback.mediumImpact();

    final start = oldIndex < newIndex ? oldIndex : newIndex;
    final end = oldIndex < newIndex ? newIndex : oldIndex;

    setState(() {
      final moved = _users.removeAt(oldIndex);
      _users.insert(newIndex, moved);
    });

    await _persistLineUpOrder(start, end);
  }

  // Renumbers every user between [start, end] (inclusive) to match their new
  // position and pushes those line-up numbers to the server in one bulk call.
  Future<void> _persistLineUpOrder(int start, int end) async {
    final field = _lineUpFieldKey();
    final updates = <Map<String, dynamic>>[
      for (int i = start; i <= end; i++)
        {'user_id': _users[i].userId, field: (i + 1).toString()},
    ];

    if (updates.isEmpty) return;

    try {
      final res = await _apiService.callApi(
        requestTag: 'update_user_line_up',
        vcon: {'updates': updates},
        requireAuth: true,
      );

      if (!mounted) return;

      if (res['error'] == true) {
        _showSnack(
          res['message']?.toString() ?? 'Failed to update line up order',
        );
        return;
      }

      setState(() {
        for (int i = start; i <= end; i++) {
          final u = _users[i];
          _users[i] = u.copyWith(
            newAmLineUp: field == 'new_am_line_up' ? i + 1 : null,
            newPmLineUp: field == 'new_pm_line_up' ? i + 1 : null,
            purchaseAmLineUp: field == 'purchase_am_line_up' ? i + 1 : null,
            purchasePmLineUp: field == 'purchase_pm_line_up' ? i + 1 : null,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      _showSnack(
        'Failed to update line up order: '
        '${e.toString().replaceFirst('Exception: ', '')}',
      );
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _resetAndLoadUsers() async {
    setState(() {
      _currentPage = 1;
      _hasMore = true;
      _users = [];
    });
    await _loadUsers();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  Future<void> _callNumber(String number) async {
    final uri = Uri(scheme: 'tel', path: number);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (_) {
      // Silently ignore
    }
  }

  Future<void> _openMap(String latLong) async {
    final parts = latLong.split(',');
    if (parts.length != 2) return;

    final lat = double.tryParse(parts[0].trim());
    final lng = double.tryParse(parts[1].trim());
    if (lat == null || lng == null) return;

    // Try a native map-app URI first (drops a pin at the exact point),
    // then fall back to Google Maps in the browser.
    final geoUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng');
    final webUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );

    try {
      if (await canLaunchUrl(geoUri)) {
        await launchUrl(geoUri);
        return;
      }
      if (await canLaunchUrl(webUri)) {
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      // Silently ignore
    }
  }

  // ── UI ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            _buildDepartmentToggle(),
            _buildFilterRow(),
            Expanded(
              child:
                  _isLoading && _users.isEmpty
                      ? _buildShimmer()
                      : _errorMessage.isNotEmpty
                      ? _buildError()
                      : _users.isEmpty
                      ? _buildEmpty()
                      : _buildUserList(),
            ),
          ],
        ),
      ),
    );
  }

  // ── App Bar ──────────────────────────────────────────────────────────────────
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
            child: const Icon(
              Icons.reorder_rounded,
              size: 18,
              color: _white,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Line Up',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 44),
        ],
      ),
    );
  }

  // ── Department Toggle (Delivery / Purchase) ──────────────────────────────
  Widget _buildDepartmentToggle() {
    return Container(
      color: _white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          _departmentChip('Delivery'),
          const SizedBox(width: 8),
          _departmentChip('Purchase'),
        ],
      ),
    );
  }

  Widget _departmentChip(String department) {
    final isSelected = _selectedDepartment == department;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (isSelected) return;
          HapticFeedback.selectionClick();
          setState(() {
            _selectedDepartment = department;
            _selectedClusterId = '';
            _users = [];
            _clusters = [];
            _currentPage = 1;
            _hasMore = true;
            _errorMessage = '';
          });
          _fetchClusters();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient:
                isSelected
                    ? const LinearGradient(colors: [_accent, _accentDeep])
                    : null,
            color: isSelected ? null : _surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: isSelected ? _accent : _border),
          ),
          child: Text(
            department,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: isSelected ? _white : _inkLight,
            ),
          ),
        ),
      ),
    );
  }

  // ── Filter Row (Cluster + AM/PM Toggle) ──────────────────────────────────
  Widget _buildFilterRow() {
    return Container(
      color: _white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          Expanded(child: _buildClusterDropdown()),
          const SizedBox(width: 10),
          _buildAmPmToggle(),
        ],
      ),
    );
  }

  Widget _buildClusterDropdown() {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value:
              _clusters.any((c) => c.clusterId == _selectedClusterId)
                  ? _selectedClusterId
                  : null,
          hint: const Text(
            'Select Cluster',
            style: TextStyle(fontSize: 12, color: _inkLight),
          ),
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _accent),
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
          dropdownColor: _white,
          items:
              _clusters.map((cluster) {
                return DropdownMenuItem<String>(
                  value: cluster.clusterId,
                  child: Text(
                    cluster.clusterName,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
          onChanged: (value) {
            if (value != null && value != _selectedClusterId) {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedClusterId = value;
                _users = [];
                _currentPage = 1;
                _hasMore = true;
              });
              _loadUsers();
            }
          },
        ),
      ),
    );
  }

  Widget _buildAmPmToggle() {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(children: [_amPmChip('AM', true), _amPmChip('PM', false)]),
    );
  }

  Widget _amPmChip(String label, bool isAM) {
    final isSelected = _isAM == isAM;
    return GestureDetector(
      onTap: () {
        if (isSelected) return;
        HapticFeedback.selectionClick();
        setState(() {
          _isAM = isAM;
          _users = [];
          _currentPage = 1;
          _hasMore = true;
        });
        _loadUsers();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? _accent : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: isSelected ? _white : _inkLight,
          ),
        ),
      ),
    );
  }

  // ── User List ──────────────────────────────────────────────────────────────
  Widget _buildUserList() {
    return RefreshIndicator(
      color: _accent,
      onRefresh: _resetAndLoadUsers,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollEndNotification) {
            final metrics = notification.metrics;
            if (metrics.pixels >= metrics.maxScrollExtent - 100 &&
                _hasMore &&
                !_isLoadingMore &&
                !_isLoading) {
              _loadUsers(loadMore: true);
            }
          }
          return false;
        },
        child: ReorderableListView.builder(
          scrollController: _scrollController,
          buildDefaultDragHandles: false,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          // The "load more" row lives in the (never-draggable) footer slot,
          // so drag indices below only ever refer to real users.
          footer: _hasMore ? _buildLoadMoreIndicator() : null,
          itemCount: _users.length,
          onReorder: _handleReorder,
          itemBuilder: (ctx, index) {
            final user = _users[index];
            final itemKey = user.userId.isNotEmpty ? user.userId : 'row_$index';
            return _buildUserCard(user, index, key: ValueKey(itemKey));
          },
        ),
      ),
    );
  }

  Widget _buildLoadMoreIndicator() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child:
            _isLoadingMore
                ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: _accent,
                  ),
                )
                : const SizedBox.shrink(),
      ),
    );
  }

  // ── User Card ─────────────────────────────────────────────────────────────
  Widget _buildUserCard(LineUpUser user, int index, {required Key key}) {
    final lineUpNumber = _isAM ? user.amLineUp : user.pmLineUp;
    final isVisible = lineUpNumber > 0;
    // Strip the first 5 characters of the user id per requirement.
    final displayUserId =
        user.userId.length > 5 ? user.userId.substring(5) : user.userId;
    final hasLocation =
        user.address.isNotEmpty || user.latLong.trim().isNotEmpty;
    final canOpenMap = user.latLong.trim().isNotEmpty;

    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Row 1: serial number, user name ... line up number
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_accent, _accentDeep],
                        ),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        user.userName.isNotEmpty ? user.userName : '—',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Line Up Number (row end corner)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color:
                            isVisible ? _success.withOpacity(0.12) : _surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isVisible ? _success : _border,
                        ),
                      ),
                      child: Text(
                        lineUpNumber.toString(),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: isVisible ? _success : _inkLighter,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    // Drag handle — press and drag to reorder the line up.
                    ReorderableDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          size: 20,
                          color: _inkLighter,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Row 2: user id, mobile number, cluster name
                Row(
                  children: [
                    if (displayUserId.isNotEmpty)
                      Flexible(
                        child: Text(
                          displayUserId,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _inkLight,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    if (user.mobileNumber.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 5),
                        child: Text(
                          '•',
                          style: TextStyle(fontSize: 11.5, color: _inkLighter),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _callNumber(user.mobileNumber),
                        behavior: HitTestBehavior.opaque,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.phone_outlined,
                              size: 11,
                              color: _accent,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              user.mobileNumber,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _accent,
                                decoration: TextDecoration.underline,
                                decorationColor: Color(0x4D3B6FFF),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (user.clusterName.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 5),
                        child: Text(
                          '•',
                          style: TextStyle(fontSize: 11.5, color: _inkLighter),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          user.clusterName,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: _inkLight,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          // Divider + location — only rendered when there's something to show.
          if (hasLocation) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Divider(height: 1, color: _border),
            ),
            // Address takes the full card width (ellipsis if too long).
            // Tapping it jumps straight to the map using the stored lat/long.
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: GestureDetector(
                onTap: canOpenMap ? () => _openMap(user.latLong) : null,
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 12,
                      color: _inkLight,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        user.address.isNotEmpty ? user.address : user.latLong,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: canOpenMap ? _accent : _inkLight,
                          decoration:
                              canOpenMap ? TextDecoration.underline : null,
                          decorationColor: const Color(0x4D3B6FFF),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Shimmer ────────────────────────────────────────────────────────────────
  Widget _buildShimmer() {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: 6,
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }

  // ── Error ──────────────────────────────────────────────────────────────────
  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [_danger.withOpacity(0.1), _warning.withOpacity(0.1)],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: _danger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Could not load data',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: _resetAndLoadUsers,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: _accent.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: _white, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: _white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Empty ──────────────────────────────────────────────────────────────────
  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    _accentSoft,
                    const Color(0xFF8B5CF6).withOpacity(0.1),
                  ],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.people_outline_rounded,
                color: _accent,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No users in line up',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${_selectedDepartment} • ${_isAM ? 'AM' : 'PM'}',
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            if (_selectedClusterId.isNotEmpty && _clusters.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Cluster: ${_clusters.firstWhere((c) => c.clusterId == _selectedClusterId, orElse: () => const LineUpCluster(clusterId: '', clusterName: '', department: '')).clusterName}',
                  style: const TextStyle(fontSize: 12, color: _inkLighter),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHIMMER CARD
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
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE4E8F0)),
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 120,
                          height: 14,
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: 80,
                          height: 11,
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 40,
                    height: 28,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(width: double.infinity, height: 1, color: c),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 80,
                    height: 18,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 100,
                    height: 18,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}