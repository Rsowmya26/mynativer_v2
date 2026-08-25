// lib/screens/sales_intelligence/sales_intelligence_report_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// SALES INTELLIGENCE — REPORT SCREEN  (self-contained: the row model, the
// user/customer card UI, the details sheet, shimmer, and the screen itself
// all live in this one file. Theme tokens + SalesIntelFilters are imported
// from sales_intelligence_filter_screen.dart, the only place they're
// defined, so there's a single source of truth instead of duplication.)
//
// Runs `get_sales_intel` with the filters composed on
// SalesIntelligenceFilterScreen and renders the matched customers as a
// paginated, pull-to-refresh list.
//
// Request:
//   { "redir": {"for": "web", "request": "get_sales_intel"},
//     "acon": {...}, "vcon": { ...filters, "page": N, "per_page": 20 } }
//
// Confirmed response shape:
//   {
//     "acon": {...},
//     "content": {
//       "error": false,
//       "message": "Users fetched successfully!",
//       "data": [ {...user...}, ... ],   // a LIST directly, may be []
//       "pagination": {
//         "total_records": 0, "per_page": 20, "current_page": 1,
//         "total_pages": 0, "offset": 0,
//         "has_previous_page": false, "has_next_page": false,
//         "previous_page": null, "next_page": null
//       },
//       "filters_applied": {...}   // echo of what the server parsed
//     }
//   }
// content['data'] IS the customer list (empty list = zero matches, not an
// error). content['pagination'] is a sibling of 'data'. A couple of
// alternate nested shapes are still tolerated as a fallback.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import 'sales_intelligence_filter_screen.dart';

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 1 — REPORT ROW MODEL
// ═══════════════════════════════════════════════════════════════════════════

/// One row in the generated report (a customer / user matched by the
/// applied filters). Defensive parsing — see note at top of file.
class SalesIntelUser {
  final String customerId;
  final String name;
  final String? phone;
  final String? avatarUrl;
  final double? ltv;
  final double? aov;
  final int? orderCount;
  final double? totalPurchase;
  final double? last30DaysPurchase;
  final String? firstPurchaseDate;
  final String? lastPurchaseDate;
  final int? daysSincePurchase;
  final String? customerStatus;
  final bool? repeatCustomer;
  final String? userType;
  final String? customerGroup;
  final String? clusterId;
  final String? clusterName;
  final String? teamId;
  final bool? isActive;
  final List<SalesIntelCampaign> existingCampaigns;
  final Map<String, dynamic> extra;

  const SalesIntelUser({
    required this.customerId,
    required this.name,
    this.phone,
    this.avatarUrl,
    this.ltv,
    this.aov,
    this.orderCount,
    this.totalPurchase,
    this.last30DaysPurchase,
    this.firstPurchaseDate,
    this.lastPurchaseDate,
    this.daysSincePurchase,
    this.customerStatus,
    this.repeatCustomer,
    this.userType,
    this.customerGroup,
    this.clusterId,
    this.clusterName,
    this.teamId,
    this.isActive,
    this.existingCampaigns = const [],
    this.extra = const {},
  });

  static double? _num(dynamic v) =>
      v == null ? null : double.tryParse(v.toString());
  static int? _int(dynamic v) => v == null ? null : int.tryParse(v.toString());
  static bool? _bool(dynamic v) {
    if (v == null) return null;
    if (v is bool) return v;
    final s = v.toString().toLowerCase();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
    return null;
  }

  /// Name can arrive under a lot of different keys depending on which
  /// backend endpoint/version answers, and some payloads nest the person
  /// under a `user` / `customer` / `profile` sub-object instead of putting
  /// the fields at the top level. Walk every reasonable key before ever
  /// falling back to "Unknown" — this is almost always why names show up
  /// blank/Unknown even though the data is present in the response.
  static String _resolveName(Map<String, dynamic> j) {
    final direct = [
      j['customer_name'],
      j['user_name'],
      j['username'],
      j['name'],
      j['full_name'],
      j['fullname'],
      j['display_name'],
      j['contact_name'],
      j['customer_full_name'],
      j['cust_name'],
      j['client_name'],
      j['party_name'],
    ];
    for (final c in direct) {
      if (c != null && c.toString().trim().isNotEmpty) {
        return c.toString().trim();
      }
    }

    final first = j['first_name'] ?? j['fname'] ?? j['customer_first_name'];
    final last = j['last_name'] ?? j['lname'] ?? j['customer_last_name'];
    final combined =
        [first, last]
            .where((e) => e != null && e.toString().trim().isNotEmpty)
            .join(' ')
            .trim();
    if (combined.isNotEmpty) return combined;

    for (final key in ['user', 'customer', 'profile', 'customer_details']) {
      final nested = j[key];
      if (nested is Map) {
        final n = _resolveName(Map<String, dynamic>.from(nested));
        if (n != 'Unknown') return n;
      }
    }
    return 'Unknown';
  }

  static String? _resolvePhone(Map<String, dynamic> j) {
    final candidates = [
      j['phone'],
      j['mobile'],
      j['phone_number'],
      j['mobile_number'],
      j['contact_number'],
      j['whatsapp_number'],
      j['mobile_no'],
    ];
    for (final c in candidates) {
      if (c != null && c.toString().trim().isNotEmpty)
        return c.toString().trim();
    }
    for (final key in ['user', 'customer', 'profile']) {
      final nested = j[key];
      if (nested is Map) {
        final p = _resolvePhone(Map<String, dynamic>.from(nested));
        if (p != null) return p;
      }
    }
    return null;
  }

  static bool? _resolveActive(Map<String, dynamic> j) {
    final candidates = [
      j['is_active'],
      j['active'],
      j['account_active'],
      j['status'],
      j['customer_status'],
      j['account_status'],
    ];
    for (final c in candidates) {
      if (c == null) continue;
      if (c is bool) return c;
      final s = c.toString().trim().toLowerCase();
      if (s.isEmpty) continue;
      if (s == 'active' || s == 'true' || s == '1' || s == 'yes') return true;
      if (s == 'inactive' || s == 'false' || s == '0' || s == 'no')
        return false;
    }
    return null;
  }

