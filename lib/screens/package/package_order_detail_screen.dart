// lib/screens/PackageOrders/package_order_detail_screen.dart
//
// Package Order Detail
//   • App bar  : user name + user id, then Call / SMS / WhatsApp / Location
//   • One card : package name · items count · value / dates · ends in /
//                progress bar + delivered/total — same look as the package
//                card's bottom half on the Package Orders list. The product
//                chooser (animated tiles) lives inside this same card.
//   • Schedule : day cards styled like Plan_Package.html, shown as a
//                3-column grid (default) or a full-width list. Choosing a
//                product tile in the card filters the grid to that product.
//
//   • Summary card : progress bar, then [Cancel Package] [Summary] buttons.
//                Summary opens a new page with every package detail + the
//                full delivery schedule.
//   • Day tile : tap → opens a day PAGE (not a popup). Each product row has
//                Slot (edit) · Move.
//   • Move     : opens a calendar — available days highlighted, unavailable
//                days blurred. After choosing a date you pick "only this day"
//                or "this product from this day onward" (= pause it until the
//                chosen date, shifting the later deliveries). Today's record is
//                only movable before 4:00 AM (Early Morning slot) / 4:00 PM
//                (Evening slot).
//   • Drag & drop of day tiles still works (same rules as before).
//   • All wired to the same APIs as package_orders.php (edit_package_order,
//     raise_package_cancellation).
//
// Data: the list hands over a light PkgOrder; the schedule is loaded here with
// package_order_detail (PackageOrderApi.fetchPackageDetail), and the same call
// refreshes the screen after every edit.
//
// Models, theme and helpers come from package_orders_screen.dart.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package_orders_screen.dart';


// ── Product label + move-cutoff helpers ─────────────────────────────────────
// Product name shown everywhere = qs_product_name + qs_qty + qs_unit
// (e.g. "Cow Milk 500 ml"). Falls back to the old display name if empty.
String _pLabel(PkgItem it) {
  final base =
      it.qsProductName.trim().isNotEmpty ? it.qsProductName.trim() : it.displayName;
  final qu = it.qtyLabel; // qs_qty + qs_unit (falls back to requested qty + unit)
  return qu.isEmpty ? base : '$base $qu';
}

class PackageOrderDetailScreen extends StatefulWidget {
  final PkgOrder order;
  final Map<String, dynamic> employee;
  // true → the Summary page opens on top of this screen right away
  // (used by the Cancelled-package page's [Summary] button).
  final bool openSummary;
  // true → this route IS the Summary page (no schedule page underneath).
  // Used by the Cancel screen so Back returns to the Cancel screen.
  final bool summaryOnly;
  const PackageOrderDetailScreen({
    super.key,
    required this.order,
    this.employee = const {},
    this.openSummary = false,
    this.summaryOnly = false,
  });

  @override
  State<PackageOrderDetailScreen> createState() =>
      _PackageOrderDetailScreenState();
}

class _PackageOrderDetailScreenState extends State<PackageOrderDetailScreen> {
  final Set<String> _selected = {}; // empty == "All"

  final PackageOrderApi _api = PackageOrderApi();
  final ScrollController _scroll = ScrollController();
  late PkgOrder _order;
  List<PkgSlot> _slots = [];
  Timer? _scrollTimer;
  double _dragY = 0;
  bool _working = false;
  // Rebuild signal for the pushed pages (day page / summary page): they show
  // data that lives in this State, so every setState here bumps it.
  late final ValueNotifier<int> _rev = ValueNotifier<int>(0);

