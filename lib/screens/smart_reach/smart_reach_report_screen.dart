// lib/screens/smart_reach/smart_reach_report_screen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// SMART REACH — AUDIENCE SCREEN (screen 2 of 2)
//
// Receives the SmartReachFilters composed on SmartReachFilterScreen, calls
// `get_notification_audience` and lists the matched customers with
// pagination, pull-to-refresh, shimmer, empty and error states.
//
// Response shape handled (from your sample):
//   content: {
//     error, message,
//     statement: { headline, summary, conditions[], period{}, audience_size },
//     warnings: [],
//     data: [ {user_id, username, mobile_number, total_spend, ...}, ... ],
//     pagination: { total_records, has_next_page, ... },
//     filters_applied: {...}
//   }
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../widgets/app_logo_avatar.dart';
import 'smart_reach_filter_screen.dart';

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 1 — HELPERS & MODELS
// ═══════════════════════════════════════════════════════════════════════════

double? _d(dynamic v) => v == null ? null : double.tryParse(v.toString());
int? _i(dynamic v) =>
    v == null ? null : (int.tryParse(v.toString()) ?? _d(v)?.round());
bool? _b(dynamic v) {
  if (v == null) return null;
  if (v is bool) return v;
  final s = v.toString().toLowerCase();
  if (s == 'true' || s == '1') return true;
  if (s == 'false' || s == '0') return false;
  return null;
}

/// ₹ with Indian digit grouping (12,34,567). Rounds to whole rupees.
String srMoney(num? v) {
  if (v == null) return '—';
  final neg = v < 0;
  final s = v.abs().round().toString();
  String out;
  if (s.length <= 3) {
    out = s;
  } else {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    out = '${parts.join(',')},$last3';
  }
  return '${neg ? '-' : ''}₹$out';
}

String srNum(num? v, {int decimals = 0}) {
  if (v == null) return '—';
  final t = decimals == 0 ? v.round().toString() : v.toStringAsFixed(decimals);
  return t.endsWith('.0') ? t.substring(0, t.length - 2) : t;
}

String srPretty(String? s) {
  if (s == null || s.isEmpty) return '—';
  return s
      .split('_')
      .where((e) => e.isNotEmpty)
      .map((e) => e[0].toUpperCase() + e.substring(1))
      .join(' · ');
}

String srDate(String? iso) {
  if (iso == null || iso.length < 10) return '—';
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
  final p = iso.substring(0, 10).split('-');
  if (p.length != 3) return iso;
  final mi = int.tryParse(p[1]) ?? 1;
  return '${int.tryParse(p[2]) ?? p[2]} ${m[(mi - 1).clamp(0, 11)]} ${p[0]}';
}

bool srValidPhone(String? p) =>
    p != null && RegExp(r'^[0-9+\-\s]{7,15}$').hasMatch(p);

class SmartReachCustomer {
  final String userId;
  final String name;
  final String? mobile;
  final int? orderCount;
  final double? totalSpend;
  final double? avgOrderValue;
  final double? totalQty;
  final int? purchaseDays;
  final String? firstPurchase;
  final String? lastPurchase;
  final int? daysSinceLast;
  final int? groupId;
  final String? groupName;
  final String? clusterId;
  final String? clusterName;
  final bool? isActive;
  final double? lastMonthSales;
  final double? last90Sales;
  final int? last90Count;
  final String? subscriptionType;
  final double? closingBalance;
  final double? dailyUsage;
  final double? balanceDays;
  final String? teamId;
  final String? teamName;
  final bool? appInstalled;
  final String? frequencyBand;

  /// The untouched API row — sent as-is when assigning customers to a
  /// campaign (insert_smart_reach_customers).
  final Map<String, dynamic> raw;

  const SmartReachCustomer({
    required this.userId,
    required this.name,
    this.mobile,
    this.orderCount,
    this.totalSpend,
    this.avgOrderValue,
    this.totalQty,
    this.purchaseDays,
    this.firstPurchase,
    this.lastPurchase,
    this.daysSinceLast,
    this.groupId,
    this.groupName,
    this.clusterId,
    this.clusterName,
    this.isActive,
    this.lastMonthSales,
    this.last90Sales,
    this.last90Count,
    this.subscriptionType,
    this.closingBalance,
    this.dailyUsage,
    this.balanceDays,
    this.teamId,
    this.teamName,
    this.appInstalled,
    this.frequencyBand,
    this.raw = const {},
  });

  factory SmartReachCustomer.fromJson(Map<String, dynamic> j) {
    final name =
        (j['username'] ?? j['customer_name'] ?? j['name'] ?? '')
            .toString()
            .trim();
    return SmartReachCustomer(
      userId: j['user_id']?.toString() ?? '',
      name:
          name.isEmpty
              ? 'Unknown customer'
              : name.replaceAll(RegExp(r'\s+'), ' '),
      mobile: j['mobile_number']?.toString(),
      orderCount: _i(j['order_count']),
      totalSpend: _d(j['total_spend']),
      avgOrderValue: _d(j['avg_order_value']),
      totalQty: _d(j['total_qty']),
      purchaseDays: _i(j['purchase_days']),
      firstPurchase: j['first_purchase_date']?.toString(),
      lastPurchase: j['last_purchase_date']?.toString(),
      daysSinceLast: _i(j['days_since_last_purchase']),
      groupId: _i(j['customer_group']),
      groupName: j['customer_group_name']?.toString(),
      clusterId: j['cluster_id']?.toString(),
      clusterName: j['cluster_name']?.toString(),
      isActive: _b(j['is_active']),
      lastMonthSales: _d(j['last_month_sales']),
      last90Sales: _d(j['last_90_days_sales']),
      last90Count: _i(j['last_90_days_count']),
      subscriptionType: j['subscription_type']?.toString(),
      closingBalance: _d(j['closing_balance']),
      dailyUsage: _d(j['daily_usage']),
      balanceDays: _d(j['balance_days']),
      teamId: j['team_id']?.toString(),
      teamName: j['team_name']?.toString(),
      appInstalled: _b(j['is_app_installed']),
      frequencyBand: j['frequency_band']?.toString(),
      raw: j,
    );
  }

  String get initials {
    final parts = name.split(' ').where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final a = parts.first[0];
    final b = parts.length > 1 ? parts[1][0] : '';
    return (a + b).toUpperCase();
  }

  /// Tier colour. Ids follow the response: 1 Premium, 2 Elite, 3 Starter.
  Color get groupColor {
    switch (groupId) {
      case 1:
        return SR.amber;
      case 2:
        return SR.accentDeep;
      case 3:
        return SR.cyan;
      default:
        return SR.inkSoft;
    }
  }

  IconData get groupIcon {
    switch (groupId) {
      case 1:
        return Icons.workspace_premium_rounded;
      case 2:
        return Icons.star_rounded;
      default:
        return Icons.emoji_objects_rounded;
    }
  }
}

class SmartReachStatement {
  final String headline;
  final String summary;
  final String periodText;
  final int? audienceSize;
  final List<String> conditions;
  final String statement; // statement.statement from get_notification_audience

  const SmartReachStatement({
    required this.headline,
    required this.summary,
    required this.periodText,
    required this.audienceSize,
    required this.conditions,
    this.statement = '',
  });

  factory SmartReachStatement.fromJson(Map<String, dynamic> j) {
    final period =
        j['period'] is Map ? Map<String, dynamic>.from(j['period']) : const {};
    return SmartReachStatement(
      // `statement.statement` — sent as `filter_statement` in push_notification
      statement: j['statement']?.toString() ?? '',
      headline: j['headline']?.toString() ?? j['statement']?.toString() ?? '',
      summary: j['summary']?.toString() ?? '',
      periodText: period['text']?.toString() ?? '',
      audienceSize: _i(j['audience_size']),
      conditions:
          (j['conditions'] as List? ?? [])
              .whereType<Map>()
              .map((c) => c['text']?.toString() ?? '')
              .where((t) => t.isNotEmpty)
              .toList(),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 2 — SCREEN
// ═══════════════════════════════════════════════════════════════════════════

class SmartReachAudienceScreen extends StatefulWidget {
  final SmartReachFilters filters;

  /// 'notification' or 'campaign' (see [SrType]). Stored so the send step
  /// (and any future feature) knows which flow the user started from.
  final String currentType;

  /// true → rendered inside the filter screen's body (no Scaffold / header,
  /// no navigation). [onEditFilters] opens the filter sheet and [onClose]
  /// returns the filter screen to its empty state.
  final bool embedded;
  final VoidCallback? onEditFilters;
  final VoidCallback? onClose;
  const SmartReachAudienceScreen({
    super.key,
    required this.filters,
    this.currentType = SrType.notification,
    this.embedded = false,
    this.onEditFilters,
    this.onClose,
    this.resend,
  });

  /// Set when this audience was opened to resend an earlier notification.
  final SmartReachResendInfo? resend;

  @override
  State<SmartReachAudienceScreen> createState() =>
      _SmartReachAudienceScreenState();
}

class _SmartReachAudienceScreenState extends State<SmartReachAudienceScreen> {
  static const int _perPage = 50;

  /// Stored flow type: 'notification' | 'campaign'.
  late final String _currentType = widget.currentType;

  final ApiService _api = ApiService();
  final ScrollController _scroll = ScrollController();

  final List<SmartReachCustomer> _items = [];
  SmartReachStatement? _statement;
  List<String> _warnings = [];
  int _page = 1;
  bool _hasMore = true;
  bool _loadingFirst = true;
  bool _loadingMore = false;
  bool _autoRetried = false;
  String? _error;
  int? _total;

  // ── selection (customerId → customer, survives pagination) ──────────────
  final Map<String, SmartReachCustomer> _selected = {};
  bool _selectingAll = false;

  // ── front-end search (filters the loaded customers locally) ─────────────
  final TextEditingController _searchCtl = TextEditingController();
  String _q = '';

  List<SmartReachCustomer> get _visible {
    if (_q.isEmpty) return _items;
    return _items.where((c) {
      final hay =
          [
            c.name,
            c.mobile ?? '',
            c.userId,
            c.clusterName ?? '',
            c.teamName ?? '',
            c.groupName ?? '',
          ].join(' ').toLowerCase();
      return hay.contains(_q);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    // Fire after first frame so the auth session is attached (same pattern
    // as the Sales Intelligence report screen).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fetch(reset: true);
    });
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300 &&
          _hasMore &&
          !_loadingMore &&
          !_loadingFirst) {
        _fetch();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtl.dispose();
    super.dispose();
  }

  void _fail(String msg) {
    if (_items.isEmpty && !_autoRetried) {
      _autoRetried = true;
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted) _fetch(reset: true);
      });
      return;
    }
    setState(() {
      _error = msg;
      _loadingFirst = false;
      _loadingMore = false;
    });
  }