  factory SalesIntelUser.fromJson(Map<String, dynamic> j) => SalesIntelUser(
    customerId: (j['customer_id'] ?? j['user_id'] ?? j['id'] ?? '').toString(),
    name: _resolveName(j),
    phone: _resolvePhone(j),
    avatarUrl: (j['avatar'] ?? j['profile_image'])?.toString(),
    ltv: _num(j['ltv'] ?? j['lifetime_value']),
    aov: _num(j['aov'] ?? j['average_order_value'] ?? j['avg_order_value']),
    orderCount: _int(j['order_count'] ?? j['total_orders']),
    totalPurchase: _num(
      j['total_purchase'] ?? j['total_purchase_amount'] ?? j['total_spend'],
    ),
    last30DaysPurchase: _num(
      j['last_30_days_purchase'] ??
          j['last30_days_purchase'] ??
          j['last_30_days_value'],
    ),
    firstPurchaseDate: j['first_purchase_date']?.toString(),
    lastPurchaseDate: j['last_purchase_date']?.toString(),
    daysSincePurchase: _int(
      j['days_since_purchase'] ?? j['days_since_last_purchase'],
    ),
    customerStatus: j['customer_status']?.toString(),
    repeatCustomer: _bool(j['repeat_customer']),
    userType: j['user_type']?.toString(),
    customerGroup: j['customer_group']?.toString(),
    clusterId: j['cluster_id']?.toString(),
    clusterName: j['cluster_name']?.toString(),
    teamId: j['team_id']?.toString(),
    isActive: _resolveActive(j),
    existingCampaigns:
        (j['existing_campaigns'] is List)
            ? (j['existing_campaigns'] as List)
                .whereType<Map>()
                .map(
                  (e) =>
                      SalesIntelCampaign.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
            : const [],
    extra: j,
  );

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

/// One entry from a user's `existing_campaigns` array — a Smart Reach
/// campaign this customer is already assigned to.
class SalesIntelCampaign {
  final String campaignId;
  final String campaignName;
  final String campaignStatus;
  final String? customerStatus;
  final String? fromDate;
  final String? toDate;
  final String? assignmentDate;
  final Map<String, dynamic> communicationCounts;

  const SalesIntelCampaign({
    required this.campaignId,
    required this.campaignName,
    required this.campaignStatus,
    this.customerStatus,
    this.fromDate,
    this.toDate,
    this.assignmentDate,
    this.communicationCounts = const {},
  });

  factory SalesIntelCampaign.fromJson(Map<String, dynamic> j) =>
      SalesIntelCampaign(
        campaignId: (j['campaign_id'] ?? '').toString(),
        campaignName: (j['campaign_name'] ?? 'Unnamed campaign').toString(),
        campaignStatus: (j['campaign_status'] ?? 'unknown').toString(),
        customerStatus: j['customer_status']?.toString(),
        fromDate: j['from_date']?.toString(),
        toDate: j['to_date']?.toString(),
        assignmentDate: j['assignment_date']?.toString(),
        communicationCounts:
            j['communication_counts'] is Map
                ? Map<String, dynamic>.from(j['communication_counts'])
                : const {},
      );
}

/// One skipped customer row from a campaign-assignment response, e.g.
/// {"reason": "already assigned to this campaign", "user_id": "TFMU_00001058"}.
class SkippedCustomerRow {
  final String userId;
  final String reason;

  const SkippedCustomerRow({required this.userId, required this.reason});

  factory SkippedCustomerRow.fromJson(Map<String, dynamic> j) =>
      SkippedCustomerRow(
        userId: (j['user_id'] ?? j['customer_id'] ?? '').toString(),
        reason: (j['reason'] ?? 'Skipped').toString(),
      );
}

/// Full result of a `insert_smart_reach_customers` call — the campaign that
/// was created/updated plus the received/newly_assigned/skipped summary and
/// the per-row reasons for anything that got skipped. Built straight from
/// `content` in the confirmed response shape:
///   { "campaign": {...}, "summary": {"received":.., "newly_assigned":..,
///     "skipped":..}, "skipped_rows": [{"reason":..,"user_id":..}, ...] }
class CampaignAssignmentResult {
  final String campaignName;
  final String? campaignId;
  final String? campaignStatus;
  final String? fromDate;
  final String? toDate;
  final int received;
  final int newlyAssigned;
  final int skipped;
  final List<SkippedCustomerRow> skippedRows;

  const CampaignAssignmentResult({
    required this.campaignName,
    this.campaignId,
    this.campaignStatus,
    this.fromDate,
    this.toDate,
    required this.received,
    required this.newlyAssigned,
    required this.skipped,
    this.skippedRows = const [],
  });

  factory CampaignAssignmentResult.fromContent(
    Map<String, dynamic> content, {
    required String fallbackName,
    required int fallbackCount,
  }) {
    final campaign = content['campaign'] as Map?;
    final summary = content['summary'] as Map?;
    int _asInt(dynamic v, int fallback) =>
        v == null ? fallback : (int.tryParse(v.toString()) ?? fallback);
    return CampaignAssignmentResult(
      campaignName: campaign?['campaign_name']?.toString() ?? fallbackName,
      campaignId:
          campaign?['campaign_id']?.toString() ?? campaign?['id']?.toString(),
      campaignStatus: campaign?['status']?.toString(),
      fromDate: campaign?['from_date']?.toString(),
      toDate: campaign?['to_date']?.toString(),
      received: _asInt(summary?['received'], fallbackCount),
      newlyAssigned: _asInt(
        summary?['newly_assigned'] ?? summary?['assigned_or_refreshed'],
        fallbackCount,
      ),
      skipped: _asInt(summary?['skipped'], 0),
      skippedRows:
          (content['skipped_rows'] is List)
              ? (content['skipped_rows'] as List)
                  .whereType<Map>()
                  .map(
                    (e) => SkippedCustomerRow.fromJson(
                      Map<String, dynamic>.from(e),
                    ),
                  )
                  .toList()
              : const [],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 2 — REPORT SCREEN + CARDS + DETAILS SHEET + SHIMMER
// ═══════════════════════════════════════════════════════════════════════════

class SalesIntelReportScreen extends StatefulWidget {
  final SalesIntelFilters filters;

  const SalesIntelReportScreen({super.key, required this.filters});

  @override
  State<SalesIntelReportScreen> createState() => _SalesIntelReportScreenState();
}

class _SalesIntelReportScreenState extends State<SalesIntelReportScreen> {
  static const int _perPage = 20;

  final ApiService _api = ApiService();
  final ScrollController _scrollCtrl = ScrollController();

  final List<SalesIntelUser> _users = [];
  int _page = 1;
  bool _hasMore = true;
  bool _loadingFirstPage = true;
  bool _loadingMore = false;
  String? _error;
  int? _totalCount;

  // Tracks whether the *very first* load (fired right as this screen is
  // pushed) has been auto-retried yet. Retrying manually always works even
  // though it re-runs the exact same _fetch(reset: true)/filters — which
  // means the first failure is a transient timing race around navigation
  // (e.g. the API client/auth session not being fully attached the instant
  // this screen mounts), not a real data/logic problem. So instead of
  // showing the user an error they have to dismiss by tapping Retry
  // themselves, we do that one retry silently on their behalf.
  bool _autoRetried = false;

  // ── selection for smart-reach campaign assignment ──────────────────────
  final Set<String> _selectedIds = {};

  void _toggleSelect(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _clearSelection() => setState(_selectedIds.clear);

  bool get _allSelected =>
      _users.isNotEmpty && _selectedIds.length == _users.length;

  void _selectAll() {
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(_users.map((u) => u.customerId));
    });
  }

  List<SalesIntelUser> get _selectedUsers =>
      _users.where((u) => _selectedIds.contains(u.customerId)).toList();

  @override
  void initState() {
    super.initState();
    // Fire the first fetch only after this screen's first frame has been
    // drawn — i.e. after the push transition has actually started/settled —
    // instead of synchronously inside initState(). Calling network code
    // the instant a route is pushed can race ahead of things the API layer
    // depends on (auth/session attachment, client setup) that only finish
    // settling once the widget is truly mounted, which is exactly the gap
    // that made the very first load flaky while manual Retry (fired well
    // after mount) always worked.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fetch(reset: true);
    });
    _scrollCtrl.addListener(() {
      if (_scrollCtrl.position.pixels >
              _scrollCtrl.position.maxScrollExtent - 260 &&
          !_loadingMore &&
          !_loadingFirstPage &&
          _hasMore) {
        _fetch();
      }
    });
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  /// Routes a failed fetch through here instead of setting `_error`
  /// directly. If this is the first load (no users yet) and we haven't
  /// already auto-retried once, it quietly retries — mirroring exactly
  /// what tapping "Retry" does — before ever surfacing an error to the
  /// user. Only a genuine second failure (or a load-more failure once
  /// data is already showing) sets `_error` for real.
  void _handleFetchFailure(String message) {
    if (_users.isEmpty && !_autoRetried) {
      _autoRetried = true;
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted) _fetch(reset: true);
      });
      return;
    }
    setState(() {
      _error = message;
      _loadingFirstPage = false;
      _loadingMore = false;
    });
  }

