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
//   • Local search (user, package, ref id, razorpay ids)
//   • Pull-to-refresh
//   • CLEAN CARD (light):
//       round initials avatar → name → mobile → status pill (dot)
//       → [order type badge · payment type · price] → link box + Copy + WhatsApp
//       → divider → date time · Details
//       tap card → details modal · tap Details → expands the Bill Summary
//   • DETAILS SHEET (blue theme): package / order, payment option,
//     paid / pending / expired block, all fields (no bill summary)
//
// acon (employee_id / session_id) is added by ApiService.callApi(requireAuth).
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_service.dart';

class _C {
  static const white = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF2F4FA);
  static const ink = Color(0xFF111318);
  static const inkLight = Color(0xFF6B7280);
  static const inkLighter = Color(0xFF9AA1AC);
  static const border = Color(0xFFE4E8F0);
  static const primary = Color(0xFF3B6FFF);
  static const primaryDark = Color(0xFF2F5BE0);
  static const primaryDeep = Color(0xFF6C4EFF);
  static const success = Color(0xFF10B981);
  static const danger = Color(0xFFEF4444);
  static const warning = Color(0xFFF59E0B);
  static const primarySoft = Color(0xFFEAEEFF);
  static const saveGreen = Color(0xFF1B7F3B);
  static const navy = Color(0xFF14246B);
}

// ─────────────────────────────────────────────────────────────────────────────
// MODEL
// ─────────────────────────────────────────────────────────────────────────────

class _Payment {
  final Map<String, dynamic> raw;
  _Payment(this.raw);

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

  int get idNum => int.tryParse(id) ?? 0;

  // ── request_data (JSON string saved when the link was generated) ───────
  late final Map<String, dynamic> req = _parseReq();

  Map<String, dynamic> _parseReq() {
    try {
      final r = raw['request_data'];
      final d = r is String ? (r.trim().isEmpty ? null : jsonDecode(r)) : r;
      if (d is Map) return d.cast<String, dynamic>();
    } catch (_) {}
    return const {};
  }

  Map<String, dynamic> _sub(String k) {
    final v = req[k];
    return v is Map ? v.cast<String, dynamic>() : const {};
  }

  Map<String, dynamic> get _vcon => _sub('vcon');
  Map<String, dynamic> get _prefill => _sub('prefill');
  Map<String, dynamic> get _bd => _sub('payment_breakdown');

  static String _t(dynamic v) => v?.toString().trim() ?? '';
  static double _n(dynamic v) => double.tryParse(_t(v)) ?? 0;

  String get userName {
    final a = _t(_vcon['user_name']);
    return a.isNotEmpty ? a : _t(_prefill['name']);
  }

  /// first 5 chars of the id are hidden (same as the link screen)
  String get shortUserId => userId.length > 5 ? userId.substring(5) : userId;

  String get phone => _t(_prefill['contact']);
  String get packageName => _t(req['package_name']);

  /// Total Payment / Minimum Payment / Package Only / Current Order Only …
  String get paymentType {
    final a = _s('payment_type');
    return a.isNotEmpty ? a : _t(req['payment_type']);
  }

  bool get isOrder => packageId == 'ORDER';
  bool get isCollection => packageId == 'COLLECTION';

  /// ORDER → Live Order · COLLECTION → Collection · any other id → Package
  String get typeLabel {
    if (isOrder) return 'Live Order';
    if (isCollection) return 'Collection';
    return packageId.isEmpty ? '' : 'Package';
  }

  Color get typeColor {
    if (isOrder) return const Color(0xFFF97316); // orange
    if (isCollection) return const Color(0xFF0EA5E9); // sky
    return _C.primaryDeep; // package
  }

  IconData get typeIcon {
    if (isOrder) return Icons.bolt_rounded;
    if (isCollection) return Icons.account_balance_wallet_rounded;
    return Icons.inventory_2_rounded;
  }

  /// the link to share (short url first)
  String get link {
    final s = _s('short_url');
    return s.isNotEmpty ? s : paymentUrl;
  }

