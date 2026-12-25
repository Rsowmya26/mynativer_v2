// lib/screens/package/razorpay_payment_history_screen.dart
//
// Razorpay Payment History — mirrors razorpay_package_history_ui.php
// ─────────────────────────────────────────────────────────────────────────────
// API:  get_razorpay_history
//       vcon = {}                       → all records
//       vcon = { status: 'paid' }       → paid | pending | expired
//       response.content.payments[]     → list of records
//
// Features:
//   • Status filter chips (All / Paid / Pending / Expired) — server-side
//   • Local search (user, package, ref id, razorpay ids) — replaces DataTables
//   • Pull-to-refresh + refresh button
//   • Tap a record → details sheet (all fields + pretty-printed webhook JSON)
//
// acon (employee_id / session_id) is added by ApiService.callApi(requireAuth).
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

class _C {
  static const white = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF2F4FA);
  static const ink = Color(0xFF111318);
  static const inkLight = Color(0xFF6B7280);
  static const inkLighter = Color(0xFF9AA1AC);
  static const border = Color(0xFFE4E8F0);
  static const primary = Color(0xFF3B6FFF);
  static const primaryDeep = Color(0xFF6C4EFF);
  static const success = Color(0xFF10B981);
  static const danger = Color(0xFFEF4444);
  static const warning = Color(0xFFF59E0B);
}

// ─────────────────────────────────────────────────────────────────────────────
// MODEL
// ─────────────────────────────────────────────────────────────────────────────

class _Payment {
  final Map<String, dynamic> raw;
  const _Payment(this.raw);

  String _s(String k) => raw[k]?.toString().trim() ?? '';

  String get id => _s('id');
  String get userId => _s('user_id');
  String get packageId => _s('package_id');
  String get packageAmount => _s('package_amount');
  String get paymentRefId => _s('payment_ref_id');
  String get status => _s('status').toLowerCase();
  String get orderId => _s('razorpay_order_id');
  String get linkId => _s('razorpay_payment_link_id');
  String get paymentId => _s('razorpay_payment_id');
  String get paymentUrl => _s('payment_url');
  String get paymentMethod => _s('payment_method');
  String get paidAmount => _s('paid_amount');
  String get createdAt => _s('created_at');
  String get expiresAt => _s('expires_at');
  String get updatedAt => _s('updated_at');
  dynamic get webhook => raw['webhook_response'];

