// lib/screens/PreOrders/preorder_item_detail_screen.dart
//
// Full-page replacement for the old _SuperAdminApprovalSheet bottom sheet.
// Opened by tapping a pre-order item card on PreOrderCustomerDetailScreen.
//
// Layout (top → bottom):
//   1. Customer details card  → tap opens AddCollectionScreen (all transactions)
//   2. Order details card
//   3. Other live prices      → with validity (from date → to date)
//   4. Tabs: Last 10 Sales | Last 10 Purchases   (API gets qs_product_id)
//   5. Bottom bar: Reject / Approve and Confirm Order (super admin + pending only)
//
// Pops 'approve' / 'reject' so the caller can run its existing confirm flows.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../Collection/add_collection_screen.dart';
import 'preorders_list_screen.dart';
import 'format_utils.dart';

// ── formatting helpers (private copies; the originals are private to the
//    detail-screen library) ────────────────────────────────────────────────
String _fmtDate(String raw) {
  if (raw.isEmpty) return raw;
  try {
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
    final parts = raw.trim().split(' ').first.split('-');
    if (parts.length != 3) return raw;
    final m = int.tryParse(parts[1]);
    if (m == null || m < 1 || m > 12) return raw;
    return '${parts[2]} ${months[m - 1]} ${parts[0]}';
  } catch (_) {
    return raw;
  }
}


class PreOrderItemDetailScreen extends StatefulWidget {
  final PreOrderItem item;
  final PreOrderCustomerGroup customer;
  final ApiService api;
  final bool isSuperAdmin;

  const PreOrderItemDetailScreen({
    super.key,
    required this.item,
    required this.customer,
    required this.api,
    required this.isSuperAdmin,
  });

  @override
  State<PreOrderItemDetailScreen> createState() =>
      _PreOrderItemDetailScreenState();
}