  // ── bill breakdown (falls back to the plain package_amount) ─────────────
  bool get hasBreakdown => _bd.isNotEmpty;
  double get bdPackage =>
      hasBreakdown ? _n(_bd['package_amount']) : _n(raw['package_amount']);
  double get bdDue => _n(_bd['existing_due']);
  double get bdDelivery => _n(_bd['delivery_charge']);
  double get bdPlatform => _n(_bd['platform_fee']);
  double get bdHandling => _n(_bd['handling_fee']);
  double get bdGst => _n(_bd['gst']);
  double get bdCharges {
    final c = double.tryParse(_t(_bd['charges_total']));
    return c ?? (bdDelivery + bdPlatform + bdHandling + bdGst);
  }

  double get bdTotal {
    final t = double.tryParse(_t(_bd['total_amount']));
    return t ?? (bdPackage + bdDue + bdCharges);
  }

  // ── texts for the details ────────────────────────────────────────────────
  String get subtitleLine {
    if (isCollection) return _t(req['note']);
    final slot = _t(_vcon['slot_name']);
    final String main;
    if (isOrder) {
      final d =
          _t(_vcon['modify_date']).isNotEmpty
              ? _t(_vcon['modify_date'])
              : _s('package_start_date');
      main = d.isEmpty ? '' : 'Delivery ${_fmtDate(d)}';
    } else {
      final a = _s('package_start_date');
      final b = _s('package_end_date');
      main =
          a.isEmpty
              ? ''
              : (b.isEmpty ? _fmtDate(a) : '${_fmtDate(a)} to ${_fmtDate(b)}');
    }
    if (slot.isEmpty) return main;
    return main.isEmpty ? slot : '$main  ·  $slot';
  }