  int get idNum => int.tryParse(id) ?? 0;
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────────────────

String _p(int n) => n.toString().padLeft(2, '0');

const _kMonths = [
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

/// "2026-10-23 14:05:00" → "23 Oct 2026, 02:05 PM"
String _fmtDateTime(String s) {
  if (s.isEmpty) return 'N/A';
  final parsed = DateTime.tryParse(s.replaceFirst(' ', 'T'));
  if (parsed == null) return s;
  final d = parsed.isUtc ? parsed.toLocal() : parsed;
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final ap = d.hour < 12 ? 'AM' : 'PM';
  return '${_p(d.day)} ${_kMonths[d.month - 1]} ${d.year}, ${_p(h12)}:${_p(d.minute)} $ap';
}

String _money(String s) {
  final v = double.tryParse(s);
  return v == null ? 'N/A' : '₹${v.toStringAsFixed(2)}';
}

String _orNA(String s) => s.isEmpty ? 'N/A' : s;

bool _isError(Map<String, dynamic> content) {
  final e = content['error'];
  return e == true || e?.toString() == 'true' || e?.toString() == '1';
}

String _prettyWebhook(dynamic w) {
  if (w == null) return '';
  try {
    dynamic data = w;
    if (w is String) {
      if (w.trim().isEmpty) return '';
      data = jsonDecode(w);
    }
    return const JsonEncoder.withIndent('  ').convert(data);
  } catch (_) {
    return w.toString();
  }
}

Color _statusColor(String s) {
  switch (s) {
    case 'paid':
      return _C.success;
    case 'pending':
      return _C.warning;
    case 'expired':
      return _C.danger;
    default:
      return _C.inkLight;
  }
}

IconData _statusIcon(String s) {
  switch (s) {
    case 'paid':
      return Icons.check_circle_rounded;
    case 'pending':
      return Icons.schedule_rounded;
    case 'expired':
      return Icons.hourglass_bottom_rounded;
    default:
      return Icons.help_outline_rounded;
  }
}

String _statusLabel(String s) {
  if (s.isEmpty) return 'Unknown';
  return s[0].toUpperCase() + s.substring(1);
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class RazorpayPaymentHistoryScreen extends StatefulWidget {
  final Map<String, dynamic> employee;
  const RazorpayPaymentHistoryScreen({super.key, this.employee = const {}});

  @override
  State<RazorpayPaymentHistoryScreen> createState() =>
      _RazorpayPaymentHistoryScreenState();
}

class _RazorpayPaymentHistoryScreenState
    extends State<RazorpayPaymentHistoryScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  List<_Payment> _all = [];
  bool _loading = true;
  String _error = '';
  String _status = ''; // '' | paid | pending | expired
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── API: get_razorpay_history ───────────────────────────────────────────
  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final vcon = <String, dynamic>{};
      if (_status.isNotEmpty) vcon['status'] = _status;

      final resp = await _api.callApi(
        requestTag: 'get_razorpay_history',
        vcon: vcon,
        requireAuth: true,
      );
      final content = (resp['content'] as Map?)?.cast<String, dynamic>() ?? {};
      if (_isError(content)) {
        throw Exception(
          content['message']?.toString() ?? 'Error fetching payment history',
        );
      }

      final raw = (content['payments'] as List?) ?? const [];
      final list =
          raw
              .whereType<Map>()
              .map((e) => _Payment(e.cast<String, dynamic>()))
              .toList()
            ..sort((a, b) => b.idNum.compareTo(a.idNum)); // newest first

      if (!mounted) return;
      setState(() {
        _all = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _all = [];
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _setStatus(String s) {
    if (_status == s) return;
    setState(() => _status = s);
    _load();
  }

  void _resetFilter() {
    _searchCtrl.clear();
    setState(() {
      _status = '';
      _query = '';
    });
    _load();
  }

  List<_Payment> get _filtered {
    final q = _query.toLowerCase();
    if (q.isEmpty) return _all;
    return _all.where((p) {
      return p.id.toLowerCase().contains(q) ||
          p.userId.toLowerCase().contains(q) ||
          p.packageId.toLowerCase().contains(q) ||
          p.paymentRefId.toLowerCase().contains(q) ||
          p.orderId.toLowerCase().contains(q) ||
          p.linkId.toLowerCase().contains(q) ||
          p.paymentId.toLowerCase().contains(q);
    }).toList();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: _C.success,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          margin: const EdgeInsets.all(14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    _toast('$what copied');
  }

  // ─────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.surface,
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            _filterBar(),
            if (_loading && _all.isNotEmpty)
              const LinearProgressIndicator(minHeight: 2),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: _C.white,
        border: Border(bottom: BorderSide(color: _C.border)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _C.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: _C.ink,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_C.primary, _C.primaryDeep],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.history_rounded, color: _C.white, size: 18),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Payment History',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _C.ink,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterBar() {
    return Container(
      color: _C.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        children: [
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: _C.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _C.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 19, color: _C.inkLight),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Search user, package, reference…',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    style: const TextStyle(fontSize: 13, color: _C.ink),
                    onChanged: (v) => setState(() => _query = v.trim()),
                  ),
                ),
                if (_searchCtrl.text.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: _C.inkLight,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _chip('All', '', Icons.apps_rounded, _C.primary),
              const SizedBox(width: 6),
              _chip('Paid', 'paid', Icons.check_circle_rounded, _C.success),
              const SizedBox(width: 6),
              _chip('Pending', 'pending', Icons.schedule_rounded, _C.warning),
              const SizedBox(width: 6),
              _chip(
                'Expired',
                'expired',
                Icons.hourglass_bottom_rounded,
                _C.danger,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, String value, IconData icon, Color color) {
    final active = _status == value;
    return Expanded(
      child: GestureDetector(
        onTap: _loading ? null : () => _setStatus(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? color : _C.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: active ? color : _C.border),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 13, color: active ? _C.white : color),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: active ? _C.white : _C.inkLight,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading && _all.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 44,
                color: _C.danger,
              ),
              const SizedBox(height: 12),
              Text(
                _error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _C.inkLight),
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: _load,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: _C.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text('Retry', style: TextStyle(color: _C.white)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final list = _filtered;

    return RefreshIndicator(
      onRefresh: _load,
      child:
          list.isEmpty
              ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 120),
                  Icon(Icons.inbox_rounded, size: 44, color: _C.inkLight),
                  SizedBox(height: 12),
                  Center(
                    child: Text(
                      'No payment records found',
                      style: TextStyle(color: _C.inkLight),
                    ),
                  ),
                ],
              )
              : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final p = list[i];
                  return _PaymentCard(payment: p, onTap: () => _showDetail(p));
                },
              ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // DETAILS SHEET
  // ─────────────────────────────────────────────────────────────────────

  void _showDetail(_Payment p) {
    final webhookText = _prettyWebhook(p.webhook);
    final method =
        p.paymentMethod.isEmpty ? 'N/A' : p.paymentMethod.toUpperCase();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => DraggableScrollableSheet(
            initialChildSize: 0.85,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            expand: false,
            builder:
                (ctx, scroll) => Container(
                  decoration: const BoxDecoration(
                    color: _C.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(18, 16, 8, 16),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF1E293B), Color(0xFF2D3A4B)],
                          ),
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(22),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_rounded,
                              color: _C.white,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Payment Transaction Details',
                                style: TextStyle(
                                  color: _C.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                color: _C.white,
                              ),
                              onPressed: () => Navigator.pop(ctx),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          controller: scroll,
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                          children: [
                            _row('Record ID', _orNA(p.id)),
                            _row('User ID', _orNA(p.userId)),
                            _row('Package ID', _orNA(p.packageId)),
                            _row('Package Amount', _money(p.packageAmount)),
                            _row(
                              'Payment Ref ID',
                              _orNA(p.paymentRefId),
                              copy: p.paymentRefId,
                              mono: true,
                            ),
                            _row(
                              'Status',
                              _statusLabel(p.status),
                              valueColor: _statusColor(p.status),
                              bold: true,
                            ),
                            _row(
                              'Razorpay Order ID',
                              _orNA(p.orderId),
                              copy: p.orderId,
                              mono: true,
                            ),
                            _row(
                              'Razorpay Payment Link ID',
                              _orNA(p.linkId),
                              copy: p.linkId,
                              mono: true,
                            ),
                            _row(
                              'Payment URL',
                              _orNA(p.paymentUrl),
                              copy: p.paymentUrl,
                              valueColor: _C.primary,
                            ),
                            _row(
                              'Razorpay Payment ID',
                              _orNA(p.paymentId),
                              copy: p.paymentId,
                              mono: true,
                            ),
                            _row('Payment Method', method),
                            _row('Paid Amount', _money(p.paidAmount)),
                            _row('Created At', _fmtDateTime(p.createdAt)),
                            _row('Expires At', _fmtDateTime(p.expiresAt)),
                            _row('Updated At', _fmtDateTime(p.updatedAt)),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                const Icon(
                                  Icons.code_rounded,
                                  size: 15,
                                  color: _C.inkLight,
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'Webhook Response',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: _C.inkLight,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                if (webhookText.isNotEmpty)
                                  GestureDetector(
                                    onTap:
                                        () => _copy(
                                          webhookText,
                                          'Webhook response',
                                        ),
                                    child: const Icon(
                                      Icons.copy_rounded,
                                      size: 16,
                                      color: _C.primary,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              constraints: const BoxConstraints(maxHeight: 320),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child:
                                  webhookText.isEmpty
                                      ? const Text(
                                        'No webhook response available',
                                        style: TextStyle(
                                          color: _C.inkLight,
                                          fontSize: 12.5,
                                        ),
                                      )
                                      : SingleChildScrollView(
                                        child: SelectableText(
                                          webhookText,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11.5,
                                            color: _C.ink,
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
          ),
    );
  }

  Widget _row(
    String label,
    String value, {
    String? copy,
    bool mono = false,
    bool bold = false,
    Color? valueColor,
  }) {
    final canCopy = copy != null && copy.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFEEF2F8))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: _C.inkLight,
                fontSize: 12.5,
              ),
            ),
          ),
          Expanded(
            flex: 6,
            child: Text(
              value,
              style: TextStyle(
                color: valueColor ?? _C.ink,
                fontSize: 13,
                fontFamily: mono ? 'monospace' : null,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          if (canCopy)
            GestureDetector(
              onTap: () => _copy(copy, label),
              child: const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.copy_rounded, size: 15, color: _C.primary),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LIST CARD
// ─────────────────────────────────────────────────────────────────────────────

class _PaymentCard extends StatelessWidget {
  final _Payment payment;
  final VoidCallback onTap;
  const _PaymentCard({required this.payment, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = payment;
    final color = _statusColor(p.status);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _C.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _C.primary.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _orNA(p.id),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _C.primary,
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
                        _orNA(p.userId),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _C.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Package: ${_orNA(p.packageId)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _C.inkLight,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_statusIcon(p.status), size: 13, color: color),
                          const SizedBox(width: 4),
                          Text(
                            _statusLabel(p.status),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _money(p.packageAmount),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Ref: ${_orNA(p.paymentRefId)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontFamily: 'monospace',
                color: _C.inkLight,
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1, color: _C.border),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _meta(
                    Icons.calendar_today_rounded,
                    'Created',
                    _fmtDateTime(p.createdAt),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _meta(
                    Icons.timer_off_rounded,
                    'Expires',
                    _fmtDateTime(p.expiresAt),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Align(
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.info_outline_rounded, size: 14, color: _C.primary),
                  SizedBox(width: 4),
                  Text(
                    'Details',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _C.primary,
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

  Widget _meta(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 12, color: _C.inkLighter),
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 10.5, color: _C.inkLighter),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _C.ink,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
