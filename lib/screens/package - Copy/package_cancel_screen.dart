// lib/screens/PackageOrders/package_cancel_screen.dart
//
// Package Cancellation — a full page (replaces the old bottom sheets).
// Looks like the Package Order Detail screen, but instead of the 30-day
// schedule grid it shows everything needed to cancel the package:
//
//   • App bar  : user name + id, then Call / SMS / WhatsApp / Location
//   • Summary  : package name · value / dates · ends in / progress
//                (+ [Summary] button on a cancelled package)
//   • Details  : package + customer details (cancel mode only)
//   • Delivery : delivered / pending / cancelled counts
//   • Products : every product with delivered/actual + cancelled counts
//   • Action   : depends on the package status
//        Active / not cancelled → raise the cancellation
//                                 (reason + refund mode → raise_package_cancellation)
//        Cancelled              → the cancellation request
//                                 Pending  : market price per product + reason
//                                            → approve / reject
//                                 Otherwise: read-only info (+ "View Schedule")
//
// Pops with a [PkgCancelFlowResult]:
//   changed  → the package was cancelled / the request was approved or rejected
//   schedule → the user asked to open the delivery schedule
//   (the [Summary] button no longer pops — it pushes the Summary page on top)
//   none     → nothing happened
//
// Models, theme, API and helpers come from package_orders_screen.dart.

import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package_order_detail_screen.dart';
import 'package_orders_screen.dart';

// Product name shown everywhere = qs_product_name + qs_qty + qs_unit
// (same rule as the detail screen).
String _pLabel(PkgItem it) {
  final base =
      it.qsProductName.trim().isNotEmpty
          ? it.qsProductName.trim()
          : it.displayName;
  final qu = it.qtyLabel;
  return qu.isEmpty ? base : '$base $qu';
}

// '2026-09-03 11:41:11' → '03 Sep, 11:41 AM' (raw text if it can't be parsed).
String _fmtDT(String s) {
  final t = s.trim();
  if (t.isEmpty) return '';
  final d = DateTime.tryParse(t);
  return d == null ? t : DateFormat('dd MMM, hh:mm a').format(d);
}

class _ProdStat {
  final String name;
  final bool milk;
  int total = 0; // deliveries that still count (not cancelled / skipped)
  int delivered = 0;
  int cancelled = 0;
  int skipped = 0;
  _ProdStat(this.name, this.milk);
  int get remaining => total - delivered;
  // Every delivery the package originally had for this product
  // (still counting + cancelled) — the "out of" in delivered/actual.
  int get actual => total + cancelled;
}

class _Totals {
  int delivered = 0;
  int pending = 0;
  int skipped = 0;
  int cancelled = 0;
  int upcoming = 0; // pending deliveries after today (they stop on cancel)
}

class PackageCancelScreen extends StatefulWidget {
  final PkgOrder order;
  final String empId;
  final String empName;

  /// When true (opened from a customer's page) the "Approve / Reject" card is
  /// not shown on a cancelled package; the request is view-only. Default false.
  final bool hideApprovalActions;

  const PackageCancelScreen({
    super.key,
    required this.order,
    required this.empId,
    required this.empName,
    this.hideApprovalActions = false,
  });

  @override
  State<PackageCancelScreen> createState() => _PackageCancelScreenState();
}

class _PackageCancelScreenState extends State<PackageCancelScreen> {
  final PackageOrderApi _api = PackageOrderApi();

  late PkgOrder _order;
  PkgCancelRequest? _request;
  bool _loading = true;
  String _error = '';
  String _requestError = '';
  bool _busy = false;

  // Form
  final TextEditingController _reasonCtrl = TextEditingController();
  final Map<String, TextEditingController> _priceCtrls = {};
  String? _formError;

  // Only Hyviun Wallet can be chosen for now; the other modes are shown
  // blurred and can't be tapped.
  static const String _onlyRefund = 'Hyviun Wallet';
  String _refund = _onlyRefund;
  static const _refundOptions = <List<dynamic>>[
    ['Cash', Icons.payments_rounded, Color(0xFF10B981)],
    ['Hyviun Wallet', Icons.account_balance_wallet_rounded, Color(0xFF4F46E5)],
    ['UPI', Icons.smartphone_rounded, Color(0xFFF59E0B)],
    ['Bank Transfer', Icons.account_balance_rounded, Color(0xFF3B82F6)],
  ];