  // Status bubble that travels with the finger while a day is being dragged:
  //   status -1 hidden · 0 neutral ("drag onto a day") · 1 can drop · 2 can't
  late final ValueNotifier<_DragHint> _dragHint = ValueNotifier<_DragHint>(
    const _DragHint(-1, ''),
  );
  String _dragNames = '';
  // Set while a day set is being dragged → every day tile shows its drop-zone look.
  final ValueNotifier<_DragData?> _activeDrag = ValueNotifier<_DragData?>(null);
  // Scroll controller the drag auto-scroll should drive (summary page swaps it).
  late ScrollController _dragScroll = _scroll;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _rev.value++;
  }

  StateSetter get _pageSetter => (fn) {
        fn();
        if (mounted) _rev.value++;
      };

  // Day that just received a moved set — its tile glows green for a moment.
  Set<String> _flashDates = <String>{};
  Timer? _flashTimer;
  // Short "bounce" on the tile that just received a move.
  Set<String> _bounceDates = <String>{};
  Timer? _bounceTimer;
  // Numbered badges ("1", "2", …) shown on the days that received a series move.
  Map<String, String> _moveBadges = <String, String>{};
  Timer? _badgeTimer;
  // True for ~1s after the product filter changes → day-tile items pop in.
  bool _filterPulse = false;
  Timer? _pulseTimer;

  // The exact entries that were just moved (by change-log id): they stay
  // highlighted green with a "Moved" tag on the new day so they are easy to spot.
  Set<String> _movedIds = <String>{};
  Timer? _movedTimer;

  bool _isMovedItem(PkgItem it) =>
      it.changeLogId.isNotEmpty && _movedIds.contains(it.changeLogId);

  // Every move done on this screen (single + bulk) — shown in the Summary.
  final List<_MoveGroup> _moveLog = [];
  void _logMove(String title, List<_MoveRec> recs) {
    if (recs.isEmpty) return;
    setState(() => _moveLog.insert(0, _MoveGroup(title, recs, DateTime.now())));
  }

  /// Adds ONE entry to the green "Moved" set (used per landing in a series).
  void _markMovedAdd(PkgItem item) {
    if (item.changeLogId.isEmpty) return;
    _movedTimer?.cancel();
    setState(() => _movedIds = {..._movedIds, item.changeLogId});
    _movedTimer = Timer(const Duration(seconds: 10), () {
      if (mounted) setState(() => _movedIds = <String>{});
    });
  }

  /// Local move of one record to its new day (the card has just landed).
  void _applyLocalMove(PkgItem it, PkgDay src, String toDate) {
    if (!mounted) return;
    setState(() {
      final tgt = _dayByDate(toDate) ??
          (() {
            final d = PkgDay(
              date: toDate,
              packedStatus: '',
              noon: src.noon,
              slotName: src.slotName,
              items: <PkgItem>[],
            );
            _order.schedule.add(d);
            return d;
          })();
      src.items.remove(it);
      it.modifyDate = toDate;
      if (!tgt.items.contains(it)) tgt.items.add(it);
    });
  }

  void _markMoved(Iterable<PkgItem> items) {
    _movedTimer?.cancel();
    setState(() => _movedIds = items.map((e) => e.changeLogId).toSet());
    _movedTimer = Timer(const Duration(seconds: 10), () {
      if (mounted) setState(() => _movedIds = <String>{});
    });
  }

  // The list passes a light PkgOrder (no schedule). The schedule is fetched
  // from package_order_detail when this screen opens.
  bool _loadingDetail = true;
  String _detailError = '';

  PkgOrder get order => _order;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    _loadDetail();
    if (widget.openSummary) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openSummary();
      });
    }
    _api.fetchSlots().then((v) {
      if (mounted) _slots = v;
    }).catchError((_) {});
  }

  /// First load (and Retry): shows the loader / error state in place of the
  /// schedule while the summary card keeps using the data from the list.
  Future<void> _loadDetail() async {
    if (!mounted) return;
    setState(() {
      _loadingDetail = true;
      _detailError = '';
    });
    try {
      final o = await _api.fetchPackageDetail(widget.order.detail.referenceId);
      if (!mounted) return;
      setState(() {
        _order = o;
        _loadingDetail = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _detailError = e.toString().replaceFirst('Exception: ', '');
        _loadingDetail = false;
      });
    }
  }

  @override
  void dispose() {
    _scrollTimer?.cancel();
    _flashTimer?.cancel();
    _bounceTimer?.cancel();
    _badgeTimer?.cancel();
    _pulseTimer?.cancel();
    _scroll.dispose();
    _rev.dispose();
    _dragHint.dispose();
    _activeDrag.dispose();
    _movedTimer?.cancel();
    _gridResetTimer?.cancel();
    super.dispose();
  }

  void _flash(String date) => _flashMany([date]);

  /// Green glow (same as the drag & drop drop effect) on every date in [dates],
  /// then scroll the first one into view on the 30-day grid.
  void _flashMany(List<String> dates) {
    _flashTimer?.cancel();
    setState(() => _flashDates = dates.toSet());
    _flashTimer = Timer(const Duration(milliseconds: 3000), () {
      if (mounted) setState(() => _flashDates = <String>{});
    });
    _bounceDates = dates.toSet();
    _bounceTimer?.cancel();
    _bounceTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _bounceDates = <String>{});
    });
    if (dates.isNotEmpty) _scrollToDate(dates.first);
  }

  // One key per date on the MAIN grid only (the Summary grid has no keys, so
  // a GlobalKey is never used twice).
  final Map<String, GlobalKey> _tileKeys = {};
  GlobalKey _tileKey(String date) =>
      _tileKeys.putIfAbsent(date, () => GlobalKey());

  void _scrollToDate(String date) {
    // Wait for the day page to close and the grid to be visible again.
    Future.delayed(const Duration(milliseconds: 380), () {
      if (!mounted) return;
      final ctx = _tileKeys[date]?.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.35,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    });
  }

  /// "Day N" + (right after a series move) a numbered green badge matching
  /// the numbers in the move preview.
  Widget _dayLabel(Object dayNo, String date, {bool summary = false}) {
    final badge = _moveBadges[date];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Day count (1, 2, 3 …) at the start — same tile header in the
        // 30-day grid and in the Summary.
        Container(
          constraints: const BoxConstraints(minWidth: 18),
          height: 18,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          margin: const EdgeInsets.only(right: 5),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: PkgTheme.tint,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            '$dayNo',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: PkgTheme.primary,
            ),
          ),
        ),
        Text(
          // Weekday (Mon) — the date sits on the right, same as the 30-day grid.
          pkgDayShort(date),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: PkgTheme.primary,
          ),
        ),
        if (badge != null)
          TweenAnimationBuilder<double>(
            key: ValueKey('badge-$date-$badge'),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 520),
            curve: Curves.elasticOut,
            builder:
                (_, v, child) => Transform.scale(scale: v, child: child),
            child: Container(
              margin: const EdgeInsets.only(left: 4),
              constraints: const BoxConstraints(minWidth: 16),
              height: 16,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: PkgTheme.success,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                badge,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Adds [date] to the green glow (without resetting the ones already lit).
  void _glowAdd(String date) {
    if (!mounted) return;
    setState(() {
      _flashDates = {..._flashDates, date};
      _bounceDates = {date};
    });
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 4500), () {
      if (mounted) setState(() => _flashDates = <String>{});
    });
    _bounceTimer?.cancel();
    _bounceTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _bounceDates = <String>{});
    });
  }

  /// One flight: card lifts off [fromDate], flies to [toDate] (or off the
  /// bottom of the screen when that day isn't on the grid) and lands.
  /// Completes when the card has landed.
  Future<void> _flyOnce({
    required String fromDate,
    required String toDate,
    required String label,
    bool offGrid = false,
    bool last = false,
    int step = 0,
    int total = 0,
    VoidCallback? onLanded, // record moves to the new day HERE (after landing)
  }) {
    final done = Completer<void>();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    final media = MediaQuery.of(context).size;
    Offset? centerOf(String d) {
      final rb = _tileKeys[d]?.currentContext?.findRenderObject();
      return (rb is RenderBox && rb.attached)
          ? rb.localToGlobal(rb.size.center(Offset.zero))
          : null;
    }

    final toC = offGrid ? Offset(media.width / 2, media.height * 0.8) : centerOf(toDate);
    if (overlay == null || toC == null) {
      onLanded?.call();
      if (!offGrid) _glowAdd(toDate);
      return Future.value();
    }
    var from = centerOf(fromDate) ?? toC + const Offset(0, -160);
    from = Offset(
      from.dx.clamp(30.0, media.width - 30),
      from.dy.clamp(90.0, media.height - 90),
    );
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder:
          (_) => _FlyMoveFx(
            from: from,
            to: toC,
            label: label,
            fromLabel: _shortDate(fromDate),
            dateLabel: _shortDate(toDate),
            ms: 2600, // slow enough to follow: source → path → landing
            step: step,
            total: total,
            offGrid: offGrid,
            onLand: () {
              if (mounted) {
                onLanded?.call();
                HapticFeedback.heavyImpact();
                _Sfx.land(); // same soft note for every landing
                if (!offGrid) _glowAdd(toDate);
              }
              if (!done.isCompleted) done.complete();
            },
            onDone: () => entry.remove(),
          ),
    );
    overlay.insert(entry);
    return done.future;
  }

  /// True when the day tile for [date] is currently visible on screen.
  bool _tileOnScreen(String date) {
    final rb = _tileKeys[date]?.currentContext?.findRenderObject();
    if (rb is! RenderBox || !rb.attached) return false;
    final h = MediaQuery.of(context).size.height;
    final dy = rb.localToGlobal(rb.size.center(Offset.zero)).dy;
    return dy > 120 && dy < h - 120;
  }

  /// Series success: every moved delivery gets its own flight (1, 2, 3 …),
  /// its landing day is numbered + glows; days past the grid get a "flies
  /// off" flight, and a summary sheet lists every from → to at the end.
  Future<void> _celebrateSeries(List<_Shift> plan, {String? prevEnd}) async {
    HapticFeedback.mediumImpact();
    // Records stay on their OLD day while the card flies; each one moves to
    // its NEW day (green "Moved" + numbered badge) only when its card lands.
    final landed = <int>{};
    void land(int i) {
      if (!landed.add(i) || !mounted) return;
      final sh = plan[i];
      _applyLocalMove(sh.item, sh.day, sh.to);
      _markMovedAdd(sh.item);
      setState(() => _moveBadges = {..._moveBadges}..putIfAbsent(sh.to, () => '${i + 1}'));
      _badgeTimer?.cancel();
      _badgeTimer = Timer(const Duration(seconds: 9), () {
        if (mounted) setState(() => _moveBadges = <String, String>{});
      });
    }

    await Future.delayed(const Duration(milliseconds: 450)); // day page closing
    final off = <int>{};
    const maxFlights = 10; // beyond this just glow, so it never drags on
    for (var i = 0; i < plan.length; i++) {
      if (!mounted) return;
      final sh = plan[i];
      final ctx = _tileKeys[sh.to]?.currentContext;
      final onGrid = ctx != null;
      if (!onGrid) off.add(i);
      if (i >= maxFlights) {
        land(i);
        if (onGrid) _glowAdd(sh.to);
        continue;
      }
      // 1) Bring the SOURCE day into view so the user sees where it starts.
      final srcCtx = _tileKeys[sh.day.date]?.currentContext;
      if (srcCtx != null) {
        await Scrollable.ensureVisible(
          srcCtx,
          alignment: 0.3,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
      // 2) Only scroll again when the TARGET day isn't already on screen.
      if (ctx != null && !_tileOnScreen(sh.to)) {
        await Scrollable.ensureVisible(
          ctx,
          alignment: 0.35,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
      if (!mounted) return;
      await _flyOnce(
        fromDate: sh.day.date,
        toDate: sh.to,
        label: _pLabel(sh.item),
        offGrid: !onGrid,
        last: i == plan.length - 1,
        step: i + 1,
        total: plan.length,
        onLanded: () => land(i),
      );
      land(i); // safety: never leave a record behind
      await Future.delayed(const Duration(milliseconds: 400));
    }
    if (!mounted) return;
    // Sync with the server (end date, ids) now that everything has landed.
    await _refresh();
    _working = false;
    if (!mounted) return;
    _scheduleGridReset(); // back to the normal 30-day grid
    if (plan.length > 1 || off.isNotEmpty) {
      await Future.delayed(const Duration(milliseconds: 600));
      await _showMoveSummary(plan, off, prevEnd);
    }
  }

  Future<void> _showMoveSummary(
    List<_Shift> plan,
    Set<int> off,
    String? prevEnd,
  ) async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => PkgSheet(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.elasticOut,
                      builder:
                          (_, v, child) => Transform.scale(scale: v, child: child),
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          shape: BoxShape.circle,
                          border: Border.all(color: PkgTheme.success, width: 2),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 30,
                          color: PkgTheme.success,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    plan.length == 1
                        ? 'Delivery moved'
                        : '${plan.length} deliveries moved',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: PkgTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _pLabel(plan.first.item),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12.5, color: PkgTheme.muted),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 300),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: plan.length,
                      separatorBuilder:
                          (_, __) => const Divider(
                            height: 1,
                            color: Color(0xFFE5E7EB),
                          ),
                      itemBuilder: (_, i) {
                        final sh = plan[i];
                        final outside = off.contains(i);
                        return _PopIn(
                          play: true,
                          index: i,
                          strong: false,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 22,
                                  height: 22,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: outside
                                        ? const Color(0xFFF59E0B)
                                        : PkgTheme.success,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '${i + 1}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _shortDate(sh.day.date),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: PkgTheme.ink,
                                    ),
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 6),
                                  child: Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 14,
                                    color: PkgTheme.primary,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    _shortDate(sh.to),
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: outside
                                          ? const Color(0xFFB45309)
                                          : PkgTheme.success,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  outside
                                      ? Icons.north_east_rounded
                                      : Icons.check_circle_rounded,
                                  size: 16,
                                  color: outside
                                      ? const Color(0xFFF59E0B)
                                      : PkgTheme.success,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (prevEnd != null && prevEnd != order.detail.endDate) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: PkgTheme.tint,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: PkgTheme.primary.withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.event_available_rounded,
                            size: 16,
                            color: PkgTheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Package end date ${_isAfter(order.detail.endDate, prevEnd) ? 'extended' : 'reduced'}: ${pkgFmtDate(prevEnd)} → ${pkgFmtDate(order.detail.endDate)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: PkgTheme.primaryDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (off.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.north_east_rounded,
                            size: 15,
                            color: Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${off.length} of ${plan.length} landed beyond the '
                              'days shown on this screen (orange). They are '
                              'saved — tap "Summary" to view them in '
                              'the Summary.',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF92400E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF6B7280),
                              side: const BorderSide(
                                color: Color(0xFF6B7280),
                                width: 1.3,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Done',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 40,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _openSummary(
                                focusDate: plan.first.to,
                                glowDates: [for (final e in plan) e.to],
                              );
                            },
                            icon: const Icon(Icons.list_alt_rounded, size: 17),
                            label: const Text(
                              'Summary',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: PkgTheme.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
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

  /// "Super" move effect: the moved card is lifted off its old day, flies in
  /// an arc to the new day, lands with a splash-chime, a ring + confetti
  /// burst, and the day tile bounces and glows green.
  void _celebrateMove(
    String fromDate,
    String toDate,
    String label, {
    VoidCallback? onLanded, // drag & drop: the record appears only after landing
  }) {
    HapticFeedback.mediumImpact();
    _scrollToDate(toDate); // brings the target day into view first
    Future.delayed(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      final overlay = Overlay.maybeOf(context, rootOverlay: true);
      final tb = _tileKeys[toDate]?.currentContext?.findRenderObject();
      if (overlay == null || tb is! RenderBox || !tb.attached) {
        onLanded?.call();
        _Sfx.land();
        _flash(toDate);
        _scheduleGridReset();
        return;
      }
      final media = MediaQuery.of(context).size;
      final to = tb.localToGlobal(tb.size.center(Offset.zero));
      var from = to + const Offset(0, -160); // fallback: drops in from above
      final sb = _tileKeys[fromDate]?.currentContext?.findRenderObject();
      if (sb is RenderBox && sb.attached) {
        from = sb.localToGlobal(sb.size.center(Offset.zero));
      }
      from = Offset(
        from.dx.clamp(30.0, media.width - 30),
        from.dy.clamp(90.0, media.height - 90),
      );
      late OverlayEntry entry;
      entry = OverlayEntry(
        builder:
            (_) => _FlyMoveFx(
              from: from,
              to: to,
              label: label,
              fromLabel: _shortDate(fromDate),
              dateLabel: _shortDate(toDate),
              onLand: () {
                if (!mounted) return;
                onLanded?.call();
                HapticFeedback.heavyImpact();
                _Sfx.land();
                _flash(toDate);
              },
              onDone: () {
                entry.remove();
                _scheduleGridReset(); // back to the normal 30-day grid
              },
            ),
      );
      overlay.insert(entry);
    });
  }

  /// Close the day page after a Move so the green glow is visible.
  void _closeDayPage() {
    if (!mounted) return;
    final r = ModalRoute.of(context);
    if (r != null && !r.isCurrent) Navigator.of(context).pop();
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
    final ll = order.user.latLong;
    final parts = ll.split(',');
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

  // ── Schedule helpers ──────────────────────────────────────────────────────
  static DateTime? _utc(String s) {
    final d = pkgParseDate(s);
    return d == null ? null : DateTime.utc(d.year, d.month, d.day);
  }

  int _dayNumber(PkgDay day, int index) {
    final s = _utc(order.detail.startDate);
    final d = _utc(day.date);
    if (s == null || d == null) return index + 1;
    return d.difference(s).inDays + 1;
  }

  static bool _isStart(PkgItem it) =>
      it.status.toLowerCase() == 'start' &&
      !it.canceled &&
      !it.isSkipped &&
      !it.isStatusSkip;

  static String _fmtYmd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // The grid is always the next 30 days. ONLY while a move animation needs a
  // later date does it stretch to that date; it goes back to 30 days right
  // after the animation (see _scheduleGridReset).
  String? _gridExtendTo;
  Timer? _gridResetTimer;
  void _extendGridTo(String date) {
    // The normal grid (today + 29 days) is enough whenever the landing day is
    // already on it — only stretch for a date that really isn't on the grid.
    final today = _utc(pkgTodayStr());
    final target = _utc(date);
    if (today == null || target == null) return;
    if (!target.isAfter(today.add(const Duration(days: 29)))) return;
    _gridResetTimer?.cancel();
    final cur = _gridExtendTo;
    if (cur != null && cur.compareTo(date) >= 0) return;
    if (mounted) setState(() => _gridExtendTo = date);
  }

  /// Back to the normal next-30-days grid once the animation has played.
  void _scheduleGridReset() {
    _gridResetTimer?.cancel();
    if (_gridExtendTo == null) return;
    _gridResetTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _gridExtendTo != null) {
        setState(() => _gridExtendTo = null);
      }
    });
  }

  /// [all] false = next 30 days (this screen), true = package start → end,
  /// plus any later days that hold moved deliveries (Summary page).
  List<_DayView> _visibleDays({bool all = false}) {
    final out = <_DayView>[];
    final sched = order.schedule;
    final start = _utc(order.detail.startDate);
    final end = _utc(order.detail.endDate);
    final today = _utc(pkgTodayStr());

    // range of dates that actually have schedule entries (fallbacks / safety)
    DateTime? sFirst, sLast;
    for (final d in sched) {
      final u = _utc(d.date);
      if (u == null) continue;
      if (sFirst == null || u.isBefore(sFirst)) sFirst = u;
      if (sLast == null || u.isAfter(sLast)) sLast = u;
    }

    DateTime? from;
    DateTime? to;
    if (all) {
      // Entire schedule: package start date → end date
      from = start ?? sFirst;
      to = end ?? sLast;
      // Moves can land after the package end date — keep those days in the
      // Summary so the entire schedule is visible.
      DateTime? lastReal;
      for (final d in sched) {
        final u = _utc(d.date);
        if (u == null) continue;
        final real = d.isCancelled || d.items.any((it) => _isStart(it) || it.canceled);
        if (real && (lastReal == null || u.isAfter(lastReal))) lastReal = u;
      }
      if (to != null && lastReal != null && lastReal.isAfter(to)) to = lastReal;
    } else {
      // Grid: always the current date + the next 29 days (30 days in all),
      // whether or not the package has started yet.
      from = today ?? start ?? sFirst;
      if (from == null) return out;
      to = from.add(const Duration(days: 29));
      // Always the next 30 days, even if the package ends sooner (days after
      // the end just show "No delivery").
      // A move to a later date stretches the grid up to that date.
      final ext = _gridExtendTo == null ? null : _utc(_gridExtendTo!);
      if (ext != null && ext.isAfter(to)) to = ext;
    }
    if (from == null || to == null || to.isBefore(from)) return out;

    final byDate = <String, int>{
      for (var i = 0; i < sched.length; i++) sched[i].date: i,
    };

    for (var d = from; !d.isAfter(to); d = d.add(const Duration(days: 1))) {
      final date = _fmtYmd(d);
      // Day numbers count from the package start; if the grid begins before
      // the package starts, they count from the first grid day instead.
      final dayOrigin = (start != null && !from.isAfter(start)) ? from : (start ?? from);
      final dayNo = d.difference(dayOrigin).inDays + 1;
      final idx = byDate[date];
      if (idx == null) {
        out.add(_DayView(dayNo, null, const [], date));
        continue;
      }
      final day = sched[idx];
      var items =
          _selected.isEmpty
              ? day.items
              : day.items
                  .where((it) => _selected.contains(_pLabel(it)))
                  .toList();
      // Grid (next 30 days): Start entries only. Schedule: everything.
      // Summary: Start + Cancelled entries only (skipped / stopped hidden).
      items =
          all
              ? items
                  .where((it) => _isStart(it) || it.canceled || day.isCancelled)
                  .toList()
              : items.where(_isStart).toList();
      out.add(_DayView(dayNo, day, items, date));
    }
    return out;
  }

  /// Plain "No delivery" line — the card looks exactly like any other day.
  Widget _noDeliveryNote() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 12),
    child: Center(
      child: Text(
        'No delivery',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: PkgTheme.muted,
        ),
      ),
    ),
  );

  /// A date inside the 30 days that has no schedule entry ("No delivery").
  /// It is also a drop target: dropping a set here creates the day locally
  /// and moves the items to that date.
  Widget _emptyDayTile(_DayView v, {bool summary = false}) {
    final isToday = v.date == pkgTodayStr();
    final greyPast = summary && v.date.compareTo(pkgTodayStr()) < 0;
    final dt = pkgParseDate(v.date);
    final weekdayName = dt == null ? '' : kFullDayNames[dt.weekday % 7];

    return ValueListenableBuilder<_DragData?>(
      valueListenable: _activeDrag,
      builder: (_, active, __) {
    final zone = active == null ? -1 : _dropStatusOn(active, v.date, false);
    return DragTarget<_DragData>(
      onWillAccept: (d) {
        if (d == null) return false;
        final st = _dropStatusOn(d, v.date, false);
        _hintFor(d, v.date, st);
        return st == 1;
      },
      onLeave: (_) => _hintIdle(),
      onAccept: (d) {
        _moveItems(d.items, d.fromDate, v.date, fromDrag: true);
      },
      builder: (ctx, cand, rej) {
        final over = cand.isNotEmpty;
        final incoming = over ? cand.first : null;
        // zone == 2 → product not available that weekday: show it for the
        // whole drag, not only while hovering.
        final denied =
            zone == 2 ||
            (rej.isNotEmpty &&
                rej.any((d) => d != null && _dropStatusOn(d, v.date, false) == 2));

        return _zoneFx(
          bounce: _bounceDates.contains(v.date),
          zone: zone,
          over: over,
          isSource: false,
          child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color:
                over
                    ? const Color(0xFFDCFCE7)
                    : zone == 1
                    ? const Color(0xFFF0FDF4)
                    : denied
                    ? const Color(0xFFF3F4F6)
                    : greyPast
                    ? const Color(0xFFF3F4F6)
                    : PkgTheme.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color:
                  over
                      ? PkgTheme.success
                      : zone == 1
                      ? PkgTheme.success.withOpacity(0.6)
                      : denied
                      ? const Color(0xFF9CA3AF)
                      : (isToday
                          ? PkgTheme.primary
                          : greyPast
                          ? const Color(0xFFD1D5DB)
                          : PkgTheme.line),
              width: (isToday || over || denied || zone == 1) ? 1.6 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.only(bottom: 6),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: PkgTheme.line)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _dayLabel(v.dayNo, v.date, summary: summary),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        _gridDate(v.date),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: PkgTheme.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (incoming != null)
                _incomingPreview(incoming.items, v.date)
              else if (zone == 1)
                const _DropZoneChip()
              else if (denied)
                _deniedNote(weekdayName)
              else
                _noDeliveryNote(),
            ],
          ),
        ),
        );
      },
    );
      },
    );
  }

  // ── BUILD ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (widget.summaryOnly) return _SummaryPage(host: this);
    final days = _visibleDays();
    return Scaffold(
      backgroundColor: PkgTheme.bg,
      appBar: _buildAppBar(),
      body:
          _loadingDetail
              ? ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                children: [
                  _buildSummaryCard(),
                  const SizedBox(height: 40),
                  const Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: PkgTheme.primary,
                    ),
                  ),
                ],
              )
              : (_detailError.isNotEmpty && order.schedule.isEmpty)
              ? ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                children: [
                  _buildSummaryCard(),
                  const SizedBox(height: 32),
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 40,
                    color: PkgTheme.danger,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _detailError,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: PkgTheme.muted),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: OutlinedButton.icon(
                      onPressed: _loadDetail,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                    ),
                  ),
                ],
              )
              : order.schedule.isEmpty
              ? ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                children: [
                  _buildSummaryCard(),
                  const SizedBox(height: 40),
                  const Center(
                    child: Text(
                      'No delivery schedule found.',
                      style: TextStyle(color: PkgTheme.muted),
                    ),
                  ),
                ],
              )
              : ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                children: [
                  _buildSummaryCard(),
                  _masonry(days, keyed: true),
                ],
              ),
    );
  }

  /// Only the last 8 characters of the user id (TFMU_00000010 -> 00000010).
  static String _last8(String id) => pkgShortId(id);

  // ── App bar: user name + id, then call / sms / whatsapp / location ────────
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
        onPressed: () => Navigator.pop(context),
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
            _last8(u.userId),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: PkgTheme.muted,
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
          const SizedBox(
            width: 23,
            height: 23,
            child: CustomPaint(painter: _WhatsAppIconPainter()),
          ),
          _whatsApp,
        ),
        action(
          'Open in Maps',
          Icon(
            Icons.location_on_rounded,
            color:
                u.latLong.isNotEmpty ? PkgTheme.danger : PkgTheme.muted,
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

  // ── Summary card ──────────────────────────────────────────────────────────
  // Same look as the package card's bottom half on the Package Orders list:
  //   name · items count · value
  //   dates · ends in
  //   progress bar … delivered/total
  // followed by the animated product chooser (no dropdown).
  Widget _buildSummaryCard({bool forSummary = false}) {
    final d = order.detail;
    final st = d.cardStatus; // Active | Completed | Cancelled
    final isCancelled = st == 'Cancelled';
    final today = st == 'Active' ? order.todayState : 'none';

    Color cardBg = PkgTheme.card;
    Color cardBorder = PkgTheme.line;
    Color bandColor = PkgTheme.primary;
    if (isCancelled) {
      cardBorder = const Color(0xFFD1D5DB);
      bandColor = const Color(0xFF6B7280);
    } else if (today == 'pending') {
      cardBorder = const Color(0xFFFCD34D);
      bandColor = const Color(0xFFF59E0B);
    } else if (today == 'delivered') {
      cardBorder = const Color(0xFFBBF7D0);
      bandColor = const Color(0xFF10B981);
    } else if (st == 'Completed') {
      bandColor = const Color(0xFF10B981);
    }

    final statusColor =
        st == 'Completed'
            ? const Color(0xFFD97706) // yellow / amber
            : isCancelled
            ? PkgTheme.danger
            : PkgTheme.success; // Active = green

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

    final progress = order.progressValue; // from API

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cardBorder),
          boxShadow: [
            BoxShadow(
              color: bandColor.withOpacity(0.07),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            color: PkgTheme.card, // plain white
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Summary page: customer details first (like the list card)
                if (forSummary) _userBlock(st, statusColor),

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

                // Progress bar (delivered / total) with the count at its end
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
                      order.progressLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.muted,
                      ),
                    ),
                  ],
                ),

                // [Cancel Package] [Summary] — hidden on the Summary page
                if (!forSummary) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (st == 'Active') ...[
                      Expanded(
                        child: _cardButton(
                          'Cancel Package',
                          Icons.block_rounded,
                          PkgTheme.danger,
                          _cancelPackage,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: _cardButton(
                        'Summary',
                        Icons.list_alt_rounded,
                        PkgTheme.primary,
                        _openSummary,
                        filled: true,
                      ),
                    ),
                  ],
                ),

                ],

                // Product chooser
                _buildItemsStrip(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Customer block (name · id · address · mobile) — same as the top half of
  /// the Package Orders list card.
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

  /// Distinct products in the schedule (first-seen order) with their qty.
  List<_Opt> get _options {
    final first = <String, PkgItem>{};
    final count = <String, int>{};
    for (final d in order.schedule) {
      for (final i in d.items) {
        final n = _pLabel(i);
        if (n.isEmpty) continue;
        first.putIfAbsent(n, () => i);
        // A delivery counts unless the day / item is cancelled or skipped.
        if (!d.isCancelled && !i.canceled && !i.isSkipped && !i.isStatusSkip) {
          count[n] = (count[n] ?? 0) + 1;
        }
      }
    }
    return [
      for (final e in first.entries)
        _Opt(e.key, _deliveryQtyText(e.value, count[e.key] ?? 0), e.value.isMilk),
    ];
  }

  /// One short line per product, e.g. "4 deliveries · 1 Kg total".
  String _deliveryQtyText(PkgItem it, int n) {
    final deliveries = '$n ${n == 1 ? 'delivery' : 'deliveries'}';
    final m = RegExp(r'^(\d*\.?\d+)\s*(.*)$').firstMatch(it.qtyLabel.trim());
    final q = m == null ? null : double.tryParse(m.group(1)!);
    if (m == null || q == null) return deliveries; // count only
    final unit = m.group(2)!.trim();
    var t = (q * n).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    return '$deliveries · $t${unit.isEmpty ? '' : ' $unit'} total';
  }

  /// Tap a product tile:
  ///   • nothing chosen yet ("All")  → focus on just this product
  ///   • already chosen              → un-choose it
  ///   • not chosen                  → add it to the chosen set
  /// Choosing every product — or none — means "All" again.
  void _kickFilterAnim() {
    _filterPulse = true;
    _pulseTimer?.cancel();
    _pulseTimer = Timer(const Duration(milliseconds: 1000), () {
      if (mounted) setState(() => _filterPulse = false);
    });
  }

  void _toggleItem(String name, List<String> names) {
    setState(() {
      _kickFilterAnim();
      if (_selected.contains(name)) {
        _selected.remove(name);
      } else {
        _selected.add(name);
      }
      if (_selected.length == names.length) _selected.clear();
    });
  }

  // ── Product chooser inside the card (replaces the old dropdown) ───────────
  // Every product is visible at once (2 per row, no sideways scrolling) and
  // names wrap instead of being cut off. Chosen tiles fill blue and pop a
  // tick; the grid below fades to show only those products.
    Widget _buildItemsStrip() {
    final opts = _options;
    if (opts.isEmpty) return const SizedBox.shrink();
    final names = [for (final o in opts) o.name];
    final all = _selected.isEmpty;
    final label =
        all
            ? 'All ${opts.length} products'
            : 'Showing ${_selected.length} of ${opts.length} · Show all';

    // ── ROW BUILDER: max 2 per row, last item stretches if alone ────────────
    const itemsPerRow = 2;
    final rows = <Widget>[];

    for (var i = 0; i < opts.length; i += itemsPerRow) {
      final remaining = opts.length - i;
      // If only 1 item left in this row → it fills the full width.
      // Otherwise → 2 items side by side, each 50%.
      final count = remaining >= itemsPerRow ? itemsPerRow : remaining;

      final rowChildren = <Widget>[];
      for (var j = 0; j < count; j++) {
        rowChildren.add(
          Expanded(child: _itemChoice(opts[i + j], names)),
        );
        if (j < count - 1) rowChildren.add(const SizedBox(width: 8));
      }

      rows.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rowChildren,
            ),
          ),
        ),
      );
    }
    // ────────────────────────────────────────────────────────────────────────

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Container(height: 1, color: PkgTheme.line),
        const SizedBox(height: 10),
        Row(
          children: [
            const Text(
              'Products',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: PkgTheme.ink,
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selected.clear();
                  _kickFilterAnim();
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: all ? PkgTheme.primary : PkgTheme.tint,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder:
                      (c, a) => FadeTransition(opacity: a, child: c),
                  child: Text(
                    label,
                    key: ValueKey(label),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: all ? Colors.white : PkgTheme.primary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...rows,
      ],
    );
  }

  Widget _itemChoice(_Opt o, List<String> names) {
    final selected = _selected.contains(o.name);
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        _toggleItem(o.name, names);
      },
      child: AnimatedScale(
        scale: selected ? 1.0 : 0.97,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? PkgTheme.primary : PkgTheme.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? PkgTheme.primary : PkgTheme.line,
              width: selected ? 1.4 : 1,
            ),
            boxShadow:
                selected
                    ? [
                      BoxShadow(
                        color: PkgTheme.primary.withOpacity(0.28),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ]
                    : null,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color:
                      selected
                          ? Colors.white.withOpacity(0.22)
                          : PkgTheme.tint,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  _emojiFor(o.name, o.milk),
                  style: const TextStyle(fontSize: 15),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: selected ? Colors.white : PkgTheme.ink,
                      ),
                    ),
                    if (o.qty.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          o.qty,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: selected ? Colors.white70 : PkgTheme.muted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.elasticOut,
                transitionBuilder:
                    (c, a) => ScaleTransition(scale: a, child: c),
                child:
                    selected
                        ? const Padding(
                          key: ValueKey('on'),
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.check_circle_rounded,
                            size: 15,
                            color: Colors.white,
                          ),
                        )
                        : const SizedBox(key: ValueKey('off'), width: 0),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Day tiles (3-column grid, like Plan_Package) ──────────────────────────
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

  String _emoji(PkgItem it) => _emojiFor(it.displayName, it.isMilk);

  String _emojiFor(String name, bool milk) {
    if (milk) return '🥛';
    final n = name.toLowerCase();
    for (final e in _emojiMap) {
      if (n.contains(e[0])) return e[1];
    }
    return '📦';
  }

  _ItemState _stateOf(PkgItem it, PkgDay day) {
    if (it.canceled || day.isCancelled) {
      return const _ItemState(Icons.block_rounded, PkgTheme.danger, 'Cancelled');
    }
    if (it.isSkipped || it.isStatusSkip) {
      return const _ItemState(
        Icons.skip_next_rounded,
        PkgTheme.accent,
        'Skipped',
      );
    }
    if (it.delivered || it.billed) {
      return const _ItemState(
        Icons.check_circle_rounded,
        PkgTheme.success,
        'Delivered',
      );
    }
    return const _ItemState(
      Icons.radio_button_unchecked_rounded,
      PkgTheme.muted,
      'Pending',
    );
  }

  /// Grid header date, e.g. "16 Oct" (the weekday is shown on the left).
  String _gridDate(String date) =>
      pkgFmtDate(date).replaceFirst(RegExp(r'\s\d{4}$'), '');

  String _shortDate(String date) {
    final dt = pkgParseDate(date);
    if (dt == null) return '';
    final noYear = pkgFmtDate(date).replaceFirst(RegExp(r'\s\d{4}$'), '');
    return '${pkgDayShort(date)}, $noYear';
  }

  Widget _dayTile(_DayView v, {bool list = false, bool summary = false}) {
    if (v.day == null) return _emptyDayTile(v, summary: summary);
    final day = v.day!;
    final isToday = day.date == pkgTodayStr();
    // Summary: past days grey, cancelled days red.
    final isPast = day.date.compareTo(pkgTodayStr()) < 0;
    final redTile =
        summary &&
        (day.isCancelled ||
            (v.items.isNotEmpty && v.items.every((i) => i.canceled)));
    final greyPast = summary && isPast && !redTile;
    // Entries that were just moved here come first and are always visible.
    final ordered = [
      ...v.items.where(_isMovedItem),
      ...v.items.where((i) => !_isMovedItem(i)),
    ];
    final movedHere = v.items.where(_isMovedItem).length;
    final shown =
        list ? ordered : ordered.take(math.max(2, movedHere)).toList();
    final extra = v.items.length - shown.length;
    final justMoved = _flashDates.contains(day.date);
    final tileLocked =
        v.items.any((i) => _isLockedToday(i, day)) &&
        !v.items.any((i) => _itemMovable(i, day) && _moveAllowedNow(i, day));
    final dt = pkgParseDate(day.date);
    final weekdayName = dt == null ? '' : kFullDayNames[dt.weekday % 7];
    // Changes whenever the product filter / contents change → cross-fade.
    final contentKey = '${(_selected.toList()..sort()).join('|')}#${v.items.length}';

    return ValueListenableBuilder<_DragData?>(
      valueListenable: _activeDrag,
      builder: (_, active, __) {
    final zone = active == null ? -1 : _dropStatus(active, day);
    return DragTarget<_DragData>(
      onWillAccept: (d) {
        if (d == null) return false;
        final st = _dropStatus(d, day);
        _hintFor(d, day.date, st);
        return st == 1;
      },
      onLeave: (_) => _hintIdle(),
      onAccept: (d) {
        _moveItems(d.items, d.fromDate, day.date, fromDrag: true);
      },
      builder: (ctx, cand, rej) {
        final over = cand.isNotEmpty;
        final incoming = over ? cand.first : null;
        final denied =
            zone == 2 ||
            (rej.isNotEmpty &&
                rej.any((d) => d != null && _dropStatus(d, day) == 2));

        // [ghost] = the items currently being dragged out of this tile. The
        // drag source is rebuilt with them faded + tagged "Moving".
        Widget buildTile([Set<PkgItem> ghost = const {}]) {
          final dragging = ghost.isNotEmpty;
          final borderColor =
              over
                  ? PkgTheme.success
                  : zone == 1
                  ? PkgTheme.success.withOpacity(0.6)
                  : denied
                  ? const Color(0xFF9CA3AF)
                  : justMoved
                  ? PkgTheme.success
                  : (isToday
                      ? PkgTheme.primary
                      : redTile
                      ? PkgTheme.danger
                      : greyPast
                      ? const Color(0xFFD1D5DB)
                      : PkgTheme.line);

          final group = Column(
            key: ValueKey(contentKey),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (shown.isEmpty)
                _noDeliveryNote()
              else
                for (var i = 0; i < shown.length; i++)
                  _PopIn(
                    play: _filterPulse,
                    index: i,
                    strong: _selected.isNotEmpty,
                    child: _tileItem(
                      shown[i],
                      day,
                      ghost: ghost.contains(shown[i]),
                      summary: summary,
                      past: isPast,
                    ),
                  ),
              if (extra > 0)
                Opacity(
                  opacity: dragging ? 0.4 : 1,
                  child: Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: PkgTheme.tint,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      'View more (+$extra)',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: PkgTheme.primary,
                      ),
                    ),
                  ),
                ),
              if (incoming != null)
                _incomingPreview(incoming.items, day.date)
              else if (zone == 1)
                const _DropZoneChip(),
              if (denied) _deniedNote(weekdayName),
            ],
          );

          return _zoneFx(
            bounce: _bounceDates.contains(day.date),
            zone: zone,
            over: over,
            isSource: active?.fromDate == day.date,
            child: GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              _openDay(day.date, fromSummary: summary);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color:
                    over
                        ? const Color(0xFFDCFCE7)
                        : zone == 1
                        ? const Color(0xFFF0FDF4)
                        : denied
                        ? const Color(0xFFF3F4F6)
                        : justMoved
                        ? const Color(0xFFECFDF5)
                        : redTile
                        ? const Color(0xFFFEE2E2)
                        : greyPast
                        ? const Color(0xFFF3F4F6)
                        : (day.isCancelled || tileLocked
                            ? const Color(0xFFF3F4F6)
                            : PkgTheme.card),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: borderColor,
                  width: (isToday || over || denied || justMoved || redTile || zone == 1) ? 1.6 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.only(bottom: 6),
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: PkgTheme.line)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _dayLabel(v.dayNo, day.date, summary: summary),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _gridDate(day.date),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: PkgTheme.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder:
                        (c, a) => FadeTransition(
                          opacity: a,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.94, end: 1).animate(a),
                            child: c,
                          ),
                        ),
                    child: group,
                  ),
                ],
              ),
            ),
          ),
          );
        }

        return _wrapDraggable(buildTile(), v, buildTile);
      },
    );
      },
    );
  }

  /// Drop-zone look while a set is being dragged: valid days glow green and
  /// pop up under the finger, days that can't take it fade back.
  Widget _zoneFx({
    required int zone,
    required bool over,
    required bool isSource,
    required Widget child,
    bool bounce = false,
  }) {
    final dim = zone >= 0 && zone != 1 && !over && !isSource;
    return AnimatedScale(
      scale: over ? 1.05 : (bounce ? 1.08 : 1.0),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutBack,
      child: AnimatedOpacity(
        opacity: dim ? (zone == 2 ? 0.9 : 0.4) : 1,
        duration: const Duration(milliseconds: 200),
        child: child,
      ),
    );
  }

  /// Shown inside the day tile under the finger: a green "Drop here!" card
  /// with the products that will land and the date.
  Widget _incomingPreview(List<PkgItem> items, String date) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      builder:
          (_, t, child) => Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.8 + 0.2 * t, child: child),
          ),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        decoration: BoxDecoration(
          color: PkgTheme.success,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: PkgTheme.success.withOpacity(0.45),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            const Text(
              'Drop here!',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 3),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 3,
              children: [
                for (final it in items)
                  Text(_emoji(it), style: const TextStyle(fontSize: 15)),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${items.length} ${items.length == 1 ? 'item' : 'items'} · ${pkgFmtDate(date)}',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _deniedNote(String weekdayName) {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.block_rounded, size: 12, color: Color(0xFF6B7280)),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              weekdayName.isEmpty
                  ? 'Not available'
                  : 'Not available on $weekdayName',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF6B7280),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// [ghost] = this item is part of the set being dragged: shown faded with
  /// a blue border and a "Moving" tag so it reads as "this qty is in transit".
  /// Today's pending record whose Move / Slot cut-off has passed → read-only.
  bool _isLockedToday(PkgItem it, PkgDay day) =>
      day.date == pkgTodayStr() &&
      !day.isCancelled &&
      !it.canceled &&
      !it.isSkipped &&
      !it.isStatusSkip &&
      _stateOf(it, day).label == 'Pending' &&
      !_moveAllowedNow(it, day);

  Widget _tileItem(
    PkgItem it,
    PkgDay day, {
    bool margin = true,
    bool ghost = false,
    bool summary = false,
    bool past = false,
  }) {
    final st = _stateOf(it, day);
    final dead = it.canceled || day.isCancelled;
    final skipped = st.label == 'Skipped';
    final moved = !ghost && _isMovedItem(it);
    final locked = !ghost && !moved && _isLockedToday(it, day);
    // Product picked in the product filter → highlighted in the tile.
    final hl =
        _selected.isNotEmpty &&
        _selected.contains(_pLabel(it)) &&
        !ghost &&
        !moved &&
        !skipped &&
        !locked &&
        !dead;
    // Border hints at the delivery state without taking extra space.
    final border =
        ghost
            ? PkgTheme.primary
            : moved
            ? PkgTheme.success
            : skipped
            ? PkgTheme.danger
            : locked
            ? const Color(0xFFD1D5DB)
            : hl
            ? PkgTheme.primary
            : st.label == 'Pending'
            ? PkgTheme.line
            : st.color.withOpacity(0.55);

    final card = Container(
      margin: EdgeInsets.only(top: margin ? 6 : 0),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color:
            ghost
                ? PkgTheme.tint
                : moved
                ? const Color(0xFFDCFCE7)
                : skipped
                ? const Color(0xFFFEE2E2)
                : locked
                ? const Color(0xFFF3F4F6)
                : hl
                ? PkgTheme.tint
                : PkgTheme.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: border,
          width: (skipped || ghost || moved || hl) ? 1.6 : 1,
        ),
        boxShadow:
            hl
                ? [
                  BoxShadow(
                    color: PkgTheme.primary.withOpacity(0.22),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
                : null,
      ),
      child: Row(
        children: [
          Opacity(
            opacity: locked ? 0.4 : 1,
            child: Text(_emoji(it), style: const TextStyle(fontSize: 16)),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _pLabel(it),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color:
                        skipped
                            ? PkgTheme.danger
                            : locked
                            ? const Color(0xFF9CA3AF)
                            : hl
                            ? PkgTheme.primaryDark
                            : PkgTheme.ink,
                  ),
                ),
                Text(
                  [
                    if (ghost) 'Moving'
                    else if (moved) 'Moved'
                    else if (skipped) 'Skipped'
                    else if (locked) 'Closed',
                    if (_slotOf(it, day).isNotEmpty) _slotOf(it, day),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight:
                        (skipped || ghost || moved)
                            ? FontWeight.w700
                            : FontWeight.w400,
                    color:
                        ghost
                            ? PkgTheme.primary
                            : moved
                            ? PkgTheme.success
                            : skipped
                            ? PkgTheme.danger
                            : PkgTheme.muted,
                  ),
                ),
              ],
            ),
          ),
          if (moved)
            const Icon(
              Icons.check_circle_rounded,
              size: 15,
              color: PkgTheme.success,
            )
          else if (summary && st.label == 'Delivered')
            const Icon(
              Icons.check_circle_rounded,
              size: 16,
              color: PkgTheme.success,
            )
          else if (summary && past && !dead)
            const Icon(
              Icons.cancel_rounded,
              size: 16,
              color: PkgTheme.danger,
            )
          else if (locked)
            const Icon(
              Icons.lock_outline_rounded,
              size: 13,
              color: Color(0xFF9CA3AF),
            ),
        ],
      ),
    );
    return ghost ? Opacity(opacity: 0.45, child: card) : card;
  }

  // ═════════════════════════════════════════════════════════════════════════
  // DRAG & DROP  (same rules as package_orders.php)
  //   • only items on FUTURE days that aren't cancelled / skipped can be dragged
  //   • drop targets: today or later, not cancelled, not the same day
  //   • the product must be available on the target weekday
  //     (available_days: DAILY / WEEKDAY → allowed_weekdays)
  // ═════════════════════════════════════════════════════════════════════════
  bool _isFuture(String date) => date.compareTo(pkgTodayStr()) > 0;

  bool _itemMovable(PkgItem it, PkgDay day) =>
      !day.isCancelled &&
      !it.canceled &&
      !it.isSkipped &&
      !it.isStatusSkip &&
      day.date.compareTo(pkgTodayStr()) >= 0;

  void _hintIdle() {
    _dragHint.value = const _DragHint(0, 'Drag to a green day');
  }

  /// Message shown inside the dragged card for the day under the finger.
  void _hintFor(_DragData d, String date, int st) {
    final dt = pkgParseDate(date);
    final dayName = dt == null ? date : kFullDayNames[dt.weekday % 7];
    if (st == 1) {
      _dragHint.value = _DragHint(1, 'Let go to move to ${pkgFmtDate(date)}');
    } else if (st == 2) {
      _dragHint.value = _DragHint(
        2,
        _todayLandBlock(d.items, d.fromDate, date) != null
            ? 'Slot cut-off passed for today'
            : 'Not available on $dayName',
      );
    } else if (date == d.fromDate) {
      _hintIdle();
    } else {
      _dragHint.value = const _DragHint(2, "Can't move to this day");
    }
  }

  /// Moving a FUTURE day into TODAY: each product's own slot must still be
  /// open (Early Morning → before 4:00 AM, Evening → before 4:00 PM, other
  /// slots → the usual PkgRules cut-off). Returns the reason, or null if OK.
  String? _todayLandBlock(List<PkgItem> items, String fromDate, String toDate) {
    if (toDate != pkgTodayStr()) return null;
    final src = _dayByDate(fromDate);
    if (src == null) return null;
    final now = DateTime.now();
    for (final it in items) {
      final c = _moveCutoffMins(it, src);
      final open =
          c == null
              ? PkgRules.isSkipAllowedNow(_noonOf(it, src))
              : now.hour * 60 + now.minute < c;
      if (open) continue;
      if (c == null) return PkgRules.moveCutoffMessage(_noonOf(it, src));
      return '${_pLabel(it)} is in the ${_slotOf(it, src)} slot. It can only '
          'be moved to today before ${_fmtCutoff(c)}, and that time has passed.';
    }
    return null;
  }

  /// 0 = ignore (not a valid target), 1 = ok, 2 = a product isn't available
  /// on that weekday (available_days) or today's slot cut-off has passed
  int _dropStatus(_DragData d, PkgDay target) =>
      _dropStatusOn(d, target.date, target.isCancelled);

  /// Same rules for any date — also used by "No delivery" tiles, which have
  /// no PkgDay behind them.
  int _dropStatusOn(_DragData d, String date, bool cancelled) {
    if (date == d.fromDate) return 0;
    if (date.compareTo(pkgTodayStr()) < 0) return 0;
    if (cancelled) return 0;
    for (final it in d.items) {
      if (!pkgIsAllowedOnDate(it, date)) return 2;
    }
    if (_todayLandBlock(d.items, d.fromDate, date) != null) return 2;
    return 1;
  }

  /// Long-press a day tile to drag it. Whatever the tile is showing right now
  /// (i.e. the items left after the product filter) is what gets moved — as
  /// ONE set. While it travels:
  ///   • the finger carries a stacked "set" card listing every product + qty
  ///   • the source tile stays behind with exactly those items faded
  ///     (opaque ghost + "Moving" tag); items that are not part of the set
  ///     (skipped / cancelled) stay solid
  ///   • the day under the finger previews what will land, or says why not.
  Widget _wrapDraggable(
    Widget tile,
    _DayView v,
    Widget Function([Set<PkgItem> ghost]) buildTile,
  ) {
    final day = v.day!;
    if (!_isFuture(day.date) || day.isCancelled) return tile;
    final movable = v.items.where((it) => _itemMovable(it, day)).toList();
    if (movable.isEmpty) return tile;

    return LongPressDraggable<_DragData>(
      data: _DragData(day.date, movable),
      delay: const Duration(milliseconds: 350),
      hapticFeedbackOnStart: true,
      dragAnchorStrategy: (_, __, ___) => const Offset(80, 34),
      onDragStarted: () {
        _startAutoScroll();
        _dragNames = movable.map((e) => _pLabel(e)).toSet().join(', ');
        _hintIdle();
        _activeDrag.value = _DragData(day.date, movable);
        for (final m in movable) {
          debugPrint(
            '[drag] ${_pLabel(m)} available=${m.available?.weekdays}',
          );
        }
      },
      onDragUpdate: (d) => _dragY = d.globalPosition.dy,
      onDragEnd: (_) {
        _stopAutoScroll();
        _dragHint.value = const _DragHint(-1, '');
        _activeDrag.value = null;
      },
      feedback: _dragFeedback(movable),
      childWhenDragging: buildTile(movable.toSet()),
      child: tile,
    );
  }

  /// Plain centered message inside the dragged card (no floating bubble):
  ///   blue  "Drag onto a day"  ·  green "Drop here · Fri, 16 Oct"  ·
  ///   red   "Not available on Friday".
  Widget _centerHint() {
    return ValueListenableBuilder<_DragHint>(
      valueListenable: _dragHint,
      builder: (_, h, __) {
        if (h.status < 0 || h.text.isEmpty) return const SizedBox.shrink();
        final color =
            h.status == 1
                ? PkgTheme.success
                : h.status == 2
                ? const Color(0xFF6B7280)
                : PkgTheme.primary;
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: SizedBox(
            width: double.infinity,
            child: Text(
              h.text,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: color,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        );
      },
    );
  }

  /// The card under the finger: a small stacked deck so it reads as a set.
  Widget _dragFeedback(List<PkgItem> movable) {
    final rows = movable; // every product in the set

    Widget back(double shift, double op) => Positioned.fill(
      left: shift,
      top: shift,
      right: -shift,
      bottom: -shift,
      child: Opacity(
        opacity: op,
        child: Container(
          decoration: BoxDecoration(
            color: PkgTheme.tint,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PkgTheme.primary.withOpacity(0.5)),
          ),
        ),
      ),
    );

    final front = Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: PkgTheme.card.withOpacity(0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PkgTheme.primary, width: 1.6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.layers_rounded,
                size: 14,
                color: PkgTheme.primary,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  'Moving ${movable.length} ${movable.length == 1 ? 'item' : 'items'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: PkgTheme.primary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: PkgTheme.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${movable.length}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final it in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                children: [
                  Text(_emoji(it), style: const TextStyle(fontSize: 14)),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      _pLabel(it),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: PkgTheme.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          _centerHint(),
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.8, end: 1.0),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        builder:
            (_, s, child) => Transform.scale(
              scale: s,
              child: Transform.rotate(angle: -0.03, child: child),
            ),
        child: SizedBox(
          width: 178,
          child: Stack(
            clipBehavior: Clip.none,
            children: [back(12, 0.4), back(6, 0.7), front],
          ),
        ),
      ),
    );
  }

  void _startAutoScroll() {
    _scrollTimer?.cancel();
    _scrollTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted || !_dragScroll.hasClients) return;
      final mq = MediaQuery.of(context);
      final top = mq.padding.top + kToolbarHeight + 50;
      double dy = 0;
      if (_dragY < top) {
        dy = -10;
      } else if (_dragY > mq.size.height - 90) {
        dy = 10;
      }
      if (dy == 0) return;
      final pos = _dragScroll.position;
      final t =
          (pos.pixels + dy)
              .clamp(pos.minScrollExtent, pos.maxScrollExtent)
              .toDouble();
      if (t != pos.pixels) _dragScroll.jumpTo(t);
    });
  }

  void _stopAutoScroll() {
    _scrollTimer?.cancel();
    _scrollTimer = null;
  }

  // ═════════════════════════════════════════════════════════════════════════
  // ACTIONS  (edit_package_order)
  // ═════════════════════════════════════════════════════════════════════════
  PkgDay? _dayByDate(String date) {
    for (final d in _order.schedule) {
      if (d.date == date) return d;
    }
    return null;
  }

  String _noonOf(PkgItem it, PkgDay day) =>
      it.modifyNoon.isNotEmpty ? it.modifyNoon : day.noon;

  // ── Move cut-off (today's record only) ────────────────────────────────────
  //   Early Morning slot → Move only before 04:00 AM
  //   Evening slot       → Move only before 04:00 PM
  //   any other slot     → falls back to the existing PkgRules cut-off
  String _slotOf(PkgItem it, PkgDay day) =>
      it.slotName.isNotEmpty ? it.slotName : day.slotName;

  int? _moveCutoffMins(PkgItem it, PkgDay day) {
    final n = _slotOf(it, day).toLowerCase();
    if (n.contains('early')) return 4 * 60;
    if (n.contains('evening')) return 16 * 60;
    return null;
  }

  bool _moveAllowedNow(PkgItem it, PkgDay day) {
    if (day.date != pkgTodayStr()) return true;
    final c = _moveCutoffMins(it, day);
    if (c == null) return PkgRules.isSkipAllowedNow(_noonOf(it, day));
    final now = DateTime.now();
    return now.hour * 60 + now.minute < c;
  }

  String _moveCutoffMsg(PkgItem it, PkgDay day) {
    final c = _moveCutoffMins(it, day);
    if (c == null) return PkgRules.moveCutoffMessage(_noonOf(it, day));
    final slot = _slotOf(it, day);
    return 'Move for the $slot slot is only available before '
        '${c == 240 ? '4:00 AM' : '4:00 PM'} today.';
  }

  Future<void> _alert(String title, String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: PkgTheme.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: PkgTheme.ink,
              ),
            ),
            content: Text(
              message,
              style: const TextStyle(fontSize: 13, color: PkgTheme.muted),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
    );
  }

  /// Re-fetch this package after an edit (move / slot / stop) via
  /// package_order_detail — one package by reference_id, any status.
  Future<bool> _refresh() async {
    try {
      final o = await _api.fetchPackageDetail(_order.detail.referenceId);
      if (mounted) setState(() => _order = o);
      return true;
    } catch (_) {}
    return false;
  }

  /// Confirmation dialog for Move: round icon, bold title, a soft
  /// details card, and equal-width [Cancel] / [Yes, confirm] buttons.
  Future<bool> _confirmDialog({
    required String title,
    required List<MapEntry<String, String>> details,
    String? note,
    String confirmLabel = 'Yes, Move',
    Color confirmColor = PkgTheme.primary,
    IconData icon = Icons.help_outline_rounded,
    List<MapEntry<String, String>>? moves, // from → to preview rows
    String? warn, // amber heads-up box (e.g. product already on that date)
    String? message, // plain sentence above the date-change list
    String? question, // e.g. "Are you sure you want to move?" above buttons
  }) async {
    if (!mounted) return false;
    final rows = details.where((d) => d.value.isNotEmpty).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => Dialog(
            backgroundColor: PkgTheme.card,
            insetPadding: const EdgeInsets.symmetric(horizontal: 28),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: confirmColor.withOpacity(0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 24, color: confirmColor),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: PkgTheme.ink,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F7FB),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < rows.length; i++) ...[
                          if (i > 0)
                            const Divider(
                              height: 1,
                              thickness: 1,
                              color: Color(0xFFE5E7EB),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  rows[i].key,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: PkgTheme.muted,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    rows[i].value,
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: PkgTheme.ink,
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
                  if (message != null && message.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: PkgTheme.ink,
                      ),
                    ),
                  ],
                  if (moves != null && moves.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      message != null
                          ? 'Moved as follows (${moves.length})'
                          : 'Date changes (${moves.length})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 210),
                      child: Container(
                        decoration: BoxDecoration(
                          color: PkgTheme.tint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          itemCount: moves.length,
                          separatorBuilder:
                              (_, __) => const Divider(
                                height: 1,
                                thickness: 1,
                                color: Color(0xFFE5E7EB),
                              ),
                          itemBuilder:
                              (_, i) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 20,
                                      child: Text(
                                        '${i + 1}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: PkgTheme.muted,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        moves[i].key,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: PkgTheme.ink,
                                        ),
                                      ),
                                    ),
                                    const Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 6),
                                      child: Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 14,
                                        color: PkgTheme.primary,
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        moves[i].value,
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: PkgTheme.success,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                        ),
                      ),
                    ),
                  ],
                  if (warn != null && warn.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              warn,
                              style: const TextStyle(
                                fontSize: 12,
                                height: 1.3,
                                color: Color(0xFF92400E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (note != null && note.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      note,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PkgTheme.muted,
                      ),
                    ),
                  ],
                  if (question != null && question.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      question,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.ink,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: PkgTheme.ink,
                              side: const BorderSide(color: Color(0xFFD1D5DB)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: ElevatedButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: confirmColor,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              confirmLabel,
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
    return ok == true;
  }

  // ── Move (drag & drop) ────────────────────────────────────────────────────
  PkgSlot _slotFor(PkgItem item) => _slots.firstWhere(
    (s) => s.id == item.slotId,
    orElse:
        () =>
            _slots.isNotEmpty
                ? _slots.first
                : const PkgSlot(
                  id: '',
                  name: '',
                  noon: '',
                  startFmt: '',
                  endFmt: '',
                ),
  );

  /// One move target for EditPackageOrder.php (same fields as a single edit).
  Map<String, dynamic> _movePayload(PkgItem item, String toDate) {
    final slot = _slotFor(item);
    return {
      'changelog_id': item.changeLogId,
      'modify_date': toDate,
      'slot_id': item.slotId.isNotEmpty ? item.slotId : slot.id,
      'slot_name': item.slotName.isNotEmpty ? item.slotName : slot.name,
      'modify_noon': item.modifyNoon.isNotEmpty ? item.modifyNoon : slot.noon,
    };
  }

  /// Moves every (item → date) pair in ONE request / ONE transaction
  /// (action 'bulk_move') instead of one API call per delivery. All-or-nothing.
  /// A single pair keeps the plain single-edit call.
  Future<dynamic> _sendMoves(List<MapEntry<PkgItem, String>> pairs) {
    if (pairs.length == 1) {
      return _api.editPackageOrder(
        _movePayload(pairs.first.key, pairs.first.value),
      );
    }
    return _api.editPackageOrder({
      'action': 'bulk_move',
      'moves': [for (final p in pairs) _movePayload(p.key, p.value)],
    });
  }

  Future<bool> _moveItems(
    List<PkgItem> items,
    String fromDate,
    String toDate, {
    // true only when called from drag & drop: same success animation + sound
    // as Move, but the moved entries are NOT pinned / tagged on the dropped day.
    bool fromDrag = false,
  }) async {
    if (_working || items.isEmpty) return false;
    final src = _dayByDate(fromDate);
    // null = dropped on a "No delivery" date; the day is created after the
    // API accepts the move.
    final existingTgt = _dayByDate(toDate);
    if (src == null || fromDate == toDate) return false;
    if (items.any((i) => i.changeLogId.isEmpty)) {
      await _alert('Cannot move', 'An item has no change-log id.');
      return false;
    }

    // Today's record: Early Morning → before 4:00 AM, Evening → before 4:00 PM.
    if (fromDate == pkgTodayStr()) {
      for (final it in items) {
        if (!_moveAllowedNow(it, src)) {
          await _alert('Cannot move', _moveCutoffMsg(it, src));
          return false;
        }
      }
    }

    // Drag & drop into today: the product's slot cut-off must still be open.
    if (fromDrag) {
      final block = _todayLandBlock(items, fromDate, toDate);
      if (block != null) {
        await _alert('Cannot move to today', block);
        return false;
      }
    }

    // Product availability (available_days from the API)
    for (final it in items) {
      if (!pkgIsAllowedOnDate(it, toDate)) {
        final dt = pkgParseDate(toDate);
        final dayName = dt == null ? toDate : kFullDayNames[dt.weekday % 7];
        final allowed = it.available?.weekdays.join(', ') ?? '';
        await _alert(
          'Not Available on This Day',
          '${_pLabel(it)} cannot be delivered on $dayName.'
          '${allowed.isEmpty ? '' : '\n\nThis product is only available on:\n$allowed'}',
        );
        return false;
      }
    }

    // Same product (and slot) already delivering on the target date?
    final dupes = <String>[];
    if (existingTgt != null) {
      for (final it in items) {
        final clash = existingTgt.items.any(
          (x) =>
              !x.canceled &&
              !x.isSkipped &&
              !x.isStatusSkip &&
              x.changeLogId != it.changeLogId &&
              _pLabel(x) == _pLabel(it) &&
              x.slotId == it.slotId,
        );
        if (clash) dupes.add(_pLabel(it));
      }
    }

    // Moving the last delivery earlier shrinks the package end date.
    final reducedTo = _reducedEndAfterMove(items, fromDate, toDate);

    final okMove = await _confirmDialog(
      title: items.length == 1 ? 'Move this delivery?' : 'Move ${items.length} items?',
      details: [
        MapEntry(
          items.length == 1 ? 'Product' : 'Products',
          items.map((e) => _pLabel(e)).join('\n'),
        ),
        MapEntry('From', pkgFmtDate(fromDate)),
        MapEntry('To', pkgFmtDate(toDate)),
      ],
      note:
          _isAfter(toDate, order.detail.endDate)
              ? 'The package end date will be extended to ${pkgFmtDate(toDate)}.'
              : (reducedTo != null
                  ? 'The package end date will be reduced to ${pkgFmtDate(reducedTo)}.'
                  : null),
      warn:
          dupes.isEmpty
              ? null
              : '${dupes.join(', ')} ${dupes.length == 1 ? 'is' : 'are'} already '
                  'scheduled on ${pkgFmtDate(toDate)}. Continuing adds another '
                  'delivery of the same product on that day.',
      confirmLabel: dupes.isEmpty ? 'Yes, Move' : 'Continue anyway',
      confirmColor: dupes.isEmpty ? PkgTheme.primary : const Color(0xFFF59E0B),
      icon: Icons.event_repeat_rounded,
    );
    if (!okMove || !mounted) return false;

    final prevEnd = order.detail.endDate;
    _working = true;
    pkgShowLoading(
      context,
      items.length == 1
          ? 'Moving ${_pLabel(items.first)}…'
          : 'Moving ${items.length} items…',
    );

    // ONE request for all the items (all-or-nothing on the server).
    final moved = <PkgItem>[];
    String? error;
    final res = await _sendMoves([for (final item in items) MapEntry(item, toDate)]);
    if (res.ok) {
      moved.addAll(items);
    } else {
      error =
          res.message.isEmpty
              ? 'Something went wrong while moving ${_pLabel(items.first)}.'
              : res.message;
    }

    if (!mounted) return false;
    pkgHideLoading(context);
    // Keep the lock until the card has landed (see below).
    if (moved.isEmpty) _working = false;

    // Moves the records to the new day (local state).
    void applyLocal() {
      setState(() {
        final tgt =
            existingTgt ??
            PkgDay(
              date: toDate,
              packedStatus: '',
              noon: src.noon,
              slotName: src.slotName,
              items: <PkgItem>[],
            );
        if (existingTgt == null) _order.schedule.add(tgt);
        for (final it in moved) {
          src.items.remove(it);
          it.modifyDate = toDate;
          tgt.items.add(it);
        }
      });
    }

    // The API extends the package end date when a move lands after it, and
    // reduces it when the last delivery moves earlier. The page is reloaded
    // after every successful move (see below) so the new end date shows up.
    Future<void> extendEndIfNeeded() async {
      // After ANY successful move, once the animation has landed: reload the
      // package so the end date ("Ends in", grid, Summary) and ids are in sync.
      await _refresh();
      if (!mounted) return;
      final newEnd = order.detail.endDate;
      if (newEnd == prevEnd) return; // end date unchanged
      pkgToast(
        context,
        _isAfter(newEnd, prevEnd)
            ? 'Package end date extended to ${pkgFmtDate(newEnd)}'
            : 'Package end date reduced to ${pkgFmtDate(newEnd)}',
      );
    }

    if (moved.isNotEmpty) {
      // Drag & drop only lands on tiles already on the grid → never expand.
      // Move button: expand only if the chosen day is beyond the 30-day grid,
      // just for the animation (the grid resets right after it).
      if (!fromDrag) _extendGridTo(toDate);
      final flyLabel =
          moved.length == 1
              ? _pLabel(moved.first)
              : '${_pLabel(moved.first)} +${moved.length - 1}';
      if (fromDrag) {
        // Drag & drop: the record stays on the OLD day while the card flies,
        // and shows up on the NEW day only after the card lands — so it is
        // never in both places during the animation.
        _logMove(
          moved.length == 1 ? 'Single move' : 'Bulk move · ${moved.length} items',
          [for (final it in moved) _MoveRec(_pLabel(it), fromDate, toDate)],
        );
        _celebrateMove(
          fromDate,
          toDate,
          flyLabel,
          onLanded: () async {
            applyLocal();
            await extendEndIfNeeded();
            _working = false;
          },
        );
      } else {
        // Move button: same as drag & drop — the record stays on the OLD day
        // while the card flies, and appears on the NEW day when it lands.
        _logMove(
          moved.length == 1 ? 'Single move' : 'Bulk move · ${moved.length} items',
          [for (final it in moved) _MoveRec(_pLabel(it), fromDate, toDate)],
        );
        _celebrateMove(
          fromDate,
          toDate,
          flyLabel,
          onLanded: () async {
            applyLocal();
            await extendEndIfNeeded();
            if (mounted) _markMoved(moved);
            _working = false;
          },
        );
      }
    }
    if (error != null) {
      await _alert(
        'Move Failed',
        moved.isEmpty ? error : '${moved.length} of ${items.length} moved. $error',
      );
      if (moved.isNotEmpty) await _refresh();
      return moved.isNotEmpty;
    }
    pkgToast(
      context,
      items.length == 1
          ? '${_pLabel(items.first)} moved to ${pkgFmtDate(toDate)}'
          : '${items.length} items moved to ${pkgFmtDate(toDate)}',
    );
    return true;
  }

  // ═════════════════════════════════════════════════════════════════════════
  // SLOT CHANGE  (same rules as package_orders.php)
  //   • single item : slot chip in the day popup
  //   • all items   : "Change All Slots" (today + future, not cancelled/skipped)
  //   • today only  : Early Morning until 4:00 AM, Evening until 4:00 PM
  // ═════════════════════════════════════════════════════════════════════════
  static int? _slotNum(String id) {
    final m = RegExp(r'(\d+)\s*$').firstMatch(id);
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  static int? _cutoffForName(String name) {
    final n = name.toLowerCase();
    if (n.contains('early')) return 4 * 60; // Early Morning → 4:00 AM
    if (n.contains('evening')) return 16 * 60; // Evening → 4:00 PM
    return null;
  }

  /// Cut-off (minutes from midnight) for picking / moving within [s] today.
  static int? _slotCutoffMins(PkgSlot s) {
    final byName = _cutoffForName(s.name);
    if (byName != null) return byName;
    final n = _slotNum(s.id); // legacy numbering
    if (n == 1 || n == 2) return 5 * 60;
    if (n == 3 || n == 4 || n == 5) return 16 * 60;
    return null;
  }

  static String _fmtCutoff(int mins) {
    final h = mins ~/ 60, m = mins % 60;
    final ap = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $ap';
  }

  static bool _slotOpenNow(PkgSlot s) {
    final c = _slotCutoffMins(s);
    if (c == null) return true;
    final now = DateTime.now();
    return now.hour * 60 + now.minute < c;
  }

  String _modifyDateOf(PkgItem it, PkgDay day) {
    final md = '${it.modifyDate}';
    return (md.isEmpty || md == 'null') ? day.date : md;
  }

  Widget _slotOption(
    PkgSlot s, {
    required bool selected,
    required VoidCallback onTap,
    bool disabled = false,
    String? note,
  }) {
    final time =
        (s.startFmt.isNotEmpty && s.endFmt.isNotEmpty)
            ? '${s.startFmt} – ${s.endFmt}'
            : '';
    return Opacity(
      opacity: disabled ? 0.4 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: disabled ? null : onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? PkgTheme.tint : PkgTheme.card,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? PkgTheme.primary : PkgTheme.line,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 18,
                color: selected ? PkgTheme.primary : PkgTheme.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.name,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.ink,
                      ),
                    ),
                    if (time.isNotEmpty)
                      Text(
                        time,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: PkgTheme.muted,
                        ),
                      ),
                    if (note != null)
                      Text(
                        note,
                        style: const TextStyle(
                          fontSize: 10,
                          color: PkgTheme.danger,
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

  /// Change the slot of ONE item (from the day popup).
  Future<void> _changeSlot(PkgItem it, PkgDay day, StateSetter setDlg) async {
    if (_working) return;
    if (_slots.isEmpty) {
      pkgToast(context, 'Slots not loaded yet. Please wait.', isError: true);
      return;
    }
    if (it.changeLogId.isEmpty) {
      await _alert('Cannot change slot', 'This item has no change-log id.');
      return;
    }
    final isToday = day.date == pkgTodayStr();
    if (!_moveAllowedNow(it, day)) {
      await _alert(
        'Cannot change slot',
        _moveCutoffMsg(it, day).replaceFirst('Move for', 'Slot change for'),
      );
      return;
    }

    final picked = await showDialog<PkgSlot>(
      context: context,
      builder:
          (ctx) => Dialog(
            backgroundColor: PkgTheme.card,
            insetPadding: const EdgeInsets.all(20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 320,
                maxHeight: MediaQuery.of(ctx).size.height * 0.75,
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Change slot · ${_pLabel(it)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pkgFmtDate(day.date),
                      style: const TextStyle(
                        fontSize: 11,
                        color: PkgTheme.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            for (final sl in _slots)
                              Builder(
                                builder: (_) {
                                  final blocked = isToday && !_slotOpenNow(sl);
                                  return _slotOption(
                                    sl,
                                    selected: sl.id == it.slotId,
                                    disabled: blocked,
                                    note:
                                        blocked
                                            ? 'Not available after ${_fmtCutoff(_slotCutoffMins(sl)!)} today'
                                            : null,
                                    onTap: () => Navigator.pop(ctx, sl),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
    if (picked == null || !mounted || picked.id == it.slotId) return;

    // Re-check the today cutoff at click time
    if (isToday && !_slotOpenNow(picked)) {
      await _alert(
        'Slot not available',
        'The ${picked.name} slot is not available after '
            '${_fmtCutoff(_slotCutoffMins(picked)!)} for today.',
      );
      return;
    }

    _working = true;
    pkgShowLoading(context, 'Changing slot…');
    final res = await _api.editPackageOrder({
      'changelog_id': it.changeLogId,
      'modify_date': _modifyDateOf(it, day),
      'slot_id': picked.id,
      'slot_name': picked.name,
      'modify_noon': picked.noon,
    });
    if (!mounted) return;
    pkgHideLoading(context);
    _working = false;

    if (!res.ok) {
      await _alert(
        'Update Failed',
        res.message.isEmpty ? 'API error' : res.message,
      );
      return;
    }
    pkgToast(context, '${_pLabel(it)} → ${picked.name}');
    await _refresh();
    setDlg(() {});
  }

  // ═════════════════════════════════════════════════════════════════════════
  // MOVE  (calendar → "only this day" / "this product from this day onward")
  //   • calendar highlights the days the product can be delivered on and
  //     blurs the rest (available_days / past dates / cancelled days)
  //   • "from this day onward" = temporary stop for ONE product: this delivery
  //     goes to the chosen date and every later delivery of the same product
  //     shifts forward by the same gap (snapped to the next available day).
  // ═════════════════════════════════════════════════════════════════════════
  /// Returns true when something was moved (the caller then closes the day page).
  Future<bool> _moveFlow(PkgItem it, PkgDay day) async {
    if (_working) return false;
    if (it.changeLogId.isEmpty) {
      await _alert('Cannot move', 'This item has no change-log id.');
      return false;
    }
    final todayStr = pkgTodayStr();
    final t = pkgParseDate(todayStr) ?? DateTime.now();
    // Move calendar: the NEXT 30 days — starts tomorrow, today is not shown.
    final first = DateTime(t.year, t.month, t.day + 1);
    final next30 = DateTime(first.year, first.month, first.day + 29);

    final wd = it.available?.weekdays;
    final availText =
        (wd == null || wd.isEmpty)
            ? ''
            : (wd.length >= 7 ? 'Every day' : wd.join(', '));

    final picked = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder:
            (_) => _MoveCalendarPage(
              productName: _pLabel(it),
              qty: '',
              fromDate: day.date,
              availableText: availText,
              firstDate: first,
              lastDate: next30,
              isAvailable:
                  (d) =>
                      d != day.date &&
                      d.compareTo(todayStr) > 0 &&
                      _dayByDate(d)?.isCancelled != true &&
                      pkgIsAllowedOnDate(it, d),
            ),
      ),
    );
    if (picked == null || !mounted) return false;

    // "From this day onward" only makes sense when moving LATER and there is
    // more than this one delivery of the product to shift.
    List<_Shift>? series;
    if (picked.compareTo(day.date) > 0) {
      series = _planSeries(it, day, picked);
    }
    if (series == null || series.length <= 1) {
      return _moveItems([it], day.date, picked);
    }

    final mode = await _askMoveMode(it, day.date, picked, series.length);
    if (mode == null || !mounted) return false;
    if (mode == _MoveMode.single) {
      return _moveItems([it], day.date, picked);
    }
    return _moveSeries(series);
  }

  /// Targets for "this product from this day onward" (null = can't be planned).
  List<_Shift>? _planSeries(PkgItem it, PkgDay day, String toDate) {
    final days = [..._order.schedule]..sort((a, b) => a.date.compareTo(b.date));
    final entries = <MapEntry<PkgDay, PkgItem>>[];
    for (final d in days) {
      if (d.date.compareTo(day.date) < 0 || d.isCancelled) continue;
      for (final x in d.items) {
        if (_pLabel(x) != _pLabel(it)) continue;
        if (identical(x, it) || (_isStart(x) && _itemMovable(x, d))) {
          entries.add(MapEntry(d, x));
        }
      }
    }
    final from = _utc(day.date);
    final to = _utc(toDate);
    if (from == null || to == null || entries.isEmpty) return null;

    // Same rule as the API (temporary_stop): a target can't be a day where the
    // same product + slot already has a delivery that is NOT part of this move.
    final moving = <PkgItem>{for (final e in entries) e.value};
    final occupied = <String>{};
    for (final d in _order.schedule) {
      if (d.isCancelled) continue;
      for (final x in d.items) {
        if (moving.contains(x) || x.canceled) continue;
        if (_pLabel(x) != _pLabel(it)) continue;
        occupied.add('${x.slotId}|${d.date}');
      }
    }

    // The deliveries are pushed onto the next available consecutive days,
    // starting at the chosen date (1st DAY → chosen day, 2nd DAY → next
    // available day, 3rd DAY → the one after …). Days the product can't be
    // delivered on are skipped. One cursor per slot.
    //
    // SET RULE: when ONE day holds the same product more than once (same
    // slot), those records are ONE set — they move together to ONE target
    // day. The cursor steps forward per SOURCE DAY, never per record, so a
    // day's 2 records are never split across 2 different days.
    final cursors = <String, DateTime>{};
    final setTarget = <String, String>{}; // "<fromDate>|<slotId>" → target day
    final out = <_Shift>[];
    for (final e in entries) {
      final setKey = '${e.key.date}|${e.value.slotId}';
      var target = setTarget[setKey];
      if (target == null) {
        var cand = cursors[e.value.slotId] ?? to;
        for (var i = 0; i < 400; i++) {
          final str = _fmtYmd(cand);
          cand = cand.add(const Duration(days: 1));
          if (pkgIsAllowedOnDate(e.value, str) &&
              !occupied.contains('${e.value.slotId}|$str')) {
            target = str;
            break;
          }
        }
        if (target == null) return null;
        cursors[e.value.slotId] = cand;
        setTarget[setKey] = target;
      }
      out.add(_Shift(e.value, e.key, target));
    }
    return out;
  }

  Future<_MoveMode?> _askMoveMode(
    PkgItem it,
    String from,
    String to,
    int count,
  ) {
    Widget tile(
      BuildContext ctx,
      IconData icon,
      String title,
      String sub,
      _MoveMode mode,
    ) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.pop(ctx, mode),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: PkgTheme.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PkgTheme.primary.withOpacity(0.5)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 22, color: PkgTheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.3,
                        color: PkgTheme.muted,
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

    return showModalBottomSheet<_MoveMode>(
      context: context,
      backgroundColor: PkgTheme.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder:
          (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Move ${_pLabel(it)} to ${pkgFmtDate(to)}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: PkgTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'How should the other deliveries of this product behave?',
                    style: TextStyle(fontSize: 12, color: PkgTheme.muted),
                  ),
                  tile(
                    ctx,
                    Icons.event_rounded,
                    'Only ${pkgFmtDate(from)}',
                    'Just this one delivery moves. All other days stay as they are.',
                    _MoveMode.single,
                  ),
                  tile(
                    ctx,
                    Icons.pause_circle_outline_rounded,
                    'This day and all later days',
                    'The $count deliveries of ${_pLabel(it)} from ${pkgFmtDate(from)} '
                        'are pushed to the next available consecutive days, '
                        'starting on ${pkgFmtDate(to)}. If a day has this product '
                        'more than once, they move together to the same new day. '
                        'Days the product is not available are skipped. The next '
                        'screen lists every new date.',
                    _MoveMode.fromHere,
                  ),
                ],
              ),
            ),
          ),
    );
  }

  /// Heads-up when the last shifted delivery lands after the package end date.
  bool _isAfter(String a, String b) {
    final x = _utc(a), y = _utc(b);
    return x != null && y != null && x.isAfter(y);
  }

  /// Mirrors EditPackageOrder.php: when the delivery that sits ON the package
  /// end date is moved EARLIER, the end date drops to the last remaining Start
  /// delivery. Returns that new end date, or null when the end date won't change.
  String? _reducedEndAfterMove(
    List<PkgItem> moved,
    String fromDate,
    String toDate,
  ) {
    final end = order.detail.endDate;
    if (end.isEmpty) return null;
    // Only when the moved row was the one holding the end date and lands before it.
    if (_isAfter(end, fromDate)) return null; // fromDate < end
    if (!_isAfter(end, toDate)) return null; // toDate >= end
    String last = toDate;
    for (final d in order.schedule) {
      for (final it in d.items) {
        if (moved.contains(it)) continue;
        if (!_isStart(it)) continue;
        if (d.date.compareTo(last) > 0) last = d.date;
      }
    }
    return _isAfter(end, last) ? last : null;
  }

  String? _endNote(List<_Shift> plan) {
    final lastTo = plan.map((e) => e.to).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    if (!_isAfter(lastTo, order.detail.endDate)) return null;
    return 'The package end date will be extended to ${pkgFmtDate(lastTo)}.';
  }

  /// Preview rows for the confirm dialog. Records of the same day that go to
  /// the same new day (a set) are shown as ONE row with a ×N tag.
  List<MapEntry<String, String>> _seriesMoveRows(List<_Shift> plan) {
    final count = <String, int>{};
    final first = <String, _Shift>{};
    for (final sh in plan) {
      final k = '${sh.day.date}>${sh.to}';
      count[k] = (count[k] ?? 0) + 1;
      first.putIfAbsent(k, () => sh);
    }
    return [
      for (final e in first.entries)
        MapEntry(
          count[e.key]! > 1
              ? '${_shortDate(e.value.day.date)} ×${count[e.key]}'
              : _shortDate(e.value.day.date),
          _shortDate(e.value.to),
        ),
    ];
  }

  Future<bool> _moveSeries(List<_Shift> plan) async {
    if (_working || plan.isEmpty) return false;
    final todayStr = pkgTodayStr();
    for (final sh in plan) {
      if (sh.day.date == todayStr && !_moveAllowedNow(sh.item, sh.day)) {
        await _alert('Cannot move', _moveCutoffMsg(sh.item, sh.day));
        return false;
      }
    }
    if (plan.any((x) => x.item.changeLogId.isEmpty)) {
      await _alert('Cannot move', 'An item has no change-log id.');
      return false;
    }

    final okSeries = await _confirmDialog(
      title: 'Move deliveries?',
      details: [MapEntry('Product', _pLabel(plan.first.item))],
      message:
          '${plan.length} ${plan.length == 1 ? 'delivery' : 'deliveries'} '
          'from ${pkgFmtDate(plan.first.day.date)} '
          'to ${pkgFmtDate(plan.last.day.date)} '
          'will be moved as follows.',
      question: 'Are you sure you want to move?',
      moves: _seriesMoveRows(plan),
      note: _endNote(plan),
      confirmLabel: 'Yes, Move',
      icon: Icons.event_repeat_rounded,
    );
    if (!okSeries || !mounted) return false;

    final prevEnd = order.detail.endDate;
    _working = true;
    pkgShowLoading(context, 'Moving ${_pLabel(plan.first.item)}…');
    var done = 0;
    String? error;
    // ONE request for the whole series. The server applies every row in a
    // single transaction, so the old "last delivery first" ordering (to avoid
    // landing on a not-yet-moved delivery) is no longer needed.
    final res = await _sendMoves([for (final sh in plan) MapEntry(sh.item, sh.to)]);
    if (res.ok) {
      done = plan.length;
    } else {
      error =
          res.message.isEmpty
              ? 'Something went wrong while moving ${_pLabel(plan.first.item)}.'
              : res.message;
    }
    if (!mounted) return false;
    pkgHideLoading(context);

    if (error != null) {
      _working = false;
      await _refresh();
      if (!mounted) return false;
      await _alert(
        'Move Failed',
        done == 0 ? error : '$done of ${plan.length} moved. $error',
      );
      return done > 0;
    }
    // Success: NOTHING moves or turns green yet. The lock stays on until the
    // last card has landed (see _celebrateSeries).
    _logMove(
      plan.length == 1
          ? 'Single move'
          : 'Bulk move · ${plan.length} deliveries',
      [for (final sh in plan) _MoveRec(_pLabel(sh.item), sh.day.date, sh.to)],
    );
    final lastTo =
        plan.map((e) => e.to).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    final extended = _isAfter(lastTo, prevEnd);
    // Success only: if some landing days are beyond the 30-day grid, grow it
    // up to the furthest one just for the animation (it resets afterwards).
    // When every landing day is already on the grid, nothing is expanded.
    _extendGridTo(plan.map((e) => e.to).reduce((a, b) => a.compareTo(b) >= 0 ? a : b));
    _celebrateSeries(plan, prevEnd: prevEnd);
    pkgToast(
      context,
      '${_pLabel(plan.first.item)}: $done deliveries moved, '
      'resuming ${pkgFmtDate(plan.first.to)}'
      '${extended ? ' · end date extended to ${pkgFmtDate(lastTo)}' : ''}',
    );
    return true;
  }

  /// Day grid exactly like the original: 3 columns in date order, and every
  /// tile in a row has the same height. [keyed] = main grid only (one
  /// GlobalKey per date).
  Widget _masonry(
    List<_DayView> days, {
    bool keyed = false,
    bool summary = false,
    Map<String, GlobalKey>? keys, // Summary page's own keys
  }) {
    const cols = 3;
    Widget tile(_DayView v) {
      final t = _dayTile(v, list: summary, summary: summary);
      if (keyed) return KeyedSubtree(key: _tileKey(v.date), child: t);
      if (keys != null) {
        return KeyedSubtree(
          key: keys.putIfAbsent(v.date, () => GlobalKey()),
          child: t,
        );
      }
      return t;
    }

    return Column(
      children: [
        for (var r = 0; r * cols < days.length; r++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var c = 0; c < cols; c++) ...[
                    if (c > 0) const SizedBox(width: 8),
                    Expanded(
                      child:
                          r * cols + c < days.length
                              ? tile(days[r * cols + c])
                              : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _cancelPackage() async {
    HapticFeedback.lightImpact();
    final ok = await showPkgCancelFlow(
      context,
      order: _order,
      api: _api,
      empId: pkgEmpId(widget.employee),
      empName: pkgEmpName(widget.employee),
    );
    // Back to the list (it reloads itself when this screen closes).
    if (ok && mounted) Navigator.pop(context, true);
  }

  // ═════════════════════════════════════════════════════════════════════════
  // DAY PAGE  (tile tap / "View more") — Slot edit · Move live here
  // ═════════════════════════════════════════════════════════════════════════
  _DayView? _viewFor(String date) {
    for (var i = 0; i < order.schedule.length; i++) {
      final d = order.schedule[i];
      if (d.date != date) continue;
      final items =
          _selected.isEmpty
              ? d.items
              : d.items.where((it) => _selected.contains(_pLabel(it))).toList();
      return _DayView(_dayNumber(d, i), d, items);
    }
    return null;
  }

  /// [fromSummary] = opened from the Summary page (→ Raise complaint button)
  /// instead of the main grid (→ + button).
  void _openDay(String date, {bool fromSummary = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _DayPage(host: this, date: date, fromSummary: fromSummary),
      ),
    );
  }

  String? _summaryFocus; // date the Summary scrolls to when it opens

  List<String>? _summaryGlow; // cards that glow green when the Summary opens

  void _openSummary({String? focusDate, List<String>? glowDates}) {
    _summaryFocus = focusDate;
    _summaryGlow = glowDates;
    if (focusDate != null) _badgeTimer?.cancel(); // keep the numbers on
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => _SummaryPage(host: this)))
        .then((_) {
          if (mounted && _moveBadges.isNotEmpty) {
            setState(() => _moveBadges = <String, String>{});
          }
        });
  }

  // ── Feedback / Raise complaint (support contact) ──────────────────────────
  static const String _supportPhone = '9743833999';
  static const String _supportMail = 'admin@hyviun.com';

  Future<void> _openSupportUri(Uri uri, String what) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) pkgToast(context, 'Could not open $what', isError: true);
    } catch (_) {
      if (mounted) pkgToast(context, 'Could not open $what', isError: true);
    }
  }

  Future<void> _supportCall() =>
      _openSupportUri(Uri(scheme: 'tel', path: _supportPhone), 'Phone');

  Future<void> _supportSms() =>
      _openSupportUri(Uri(scheme: 'sms', path: _supportPhone), 'Messages');

  Future<void> _supportWhatsApp() =>
      _openSupportUri(Uri.parse('https://wa.me/91$_supportPhone'), 'WhatsApp');

  Future<void> _supportEmail() {
    final subject = Uri.encodeComponent(
      'Feedback / Complaint - ${order.detail.packageName} - ${_last8(order.user.userId)}',
    );
    return _openSupportUri(
      Uri.parse('mailto:$_supportMail?subject=$subject'),
      'Email',
    );
  }

  /// "Feedback / Raise complaint" → Call · WhatsApp · SMS · Email (4 in a row).
  void _openSupportSheet(BuildContext ctx) {
    HapticFeedback.lightImpact();
    Widget opt(String label, Widget icon, Color color, VoidCallback onTap) =>
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              Navigator.pop(ctx);
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: icon,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: PkgTheme.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    showModalBottomSheet<void>(
      context: ctx,
      backgroundColor: PkgTheme.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder:
          (c) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Feedback / Raise complaint',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: PkgTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Reach the Hyviun team',
                    style: TextStyle(fontSize: 12, color: PkgTheme.muted),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      opt(
                        'Call',
                        const Icon(Icons.call_rounded, color: PkgTheme.primary, size: 24),
                        PkgTheme.primary,
                        _supportCall,
                      ),
                      opt(
                        'WhatsApp',
                        const SizedBox(
                          width: 26,
                          height: 26,
                          child: CustomPaint(painter: _WhatsAppIconPainter()),
                        ),
                        PkgTheme.success,
                        _supportWhatsApp,
                      ),
                      opt(
                        'SMS',
                        const Icon(Icons.sms_rounded, color: PkgTheme.success, size: 24),
                        PkgTheme.success,
                        _supportSms,
                      ),
                      opt(
                        'Email',
                        const Icon(
                          Icons.email_rounded,
                          color: Color(0xFFF59E0B),
                          size: 24,
                        ),
                        const Color(0xFFF59E0B),
                        _supportEmail,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _pill(
    String label,
    IconData icon,
    Color color, {
    VoidCallback? onTap,
  }) => GestureDetector(
    onTap: onTap,
    child: Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _badge(String label, IconData icon, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    ),
  );

  Widget _popupRow(PkgItem it, PkgDay day, StateSetter setDlg) {
    final st = _stateOf(it, day);
    final slot = it.slotName.isNotEmpty ? it.slotName : day.slotName;
    final sub = it.frequencyLabel;

    // Availability — shown up front so the user knows where Move can go.
    final wd = it.available?.weekdays;
    final availText =
        (wd == null || wd.isEmpty)
            ? ''
            : (wd.length >= 7 ? 'Every day' : wd.join(', '));

    // ── which actions apply ──
    final today = pkgTodayStr();
    final isToday = day.date == today;
    final canEdit = day.date.compareTo(today) >= 0 && !day.isCancelled;
    final cutoffOk = _moveAllowedNow(it, day);
    final skipped = it.isSkipped || it.isStatusSkip;
    String? reason;

    // Read-only status badge (Cancelled / Skipped by another channel).
    Widget? statusW;
    if (it.canceled) {
      statusW = _badge('Cancelled', Icons.block_rounded, PkgTheme.danger);
    } else if (skipped) {
      statusW = _badge('Skipped', Icons.fast_forward_rounded, PkgTheme.danger);
    }

    // Move — only for items that can actually be moved.
    final Widget? moveW =
        _itemMovable(it, day)
            ? _pill(
              'Move',
              Icons.event_repeat_rounded,
              PkgTheme.primary,
              onTap:
                  cutoffOk
                      ? () async {
                        final moved = await _moveFlow(it, day);
                        if (moved) {
                          _closeDayPage(); // glow is already on the new date
                        } else {
                          setDlg(() {});
                        }
                      }
                      : null,
            )
            : null;
    if (isToday && !cutoffOk && (moveW != null || canEdit)) {
      reason = '${_moveCutoffMsg(it, day)} Slot change follows the same cut-off.';
    }

    // Slot button — same pill look as Move.
    Widget? slotW;
    if (canEdit && !it.canceled) {
      slotW = _pill(
        slot.isNotEmpty ? slot : 'Set slot',
        Icons.schedule_rounded,
        PkgTheme.primary,
        onTap: cutoffOk ? () => _changeSlot(it, day, setDlg) : null,
      );
    } else if (slot.isNotEmpty) {
      slotW = _badge(slot, Icons.schedule_rounded, PkgTheme.primary);
    }

    final actions = <Widget>[
      if (slotW != null) slotW,
      if (moveW != null) moveW,
      if (statusW != null) statusW,
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: reason != null ? const Color(0xFFF3F4F6) : null,
        border: const Border(top: BorderSide(color: PkgTheme.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: PkgTheme.tint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(_emoji(it), style: const TextStyle(fontSize: 18)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _pLabel(it),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: PkgTheme.ink,
                  ),
                ),
                if (sub.isNotEmpty)
                  Text(
                    sub,
                    style: const TextStyle(fontSize: 11, color: PkgTheme.muted),
                  ),
                if (availText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Available: $availText',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: PkgTheme.muted,
                      ),
                    ),
                  ),
                if (actions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: actions,
                    ),
                  ),
                if (reason != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      reason,
                      style: const TextStyle(fontSize: 9.5, color: PkgTheme.muted),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          if (statusW == null && st.label != 'Pending')
            Tooltip(
              message: st.label,
              child: Icon(st.icon, size: 18, color: st.color),
            ),
        ],
      ),
    );
  }

}

// ── Drag & drop sound effects ───────────────────────────────────────────────
// Water sounds synthesised in code (16-bit WAV) — no audio assets needed.
//   pick up : a vessel scooped up out of the water (swish + bubbles + drips)
//   tick    : one small bubble as you pass over a valid day
//   drop    : the vessel set down in the water (thunk + splash + bubbles + ripple)
//   deny    : two short descending beeps = clear "error" (product not available)
//   success : landing plop + rising chime when a move is done
class _Sfx {
  static final AudioPlayer _player = AudioPlayer();
  static const int _rate = 22050;

  static final Uint8List _pick = _build(560, (b) {
    _noise(b, at: 0, ms: 340, vol: 0.20, lp0: 450, lp1: 3000, decay: 140, seed: 1);
    _bubble(b, at: 0, f0: 380, f1: 820, decay: 40, vol: 0.30);
    _bubble(b, at: 60, f0: 520, f1: 1100, decay: 42, vol: 0.28);
    _bubble(b, at: 125, f0: 700, f1: 1400, decay: 38, vol: 0.24);
    _bubble(b, at: 200, f0: 860, f1: 1700, decay: 34, vol: 0.20);
    _bubble(b, at: 310, f0: 1500, f1: 2300, decay: 22, vol: 0.18); // drip
    _bubble(b, at: 385, f0: 1700, f1: 2500, decay: 20, vol: 0.14); // drip
  });
  // Clear "error" cue: two short descending beeps (uh-oh) — instantly
  // understood as "not allowed".
  static final Uint8List _deny = _build(420, (b) {
    _beep(b, at: 0, ms: 130, f: 620, vol: 0.55);
    _beep(b, at: 150, ms: 200, f: 430, vol: 0.60);
  });
  // One card landed on its day (single, drag & drop and bulk move all use it):
  // a single, very soft low note (pure tone,
  // slow fade-in, short tail) — gentle, nothing like a shot.
  static final Uint8List _land = _build(700, (b) {
    _soft(b, at: 0, f: 587.33, decay: 150, vol: 0.26); // D5
    _soft(b, at: 0, f: 1174.7, decay: 80, vol: 0.04);
  });
  static void land() => _play(_land);
  static void pickUp() => _play(_pick);
  static void deny() => _play(_deny);

  static Future<void> _play(Uint8List bytes) async {
    try {
      await _player.stop();
      await _player.play(BytesSource(bytes, mimeType: 'audio/wav'));
    } catch (_) {
      SystemSound.play(SystemSoundType.click); // fallback
    }
  }

  /// A pure, gentle tone: slow ~25 ms fade-in, smooth exponential fade-out.
  static void _soft(
    Float64List b, {
    required int at,
    required double f,
    required double decay, // ms time-constant
    required double vol,
  }) {
    final s0 = _rate * at ~/ 1000;
    final n = (_rate * decay * 6 / 1000).round();
    for (var i = 0; i < n && s0 + i < b.length; i++) {
      final t = i / _rate;
      final att = math.min(1.0, i / (_rate * 0.025));
      b[s0 + i] +=
          math.sin(2 * math.pi * f * t) * math.exp(-t * 1000 / decay) * att * vol;
    }
  }

  /// A bubble / drop: a sine whose pitch glides f0 → f1 with an exponential
  /// decay (rising pitch = bubble, falling pitch = a low thunk).
  static void _bubble(
    Float64List b, {
    required int at,
    required double f0,
    required double f1,
    required double decay, // ms time-constant
    required double vol,
  }) {
    final s = _rate * at ~/ 1000;
    final n = (_rate * decay * 6 / 1000).round();
    var ph = 0.0;
    for (var i = 0; i < n && s + i < b.length; i++) {
      final t = i / _rate;
      final glide = 1 - math.exp(-t * 1000 / (decay * 0.8));
      final f = f0 + (f1 - f0) * glide;
      ph += 2 * math.pi * f / _rate;
      final att = math.min(1.0, i / (_rate * 0.002));
      b[s + i] += math.sin(ph) * math.exp(-t * 1000 / decay) * att * vol;
    }
  }

  /// A short, clean beep (fundamental + a little 2nd harmonic) that fades out.
  static void _beep(
    Float64List b, {
    required int at,
    required int ms,
    required double f,
    required double vol,
  }) {
    final s0 = _rate * at ~/ 1000;
    final n = _rate * ms ~/ 1000;
    for (var i = 0; i < n && s0 + i < b.length; i++) {
      final t = i / _rate;
      final v =
          math.sin(2 * math.pi * f * t) + 0.3 * math.sin(4 * math.pi * f * t);
      final env =
          math.min(1.0, i / (_rate * 0.004)) * (1 - i / n) * (1 - i / n * 0.3);
      b[s0 + i] += v * env * vol;
    }
  }

  /// Low-passed noise (splash / swish / ripple); the cut-off glides lp0 → lp1.
  static void _noise(
    Float64List b, {
    required int at,
    required int ms,
    required double vol,
    required double lp0,
    required double lp1,
    required double decay,
    int seed = 7,
  }) {
    final rnd = math.Random(seed);
    final s = _rate * at ~/ 1000;
    final n = _rate * ms ~/ 1000;
    var y = 0.0;
    for (var i = 0; i < n && s + i < b.length; i++) {
      final fc = lp0 + (lp1 - lp0) * (i / n);
      final a = 1 - math.exp(-2 * math.pi * fc / _rate);
      y += a * ((rnd.nextDouble() * 2 - 1) - y);
      final t = i / _rate;
      final att = math.min(1.0, i / (_rate * 0.004));
      b[s + i] += y * math.exp(-t * 1000 / decay) * att * vol * 2.2;
    }
  }

  static Uint8List _build(int ms, void Function(Float64List b) layers) {
    final b = Float64List(_rate * ms ~/ 1000);
    layers(b);
    var peak = 0.0;
    for (final v in b) {
      if (v.abs() > peak) peak = v.abs();
    }
    final g = peak > 0.92 ? 0.92 / peak : 1.0;

    final n = b.length;
    final data = ByteData(44 + n * 2);
    void str(int off, String t) {
      for (var i = 0; i < t.length; i++) {
        data.setUint8(off + i, t.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + n * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); // PCM
    data.setUint16(22, 1, Endian.little); // mono
    data.setUint32(24, _rate, Endian.little);
    data.setUint32(28, _rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, n * 2, Endian.little);
    for (var i = 0; i < n; i++) {
      data.setInt16(44 + i * 2, (b[i] * g * 32767).round(), Endian.little);
    }
    return data.buffer.asUint8List();
  }
}

/// Items fade + scale in (staggered by [index]) — plays only when [play] is
/// true at creation time, i.e. right after the product filter changed.
class _PopIn extends StatefulWidget {
  final bool play;
  final int index;
  final bool strong;
  final Widget child;
  const _PopIn({
    required this.play,
    required this.index,
    required this.strong,
    required this.child,
  });

  @override
  State<_PopIn> createState() => _PopInState();
}

class _PopInState extends State<_PopIn> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  Animation<double>? _scale;
  Animation<double>? _fade;

  @override
  void initState() {
    super.initState();
    if (!widget.play) return;
    final delay = math.min(widget.index * 80, 480);
    final total = 440 + delay;
    final c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    );
    final begin = delay / total;
    _scale = CurvedAnimation(
      parent: c,
      curve: Interval(begin, 1.0, curve: Curves.easeOutBack),
    );
    _fade = CurvedAnimation(
      parent: c,
      curve: Interval(begin, 1.0, curve: Curves.easeOut),
    );
    _c = c..forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return widget.child;
    final from = widget.strong ? 0.55 : 0.8;
    return AnimatedBuilder(
      animation: c,
      child: widget.child,
      builder:
          (_, child) => Opacity(
            opacity: _fade!.value.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: from + (1 - from) * _scale!.value,
              child: child,
            ),
          ),
    );
  }
}

/// The flying card + ring + confetti shown when a move succeeds.
class _FlyMoveFx extends StatefulWidget {
  final Offset from;
  final Offset to;
  final String label;
  final String fromLabel; // e.g. "Mon, 12 Oct" (source day)
  final String dateLabel; // e.g. "Sun, 18 Oct" (target day)
  final VoidCallback onLand;
  final VoidCallback onDone;
  final int ms;
  final int step; // bulk series: 1-based flight number (0 = single move)
  final int total; // bulk series: number of flights
  final bool offGrid; // target isn't on the grid → no confetti, amber tag
  const _FlyMoveFx({
    required this.from,
    required this.to,
    required this.label,
    required this.fromLabel,
    required this.dateLabel,
    required this.onLand,
    required this.onDone,
    this.ms = 3200,
    this.step = 0,
    this.total = 0,
    this.offGrid = false,
  });

  @override
  State<_FlyMoveFx> createState() => _FlyMoveFxState();
}

class _FlyMoveFxState extends State<_FlyMoveFx>
    with SingleTickerProviderStateMixin {
  static const double _liftT = 0.22; // card sits on the FROM day, then lifts
  static const double _landT = 0.62; // touches down on the TO day
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.ms),
  );
  bool _landed = false;

  Offset get _ctrl {
    final mid = Offset.lerp(widget.from, widget.to, 0.5)!;
    final lift = math.min(170.0, (widget.to - widget.from).distance * 0.45) + 50;
    return mid + Offset(0, -lift);
  }

  Offset _at(double p) {
    final a = widget.from, c = _ctrl, b = widget.to;
    final q = 1 - p;
    return Offset(
      q * q * a.dx + 2 * q * p * c.dx + p * p * b.dx,
      q * q * a.dy + 2 * q * p * c.dy + p * p * b.dy,
    );
  }

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (!_landed && _c.value >= _landT) {
        _landed = true;
        widget.onLand();
      }
    });
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _fxTag(IconData icon, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.35),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: Colors.white),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final t = _c.value;
            final travel = ((t - _liftT) / (_landT - _liftT)).clamp(0.0, 1.0);
            final pos = _at(Curves.easeInOutCubic.transform(travel));
            final after = ((t - _landT) / 0.14).clamp(0.0, 1.0);
            final scale =
                t < _liftT
                    ? 1 + 0.25 * (t / _liftT)
                    : 1.25 - 0.85 * Curves.easeIn.transform(after);
            final cardOpacity = (1 - after).clamp(0.0, 1.0);
            final burst = ((t - _landT) / (1 - _landT)).clamp(0.0, 1.0);
            // "From" tag: fully visible while the card sits on the old day,
            // then fades as it flies away. "To" tag: visible until landing.
            final fromOp =
                t < _liftT ? 1.0 : (1 - travel * 1.6).clamp(0.0, 1.0);
            final toOp = t < _landT ? 1.0 : 0.0;

            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _FxPainter(
                      at: _at,
                      to: widget.to,
                      travel: travel,
                      burst: burst,
                      flying: t < _landT + 0.05,
                      offGrid: widget.offGrid,
                      from: widget.from,
                      t: t,
                      liftT: _liftT,
                      landT: _landT,
                    ),
                  ),
                ),
                // FROM tag — on the day the delivery is leaving.
                if (fromOp > 0)
                  Positioned(
                    left: widget.from.dx - 100,
                    top: widget.from.dy - 62,
                    width: 200,
                    child: Opacity(
                      opacity: fromOp,
                      child: Center(
                        child: _fxTag(
                          Icons.logout_rounded,
                          'From · ${widget.fromLabel}',
                          const Color(0xFFEF6C00),
                        ),
                      ),
                    ),
                  ),
                // TO tag — on the day it will land.
                if (toOp > 0)
                  Positioned(
                    left: widget.to.dx - 100,
                    top: widget.to.dy - 62,
                    width: 200,
                    child: Opacity(
                      opacity: toOp,
                      child: Center(
                        child: _fxTag(
                          Icons.login_rounded,
                          widget.offGrid
                              ? 'To · ${widget.dateLabel} (later)'
                              : 'To · ${widget.dateLabel}',
                          PkgTheme.primary,
                        ),
                      ),
                    ),
                  ),
                // Bulk progress: "Moving 2 of 8".
                if (widget.total > 1)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: MediaQuery.of(context).padding.top + 10,
                    child: Center(
                      child: _fxTag(
                        Icons.swap_horiz_rounded,
                        'Moving ${widget.step} of ${widget.total}',
                        PkgTheme.primary,
                      ),
                    ),
                  ),
                if (cardOpacity > 0)
                  Positioned(
                    left: pos.dx - 95,
                    top: pos.dy - 26,
                    width: 190,
                    child: Opacity(
                      opacity: cardOpacity,
                      child: Transform.scale(
                        scale: scale,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: PkgTheme.card,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: PkgTheme.primary,
                                width: 1.6,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: PkgTheme.primary.withOpacity(0.35),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.local_shipping_rounded,
                                  size: 16,
                                  color: PkgTheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: PkgTheme.ink,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                      Text(
                                        '${widget.fromLabel}  →  ${widget.dateLabel}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          color: PkgTheme.primary,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (burst > 0)
                  Positioned(
                    left: widget.to.dx - 100,
                    top: widget.to.dy - 34 - 54 * Curves.easeOut.transform(burst),
                    width: 200,
                    child: Opacity(
                      opacity: (1 - Curves.easeIn.transform(burst)).clamp(0.0, 1.0),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color:
                                widget.offGrid
                                    ? const Color(0xFFF59E0B)
                                    : PkgTheme.success,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  widget.offGrid
                                      ? '${widget.dateLabel} · later'
                                      : 'Moved to ${widget.dateLabel}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FxPainter extends CustomPainter {
  final Offset Function(double) at;
  final Offset to;
  final double travel;
  final double burst;
  final bool flying;
  final bool offGrid;
  final Offset from;
  final double t;
  final double liftT;
  final double landT;
  _FxPainter({
    required this.at,
    required this.to,
    required this.travel,
    required this.burst,
    required this.flying,
    required this.from,
    required this.t,
    required this.liftT,
    required this.landT,
    this.offGrid = false,
  });

  static const _palette = [
    Color(0xFF10B981),
    Color(0xFF4F46E5),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF3B82F6),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const orange = Color(0xFFEF6C00);

    // Dotted route FROM → TO (dots already travelled are solid).
    if (t < landT) {
      const dots = 26;
      final routeOp = (1 - ((t - liftT) / (landT - liftT)) * 0.35).clamp(0.0, 1.0);
      for (var k = 0; k <= dots; k++) {
        final p = k / dots;
        final done = p <= Curves.easeInOutCubic.transform(travel);
        canvas.drawCircle(
          at(p),
          done ? 3.2 : 2.4,
          Paint()
            ..color = PkgTheme.primary
                .withOpacity((done ? 0.85 : 0.4) * routeOp),
        );
      }
    }

    // Pulsing ring on the source day while the card sits there.
    if (t < landT) {
      final pulse = (math.sin(t * 38) + 1) / 2;
      final fade = t < liftT ? 1.0 : (1 - travel * 1.6).clamp(0.0, 1.0);
      canvas.drawCircle(
        from,
        20 + 10 * pulse,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.4
          ..color = orange.withOpacity(0.85 * fade),
      );
      canvas.drawCircle(
        from,
        12,
        Paint()..color = orange.withOpacity(0.22 * fade),
      );
      // Target marker: steady dashed-look ring where it will land.
      canvas.drawCircle(
        to,
        20 + 6 * pulse,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = PkgTheme.primary.withOpacity(0.8),
      );
      canvas.drawCircle(
        to,
        12,
        Paint()..color = PkgTheme.primary.withOpacity(0.18),
      );
    }

    // Comet trail behind the flying card.
    if (flying && travel > 0 && travel < 1) {
      for (var k = 1; k <= 8; k++) {
        final pk = (travel - k * 0.05).clamp(0.0, 1.0);
        final o = at(Curves.easeInOutCubic.transform(pk));
        canvas.drawCircle(
          o,
          9 - k * 0.8,
          Paint()..color = PkgTheme.primary.withOpacity(0.42 - k * 0.045),
        );
      }
    }
    if (burst <= 0 || offGrid) return;

    // Two expanding rings where the card lands.
    for (var r = 0; r < 2; r++) {
      final b = ((burst - r * 0.18) / (1 - r * 0.18)).clamp(0.0, 1.0);
      if (b <= 0) continue;
      canvas.drawCircle(
        to,
        18 + 90 * Curves.easeOut.transform(b),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2 * (1 - b)
          ..color = PkgTheme.success.withOpacity((1 - b) * 0.8),
      );
    }

    // Confetti burst.
    const n = 22;
    final e = Curves.easeOutCubic.transform(burst);
    for (var i = 0; i < n; i++) {
      final ang = i * 2 * math.pi / n + (i % 3) * 0.17;
      final dist = (46 + (i % 4) * 16) * e;
      final o =
          to +
          Offset(math.cos(ang) * dist, math.sin(ang) * dist + 34 * burst * burst);
      final sz = (7.0 - (i % 3)) * (1 - burst);
      final paint =
          Paint()..color = _palette[i % _palette.length].withOpacity(1 - burst * 0.9);
      if (i.isEven) {
        canvas.save();
        canvas.translate(o.dx, o.dy);
        canvas.rotate(ang + burst * 6);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: sz * 1.6, height: sz),
            const Radius.circular(1.5),
          ),
          paint,
        );
        canvas.restore();
      } else {
        canvas.drawCircle(o, sz * 0.7, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FxPainter old) =>
      old.travel != travel ||
      old.burst != burst ||
      old.flying != flying ||
      old.t != t;
}

class _DragHint {
  final int status; // -1 hidden · 0 neutral · 1 can drop · 2 can't drop
  final String text;
  const _DragHint(this.status, this.text);
}

/// Small bouncing "Drop here" hint shown on every day that can take the set.
class _DropZoneChip extends StatefulWidget {
  const _DropZoneChip();
  @override
  State<_DropZoneChip> createState() => _DropZoneChipState();
}

class _DropZoneChipState extends State<_DropZoneChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(vertical: 7),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PkgTheme.success.withOpacity(0.7)),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder:
            (_, __) => Transform.translate(
              offset: Offset(0, -2 + 4 * _c.value),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.arrow_downward_rounded,
                    size: 13,
                    color: PkgTheme.success,
                  ),
                  SizedBox(width: 2),
                  Text(
                    'Drop here',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: PkgTheme.success,
                    ),
                  ),
                ],
              ),
            ),
      ),
    );
  }
}