  Future<void> _fetch({bool reset = false}) async {
    if (reset) {
      setState(() {
        _page = 1;
        _items.clear();
        _selected.clear();
        _hasMore = true;
        _loadingFirst = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }

    try {
      final res = await _api.callApi(
        requestTag: 'get_notification_audience',
        vcon: widget.filters.toVcon(page: _page, perPage: _perPage),
        requireAuth: true,
      );
      if (!mounted) return;

      if (res['error'] == true) {
        return _fail(res['message']?.toString() ?? 'Failed to fetch audience');
      }
      final content = res['content'] as Map<String, dynamic>?;
      if (content == null) return _fail('Invalid response format');
      if (content['error'] == true) {
        return _fail(
          content['message']?.toString() ?? 'Failed to fetch audience',
        );
      }

      final raw = content['data'];
      final list = raw is List ? raw : const [];
      final fresh =
          list
              .whereType<Map>()
              .map(
                (e) =>
                    SmartReachCustomer.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList();

      final pg = content['pagination'] as Map<String, dynamic>?;
      final hasMore =
          pg != null ? pg['has_next_page'] == true : fresh.length >= _perPage;
      final total = pg?['total_records'];

      setState(() {
        _items.addAll(fresh);
        _hasMore = hasMore;
        _page += 1;
        _loadingFirst = false;
        _loadingMore = false;
        if (total != null) _total = int.tryParse(total.toString());
        if (content['statement'] is Map) {
          _statement = SmartReachStatement.fromJson(
            Map<String, dynamic>.from(content['statement']),
          );
        }
        _warnings =
            (content['warnings'] as List? ?? [])
                .map((e) => e.toString())
                .toList();
      });
    } catch (e) {
      if (!mounted) return;
      _fail(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  // ── build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _body()),
          if (_selected.isNotEmpty) _sendBar(),
        ],
      );
    }
    return Scaffold(
      backgroundColor: SR.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [_header(), Expanded(child: _body())]),
      ),
      bottomNavigationBar: _selected.isEmpty ? null : _sendBar(),
    );
  }

  // ── selection helpers ───────────────────────────────────────────────────
  /// Notification flow only: customers without the app can't receive a push,
  /// so they're shown faded and can't be selected. (Campaigns also reach
  /// people by WhatsApp / SMS / call, so nothing is locked there.)
  bool _locked(SmartReachCustomer c) => !_isCampaign && c.appInstalled == false;

  bool get _allSelected {
    final vis =
        _visible.where((c) => c.userId.isNotEmpty && !_locked(c)).toList();
    return vis.isNotEmpty &&
        !_hasMore &&
        vis.every((c) => _selected.containsKey(c.userId));
  }