  /// Status taken from the list card (the detail payload has no list status).
  late final String _status = widget.order.detail.cardStatus;
  bool get _isApproval => _status == 'Cancelled';
  PkgOrder get order => _order;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    _load();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    for (final c in _priceCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _key(PkgCancelProduct p) =>
      p.productId.isNotEmpty ? p.productId : '${p.productName}|${p.planType}';

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = '';
      _requestError = '';
    });
    try {
      final o = await _api.fetchPackageDetail(widget.order.detail.referenceId);
      if (!mounted) return;
      _order = o;
    } catch (e) {
      if (!mounted) return;
      _error = e.toString().replaceFirst('Exception: ', '');
    }
    if (_isApproval) {
      try {
        final r = await _api.fetchCancelRequest(
          widget.order.detail.referenceId,
        );
        if (!mounted) return;
        _request = r;
        if (r != null) {
          for (final p in r.priceable) {
            _priceCtrls.putIfAbsent(
              _key(p),
              () => TextEditingController(
                text: p.nativerPrice.toStringAsFixed(2),
              ),
            );
          }
        }
      } catch (e) {
        if (!mounted) return;
        _requestError = e.toString().replaceFirst('Exception: ', '');
      }
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  // ── Contact actions ───────────────────────────────────────────────────────
  Future<void> _call() async {
    final m = order.user.mobile;
    if (m.isEmpty) return pkgToast(context, 'No mobile number', isError: true);
    final uri = Uri(scheme: 'tel', path: m);
    if (await canLaunchUrl(uri)) launchUrl(uri);
  }

  Future<void> _sms() async {
    final m = order.user.mobile;
    if (m.isEmpty) return pkgToast(context, 'No mobile number', isError: true);
    final uri = Uri(scheme: 'sms', path: m);
    if (await canLaunchUrl(uri)) launchUrl(uri);
  }

  Future<void> _whatsApp() async {
    final m = order.user.mobile;
    if (m.isEmpty) return pkgToast(context, 'No mobile number', isError: true);
    final cleaned = m.replaceAll(RegExp(r'[^0-9]'), '');
    final number = cleaned.startsWith('91') ? cleaned : '91$cleaned';
    final uri = Uri.parse('https://wa.me/$number');
    if (await canLaunchUrl(uri)) {
      launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _maps() async {
    final parts = order.user.latLong.split(',');
    final lat = parts.isNotEmpty ? parts[0].trim() : '';
    final lng = parts.length > 1 ? parts[1].trim() : '';
    if (lat.isEmpty || lng.isEmpty) {
      pkgToast(context, 'No location available', isError: true);
      return;
    }
    final nativeUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng');
    final webUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    try {
      await launchUrl(nativeUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }
  }

  // ── Data helpers ──────────────────────────────────────────────────────────
  _Totals _totals() {
    final t = _Totals();
    final today = pkgTodayStr();
    for (final d in order.schedule) {
      for (final i in d.items) {
        if (i.canceled || d.isCancelled) {
          t.cancelled++;
        } else if (i.isSkipped || i.isStatusSkip) {
          t.skipped++;
        } else if (i.delivered || i.billed) {
          t.delivered++;
        } else {
          t.pending++;
          if (d.date.compareTo(today) > 0) t.upcoming++;
        }
      }
    }
    return t;
  }

  List<_ProdStat> _products() {
    final map = <String, _ProdStat>{};
    for (final d in order.schedule) {
      for (final i in d.items) {
        final n = _pLabel(i);
        if (n.isEmpty) continue;
        final s = map.putIfAbsent(n, () => _ProdStat(n, i.isMilk));
        if (i.canceled || d.isCancelled) {
          s.cancelled++;
        } else if (i.isSkipped || i.isStatusSkip) {
          s.skipped++;
        } else {
          s.total++;
          if (i.delivered || i.billed) s.delivered++;
        }
      }
    }
    return map.values.toList();
  }

  static const _emojiMap = <List<String>>[
    ['milk', '🥛'],
    ['curd', '🥣'],
    ['yogurt', '🥣'],
    ['butter', '🧈'],
    ['ghee', '🧈'],
    ['paneer', '🧀'],
    ['cheese', '🧀'],
    ['egg', '🥚'],
    ['almond', '🌰'],
    ['cashew', '🥜'],
    ['peanut', '🥜'],
    ['walnut', '🫘'],
    ['bread', '🍞'],
    ['water', '💧'],
  ];

  String _emojiFor(String name, bool milk) {
    if (milk) return '🥛';
    final n = name.toLowerCase();
    for (final e in _emojiMap) {
      if (n.contains(e[0])) return e[1];
    }
    return '📦';
  }

  // ── Submit ────────────────────────────────────────────────────────────────
  Future<void> _submitCancel() async {
    if (_busy) return;
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      setState(() => _formError = 'Please enter a cancellation reason');
      return;
    }
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    _busy = true;
    pkgShowLoading(context, 'Cancelling package…');
    final res = await _api.cancelPackage(
      referenceId: order.detail.referenceId,
      reason: reason,
      refundMode: _refund,
      empId: widget.empId,
      empName: widget.empName,
    );
    _busy = false;
    if (!mounted) return;
    pkgHideLoading(context);
    if (res.ok) {
      pkgToast(
        context,
        'Package cancelled. Refund via $_refund within 7 working days.',
      );
      Navigator.pop(context, PkgCancelFlowResult.changed);
      return;
    }
    pkgToast(
      context,
      res.message.isEmpty ? 'Cancellation failed' : res.message,
      isError: true,
    );
  }

  Future<void> _submitDecision({required bool approve}) async {
    final req = _request;
    if (req == null || _busy) return;
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      setState(
        () =>
            _formError =
                approve
                    ? 'Please enter an approval reason'
                    : 'Please enter a rejection reason',
      );
      return;
    }
    // One price per unique product — the backend applies it to every
    // cancel_request row that shares the product_id.
    final prices = <Map<String, dynamic>>[];
    if (approve) {
      for (final p in req.priceable) {
        final v = double.tryParse(_priceCtrls[_key(p)]?.text.trim() ?? '');
        if (v == null || v < 0) {
          setState(
            () =>
                _formError = 'Enter a valid market price for ${p.productName}',
          );
          return;
        }
        prices.add({'product_id': p.productId, 'market_price': v});
      }
    }
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    _busy = true;
    pkgShowLoading(
      context,
      approve ? 'Approving cancellation…' : 'Rejecting cancellation…',
    );
    final res =
        approve
            ? await _api.approveCancelRequest(
              cancellationId: req.cancellationId,
              empId: widget.empId,
              empName: widget.empName,
              reason: reason,
              productPrices: prices,
            )
            : await _api.rejectCancelRequest(
              cancellationId: req.cancellationId,
              empId: widget.empId,
              empName: widget.empName,
              reason: reason,
            );
    _busy = false;
    if (!mounted) return;
    pkgHideLoading(context);
    if (res.ok) {
      pkgToast(
        context,
        res.message.isNotEmpty
            ? res.message
            : (approve
                ? 'Cancellation approved. Refund via ${req.modeOfRefund} within 7 working days.'
                : 'Cancellation rejected.'),
      );
      Navigator.pop(context, PkgCancelFlowResult.changed);
      return;
    }
    pkgToast(
      context,
      res.message.isEmpty
          ? (approve ? 'Approval failed' : 'Rejection failed')
          : res.message,
      isError: true,
    );
  }

  // ── BUILD ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PkgTheme.bg,
      appBar: _buildAppBar(),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
          children: [
            _buildSummaryCard(),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: PkgTheme.primary,
                  ),
                ),
              )
            else ...[
              if (_error.isNotEmpty) _errorCard(_error),
              if (_isApproval) ..._approvalSections() else ..._raiseSections(),
            ],
          ],
        ),
      ),
    );
  }

  // Sections for the "raise cancellation" mode
  List<Widget> _raiseSections() => [
    _detailsCard(),
    _deliveryCard(),
    _productsCard(),
    _raiseForm(),
  ];

  // Sections for the "cancelled package → request" mode
  List<Widget> _approvalSections() {
    final r = _request;
    return [
      _deliveryCard(),
      _productsCard(),
      if (r == null) _noRequestCard() else _requestCard(r),
      if (r != null && r.isPending && !widget.hideApprovalActions)
        _decisionForm(r),
      if (r != null && (!r.isPending || widget.hideApprovalActions))
        _closedActions(),
    ];
  }

  // ── App bar ───────────────────────────────────────────────────────────────
  PreferredSizeWidget _buildAppBar() {
    final u = order.user;
    Widget action(String tip, Widget icon, VoidCallback onTap) => IconButton(
      tooltip: tip,
      icon: icon,
      onPressed: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
    );

    return AppBar(
      backgroundColor: PkgTheme.card,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: PkgTheme.ink),
        onPressed: () => Navigator.pop(context, PkgCancelFlowResult.none),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            u.userName.isEmpty ? '—' : u.userName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: PkgTheme.ink,
            ),
          ),
          Text(
            _isApproval ? 'Cancellation request' : 'Cancel package',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: PkgTheme.danger,
            ),
          ),
        ],
      ),
      actions: [
        action(
          'Call',
          const Icon(Icons.call_rounded, color: PkgTheme.primary, size: 21),
          _call,
        ),
        action(
          'SMS',
          const Icon(Icons.sms_rounded, color: PkgTheme.success, size: 21),
          _sms,
        ),
        action(
          'WhatsApp',
          const Icon(Icons.chat_rounded, color: Color(0xFF25D366), size: 21),
          _whatsApp,
        ),
        action(
          'Open in Maps',
          Icon(
            Icons.location_on_rounded,
            color: u.latLong.isNotEmpty ? PkgTheme.danger : PkgTheme.muted,
            size: 22,
          ),
          _maps,
        ),
        const SizedBox(width: 6),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: PkgTheme.line),
      ),
    );
  }

  // ── Summary card — same as the Package Order Detail summary card ─────────
  //   customer block (name · status · id · address · mobile)
  //   package name · items count · value
  //   dates · ends in
  //   progress bar … delivered/total
  //   [Summary] (cancelled package)
  // No product chooser here.
  Widget _buildSummaryCard() {
    final d = order.detail;
    final st = _status;
    final isCancelled = st == 'Cancelled';
    final statusColor =
        st == 'Completed'
            ? const Color(0xFFD97706)
            : isCancelled
            ? PkgTheme.danger
            : PkgTheme.success;

    final ends = d.daysUntilEnd;
    final endsColor =
        ends == null
            ? PkgTheme.muted
            : ends <= 7
            ? PkgTheme.danger
            : ends <= 15
            ? PkgTheme.accent
            : PkgTheme.primary;
    final endsText =
        ends == null
            ? ''
            : d.endsInLabel.isNotEmpty
            ? d.endsInLabel
            : 'Ends in $ends d';

    final total = order.startTotal;
    final done = order.startDelivered;
    final progress = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        decoration: BoxDecoration(
          color: PkgTheme.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isCancelled ? const Color(0xFFD1D5DB) : PkgTheme.line,
          ),
          boxShadow: [
            BoxShadow(
              color: (isCancelled ? const Color(0xFF6B7280) : PkgTheme.primary)
                  .withOpacity(0.07),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            color: PkgTheme.card,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Customer details (same as the detail screen's Summary card)
                _userBlock(st, statusColor),

                // Row 1: package name | items count | value
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        d.packageName.isEmpty ? '—' : d.packageName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: PkgTheme.ink,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.inventory_2_rounded,
                      size: 13,
                      color: PkgTheme.muted,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${order.itemsCount}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: PkgTheme.muted,
                      ),
                    ),
                    const SizedBox(width: 10),
                    pkgPrice(
                      d.totalValue,
                      const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.primaryDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),

                // Row 2: package dates | ends in
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${pkgFmtDateNum(d.startDate)} – ${pkgFmtDateNum(d.endDate)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: PkgTheme.muted,
                        ),
                      ),
                    ),
                    if (endsText.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.hourglass_bottom_rounded,
                        size: 12,
                        color: PkgTheme.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        endsText,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: endsColor,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),

                // Progress bar (delivered / total)
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: progress.toDouble()),
                          duration: const Duration(milliseconds: 600),
                          curve: Curves.easeOutCubic,
                          builder:
                              (_, v, __) => LinearProgressIndicator(
                                value: v,
                                minHeight: 7,
                                backgroundColor: const Color(0xFFE5E7EB),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  statusColor,
                                ),
                              ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$done/$total',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.muted,
                      ),
                    ),
                  ],
                ),

                // [Summary] — opens the same Summary page as the detail screen
                if (_isApproval) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: _cardButton(
                      'Summary',
                      Icons.list_alt_rounded,
                      PkgTheme.primary,
                      _openSummary,
                      filled: true,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Customer block (name · status · id · address · mobile) — copied from the
  /// Package Order Detail summary card.
  Widget _userBlock(String st, Color statusColor) {
    final u = order.user;
    final address = [
      u.address,
      u.area,
      u.city,
    ].where((e) => e.trim().isNotEmpty).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.person_rounded, size: 14, color: PkgTheme.muted),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                u.userName.isEmpty ? '—' : u.userName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: PkgTheme.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.13),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                st,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            const Icon(Icons.badge_outlined, size: 11, color: PkgTheme.muted),
            const SizedBox(width: 3),
            Text(
              pkgShortId(u.userId),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: PkgTheme.muted,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(
              Icons.location_on_rounded,
              size: 13,
              color:
                  u.latLong.isNotEmpty
                      ? const Color(0xFF34A853)
                      : PkgTheme.muted,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: GestureDetector(
                onTap: u.latLong.isNotEmpty ? _maps : null,
                child: Text(
                  address.isEmpty ? '—' : address,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: PkgTheme.muted),
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (u.mobile.isNotEmpty)
              GestureDetector(
                onTap: _call,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.call_rounded,
                      size: 13,
                      color: PkgTheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      u.mobile,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: PkgTheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Container(height: 1, color: PkgTheme.line),
        const SizedBox(height: 10),
      ],
    );
  }

  // Opens the Summary page ON TOP of this screen (it is the detail screen's
  // own Summary page, in summary-only mode), so Back returns here.
  void _openSummary() {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => PackageOrderDetailScreen(
              order: order,
              employee: {
                'employee_id': widget.empId,
                'employee_name': widget.empName,
              },
              summaryOnly: true,
            ),
      ),
    );
  }

  Widget _cardButton(
    String label,
    IconData icon,
    Color color,
    VoidCallback onTap, {
    bool filled = false,
  }) => SizedBox(
    height: 40,
    child: OutlinedButton.icon(
      onPressed: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      icon: Icon(icon, size: 17),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
      ),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        backgroundColor: filled ? color : null,
        foregroundColor: filled ? Colors.white : color,
        side: BorderSide(color: color, width: 1.3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );

  // ── Reusable bits ─────────────────────────────────────────────────────────
  Widget _section(
    String title,
    IconData icon,
    Widget child, {
    Color accent = PkgTheme.primary,
    Widget? trailing,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PkgTheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PkgTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: PkgTheme.ink,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: PkgTheme.line),
          const SizedBox(height: 10),
          child,
        ],
      ),
    ),
  );

  Widget _kv(String k, String v, {Color? valueColor}) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          k,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: PkgTheme.muted,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          v.isEmpty ? '—' : v,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: valueColor ?? PkgTheme.ink,
          ),
        ),
      ],
    ),
  );

  Widget _kvRow(String k1, String v1, String k2, String v2) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_kv(k1, v1), const SizedBox(width: 10), _kv(k2, v2)],
    ),
  );

  Widget _label(String t, {bool required = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: RichText(
      text: TextSpan(
        text: t,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: PkgTheme.ink,
        ),
        children: [
          if (required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: PkgTheme.danger),
            ),
        ],
      ),
    ),
  );

  Widget _btn(
    String label,
    IconData icon,
    Color color,
    VoidCallback onTap, {
    bool filled = false,
  }) => Expanded(
    child: SizedBox(
      height: 42,
      child: OutlinedButton.icon(
        onPressed: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        icon: Icon(icon, size: 17),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          backgroundColor: filled ? color : null,
          foregroundColor: filled ? Colors.white : color,
          side: BorderSide(color: color, width: 1.3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ),
  );

  Widget _errorCard(String msg) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: const Border(
          left: BorderSide(color: PkgTheme.danger, width: 4),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: PkgTheme.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              msg,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF7F1D1D)),
            ),
          ),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ],
      ),
    ),
  );

  // ── Package + customer details ────────────────────────────────────────────
  Widget _detailsCard() {
    final d = order.detail;
    final u = order.user;
    final address = [
      u.address,
      u.addressTwo,
      u.area,
      u.city,
      u.pincode,
    ].where((e) => e.trim().isNotEmpty).join(', ');
    return _section(
      'Package Details',
      Icons.info_outline_rounded,
      Column(
        children: [
          _kvRow('PACKAGE', d.packageName, 'REFERENCE ID', d.referenceId),
          _kvRow(
            'START DATE',
            pkgFmtDate(d.startDate),
            'END DATE',
            pkgFmtDate(d.endDate),
          ),
          _kvRow(
            'DURATION',
            '${order.durationDays} days',
            'PACKAGE VALUE',
            pkgInr(d.totalValue),
          ),
          _kvRow(
            'DELIVERIES',
            '${order.startDelivered} of ${order.startTotal} done',
            'PRODUCTS',
            '${order.itemsCount}',
          ),
          Container(height: 1, color: PkgTheme.line),
          const SizedBox(height: 10),
          _kvRow('CUSTOMER', u.userName, 'CUSTOMER ID', pkgShortId(u.userId)),
          _kvRow(
            'MOBILE',
            u.mobile,
            'WALLET BALANCE',
            pkgInr(u.closingBalance),
          ),
          Row(children: [_kv('ADDRESS', address)]),
        ],
      ),
    );
  }

  // ── Delivery status counts ────────────────────────────────────────────────
  Widget _deliveryCard() {
    final t = _totals();
    Widget chip(String label, int n, Color c, IconData icon) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: c.withOpacity(0.10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, size: 17, color: c),
            const SizedBox(height: 4),
            Text(
              '$n',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: c,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: PkgTheme.muted,
              ),
            ),
          ],
        ),
      ),
    );

    return _section(
      'Delivery Summary',
      Icons.local_shipping_rounded,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              chip(
                'Delivered',
                t.delivered,
                PkgTheme.success,
                Icons.check_circle_rounded,
              ),
              const SizedBox(width: 8),
              chip(
                'Pending',
                t.pending,
                PkgTheme.primary,
                Icons.schedule_rounded,
              ),
              const SizedBox(width: 8),
              chip(
                'Cancelled',
                t.cancelled,
                PkgTheme.danger,
                Icons.block_rounded,
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Counts are product deliveries across the whole package.',
            style: TextStyle(fontSize: 11, color: PkgTheme.muted),
          ),
        ],
      ),
    );
  }

  // ── Products ──────────────────────────────────────────────────────────────
  Widget _productsCard() {
    final list = _products();
    return _section(
      'Package Products',
      Icons.inventory_2_rounded,
      list.isEmpty
          ? const Text(
            'No products found.',
            style: TextStyle(fontSize: 12.5, color: PkgTheme.muted),
          )
          : Column(
            children: [
              for (final p in list)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PkgTheme.tint2,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PkgTheme.line),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: PkgTheme.tint,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          _emojiFor(p.name, p.milk),
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: PkgTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text.rich(
                              TextSpan(
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: PkgTheme.muted,
                                ),
                                children: [
                                  TextSpan(
                                    text:
                                        '${p.delivered}/${p.actual} delivered',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: PkgTheme.success,
                                    ),
                                  ),
                                  TextSpan(text: ' · ${p.remaining} remaining'),
                                  if (p.cancelled > 0)
                                    TextSpan(
                                      text: ' · ${p.cancelled} cancelled',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: PkgTheme.danger,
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
            ],
          ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
          color: PkgTheme.tint,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          '${list.length}',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: PkgTheme.primary,
          ),
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  // RAISE CANCELLATION FORM
  // ═════════════════════════════════════════════════════════════════════════
  Widget _raiseForm() {
    final upcoming = _totals().upcoming;
    return _section(
      'Cancel This Package',
      Icons.block_rounded,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: const Border(
                left: BorderSide(color: PkgTheme.danger, width: 4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'From tomorrow, all deliveries will be stopped.',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB91C1C),
                  ),
                ),
                if (upcoming > 0) ...[
                  const SizedBox(height: 3),
                  Text(
                    '$upcoming upcoming product ${upcoming == 1 ? 'delivery' : 'deliveries'} will be cancelled.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF7F1D1D),
                    ),
                  ),
                ],
                const SizedBox(height: 3),
                const Text(
                  'Cashback/refund will be processed within 7 working days.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF7F1D1D)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _label('Reason for Cancellation', required: true),
          TextField(
            controller: _reasonCtrl,
            maxLines: 3,
            maxLength: 250,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) {
              if (_formError != null) setState(() => _formError = null);
            },
            style: const TextStyle(fontSize: 14, color: PkgTheme.ink),
            decoration: InputDecoration(
              hintText: 'e.g. Customer changed mind, going out of town…',
              hintStyle: const TextStyle(fontSize: 13, color: PkgTheme.muted),
              errorText: _formError,
              filled: true,
              fillColor: PkgTheme.tint2,
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: PkgTheme.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: PkgTheme.line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: PkgTheme.danger,
                  width: 1.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _label('Mode of Refund'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final opt in _refundOptions)
                Opacity(
                  opacity: opt[0] == _onlyRefund ? 1 : 0.4,
                  child: GestureDetector(
                    onTap:
                        opt[0] == _onlyRefund
                            ? () {
                              HapticFeedback.selectionClick();
                              setState(() => _refund = opt[0] as String);
                            }
                            : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width:
                          (MediaQuery.of(context).size.width - 28 - 28 - 8) / 2,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color:
                            _refund == opt[0] ? PkgTheme.tint : PkgTheme.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              _refund == opt[0]
                                  ? PkgTheme.primary
                                  : PkgTheme.line,
                          width: 1.6,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            opt[1] as IconData,
                            size: 18,
                            color: opt[2] as Color,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              opt[0] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color:
                                    _refund == opt[0]
                                        ? PkgTheme.primary
                                        : PkgTheme.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _btn(
                'Go Back',
                Icons.arrow_back_rounded,
                const Color(0xFF6B7280),
                () => Navigator.pop(context, PkgCancelFlowResult.none),
              ),
              const SizedBox(width: 10),
              _btn(
                'Cancel Package',
                Icons.block_rounded,
                PkgTheme.danger,
                _submitCancel,
                filled: true,
              ),
            ],
          ),
        ],
      ),
      accent: PkgTheme.danger,
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  // CANCELLATION REQUEST (cancelled package)
  // ═════════════════════════════════════════════════════════════════════════
  Widget _noRequestCard() => _section(
    'Cancellation Request',
    Icons.hourglass_empty_rounded,
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _requestError.isNotEmpty
              ? _requestError
              : 'No cancellation request found for this package.',
          style: TextStyle(
            fontSize: 12.5,
            color: _requestError.isNotEmpty ? PkgTheme.danger : PkgTheme.muted,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (_requestError.isNotEmpty) ...[
              _btn('Retry', Icons.refresh_rounded, PkgTheme.primary, _load),
              const SizedBox(width: 10),
            ],
            _btn(
              'View Summary',
              Icons.calendar_month_rounded,
              PkgTheme.primary,
              () => Navigator.pop(context, PkgCancelFlowResult.schedule),
              filled: true,
            ),
          ],
        ),
      ],
    ),
    accent: PkgTheme.danger,
  );

  // Two-column key/value row used by the request card (tight spacing).
  Widget _infoRow(
    String k1,
    String v1,
    String k2,
    String v2, {
    bool last = false,
  }) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_kv(k1, v1), const SizedBox(width: 10), _kv(k2, v2)],
    ),
  );

  Widget _requestCard(PkgCancelRequest r) {
    final pending = r.isPending;
    final statusColor =
        r.isApproved
            ? PkgTheme.success
            : pending
            ? PkgTheme.accent
            : PkgTheme.danger;
    final byName = r.isApproved ? r.approvedByName : r.rejectedByName;
    final byAt = r.isApproved ? r.approvedAt : r.rejectedAt;
    final byReason = r.isApproved ? r.approvedReason : r.rejectionReason;
    final hasDecision = !pending && byName.isNotEmpty;

    return _section(
      'Cancellation Request',
      r.isApproved
          ? Icons.check_circle_rounded
          : pending
          ? Icons.hourglass_top_rounded
          : Icons.cancel_rounded,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _infoRow(
            'REQUESTED BY',
            r.requestedByName,
            'REQUESTED AT',
            _fmtDT(r.requestedAt),
          ),
          _infoRow(
            'REFUND MODE',
            r.modeOfRefund,
            'CANCEL REASON',
            r.cancelReason,
            last: !hasDecision,
          ),
          if (hasDecision) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(height: 1, color: PkgTheme.line),
            ),
            _infoRow(
              r.isApproved ? 'APPROVED BY' : 'REJECTED BY',
              byName,
              r.isApproved ? 'APPROVED AT' : 'REJECTED AT',
              _fmtDT(byAt),
            ),
            Row(
              children: [
                _kv(
                  r.isApproved ? 'APPROVAL REASON' : 'REJECTION REASON',
                  byReason,
                ),
              ],
            ),
          ],
        ],
      ),
      accent: statusColor,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: statusColor.withOpacity(0.14),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          r.status,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: statusColor,
          ),
        ),
      ),
    );
  }

  // ── Cashback calculation helpers ──────────────────────────────────────────
  // Days used for a product = days actually delivered (from the schedule),
  // matched to the cancel-request product by name.
  int _usedDays(PkgCancelProduct p) {
    final key = p.productName.trim().toLowerCase();
    if (key.isEmpty) return 0;
    var n = 0;
    for (final st in _products()) {
      final nm = st.name.toLowerCase();
      if (nm == key || nm.startsWith(key) || key.startsWith(nm)) {
        n += st.delivered;
      }
    }
    return n;
  }

  double _marketPrice(PkgCancelProduct p) =>
      double.tryParse(_priceCtrls[_key(p)]?.text.trim() ?? '') ?? 0;

  double _usedAmount(PkgCancelRequest r) =>
      r.priceable.fold<double>(0, (a, p) => a + _usedDays(p) * _marketPrice(p));

  static final NumberFormat _inrFmt = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '',
    decimalDigits: 2,
  );

  // Small grey ₹ + Indian-grouped number (12,34,567.00).
  Widget _inr(
    double v, {
    double size = 13,
    FontWeight weight = FontWeight.w700,
    Color color = PkgTheme.ink,
    String prefix = '',
  }) => Text.rich(
    TextSpan(
      children: [
        if (prefix.isNotEmpty)
          TextSpan(text: '$prefix ', style: TextStyle(color: color)),
        TextSpan(
          text: '₹ ',
          style: TextStyle(
            fontSize: size * 0.72,
            fontWeight: FontWeight.w600,
            color: PkgTheme.muted,
          ),
        ),
        TextSpan(text: _inrFmt.format(v)),
      ],
    ),
    style: TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );

  Widget _calcRow(Widget left, Widget right) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [Expanded(child: left), const SizedBox(width: 12), right],
    ),
  );

  Widget _cashbackCalc(PkgCancelRequest r) {
    final total = order.detail.totalValue.toDouble();
    final used = _usedAmount(r);
    final raw = total - used;
    final cashback = raw < 0 ? 0.0 : raw;
    final accent = raw < 0 ? PkgTheme.danger : PkgTheme.success;
    const small = TextStyle(fontSize: 11.5, color: PkgTheme.muted);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: PkgTheme.tint2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PkgTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CASHBACK CALCULATION',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: PkgTheme.muted,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          _calcRow(
            const Text(
              'Package price',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: PkgTheme.ink,
              ),
            ),
            _inr(total),
          ),
          const SizedBox(height: 6),
          const Text('Delivered days × market price', style: small),
          const SizedBox(height: 4),
          ...r.priceable.map(
            (p) => _calcRow(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.productName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: PkgTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_usedDays(p)} delivered × ₹ ${_inrFmt.format(_marketPrice(p))}',
                    style: small,
                  ),
                ],
              ),
              _inr(_usedDays(p) * _marketPrice(p), size: 12.5),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Divider(height: 1, color: PkgTheme.line),
          ),
          _calcRow(
            const Text(
              'Total Market Price',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: PkgTheme.ink,
              ),
            ),
            _inr(used, prefix: '−'),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Divider(height: 1, color: PkgTheme.line),
          ),
          _calcRow(
            Text(
              'Cashback',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
            _inr(cashback, size: 16, weight: FontWeight.w800, color: accent),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '₹ ${_inrFmt.format(total)} − ₹ ${_inrFmt.format(used)}',
              style: small,
            ),
          ),
          if (raw < 0)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Total market price is more than the package price — no cashback.',
                style: TextStyle(fontSize: 11, color: PkgTheme.danger),
              ),
            ),
        ],
      ),
    );
  }

  Widget _priceRow(PkgCancelProduct p) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: PkgTheme.tint2,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: PkgTheme.line),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.productName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: PkgTheme.ink,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  const Text(
                    'Nativer ',
                    style: TextStyle(fontSize: 11, color: PkgTheme.muted),
                  ),
                  pkgPrice(
                    p.nativerPrice,
                    const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: PkgTheme.ink,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 104,
          child: TextField(
            controller: _priceCtrls[_key(p)],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _formError = null),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              isDense: true,
              labelText: 'Market ₹',
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _decisionForm(PkgCancelRequest r) => _section(
    'Approve / Reject',
    Icons.gavel_rounded,
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (r.priceable.isNotEmpty) ...[
          _label('Products & Market Prices'),
          ...r.priceable.map(_priceRow),
          _cashbackCalc(r),
        ],
        if (r.packageItem != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${r.packageItem!.productName} (Package) will be auto-approved once all products are approved.',
              style: const TextStyle(fontSize: 11.5, color: PkgTheme.muted),
            ),
          ),
        const SizedBox(height: 6),
        _label('Reason', required: true),
        TextField(
          controller: _reasonCtrl,
          minLines: 2,
          maxLines: 4,
          onChanged: (_) {
            if (_formError != null) setState(() => _formError = null);
          },
          decoration: InputDecoration(
            hintText: 'Reason for approval / rejection…',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (_formError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _formError!,
              style: const TextStyle(
                fontSize: 12,
                color: PkgTheme.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(12),
            border: const Border(
              left: BorderSide(color: PkgTheme.success, width: 4),
            ),
          ),
          child: Text(
            'Once approved, refund will be processed via ${r.modeOfRefund.isEmpty ? 'the selected mode' : r.modeOfRefund} within 7 working days.',
            style: const TextStyle(fontSize: 12, color: Color(0xFF065F46)),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            _btn(
              'Reject',
              Icons.close_rounded,
              PkgTheme.danger,
              () => _submitDecision(approve: false),
            ),
            const SizedBox(width: 10),
            _btn(
              'Approve',
              Icons.check_rounded,
              PkgTheme.success,
              () => _submitDecision(approve: true),
              filled: true,
            ),
          ],
        ),
      ],
    ),
    accent: PkgTheme.accent,
  );

  Widget _closedActions() => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        _btn(
          'Close',
          Icons.close_rounded,
          PkgTheme.muted,
          () => Navigator.pop(context, PkgCancelFlowResult.none),
        ),
        const SizedBox(width: 10),
        _btn(
          'View Schedule',
          Icons.calendar_month_rounded,
          PkgTheme.primary,
          () => Navigator.pop(context, PkgCancelFlowResult.schedule),
          filled: true,
        ),
      ],
    ),
  );
}