class _DragData {
  final String fromDate;
  final List<PkgItem> items;
  const _DragData(this.fromDate, this.items);
}

class _Opt {
  final String name;
  final String qty;
  final bool milk;
  const _Opt(this.name, this.qty, [this.milk = false]);
}

class _DayView {
  final int dayNo;
  final PkgDay? day; // null = a date with no entry in the schedule
  final String date;
  final List<PkgItem> items;
  const _DayView(this.dayNo, this.day, this.items, [this.date = '']);
}

class _ItemState {
  final IconData icon;
  final Color color;
  final String label;
  const _ItemState(this.icon, this.color, this.label);
}

// ── WhatsApp icon (same painter as Live Order Detail) ───────────────────────
class _WhatsAppIconPainter extends CustomPainter {
  const _WhatsAppIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF25D366);
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width / 2,
      bg,
    );

    final fg =
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.09
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.28;
    canvas.drawPath(
      Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r)),
      fg,
    );

    final tail =
        Path()
          ..moveTo(cx - r * 0.3, cy + r * 0.85)
          ..lineTo(cx - r * 0.9, cy + r * 1.4)
          ..lineTo(cx + r * 0.2, cy + r * 0.95);
    canvas.drawPath(
      tail,
      Paint()
        ..style = PaintingStyle.fill
        ..color = const Color(0xFF25D366),
    );
    canvas.drawPath(
      tail,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.07
        ..strokeJoin = StrokeJoin.round,
    );

    final phone =
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * 0.08
          ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(cx - r * 0.45, cy - r * 0.6)
        ..quadraticBezierTo(cx - r * 0.6, cy - r * 0.1, cx - r * 0.1, cy + r * 0.15)
        ..quadraticBezierTo(cx + r * 0.3, cy + r * 0.5, cx + r * 0.55, cy + r * 0.3),
      phone,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── Move helpers ────────────────────────────────────────────────────────────