class _PreOrderItemDetailScreenState extends State<PreOrderItemDetailScreen>
    with SingleTickerProviderStateMixin {
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _warning = Color(0xFFF59E0B);

  late final TabController _tabs;

  bool _loading = true;
  // Price history graph (get_product_price_history → graph.series / graph.points)
  List<_GraphSeries> _graphSeries = const [];
  List<_GraphPoint> _graphPoints = const [];
  bool _graphLoading = true;
  String _graphErr = '';
  List<Map<String, dynamic>> _sales = const [];
  List<Map<String, dynamic>> _purchases = const [];
  String _salesErr = '';
  String _purchaseErr = '';

  PreOrderItem get item => widget.item;
  PreOrderCustomerGroup get customer => widget.customer;

  // Sent to get_sales_details / get_purchase_details.
  // Needs `qsProductId` on PreOrderItem (JSON key: qs_product_id).
  String get _qsProductId => item.qsProductId;

  bool get _isRegular => item.type != 'Subscription';
  bool get _saPending =>
      _isRegular &&
      item.isApproved &&
      !item.isOrderCompleted &&
      item.superAdminStatus == 'Pending';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this)..addListener(() {
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  // ── data ────────────────────────────────────────────────────────────────
  static List<Map<String, dynamic>> _rows(dynamic v) =>
      v is List
          ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];

  static double _n(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().replaceAll(',', '').trim()) ?? 0;
  }

  Future<List<Map<String, dynamic>>> _fetch(String tag) async {
    final res = await widget.api.callApi(
      requestTag: tag,
      vcon: {'qs_product_id': _qsProductId},
      requireAuth: true,
    );
    final content = (res['content'] as Map?)?.cast<String, dynamic>() ?? {};
    if (content['error'] == true) {
      throw Exception(content['message']?.toString() ?? 'Failed to load');
    }
    final data = (content['data'] as Map?)?.cast<String, dynamic>() ?? {};
    return _rows(data['transactions']).take(10).toList();
  }

  // Same API call as AllProductScreen's price history (graph part only).
  // product_id from the get_preorder_details item (e.g. "PID_01862").
  String get _historyProductId => item.productId;

  Future<void> _loadGraph() async {
    if (mounted) {
      setState(() {
        _graphLoading = true;
        _graphErr = '';
      });
    }
    try {
      final data = await widget.api.callApi(
        requestTag: 'get_product_price_history',
        vcon: {'product_id': _historyProductId, 'limit': 10},
        requireAuth: true,
      );
      final content = data['content'];
      if (content == null || content['error'] == true) {
        throw Exception(content?['message'] ?? 'Failed to load price history');
      }
      final gSeries = <_GraphSeries>[];
      final gPoints = <_GraphPoint>[];
      final graph = content['graph'];
      if (graph is Map) {
        for (final e in (graph['series'] as List? ?? const [])) {
          if (e is Map) {
            gSeries.add(
              _GraphSeries(
                key: e['key']?.toString() ?? '',
                label: e['label']?.toString() ?? '',
              ),
            );
          }
        }
        for (final e in (graph['points'] as List? ?? const [])) {
          if (e is Map) {
            final vals = <String, double?>{};
            for (final sr in gSeries) {
              vals[sr.key] = double.tryParse(e[sr.key]?.toString() ?? '');
            }
            gPoints.add(
              _GraphPoint(date: e['date']?.toString() ?? '', values: vals),
            );
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _graphSeries = gSeries;
        _graphPoints = gPoints;
      });
    } catch (e) {
      if (mounted)
        setState(
          () => _graphErr = e.toString().replaceFirst('Exception: ', ''),
        );
    } finally {
      if (mounted) setState(() => _graphLoading = false);
    }
  }

  Future<void> _load() async {
    _loadGraph();
    setState(() {
      _loading = true;
      _salesErr = '';
      _purchaseErr = '';
    });
    final results = await Future.wait([
      _fetch(
        'get_sales_details',
      ).then<Object>((v) => v).catchError((e) => e as Object),
      _fetch(
        'get_purchase_details',
      ).then<Object>((v) => v).catchError((e) => e as Object),
    ]);
    if (!mounted) return;
    setState(() {
      final s = results[0];
      final p = results[1];
      if (s is List<Map<String, dynamic>>) {
        _sales = s;
      } else {
        _salesErr = s.toString().replaceFirst('Exception: ', '');
      }
      if (p is List<Map<String, dynamic>>) {
        _purchases = p;
      } else {
        _purchaseErr = p.toString().replaceFirst('Exception: ', '');
      }
      _loading = false;
    });
  }

  void _openCollection() {
    if (customer.userId.isEmpty) return;
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddCollectionScreen(
              isFromUser: true,
              fromUserId: customer.userId,
              fromUserName: customer.userName,
            ),
      ),
    );
  }

  // ── status helper ───────────────────────────────────────────────────────
  (String, Color) get _status {
    if (item.isRejected) return ('Rejected', _danger);
    if (item.isOrderCompleted) return ('Completed', _accentDeep);
    if (_isRegular && item.isApproved && item.superAdminStatus == 'Pending') {
      return ('Admin approval', _accent);
    }
    if (_isRegular && item.isApproved && item.superAdminStatus == 'Rejected') {
      return ('Admin rejected', _danger);
    }
    if (item.isApproved) return ('Approved', _success);
    return ('Waiting', _warning);
  }

  // ── build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Item Detail',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            Text(
              item.productName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                color: _inkLight,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    _buildCustomerCard(),
                    const SizedBox(height: 14),
                    _buildOrderCard(),
                    const SizedBox(height: 14),
                    _buildLivePrices(),
                    const SizedBox(height: 2),
                    _buildPriceHistory(),
                    const SizedBox(height: 14),
                    _buildTransactionTabs(),
                  ],
                ),
              ),
            ),
            if (widget.isSuperAdmin && _saPending) _buildActionBar(),
          ],
        ),
      ),
    );
  }

  // 1) Customer card ─ whole card is tappable → AddCollectionScreen
  Widget _buildCustomerCard() {
    final mobile =
        customer.mobileNumber +
        (customer.alterMobileNumber.isNotEmpty &&
                customer.alterMobileNumber != customer.mobileNumber
            ? ' / ${customer.alterMobileNumber}'
            : '');
    return Material(
      color: _white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _openCollection,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_accent, _accentDeep],
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.person_rounded,
                      color: _white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Customer Details',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: _inkLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                customer.userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                ),
                              ),
                            ),
                            if (customer.userId.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(
                                '· ${customer.userId.length > 5 ? customer.userId.substring(5) : customer.userId}',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _inkLight,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: _inkLight),
                ],
              ),
              const SizedBox(height: 10),
              Container(height: 1, color: _border),
              const SizedBox(height: 10),
              _kv('Mobile', mobile),
              _kv('Address', customer.fullAddress),
              if (customer.clusterName.isNotEmpty)
                _kv('Cluster', customer.clusterName),
              const SizedBox(height: 4),
              Row(
                children: const [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 14,
                    color: _accent,
                  ),
                  SizedBox(width: 5),
                  Text(
                    'Tap to view all transactions',
                    style: TextStyle(
                      fontSize: 12,
                      color: _accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 2) Order card
  Widget _buildOrderCard() {
    final qty = item.requestedQty;
    final price = item.finalPrice;
    final (statusText, statusColor) = _status;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.receipt_long_rounded, size: 17, color: _ink),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Order Details',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _cellRow([_cell('Product', item.productName)]),
          _cellRow([
            if (item.productCategoryName.isNotEmpty)
              _cell('Category', item.productCategoryName),
            _cell('Type', item.type),
            _cell('Quantity', formatQtyWithUnit(qty, item.unitName)),
          ]),
          _cellRow([
            _cell(
              'Deliver by',
              item.maxDeliveryDate.isNotEmpty
                  ? _fmtDate(item.maxDeliveryDate)
                  : '',
            ),
            if (item.noon.isNotEmpty) _cell('Slot', item.noon),
            _cell(
              'Stock',
              item.validation.isFulfillable ? 'Available' : 'Not available',
              color: item.validation.isFulfillable ? _success : _danger,
            ),
          ]),
          if (item.isApproved && (item.approvedByName ?? '').isNotEmpty)
            _cellRow([_cell('Approved by', item.approvedByName!)]),
          if (item.isRaised) ...[
            const Divider(height: 18, color: _border),
            _cellRow([
              _cell(
                'Delivery',
                '${item.raisedDate.isNotEmpty ? _fmtDate(item.raisedDate) : '—'}'
                    '${item.raisedSlotName.isNotEmpty ? ' · ${item.raisedSlotName}' : ''}',
              ),
              if (item.raisedByName.isNotEmpty)
                _cell('Raised by', item.raisedByName),
            ]),
            _cellRow([
              _cell('Price quoted', price == null ? '' : formatRupee(price)),
              _cell(
                'Order total',
                price == null ? '' : formatRupee(price * qty),
                bold: true,
                color: _success,
              ),
            ]),
            if (item.raiseReason.isNotEmpty)
              _cellRow([_cell('Reason', item.raiseReason)]),
          ],
        ],
      ),
    );
  }

  // 3) Other live prices with validity
  bool _isActiveNow(String from, String to) {
    final f = DateTime.tryParse(from);
    final t = DateTime.tryParse(to);
    if (f == null || t == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return !today.isBefore(DateTime(f.year, f.month, f.day)) &&
        !today.isAfter(DateTime(t.year, t.month, t.day));
  }

  Widget _buildLivePrices() {
    // Everything except the price that was quoted on the order.
    final others =
        item.prices.where((p) => p.spuId != item.finalReferralId).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Other Live Prices', Icons.sell_outlined),
        if (others.isEmpty)
          _empty('No other live prices')
        else
          for (var i = 0; i < others.length; i++) _priceCard(others[i], i + 1),
      ],
    );
  }

  // ── Price card — same look as the Product Info → Price Details tab ──────
  static const Color _footerShade = Color(0xFFF2F5FA);
  static const Color _gray = Color(0xFF6B7280);

  String _priceNum(double v) => formatPrice(v);

  String _validity(String from, String to) {
    String one(String d) => d.trim().isEmpty ? '-' : _fmtDate(d);
    return '${one(from)} → ${one(to)}';
  }

  // "2026-11-18 15:08:13" -> "18 Nov 26 · 03:08 PM"
  String _stamp(String raw) {
    final d = DateTime.tryParse(raw.trim());
    if (d == null) return raw.trim();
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
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final mm = d.minute.toString().padLeft(2, '0');
    final ap = d.hour >= 12 ? 'PM' : 'AM';
    final yy = (d.year % 100).toString().padLeft(2, '0');
    return '${d.day.toString().padLeft(2, '0')} ${m[d.month - 1]} $yy · '
        '${h12.toString().padLeft(2, '0')}:$mm $ap';
  }

  Widget _priceNumberBadge(int n) => Container(
    width: 22,
    height: 22,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: _accent.withOpacity(0.12),
      shape: BoxShape.circle,
      border: Border.all(color: _accent.withOpacity(0.35)),
    ),
    child: Text(
      '$n',
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w900,
        color: _accent,
        height: 1.0,
      ),
    ),
  );

  Widget _priceChip(
    IconData icon,
    String text, {
    required Color bg,
    required Color fg,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: fg),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _daysLeftBadge(String toDate, {required bool isCurrent}) {
    final end = DateTime.tryParse(toDate.trim());
    if (end == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final days =
        DateTime.utc(end.year, end.month, end.day).difference(today).inDays;

    late final String label;
    late final Color color;
    late final IconData icon;
    if (!isCurrent || days < 0) {
      label = 'Expired';
      color = _gray;
      icon = Icons.history_rounded;
    } else if (days == 0) {
      label = 'Ends today';
      color = _danger;
      icon = Icons.schedule_rounded;
    } else {
      label = days == 1 ? '1 day left' : '$days days left';
      color = days <= 15 ? _warning : _success;
      icon = Icons.schedule_rounded;
    }
    final fg = Color.alphaBlend(Colors.black.withOpacity(0.35), color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _priceStamp({
    required IconData icon,
    required String title,
    required Color color,
    required Color nameColor,
    required String name,
    required String when,
  }) {
    final who = name.trim();
    final at = when.trim().isEmpty ? '' : _stamp(when);
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: color.withOpacity(0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$title : ',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _inkLight,
                      ),
                    ),
                    TextSpan(
                      text: who.isEmpty ? '—' : who,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: nameColor,
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (at.isNotEmpty)
                Text(
                  at,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: _inkLight,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _priceCard(PreOrderPriceOption p, int number) {
    final isCurrent = _isActiveNow(p.spuFromDate, p.spuToDate);
    final isRejected = p.status == 'rejected';
    final isPending = p.status == 'pending';
    final statusColor =
        isRejected ? _danger : (isPending ? _warning : _success);
    final statusShort = isRejected ? 'Rej' : (isPending ? 'Pend' : 'Appr');
    final statusIcon =
        isRejected
            ? Icons.close_rounded
            : (isPending ? Icons.hourglass_top_rounded : Icons.check_rounded);
    final listing = <String>[
      if (p.isAppListing) 'App',
      if (p.isInternalListing) 'Internal',
    ];
    // Footer only when the API actually sent who submitted / approved it.
    final hasFooter =
        p.staffName.isNotEmpty ||
        p.createdAt.isNotEmpty ||
        p.approvedByName.isNotEmpty ||
        p.approvedAt.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFCBD2DF), width: 1.3),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.10),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Row 1: number + price + MRP
                      Row(
                        children: [
                          _priceNumberBadge(number),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  '₹${_priceNum(p.nativerPrice)}',
                                  style: const TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w900,
                                    color: _success,
                                    height: 1.05,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                if (p.marketPrice > 0) ...[
                                  const SizedBox(width: 8),
                                  Text.rich(
                                    TextSpan(
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: _gray,
                                      ),
                                      children: [
                                        const TextSpan(
                                          text: 'MRP',
                                          style: TextStyle(
                                            decoration:
                                                TextDecoration.lineThrough,
                                            decorationColor: _gray,
                                          ),
                                        ),
                                        TextSpan(
                                          text: ' ₹${_priceNum(p.marketPrice)}',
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
                      const SizedBox(height: 6),
                      // Row 2: title + listing chip
                      Padding(
                        padding: const EdgeInsets.only(left: 32),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              'Nativer price',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _inkLight,
                              ),
                            ),
                            listing.isEmpty
                                ? _priceChip(
                                  Icons.inventory_2_outlined,
                                  'List: None',
                                  bg: const Color(0xFFF0F3F3),
                                  fg: _inkLight,
                                )
                                : _priceChip(
                                  Icons.inventory_2_outlined,
                                  'List: ${listing.join(', ')}',
                                  bg: const Color(0xFFFFF0D6),
                                  fg: const Color(0xFFB45309),
                                ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Row 3: validity + days left
                      Padding(
                        padding: const EdgeInsets.only(left: 32),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _priceChip(
                              Icons.calendar_today_outlined,
                              _validity(p.spuFromDate, p.spuToDate),
                              bg: const Color(0xFFF0F3F3),
                              fg: _ink,
                            ),
                            _daysLeftBadge(p.spuToDate, isCurrent: isCurrent),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Corner ribbon
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 6, 14, 7),
                    decoration: const BoxDecoration(
                      color: _success,
                      borderRadius: BorderRadius.only(
                        bottomLeft: Radius.circular(14),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(
                          Icons.sell_outlined,
                          size: 13,
                          color: Colors.white,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Regular',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (hasFooter) ...[
              const _PriceDashedLine(),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Container(
                        color: _footerShade,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        child: _priceStamp(
                          icon: statusIcon,
                          title: statusShort,
                          color: statusColor,
                          nameColor: statusColor,
                          name: isPending ? '' : p.approvedByName,
                          when: isPending ? '' : p.approvedAt,
                        ),
                      ),
                    ),
                    Container(width: 1.5, color: _white),
                    Expanded(
                      child: Container(
                        color: _footerShade,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        child: _priceStamp(
                          icon: Icons.person_rounded,
                          title: 'Sub',
                          color: _gray,
                          nameColor: _ink,
                          name: p.staffName,
                          when: p.createdAt,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (isRejected)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                color: _danger.withOpacity(0.07),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 17,
                      color: _danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Rejection Details',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: _danger,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            p.rejectionReason.isEmpty
                                ? 'No reason provided'
                                : p.rejectionReason,
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: _ink,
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
    );
  }

  // Price history graph — same graph as Product Info → Price Details
  Widget _buildPriceHistory() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_graphLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 30),
            child: Center(child: CircularProgressIndicator(color: _accent)),
          )
        else if (_graphErr.isNotEmpty)
          _empty(_graphErr)
        else if (_graphPoints.isEmpty)
          _empty('No price history')
        else
          _PriceGraph(series: _graphSeries, points: _graphPoints),
      ],
    );
  }

  // 4) Tabs: Last 10 Sales | Last 10 Purchases
  Widget _buildTransactionTabs() {
    final isSales = _tabs.index == 0;
    final rows = isSales ? _sales : _purchases;
    final err = isSales ? _salesErr : _purchaseErr;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: TabBar(
            controller: _tabs,
            labelColor: _white,
            unselectedLabelColor: _inkLight,
            labelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            indicatorSize: TabBarIndicatorSize.tab,
            dividerColor: Colors.transparent,
            indicator: BoxDecoration(
              gradient: const LinearGradient(colors: [_accent, _accentDeep]),
              borderRadius: BorderRadius.circular(10),
            ),
            tabs: const [
              Tab(height: 40, text: 'Last 10 Sales'),
              Tab(height: 40, text: 'Last 10 Purchases'),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (_loading)
          _spinner()
        else if (err.isNotEmpty)
          _empty(err)
        else if (rows.isEmpty)
          _empty(
            isSales
                ? 'No sales transactions found'
                : 'No purchase transactions found',
          )
        else if (isSales)
          ..._sales.map(
            (t) => _txn(
              date: t['bill_date'],
              qty: _n(t['qs_qty']),
              unit: t['unit_name']?.toString() ?? '',
              name: t['username']?.toString() ?? 'N/A',
              amount: _n(t['dr']),
              rate: t['rate'] != null ? _n(t['rate']) : null,
            ),
          )
        else
          ..._purchases.map(
            (t) => _txn(
              date: t['bill_date'],
              qty: _n(t['qty']),
              unit: t['unit_name']?.toString() ?? '',
              name: t['supplier_name']?.toString() ?? 'N/A',
              amount: _n(t['cr']),
              rate: t['rate'] != null ? _n(t['rate']) : null,
            ),
          ),
      ],
    );
  }

  // 5) Action bar (super admin, waiting for decision)
  Widget _buildActionBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: _white,
        border: Border(top: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context, 'reject'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                side: BorderSide(color: _danger.withOpacity(0.5)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Reject',
                style: TextStyle(color: _danger, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context, 'approve'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _success,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Approve and Confirm Order',
                style: TextStyle(color: _white, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── small widgets ───────────────────────────────────────────────────────
  Widget _title(String t, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Icon(icon, size: 17, color: _ink),
        const SizedBox(width: 6),
        Text(
          t,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
      ],
    ),
  );

  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _border),
    ),
    child: child,
  );

  // Compact label-over-value cell, used to lay 2-3 fields out in one row.
  Widget _cell(String k, String v, {bool bold = false, Color? color}) =>
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              k,
              style: const TextStyle(
                fontSize: 11.5,
                color: _inkLight,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              v.isEmpty ? '—' : v,
              style: TextStyle(
                fontSize: 13.5,
                color: color ?? _ink,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              ),
            ),
          ],
        ),
      );

  Widget _cellRow(List<Widget> cells) {
    final children = <Widget>[];
    for (var i = 0; i < cells.length; i++) {
      if (i > 0) children.add(const SizedBox(width: 12));
      children.add(cells[i]);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _kv(String k, String v, {bool bold = false, Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            k,
            style: const TextStyle(
              fontSize: 12.5,
              color: _inkLight,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            v.isEmpty ? '—' : v,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 13.5,
              color: color ?? _ink,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _spinner() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 24),
    child: Center(
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );

  Widget _empty(String t) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 16),
    decoration: BoxDecoration(
      color: _white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _border),
    ),
    child: Center(
      child: Text(t, style: const TextStyle(fontSize: 12.5, color: _inkLight)),
    ),
  );

  // date | rate / unit | qty   (row 1)      name | amount   (row 2)
  Widget _txn({
    required dynamic date,
    required double qty,
    required String unit,
    required String name,
    required double amount,
    double? rate,
  }) {
    final r = rate ?? (qty > 0 ? amount / qty : null);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 4,
                child: Text(
                  _fmtDate(date?.toString() ?? ''),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  r == null
                      ? ''
                      : '${formatRupee(r)}${unit.isNotEmpty ? ' / $unit' : ''}',
                  style: const TextStyle(fontSize: 11.5, color: _inkLight),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  formatQtyWithUnit(qty, unit),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: _inkLight),
                ),
              ),
              Text(
                formatRupee(amount),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _success,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Dashed divider used inside the price card.
class _PriceDashedLine extends StatelessWidget {
  const _PriceDashedLine();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: double.infinity,
    height: 1,
    child: CustomPaint(painter: _PriceDashedLinePainter()),
  );
}

class _PriceDashedLinePainter extends CustomPainter {
  const _PriceDashedLinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = const Color(0xFFE4E8F0)
          ..strokeWidth = 1.2;
    const dash = 4.0, gap = 3.0;
    for (double d = 0; d < size.width; d += dash + gap) {
      canvas.drawLine(
        Offset(d, 0.5),
        Offset((d + dash).clamp(0.0, size.width).toDouble(), 0.5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PriceDashedLinePainter old) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// PRICE GRAPH  (copied from AllProductScreen → get_product_price_history
//               graph.series / graph.points)
// ─────────────────────────────────────────────────────────────────────────────
const Color _aInk = Color(0xFF0F1724);
const Color _aSub = Color(0xFF7A849A);
const Color _aPrimary = Color(0xFF2563EB);
const Color _aSuccess = Color(0xFF10B981);
const Color _aWarning = Color(0xFFF59E0B);
const Color _aGray = Color(0xFF6B7280);
const Color _aBg = Color(0xFFF5F6FA);
const Color _aBorder = Color(0xFFE8ECF2);

const List<String> _kMonths = [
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

class _GraphSeries {
  final String key, label;
  const _GraphSeries({required this.key, required this.label});

  Color get color {
    switch (key) {
      case 'purchase_price':
        return _aWarning;
      case 'nativer_price':
        return _aPrimary;
      case 'market_price':
        return const Color(0xFF8B5CF6);
      case 'offer_price':
        return _aSuccess;
      default:
        return _aGray;
    }
  }
}

class _GraphPoint {
  final String date; // yyyy-MM-dd
  final Map<String, double?> values;
  const _GraphPoint({required this.date, required this.values});

  String get shortDate {
    final d = DateTime.tryParse(date);
    return d == null
        ? date
        : '${d.day.toString().padLeft(2, '0')} ${_kMonths[d.month - 1]}';
  }

  String get longDate {
    final d = DateTime.tryParse(date);
    return d == null
        ? date
        : '${d.day.toString().padLeft(2, '0')} ${_kMonths[d.month - 1]} ${d.year}';
  }
}

class _PriceGraph extends StatefulWidget {
  final List<_GraphSeries> series;
  final List<_GraphPoint> points;
  const _PriceGraph({required this.series, required this.points});

  @override
  State<_PriceGraph> createState() => _PriceGraphState();
}

class _PriceGraphState extends State<_PriceGraph> {
  static const double _h = 210;
  int? _sel; // tapped point (defaults to the latest)

  String _money(double v) => formatPrice(v);

  void _pick(double dx, double width) {
    final n = widget.points.length;
    if (n == 0) return;
    final plot = width - _GraphPainter.left - _GraphPainter.right;
    if (n == 1 || plot <= 0) {
      setState(() => _sel = 0);
      return;
    }
    final i = ((dx - _GraphPainter.left) / plot * (n - 1)).round();
    setState(() => _sel = i.clamp(0, n - 1).toInt());
  }

  @override
  Widget build(BuildContext context) {
    final pts = widget.points;
    final sel = (_sel ?? pts.length - 1).clamp(0, pts.length - 1).toInt();
    final point = pts[sel];

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _aBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.show_chart_rounded, size: 16, color: _aPrimary),
              SizedBox(width: 6),
              Text(
                'Price trend',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _aInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: _h,
            child: LayoutBuilder(
              builder: (context, c) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _pick(d.localPosition.dx, c.maxWidth),
                  onHorizontalDragUpdate:
                      (d) => _pick(d.localPosition.dx, c.maxWidth),
                  child: CustomPaint(
                    size: Size(c.maxWidth, _h),
                    painter: _GraphPainter(
                      series: widget.series,
                      points: pts,
                      selected: sel,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          // readout of the selected date
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _aBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  point.longDate,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: _aInk,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    for (final sr in widget.series)
                      if (point.values[sr.key] != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: sr.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${sr.label}: ',
                              style: const TextStyle(
                                fontSize: 11,
                                color: _aSub,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '₹ ${_money(point.values[sr.key]!)}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _aInk,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // legend
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final sr in widget.series)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 14,
                      height: 3,
                      decoration: BoxDecoration(
                        color: sr.color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      sr.label,
                      style: const TextStyle(fontSize: 10.5, color: _aSub),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  static const double left = 40, right = 12, top = 8, bottom = 22;

  final List<_GraphSeries> series;
  final List<_GraphPoint> points;
  final int selected;
  _GraphPainter({
    required this.series,
    required this.points,
    required this.selected,
  });

  void _text(
    Canvas canvas,
    String t,
    Offset at, {
    TextAlign align = TextAlign.left,
    Color color = _aSub,
    double size = 9.5,
    FontWeight weight = FontWeight.w500,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(fontSize: size, color: color, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx =
        align == TextAlign.right
            ? at.dx - tp.width
            : (align == TextAlign.center ? at.dx - tp.width / 2 : at.dx);
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = points.length;
    if (n == 0) return;
    final w = size.width - left - right;
    final h = size.height - top - bottom;

    // y range (always starts at 0)
    double maxV = 0;
    for (final p in points) {
      for (final v in p.values.values) {
        if (v != null && v > maxV) maxV = v;
      }
    }
    if (maxV <= 0) maxV = 1;
    maxV *= 1.1;

    double xAt(int i) => n == 1 ? left + w / 2 : left + w * i / (n - 1);
    double yAt(double v) => top + h - (v / maxV) * h;

    // grid + y labels
    final grid =
        Paint()
          ..color = _aBorder
          ..strokeWidth = 1;
    for (var g = 0; g <= 4; g++) {
      final v = maxV * g / 4;
      final y = yAt(v);
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), grid);
      _text(
        canvas,
        v.round().toString(),
        Offset(left - 6, y),
        align: TextAlign.right,
      );
    }

    // x labels (max ~5)
    final step = (n / 5).ceil().clamp(1, n).toInt();
    for (var i = 0; i < n; i += step) {
      _text(
        canvas,
        points[i].shortDate,
        Offset(xAt(i), size.height - 8),
        align: TextAlign.center,
      );
    }
    if ((n - 1) % step != 0 && n > 1) {
      _text(
        canvas,
        points[n - 1].shortDate,
        Offset(xAt(n - 1), size.height - 8),
        align: TextAlign.center,
      );
    }

    // selected guide
    canvas.drawLine(
      Offset(xAt(selected), top),
      Offset(xAt(selected), top + h),
      Paint()
        ..color = _aPrimary.withOpacity(0.25)
        ..strokeWidth = 1.2,
    );

    // lines + dots
    for (final sr in series) {
      final line =
          Paint()
            ..color = sr.color
            ..strokeWidth = 2.2
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round;
      final path = Path();
      var started = false;
      for (var i = 0; i < n; i++) {
        final v = points[i].values[sr.key];
        if (v == null) continue;
        final o = Offset(xAt(i), yAt(v));
        if (!started) {
          path.moveTo(o.dx, o.dy);
          started = true;
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      canvas.drawPath(path, line);
      for (var i = 0; i < n; i++) {
        final v = points[i].values[sr.key];
        if (v == null) continue;
        final o = Offset(xAt(i), yAt(v));
        final isSel = i == selected;
        canvas.drawCircle(o, isSel ? 5.5 : 4, Paint()..color = Colors.white);
        canvas.drawCircle(o, isSel ? 4 : 2.8, Paint()..color = sr.color);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) =>
      old.selected != selected || old.points != points || old.series != series;
}
