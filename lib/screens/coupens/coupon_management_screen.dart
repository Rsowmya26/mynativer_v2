// lib/screens/coupons/coupon_management_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import 'coupon_common.dart';
import 'coupon_detail_screen.dart';
import 'coupon_filter_sheet.dart';

class CouponManagementScreen extends StatefulWidget {
  const CouponManagementScreen({super.key});

  @override
  State<CouponManagementScreen> createState() => _CouponManagementScreenState();
}

class _CouponManagementScreenState extends State<CouponManagementScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'CRM';
  @override
  String getAnalyticsPageName() => 'Coupon Management';

  final _api = ApiService();
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic> _summary = {};
  String _status = ''; // '' = all
  String _active = 'true'; // '' = all
  String _userId = '', _userName = ''; // '' = all customers
  List<CouponUser>? _userCache;
  int _page = 1, _reqId = 0;
  bool _hasNext = false, _loading = true, _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) _load(more: true);
    });
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (!mounted || (more && (_loading || _loadingMore || !_hasNext))) return;
    final id = ++_reqId;
    final page = more ? _page + 1 : 1;
    setState(() {
      _loadingMore = more;
      if (!more) {
        _loading = true;
        _error = null;
      }
    });
    try {
      final data = CP.body(
        await _api.callApi(
          requestTag: 'get_campaigns',
          vcon: {
            'status': _status,
            'active': _active,
            'search': _search.text.trim(),
            'user_id': _userId,
            'campaign_id': '',
            'page': page,
            'per_page': 10,
          },
          requireAuth: true,
        ),
      );
      if (!mounted || id != _reqId) return;
      final pg = CP.map(data['pagination']);
      setState(() {
        final list = CP.list(data['campaigns']);
        _items = more ? [..._items, ...list] : list;
        _summary = CP.map(data['summary']);
        _page = page;
        _hasNext = pg['has_next'] == true;
        _loading = _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || id != _reqId) return;
      setState(() {
        _loading = _loadingMore = false;
        if (!more) _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _load);
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    _load();
  }

  void _setStatus(String s) {
    setState(() => _status = _status == s ? '' : s);
    _load();
  }

  // Customer list for the filter sheet; fetched once, then reused.
  Future<List<CouponUser>> _loadUsers() async {
    if (_userCache != null) return _userCache!;
    final data = CP.body(
      await _api.callApi(
        requestTag: 'user_dropdown_list',
        vcon: {'per_page': 200, 'is_active': 1},
        requireAuth: true,
      ),
    );
    return _userCache = [
      for (final u in CP.list(data['users']))
        (
          id: CP.str(u['user_id']),
          name: '${CP.str(u['first_name'])} ${CP.str(u['last_name'])}'.trim(),
        ),
    ];
  }

  Future<void> _openFilter() async {
    FocusScope.of(context).unfocus();
    final result = await showCouponFilterSheet(
      context,
      current: (
        status: _status,
        active: _active,
        userId: _userId,
        userName: _userName,
      ),
      loadUsers: _loadUsers,
    );
    if (result == null || !mounted) return;
    setState(() {
      _status = result.status;
      _active = result.active;
      _userId = result.userId;
      _userName = result.userName;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final filtered =
        _status.isNotEmpty || _active != 'true' || _userId.isNotEmpty;
    return Scaffold(
      backgroundColor: CP.surface,
      appBar: AppBar(
        backgroundColor: CP.white,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: CP.ink),
        titleSpacing: 0,
        title: Text('Coupon management', style: CP.text(17, FontWeight.w800)),
      ),
      body: Column(
        children: [
          _searchBar(filtered),
          Expanded(
            // Full-screen states only until the summary cards have data.
            child:
                _loading && _summary.isEmpty
                    ? CP.spinner
                    : _error != null && _summary.isEmpty
                    ? CP.message(
                      Icons.error_outline_rounded,
                      'Could not load coupons',
                      _error!,
                      onRetry: _load,
                    )
                    : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
                        children: [
                          CP.statusRow(
                            _summary,
                            selected: _status,
                            onTap: _setStatus,
                          ),
                          const SizedBox(height: 14),
                          if (_loading)
                            const Padding(
                              padding: EdgeInsets.all(32),
                              child: CP.spinner,
                            )
                          else if (_error != null)
                            CP.message(
                              Icons.error_outline_rounded,
                              'Could not load coupons',
                              _error!,
                              onRetry: _load,
                            )
                          else ...[
                            if (_items.isEmpty)
                              CP.message(
                                Icons.confirmation_number_outlined,
                                'No coupons found',
                                'Change the search or filters.',
                              ),
                            for (final c in _items) _couponCard(c),
                            if (_loadingMore)
                              const Padding(
                                padding: EdgeInsets.all(12),
                                child: CP.spinner,
                              ),
                            if (_hasNext && !_loadingMore)
                              TextButton(
                                onPressed: () => _load(more: true),
                                child: const Text('Load more'),
                              ),
                          ],
                        ],
                      ),
                    ),
          ),
        ],
      ),
    );
  }

  Widget _searchBar(bool filtered) {
    OutlineInputBorder line(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 46,
              child: TextField(
                controller: _search,
                onChanged: _onSearch,
                textInputAction: TextInputAction.search,
                textAlignVertical: TextAlignVertical.center,
                style: CP.text(14),
                decoration: InputDecoration(
                  hintText: 'Search coupons',
                  hintStyle: CP.text(13.5, FontWeight.w500, CP.inkLight),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: CP.inkLight,
                  ),
                  suffixIcon: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _search,
                    builder:
                        (_, value, __) =>
                            value.text.isEmpty
                                ? const SizedBox.shrink()
                                : IconButton(
                                  tooltip: 'Clear',
                                  onPressed: _clearSearch,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                  ),
                  filled: true,
                  fillColor: CP.white,
                  contentPadding: EdgeInsets.zero,
                  enabledBorder: line(CP.border),
                  focusedBorder: line(CP.accent),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 46,
            height: 46,
            child: IconButton(
              tooltip: 'Filter',
              onPressed: _openFilter,
              style: IconButton.styleFrom(
                backgroundColor: CP.white,
                side: const BorderSide(color: CP.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: Badge(
                isLabelVisible: filtered,
                smallSize: 8,
                child: const Icon(Icons.tune_rounded, color: CP.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _couponCard(Map<String, dynamic> c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () async {
            FocusScope.of(context).unfocus();
            var changed = false;
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder:
                    (_) => CouponDetailScreen(
                      campaignId: CP.str(c['campaign_id']),
                      titleHint: CP.str(c['campaign_name']),
                      onChanged: () => changed = true,
                    ),
              ),
            );
            if (changed) _load(); // counts are out of date
          },
          child: CP.couponCard(c),
        ),
      ),
    );
  }
}