enum _MoveMode { single, fromHere }

class _MoveRec {
  final String label;
  final String from;
  final String to;
  const _MoveRec(this.label, this.from, this.to);
}

class _MoveGroup {
  final String title;
  final List<_MoveRec> recs;
  final DateTime at;
  const _MoveGroup(this.title, this.recs, this.at);
}

/// "Moved deliveries" dropdown for the Summary page: tap to open, every bulk /
/// single move with its full from → to list.
class _MovesDropdown extends StatefulWidget {
  final List<_MoveGroup> groups;
  final String Function(String) fmt;
  const _MovesDropdown({required this.groups, required this.fmt});

  @override
  State<_MovesDropdown> createState() => _MovesDropdownState();
}

class _MovesDropdownState extends State<_MovesDropdown> {
  bool _open = false;
  final Set<int> _openGroups = {0};

  String _time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour >= 12 ? 'PM' : 'AM'}';
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.groups.fold<int>(0, (a, g) => a + g.recs.length);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: PkgTheme.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PkgTheme.line),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _open = !_open);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.swap_horiz_rounded,
                    size: 18,
                    color: PkgTheme.primary,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Moved deliveries',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.ink,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: PkgTheme.tint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$total',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: PkgTheme.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child:
                !_open
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                      child: Column(
                        children: [
                          const Divider(height: 1, color: PkgTheme.line),
                          for (var g = 0; g < widget.groups.length; g++) ...[
                            InkWell(
                              onTap:
                                  () => setState(() {
                                    if (!_openGroups.remove(g)) _openGroups.add(g);
                                  }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        widget.groups[g].title,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: PkgTheme.ink,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      _time(widget.groups[g].at),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: PkgTheme.muted,
                                      ),
                                    ),
                                    Icon(
                                      _openGroups.contains(g)
                                          ? Icons.expand_less_rounded
                                          : Icons.expand_more_rounded,
                                      size: 18,
                                      color: PkgTheme.muted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_openGroups.contains(g))
                              for (var i = 0; i < widget.groups[g].recs.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 20,
                                        height: 20,
                                        alignment: Alignment.center,
                                        decoration: const BoxDecoration(
                                          color: PkgTheme.success,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Text(
                                          '${i + 1}',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        flex: 4,
                                        child: Text(
                                          widget.groups[g].recs[i].label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: PkgTheme.muted,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 5,
                                        child: Text(
                                          '${widget.fmt(widget.groups[g].recs[i].from)}  →  ${widget.fmt(widget.groups[g].recs[i].to)}',
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: PkgTheme.success,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            if (g < widget.groups.length - 1)
                              const Divider(height: 1, color: PkgTheme.line),
                          ],
                        ],
                      ),
                    ),
          ),
        ],
      ),
    );
  }
}

