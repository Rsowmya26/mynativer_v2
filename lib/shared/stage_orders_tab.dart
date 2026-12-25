// lib/shared/stage_orders_tab.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// STAGE ORDERS TAB (shared)
//
// One reusable tab that shows "orders which have crossed a given stage",
// backed by the single `get_orders_crossed_stage` API. Every screen that
// needs this (Packing → "Packed", Packing Approval → "Packing Approval",
// Delivery Grouping → "Delivery Grouping", ...) just drops in:
//
//   StageOrdersTab(stageName: 'Packing Approval')
//
// as one of its TabBarView children. Same API, same UI/colors everywhere —
// only the `stage_name` value sent to the API (and shown as the stage badge)
// changes.
//
// API used:
//   • get_orders_crossed_stage  → vcon: { stage_name, from_date, to_date,
//                                          filter_type, page, per_page, search? }
//
// NOTE on behavior vs. the original per-screen copies:
//   The old copies only fetched once you switched to that tab (lazy-load).
//   This shared widget fetches as soon as it's built (i.e. as soon as the
//   screen opens), which is simpler and keeps every host screen identical.
//   If you need true lazy-loading again later, wrap this widget in a
//   `Visibility`/`AutomaticKeepAliveClientMixin` combo at the call site.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../screens/LiveOrders/live_order_detail_screen.dart';

/// Price rule: always 2 decimals (rounded) + Indian digit grouping.
/// 5 -> 5.00 | 1234.5 -> 1,234.50 | 100000 -> 1,00,000.00 | 12345678.9 -> 1,23,45,678.90
String _formatPrice(double value) {
  if (value.isNaN || value.isInfinite) return '0.00';
  final negative = value < 0;
  final parts = value.abs().toStringAsFixed(2).split('.');
  final intPart = parts[0];
  final decPart = parts[1];

  String grouped;
  if (intPart.length <= 3) {
    grouped = intPart;
  } else {
    final last3 = intPart.substring(intPart.length - 3);
    var rest = intPart.substring(0, intPart.length - 3);
    final chunks = <String>[];
    while (rest.length > 2) {
      chunks.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) chunks.insert(0, rest);
    grouped = '${chunks.join(',')},$last3';
  }
  return '${negative ? '-' : ''}$grouped.$decPart';
}

// ─── Design tokens (self-contained — same look regardless of host screen) ────
// Blue theme — matches the Payment Approval / Packing screens.
const Color _kBg = Color(0xFFF5F7FB);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kInk = Color(0xFF111318);
const Color _kSubtext = Color(0xFF6B7280);
const Color _kBorder = Color(0xFFE4E8F0);
const Color _kPrimary = Color(0xFF3B6FFF);
const Color _kPrimarySoft = Color(0xFFEAEEFF);
const Color _kDanger = Color(0xFFEF4444);

const double _kFilterFieldHeight = 44;