  /// ordered items → "wallnet 250 g pack · Qty 1 Grams"
  List<String> get itemLabels {
    final items = req['order_items'];
    if (items is! List) return const [];
    return items
        .whereType<Map>()
        .map((m) {
          final name = _t(m['product_name']);
          final qty = _t(m['qty']);
          final unit = _t(m['unit']);
          if (qty.isEmpty) return name;
          return '$name · Qty $qty${unit.isEmpty ? '' : ' $unit'}';
        })
        .where((e) => e.isNotEmpty)
        .toList();
  }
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

/// "2026-10-31" → "31 Oct 2026"
String _fmtDate(String s) {
  if (s.isEmpty) return 'N/A';
  final d = DateTime.tryParse(s.split(' ').first);
  if (d == null) return s;
  return '${_p(d.day)} ${_kMonths[d.month - 1]} ${d.year}';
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

void _snack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: error ? _C.danger : _C.success,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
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

  List<_Payment> get _filtered {
    final q = _query.toLowerCase();
    if (q.isEmpty) return _all;
    return _all.where((p) {
      return p.id.toLowerCase().contains(q) ||
          p.userName.toLowerCase().contains(q) ||
          p.packageName.toLowerCase().contains(q) ||
          p.phone.contains(q) ||
          p.paymentType.toLowerCase().contains(q) ||
          p.userId.toLowerCase().contains(q) ||
          p.packageId.toLowerCase().contains(q) ||
          p.paymentRefId.toLowerCase().contains(q) ||
          p.orderId.toLowerCase().contains(q) ||
          p.linkId.toLowerCase().contains(q) ||
          p.paymentId.toLowerCase().contains(q);
    }).toList();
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
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final p = list[i];
                  return _PaymentCard(
                    payment: p,
                    onDetails: () => _showDetail(p),
                  );
                },
              ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // DETAILS SHEET (blue theme)
  // ─────────────────────────────────────────────────────────────────────

  void _showDetail(_Payment p) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => DraggableScrollableSheet(
            initialChildSize: 0.88,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            expand: false,
            builder: (ctx, scroll) => _DetailSheet(payment: p, scroll: scroll),
          ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LIST CARD — clean style
//   avatar (initials) → name → mobile → status pill
//   → big amount + payment type chip → link box + Copy + WhatsApp
//   → divider → date time · Details (expands bill summary)
// ─────────────────────────────────────────────────────────────────────────────

class _PaymentCard extends StatefulWidget {
  final _Payment payment;
  final VoidCallback onDetails;
  const _PaymentCard({required this.payment, required this.onDetails});

  @override
  State<_PaymentCard> createState() => _PaymentCardState();
}

class _PaymentCardState extends State<_PaymentCard> {
  bool _copied = false;
  bool _expanded = false;
  final GlobalKey _gstKey = GlobalKey();

  _Payment get p => widget.payment;

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: p.link));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  /// digits only, with the India code added → "919876543210" (null if invalid)
  String? _waNumber(String raw) {
    var d = raw.replaceAll(RegExp(r'\D'), '');
    if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
    if (d.length == 10) d = '91$d';
    return d.length >= 10 ? d : null;
  }

  /// open the phone app with the customer's number
  Future<void> _call() async {
    final number = p.phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (number.isEmpty) {
      _snack(context, 'Customer mobile number not available', error: true);
      return;
    }
    try {
      final ok = await launchUrl(
        Uri(scheme: 'tel', path: number),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        _snack(context, 'Could not open the phone app', error: true);
      }
    } catch (_) {
      if (mounted) _snack(context, 'Could not open the phone app', error: true);
    }
  }

  Future<void> _share() async {
    final num = _waNumber(p.phone);
    if (num == null) {
      _snack(context, 'Customer mobile number not available', error: true);
      return;
    }
    final who = p.userName.isEmpty ? '' : ' ${p.userName}';
    final pkg = p.packageName.isEmpty ? 'your order' : p.packageName;
    final msg =
        'Hello$who,\n\nHere is your Hyviun payment link for $pkg '
        '(${_inr(p.bdTotal)}):\n${p.link}';
    final uri = Uri.parse(
      'https://wa.me/$num?text=${Uri.encodeComponent(msg)}',
    );
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        _snack(context, 'Could not open WhatsApp', error: true);
      }
    } catch (_) {
      if (mounted) _snack(context, 'Could not open WhatsApp', error: true);
    }
  }

  // ── colours for the status pill / avatar (bg, text, dot) ────────────────
  (Color, Color, Color) get _statusTone {
    switch (p.status) {
      case 'paid':
        return (const Color(0xFFD1FAE5), const Color(0xFF047857), _C.success);
      case 'pending':
        return (const Color(0xFFFEF3C7), const Color(0xFF92400E), _C.warning);
      case 'expired':
        return (const Color(0xFFFEE2E2), const Color(0xFFB91C1C), _C.danger);
      default:
        return (
          const Color(0xFFF3F4F6),
          const Color(0xFF4B5563),
          _C.inkLighter,
        );
    }
  }

  Color _darken(Color c, [double amount = 0.16]) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .toColor();
  }

  /// "2026-10-31 15:20:00" → "31 Oct 2026, 3:20 PM"
  String _cardDateTime(String s) {
    if (s.isEmpty) return 'N/A';
    final parsed = DateTime.tryParse(s.replaceFirst(' ', 'T'));
    if (parsed == null) return s;
    final d = parsed.isUtc ? parsed.toLocal() : parsed;
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final ap = d.hour < 12 ? 'AM' : 'PM';
    return '${d.day} ${_kMonths[d.month - 1]} ${d.year}, $h12:${_p(d.minute)} $ap';
  }

  @override
  Widget build(BuildContext context) {
    // card:  header → [type · payment type · price] → link row → divider
    //        → [date time · Details]  → (expanded) bill summary
    // tap the card → details modal · tap "Details" → expand / collapse bill
    return GestureDetector(
      onTap: widget.onDetails,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        decoration: _cardDecoration(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _top(),
            const SizedBox(height: 8),
            _amountRow(),
            if (p.link.isNotEmpty) ...[
              const SizedBox(height: 8),
              _linkSection(),
            ],
            const SizedBox(height: 8),
            Container(height: 1, color: _C.border),
            const SizedBox(height: 2),
            _footer(),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child:
                  _expanded
                      ? Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 8),
                        child: _billSummary(),
                      )
                      : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  // ── initials avatar (round) ─────────────────────────────────────────────
  String get _initials {
    final parts =
        p.userName.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts[1][0]).toUpperCase();
  }

  Widget _avatar() {
    final (bg, fg, _) = _statusTone;
    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Text(
        _initials,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }

  // ── avatar + name + mobile  |  status pill ──────────────────────────────
  Widget _top() {
    final name = p.userName.isEmpty ? 'Customer' : p.userName;
    final (pillBg, pillFg, dot) = _statusTone;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _avatar(),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _C.ink,
                  letterSpacing: -0.2,
                ),
              ),
              if (p.phone.isNotEmpty)
                // tap the number → opens the phone dialer
                GestureDetector(
                  onTap: _call,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      p.phone,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: _C.inkLight,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // status pill — dot + label, top right
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: pillBg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Text(
                _statusLabel(p.status),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: pillFg,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── price: small grey ₹ + big value + small grey decimals ────────────────
  Widget _bigAmount(double v) {
    final parts = _inrNum(v, fixed2: true).split('.');
    final decimals = parts.length > 1 ? '.${parts[1]}' : '';
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text: '₹',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: _C.inkLighter,
            ),
          ),
          const WidgetSpan(child: SizedBox(width: 3)),
          TextSpan(
            text: parts[0],
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: _C.ink,
              letterSpacing: -0.5,
            ),
          ),
          TextSpan(
            text: decimals,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _C.inkLighter,
            ),
          ),
        ],
      ),
    );
  }

  // ── [order type badge] [payment type]  ……  [price] ───────────────────────
  Widget _amountRow() {
    final typeFg = _darken(p.typeColor);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (p.typeLabel.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: p.typeColor.withOpacity(0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(p.typeIcon, size: 12, color: typeFg),
                const SizedBox(width: 3),
                Text(
                  p.typeLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: typeFg,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child:
                p.paymentType.isEmpty
                    ? const SizedBox.shrink()
                    : Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDF1FA),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        p.paymentType,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _C.navy,
                        ),
                      ),
                    ),
          ),
        ),
        const SizedBox(width: 8),
        _bigAmount(p.bdPackage),
      ],
    );
  }

  // ── link box + Copy (outlined) + WhatsApp (solid green) ─────────────────
  Widget _linkSection() {
    final url = p.link;
    // a paid / expired link is not worth re-sending → share only while pending
    final canSend = p.status == 'pending';
    final canCopy = p.status != 'expired';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F5F9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _C.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.link_rounded, size: 17, color: _C.inkLight),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    url,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: _C.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        _iconBtn(
          icon: Icon(
            _copied ? Icons.check_rounded : Icons.copy_rounded,
            size: 18,
            color: _copied ? _C.success : _C.primaryDark,
          ),
          bg: Colors.white,
          borderColor: _copied ? _C.success : _C.primaryDark,
          onTap: canCopy ? _copyLink : null,
        ),
        const SizedBox(width: 8),
        _iconBtn(
          icon: const FaIcon(
            FontAwesomeIcons.whatsapp,
            size: 19,
            color: Colors.white,
          ),
          bg: _C.saveGreen,
          onTap: canSend ? _share : null,
        ),
      ],
    );
  }

  Widget _iconBtn({
    required Widget icon,
    required Color bg,
    required VoidCallback? onTap,
    Color? borderColor,
  }) {
    final disabled = onTap == null;
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: disabled ? 0.4 : 1,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border:
                borderColor == null
                    ? null
                    : Border.all(color: borderColor, width: 1.5),
          ),
          child: icon,
        ),
      ),
    );
  }

  // ── date time (left) · Details toggle (right) ───────────────────────────
  Widget _footer() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            _cardDateTime(p.createdAt),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: _C.inkLight,
            ),
          ),
        ),
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Details',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _C.primaryDark,
                  ),
                ),
                const SizedBox(width: 2),
                AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 220),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: _C.primaryDark,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Bill summary ────────────────────────────────────────────────────────
  Widget _billRow(
    IconData icon,
    String title,
    Widget value, {
    VoidCallback? onTap,
    Key? labelKey,
  }) {
    final row = Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: _C.primarySoft,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 18, color: _C.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              title,
              key: labelKey,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: _C.ink,
                decoration: onTap != null ? TextDecoration.underline : null,
                decorationStyle: TextDecorationStyle.dotted,
              ),
            ),
          ),
        ),
        value,
      ],
    );
    return onTap == null
        ? row
        : GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: row,
        );
  }

  Widget _billSummary() {
    final rows = <Widget>[
      _billRow(
        p.isCollection ? Icons.payments_outlined : Icons.inventory_2_outlined,
        p.isCollection
            ? 'Balance payment'
            : (p.isOrder ? 'Order value' : 'Package order value'),
        _amount(p.bdPackage, size: 14),
      ),
      if (p.bdDue > 0)
        _billRow(
          Icons.payments_outlined,
          'Due being paid now',
          _amount(p.bdDue, size: 14),
        ),
      if (p.hasBreakdown)
        _billRow(
          Icons.percent_rounded,
          'GST & Other Charges',
          _feeValue(p.bdCharges, bold: true),
          onTap: _showChargesInfo,
          labelKey: _gstKey,
        ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FD),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_rounded, size: 20, color: _C.primary),
              SizedBox(width: 10),
              Text(
                'Bill Summary',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _C.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _dashed(),
          const SizedBox(height: 14),
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            rows[i],
          ],
          const SizedBox(height: 14),
          _dashed(),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _C.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.bookmark_rounded,
                  size: 18,
                  color: _C.primary,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'To Pay',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                    Text(
                      'Inclusive of all taxes & charges',
                      style: TextStyle(fontSize: 11, color: _C.inkLight),
                    ),
                  ],
                ),
              ),
              _amount(p.bdTotal, size: 17),
            ],
          ),
        ],
      ),
    );
  }

  // ── "GST & Other Charges" breakdown popup (speech bubble + pointer) ─────
  void _showChargesInfo() {
    final box = _gstKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;

    Widget fee(String name, double amount) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _C.ink,
              ),
            ),
          ),
          _feeValue(amount),
        ],
      ),
    );

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black.withOpacity(0.35),
      transitionDuration: const Duration(milliseconds: 160),
      transitionBuilder:
          (ctx, anim, _, child) => FadeTransition(opacity: anim, child: child),
      pageBuilder: (ctx, _, __) {
        const sideGap = 24.0;
        const arrowW = 20.0;
        const arrowH = 10.0;
        final media = MediaQuery.of(ctx);
        final cardW = media.size.width - sideGap * 2;
        final above = anchor.top > 330;
        final arrowCx =
            (anchor.center.dx - sideGap)
                .clamp(24.0 + arrowW / 2, cardW - 24.0 - arrowW / 2)
                .toDouble();

        final card = Container(
          width: cardW,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _C.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: _C.navy.withOpacity(0.18),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'GST & Other Charges',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(ctx).pop(),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: _C.inkLight,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              fee('Delivery charge', p.bdDelivery),
              fee('Platform fee', p.bdPlatform),
              fee('Handling fee', p.bdHandling),
              const SizedBox(height: 8),
              _dashed(),
              const SizedBox(height: 10),
              if (p.bdGst > 0)
                fee('GST', p.bdGst)
              else ...[
                const Text(
                  'GST',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _C.ink,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Product price includes GST (if applicable)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _C.primary,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              _dashed(),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Total',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _C.ink,
                      ),
                    ),
                  ),
                  _feeValue(p.bdCharges, bold: true, plain: true),
                ],
              ),
            ],
          ),
        );

        final pointer = Padding(
          padding: EdgeInsets.only(left: arrowCx - arrowW / 2),
          child: ClipPath(
            clipper: _TriangleClipper(pointUp: !above),
            child: Container(width: arrowW, height: arrowH, color: _C.white),
          ),
        );

        final bubble = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: above ? [card, pointer] : [pointer, card],
        );

        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned(
                left: sideGap,
                width: cardW,
                bottom: above ? media.size.height - anchor.top + 4 : null,
                top: above ? null : anchor.bottom + 4,
                child: bubble,
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DETAILS SHEET — blue theme
//   package / order → payment option → status block → transaction fields
// ─────────────────────────────────────────────────────────────────────────────

class _DetailSheet extends StatefulWidget {
  final _Payment payment;
  final ScrollController scroll;
  const _DetailSheet({required this.payment, required this.scroll});

  @override
  State<_DetailSheet> createState() => _DetailSheetState();
}

class _DetailSheetState extends State<_DetailSheet> {
  _Payment get p => widget.payment;

  Future<void> _copyText(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) _snack(context, '$what copied');
  }

  @override
  Widget build(BuildContext context) {
    final method =
        p.paymentMethod.isEmpty ? 'N/A' : p.paymentMethod.toUpperCase();

    return Container(
      decoration: const BoxDecoration(
        color: _C.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // ── blue header ──
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 16, 8, 16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_C.primary, _C.primaryDark],
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.receipt_long_rounded,
                    color: _C.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Payment Transaction Details',
                        style: TextStyle(
                          color: _C.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                      Text(
                        '#${_orNA(p.id)}  ·  ${_statusLabel(p.status)}',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.85),
                          fontWeight: FontWeight.w600,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: _C.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: widget.scroll,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                _section(child: _packageSection()),
                if (p.paymentType.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _typeRow(),
                ],
                const SizedBox(height: 12),
                _statusBlock(),
                const SizedBox(height: 12),
                _section(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionTitle(
                        Icons.fact_check_rounded,
                        'Transaction Info',
                      ),
                      const SizedBox(height: 4),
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
                      _row('Updated At', _fmtDateTime(p.updatedAt), last: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── building blocks ─────────────────────────────────────────────────────
  Widget _section({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.border),
      ),
      child: child,
    );
  }

  Widget _sectionTitle(IconData icon, String text) => _SectionTitle(icon, text);

  Widget _row(
    String label,
    String value, {
    String? copy,
    bool mono = false,
    bool bold = false,
    bool last = false,
    Color? valueColor,
  }) {
    final canCopy = copy != null && copy.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border:
            last
                ? null
                : const Border(bottom: BorderSide(color: Color(0xFFEEF2F8))),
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
              onTap: () => _copyText(copy, label),
              child: const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.copy_rounded, size: 15, color: _C.primary),
              ),
            ),
        ],
      ),
    );
  }

  // ── Package / order name, dates, items ──────────────────────────────────
  Widget _packageSection() {
    const indigo = Color(0xFF2F3BC4);
    final title =
        p.packageName.isNotEmpty
            ? p.packageName
            : (p.isCollection ? 'Payment' : _orNA(p.packageId));
    final sub = p.subtitleLine;
    final items = p.itemLabels;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: _C.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _amount(p.bdPackage, size: 21, color: indigo),
          ],
        ),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            sub,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _C.inkLight,
            ),
          ),
        ],
        if (items.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in items)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF0FF),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: indigo,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          t,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: indigo,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  // ── Payment option the customer chose ───────────────────────────────────
  Widget _typeRow() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: _C.primarySoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.radio_button_checked_rounded,
            size: 20,
            color: _C.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'PAYMENT OPTION CHOSEN',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: _C.inkLight,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p.paymentType,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _C.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Paid / Pending / Expired block ──────────────────────────────────────
  Widget _statusBlock() {
    if (p.status == 'paid') return _paidBlock();

    final expired = p.status == 'expired';
    final color = expired ? _C.danger : _C.warning;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            expired ? Icons.hourglass_bottom_rounded : Icons.schedule_rounded,
            size: 22,
            color: color,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expired ? 'Link expired — not paid' : 'Awaiting payment',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  expired
                      ? 'Expired on ${_fmtDateTime(p.expiresAt)}'
                      : 'Link valid till ${_fmtDateTime(p.expiresAt)}',
                  style: const TextStyle(fontSize: 12, color: _C.inkLight),
                ),
              ],
            ),
          ),
          _amount(p.bdTotal, size: 15, color: color),
        ],
      ),
    );
  }

  Widget _paidBlock() {
    final paid = double.tryParse(p.paidAmount) ?? p.bdTotal;
    final method =
        p.paymentMethod.isEmpty ? 'N/A' : p.paymentMethod.toUpperCase();

    Widget line(String label, Widget value) => Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _C.inkLight,
              ),
            ),
          ),
          value,
        ],
      ),
    );

    TextStyle v() => const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: _C.ink,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _C.saveGreen.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _C.saveGreen.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                size: 22,
                color: _C.saveGreen,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Payment Received',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: _C.saveGreen,
                  ),
                ),
              ),
              _amount(paid, size: 18, color: _C.saveGreen),
            ],
          ),
          const SizedBox(height: 10),
          _dashed(),
          line('Paid via', Text(method, style: v())),
          line('Paid on', Text(_fmtDateTime(p.updatedAt), style: v())),
          if (p.paymentId.isNotEmpty)
            line(
              'Payment ID',
              GestureDetector(
                onTap: () => _copyText(p.paymentId, 'Payment ID'),
                behavior: HitTestBehavior.opaque,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.paymentId,
                      style: v().copyWith(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.copy_rounded, size: 14, color: _C.primary),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String text;
  const _SectionTitle(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: _C.primarySoft,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: _C.primary),
        ),
        const SizedBox(width: 10),
        Text(
          text,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: _C.ink,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SMALL WIDGETS (ported from the link screen)
// ─────────────────────────────────────────────────────────────────────────────

/// white rounded card with the soft navy shadow used on the link screen
BoxDecoration _cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(16),
  boxShadow: [
    BoxShadow(
      color: _C.navy.withOpacity(0.08),
      blurRadius: 12,
      offset: const Offset(0, 3),
    ),
  ],
);

Widget _dashed() => LayoutBuilder(
  builder: (context, box) {
    final n = (box.maxWidth / 6).floor();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(
        n,
        (_) => Container(width: 3, height: 1, color: _C.border),
      ),
    );
  },
);