class _Shift {
  final PkgItem item;
  final PkgDay day; // where it is now
  final String to; // where it goes
  const _Shift(this.item, this.day, this.to);
}

// ═══════════════════════════════════════════════════════════════════════════
// DAY PAGE — replaces the old day popup. Slot (edit) · Move per product.
// Data lives in the host State; the page rebuilds whenever the host does.
// ═══════════════════════════════════════════════════════════════════════════
class _DayPage extends StatelessWidget {
  final _PackageOrderDetailScreenState host;
  final String date;
  final bool fromSummary;
  const _DayPage({
    required this.host,
    required this.date,
    this.fromSummary = false,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PkgTheme.bg,
      // Main grid → "+" (add another product, coming soon).
      // Summary   → floating "Raise complaint" pill.
      floatingActionButton:
          fromSummary
              ? FloatingActionButton.extended(
                heroTag: 'raise_complaint',
                elevation: 3,
                backgroundColor: PkgTheme.card,
                foregroundColor: PkgTheme.primary,
                shape: StadiumBorder(
                  side: BorderSide(color: PkgTheme.primary.withOpacity(0.55)),
                ),
                onPressed: () => host._openSupportSheet(context),
                icon: const Icon(Icons.headset_mic_rounded, size: 20),
                label: const Text(
                  'Raise complaint',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
              )
              : FloatingActionButton(
                heroTag: 'add_product',
                backgroundColor: PkgTheme.primary,
                foregroundColor: Colors.white,
                tooltip: 'Add product',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  pkgToast(context, 'Add other products — coming soon');
                },
                child: const Icon(Icons.add_rounded, size: 28),
              ),
      appBar: AppBar(
        backgroundColor: PkgTheme.card,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: PkgTheme.ink),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              host.order.user.userName.isEmpty ? '—' : host.order.user.userName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: PkgTheme.ink,
              ),
            ),
            Text(
              [
                _PackageOrderDetailScreenState._last8(host.order.user.userId),
                host.order.detail.packageName,
              ].where((e) => e.isNotEmpty).join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: PkgTheme.muted,
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: PkgTheme.line),
        ),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: host._rev,
        builder: (ctx, _, __) {
          final v = host._viewFor(date);
          if (v == null) {
            return const Center(
              child: Text('No delivery', style: TextStyle(color: PkgTheme.muted)),
            );
          }
          final day = v.day!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  'Day ${v.dayNo} · ${host._shortDate(day.date)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: PkgTheme.primary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: PkgTheme.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: PkgTheme.line),
                ),
                child:
                    v.items.isEmpty
                        ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: Text(
                              'No delivery',
                              style: TextStyle(
                                fontSize: 12,
                                color: PkgTheme.muted,
                              ),
                            ),
                          ),
                        )
                        : Column(
                          children: [
                            for (final it in v.items)
                              host._popupRow(it, day, host._pageSetter),
                          ],
                        ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SUMMARY PAGE — all package details + the full delivery schedule.
// ═══════════════════════════════════════════════════════════════════════════
class _LegendDot extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _LegendDot(this.icon, this.color, this.text);

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: color),
      const SizedBox(width: 4),
      Text(text, style: const TextStyle(fontSize: 11, color: PkgTheme.muted)),
    ],
  );
}