  void _toggle(SmartReachCustomer c) {
    if (c.userId.isEmpty || _locked(c)) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (_selected.containsKey(c.userId)) {
        _selected.remove(c.userId);
      } else {
        _selected[c.userId] = c;
      }
    });
  }

  /// Select all = every customer in the audience, not just the loaded pages,
  /// so the remaining pages are fetched first.
  Future<void> _toggleSelectAll() async {
    if (_selectingAll) return;
    if (_allSelected) {
      // un-select only what is currently shown (all, or the search matches)
      setState(() {
        for (final c in _visible) {
          _selected.remove(c.userId);
        }
      });
      return;
    }
    setState(() => _selectingAll = true);
    await _loadAllPages();
    if (!mounted) return;
    setState(() {
      for (final c in _visible) {
        if (c.userId.isNotEmpty && !_locked(c)) _selected[c.userId] = c;
      }
      _selectingAll = false;
    });
    if (_error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not load every page — only loaded customers selected',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Fetches every remaining page so search / select-all cover the whole audience.
  Future<void> _loadAllPages() async {
    while (_hasMore && mounted && _error == null) {
      if (_loadingMore) {
        await Future.delayed(const Duration(milliseconds: 120));
        continue;
      }
      await _fetch();
    }
  }

  void _onSearch(String v) {
    setState(() => _q = v.trim().toLowerCase());
    if (_q.isNotEmpty && _hasMore && !_selectingAll) _loadAllPages();
  }

  /// Shown above the search box once at least one customer is selected:
  /// animated count, progress of the audience selected and tier split.
  Widget _selectedSummary() {
    final sel = _selected.values.toList();
    final n = sel.length;
    final total = _total ?? _statement?.audienceSize;
    final hasTotal = total != null && total > 0;
    final frac = hasTotal ? (n / total).clamp(0.0, 1.0).toDouble() : 0.0;
    final pct = hasTotal ? (frac * 100) : 0.0;
    final pctShort = pct > 0 && pct < 1 ? '<1%' : '${pct.round()}%';

    final tiers = <String, int>{};
    final tierColor = <String, Color>{};
    for (final c in sel) {
      final k = (c.groupName ?? '').trim();
      if (k.isEmpty) continue;
      tiers[k] = (tiers[k] ?? 0) + 1;
      tierColor.putIfAbsent(k, () => c.groupColor);
    }
    final tierKey = tiers.entries.map((e) => '${e.key}:${e.value}').join('|');

    final card = Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: SR.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SR.border),
        boxShadow: [
          BoxShadow(
            color: SR.accent.withOpacity(0.12),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // accent strip
              Container(
                width: 4,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [SR.accent, SR.violet],
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          // pop-in check badge
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration: const Duration(milliseconds: 450),
                            curve: Curves.elasticOut,
                            builder:
                                (_, t, child) =>
                                    Transform.scale(scale: t, child: child),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [SR.accent, SR.violet],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(11),
                                boxShadow: [
                                  BoxShadow(
                                    color: SR.accent.withOpacity(0.3),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.how_to_reg_rounded,
                                color: SR.white,
                                size: 18,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          // rolling count
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            transitionBuilder:
                                (child, anim) => FadeTransition(
                                  opacity: anim,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0, 0.45),
                                      end: Offset.zero,
                                    ).animate(anim),
                                    child: child,
                                  ),
                                ),
                            child: Text(
                              '$n',
                              key: ValueKey<int>(n),
                              style: const TextStyle(
                                fontSize: 24,
                                height: 1.05,
                                fontWeight: FontWeight.w900,
                                color: SR.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  n == 1
                                      ? 'customer selected'
                                      : 'customers selected',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: SR.ink,
                                  ),
                                ),
                                if (hasTotal)
                                  Text(
                                    'of $total in audience · $pctShort',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: SR.inkSoft,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (hasTotal) ...[
                        const SizedBox(height: 8),
                        // animated progress of selection
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(end: frac),
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutCubic,
                          builder:
                              (_, v, __) => ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Stack(
                                  children: [
                                    Container(height: 5, color: SR.field),
                                    FractionallySizedBox(
                                      widthFactor:
                                          v.clamp(0.02, 1.0).toDouble(),
                                      child: Container(
                                        height: 5,
                                        decoration: const BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [SR.accent, SR.violet],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                        ),
                      ],
                      if (tiers.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: Align(
                            key: ValueKey<String>(tierKey),
                            alignment: Alignment.centerLeft,
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final e in tiers.entries)
                                  _Badge(
                                    icon: Icons.group_rounded,
                                    text: '${e.key} · ${e.value}',
                                    color: tierColor[e.key] ?? SR.inkSoft,
                                    soft: true,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // slide + fade in when the first customer is selected
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder:
          (_, t, child) => Opacity(
            opacity: t.clamp(0.0, 1.0).toDouble(),
            child: Transform.translate(
              offset: Offset(0, (1 - t) * 14),
              child: child,
            ),
          ),
      child: card,
    );
  }

  Widget _searchField() {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: _searchCtl,
        onChanged: _onSearch,
        textInputAction: TextInputAction.search,
        decoration: SR
            .input(
              hint: 'Search name, mobile, cluster, team',
              icon: Icons.search_rounded,
            )
            .copyWith(
              suffixIcon:
                  _q.isEmpty
                      ? null
                      : IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: SR.inkSoft,
                        ),
                        onPressed: () {
                          _searchCtl.clear();
                          _onSearch('');
                        },
                      ),
            ),
      ),
    );
  }

  Widget _selectionBar() {
    final vis = _visible;
    final total = _q.isEmpty ? (_total ?? _items.length) : vis.length;
    final bool? value =
        _allSelected ? true : (_selected.isEmpty ? false : null);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
      decoration: BoxDecoration(
        color: SR.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SR.border),
      ),
      child: Row(
        children: [
          Checkbox(
            tristate: true,
            value: value,
            activeColor: SR.accent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(5),
            ),
            onChanged: _selectingAll ? null : (_) => _toggleSelectAll(),
          ),
          Expanded(
            child: Text(
              _selectingAll
                  ? 'Loading all customers…'
                  : _selected.isEmpty
                  ? (_q.isEmpty
                      ? 'Select all ($total)'
                      : 'Select all matches ($total)')
                  : _allSelected
                  ? (_q.isEmpty
                      ? 'All $total selected'
                      : 'All $total matches selected')
                  : '${_selected.length} selected',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: SR.ink,
              ),
            ),
          ),
          if (_selectingAll)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: SR.accent,
              ),
            )
          else if (_selected.isNotEmpty)
            TextButton(
              onPressed: () => setState(_selected.clear),
              child: const Text('Clear'),
            ),
        ],
      ),
    );
  }

  bool get _isCampaign => _currentType == SrType.campaign;

  Widget _sendBar() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: SR.white,
        border: Border(top: BorderSide(color: SR.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed:
                  _selectingAll
                      ? null
                      : (_isCampaign ? _openCampaignScreen : _openNotifyScreen),
              icon: Icon(
                _isCampaign
                    ? Icons.campaign_rounded
                    : Icons.notifications_active_rounded,
                size: 20,
              ),
              label: Text(
                _isCampaign
                    ? 'Create campaign (${_selected.length})'
                    : 'Send notification (${_selected.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: SR.accent,
                foregroundColor: SR.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Campaign flow: full-page "Smart Reach Campaign" screen → result popup →
  /// back to the filter screen (same behaviour as the Sales Intelligence
  /// report). The page returns the [SrCampaignResult] when it succeeds.
  Future<void> _openCampaignScreen() async {
    if (_selected.isEmpty) return;
    final result = await Navigator.of(context).push<SrCampaignResult>(
      MaterialPageRoute(
        builder:
            (_) => SmartReachCampaignScreen(
              api: _api,
              customers: _selected.values.toList(),
            ),
      ),
    );
    if (result == null || !mounted) return;
    setState(_selected.clear);
    _showCampaignResultDialog(result);
  }

  void _showCampaignResultDialog(SrCampaignResult result) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => SrCampaignResultDialog(result: result),
    ).then((_) {
      if (!mounted) return;
      if (widget.embedded) {
        widget.onClose?.call(); // back to the filter screen's empty state
      } else {
        Navigator.of(context).pop(); // back to SmartReachFilterScreen
      }
    });
  }

  Future<void> _openNotifyScreen() async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder:
            (_) => SmartReachNotifyScreen(
              customers: _selected.values.toList(),
              currentType: _currentType,
              // statement.statement from the audience response
              filterStatement: _statement?.statement ?? '',
              // the vcon that was sent to get_notification_audience
              audienceRequest: widget.filters.toVcon(),
              resend: widget.resend,
              statement: _statement,
              audienceTotal: _total ?? _statement?.audienceSize,
            ),
      ),
    );
    if (sent == true && mounted) setState(_selected.clear);
  }

  Widget _header() {
    final total = _total ?? _statement?.audienceSize;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: const BoxDecoration(
        color: SR.white,
        border: Border(bottom: BorderSide(color: SR.border)),
      ),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Navigator.maybePop(context),
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: SR.field,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: SR.ink,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Audience',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: SR.ink,
                  ),
                ),
                Text(
                  _loadingFirst
                      ? 'Finding matching customers…'
                      : total == null
                      ? '${_items.length} customers'
                      : '$total customer${total == 1 ? '' : 's'} matched',
                  style: const TextStyle(fontSize: 12, color: SR.inkSoft),
                ),
              ],
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _loadingFirst ? null : () => _fetch(reset: true),
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: SR.accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.refresh_rounded,
                size: 20,
                color: SR.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loadingFirst) return _shimmerList();
    if (_error != null && _items.isEmpty) return _errorView();
    if (_items.isEmpty) return _emptyView();

    final vis = _visible;
    return RefreshIndicator(
      color: SR.accent,
      onRefresh: () => _fetch(reset: true),
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        // banner + (search & select-all) + customers + footer
        itemCount: vis.length + 3,
        itemBuilder: (_, i) {
          if (i == 0) return _statementBanner();
          if (i == 1) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.topCenter,
                  child:
                      _selected.isEmpty
                          ? const SizedBox(width: double.infinity)
                          : _selectedSummary(),
                ),
                _searchField(),
                _selectionBar(),
                if (vis.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        'No customers match your search',
                        style: TextStyle(color: SR.inkSoft, fontSize: 13),
                      ),
                    ),
                  ),
              ],
            );
          }
          if (i == vis.length + 2) return _footer();
          final c = vis[i - 2];
          return _CustomerCard(
            customer: c,
            index: i,
            selected: _selected.containsKey(c.userId),
            locked: _locked(c),
            onToggle: () => _toggle(c),
          );
        },
      ),
    );
  }

  Widget _footer() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: SR.accent,
            ),
          ),
        ),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Center(
          child: TextButton.icon(
            onPressed: _fetch,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Couldn’t load more — tap to retry'),
          ),
        ),
      );
    }
    if (!_hasMore) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Center(
          child: Text(
            'You’ve reached the end of the list',
            style: TextStyle(
              fontSize: 12,
              color: SR.inkFaint,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
    return const SizedBox(height: 12);
  }

  // ── statement banner ────────────────────────────────────────────────────
  Widget _statementBanner() {
    final s = _statement;
    final size = s?.audienceSize ?? _total;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        gradient: SR.gradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [SR.shadow(color: SR.accent, opacity: 0.28)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                size == null ? '—' : '$size',
                style: const TextStyle(
                  fontSize: 28,
                  height: 1,
                  fontWeight: FontWeight.w900,
                  color: SR.white,
                ),
              ),
              const SizedBox(width: 8),
              const Padding(
                padding: EdgeInsets.only(bottom: 3),
                child: Text(
                  'customers in audience',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xCCFFFFFF),
                  ),
                ),
              ),
            ],
          ),
          if (s != null && s.headline.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              s.headline,
              style: const TextStyle(
                fontSize: 12,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: SR.white,
              ),
            ),
          ],
          if (_warnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final w in _warnings)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      color: Color(0xFFFFE08A),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        w,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFFFFE08A),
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

  // ── states ──────────────────────────────────────────────────────────────
  Widget _emptyView() {
    return RefreshIndicator(
      color: SR.accent,
      onRefresh: () => _fetch(reset: true),
      child: SrEmptyState.noAudience(
        onAction:
            widget.embedded
                ? widget.onEditFilters
                : () => Navigator.maybePop(context),
      ),
    );
  }

  Widget _errorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(
                color: SR.dangerSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.cloud_off_rounded,
                size: 40,
                color: SR.danger,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Something went wrong',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: SR.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: SR.inkSoft,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: () {
                _autoRetried = true;
                _fetch(reset: true);
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: SR.accent,
                foregroundColor: SR.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _shimmerList() {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      itemCount: 5,
      itemBuilder: (_, __) => const _ShimmerCard(),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 3 — CUSTOMER CARD
// ═══════════════════════════════════════════════════════════════════════════

class _CustomerCard extends StatelessWidget {
  final SmartReachCustomer customer;
  final int index;
  final bool selected;

  /// true → faded and not selectable (customer hasn't installed the app)
  final bool locked;
  final VoidCallback onToggle;
  const _CustomerCard({
    required this.customer,
    required this.index,
    required this.selected,
    required this.onToggle,
    this.locked = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = customer;
    final bal = c.closingBalance;
    final due = bal != null && bal < 0;

    final card = Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: SR.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected ? SR.accent : SR.border,
          width: selected ? 1.6 : 1,
        ),
        boxShadow: [SR.shadow(opacity: 0.035)],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: (customer.userId.isEmpty || locked) ? null : onToggle,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // identity row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 10, top: 1),
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: selected,
                          onChanged:
                              (customer.userId.isEmpty || locked)
                                  ? null
                                  : (_) => onToggle(),
                          activeColor: SR.accent,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: SR.ink,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 10,
                            runSpacing: 3,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.phone_rounded,
                                    size: 13,
                                    color: SR.inkSoft,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    srValidPhone(c.mobile)
                                        ? c.mobile!
                                        : 'No valid number',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color:
                                          srValidPhone(c.mobile)
                                              ? SR.inkSoft
                                              : SR.danger,
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.location_on_rounded,
                                    size: 13,
                                    color: SR.inkFaint,
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      c.clusterName ?? '—',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: SR.inkSoft,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.badge_rounded,
                                    size: 13,
                                    color: SR.inkFaint,
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      c.teamName ?? '—',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: SR.inkSoft,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _Badge(
                      icon: c.groupIcon,
                      text: c.groupName ?? 'Group ${c.groupId ?? '-'}',
                      color: c.groupColor,
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // status pills
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (c.isActive != null)
                      _Badge(
                        icon:
                            c.isActive!
                                ? Icons.bolt_rounded
                                : Icons.pause_circle_rounded,
                        text: c.isActive! ? 'Active' : 'Inactive',
                        color: c.isActive! ? SR.success : SR.inkSoft,
                        soft: true,
                      ),
                    if (c.appInstalled != null)
                      _Badge(
                        icon:
                            c.appInstalled!
                                ? Icons.phone_android_rounded
                                : Icons.mobile_off_rounded,
                        text: c.appInstalled! ? 'App' : 'No app',
                        color: c.appInstalled! ? SR.accent : SR.amber,
                        soft: true,
                      ),
                    if (c.subscriptionType != null)
                      _Badge(
                        icon: Icons.autorenew_rounded,
                        text: srPretty(c.subscriptionType),
                        color:
                            c.subscriptionType!.contains('urgent')
                                ? SR.danger
                                : SR.teal,
                        soft: true,
                      ),
                    if (c.frequencyBand != null)
                      _Badge(
                        icon: Icons.repeat_rounded,
                        text: srPretty(c.frequencyBand),
                        color: SR.violet,
                        soft: true,
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // metrics
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: SR.bg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      _Metric(label: 'Spend', value: srMoney(c.totalSpend)),
                      _vDivider(),
                      _Metric(label: 'Orders', value: srNum(c.orderCount)),
                      _vDivider(),
                      _Metric(
                        label: 'Last order',
                        value:
                            c.daysSinceLast == null
                                ? '—'
                                : c.daysSinceLast == 0
                                ? 'Today'
                                : '${c.daysSinceLast}d ago',
                        color: (c.daysSinceLast ?? 0) > 30 ? SR.danger : SR.ink,
                      ),
                      _vDivider(),
                      _Metric(
                        label: due ? 'Due' : 'Balance',
                        value: srMoney(bal == null ? null : bal.abs()),
                        color: due ? SR.danger : SR.success,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!locked) return card;
    // no app installed → slightly blurred + softened, still readable,
    // and untouchable
    return Opacity(
      opacity: 0.75,
      child: IgnorePointer(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 0.8, sigmaY: 0.8),
          child: card,
        ),
      ),
    );
  }

  Widget _vDivider() => Container(width: 1, height: 28, color: SR.border);
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final bool soft;

  const _Badge({
    required this.icon,
    required this.text,
    required this.color,
    this.soft = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: soft ? 8 : 10,
        vertical: soft ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(soft ? 0.1 : 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: soft ? 12 : 14, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: soft ? 10.5 : 11.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _Metric({
    required this.label,
    required this.value,
    this.color = SR.ink,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              color: SR.inkSoft,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Row {
  final String label;
  final String value;
  final Color valueColor;
  final Widget? trailing;
  const _Row(this.label, this.value, {this.valueColor = SR.ink, this.trailing});
}

class _Group extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final List<_Row> rows;

  const _Group({
    required this.title,
    required this.icon,
    required this.color,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: SR.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SR.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: SR.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < rows.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border:
                    i == 0
                        ? null
                        : const Border(top: BorderSide(color: SR.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      rows[i].label,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: SR.inkSoft,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      rows[i].value,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: rows[i].valueColor,
                      ),
                    ),
                  ),
                  if (rows[i].trailing != null) rows[i].trailing!,
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 5 — SHIMMER
// ═══════════════════════════════════════════════════════════════════════════

class _ShimmerCard extends StatefulWidget {
  const _ShimmerCard();
  @override
  State<_ShimmerCard> createState() => _ShimmerCardState();
}

class _ShimmerCardState extends State<_ShimmerCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _bar(double w, double h, {double r = 8}) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: const Color(0xFFE6EAF3),
      borderRadius: BorderRadius.circular(r),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder:
          (_, __) => Opacity(
            opacity: 0.45 + 0.55 * _c.value,
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: SR.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: SR.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _bar(46, 46, r: 14),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _bar(160, 14),
                            const SizedBox(height: 8),
                            _bar(100, 11),
                          ],
                        ),
                      ),
                      _bar(64, 24, r: 20),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _bar(60, 20, r: 20),
                      const SizedBox(width: 6),
                      _bar(70, 20, r: 20),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _bar(double.infinity, 52, r: 14),
                ],
              ),
            ),
          ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 6 — NOTIFICATION MODELS & API
// (product list and push send are two separate request/response pairs)
// ═══════════════════════════════════════════════════════════════════════════

class SrProduct {
  final String id;
  final String name;
  final double? price; // active_price.nativer_price (key spelled so by API)
  final double? mrp;

  const SrProduct({required this.id, required this.name, this.price, this.mrp});

  factory SrProduct.fromJson(Map<String, dynamic> j) {
    final ap =
        j['active_price'] is Map
            ? Map<String, dynamic>.from(j['active_price'])
            : const <String, dynamic>{};
    return SrProduct(
      id: j['product_id']?.toString() ?? '',
      name: j['product_name']?.toString() ?? '',
      price: _d(ap['nativer_price']),
      mrp: _d(ap['mrp_price']),
    );
  }
}

class SrSendFailure {
  final String userName;
  final String message;
  const SrSendFailure(this.userName, this.message);
}

class SrSendResult {
  final String message;
  final String? batchId;
  final int totalUsers;
  final int successful;
  final int failed;
  final int fcmSent;
  final int fcmFailed;
  final List<SrSendFailure> failures;

  const SrSendResult({
    required this.message,
    this.batchId,
    this.totalUsers = 0,
    this.successful = 0,
    this.failed = 0,
    this.fcmSent = 0,
    this.fcmFailed = 0,
    this.failures = const [],
  });

  /// Handles both push_notification response shapes:
  ///  • velon  → data{} with batch_id / total_* / results[].results[]
  ///  • hyviun → data[] (one row per user) + summary{} with
  ///             total / successful / failed / fcm_sent / fcm_failed
  factory SrSendResult.fromBody(
    Map<String, dynamic> b, {
    Map<String, String> nameById = const {},
  }) {
    // ── hyviun ──
    if (b['data'] is List && b['summary'] is Map) {
      final sm = Map<String, dynamic>.from(b['summary']);
      final failures = <SrSendFailure>[];
      for (final r in (b['data'] as List).whereType<Map>()) {
        if (r['status']?.toString() != 'success') {
          final uid = r['user_id']?.toString() ?? '';
          failures.add(
            SrSendFailure(
              nameById[uid] ?? (uid.isEmpty ? '—' : uid),
              r['error']?.toString() ??
                  r['message']?.toString() ??
                  r['status']?.toString() ??
                  'Failed',
            ),
          );
        }
      }
      return SrSendResult(
        message: b['message']?.toString() ?? 'Notifications sent',
        batchId:
            sm['unique_notification_id']?.toString() ??
            (sm['notification_ids'] is List &&
                    (sm['notification_ids'] as List).isNotEmpty
                ? (sm['notification_ids'] as List).first.toString()
                : null),
        totalUsers: _i(sm['total']) ?? 0,
        successful: _i(sm['successful']) ?? 0,
        failed: _i(sm['failed']) ?? 0,
        fcmSent: _i(sm['fcm_sent']) ?? 0,
        fcmFailed: _i(sm['fcm_failed']) ?? 0,
        failures: failures,
      );
    }

    // ── velon ──
    final data =
        b['data'] is Map
            ? Map<String, dynamic>.from(b['data'])
            : const <String, dynamic>{};
    final failures = <SrSendFailure>[];
    for (final n in (data['results'] as List? ?? []).whereType<Map>()) {
      for (final u in (n['results'] as List? ?? []).whereType<Map>()) {
        if (u['status']?.toString() != 'success') {
          failures.add(
            SrSendFailure(
              u['user_name']?.toString() ?? u['user_id']?.toString() ?? '—',
              u['error_message']?.toString() ?? 'Failed',
            ),
          );
        }
      }
    }
    return SrSendResult(
      message: b['message']?.toString() ?? 'Notifications sent',
      batchId: data['batch_id']?.toString(),
      totalUsers: _i(data['total_users']) ?? 0,
      successful: _i(data['total_successful']) ?? 0,
      failed: _i(data['total_failed']) ?? 0,
      fcmSent: _i(data['total_fcm_sent']) ?? 0,
      fcmFailed: _i(data['total_fcm_failed']) ?? 0,
      failures: failures,
    );
  }
}

class SmartReachNotifyApi {
  final ApiService _api = ApiService();

  /// business type + sender, read fresh from the saved employee profile.
  Future<({String businessType, String senderId, String senderName})>
  loadContext() async {
    // business type: 'hyviun' | 'velon' | '' saved by ApiService at login/toggle
    final p = await _api.getEmployeeProfile();
    // sender: getEmployeeProfile() has no 'employee_name' key (it is 'name'),
    // so take id + name from the auth context, same source callApi uses.
    final auth = await _api.getAuthContext();
    return (
      businessType:
          p['current_business_type']?.toString().trim().toLowerCase() ?? '',
      senderId: auth['employee_id'] ?? '',
      senderName: auth['employee_name'] ?? '',
    );
  }

  static String _today() {
    final n = DateTime.now();
    String t(int v) => v.toString().padLeft(2, '0');
    return '${n.year}-${t(n.month)}-${t(n.day)}';
  }

  /// REQUEST 1 — product dropdown → get_app_product_list
  Future<(List<SrProduct>, bool)> fetchProducts({
    String search = '',
    int page = 1,
    int perPage = 20,
    String orderType = 'Regular Order', // 'Regular Order' | 'Preorder'
    String type = '', // '' (all) | Regular | Deals | Package | Combo
    String categoryId = '',
  }) async {
    final res = await _api.callApi(
      requestTag: 'get_app_product_list',
      vcon: {
        'order_type': orderType,
        'type': type,
        'search_term': search,
        'category_id': categoryId,
        'product_id': '',
        'current_date': _today(),
        'page': page,
        'per_page': perPage,
      },
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    if (res['error'] == true || content['error'] == true) {
      throw Exception(
        (content['message'] ?? res['message'] ?? 'Failed to load products')
            .toString(),
      );
    }
    final list =
        (content['list'] as List? ?? [])
            .whereType<Map>()
            .map((e) => SrProduct.fromJson(Map<String, dynamic>.from(e)))
            .where((p) => p.id.isNotEmpty)
            .toList();
    final pg = content['pagination'] as Map<String, dynamic>?;
    return (list, pg?['has_next'] == true);
  }

  /// Category filter list → get_product_category_list (cached)
  List<SrLookup>? _catCache;
  Future<List<SrLookup>> fetchCategories() async {
    if (_catCache != null) return _catCache!;
    final res = await _api.callApi(
      requestTag: 'get_product_category_list',
      vcon: const {},
      requireAuth: true,
    );
    final content = res['content'] as Map<String, dynamic>? ?? {};
    _catCache =
        (content['product_category'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .map(
              (j) => SrLookup(
                id: j['category_id']?.toString() ?? '',
                label: j['category_name']?.toString() ?? '',
              ),
            )
            .where((c) => c.id.isNotEmpty)
            .toList();
    return _catCache!;
  }

  static const String _imgUploadHyviun =
      'https://ni.nativer.in/ac/gamma/crista/api/Notification/notification_image_upload.php';
  static const String _imgUploadVelon =
      'https://ni.nativer.in/ac/gamma/crista/api/Notification/velon_notification_image_upload.php';

  /// IMAGE UPLOAD — multipart (image, file, employee_id) to the endpoint of
  /// the current business type. Returns the `image_url` from the response,
  /// which is then sent as `image` in push_notification.
  Future<String> uploadImage({
    required String businessType,
    required String employeeId,
    required List<int> bytes,
    required String fileName,
  }) async {
    final url = businessType == 'velon' ? _imgUploadVelon : _imgUploadHyviun;
    final req = http.MultipartRequest('POST', Uri.parse(url));
    req.fields['employee_id'] = employeeId;
    req.files.add(
      http.MultipartFile.fromBytes('image', bytes, filename: fileName),
    );
    req.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: fileName),
    );

    final streamed = await req.send();
    final raw = await streamed.stream.bytesToString();
    if (streamed.statusCode != 200) {
      throw Exception('Image upload failed (HTTP ${streamed.statusCode})');
    }
    // strip stray PHP notices around the JSON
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

  /// REQUEST 2 — send → push_notification
  ///
  /// Two request shapes depending on the business type:
  ///  • hyviun → flat: title/content/image_url/reference_id/product_id at the
  ///    top of vcon, `notifications` = [{user_id, user_name}]
  ///  • velon  → `notifications` = [{type, product_id, title, content, image,
  ///    sent_by_*, users:[{user_id, user_name}]}]
  ///
  /// Both carry:
  ///  • `request`          → source + action/type, plus every parameter that
  ///                         was sent in vcon to get_notification_audience
  ///  • `filter_statement` → statement.statement from the audience response
  Future<SrSendResult> sendNotification({
    required String businessType,
    required String title,
    required String content,
    required String senderId,
    required String senderName,
    required List<SmartReachCustomer> users,
    String type = 'product', // velon notification type
    String? productId, // optional (hyviun: offer_id/spu_id)
    String? image, // optional
    String filterStatement = '',
    Map<String, dynamic> audienceRequest = const {},
  }) async {
    final isHyviun = businessType == 'hyviun';

    // audience parameters (minus paging / audience-only action) go in `request`
    final audienceParams =
        Map<String, dynamic>.from(audienceRequest)
          ..remove('action')
          ..remove('page')
          ..remove('per_page');
    final request = <String, dynamic>{
      ...audienceParams,
      'source': 'admin_console',
      if (isHyviun) 'action': 'bulk_offer' else 'type': type,
    };

    final hasProduct = productId != null && productId.isNotEmpty;
    final hasImage = image != null && image.isNotEmpty;

    final Map<String, dynamic> vcon;
    if (isHyviun) {
      vcon = {
        'target_app': 'hyviun',
        'request': request,
        'filter_statement': filterStatement,
        if (hasProduct) 'reference_id': productId, // offer_id/spu_id
        'title': title,
        'content': content,
        if (hasImage) 'image_url': image,
        if (hasProduct) 'product_id': productId, // offer_id/spu_id
        'sent_by_id': senderId,
        'sent_by_name': senderName,
        'notifications':
            users
                .map((c) => {'user_id': c.userId, 'user_name': c.name})
                .toList(),
      };
    } else {
      vcon = {
        'target_app': 'velon',
        'request': request,
        'filter_statement': filterStatement,
        'notifications': [
          {
            'type': type,
            if (hasProduct) 'product_id': productId,
            'title': title,
            'content': content,
            if (hasImage) 'image': image,
            'sent_by_id': senderId,
            'sent_by_name': senderName,
            'users':
                users
                    .map((c) => {'user_id': c.userId, 'user_name': c.name})
                    .toList(),
          },
        ],
      };
    }

    final res = await _api.callApi(
      requestTag: 'push_notification',
      vcon: vcon,
      requireAuth: true,
    );
    // push_notification may or may not be wrapped in `content`.
    final body =
        res['content'] is Map ? Map<String, dynamic>.from(res['content']) : res;
    if (res['error'] == true || body['error'] == true) {
      throw Exception(
        (body['message'] ?? res['message'] ?? 'Failed to send notification')
            .toString(),
      );
    }
    return SrSendResult.fromBody(
      body,
      nameById: {for (final u in users) u.userId: u.name},
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 7 — SEND NOTIFICATION SCREEN (full page)
// ═══════════════════════════════════════════════════════════════════════════

/// What an earlier notification looked like — used to pre-fill the send sheet
/// when resending it from the notification detail screen.
class SmartReachResendInfo {
  final String title;
  final String content;
  final String? image;

  /// 'hyviun' | 'velon' — the app the original was sent for.
  final String targetApp;
  const SmartReachResendInfo({
    required this.title,
    required this.content,
    this.image,
    this.targetApp = '',
  });
}

class SmartReachNotifyScreen extends StatefulWidget {
  final List<SmartReachCustomer> customers;

  /// 'notification' | 'campaign' — stored for future use (e.g. API payload).
  final String currentType;

  /// `statement.statement` from the get_notification_audience response →
  /// sent as `filter_statement`.
  final String filterStatement;

  /// The vcon that was sent to get_notification_audience → sent inside
  /// `request` of push_notification.
  final Map<String, dynamic> audienceRequest;

  /// Set when resending an earlier notification (pre-fills title / message /
  /// image and checks the business type).
  final SmartReachResendInfo? resend;

  /// Full audience statement (headline + conditions) — shown on the
  /// Verify step. Optional: falls back to [filterStatement].
  final SmartReachStatement? statement;

  /// Size of the whole matched audience (selected may be a subset).
  final int? audienceTotal;
  const SmartReachNotifyScreen({
    super.key,
    required this.customers,
    this.currentType = SrType.notification,
    this.filterStatement = '',
    this.audienceRequest = const {},
    this.resend,
    this.statement,
    this.audienceTotal,
  });

  @override
  State<SmartReachNotifyScreen> createState() => _SmartReachNotifyScreenState();
}

class _SmartReachNotifyScreenState extends State<SmartReachNotifyScreen> {
  final SmartReachNotifyApi _api = SmartReachNotifyApi();
  final _title = TextEditingController();
  final _content = TextEditingController();
  Uint8List? _imgBytes;
  String _imgName = '';
  String? _uploadedPath; // reused if the send fails and is retried
  String? _existingImage; // image of the notification being resent
  String _stage = '';

  String _businessType = '';
  String _senderId = '';
  String _senderName = '';
  bool _loadingCtx = true;
  bool _sending = false;
  String? _error;
  SrProduct? _product;
  SrSendResult? _result;

  // ── 2-step flow: 0 = Compose (live preview) · 1 = Verify & send ──────────
  static const int _countdownMs = 3000;
  int _step = 0;
  Timer? _timer;
  int? _countMs; // null = no countdown running

  void _refresh() {
    if (mounted) setState(() {}); // keeps the live preview in sync
  }

  @override
  void initState() {
    super.initState();
    _title.addListener(_refresh);
    _content.addListener(_refresh);
    final rs = widget.resend;
    if (rs != null) {
      _title.text = rs.title;
      _content.text = rs.content;
      if (rs.image != null && rs.image!.isNotEmpty) {
        _existingImage = rs.image;
        _uploadedPath = rs.image; // reused as `image` — nothing to upload
      }
    }
    _loadCtx();
  }

  @override
  void dispose() {
    _timer?.cancel(); // closing the sheet mid-countdown never sends
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _loadCtx() async {
    try {
      final c = await _api.loadContext();
      if (!mounted) return;
      setState(() {
        _businessType = c.businessType;
        _senderId = c.senderId;
        _senderName = c.senderName;
        _loadingCtx = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingCtx = false;
        _error = 'Could not read business type';
      });
    }
  }

  Future<void> _pickProduct() async {
    FocusScope.of(context).unfocus();
    final p = await showModalBottomSheet<SrProduct>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProductPickerSheet(api: _api, selected: _product),
    );
    if (p != null && mounted) setState(() => _product = p);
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
        _uploadedPath = null; // new image → must upload again
        _existingImage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not pick image');
    }
  }

  Widget _imageTile() {
    if (_imgBytes == null && _existingImage != null) {
      return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: SR.field,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                _existingImage!,
                width: 52,
                height: 52,
                fit: BoxFit.cover,
                errorBuilder:
                    (_, __, ___) => Container(
                      width: 52,
                      height: 52,
                      color: SR.border,
                      child: const Icon(
                        Icons.image_rounded,
                        color: SR.inkFaint,
                      ),
                    ),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Original image',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
            TextButton(
              onPressed: _sending ? null : _pickImage,
              child: const Text('Change'),
            ),
            IconButton(
              onPressed:
                  _sending
                      ? null
                      : () => setState(() {
                        _existingImage = null;
                        _uploadedPath = null;
                      }),
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: SR.inkSoft,
              ),
            ),
          ],
        ),
      );
    }
    if (_imgBytes == null) {
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _pickImage,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: SR.field,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.add_photo_alternate_rounded,
                size: 18,
                color: SR.inkSoft,
              ),
              SizedBox(width: 10),
              Text(
                'Upload an image',
                style: TextStyle(fontSize: 13, color: SR.inkFaint),
              ),
            ],
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: SR.field,
        borderRadius: BorderRadius.circular(12),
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
            onPressed: _sending ? null : _pickImage,
            child: const Text('Change'),
          ),
          IconButton(
            onPressed:
                _sending
                    ? null
                    : () => setState(() {
                      _imgBytes = null;
                      _imgName = '';
                      _uploadedPath = null;
                    }),
            icon: const Icon(Icons.close_rounded, size: 18, color: SR.inkSoft),
          ),
        ],
      ),
    );
  }

  /// Returns an error message, or null when title / message / business
  /// type are all fine to send.
  String? _validate() {
    if (_title.text.trim().isEmpty || _content.text.trim().isEmpty) {
      return 'Title and message are required';
    }
    if (_businessType.isEmpty) {
      return 'Business type not found — please re-login';
    }
    final need = widget.resend?.targetApp ?? '';
    if (need.isNotEmpty && need != _businessType) {
      return 'This notification was sent for $need. Switch to $need to '
          'resend it.';
    }
    return null;
  }

  /// Compose → Verify & send.
  void _next() {
    final err = _validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _step = 1;
    });
  }

  /// Verify → back to Compose (title / message / image / product).
  void _editContent() {
    if (_sending) return;
    _cancelCountdown();
    setState(() {
      _error = null;
      _step = 0;
    });
  }

  /// Verify → close the sheet and go back to the audience list, where the
  /// selection is still intact.
  void _editAudience() {
    if (_sending) return;
    _cancelCountdown();
    Navigator.pop(context, false);
  }

  /// Three-second confirmation countdown. Tap again to cancel.
  void _startCountdown() {
    if (_sending || _loadingCtx || _countMs != null) return;
    final err = _validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    setState(() {
      _error = null;
      _countMs = 0;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = (_countMs ?? 0) + 100;
      if (next >= _countdownMs) {
        t.cancel();
        _timer = null;
        setState(() => _countMs = null);
        _send();
      } else {
        setState(() => _countMs = next);
      }
    });
  }

  void _cancelCountdown() {
    _timer?.cancel();
    _timer = null;
    if (mounted && _countMs != null) setState(() => _countMs = null);
  }

  Future<void> _send() async {
    final err = _validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final title = _title.text.trim();
    final content = _content.text.trim();
    setState(() {
      _sending = true;
      _error = null;
      _stage =
          _imgBytes != null && _uploadedPath == null
              ? 'Uploading image…'
              : 'Sending…';
    });
    try {
      // 1) upload the image (if any) and take `image_url` from the response
      if (_imgBytes != null && _uploadedPath == null) {
        _uploadedPath = await _api.uploadImage(
          businessType: _businessType,
          employeeId: _senderId,
          bytes: _imgBytes!,
          fileName: _imgName.isEmpty ? 'notification.jpg' : _imgName,
        );
        if (mounted) setState(() => _stage = 'Sending…');
      }
      // 2) send the notification with that image_url as `image`
      final r = await _api.sendNotification(
        businessType: _businessType,
        title: title,
        content: content,
        senderId: _senderId,
        senderName: _senderName,
        users: widget.customers,
        productId: _product?.id,
        image: _uploadedPath,
        filterStatement: widget.filterStatement,
        audienceRequest: widget.audienceRequest,
      );
      if (!mounted) return;
      setState(() {
        _result = r;
        _sending = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  /// Back arrow / system back.
  ///  • sending            → ignored
  ///  • result shown       → returns true (caller clears selection / refreshes)
  ///  • Verify step        → back to Compose
  ///  • Compose step       → leaves the page
  void _onBack() {
    if (_sending) return;
    if (_result != null) {
      Navigator.pop(context, true);
      return;
    }
    if (_step == 1) {
      _editContent();
      return;
    }
    Navigator.pop(context, false);
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        if (_sending) return false;
        if (_result != null || _step == 1) {
          _onBack();
          return false;
        }
        return true;
      },
      child: Scaffold(
        backgroundColor: SR.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _pageHeader(),
              Expanded(
                child:
                    _result != null
                        ? _resultView(_result!)
                        : (_step == 0 ? _formView() : _verifyView()),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }

  Widget _pageHeader() {
    final n = widget.customers.length;
    final String title;
    final String sub;
    if (_result != null) {
      title = 'Send result';
      sub = '$n customer${n == 1 ? '' : 's'}';
    } else if (_step == 0) {
      title =
          widget.resend != null ? 'Resend notification' : 'Send notification';
      sub = '$n customer${n == 1 ? '' : 's'} selected';
    } else {
      title = widget.resend != null ? 'Verify & resend' : 'Verify & send';
      sub = 'Check everything before it goes out';
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: const BoxDecoration(
        color: SR.white,
        border: Border(bottom: BorderSide(color: SR.border)),
      ),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _sending ? null : _onBack,
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: SR.field,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: SR.ink,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: SR.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.notifications_active_rounded,
              color: SR.accent,
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: SR.ink,
                  ),
                ),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: SR.inkSoft),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _businessBadge(),
        ],
      ),
    );
  }

  Widget _errorText() => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(Icons.error_outline_rounded, size: 15, color: SR.danger),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            _error ?? '',
            style: const TextStyle(
              fontSize: 12.5,
              color: SR.danger,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  /// Pinned action bar: Next / Send (with countdown) / Done.
  Widget _bottomBar() {
    final Widget child;
    if (_result != null) {
      child = SizedBox(
        width: double.infinity,
        height: 50,
        child: ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: SR.accent,
            foregroundColor: SR.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: const Text(
            'Done',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
          ),
        ),
      );
    } else if (_step == 0) {
      child = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) _errorText(),
          SizedBox(
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _loadingCtx ? null : _next,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: const Text(
                'Next: Verify',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: SR.accent,
                foregroundColor: SR.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      );
    } else {
      child = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) _errorText(),
          _confirmButton(widget.customers.length),
          const SizedBox(height: 6),
          Text(
            _countMs != null
                ? 'Tap the button to cancel'
                : 'A 3-second countdown starts when you tap send — you can cancel it.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: SR.inkFaint),
          ),
        ],
      );
    }
    return Container(
      decoration: const BoxDecoration(
        color: SR.white,
        border: Border(top: BorderSide(color: SR.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: child,
        ),
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: SR.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: SR.border),
    ),
    child: child,
  );

  // ── form ────────────────────────────────────────────────────────────────
  Widget _formView() {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _livePreview(),
        const SizedBox(height: 16),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label('Title'),
              TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: SR.input(hint: 'Enter title'),
              ),
              const SizedBox(height: 12),
              _label('Message'),
              TextField(
                controller: _content,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: SR.input(hint: 'Enter message'),
              ),
              const SizedBox(height: 12),
              _label('Product (optional)'),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _pickProduct,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: SR.field,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.inventory_2_rounded,
                        size: 18,
                        color: SR.inkSoft,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _product == null
                              ? 'Select a product'
                              : _product!.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                _product == null
                                    ? FontWeight.w500
                                    : FontWeight.w700,
                            color: _product == null ? SR.inkFaint : SR.ink,
                          ),
                        ),
                      ),
                      if (_product != null)
                        GestureDetector(
                          onTap: () => setState(() => _product = null),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: SR.inkSoft,
                          ),
                        )
                      else
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: SR.inkSoft,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _label('Image (optional)'),
              _imageTile(),
            ],
          ),
        ),
      ],
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  // STEP INDICATOR · LIVE PREVIEW · VERIFY & SEND
  // ═════════════════════════════════════════════════════════════════════════

  /// "Live preview" block shown while composing (updates on every keystroke).
  Widget _livePreview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _label('Live preview'),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _chip(Icons.circle, 'LIVE', color: SR.success),
            ),
          ],
        ),
        _previewCard(),
      ],
    );
  }

  /// A phone-notification look-alike built from the current title, message,
  /// image and product.
  Widget _previewCard() {
    final title = _title.text.trim();
    final body = _content.text.trim();
    final app =
        _businessType.isEmpty ? 'NOTIFICATION' : _businessType.toUpperCase();

    Widget? image;
    if (_imgBytes != null) {
      image = Image.memory(_imgBytes!, fit: BoxFit.cover);
    } else if (_existingImage != null) {
      image = Image.network(
        _existingImage!,
        fit: BoxFit.cover,
        errorBuilder:
            (_, __, ___) => Container(
              color: SR.border,
              child: const Center(
                child: Icon(
                  Icons.image_not_supported_rounded,
                  color: SR.inkFaint,
                ),
              ),
            ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SR.field,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: SR.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: SR.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // same brand logo the notification dashboard uses
                if (_businessType.isNotEmpty)
                  AppLogoAvatar(app: _businessType, size: 22)
                else
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: SR.accent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(
                      Icons.notifications_rounded,
                      size: 13,
                      color: SR.white,
                    ),
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    app,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w800,
                      color: SR.inkSoft,
                    ),
                  ),
                ),
                const Text(
                  'now',
                  style: TextStyle(fontSize: 10.5, color: SR.inkFaint),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title.isEmpty ? 'Notification title' : title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: title.isEmpty ? SR.inkFaint : SR.ink,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              body.isEmpty ? 'Your message will appear here' : body,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: body.isEmpty ? SR.inkFaint : SR.inkSoft,
              ),
            ),
            if (image != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  height: 140,
                  width: double.infinity,
                  child: image,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Who will receive it: count, tiers, filter statement / conditions.
  Widget _audienceSummary() {
    final cs = widget.customers;
    final n = cs.length;
    final total = widget.audienceTotal;
    final tiers = <String, int>{};
    for (final c in cs) {
      final k = (c.groupName ?? '').trim();
      if (k.isNotEmpty) tiers[k] = (tiers[k] ?? 0) + 1;
    }
    final noApp = cs.where((c) => c.appInstalled == false).length;
    final st = widget.statement;
    final headline =
        (st != null && st.headline.isNotEmpty)
            ? st.headline
            : widget.filterStatement;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: SR.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SR.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$n',
                style: const TextStyle(
                  fontSize: 30,
                  height: 1,
                  fontWeight: FontWeight.w900,
                  color: SR.ink,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    n == 1
                        ? 'customer will receive this'
                        : 'customers will receive this',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: SR.inkSoft,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (total != null && total > n) ...[
            const SizedBox(height: 4),
            Text(
              'Selected $n of $total in the matched audience',
              style: const TextStyle(fontSize: 11.5, color: SR.inkSoft),
            ),
          ],
          if (tiers.isNotEmpty || noApp > 0) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in tiers.entries)
                  _chip(
                    Icons.group_rounded,
                    '${e.key} · ${e.value}',
                    color: SR.accentDeep,
                  ),
                if (noApp > 0)
                  _chip(
                    Icons.phonelink_erase_rounded,
                    '$noApp without app',
                    color: SR.amber,
                  ),
              ],
            ),
          ],
          if (headline.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              headline,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: SR.ink,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Section title with a small "Edit" action on the right.
  Widget _sectionTitle(String text, VoidCallback onEdit) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 2),
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: SR.inkSoft,
                ),
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: _sending ? null : onEdit,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.edit_rounded,
                    size: 14,
                    color: _sending ? SR.inkFaint : SR.accent,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Edit',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: _sending ? SR.inkFaint : SR.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Step 2 — Verify & send.
  Widget _verifyView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _sectionTitle('Audience', _editAudience),
        _audienceSummary(),
        const SizedBox(height: 16),
        _sectionTitle('Content preview', _editContent),
        _previewCard(),
      ],
    );
  }

  /// Send button → 3-second countdown (with progress) → sends.
  Widget _confirmButton(int n) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    // sending / uploading
    if (_sending) {
      return SizedBox(
        height: 52,
        child: ElevatedButton.icon(
          onPressed: null,
          icon: const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: SR.white),
          ),
          label: Text(
            _stage,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
          ),
          style: ElevatedButton.styleFrom(
            disabledBackgroundColor: SR.accent,
            disabledForegroundColor: SR.white,
            elevation: 0,
            shape: shape,
          ),
        ),
      );
    }

    // countdown running
    final ms = _countMs;
    if (ms != null) {
      final left = ((_countdownMs - ms) / 1000).ceil().clamp(1, 3);
      final frac = (ms / _countdownMs).clamp(0.0, 1.0);
      return SizedBox(
        height: 52,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(color: SR.ink),
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: frac,
                  heightFactor: 1,
                  child: Container(color: SR.accent),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _cancelCountdown,
                  child: Center(
                    child: Text(
                      'Sending in $left…  Tap to cancel',
                      style: const TextStyle(
                        color: SR.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // idle
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: _loadingCtx ? null : _startCountdown,
        icon: const Icon(Icons.send_rounded, size: 18),
        label: Text(
          widget.resend != null ? 'Resend to $n' : 'Send notification to $n',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: SR.accent,
          foregroundColor: SR.white,
          elevation: 0,
          shape: shape,
        ),
      ),
    );
  }

  Widget _businessBadge() {
    final missing = !_loadingCtx && _businessType.isEmpty;
    final color = missing ? SR.danger : SR.accent;
    final text = _loadingCtx ? '…' : (missing ? 'No business' : _businessType);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.storefront_rounded, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6, left: 2),
    child: Text(
      t,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: SR.inkSoft,
      ),
    ),
  );

  Widget _chip(IconData i, String t, {Color color = SR.inkSoft}) =>
      _Badge(icon: i, text: t, color: color, soft: true);

  // ── result ──────────────────────────────────────────────────────────────
  Widget _resultView(SrSendResult r) {
    final ok = r.failed == 0;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
      children: [
        Center(
          child: Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: ok ? SR.successSoft : SR.warningSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              ok ? Icons.check_rounded : Icons.warning_amber_rounded,
              size: 36,
              color: ok ? SR.success : SR.amber,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            ok ? 'Notification sent' : 'Sent with some failures',
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: SR.ink,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            r.message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: SR.inkSoft),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: SR.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: SR.border),
          ),
          child: Row(
            children: [
              _Metric(label: 'Users', value: '${r.totalUsers}'),
              Container(width: 1, height: 28, color: SR.border),
              _Metric(
                label: 'Success',
                value: '${r.successful}',
                color: SR.success,
              ),
              Container(width: 1, height: 28, color: SR.border),
              _Metric(
                label: 'Failed',
                value: '${r.failed}',
                color: r.failed > 0 ? SR.danger : SR.ink,
              ),
              Container(width: 1, height: 28, color: SR.border),
              _Metric(label: 'FCM sent', value: '${r.fcmSent}'),
            ],
          ),
        ),
        if (r.batchId != null) ...[
          const SizedBox(height: 10),
          Center(
            child: GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: r.batchId!));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Batch ID copied'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              child: Text(
                'Batch ${r.batchId}',
                style: const TextStyle(fontSize: 11, color: SR.inkFaint),
              ),
            ),
          ),
        ],
        if (r.failures.isNotEmpty) ...[
          const SizedBox(height: 14),
          for (final f in r.failures.take(10))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• ${f.userName}: ${f.message}',
                style: const TextStyle(fontSize: 12, color: SR.danger),
              ),
            ),
        ],
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 8 — PRODUCT PICKER (searchable, paginated)
// ═══════════════════════════════════════════════════════════════════════════

