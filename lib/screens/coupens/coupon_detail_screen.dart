// lib/screens/coupons/coupon_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../mixins/page_analytics_mixin.dart';
import '../../services/api_service.dart';
import 'coupon_common.dart';

class CouponDetailScreen extends StatefulWidget {
  final String campaignId;
  final String? titleHint;
  final VoidCallback? onChanged; // a coupon was approved or rejected
  const CouponDetailScreen({
    super.key,
    required this.campaignId,
    this.titleHint,
    this.onChanged,
  });

  @override
  State<CouponDetailScreen> createState() => _CouponDetailScreenState();
}

class _CouponDetailScreenState extends State<CouponDetailScreen>
    with PageAnalyticsMixin {
  @override
  String getAnalyticsDepartment() => 'CRM';
  @override
  String getAnalyticsPageName() => 'Coupon Detail';

  final _api = ApiService();
  Map<String, dynamic> _data = {};
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {}; // coupon ids being updated

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = _data.isEmpty;
      _error = null;
    });
    try {
      final data = CP.body(
        await _api.callApi(
          requestTag: 'get_campaign_coupons',
          vcon: {'campaign_id': widget.campaignId},
          requireAuth: true,
        ),
      );
      if (!mounted) return;
      setState(() => _data = data);
    } catch (e) {
      if (!mounted) return;
      _error = e.toString().replaceFirst('Exception: ', '');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _update(String id, String action, {String? reason}) async {
    if (_busy.contains(id)) return;
    setState(() => _busy.add(id));
    String message;
    try {
      final data = CP.body(
        await _api.callApi(
          requestTag: 'update_coupon_status',
          vcon: {
            'velon_coupon_id': id,
            'action': action,
            if (reason != null) 'reject_reason': reason,
          },
          requireAuth: true,
        ),
      );
      message = CP.str(data['message']);
      widget.onChanged?.call();
      await _load(); // refresh counts and card status
    } catch (e) {
      message = e.toString().replaceFirst('Exception: ', '');
    }
    if (!mounted) return;
    setState(() => _busy.remove(id));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // Customer, product and quantity shown inside both popups.
  Widget _dialogInfo(Map<String, dynamic> c, String name) {
    final product = CP.str(CP.map(_data['campaign'])['qs_product_name']);
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: CP.text(12, FontWeight.w500, CP.inkLight),
            ),
          ),
          Expanded(child: Text(value, style: CP.text(13, FontWeight.w700))),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: CP.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row('Customer', name),
          row('Product', product),
          row(
            'Quantity',
            '${_number(c['ordered_qty'])} ${CP.str(c['ordered_unit'])}',
          ),
        ],
      ),
    );
  }

  // Shared popup layout: icon, question, details and two equal buttons.
  Widget _dialog(
    BuildContext ctx, {
    required IconData icon,
    required Color color,
    required String title,
    required Widget body,
    required String action,
    required VoidCallback? onAction,
  }) => AlertDialog(
    backgroundColor: CP.white,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    scrollable: true,
    icon: CircleAvatar(
      radius: 24,
      backgroundColor: color.withOpacity(0.1),
      child: Icon(icon, color: color),
    ),
    title: Text(
      title,
      textAlign: TextAlign.center,
      style: CP.text(17, FontWeight.w800),
    ),
    content: SizedBox(width: 320, child: body),
    actions: [
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: CP.inkLight,
                side: const BorderSide(color: CP.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: onAction,
              child: Text(action),
            ),
          ),
        ],
      ),
    ],
  );

  Future<void> _approve(Map<String, dynamic> c, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => _dialog(
            ctx,
            icon: Icons.check_rounded,
            color: CP.success,
            title: 'Approve this coupon?',
            body: _dialogInfo(c, name),
            action: 'Approve',
            onAction: () => Navigator.pop(ctx, true),
          ),
    );
    if (ok == true && mounted)
      await _update(CP.str(c['velon_coupon_id']), 'approve');
  }

  Future<void> _reject(Map<String, dynamic> c, String name) async {
    var reason = '';
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setDialog) => _dialog(
                  ctx,
                  icon: Icons.close_rounded,
                  color: CP.danger,
                  title: 'Reject this coupon?',
                  body: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _dialogInfo(c, name),
                      const SizedBox(height: 12),
                      TextField(
                        maxLines: 2,
                        style: CP.text(13),
                        onChanged: (v) => setDialog(() => reason = v.trim()),
                        decoration: InputDecoration(
                          hintText: 'Reason for rejection',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  action: 'Reject',
                  onAction:
                      reason.isEmpty ? null : () => Navigator.pop(ctx, true),
                ),
          ),
    );
    if (ok == true && mounted) {
      await _update(CP.str(c['velon_coupon_id']), 'reject', reason: reason);
    }
  }

  Widget _actions(Map<String, dynamic> c, String name) {
    if (_busy.contains(CP.str(c['velon_coupon_id']))) {
      return const Padding(padding: EdgeInsets.only(top: 6), child: CP.spinner);
    }
    return Padding(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: CP.danger,
                side: const BorderSide(color: CP.danger),
                minimumSize: const Size.fromHeight(36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => _reject(c, name),
              icon: const Icon(Icons.close_rounded, size: 16),
              label: const Text('Reject'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: CP.success,
                minimumSize: const Size.fromHeight(36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => _approve(c, name),
              icon: const Icon(Icons.check_rounded, size: 16),
              label: const Text('Approve'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CP.surface,
      appBar: AppBar(
        backgroundColor: CP.white,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: CP.ink),
        title: Text('Coupon details', style: CP.text(17, FontWeight.w800)),
      ),
      body:
          _loading
              ? CP.spinner
              : _error != null
              ? CP.message(
                Icons.error_outline_rounded,
                'Could not load details',
                _error!,
                onRetry: _load,
              )
              : _content(),
    );
  }

  Widget _content() {
    final campaign = CP.map(_data['campaign']);
    // One card per coupon, carrying the customer's name.
    final coupons = [
      for (final u in CP.list(_data['users']))
        for (final c in CP.list(u['coupons'])) (CP.str(u['user_name']), c),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
        children: [
          Material(
            color: Colors.transparent,
            child: CP.couponCard({
              ...campaign,
              'campaign_name': campaign['campaign_name'] ?? widget.titleHint,
              'summary': _data['summary'],
            }),
          ),
          const SizedBox(height: 10),
          _rules(campaign),
          const SizedBox(height: 16),
          Text(
            'Customers and their coupons',
            style: CP.text(15, FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (coupons.isEmpty)
            CP.message(
              Icons.confirmation_number_outlined,
              'No coupons here',
              'No customer has a coupon for this campaign yet.',
            ),
          for (final (name, c) in coupons) _coupon(name, c),
        ],
      ),
    );
  }

  Widget _rules(Map<String, dynamic> c) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      decoration: CP.card(),
      child: Column(
        children: [
          _row('Applies to', CP.words(c['type'])),
          _row('Limit', CP.str(c['limit'])),
        ],
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Text(label, style: CP.text(12.5, FontWeight.w500, CP.inkLight)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: CP.text(12.5, FontWeight.w700),
          ),
        ),
      ],
    ),
  );

  Widget _coupon(String name, Map<String, dynamic> c) {
    final status = CP.str(c['status']);
    final (label, color) =
        CP.statuses[status] ?? (CP.words(status), CP.inkLight);
    final icon = switch (status) {
      'pending' => Icons.schedule_rounded,
      'approved' => Icons.check_rounded,
      'rejected' => Icons.close_rounded,
      'used' => Icons.redeem_rounded,
      _ => Icons.event_busy_outlined,
    };
    final code = CP.str(c['coupon_code']);
    final approval = CP.map(c['approval']);
    final rejection = CP.map(c['rejection']);
    final usage = CP.map(c['usage']);
    const line = Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Divider(height: 1, color: CP.border),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: CP.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: CP.text(14, FontWeight.w800)),
                    GestureDetector(
                      onTap: () => _copy('Order ID', CP.str(c['guoru_id'])),
                      child: Text(
                        CP.str(c['guoru_id']),
                        style: CP.text(11, FontWeight.w500, CP.inkLight),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              CP.pill(label, color, icon: icon),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${_number(c['ordered_qty'])} ${CP.str(c['ordered_unit'])}',
            style: CP.text(18, FontWeight.w800),
          ),
          if (code.isNotEmpty) ...[const SizedBox(height: 4), _codeBox(code)],
          if (status == 'rejected') ...[
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(
                text: 'Ordered on ',
                style: CP.text(11.5, FontWeight.w500, CP.inkLight),
                children: [
                  TextSpan(
                    text: CP.date(c['ordered_date']),
                    style: CP.text(12.5, FontWeight.w700),
                  ),
                ],
              ),
            ),
          ] else ...[
            line,
            Row(
              children: [
                _field('Ordered on', CP.date(c['ordered_date'])),
                _field('Valid till', CP.date(c['expiry_date'])),
                _field('Days left', _daysLeft(c)),
              ],
            ),
          ],
          if (c['ordered_value'] != null) ...[
            const SizedBox(height: 6),
            Row(children: [_field('Order value', '₹${c['ordered_value']}')]),
          ],
          if (usage['is_used'] == true) ...[
            const SizedBox(height: 6),
            _idRow('Used in order', CP.str(usage['used_by_guoru_id'])),
            const SizedBox(height: 6),
            Row(children: [_field('Used on', CP.date(usage['used_date']))]),
          ],
          if (approval['is_approved'] == true) ...[
            line,
            _byLine(
              Icons.check_rounded,
              CP.success,
              'Approved by',
              approval['approved_by_name'],
              approval['approved_at'],
            ),
          ],
          if (rejection['is_rejected'] == true) ...[
            const SizedBox(height: 8),
            _rejectionBox(rejection),
          ],
          if (status == 'pending') ...[line, _actions(c, name)],
        ],
      ),
    );
  }

  // 2000 -> 2,000 (keeps any decimals).
  String _number(dynamic v) => CP
      .str(v)
      .replaceFirstMapped(
        RegExp(r'^\d+'),
        (m) => m[0]!.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ','),
      );

  // Calendar days until expiry; '-' for used or rejected coupons.
  String _daysLeft(Map<String, dynamic> c) {
    if (c['status'] == 'used' || c['status'] == 'rejected') return '-';
    final end = DateTime.tryParse(
      CP.str(c['expiry_date']).replaceFirst(' ', 'T'),
    );
    if (end == null) return '-';
    final now = DateTime.now();
    final days =
        DateTime.utc(
          end.year,
          end.month,
          end.day,
        ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return '${days < 0 ? 0 : days}';
  }

  // Soft tinted message bar.
  Widget _strip(Color color, Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withOpacity(0.08),
      borderRadius: BorderRadius.circular(8),
    ),
    child: DefaultTextStyle.merge(
      style: CP.text(11.5, FontWeight.w600, color),
      child: child,
    ),
  );

  // Pink box: who rejected and when, then the reason.
  Widget _rejectionBox(Map<String, dynamic> r) {
    final reason = CP.str(r['reject_reason']).trim();
    const soft = Color(0xFF9F4A4A);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: CP.danger.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.close_rounded, size: 14, color: soft),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Rejected by ${CP.str(r['rejected_by_name'])} · ${CP.date(r['rejected_at'])}',
                  style: CP.text(11.5, FontWeight.w500, soft),
                ),
              ),
            ],
          ),
          if (reason.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Divider(height: 1, color: CP.danger.withOpacity(0.15)),
            ),
            Text('Reason', style: CP.text(11, FontWeight.w500, CP.inkLight)),
            const SizedBox(height: 2),
            Text(
              '${reason[0].toUpperCase()}${reason.substring(1)}',
              style: CP.text(13, FontWeight.w700),
            ),
          ],
        ],
      ),
    );
  }

  Widget _byLine(
    IconData icon,
    Color color,
    String label,
    dynamic name,
    dynamic date,
  ) => _strip(
    color,
    Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Expanded(child: Text('$label ${CP.str(name)} · ${CP.date(date)}')),
      ],
    ),
  );

  Widget _codeBox(String code) => CustomPaint(
    painter: _DashedBorder(),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              code,
              style: CP
                  .text(16, FontWeight.w800)
                  .copyWith(fontFamily: 'monospace', letterSpacing: 1.5),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: CP.accent,
              minimumSize: const Size(60, 30),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => _copy('Coupon code', code),
            child: const Text('Copy'),
          ),
        ],
      ),
    ),
  );

  Widget _idRow(String label, String value) => Row(
    children: [
      _field(label, value),
      IconButton(
        tooltip: 'Copy',
        onPressed: () => _copy(label, value),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: CP.accentSoft,
          minimumSize: const Size(32, 32),
          fixedSize: const Size(32, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        icon: const Icon(Icons.copy_rounded, size: 16, color: CP.accent),
      ),
    ],
  );

  void _copy(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copied'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  // Small label with its value below.
  Widget _field(String label, String value) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: CP.text(10.5, FontWeight.w500, CP.inkLight)),
        const SizedBox(height: 2),
        Text(value, style: CP.text(12.5, FontWeight.w700)),
      ],
    ),
  );
}

// Light blue box with a dashed outline, behind the coupon code.
class _DashedBorder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(10),
    );
    canvas.drawRRect(box, Paint()..color = CP.accentSoft);
    final stroke =
        Paint()
          ..color = CP.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
    for (final metric in (Path()..addRRect(box)).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 8) {
        canvas.drawPath(metric.extractPath(d, d + 4), stroke);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder oldDelegate) => false;
}