class _SummaryPage extends StatefulWidget {
  final _PackageOrderDetailScreenState host;
  const _SummaryPage({required this.host});

  @override
  State<_SummaryPage> createState() => _SummaryPageState();
}

class _SummaryPageState extends State<_SummaryPage> {
  final ScrollController _ctl = ScrollController();
  final Map<String, GlobalKey> _keys = {};

  @override
  void initState() {
    super.initState();
    widget.host._dragScroll = _ctl; // drag auto-scroll drives this page
    final focus = widget.host._summaryFocus;
    final glow = widget.host._summaryGlow;
    widget.host._summaryGlow = null;
    if (focus != null) {
      widget.host._summaryFocus = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 450), () {
          final ctx = _keys[focus]?.currentContext;
          if (!mounted || ctx == null) return;
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.3,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
          );
          // …then every moved day glows green so they are easy to spot.
          if (glow != null && glow.isNotEmpty) {
            Future.delayed(const Duration(milliseconds: 500), () {
              if (!mounted) return;
              setState(() => widget.host._flashDates = glow.toSet());
              Future.delayed(const Duration(milliseconds: 4500), () {
                if (!mounted) return;
                setState(() => widget.host._flashDates = <String>{});
              });
            });
          }
        });
      });
    }
  }

  @override
  void dispose() {
    widget.host._dragScroll = widget.host._scroll;
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.host;
    return Scaffold(
      backgroundColor: PkgTheme.bg,
      appBar: AppBar(
        backgroundColor: PkgTheme.card,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: PkgTheme.ink),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Summary',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: PkgTheme.ink,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: PkgTheme.line),
        ),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: host._rev,
        builder: (ctx, _, __) {
          final days = host._visibleDays(all: true);
          return ListView(
            controller: _ctl,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
            children: [
              host._buildSummaryCard(forSummary: true),
              if (host._loadingDetail)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 36),
                  child: Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: PkgTheme.primary,
                    ),
                  ),
                )
              else if (host._detailError.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      Text(
                        host._detailError,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: PkgTheme.danger,
                        ),
                      ),
                      TextButton(
                        onPressed: host._loadDetail,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              else ...[
              if (host._moveLog.isNotEmpty)
                _MovesDropdown(groups: host._moveLog, fmt: host._shortDate),
              Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 2),
                child: Text(
                  'Schedule · ${pkgFmtDate(host.order.detail.startDate)} → ${pkgFmtDate(host.order.detail.endDate)}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: PkgTheme.ink,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 10, left: 2),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: const [
                    _LegendDot(Icons.check_circle_rounded, PkgTheme.success, 'Delivered'),
                    _LegendDot(Icons.cancel_rounded, PkgTheme.danger, 'Not delivered'),
                    _LegendDot(Icons.square_rounded, Color(0xFFFCA5A5), 'Cancelled day'),
                    _LegendDot(Icons.square_rounded, Color(0xFFD1D5DB), 'Past day'),
                  ],
                ),
              ),
              if (days.isNotEmpty &&
                  (pkgParseDate(days.last.date)?.isAfter(
                        pkgParseDate(host.order.detail.endDate) ?? DateTime(1900),
                      ) ??
                      false))
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.north_east_rounded,
                        size: 15,
                        color: Color(0xFFF59E0B),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Moved deliveries after ${pkgFmtDate(host.order.detail.endDate)} '
                          '(package end date) are shown at the end of the schedule.',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              host._masonry(days, summary: true, keys: _keys),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// MOVE CALENDAR — available days highlighted, unavailable days blurred.