class _ProductPickerSheet extends StatefulWidget {
  final SmartReachNotifyApi api;
  final SrProduct? selected;
  const _ProductPickerSheet({required this.api, this.selected});

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final List<SrProduct> _items = [];
  Timer? _debounce;
  int _page = 1;
  int _rid = 0; // bumps on every reset so stale responses are dropped
  bool _hasMore = true;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  // filters
  String _orderType = 'Regular Order';
  String _type = '';
  SrLookup? _category;

  bool get _filtersDirty =>
      _orderType != 'Regular Order' || _type.isNotEmpty || _category != null;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 200 &&
          _hasMore &&
          !_loading &&
          !_loadingMore) {
        _load();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => _load(reset: true),
    );
  }

  Future<void> _load({bool reset = false}) async {
    final term = _search.text.trim();
    final rid = reset ? ++_rid : _rid;
    setState(() {
      if (reset) {
        _page = 1;
        _items.clear();
        _hasMore = true;
        _loading = true;
      } else {
        _loadingMore = true;
      }
      _error = null;
    });
    try {
      final (list, more) = await widget.api.fetchProducts(
        search: term,
        page: _page,
        orderType: _orderType,
        type: _type,
        categoryId: _category?.id ?? '',
      );
      if (!mounted || rid != _rid) return; // stale response
      setState(() {
        _items.addAll(list);
        _hasMore = more;
        _page += 1;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        height: mq.size.height * 0.8,
        decoration: const BoxDecoration(
          color: SR.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: SR.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: _onSearch,
                decoration: SR.input(
                  hint: 'Search products',
                  icon: Icons.search_rounded,
                ),
              ),
            ),
            _filters(),
            Expanded(child: _list()),
          ],
        ),
      ),
    );
  }

  Widget _fchip(String label, bool on, VoidCallback tap, {IconData? icon}) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: on ? SR.accent : SR.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: on ? SR.accent : SR.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: on ? SR.white : SR.inkSoft),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: on ? SR.white : SR.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filters() {
    void apply(VoidCallback f) {
      setState(f);
      _load(reset: true);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // row 1 — product type
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _fchip('All', _type.isEmpty, () => apply(() => _type = '')),
                for (final t in const ['Regular', 'Deals', 'Package', 'Combo'])
                  _fchip(t, _type == t, () => apply(() => _type = t)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // row 2 — order type, category, reset
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final o in const ['Regular Order', 'Preorder'])
                  _fchip(o, _orderType == o, () => apply(() => _orderType = o)),
                _fchip(
                  _category?.label ?? 'Category',
                  _category != null,
                  _pickCategory,
                  icon: Icons.category_rounded,
                ),
                if (_filtersDirty)
                  _fchip(
                    'Reset',
                    false,
                    () => apply(() {
                      _orderType = 'Regular Order';
                      _type = '';
                      _category = null;
                    }),
                    icon: Icons.refresh_rounded,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickCategory() async {
    FocusScope.of(context).unfocus();
    final c = await showModalBottomSheet<SrLookup>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => _CategoryPickerSheet(api: widget.api, selected: _category),
    );
    if (c == null || !mounted) return;
    setState(() => _category = c.id.isEmpty ? null : c); // empty id = "All"
    _load(reset: true);
  }

  Widget _list() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: SR.accent));
    }
    if (_error != null && _items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              style: const TextStyle(color: SR.danger, fontSize: 13),
            ),
            TextButton(
              onPressed: () => _load(reset: true),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(
        child: Text('No products found', style: TextStyle(color: SR.inkSoft)),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      itemCount: _items.length + (_loadingMore ? 1 : 0),
      itemBuilder: (_, i) {
        if (i >= _items.length) {
          return const Padding(
            padding: EdgeInsets.all(14),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: SR.accent,
                ),
              ),
            ),
          );
        }
        final p = _items[i];
        final sel = p.id == widget.selected?.id;
        final hasMrp = p.mrp != null && p.price != null && p.mrp! > p.price!;
        return InkWell(
          onTap: () => Navigator.pop(context, p),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: SR.border, width: 0.8)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (sel)
                  const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: SR.accent,
                      size: 20,
                    ),
                  ),
                // name — takes the remaining width
                Expanded(
                  child: Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: SR.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // price — right: native price big, MRP struck-through under it
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _price(p.price),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: SR.success,
                      ),
                    ),
                    if (hasMrp)
                      Text(
                        _price(p.mrp),
                        style: const TextStyle(
                          fontSize: 12,
                          color: SR.inkFaint,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// ₹ with Indian grouping; keeps paise when the price isn't a whole number.
  String _price(double? v) {
    if (v == null) return '—';
    final whole = v.truncate();
    final paise = ((v - whole) * 100).round();
    if (paise == 0 || paise == 100)
      return srMoney(paise == 100 ? whole + 1 : whole);
    return '${srMoney(whole)}.${paise.toString().padLeft(2, '0')}';
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SECTION 9 — CATEGORY PICKER (product filter)
// ═══════════════════════════════════════════════════════════════════════════

class _CategoryPickerSheet extends StatefulWidget {
  final SmartReachNotifyApi api;
  final SrLookup? selected;
  const _CategoryPickerSheet({required this.api, this.selected});

  @override
  State<_CategoryPickerSheet> createState() => _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends State<_CategoryPickerSheet> {
  List<SrLookup> _all = [];
  String _q = '';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.api
        .fetchCategories()
        .then((l) {
          if (mounted)
            setState(() {
              _all = l;
              _loading = false;
            });
        })
        .catchError((e) {
          if (mounted)
            setState(() {
              _error = 'Could not load categories';
              _loading = false;
            });
        });
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final list =
        _q.isEmpty
            ? _all
            : _all.where((c) => c.label.toLowerCase().contains(_q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        height: mq.size.height * 0.7,
        decoration: const BoxDecoration(
          color: SR.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: SR.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: TextField(
                onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
                decoration: SR.input(
                  hint: 'Search categories',
                  icon: Icons.search_rounded,
                ),
              ),
            ),
            Expanded(
              child:
                  _loading
                      ? const Center(
                        child: CircularProgressIndicator(color: SR.accent),
                      )
                      : _error != null
                      ? Center(
                        child: Text(
                          _error!,
                          style: const TextStyle(color: SR.danger),
                        ),
                      )
                      : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                        children: [
                          ListTile(
                            title: const Text('All categories'),
                            trailing:
                                widget.selected == null
                                    ? const Icon(
                                      Icons.check_rounded,
                                      color: SR.accent,
                                    )
                                    : null,
                            onTap:
                                () => Navigator.pop(
                                  context,
                                  const SrLookup(id: '', label: 'All'),
                                ),
                          ),
                          for (final c in list)
                            ListTile(
                              title: Text(c.label),
                              trailing:
                                  c.id == widget.selected?.id
                                      ? const Icon(
                                        Icons.check_rounded,
                                        color: SR.accent,
                                      )
                                      : null,
                              onTap: () => Navigator.pop(context, c),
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
// CAMPAIGN FLOW — used when currentType == 'campaign'
// (Existing / New campaign sheet → insert_smart_reach_customers → result)
// Ported from the Sales Intelligence report screen.
// ═══════════════════════════════════════════════════════════════════════════

/// One skipped customer row from a campaign-assignment response, e.g.
/// {"reason": "already assigned to this campaign", "user_id": "TFMU_00001058"}.
class SrSkippedRow {
  final String userId;
  final String reason;

  const SrSkippedRow({required this.userId, required this.reason});

  factory SrSkippedRow.fromJson(Map<String, dynamic> j) => SrSkippedRow(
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
class SrCampaignResult {
  final String campaignName;
  final String? campaignId;
  final String? campaignStatus;
  final String? fromDate;
  final String? toDate;
  final int received;
  final int newlyAssigned;
  final int skipped;
  final List<SrSkippedRow> skippedRows;

  const SrCampaignResult({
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

  factory SrCampaignResult.fromContent(
    Map<String, dynamic> content, {
    required String fallbackName,
    required int fallbackCount,
  }) {
    final campaign = content['campaign'] as Map?;
    final summary = content['summary'] as Map?;
    int _asInt(dynamic v, int fallback) =>
        v == null ? fallback : (int.tryParse(v.toString()) ?? fallback);
    return SrCampaignResult(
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
                    (e) => SrSkippedRow.fromJson(Map<String, dynamic>.from(e)),
                  )
                  .toList()
              : const [],
    );
  }
}

/// One row from `get_smart_reach_campaigns`.
class SrCampaignOption {
  final String id;
  final String name;
  final String? fromDate;
  final String? toDate;
  final String? status;

  const SrCampaignOption({
    required this.id,
    required this.name,
    this.fromDate,
    this.toDate,
    this.status,
  });

  factory SrCampaignOption.fromJson(Map<String, dynamic> j) => SrCampaignOption(
    id: (j['campaign_id'] ?? '').toString(),
    name: (j['campaign_name'] ?? 'Untitled campaign').toString(),
    fromDate: j['from_date']?.toString(),
    toDate: j['to_date']?.toString(),
    status: j['status']?.toString(),
  );
}

enum _SrCampaignMode { existing, fresh }

class SmartReachCampaignScreen extends StatefulWidget {
  final ApiService api;
  final List<SmartReachCustomer> customers;

  /// Full page. Pops with the [SrCampaignResult] on success (null if the
  /// user just goes back).
  const SmartReachCampaignScreen({
    super.key,
    required this.api,
    required this.customers,
  });

  @override
  State<SmartReachCampaignScreen> createState() =>
      _SmartReachCampaignScreenState();
}

const List<String> _srMonthAbbr = [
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
String _srPrettyDate(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '—';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return '${parsed.day} ${_srMonthAbbr[parsed.month - 1]} ${parsed.year}';
}

class _SmartReachCampaignScreenState extends State<SmartReachCampaignScreen> {
  _SrCampaignMode _mode = _SrCampaignMode.existing;

  // existing-campaign picker
  bool _loadingCampaigns = true;
  String? _campaignsError;
  List<SrCampaignOption> _campaigns = [];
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
                (e) => SrCampaignOption.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList();
      setState(() {
        _campaigns = list;
        _loadingCampaigns = false;
        if (list.isEmpty) _mode = _SrCampaignMode.fresh;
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
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: SR.accent),
            ),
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
    if (_mode == _SrCampaignMode.existing) {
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

    final customersPayload =
        widget.customers
            .map((u) => <String, dynamic>{...u.raw, 'user_id': u.userId})
            .toList();

    final vcon = <String, dynamic>{
      if (_mode == _SrCampaignMode.existing)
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

      final result = SrCampaignResult.fromContent(
        content,
        fallbackName: _nameCtrl.text.trim(),
        fallbackCount: widget.customers.length,
      );

      Navigator.of(context).pop(result); // back to the audience screen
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
    final n = widget.customers.length;
    return WillPopScope(
      onWillPop: () async => !_submitting,
      child: Scaffold(
        backgroundColor: SR.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // ── page header ─────────────────────────────────────────
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                decoration: const BoxDecoration(
                  color: SR.white,
                  border: Border(bottom: BorderSide(color: SR.border)),
                ),
                child: Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap:
                          _submitting
                              ? null
                              : () => Navigator.maybePop(context),
                      child: Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: SR.field,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.arrow_back_rounded,
                          size: 20,
                          color: SR.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [SR.accent, SR.violet],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.campaign_rounded,
                        color: SR.white,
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
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: SR.ink,
                            ),
                          ),
                          Text(
                            '$n customer${n == 1 ? '' : 's'} selected',
                            style: const TextStyle(
                              fontSize: 12,
                              color: SR.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // ── body ────────────────────────────────────────────────
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    // mode toggle
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: SR.field,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _SrModeTab(
                              label: 'Existing Campaign',
                              icon: Icons.folder_shared_rounded,
                              selected: _mode == _SrCampaignMode.existing,
                              onTap:
                                  () => setState(
                                    () => _mode = _SrCampaignMode.existing,
                                  ),
                            ),
                          ),
                          Expanded(
                            child: _SrModeTab(
                              label: 'New Campaign',
                              icon: Icons.add_circle_rounded,
                              selected: _mode == _SrCampaignMode.fresh,
                              onTap:
                                  () => setState(
                                    () => _mode = _SrCampaignMode.fresh,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: SR.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: SR.border),
                      ),
                      child:
                          _mode == _SrCampaignMode.existing
                              ? _buildExistingPicker()
                              : _buildNewCampaignForm(),
                    ),
                    if (_submitError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: SR.dangerSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 16,
                              color: SR.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _submitError!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: SR.danger,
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
            ],
          ),
        ),
        // ── pinned submit bar ───────────────────────────────────────
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: SR.white,
            border: Border(top: BorderSide(color: SR.border)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _canSubmit ? _submit : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: SR.accent,
                    disabledBackgroundColor: SR.inkFaint,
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
                              color: SR.white,
                            ),
                          )
                          : Text(
                            _mode == _SrCampaignMode.existing
                                ? 'Add to Campaign'
                                : 'Create Campaign',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: SR.white,
                            ),
                          ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExistingPicker() {
    if (_loadingCampaigns) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: CircularProgressIndicator(strokeWidth: 2.4, color: SR.accent),
        ),
      );
    }
    if (_campaignsError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            const Icon(Icons.error_outline_rounded, color: SR.danger, size: 28),
            const SizedBox(height: 8),
            Text(
              _campaignsError!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: SR.inkSoft),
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
            const Icon(Icons.inbox_rounded, color: SR.inkFaint, size: 30),
            const SizedBox(height: 8),
            const Text(
              'No campaigns yet',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: SR.ink,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Switch to "New Campaign" to create one',
              style: TextStyle(fontSize: 12, color: SR.inkSoft),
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
                    color: selected ? SR.accentSoft : SR.field,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected ? SR.accent : Colors.transparent,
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
                        color: selected ? SR.accent : SR.inkFaint,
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
                                color: SR.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if (c.fromDate != null && c.toDate != null)
                                  '${_srPrettyDate(c.fromDate)} → ${_srPrettyDate(c.toDate)}',
                                if (c.status != null) c.status!.toUpperCase(),
                              ].join('  ·  '),
                              style: const TextStyle(
                                fontSize: 11,
                                color: SR.inkSoft,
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
        const _SrFieldLabel('Campaign Name'),
        const SizedBox(height: 6),
        TextField(
          controller: _nameCtrl,
          onChanged: (_) => setState(() {}),
          decoration: _inputDecoration('e.g. Erode Winback - August'),
          style: const TextStyle(fontSize: 13.5, color: SR.ink),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _SrDateField(
                label: 'From Date',
                date: _fromDate,
                onTap: () => _pickDate(isFrom: true),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SrDateField(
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
    hintStyle: const TextStyle(color: SR.inkFaint, fontSize: 13),
    filled: true,
    fillColor: SR.field,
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
      borderSide: const BorderSide(color: SR.accent, width: 1.4),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────
// CAMPAIGN RESULT POPUP — received / newly assigned / skipped summary
// ─────────────────────────────────────────────────────────────────────────
class SrCampaignResultDialog extends StatelessWidget {
  final SrCampaignResult result;

  const SrCampaignResultDialog({required this.result});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: SR.white,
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
                      color: SR.successSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: SR.success,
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
                            color: SR.ink,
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
                            color: SR.inkSoft,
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
                        color: SR.inkFaint,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _SrResultStat(
                      label: 'Received',
                      value: result.received,
                      color: SR.accentDeep,
                      background: SR.accentSoft,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SrResultStat(
                      label: 'Newly Assigned',
                      value: result.newlyAssigned,
                      color: SR.success,
                      background: SR.successSoft,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SrResultStat(
                      label: 'Skipped',
                      value: result.skipped,
                      color: SR.warning,
                      background: SR.warningSoft,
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
                    color: SR.inkSoft,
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
                              color: SR.warningSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.info_outline_rounded,
                                  size: 14,
                                  color: SR.warning,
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
                                          color: SR.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        row.reason,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w500,
                                          color: SR.inkSoft,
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
                    backgroundColor: SR.accent,
                    foregroundColor: SR.white,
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

class _SrResultStat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final Color background;

  const _SrResultStat({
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

class _SrModeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SrModeTab({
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
          color: selected ? SR.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected ? [SR.shadow(opacity: 0.08)] : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: selected ? SR.accent : SR.inkSoft),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: selected ? SR.accent : SR.inkSoft,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SrFieldLabel extends StatelessWidget {
  final String text;
  const _SrFieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: SR.inkSoft,
      ),
    );
  }
}

class _SrDateField extends StatelessWidget {
  final String label;
  final DateTime date;
  final VoidCallback onTap;

  const _SrDateField({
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
        _SrFieldLabel(label),
        const SizedBox(height: 6),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: SR.field,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 14,
                  color: SR.inkSoft,
                ),
                const SizedBox(width: 8),
                Text(
                  _fmt(date),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: SR.ink,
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