  Future<void> _fetch({bool reset = false}) async {
    if (reset) {
      setState(() {
        _page = 1;
        _users.clear();
        _hasMore = true;
        _loadingFirstPage = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      final vcon = widget.filters.toVcon(page: _page, perPage: _perPage);
      final res = await _api.callApi(
        requestTag: 'get_sales_intel',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;

      if (res['error'] == true) {
        _handleFetchFailure(
          res['message']?.toString() ?? 'Failed to generate report',
        );
        return;
      }

      final content = res['content'] as Map<String, dynamic>?;
      if (content == null) {
        _handleFetchFailure('Invalid response format');
        return;
      }
      if (content['error'] == true) {
        _handleFetchFailure(
          content['message']?.toString() ?? 'Failed to generate report',
        );
        return;
      }

      // Confirmed real shape: content['data'] IS the list of users itself
      // (can be an empty list — that's a valid "no matches" result, not an
      // error), and content['pagination'] is a sibling of 'data', not
      // nested inside it. A couple of alternate shapes are still handled
      // as a fallback in case a different endpoint/version nests things
      // under data['users'] etc.
      final rawDataField = content['data'];
      List rawList;
      if (rawDataField is List) {
        rawList = rawDataField;
      } else if (rawDataField is Map) {
        rawList =
            (rawDataField['users'] ??
                    rawDataField['customers'] ??
                    rawDataField['results'] ??
                    rawDataField['list'] ??
                    const [])
                as List;
      } else {
        rawList = const [];
      }

      final newUsers =
          rawList
              .whereType<Map>()
              .map((e) => SalesIntelUser.fromJson(Map<String, dynamic>.from(e)))
              .toList();

      final pagination = content['pagination'] as Map<String, dynamic>?;
      bool hasMore;
      if (pagination != null) {
        hasMore = pagination['has_next_page'] == true;
      } else {
        hasMore = newUsers.length >= _perPage;
      }

      final total =
          pagination?['total_records'] ??
          pagination?['total_items'] ??
          pagination?['total'];

      setState(() {
        _users.addAll(newUsers);
        _hasMore = hasMore;
        _page += 1;
        _loadingFirstPage = false;
        _loadingMore = false;
        if (total != null) _totalCount = int.tryParse(total.toString());
      });
    } catch (e) {
      if (!mounted) return;
      _handleFetchFailure(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildSelectionBar(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
      floatingActionButton: AnimatedSlide(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        offset: _selectedIds.isEmpty ? const Offset(0, 2) : Offset.zero,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: _selectedIds.isEmpty ? 0 : 1,
          child: IgnorePointer(
            ignoring: _selectedIds.isEmpty,
            child: _CreateCampaignFab(
              count: _selectedIds.length,
              onTap: _openCreateCampaignSheet,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionBar() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      child:
          _selectedIds.isEmpty
              ? const SizedBox(width: double.infinity)
              : Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                decoration: const BoxDecoration(
                  color: kAccentSoft,
                  border: Border(bottom: BorderSide(color: kBorder)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: kAccent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${_selectedIds.length}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: kWhite,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _selectedIds.length == 1
                          ? 'customer selected'
                          : 'customers selected',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: kAccentDeep,
                      ),
                    ),
                    const Spacer(),
                    if (!_allSelected)
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: _selectAll,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Text(
                            'Select All',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: kAccentDeep,
                            ),
                          ),
                        ),
                      ),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: _clearSelection,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          'Clear',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: kInkLight,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
    );
  }

  void _openCreateCampaignSheet() {
    if (_selectedIds.isEmpty) return;
    final selected = _selectedUsers;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (_) => _CreateCampaignSheet(
            api: _api,
            customers: selected,
            onSuccess: (result) {
              _clearSelection();
              if (!mounted) return;
              _showCampaignResultDialog(result);
            },
          ),
    );
  }

  /// Popup shown on the report screen right after a campaign is
  /// created/updated — surfaces the received / newly assigned / skipped
  /// counts plus the reason for each skipped customer. Dismissing it
  /// (via "Done" or the close icon) redirects back to the filter screen,
  /// since that's the screen underneath this one on the nav stack.
  void _showCampaignResultDialog(CampaignAssignmentResult result) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _CampaignResultDialog(result: result),
    ).then((_) {
      if (!mounted) return;
      Navigator.of(context).pop(); // back to SalesIntelligenceFilterScreen
    });
  }

  Widget _buildBody() {
    if (_loadingFirstPage) return _buildShimmerList();
    if (_error != null && _users.isEmpty) return _buildError();
    if (_users.isEmpty) return _buildEmpty();

    return RefreshIndicator(
      color: kAccent,
      onRefresh: () => _fetch(reset: true),
      child: ListView.builder(
        controller: _scrollCtrl,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _users.length + 1,
        itemBuilder: (context, i) {
          if (i == _users.length) {
            if (_loadingMore) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: kAccent,
                    ),
                  ),
                ),
              );
            }
            if (!_hasMore) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    'End of list · ${_users.length} customer${_users.length == 1 ? '' : 's'}',
                    style: const TextStyle(fontSize: 12, color: kInkLighter),
                  ),
                ),
              );
            }
            return const SizedBox(height: 8);
          }
          final u = _users[i];
          return _UserCard(
            user: u,
            index: i,
            selected: _selectedIds.contains(u.customerId),
            onToggleSelect: () => _toggleSelect(u.customerId),
          );
        },
      ),
    );
  }

  Widget _buildHeader() {
    final activeCount = widget.filters.totalActiveCount;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      decoration: const BoxDecoration(
        color: kWhite,
        border: Border(bottom: BorderSide(color: kBorder)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.maybePop(context),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: kSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.arrow_back_rounded,
                    size: 20,
                    color: kInk,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Report Results',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                      ),
                    ),
                    Text(
                      _loadingFirstPage
                          ? 'Crunching your filters...'
                          : _totalCount != null
                          ? '$_totalCount matching customer${_totalCount == 1 ? '' : 's'}'
                          : '${_users.length} loaded · $activeCount filter${activeCount == 1 ? '' : 's'} applied',
                      style: const TextStyle(fontSize: 12, color: kInkLight),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _showFiltersInfoDialog(context),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: kSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: kInkLight,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.maybePop(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: kAccentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.tune_rounded, size: 15, color: kAccentDeep),
                      SizedBox(width: 5),
                      Text(
                        'Edit',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: kAccentDeep,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Small popup showing exactly which filters produced this result set —
  /// purely informational (no editing here; use "Edit" for that). Reads
  /// straight off the typed `SalesIntelFilters` fields (not the raw
  /// `toVcon()` payload) so lookup filters show their human-readable name
  /// instead of the id sent to the API, and dates can be pretty-printed.
  void _showFiltersInfoDialog(BuildContext context) {
    final f = widget.filters;
    final rows = <MapEntry<String, String>>[];

    void addRow(String label, String? value) {
      if (value == null || value.trim().isEmpty) return;
      rows.add(MapEntry(label, value));
    }

    void addLookupRow(String label, List<LookupItem> items) {
      if (items.isEmpty) return;
      addRow(
        label,
        items.map((e) => e.label.isEmpty ? e.id : e.label).join(', '),
      );
    }

    String dateRange(DateTime? from, DateTime? to) =>
        '${from != null ? _prettyDate(from) : '—'}  →  ${to != null ? _prettyDate(to) : '—'}';

    String numRange(num? min, num? max) =>
        '${min != null ? _prettyNum(min) : '—'}  –  ${max != null ? _prettyNum(max) : '—'}';

    addLookupRow('Category Bought', f.categoryBought);
    if (f.boughtDateFrom != null || f.boughtDateTo != null) {
      addRow('Bought Date Range', dateRange(f.boughtDateFrom, f.boughtDateTo));
    }
    addLookupRow('Category Not Bought', f.categoryNotBought);
    if (f.notBoughtDateFrom != null || f.notBoughtDateTo != null) {
      addRow(
        'Not Bought Date Range',
        dateRange(f.notBoughtDateFrom, f.notBoughtDateTo),
      );
    }
    addLookupRow('Product', f.qsProductId);
    addLookupRow('Product Not Bought', f.productNotBought);

    if (f.dateFrom != null || f.dateTo != null) {
      addRow('Date Range', dateRange(f.dateFrom, f.dateTo));
    }
    if (f.minDaysSincePurchase != null) {
      addRow('Min Days Since Purchase', '${f.minDaysSincePurchase}');
    }
    if (f.firstPurchaseFrom != null || f.firstPurchaseTo != null) {
      addRow(
        'First Purchase',
        dateRange(f.firstPurchaseFrom, f.firstPurchaseTo),
      );
    }
    if (f.lastPurchaseFrom != null || f.lastPurchaseTo != null) {
      addRow('Last Purchase', dateRange(f.lastPurchaseFrom, f.lastPurchaseTo));
    }
    if (f.minOrderCount != null || f.maxOrderCount != null) {
      addRow('Order Count', numRange(f.minOrderCount, f.maxOrderCount));
    }
    if (f.minLtv != null || f.maxLtv != null) {
      addRow('LTV', numRange(f.minLtv, f.maxLtv));
    }
    if (f.minAov != null || f.maxAov != null) {
      addRow('AOV', numRange(f.minAov, f.maxAov));
    }
    if (f.minTotalPurchase != null || f.maxTotalPurchase != null) {
      addRow(
        'Total Purchase',
        numRange(f.minTotalPurchase, f.maxTotalPurchase),
      );
    }
    if (f.minLast30DaysPurchase != null || f.maxLast30DaysPurchase != null) {
      addRow(
        'Last 30 Days Purchase',
        numRange(f.minLast30DaysPurchase, f.maxLast30DaysPurchase),
      );
    }

    if (f.customerGroup.isNotEmpty) {
      const groupNames = {'1': 'Starter', '2': 'Elite', '3': 'Premium'};
      addRow(
        'Customer Group',
        f.customerGroup.map((id) => groupNames[id] ?? id).join(', '),
      );
    }
    if (f.customerStatus != null) {
      addRow('Customer Status', _prettyFilterLabel(f.customerStatus!));
    }
    if (f.repeatCustomer != null) {
      addRow('Repeat Customer', f.repeatCustomer! ? 'Yes' : 'No');
    }
    if (f.userType != null) {
      addRow('User Type', _prettyFilterLabel(f.userType!));
    }
    if (f.newCustomer != null) {
      addRow('New Customer', f.newCustomer! ? 'Yes' : 'No');
    }
    if (f.appOrdersOnly != null) {
      addRow('App Orders Only', f.appOrdersOnly! ? 'Yes' : 'No');
    }

    addLookupRow('Cluster', f.clusterId);
    addLookupRow('Team', f.teamId);

    showDialog(
      context: context,
      builder:
          (ctx) => Dialog(
            backgroundColor: kWhite,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 28,
              vertical: 40,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.72,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 17,
                          color: kAccentDeep,
                        ),
                        const SizedBox(width: 7),
                        const Expanded(
                          child: Text(
                            'Applied Filters',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: kInk,
                            ),
                          ),
                        ),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => Navigator.of(ctx).pop(),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.close_rounded,
                              size: 17,
                              color: kInkLighter,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Divider(height: 20, color: kBorder),
                    if (rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          'No filters applied — showing all customers.',
                          style: TextStyle(fontSize: 12.5, color: kInkLight),
                        ),
                      )
                    else
                      Flexible(
                        child: SingleChildScrollView(
                          child: Table(
                            columnWidths: const {
                              0: FlexColumnWidth(4),
                              1: FlexColumnWidth(5),
                            },
                            defaultVerticalAlignment:
                                TableCellVerticalAlignment.top,
                            border: TableBorder(
                              horizontalInside: BorderSide(
                                color: kBorder,
                                width: 1,
                              ),
                            ),
                            children: [
                              for (final row in rows)
                                TableRow(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        row.key,
                                        textAlign: TextAlign.left,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: kInkLight,
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        10,
                                        8,
                                        0,
                                        8,
                                      ),
                                      child: Text(
                                        row.value,
                                        textAlign: TextAlign.left,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: kInk,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  /// "23 Feb 2026" style date, matching the campaign-date display elsewhere.
  static String _prettyDate(DateTime d) =>
      '${d.day} ${_kMonthAbbr[d.month - 1]} ${d.year}';

  /// Drops a trailing ".0" off whole-number doubles (e.g. 100.0 -> "100")
  /// but keeps real decimals (e.g. 99.5 -> "99.5").
  static String _prettyNum(num n) =>
      n is double && n == n.roundToDouble()
          ? n.toStringAsFixed(0)
          : n.toString();

  static String _prettyFilterLabel(String key) {
    final spaced = key.replaceAll('_', ' ');
    return spaced
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  Widget _buildShimmerList() {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      itemCount: 6,
      itemBuilder: (_, __) => const _ShimmerUserCard(),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: kDangerSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: kDanger,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Couldn\'t generate report',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: kInk,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: kInkLight),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: () => _fetch(reset: true),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: kAccentGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: kWhite, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: kWhite,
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
                  colors: [kAccentSoft, kPurple.withOpacity(0.1)],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.person_search_rounded,
                color: kAccent,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No customers match these filters',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: kInk,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Try widening a date range or removing a filter',
              style: TextStyle(fontSize: 13, color: kInkLight),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: () => Navigator.maybePop(context),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: kAccentGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Adjust Filters',
                  style: TextStyle(
                    color: kWhite,
                    fontSize: 13,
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

// ─────────────────────────────────────────────────────────────────────────
// USER CARD
// ─────────────────────────────────────────────────────────────────────────
class _UserCard extends StatefulWidget {
  final SalesIntelUser user;
  final int index;
  final bool selected;
  final VoidCallback onToggleSelect;

  const _UserCard({
    required this.user,
    required this.index,
    required this.selected,
    required this.onToggleSelect,
  });

  @override
  State<_UserCard> createState() => _UserCardState();
}

class _UserCardState extends State<_UserCard> {
  // Single fixed accent (no more per-card color cycling) used for every
  // "View Full History" / "View more" link on every card.
  static const Color _accent = kAccentDeep;

  bool _campaignsExpanded = false;

  SalesIntelUser get user => widget.user;

  /// Strips the fixed 5-char alpha prefix (e.g. "TFMU_") off IDs like
  /// "TFMU_00005471" for display, leaving just "00005471". Falls back to
  /// the full id if it's too short to have a prefix to strip.
  static String _shortId(String id) => id.length > 5 ? id.substring(5) : id;

  static String _fmtNum(num n) {
    if (n >= 100000) return '${(n / 100000).toStringAsFixed(1)}L';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return n.toStringAsFixed(0);
  }

  Color _campaignStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
      case 'contacted':
        return kSuccess;
      case 'pending':
        return kWarning;
      case 'failed':
      case 'declined':
      case 'cancelled':
      case 'ended':
        return kDanger;
      default:
        return kInkLight;
    }
  }

  void _showDetails(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _UserDetailsSheet(user: user),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool selected = widget.selected;
    final campaigns = user.existingCampaigns;
    final visibleCampaigns =
        _campaignsExpanded ? campaigns : campaigns.take(2).toList();
    final hiddenCount = campaigns.length - visibleCampaigns.length;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kBorder, width: 1),
        boxShadow: [kSoftShadow(opacity: 0.04)],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showDetails(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── identity row: name, id, status badge ─────────
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SelectCheckbox(
                      selected: selected,
                      onTap: widget.onToggleSelect,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: kInk,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(
                                Icons.badge_rounded,
                                size: 12,
                                color: kInkLighter,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  user.customerId.isEmpty
                                      ? '—'
                                      : _shortId(user.customerId),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: kInkLighter,
                                  ),
                                ),
                              ),
                              if (user.clusterName != null &&
                                  user.clusterName!.isNotEmpty) ...[
                                Text(
                                  '  ·  ',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: kInkLighter,
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    user.clusterName!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: kInkLighter,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ActivePill(isActive: user.isActive),
                  ],
                ),
                const SizedBox(height: 12),
                Container(height: 1, color: kBorder),
                const SizedBox(height: 12),
                // ── the 3 headline facts (no icons, plain values) ──
                Row(
                  children: [
                    Expanded(
                      child: _SimpleFactTile(
                        label: 'Avg Order',
                        value:
                            user.aov != null ? '₹${_fmtNum(user.aov!)}' : '—',
                      ),
                    ),
                    Container(width: 1, height: 30, color: kBorder),
                    Expanded(
                      child: _SimpleFactTile(
                        label: 'Last 30 Days',
                        value:
                            user.last30DaysPurchase != null
                                ? '₹${_fmtNum(user.last30DaysPurchase!)}'
                                : '—',
                      ),
                    ),
                    Container(width: 1, height: 30, color: kBorder),
                    Expanded(
                      child: _SimpleFactTile(
                        label: 'Last Purchase',
                        value: user.lastPurchaseDate ?? '—',
                      ),
                    ),
                  ],
                ),
                // ── existing campaigns (only when there are any) ──
                if (campaigns.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'EXISTING CAMPAIGNS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: kInkLighter,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final c in visibleCampaigns) ...[
                    _CampaignChipRow(
                      campaign: c,
                      statusColor: _campaignStatusColor(c.campaignStatus),
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (hiddenCount > 0 || _campaignsExpanded)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap:
                          () => setState(
                            () => _campaignsExpanded = !_campaignsExpanded,
                          ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _campaignsExpanded
                                  ? 'View less'
                                  : 'View more (+$hiddenCount)',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _accent,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Icon(
                              _campaignsExpanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 15,
                              color: _accent,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A single row inside the "Existing Campaigns" list — campaign name +
/// its status badge.
class _CampaignChipRow extends StatelessWidget {
  final SalesIntelCampaign campaign;
  final Color statusColor;

  const _CampaignChipRow({required this.campaign, required this.statusColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              campaign.campaignName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: kInk,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              campaign.campaignStatus.isEmpty
                  ? '—'
                  : campaign.campaignStatus[0].toUpperCase() +
                      campaign.campaignStatus.substring(1),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectCheckbox extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  const _SelectCheckbox({required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        // generous hit area without affecting layout size
        padding: const EdgeInsets.all(2),
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: selected ? kSuccess : kWhite,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? Colors.transparent : kInkLighter,
              width: 1.6,
            ),
          ),
          alignment: Alignment.center,
          child:
              selected
                  ? const Icon(Icons.check_rounded, size: 15, color: kWhite)
                  : null,
        ),
      ),
    );
  }
}

/// A plain title-above-value fact used in the headline facts row — no
/// icon, no background chip, just the label and its value stacked and
/// centered, with vertical divider lines (drawn by the caller) between
/// each tile in the row.
class _SimpleFactTile extends StatelessWidget {
  final String label;
  final String value;

  const _SimpleFactTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: kInkLight,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: kInk,
          ),
        ),
      ],
    );
  }
}

class _ActivePill extends StatelessWidget {
  final bool? isActive;
  const _ActivePill({required this.isActive});

  @override
  Widget build(BuildContext context) {
    final Color c =
        isActive == true
            ? kSuccess
            : isActive == false
            ? kInkLight
            : kWarning;
    final String label =
        isActive == true
            ? 'Active'
            : isActive == false
            ? 'Inactive'
            : '—';
    final IconData icon =
        isActive == true
            ? Icons.check_circle_rounded
            : isActive == false
            ? Icons.pause_circle_filled_rounded
            : Icons.help_rounded;
    // Just the icon + label — no pill background/border around it.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: c),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: c,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// USER DETAILS SHEET — "View Full History". Rather than hand-picking a
// subset of fields, this walks every key actually present in the raw
// `get_sales_intel` row (`user.extra`) so nothing the backend sends is ever
// hidden here, plus a dedicated section with the full detail of every
// campaign in `existing_campaigns` (dates, customer status, per-channel
// communication counts) which the headline card only shows a summary of.
// ─────────────────────────────────────────────────────────────────────────

/// Keys from the raw row that already have a dedicated spot elsewhere in
/// this sheet (name/id header, or the campaigns section) and so are skipped
/// when we dump the rest of the fields generically.
const _kSkipDetailKeys = {
  'existing_campaigns',
  'user_id',
  'customer_id',
  'id',
  'username',
  'user_name',
  'customer_name',
  'name',
  'mobile_number',
  'phone',
  'mobile',
};

class _UserDetailsSheet extends StatelessWidget {
  final SalesIntelUser user;
  const _UserDetailsSheet({required this.user});

  /// "days_since_last_purchase" -> "Days Since Last Purchase"
  static String _formatKey(String key) => key
      .split('_')
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');

  static String _formatValue(dynamic v) {
    if (v == null) return '—';
    if (v is bool) return v ? 'Yes' : 'No';
    if (v is double) {
      // Round noisy floating point values to 2dp, but don't pad clean ints.
      final rounded = double.parse(v.toStringAsFixed(2));
      return rounded == rounded.roundToDouble() && rounded.abs() < 1e12
          ? rounded.toStringAsFixed(0)
          : rounded.toString();
    }
    if (v is List) return '${v.length} item${v.length == 1 ? '' : 's'}';
    if (v is Map) return '${v.length} field${v.length == 1 ? '' : 's'}';
    final s = v.toString();
    return s.trim().isEmpty ? '—' : s;
  }

  IconData _iconFor(String key) {
    if (key.contains('date')) return Icons.event_rounded;
    if (key.contains('value') ||
        key.contains('spend') ||
        key.contains('sales') ||
        key.contains('balance'))
      return Icons.account_balance_wallet_rounded;
    if (key.contains('count')) return Icons.numbers_rounded;
    if (key.contains('cluster') || key.contains('location'))
      return Icons.location_on_rounded;
    if (key.contains('team')) return Icons.groups_rounded;
    if (key.contains('active') || key.contains('status'))
      return Icons.toggle_on_rounded;
    if (key.contains('app')) return Icons.smartphone_rounded;
    if (key.contains('type') || key.contains('group'))
      return Icons.workspaces_rounded;
    return Icons.info_outline_rounded;
  }

  Color _campaignStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
      case 'contacted':
        return kSuccess;
      case 'pending':
        return kWarning;
      case 'failed':
      case 'declined':
      case 'cancelled':
      case 'ended':
        return kDanger;
      default:
        return kInkLight;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows =
        user.extra.entries
            .where((e) => !_kSkipDetailKeys.contains(e.key))
            .map(
              (e) => (
                _iconFor(e.key),
                _formatKey(e.key),
                _formatValue(e.value),
              ),
            )
            .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.68,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, controller) {
        return Container(
          decoration: const BoxDecoration(
            color: kWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: kBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              // ── header ─────────────────────────────────────────────
              Container(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [kAccentGradStart, kAccentGradEnd],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [kSoftShadow(color: kAccent, opacity: 0.25)],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: kWhite,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              if (user.customerId.isNotEmpty)
                                'ID ${user.customerId}',
                              if (user.phone != null) user.phone!,
                            ].join('  ·  '),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: kWhite.withOpacity(0.9),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _ActivePill(isActive: user.isActive),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  children: [
                    if (user.existingCampaigns.isNotEmpty) ...[
                      const _SheetSectionLabel('Existing Campaigns'),
                      const SizedBox(height: 10),
                      for (final c in user.existingCampaigns) ...[
                        _CampaignDetailCard(
                          campaign: c,
                          statusColor: _campaignStatusColor(c.campaignStatus),
                        ),
                        const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 10),
                    ],
                    if (rows.isNotEmpty) ...[
                      const _SheetSectionLabel('All Details'),
                      const SizedBox(height: 10),
                      _SheetGroup(rows: rows),
                    ],
                    if (rows.isEmpty && user.existingCampaigns.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Center(
                          child: Text(
                            'No additional details available',
                            style: const TextStyle(
                              fontSize: 13,
                              color: kInkLighter,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Full detail of one campaign inside the "View Full History" sheet —
/// dates, the customer's status within the campaign, and per-channel
/// communication counts.
class _CampaignDetailCard extends StatelessWidget {
  final SalesIntelCampaign campaign;
  final Color statusColor;

  const _CampaignDetailCard({
    required this.campaign,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    final counts = campaign.communicationCounts;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  campaign.campaignName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  campaign.campaignStatus.isEmpty
                      ? '—'
                      : campaign.campaignStatus[0].toUpperCase() +
                          campaign.campaignStatus.substring(1),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          if (campaign.fromDate != null || campaign.toDate != null) ...[
            const SizedBox(height: 6),
            Text(
              '${campaign.fromDate ?? '—'}  →  ${campaign.toDate ?? '—'}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: kInkLight,
              ),
            ),
          ],
          if (campaign.customerStatus != null) ...[
            const SizedBox(height: 4),
            Text(
              'Customer status: ${campaign.customerStatus}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: kInkLight,
              ),
            ),
          ],
          if (counts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in counts.entries)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: kWhite,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: kBorder),
                    ),
                    child: Text(
                      '${entry.key}: ${entry.value}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: kInkLight,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SheetSectionLabel extends StatelessWidget {
  final String text;
  const _SheetSectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: kInkLighter,
      ),
    );
  }
}

class _SheetGroup extends StatelessWidget {
  final List<(IconData, String, String)> rows;
  const _SheetGroup({required this.rows});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: kBorder),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: kAccentSoft,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(rows[i].$1, size: 15, color: kAccentDeep),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      rows[i].$2,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: kInkLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      rows[i].$3,
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// SMART REACH — campaign model, floating action button, create/assign sheet
// ─────────────────────────────────────────────────────────────────────────

/// One row from `get_smart_reach_campaigns`.
class SmartReachCampaign {
  final String id;
  final String name;
  final String? fromDate;
  final String? toDate;
  final String? status;

  const SmartReachCampaign({
    required this.id,
    required this.name,
    this.fromDate,
    this.toDate,
    this.status,
  });

  factory SmartReachCampaign.fromJson(Map<String, dynamic> j) =>
      SmartReachCampaign(
        id: (j['campaign_id'] ?? '').toString(),
        name: (j['campaign_name'] ?? 'Untitled campaign').toString(),
        fromDate: j['from_date']?.toString(),
        toDate: j['to_date']?.toString(),
        status: j['status']?.toString(),
      );
}

class _CreateCampaignFab extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _CreateCampaignFab({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [kAccentGradStart, kAccentGradEnd],
            ),
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: kAccent.withOpacity(0.4),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.campaign_rounded, size: 19, color: kWhite),
              const SizedBox(width: 9),
              Text(
                'Create Campaign',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: kWhite,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: kWhite.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: kWhite,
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

enum _CampaignMode { existing, fresh }

class _CreateCampaignSheet extends StatefulWidget {
  final ApiService api;
  final List<SalesIntelUser> customers;
  final void Function(CampaignAssignmentResult result) onSuccess;

  const _CreateCampaignSheet({
    required this.api,
    required this.customers,
    required this.onSuccess,
  });

  @override
  State<_CreateCampaignSheet> createState() => _CreateCampaignSheetState();
}

const List<String> _kMonthAbbr = [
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

/// Formats a raw date string (e.g. "2026-02-12" or any ISO-ish value the
/// backend sends) as "12 Feb 2026" for display. Falls back to the raw
/// string unchanged if it can't be parsed.
String _prettyCampaignDate(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '—';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return '${parsed.day} ${_kMonthAbbr[parsed.month - 1]} ${parsed.year}';
}

class _CreateCampaignSheetState extends State<_CreateCampaignSheet> {
  _CampaignMode _mode = _CampaignMode.existing;

  // existing-campaign picker
  bool _loadingCampaigns = true;
  String? _campaignsError;
  List<SmartReachCampaign> _campaigns = [];
  String? _selectedCampaignId;

  // new-campaign form
  final _nameCtrl = TextEditingController();
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now().add(const Duration(days: 30));

  bool _submitting = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _fetchCampaigns();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchCampaigns() async {
    setState(() {
      _loadingCampaigns = true;
      _campaignsError = null;
    });
    try {
      final res = await widget.api.callApi(
        requestTag: 'get_smart_reach_campaigns',
        vcon: const {},
        requireAuth: true,
      );
      if (!mounted) return;
      if (res['error'] == true) {
        setState(() {
          _campaignsError =
              res['message']?.toString() ?? 'Failed to load campaigns';
          _loadingCampaigns = false;
        });
        return;
      }
      final content = res['content'] as Map<String, dynamic>?;
      if (content == null || content['error'] == true) {
        setState(() {
          _campaignsError =
              content?['message']?.toString() ?? 'Failed to load campaigns';
          _loadingCampaigns = false;
        });
        return;
      }
      final list =
          (content['data'] as List? ?? [])
              .whereType<Map>()
              .map(
                (e) =>
                    SmartReachCampaign.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList();
      setState(() {
        _campaigns = list;
        _loadingCampaigns = false;
        if (list.isEmpty) _mode = _CampaignMode.fresh;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _campaignsError = e.toString().replaceFirst('Exception: ', '');
        _loadingCampaigns = false;
      });
    }
  }

  static String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = isFrom ? _fromDate : _toDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(
              ctx,
            ).copyWith(colorScheme: const ColorScheme.light(primary: kAccent)),
            child: child!,
          ),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
      } else {
        _toDate = picked;
      }
    });
  }

  bool get _canSubmit {
    if (widget.customers.isEmpty || _submitting) return false;
    if (_mode == _CampaignMode.existing) {
      return _selectedCampaignId != null;
    }
    return _nameCtrl.text.trim().isNotEmpty;
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });

    final customersPayload = widget.customers.map((u) => u.extra).toList();

    final vcon = <String, dynamic>{
      if (_mode == _CampaignMode.existing)
        'campaign_id': _selectedCampaignId
      else ...{
        'campaign_name': _nameCtrl.text.trim(),
        'from_date': _fmtDate(_fromDate),
        'to_date': _fmtDate(_toDate),
        // assigned_by_id / assigned_by_name are NOT sent — the backend
        // resolves the assigning employee from the authenticated session
        // (same auth context enforced by `requireAuth: true` below), so
        // there's no need to pass these as separate fields.
        'initial_status': 'pending',
      },
      'customers': customersPayload,
    };

    try {
      final res = await widget.api.callApi(
        requestTag: 'insert_smart_reach_customers',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted) return;

      if (res['error'] == true) {
        setState(() {
          _submitError =
              res['message']?.toString() ?? 'Failed to create campaign';
          _submitting = false;
        });
        return;
      }
      final content = res['content'] as Map<String, dynamic>?;
      if (content == null || content['error'] == true) {
        setState(() {
          _submitError =
              content?['message']?.toString() ?? 'Failed to create campaign';
          _submitting = false;
        });
        return;
      }

      final result = CampaignAssignmentResult.fromContent(
        content,
        fallbackName: _nameCtrl.text.trim(),
        fallbackCount: widget.customers.length,
      );

      Navigator.of(context).pop(); // close the create/assign sheet
      widget.onSuccess(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitError = e.toString().replaceFirst('Exception: ', '');
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, controller) {
        return Container(
          decoration: const BoxDecoration(
            color: kWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: kBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [kAccentGradStart, kAccentGradEnd],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.campaign_rounded,
                        color: kWhite,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Smart Reach Campaign',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: kInk,
                            ),
                          ),
                          Text(
                            '${widget.customers.length} customer${widget.customers.length == 1 ? '' : 's'} selected',
                            style: const TextStyle(
                              fontSize: 12,
                              color: kInkLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // ── mode toggle ─────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: kSurface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ModeTab(
                          label: 'Existing Campaign',
                          icon: Icons.folder_shared_rounded,
                          selected: _mode == _CampaignMode.existing,
                          onTap:
                              () => setState(
                                () => _mode = _CampaignMode.existing,
                              ),
                        ),
                      ),
                      Expanded(
                        child: _ModeTab(
                          label: 'New Campaign',
                          icon: Icons.add_circle_rounded,
                          selected: _mode == _CampaignMode.fresh,
                          onTap:
                              () => setState(() => _mode = _CampaignMode.fresh),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  children: [
                    if (_mode == _CampaignMode.existing)
                      _buildExistingPicker()
                    else
                      _buildNewCampaignForm(),
                    if (_submitError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: kDangerSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 16,
                              color: kDanger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _submitError!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: kDanger,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // ── submit bar ───────────────────────────────────────────
              Container(
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  12 + MediaQuery.of(context).padding.bottom,
                ),
                decoration: const BoxDecoration(
                  color: kWhite,
                  border: Border(top: BorderSide(color: kBorder)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _canSubmit ? _submit : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kAccent,
                      disabledBackgroundColor: kInkLighter,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child:
                        _submitting
                            ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: kWhite,
                              ),
                            )
                            : Text(
                              _mode == _CampaignMode.existing
                                  ? 'Add to Campaign'
                                  : 'Create Campaign',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: kWhite,
                              ),
                            ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildExistingPicker() {
    if (_loadingCampaigns) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: CircularProgressIndicator(strokeWidth: 2.4, color: kAccent),
        ),
      );
    }
    if (_campaignsError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            const Icon(Icons.error_outline_rounded, color: kDanger, size: 28),
            const SizedBox(height: 8),
            Text(
              _campaignsError!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: kInkLight),
            ),
            const SizedBox(height: 10),
            TextButton(onPressed: _fetchCampaigns, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_campaigns.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            const Icon(Icons.inbox_rounded, color: kInkLighter, size: 30),
            const SizedBox(height: 8),
            const Text(
              'No campaigns yet',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: kInk,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Switch to "New Campaign" to create one',
              style: TextStyle(fontSize: 12, color: kInkLight),
            ),
          ],
        ),
      );
    }
    return Column(
      children:
          _campaigns.map((c) {
            final selected = _selectedCampaignId == c.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _selectedCampaignId = c.id),
                child: Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: selected ? kAccentSoft : kSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected ? kAccent : Colors.transparent,
                      width: 1.4,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        size: 20,
                        color: selected ? kAccent : kInkLighter,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: kInk,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if (c.fromDate != null && c.toDate != null)
                                  '${_prettyCampaignDate(c.fromDate)} → ${_prettyCampaignDate(c.toDate)}',
                                if (c.status != null) c.status!.toUpperCase(),
                              ].join('  ·  '),
                              style: const TextStyle(
                                fontSize: 11,
                                color: kInkLight,
                                fontWeight: FontWeight.w600,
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
          }).toList(),
    );
  }

  Widget _buildNewCampaignForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FieldLabel('Campaign Name'),
        const SizedBox(height: 6),
        TextField(
          controller: _nameCtrl,
          onChanged: (_) => setState(() {}),
          decoration: _inputDecoration('e.g. Erode Winback - August'),
          style: const TextStyle(fontSize: 13.5, color: kInk),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _DateField(
                label: 'From Date',
                date: _fromDate,
                onTap: () => _pickDate(isFrom: true),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _DateField(
                label: 'To Date',
                date: _toDate,
                onTap: () => _pickDate(isFrom: false),
              ),
            ),
          ],
        ),
        // "Assigned By" is no longer collected here — the backend derives
        // the assigning employee (id + name) from the logged-in session
        // itself, so these fields aren't part of the request anymore.
      ],
    );
  }

  InputDecoration _inputDecoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: kInkLighter, fontSize: 13),
    filled: true,
    fillColor: kSurface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: kAccent, width: 1.4),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────
// CAMPAIGN RESULT POPUP — received / newly assigned / skipped summary
// ─────────────────────────────────────────────────────────────────────────
class _CampaignResultDialog extends StatelessWidget {
  final CampaignAssignmentResult result;

  const _CampaignResultDialog({required this.result});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: kWhite,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: kSuccessSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: kSuccess,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Customers Processed',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: kInk,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          result.campaignName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: kInkLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => Navigator.of(context).pop(),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 17,
                        color: kInkLighter,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _ResultStat(
                      label: 'Received',
                      value: result.received,
                      color: kAccentDeep,
                      background: kAccentSoft,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ResultStat(
                      label: 'Newly Assigned',
                      value: result.newlyAssigned,
                      color: kSuccess,
                      background: kSuccessSoft,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ResultStat(
                      label: 'Skipped',
                      value: result.skipped,
                      color: kWarning,
                      background: kWarningSoft,
                    ),
                  ),
                ],
              ),
              if (result.skippedRows.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'Skipped Customers',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: kInkLight,
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final row in result.skippedRows)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: kWarningSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.info_outline_rounded,
                                  size: 14,
                                  color: kWarning,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        row.userId,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: kInk,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        row.reason,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                          color: kInkLight,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kAccent,
                    foregroundColor: kWhite,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(
                      fontSize: 13.5,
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

class _ResultStat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final Color background;

  const _ResultStat({
    required this.label,
    required this.value,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? kWhite : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected ? [kSoftShadow(opacity: 0.08)] : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: selected ? kAccent : kInkLight),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? kAccent : kInkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: kInkLight,
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  final String label;
  final DateTime date;
  final VoidCallback onTap;

  const _DateField({
    required this.label,
    required this.date,
    required this.onTap,
  });

  static String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year.toString().padLeft(4, '0')}';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldLabel(label),
        const SizedBox(height: 6),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 14,
                  color: kInkLight,
                ),
                const SizedBox(width: 8),
                Text(
                  _fmt(date),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: kInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// SHIMMER
// ─────────────────────────────────────────────────────────────────────────
class _ShimmerUserCard extends StatefulWidget {
  const _ShimmerUserCard();

  @override
  State<_ShimmerUserCard> createState() => _ShimmerUserCardState();
}

class _ShimmerUserCardState extends State<_ShimmerUserCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat(reverse: true);
  late final Animation<double> _anim = Tween<double>(
    begin: 0.35,
    end: 0.85,
  ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));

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
        Widget block({double w = double.infinity, double h = 12}) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(6),
          ),
        );
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: kWhite,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: kBorder),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          block(w: 140, h: 14),
                          const SizedBox(height: 6),
                          block(w: 80, h: 10),
                        ],
                      ),
                    ),
                    block(w: 56, h: 20),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: c.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                const SizedBox(height: 14),
                block(w: 120, h: 10),
                const SizedBox(height: 8),
                Container(
                  height: 60,
                  decoration: BoxDecoration(
                    color: c.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