// Pops with the chosen yyyy-MM-dd string.
// ═══════════════════════════════════════════════════════════════════════════
class _MoveCalendarPage extends StatefulWidget {
  final String productName;
  final String qty;
  final String fromDate;
  final String availableText;
  final DateTime firstDate;
  final DateTime lastDate; // tomorrow + 29 days
  final bool Function(String date) isAvailable;

  const _MoveCalendarPage({
    required this.productName,
    required this.qty,
    required this.fromDate,
    required this.availableText,
    required this.firstDate,
    required this.lastDate,
    required this.isAvailable,
  });

  @override
  State<_MoveCalendarPage> createState() => _MoveCalendarPageState();
}

class _MoveCalendarPageState extends State<_MoveCalendarPage> {
  String? _sel;

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  static const _wk = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Widget _cell(DateTime d) {
    final s = _ymd(d);
    // Beyond the visible window → empty space (cleaner than a faded number).
    final isFrom = s == widget.fromDate;
    final ok = !d.isBefore(widget.firstDate) && widget.isAvailable(s);
    final sel = _sel == s;

    // Available  → tinted box with a blue border
    // Selected   → solid blue
    // Current    → orange border
    // Unavailable→ just a light grey number (no box, no blur)
    if (!ok && !isFrom) {
      return Center(
        child: Text(
          '${d.day}',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Color(0xFFC3C9D2),
          ),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap:
          ok
              ? () {
                HapticFeedback.selectionClick();
                setState(() => _sel = s);
              }
              : null,
      child: Container(
        margin: const EdgeInsets.all(3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color:
              sel
                  ? PkgTheme.primary
                  : isFrom
                  ? Colors.white
                  : PkgTheme.tint,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color:
                sel
                    ? PkgTheme.primary
                    : isFrom
                    ? PkgTheme.accent
                    : PkgTheme.primary.withOpacity(0.55),
            width: 1.4,
          ),
        ),
        child: Text(
          '${d.day}',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color:
                sel
                    ? Colors.white
                    : isFrom
                    ? PkgTheme.accent
                    : PkgTheme.primaryDark,
          ),
        ),
      ),
    );
  }

  Widget _legend(Color fill, Color border, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: border),
        ),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 11, color: PkgTheme.muted)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    // Window = tomorrow .. tomorrow + 29. Days are grouped per month; each month
    // starts under the right weekday column.
    final groups = <List<DateTime>>[];
    for (var d = widget.firstDate;
        !d.isAfter(widget.lastDate);
        d = DateTime(d.year, d.month, d.day + 1)) {
      if (groups.isEmpty || groups.last.first.month != d.month) {
        groups.add(<DateTime>[]);
      }
      groups.last.add(d);
    }

    return Scaffold(
      backgroundColor: PkgTheme.bg,
      appBar: AppBar(
        backgroundColor: PkgTheme.card,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: PkgTheme.ink),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Move delivery',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: PkgTheme.ink,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: PkgTheme.line),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
        children: [
          // What is being moved + where it can go
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: PkgTheme.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: PkgTheme.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.qty.isEmpty
                      ? widget.productName
                      : '${widget.productName} · ${widget.qty}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: PkgTheme.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Chosen on ${pkgFmtDate(widget.fromDate)}',
                  style: const TextStyle(fontSize: 12, color: PkgTheme.muted),
                ),
                if (widget.availableText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Available on: ${widget.availableText}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PkgTheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              for (final w in _wk)
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: PkgTheme.muted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          for (final g in groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 2, left: 2),
              child: Text(
                '${_months[g.first.month - 1]} ${g.first.year}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: PkgTheme.ink,
                ),
              ),
            ),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < g.first.weekday % 7; i++) const SizedBox(),
                for (final d in g) _cell(d),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _legend(PkgTheme.tint, PkgTheme.primary.withOpacity(0.55), 'Available'),
              _legend(Colors.white, PkgTheme.accent, 'Chosen day'),
              _legend(
                const Color(0xFFF1F3F7),
                const Color(0xFFE5E7EB),
                'Not available',
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _sel == null ? null : () => Navigator.pop(context, _sel),
              style: ElevatedButton.styleFrom(
                backgroundColor: PkgTheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                _sel == null
                    ? 'Select an available day'
                    : 'Continue · ${pkgFmtDate(_sel!)}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}