/// grouped Indian number without the rupee symbol ("1,905.00")
String _inrNum(double v, {bool fixed2 = false}) {
  final isWhole = v == v.roundToDouble();
  final fixed =
      (isWhole && !fixed2) ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  final parts = fixed.split('.');
  final s = parts[0];
  String grouped;
  if (s.length <= 3) {
    grouped = s;
  } else {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final buf = <String>[];
    while (rest.length > 2) {
      buf.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) buf.insert(0, rest);
    grouped = '${buf.join(',')},$last3';
  }
  return '$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
}

String _inr(double v) => '₹${_inrNum(v)}';

String _feeStr(double v) => '₹${_inrNum(v, fixed2: true)}';

Widget _freeBadge() => const Text(
  'FREE',
  style: TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w800,
    color: _C.primary,
  ),
);

/// fee cell: 0 → blue FREE, otherwise ₹amount
Widget _feeValue(double amount, {bool bold = false, bool plain = false}) {
  if (!plain && amount <= 0) return _freeBadge();
  return Text(
    _feeStr(amount),
    style: TextStyle(
      fontSize: 14,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
      color: _C.ink,
    ),
  );
}

/// Amount with a small ₹ symbol, a little gap, then the (bigger) value.
Widget _amount(
  double v, {
  required double size,
  FontWeight weight = FontWeight.w800,
  Color color = _C.ink,
}) {
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '₹',
          style: TextStyle(
            fontSize: size * 0.62,
            fontWeight: FontWeight.w600,
            color: _C.inkLight,
          ),
        ),
        WidgetSpan(child: SizedBox(width: size * 0.22)),
        TextSpan(
          text: _inrNum(v, fixed2: true),
          style: TextStyle(fontSize: size, fontWeight: weight, color: color),
        ),
      ],
    ),
  );
}

/// small triangle used as the pointer of the charges popup
class _TriangleClipper extends CustomClipper<Path> {
  final bool pointUp;
  const _TriangleClipper({required this.pointUp});

  @override
  Path getClip(Size size) {
    final p = Path();
    if (pointUp) {
      p.moveTo(0, size.height);
      p.lineTo(size.width / 2, 0);
      p.lineTo(size.width, size.height);
    } else {
      p.moveTo(0, 0);
      p.lineTo(size.width, 0);
      p.lineTo(size.width / 2, size.height);
    }
    p.close();
    return p;
  }

  @override
  bool shouldReclip(covariant _TriangleClipper old) => old.pointUp != pointUp;
}