// ─── Shared navigation helper ─────────────────────────────────────────────
// Opens the full order detail screen, read-only. Used from every host
// screen's crossed-stage card so a staff member can see items, tracking,
// and contact actions, without Approve/Reject/Edit/Assign controls (those
// only make sense from the Live Orders screen itself).
void openOrderDetailReadOnly(BuildContext context, String guoruId) {
  if (guoruId.isEmpty) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder:
          (_) => LiveOrderDetailScreen(
            guoruId: guoruId,
            mode: OrderDetailMode.readOnly,
          ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS — get_orders_crossed_stage response
// ─────────────────────────────────────────────────────────────────────────────

class CrossedStageOrdersSummary {
  final int ordersTotal;
  final int ordersToday;
  final int unpaidTotal;
  final int paidTotal;
  final int deliveredTotal;

  const CrossedStageOrdersSummary({
    this.ordersTotal = 0,
    this.ordersToday = 0,
    this.unpaidTotal = 0,
    this.paidTotal = 0,
    this.deliveredTotal = 0,
  });

  factory CrossedStageOrdersSummary.fromJson(Map<String, dynamic> j) =>
      CrossedStageOrdersSummary(
        ordersTotal: (j['orders_total'] as num?)?.toInt() ?? 0,
        ordersToday: (j['orders_today'] as num?)?.toInt() ?? 0,
        unpaidTotal: (j['unpaid_total'] as num?)?.toInt() ?? 0,
        paidTotal: (j['paid_total'] as num?)?.toInt() ?? 0,
        deliveredTotal: (j['delivered_total'] as num?)?.toInt() ?? 0,
      );
}

class CrossedStageOrder {
  final String guoruId;
  final String userId;
  final String userName;
  final String deliveryDate;
  final String deliverySlot;
  final String noon;
  final String orderPlacedOn;
  final String mobileNumber;
  final String alterMobileNumber;
  final String address;
  final String area;
  final String city;
  final String pincode;
  final String clusterName;
  final String latLong;
  final String teamId;
  final String teamName;
  final String orderSource;
  final int itemsCount;
  final double orderValue;
  final String orderType;
  final String transactionId;
  final String paymentMode;
  final String paymentStatus;
  final bool isDelivered;
  final String deliveryClusterId;
  final String deliveryClusterName;
  final String deliveryPersonId;
  final String deliveryPersonName;
  final List<String> stagesCrossed;

  const CrossedStageOrder({
    required this.guoruId,
    required this.userId,
    required this.userName,
    required this.deliveryDate,
    required this.deliverySlot,
    required this.noon,
    required this.orderPlacedOn,
    required this.mobileNumber,
    required this.alterMobileNumber,
    required this.address,
    required this.area,
    required this.city,
    required this.pincode,
    required this.clusterName,
    required this.latLong,
    required this.teamId,
    required this.teamName,
    required this.orderSource,
    required this.itemsCount,
    required this.orderValue,
    required this.orderType,
    required this.transactionId,
    required this.paymentMode,
    required this.paymentStatus,
    required this.isDelivered,
    required this.deliveryClusterId,
    required this.deliveryClusterName,
    required this.deliveryPersonId,
    required this.deliveryPersonName,
    required this.stagesCrossed,
  });

  factory CrossedStageOrder.fromJson(Map<String, dynamic> j) =>
      CrossedStageOrder(
        guoruId: j['guoru_id']?.toString() ?? '',
        userId: j['user_id']?.toString() ?? '',
        userName: j['user_name']?.toString() ?? '',
        deliveryDate: j['delivery_date']?.toString() ?? '',
        deliverySlot: j['delivery_slot']?.toString() ?? '',
        noon: j['noon']?.toString() ?? '',
        orderPlacedOn: j['order_placed_on']?.toString() ?? '',
        mobileNumber: j['mobile_number']?.toString() ?? '',
        alterMobileNumber: j['alter_mobile_number']?.toString() ?? '',
        address: j['address']?.toString() ?? '',
        area: j['area']?.toString() ?? '',
        city: j['city']?.toString() ?? '',
        pincode: j['pincode']?.toString() ?? '',
        clusterName: j['cluster_name']?.toString() ?? '',
        latLong: j['lat_long']?.toString() ?? '',
        teamId: j['team_id']?.toString() ?? '',
        teamName: j['team_name']?.toString() ?? '',
        orderSource: j['order_source']?.toString() ?? '',
        itemsCount: (j['items_count'] as num?)?.toInt() ?? 0,
        orderValue: (j['order_value'] as num?)?.toDouble() ?? 0.0,
        orderType: j['order_type']?.toString() ?? '',
        transactionId: j['transaction_id']?.toString() ?? '',
        paymentMode: j['payment_mode']?.toString() ?? '',
        paymentStatus: j['payment_status']?.toString() ?? 'unpaid',
        isDelivered: j['is_delivered'] == true,
        deliveryClusterId: j['delivery_cluster_id']?.toString() ?? '',
        deliveryClusterName: j['delivery_cluster_name']?.toString() ?? '',
        deliveryPersonId: j['delivery_person_id']?.toString() ?? '',
        deliveryPersonName: j['delivery_person_name']?.toString() ?? '',
        stagesCrossed:
            (j['stages_crossed'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
      );

  bool get hasDeliveryPerson => deliveryPersonId.isNotEmpty;
  bool get isStaffOrder => orderSource.toLowerCase().contains('staff');
  String get currentStage => stagesCrossed.isNotEmpty ? stagesCrossed.last : '';

  // ── Same stage → color map used on the Live Orders screen ────────────────
  // Kept in sync with live_orders_list_screen.dart's stage list/colors —
  // if a new stage is added there, add it here too.
  static const Map<String, Color> stageColors = {
    'Order Placed': Color(0xFF2563EB),
    'Order Approval': Color(0xFF4F46E5),
    'Packed': Color(0xFF0F766E),
    'Packing Approval': Color(0xFF7C3AED),
    'Delivery Grouping': Color(0xFF0891B2),
    'Delivery Approval': Color(0xFF6D28D9),
    'Payment Received': Color(0xFF16A34A),
    'Payment Approval': Color(0xFF059669),
    'Delivered': Color(0xFF15803D),
    'Billed': Color(0xFF475569),
    'Canceled': Color(0xFFDC2626),
  };
  Color get stageColor => stageColors[currentStage] ?? const Color(0xFF6B7280);

  Color get orderTypeColor {
    switch (orderType.toLowerCase()) {
      case 'unintercepted':
        return const Color(0xFFEF4444);
      case 'intercepted':
        return const Color(0xFFF59E0B);
      case 'accepted':
        return const Color(0xFF10B981);
      case 'canceled':
        return const Color(0xFF6B7280);
      default:
        return const Color(0xFF3B6FFF);
    }
  }

  Color get paymentStatusColor =>
      paymentStatus.toLowerCase() == 'paid'
          ? const Color(0xFF16A34A)
          : const Color(0xFFDC2626);
}

// ─────────────────────────────────────────────────────────────────────────────
// WIDGET
// ─────────────────────────────────────────────────────────────────────────────

/// Drop this in as a TabBarView child (or anywhere) to show orders that have
/// crossed [stageName]. That's the only thing that changes between screens —
/// everything else (API, filters, card UI, pagination) is shared.
class StageOrdersTab extends StatefulWidget {
  /// The stage value sent as `stage_name` to `get_orders_crossed_stage`,
  /// e.g. 'Packed', 'Packing Approval', 'Delivery Grouping'.
  final String stageName;

  /// Fixed `filter_type` sent with every request. Defaults to 'all'
  /// (all | unintercepted | intercepted | accepted | canceled).
  final String filterType;

  const StageOrdersTab({
    super.key,
    required this.stageName,
    this.filterType = 'all',
  });

  @override
  State<StageOrdersTab> createState() => _StageOrdersTabState();
}

class _StageOrdersTabState extends State<StageOrdersTab> {
  final _api = ApiService();
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();

  int _page = 1;
  static const int _perPage = 50;
  int _totalRecords = 0;
  bool _hasNextPage = false;

  List<CrossedStageOrder> _orders = [];
  CrossedStageOrdersSummary? _summary;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Date formatting ─────────────────────────────────────────────────────
  String _fmtApiDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static const List<String> _months = [
    '',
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

  String _fmtDisplayDate(DateTime d) {
    final yy = (d.year % 100).toString().padLeft(2, '0');
    return '${d.day.toString().padLeft(2, '0')} ${_months[d.month]} $yy';
  }

  // ── Fetch orders that crossed widget.stageName ──────────────────────────
  Future<void> _fetch({bool resetPage = true}) async {
    if (!mounted) return;
    if (resetPage) _page = 1;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final vcon = <String, dynamic>{
        'stage_name': widget.stageName,
        'from_date': _fmtApiDate(_fromDate),
        'to_date': _fmtApiDate(_toDate),
        'filter_type': widget.filterType,
        'page': _page,
        'per_page': _perPage,
      };
      final search = _searchCtrl.text.trim();
      if (search.isNotEmpty) vcon['search'] = search;

      final res = await _api.callApi(
        requestTag: 'get_orders_crossed_stage',
        vcon: vcon,
        requireAuth: true,
      );

      if (!mounted) return;
      final content = res['content'] as Map<String, dynamic>? ?? {};
      if (content['error'] == true) {
        setState(() {
          _error = content['message']?.toString() ?? 'Failed to load orders';
          _loading = false;
        });
        return;
      }

      final rawOrders = content['orders_list'] as List? ?? [];
      final rawSummary = content['summary'] as Map<String, dynamic>? ?? {};
      final pagination = content['pagination'] as Map<String, dynamic>? ?? {};

      final parsed =
          rawOrders
              .whereType<Map>()
              .map(
                (e) => CrossedStageOrder.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList();

      setState(() {
        if (resetPage) {
          _orders = parsed;
        } else {
          _orders.addAll(parsed);
        }
        _summary =
            rawSummary.isNotEmpty
                ? CrossedStageOrdersSummary.fromJson(rawSummary)
                : null;
        _totalRecords = pagination['total_records'] ?? _orders.length;
        _hasNextPage = pagination['has_next_page'] ?? false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _fetch);
  }

  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? _fromDate : _toDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: const ColorScheme.light(primary: _kPrimary),
            ),
            child: child!,
          ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_fromDate.isAfter(_toDate)) _toDate = picked;
      } else {
        _toDate = picked;
        if (_fromDate.isAfter(_toDate)) _fromDate = picked;
      }
    });
    _fetch();
  }

  void _shiftDate(bool isFrom, int days) {
    HapticFeedback.selectionClick();
    setState(() {
      if (isFrom) {
        _fromDate = _fromDate.add(Duration(days: days));
        if (_fromDate.isAfter(_toDate)) _toDate = _fromDate;
      } else {
        _toDate = _toDate.add(Duration(days: days));
        if (_toDate.isBefore(_fromDate)) _fromDate = _toDate;
      }
    });
    _fetch();
  }

  // ── Public: lets a host screen show a small AppBar spinner if it wants ──
  bool get isLoading => _loading;

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Column(children: [_buildFilterBar(), Expanded(child: _buildBody())]);
  }

  Widget _buildFilterBar() {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _dateField(
                  date: _fromDate,
                  onTap: () => _pickDate(true),
                  onPrev: () => _shiftDate(true, -1),
                  onNext: () => _shiftDate(true, 1),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _dateField(
                  date: _toDate,
                  onTap: () => _pickDate(false),
                  onPrev: () => _shiftDate(false, -1),
                  onNext: () => _shiftDate(false, 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _searchCtrl,
            style: const TextStyle(fontSize: 14, color: _kInk),
            decoration: InputDecoration(
              hintText: 'Search by name, order ID, mobile…',
              hintStyle: const TextStyle(color: _kSubtext, fontSize: 14),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: _kSubtext,
                size: 18,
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
                          setState(() {});
                          _fetch();
                        },
                      )
                      : null,
              filled: true,
              fillColor: _kBg,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _kBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _kBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _kPrimary, width: 1.5),
              ),
            ),
            onChanged: (v) {
              setState(() {});
              _onSearchChanged(v);
            },
            onSubmitted: (_) => _fetch(),
          ),
        ],
      ),
    );
  }

  Widget _dateField({
    required DateTime date,
    required VoidCallback onTap,
    required VoidCallback onPrev,
    required VoidCallback onNext,
  }) {
    return Container(
      height: _kFilterFieldHeight,
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Below this width there isn't room for the calendar icon too —
          // drop it and keep just the date so the field never overflows.
          final showCalendarIcon = constraints.maxWidth >= 118;

          return Row(
            children: [
              GestureDetector(
                onTap: onPrev,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.chevron_left_rounded,
                    size: 18,
                    color: _kPrimary,
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: onTap,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showCalendarIcon) ...[
                        const Icon(
                          Icons.calendar_today_rounded,
                          size: 12,
                          color: _kPrimary,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.center,
                          child: Text(
                            _fmtDisplayDate(date),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _kInk,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              GestureDetector(
                onTap: onNext,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: _kPrimary,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _orders.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: _kPrimary));
    }
    if (_error != null && _orders.isEmpty) {
      return _StageOrdersErrorState(message: _error!, onRetry: () => _fetch());
    }
    if (_orders.isEmpty) {
      return _StageOrdersEmptyState(
        rangeLabel:
            '${_fmtDisplayDate(_fromDate)} – ${_fmtDisplayDate(_toDate)}',
      );
    }
    return RefreshIndicator(
      color: _kPrimary,
      onRefresh: () => _fetch(),
      child: ListView.separated(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _orders.length + (_hasNextPage ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          if (i == _orders.length) return _buildLoadMore();
          final order = _orders[i];
          return CrossedStageOrderCard(
            order: order,
            onTap: () => openOrderDetailReadOnly(context, order.guoruId),
          );
        },
      ),
    );
  }

  Widget _buildLoadMore() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: GestureDetector(
        onTap: () {
          _page++;
          _fetch(resetPage: false);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: _kPrimarySoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kPrimary.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.expand_more_rounded, color: _kPrimary, size: 18),
              const SizedBox(width: 6),
              Text(
                'Load more (${_totalRecords - _orders.length} remaining)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _kPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EMPTY / ERROR STATES
// ─────────────────────────────────────────────────────────────────────────────

class _StageOrdersErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _StageOrdersErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _kDanger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: _kDanger,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Could not load orders',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _kSubtext),
            ),
            const SizedBox(height: 24),
            GestureDetector(
              onTap: onRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _kPrimary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: _kWhite, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: _kWhite,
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
}

class _StageOrdersEmptyState extends StatelessWidget {
  final String rangeLabel;
  const _StageOrdersEmptyState({required this.rangeLabel});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: _kPrimarySoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.inbox_rounded, color: _kPrimary, size: 36),
          ),
          const SizedBox(height: 16),
          const Text(
            'No orders found',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _kInk,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            rangeLabel,
            style: const TextStyle(fontSize: 13, color: _kSubtext),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ORDER CARD — same UI/colors as the Live Orders screen's order card, so
// cards look identical everywhere this tab is used.
// ─────────────────────────────────────────────────────────────────────────────

class CrossedStageOrderCard extends StatelessWidget {
  final CrossedStageOrder order;
  final VoidCallback onTap;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);

  const CrossedStageOrderCard({
    super.key,
    required this.order,
    required this.onTap,
  });

  /// Convert "YYYY-MM-DD" → "DD-MM-YYYY"  (date only)
  static String _fmtDDMMYYYY(String raw) {
    if (raw.isEmpty) return raw;
    try {
      final datePart = raw.split(' ').first;
      final parts = datePart.split('-');
      if (parts.length != 3) return raw;
      return '${parts[2]}-${parts[1]}-${parts[0]}';
    } catch (_) {
      return raw;
    }
  }

  /// Return the date + time + AM/PM portion from "YYYY-MM-DD HH:mm:ss AM"
  /// e.g. "2026-06-06 09:21:39 AM" → "06 Jun, 09:21 AM"
  static const List<String> _months = [
    '',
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

  static String _fmtDateTime(String raw) {
    if (raw.isEmpty) return '';
    try {
      final parts = raw.trim().split(' ');
      if (parts.isEmpty) return '';
      final dateParts = parts[0].split('-');
      if (dateParts.length != 3) return raw;
      final day = dateParts[2];
      final month = int.tryParse(dateParts[1]) ?? 0;
      final monthStr =
          (month >= 1 && month <= 12) ? _months[month] : dateParts[1];
      final time = _fmtTime(raw);
      return time.isNotEmpty ? '$day $monthStr, $time' : '$day $monthStr';
    } catch (_) {
      return raw;
    }
  }

  /// Return the time + AM/PM portion from "YYYY-MM-DD HH:mm:ss AM"
  /// e.g. "2026-06-06 09:21:39 AM" → "09:21 AM"
  static String _fmtTime(String raw) {
    if (raw.isEmpty) return '';
    try {
      final parts = raw.trim().split(' ');
      if (parts.length >= 3) {
        final timeParts = parts[1].split(':');
        final hhmm = '${timeParts[0]}:${timeParts[1]}';
        return '$hhmm ${parts[2]}';
      } else if (parts.length == 2) {
        final timeParts = parts[1].split(':');
        return '${timeParts[0]}:${timeParts[1]}';
      }
      return '';
    } catch (_) {
      return '';
    }
  }

  /// Display-only: hide the first 5 characters of the user ID
  /// (e.g. "TFMU_00002728" → "00002728").
  static String _displayUserId(String raw) =>
      raw.length > 5 ? raw.substring(5) : raw;

  @override
  Widget build(BuildContext context) {
    final isStaff = order.isStaffOrder;
    final isCancelled = order.orderType.toLowerCase() == 'canceled';
    final cardBg = isCancelled ? const Color(0xFFF3F4F6) : _white;
    final cardBorder =
        isCancelled
            ? const Color(0xFFD1D5DB)
            : isStaff
            ? const Color(0xFFE9D5FF)
            : _border;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cardBorder, width: 1),
          boxShadow: [
            BoxShadow(
              color: order.orderTypeColor.withOpacity(0.07),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── TOP HALF: User Details ─────────────────────────────
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Row 1: person icon | user name | stage
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.person_rounded,
                                      size: 14,
                                      color: _inkLight,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        order.userName,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: _ink,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (order.currentStage.isNotEmpty)
                                      Text(
                                        order.currentStage,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: order.stageColor,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                // Row 2: user ID | order placed on (date + time)
                                Row(
                                  children: [
                                    Expanded(
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.badge_outlined,
                                            size: 11,
                                            color: _inkLight,
                                          ),
                                          const SizedBox(width: 3),
                                          Expanded(
                                            child: Text(
                                              _displayUserId(order.userId),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                                color: _inkLight,
                                                fontFamily: 'monospace',
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_fmtDateTime(
                                      order.orderPlacedOn,
                                    ).isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      const Icon(
                                        Icons.access_time_rounded,
                                        size: 11,
                                        color: _inkLight,
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        _fmtDateTime(order.orderPlacedOn),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: _inkLight,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Row 3: Location | Mobile number
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_rounded,
                          size: 13,
                          color:
                              order.latLong.isNotEmpty
                                  ? const Color(0xFF34A853)
                                  : _inkLight,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: GestureDetector(
                            onTap:
                                order.latLong.isNotEmpty
                                    ? () async {
                                      final parts = order.latLong.split(',');
                                      final lat =
                                          parts.isNotEmpty
                                              ? parts[0].trim()
                                              : '';
                                      final lng =
                                          parts.length > 1
                                              ? parts[1].trim()
                                              : '';
                                      final nativeUri = Uri.parse(
                                        'geo:$lat,$lng?q=$lat,$lng',
                                      );
                                      final webUri = Uri.parse(
                                        'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                                      );
                                      try {
                                        await launchUrl(
                                          nativeUri,
                                          mode: LaunchMode.externalApplication,
                                        );
                                      } catch (_) {
                                        await launchUrl(
                                          webUri,
                                          mode: LaunchMode.externalApplication,
                                        );
                                      }
                                    }
                                    : null,
                            child: Text(
                              [
                                order.area,
                                order.city,
                              ].where((s) => s.isNotEmpty).join(', '),
                              style: TextStyle(
                                fontSize: 12,
                                color: _inkLight,
                                fontWeight:
                                    order.latLong.isNotEmpty
                                        ? FontWeight.w500
                                        : FontWeight.w400,
                                decoration: TextDecoration.none,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () async {
                            final uri = Uri(
                              scheme: 'tel',
                              path: order.mobileNumber,
                            );
                            if (await canLaunchUrl(uri)) launchUrl(uri);
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.call_rounded,
                                size: 13,
                                color: _accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                order.mobileNumber,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // divider spans the full card width
              Container(height: 1, color: _border),

              // ── BOTTOM HALF: Order Details — tinted with a mild wash of the
              // current stage's color so the stage is readable at a glance ──
              Container(
                color: order.stageColor.withOpacity(0.06),
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1: Order ID | items count | ₹Amount
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(
                                Icons.receipt_long_rounded,
                                size: 13,
                                color:
                                    order.orderType.toLowerCase() ==
                                            'unintercepted'
                                        ? const Color(0xFFEF4444)
                                        : order.orderType.toLowerCase() ==
                                            'intercepted'
                                        ? const Color(0xFF10B981)
                                        : _inkLight,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  order.guoruId,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        order.orderType.toLowerCase() ==
                                                'unintercepted'
                                            ? const Color(0xFFEF4444)
                                            : order.orderType.toLowerCase() ==
                                                'intercepted'
                                            ? const Color(0xFF10B981)
                                            : _ink,
                                    letterSpacing: -0.1,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.inventory_2_rounded,
                          size: 13,
                          color: _inkLight,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${order.itemsCount}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _inkLight,
                          ),
                        ),
                        if (order.orderValue > 0) ...[
                          const SizedBox(width: 8),
                          Text(
                            '₹ ${_formatPrice(order.orderValue)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),

                    // Row 2: Delivery date + slot | Paid/Unpaid
                    Row(
                      children: [
                        const Icon(
                          Icons.local_shipping_outlined,
                          size: 12,
                          color: Color(0xFF10B981),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _fmtDDMMYYYY(order.deliveryDate),
                          style: const TextStyle(
                            fontSize: 11,
                            color: _inkLight,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD1FAE5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${order.deliverySlot} (${order.noon})',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          order.paymentStatus.toLowerCase() == 'paid'
                              ? 'Paid'
                              : 'Unpaid',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: order.paymentStatusColor,
                          ),
                        ),
                      ],
                    ),

                    if (order.deliveryClusterName.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.share_location_rounded,
                            size: 12,
                            color: Color(0xFF6D28D9),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              order.deliveryClusterName,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF6D28D9),
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                        ],
                      ),
                    ],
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
