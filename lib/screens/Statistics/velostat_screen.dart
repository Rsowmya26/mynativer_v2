// lib/screens/velostat_screen.dart
//
// Product Summary (VeloStat) — mobile version of velon_product_summary_ui.php
// Calls API request: 'velon_product_summary'
// Access tag: 'velostat_crista'
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';

class VeloStatScreen extends StatefulWidget {
  /// Set to false when the page is embedded inside another screen
  /// (e.g. the Daily Report) so the 'Product Summary' app bar is hidden.
  final bool showHeader;

  const VeloStatScreen({super.key, this.showHeader = true});

  @override
  State<VeloStatScreen> createState() => _VeloStatScreenState();
}

class _VeloStatScreenState extends State<VeloStatScreen> {
  final ApiService _apiService = ApiService();

  // Design tokens (from product_summary_dashboard.html — Tailwind slate palette)
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _bg = Color(0xFFF4F6FA);
  static const Color _s50 = Color(0xFFF8FAFC);
  static const Color _s100 = Color(0xFFF1F5F9);
  static const Color _s200 = Color(0xFFE2E8F0);
  static const Color _s300 = Color(0xFFCBD5E1);
  static const Color _s400 = Color(0xFF94A3B8);
  static const Color _s500 = Color(0xFF64748B);
  static const Color _s600 = Color(0xFF475569);
  static const Color _s700 = Color(0xFF334155);
  static const Color _s800 = Color(0xFF1E293B);
  static const Color _ink = _s800;
  static const Color _inkLight = _s500;
  static const Color _inkLighter = _s400;
  static const Color _border = _s100;
  static const Color _accent = Color(0xFF2563EB);
  static const Color _danger = Color(0xFFEF4444);

  // Created = emerald, Updated = amber
  static const Color _created = Color(0xFF10B981); // emerald-500
  static const Color _createdText = Color(0xFF059669); // emerald-600
  static const Color _updated = Color(0xFFFBBF24); // amber-400
  static const Color _updatedText = Color(0xFFF59E0B); // amber-500

  // Series tones: shops = blue, products = emerald, velon = purple
  static const _Tone _toneShops = _Tone(
    main: Color(0xFF2563EB),
    line: Color(0xFF2563EB),
    label: Color(0xFF2563EB),
    bg: Color(0xFFEFF6FF),
    border: Color(0xFFDBEAFE),
    border3: Color(0xFF93C5FD),
    badge: Color(0xFFBFDBFE),
    text7: Color(0xFF1D4ED8),
    text8: Color(0xFF1E40AF),
  );
  static const _Tone _toneProducts = _Tone(
    main: Color(0xFF10B981),
    line: Color(0xFF10B981),
    label: Color(0xFF059669),
    bg: Color(0xFFECFDF5),
    border: Color(0xFFD1FAE5),
    border3: Color(0xFF6EE7B7),
    badge: Color(0xFFA7F3D0),
    text7: Color(0xFF047857),
    text8: Color(0xFF065F46),
  );
  static const _Tone _toneVelon = _Tone(
    main: Color(0xFF9333EA),
    line: Color(0xFF8B5CF6),
    label: Color(0xFF9333EA),
    bg: Color(0xFFFAF5FF),
    border: Color(0xFFF3E8FF),
    border3: Color(0xFFD8B4FE),
    badge: Color(0xFFE9D5FF),
    text7: Color(0xFF7E22CE),
    text8: Color(0xFF6B21A8),
  );
  static const _Tone _toneAmber = _Tone(
    main: Color(0xFFF59E0B),
    line: Color(0xFFF59E0B),
    label: Color(0xFFD97706),
    bg: Color(0xFFFFFBEB),
    border: Color(0xFFFEF3C7),
    border3: Color(0xFFFCD34D),
    badge: Color(0xFFFDE68A),
    text7: Color(0xFFB45309),
    text8: Color(0xFF92400E),
  );
  static const List<_Tone> _tones = [_toneShops, _toneProducts, _toneVelon];

  // Activity Mix: one harmonious, high-contrast trio (indigo / teal / amber)
  static const List<Color> _mixColors = [
    Color(0xFF4F46E5), // Shops          – indigo
    Color(0xFF0D9488), // Shop Products  – teal
    Color(0xFFF59E0B), // Velon Products – amber
  ];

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
  static const List<String> _weekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  // State
  late DateTime _from;
  late DateTime _to;
  bool _loading = true;
  String? _error;
  int _reqId = 0;

  // Trend chart state
  int? _selectedIdx; // null = peak day
  final Set<int> _visible = {0, 1, 2}; // 0 shops, 1 products, 2 velon

  Map<String, dynamic> _overall = {};
  List<Map<String, dynamic>> _daily = [];
  _RangeTotals _range = _RangeTotals();

  @override
  void initState() {
    super.initState();
    final today = _today();
    _to = today;
    _from = DateTime(today.year, today.month, today.day - 8); // last 9 days
    _load();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  int _n(dynamic v) {
    if (v is num) return v.toInt();
    return int.tryParse('${v ?? 0}') ?? 0;
  }

  String _two(int v) => v.toString().padLeft(2, '0');

  String _fmtApi(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

  String _fmtDisplay(DateTime d) =>
      '${_two(d.day)} ${_months[d.month]} ${d.year}';

  String _fmtShort(DateTime d) => '${_two(d.day)} ${_months[d.month]}';

  String _fmtWeekday(DateTime d) =>
      '${_weekdays[d.weekday - 1]}, ${_fmtDisplay(d)}';

  DateTime? _parseApi(String s) {
    final p = s.split('-');
    if (p.length != 3) return null;
    final y = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    final d = int.tryParse(p[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  String _fmtNum(int n) {
    final s = n.toString();
    if (s.length <= 3) return s;
    final last3 = s.substring(s.length - 3);
    final rest = s.substring(0, s.length - 3);
    final b = StringBuffer();
    for (int i = 0; i < rest.length; i++) {
      if (i > 0 && (rest.length - i) % 2 == 0) b.write(',');
      b.write(rest[i]);
    }
    return '$b,$last3';
  }

  int? get _activePreset {
    if (_to != _today()) return null;
    final d = _to.difference(_from).inDays + 1;
    return const [7, 15, 30].contains(d) ? d : null;
  }

  // ── Data ───────────────────────────────────────────────────────────────────

  Future<void> _load() async {
    if (!mounted) return;
    final id = ++_reqId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _apiService.getVelonProductSummary(
        fromDate: _fmtApi(_from),
        toDate: _fmtApi(_to),
      );
      if (!mounted || id != _reqId) return; // ignore stale responses

      if (data['error'] == false) {
        final report = (data['report'] as Map?) ?? {};
        final overall = Map<String, dynamic>.from(
          (report['overall_totals'] as Map?) ?? {},
        );
        final rows =
            ((report['daily_summary'] as List?) ?? [])
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();

        final t = _RangeTotals();
        for (final d in rows) {
          t.shopsCreated += _n(d['shops_created']);
          t.shopsUpdated += _n(d['shops_updated']);
          t.productsCreated += _n(d['products_created']);
          t.productsUpdated += _n(d['products_updated']);
          t.velonCreated += _n(d['velon_product_details_created']);
          t.velonUpdated += _n(d['velon_product_details_updated']);
        }

        setState(() {
          _overall = overall;
          _daily = rows;
          _range = t;
          _selectedIdx = null;
          _loading = false;
        });
      } else {
        setState(() {
          _error = (data['message'] ?? 'Failed to load report').toString();
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted || id != _reqId) return;
      setState(() {
        _error = 'Something went wrong. Please try again.';
        _loading = false;
      });
    }
  }

  int get _spanDays => _to.difference(_from).inDays + 1;

  bool get _canGoNext => _to.isBefore(_today());

  String get _rangeLabel {
    if (_from == _to) return _fmtDisplay(_to);
    if (_from.year == _to.year) {
      return '${_fmtShort(_from)} – ${_fmtDisplay(_to)}';
    }
    return '${_fmtDisplay(_from)} – ${_fmtDisplay(_to)}';
  }

  void _stepFrom(int dir) {
    final nf = DateTime(_from.year, _from.month, _from.day + dir);
    if (nf.isAfter(_to) || nf.isBefore(DateTime(2024))) return;
    HapticFeedback.lightImpact();
    setState(() => _from = nf);
    _load();
  }

  void _stepTo(int dir) {
    final nt = DateTime(_to.year, _to.month, _to.day + dir);
    if (nt.isAfter(_today()) || nt.isBefore(_from)) return;
    HapticFeedback.lightImpact();
    setState(() => _to = nt);
    _load();
  }

  ThemeData _pickerTheme(BuildContext ctx) => Theme.of(ctx).copyWith(
    colorScheme: const ColorScheme.light(
      primary: _accent,
      onPrimary: _white,
      surface: _white,
      onSurface: _ink,
    ),
  );

  Future<void> _pickFrom() async {
    HapticFeedback.lightImpact();
    final picked = await showDatePicker(
      context: context,
      initialDate: _from,
      firstDate: DateTime(2024),
      lastDate: _to,
      helpText: 'SELECT FROM DATE',
      builder: (ctx, child) => Theme(data: _pickerTheme(ctx), child: child!),
    );
    if (picked == null) return;
    setState(() => _from = DateTime(picked.year, picked.month, picked.day));
    _load();
  }

  Future<void> _pickTo() async {
    HapticFeedback.lightImpact();
    final picked = await showDatePicker(
      context: context,
      initialDate: _to,
      firstDate: _from,
      lastDate: _today(),
      helpText: 'SELECT TO DATE',
      builder: (ctx, child) => Theme(data: _pickerTheme(ctx), child: child!),
    );
    if (picked == null) return;
    setState(() => _to = DateTime(picked.year, picked.month, picked.day));
    _load();
  }

  /// Moves the whole window back (-1) or forward (+1) by its own length.
  void _shiftRange(int dir) {
    final span = _spanDays;
    final today = _today();
    var newFrom = DateTime(_from.year, _from.month, _from.day + dir * span);
    var newTo = DateTime(_to.year, _to.month, _to.day + dir * span);
    if (newTo.isAfter(today)) {
      newTo = today;
      newFrom = DateTime(today.year, today.month, today.day - (span - 1));
    }
    if (newFrom.isBefore(DateTime(2024))) return;
    HapticFeedback.lightImpact();
    setState(() {
      _from = newFrom;
      _to = newTo;
    });
    _load();
  }

  void _applyPreset(int days) {
    HapticFeedback.lightImpact();
    final today = _today();
    setState(() {
      _to = today;
      _from = DateTime(today.year, today.month, today.day - (days - 1));
    });
    _load();
  }

  /// One entry per calendar day in range (zero-filled) so the trend line is
  /// honest about quiet days. Falls back to raw rows for very long ranges.
  List<_DayPoint> _filledDaily() {
    final byDate = <String, Map<String, dynamic>>{};
    for (final d in _daily) {
      byDate[(d['date'] ?? '').toString()] = d;
    }
    final days = _to.difference(_from).inDays + 1;
    final points = <_DayPoint>[];

    if (days > 92) {
      for (final d in _daily) {
        final dt = _parseApi((d['date'] ?? '').toString());
        if (dt == null) continue;
        points.add(_pointFrom(dt, d));
      }
      return points;
    }

    for (int i = 0; i < days; i++) {
      final dt = DateTime(_from.year, _from.month, _from.day + i);
      points.add(_pointFrom(dt, byDate[_fmtApi(dt)]));
    }
    return points;
  }

  _DayPoint _pointFrom(DateTime dt, Map<String, dynamic>? d) {
    int g(String k) => d == null ? 0 : _n(d[k]);
    return _DayPoint(
      date: dt,
      shopsCreated: g('shops_created'),
      shopsUpdated: g('shops_updated'),
      productsCreated: g('products_created'),
      productsUpdated: g('products_updated'),
      velonCreated: g('velon_product_details_created'),
      velonUpdated: g('velon_product_details_updated'),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: Column(
        children: [
          if (widget.showHeader) _buildHeader(),
          Expanded(
            child: RefreshIndicator(
              color: _accent,
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  12,
                  12,
                  12,
                  32 + MediaQuery.of(context).padding.bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildFilterCard(),
                    const SizedBox(height: 10),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: _accent,
                            strokeWidth: 2.5,
                          ),
                        ),
                      )
                    else if (_error != null)
                      _buildErrorCard()
                    else if (_overall.isEmpty)
                      _buildEmptyCard('No data found')
                    else
                      ..._buildContent(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Header ─────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Container(
      decoration: const BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded, color: _s700),
                iconSize: 22,
                onPressed: () {
                  HapticFeedback.lightImpact();
                  Navigator.maybePop(context);
                },
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 8),
              const Text(
                'Product Summary',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: _s800,
                  letterSpacing: -0.3,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: _toneShops.bg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _toneShops.border),
                ),
                child: const Text(
                  'Live Feed',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Content ────────────────────────────────────────────────────────────────

  List<Widget> _buildContent() {
    final points = _filledDaily();
    final totalActivity =
        _range.shopsTotal + _range.productsTotal + _range.velonTotal;

    return [
      _sectionLabel('Content Overview'),
      const SizedBox(height: 8),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _overviewCard(
              label: 'Shops',
              icon: Icons.storefront_outlined,
              tone: _toneShops,
              total: _n(_overall['shops']),
              created: _range.shopsCreated,
              updated: _range.shopsUpdated,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _overviewCard(
              label: 'Shop Products',
              icon: Icons.inventory_2_outlined,
              tone: _toneProducts,
              total: _n(_overall['shop_products']),
              created: _range.productsCreated,
              updated: _range.productsUpdated,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _overviewCard(
              label: 'Velon Products',
              icon: Icons.science_outlined,
              tone: _toneVelon,
              total: _n(_overall['velon_product_details']),
              created: _range.velonCreated,
              updated: _range.velonUpdated,
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _buildTrendCard(points),
      const SizedBox(height: 10),
      _buildCreatedUpdatedCard(),
      const SizedBox(height: 10),
      _buildMixCard(totalActivity),
      const SizedBox(height: 14),
      _buildDailyHeader(),
      const SizedBox(height: 8),
      _buildDailyList(),
    ];
  }

  // ── Filter bar ─────────────────────────────────────────────────────────────

  Widget _buildFilterCard() {
    final active = _activePreset;
    return _card(
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _dateStepper(
                  _from,
                  onPrev: () => _stepFrom(-1),
                  onNext: () => _stepFrom(1),
                  onTap: _pickFrom,
                  canPrev:
                      !DateTime(
                        _from.year,
                        _from.month,
                        _from.day - 1,
                      ).isBefore(DateTime(2024)),
                  canNext: _from.isBefore(_to),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _dateStepper(
                  _to,
                  onPrev: () => _stepTo(-1),
                  onNext: () => _stepTo(1),
                  onTap: _pickTo,
                  canPrev: _to.isAfter(_from),
                  canNext: _canGoNext,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final d in const [7, 15, 30]) ...[
                Expanded(child: _presetChip('Last $d days', d, active == d)),
                if (d != 30) const SizedBox(width: 6),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _dateStepper(
    DateTime date, {
    required VoidCallback onPrev,
    required VoidCallback onNext,
    required VoidCallback onTap,
    required bool canPrev,
    required bool canNext,
  }) {
    Widget arrow(IconData icon, bool enabled, VoidCallback cb) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? cb : null,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, size: 20, color: enabled ? _accent : _s300),
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      decoration: BoxDecoration(
        color: _toneShops.bg.withOpacity(0.8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _toneShops.border),
      ),
      child: Row(
        children: [
          arrow(Icons.chevron_left_rounded, canPrev, onPrev),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _fmtDisplay(date),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: _s800,
                    ),
                  ),
                ),
              ),
            ),
          ),
          arrow(Icons.chevron_right_rounded, canNext, onNext),
        ],
      ),
    );
  }

  Widget _navButton(IconData icon, bool enabled, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: enabled ? _toneShops.bg : _s100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 20, color: enabled ? _accent : _s500),
      ),
    );
  }

  Widget _presetChip(String label, int days, bool selected) {
    return GestureDetector(
      onTap: () => _applyPreset(days),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? _toneShops.badge : _s200),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: selected ? _accent : _s600,
          ),
        ),
      ),
    );
  }

  // ── Overview cards (3 per row) ─────────────────────────────────────────────

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: _s500,
        ),
      ),
    );
  }

  Widget _overviewCard({
    required String label,
    required IconData icon,
    required _Tone tone,
    required int total,
    required int created,
    required int updated,
  }) {
    // All three cards use the exact same layout and font sizes,
    // so they always look the same size.
    return _card(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // title (centered)
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _s700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          // number (centered)
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _fmtNum(total),
                style: TextStyle(
                  fontSize: 28,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: tone.main,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Created | Updated pill
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: tone.bg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _countCell(
                    Icons.add_circle_rounded,
                    created,
                    _created,
                    _createdText,
                  ),
                ),
                Container(width: 1, height: 16, color: tone.border3),
                Expanded(
                  child: _countCell(
                    Icons.edit_rounded,
                    updated,
                    _updatedText,
                    _toneAmber.label,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _countCell(
    IconData icon,
    int value,
    Color iconColor,
    Color textColor,
  ) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 5),
            Text(
              _fmtNum(value),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Daily Activity Trend ───────────────────────────────────────────────────

  int _peakIndex(List<_DayPoint> pts) {
    int best = 0;
    for (int i = 1; i < pts.length; i++) {
      if (pts[i].total > pts[best].total) best = i;
    }
    return best;
  }

  void _toggleSeries(int i) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_visible.contains(i)) {
        if (_visible.length > 1) _visible.remove(i); // keep at least one
      } else {
        _visible.add(i);
      }
    });
  }

  Widget _buildTrendCard(List<_DayPoint> points) {
    if (points.isEmpty || points.every((p) => p.total == 0)) {
      return _buildEmptyCard('No activity in this range');
    }

    final n = points.length;
    final peakIdx = _peakIndex(points);
    final sel =
        (_selectedIdx != null && _selectedIdx! < n) ? _selectedIdx! : peakIdx;
    final total = points.fold<int>(0, (a, p) => a + p.total);
    final activeDays = points.where((p) => p.total > 0).length;
    final avg = total / n;

    final step = math.max(1, (n / 6).ceil());
    final labels = <int, String>{
      for (int i = 0; i < n; i += step) i: _fmtShort(points[i].date),
    };

    final shopsSum = points.fold<int>(0, (a, p) => a + p.shops);
    final productsSum = points.fold<int>(0, (a, p) => a + p.products);
    final velonSum = points.fold<int>(0, (a, p) => a + p.velon);

    return _card(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Daily Activity Trend',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _s800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 12),

          // KPI mini-cards
          Row(
            children: [
              _kpiTile('Total', _fmtNum(total), 'in range', _toneShops),
              const SizedBox(width: 6),
              _kpiTile(
                'Avg / day',
                avg.toStringAsFixed(1),
                'changes',
                _toneVelon,
              ),
              const SizedBox(width: 6),
              _kpiTile(
                'Peak day',
                _fmtNum(points[peakIdx].total),
                _fmtShort(points[peakIdx].date),
                _toneProducts,
              ),
              const SizedBox(width: 6),
              _kpiTile('Active', '$activeDays/$n', 'days', _toneAmber),
            ],
          ),
          const SizedBox(height: 12),

          // Series filter pills
          Row(
            children: [
              Expanded(child: _seriesPill(0, 'Shops', shopsSum)),
              const SizedBox(width: 6),
              Expanded(child: _seriesPill(1, 'Shop Products', productsSum)),
              const SizedBox(width: 6),
              Expanded(child: _seriesPill(2, 'Velon Products', velonSum)),
            ],
          ),
          const SizedBox(height: 10),

          // Interactive chart
          LayoutBuilder(
            builder: (ctx, c) {
              final w = c.maxWidth;
              void pick(double dx) {
                final i = _LineChartPainter.indexAt(dx, w, n);
                if (i != sel) {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedIdx = i);
                }
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => pick(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
                child: SizedBox(
                  height: 190,
                  width: w,
                  child: CustomPaint(
                    painter: _LineChartPainter(
                      series: [
                        points.map((p) => p.shops.toDouble()).toList(),
                        points.map((p) => p.products.toDouble()).toList(),
                        points.map((p) => p.velon.toDouble()).toList(),
                      ],
                      colors: [for (final t in _tones) t.line],
                      visible: [
                        for (int i = 0; i < 3; i++) _visible.contains(i),
                      ],
                      xLabels: labels,
                      selected: sel,
                      selectedLabel: _fmtShort(points[sel].date),
                      gridColor: _s200,
                      baseColor: _s300,
                      labelColor: _s400,
                      xLabelColor: _s500,
                      accentColor: _accent,
                      guideColor: const Color(0xFF3B82F6),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          const Center(
            child: Text(
              'Tap or drag on the chart to inspect a day',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: _s400,
              ),
            ),
          ),
          const SizedBox(height: 10),

          _selectedDayBox(points[sel]),
        ],
      ),
    );
  }

  Widget _kpiTile(String label, String value, String sub, _Tone tone) {
    Widget fit(Widget w) => SizedBox(
      width: double.infinity,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: w,
      ),
    );
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: tone.bg.withOpacity(0.6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: tone.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            fit(
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: tone.label,
                ),
              ),
            ),
            const SizedBox(height: 2),
            fit(
              Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: _s800,
                ),
              ),
            ),
            const SizedBox(height: 2),
            fit(
              Text(
                sub,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w500,
                  color: _s500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _seriesPill(int index, String label, int count) {
    final tone = _tones[index];
    final on = _visible.contains(index);
    return GestureDetector(
      onTap: () => _toggleSeries(index),
      child: Opacity(
        opacity: on ? 1 : 0.4,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: tone.bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: tone.border3),
          ),
          // scales down slightly if needed, so the 3 pills always fit
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: tone.main,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: tone.text7,
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: tone.badge,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _fmtNum(count),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: tone.text8,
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

  Widget _selectedDayBox(_DayPoint p) {
    Widget head(String t, {bool left = false, Color color = _s400}) => Expanded(
      flex: left ? 5 : 3,
      child: Text(
        t,
        textAlign: left ? TextAlign.left : TextAlign.right,
        style: TextStyle(
          fontSize: 10,
          fontWeight: left ? FontWeight.w400 : FontWeight.w600,
          color: color,
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _s50.withOpacity(0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _s200.withOpacity(0.8)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: _s200.withOpacity(0.6))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _fmtWeekday(p.date),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _s800,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: _toneShops.border,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${p.total} change${p.total == 1 ? '' : 's'}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: _toneShops.text7,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              head('Item', left: true, color: _s500),
              head('Created'),
              head('Updated'),
              head('Total', color: _s700),
            ],
          ),
          const SizedBox(height: 4),
          _selRow('Shops', p.shopsCreated, p.shopsUpdated, _toneShops, false),
          _selRow(
            'Shop Products',
            p.productsCreated,
            p.productsUpdated,
            _toneProducts,
            false,
          ),
          _selRow(
            'Velon Products',
            p.velonCreated,
            p.velonUpdated,
            _toneVelon,
            true,
          ),
        ],
      ),
    );
  }

  Widget _selRow(String label, int c, int u, _Tone tone, bool last) {
    Widget cellNum(int v, Color color) => Expanded(
      flex: 3,
      child: Text(
        '$v',
        textAlign: TextAlign.right,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: _s100)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: tone.main,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: _s700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          cellNum(c, _createdText),
          cellNum(u, _updatedText),
          cellNum(c + u, _s800),
        ],
      ),
    );
  }

  // ── Created vs Updated ─────────────────────────────────────────────────────

  Widget _buildCreatedUpdatedCard() {
    return _card(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Created vs Updated',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _s800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 12),
          _splitBar(
            'Shops',
            _range.shopsCreated,
            _range.shopsUpdated,
            _toneShops,
          ),
          const SizedBox(height: 10),
          _splitBar(
            'Shop Products',
            _range.productsCreated,
            _range.productsUpdated,
            _toneProducts,
          ),
          const SizedBox(height: 10),
          _splitBar(
            'Velon Products',
            _range.velonCreated,
            _range.velonUpdated,
            _toneVelon,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.only(top: 8),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: _s100)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _legendDot('Created', _created),
                const SizedBox(width: 16),
                _legendDot('Updated', _updated),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _splitBar(String label, int created, int updated, _Tone tone) {
    final total = created + updated;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: tone.main,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _s800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$created created · $updated updated',
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: _s500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            height: 10,
            color: _s100,
            child:
                total == 0
                    ? null
                    : Row(
                      children: [
                        if (created > 0)
                          Expanded(
                            flex: created,
                            child: Container(color: _created),
                          ),
                        if (updated > 0)
                          Expanded(
                            flex: updated,
                            child: Container(color: _updated),
                          ),
                      ],
                    ),
          ),
        ),
      ],
    );
  }

  // ── Activity Mix (donut) ───────────────────────────────────────────────────

  Widget _buildMixCard(int total) {
    final items = <List<dynamic>>[
      ['Shops', _range.shopsTotal, _toneShops],
      ['Shop Products', _range.productsTotal, _toneProducts],
      ['Velon Products', _range.velonTotal, _toneVelon],
    ];

    return _card(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Activity Mix',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _s800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 96,
                height: 96,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(96, 96),
                      painter: _DonutPainter(
                        values: [
                          for (final it in items) (it[1] as int).toDouble(),
                        ],
                        colors: _mixColors,
                        trackColor: _s100,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _fmtNum(total),
                          style: const TextStyle(
                            fontSize: 16,
                            height: 1,
                            fontWeight: FontWeight.w800,
                            color: _s800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'changes',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w500,
                            color: _s400,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    for (int i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _mixRow(
                        items[i][0] as String,
                        items[i][1] as int,
                        total,
                        _mixColors[i],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _mixRow(String label, int value, int total, Color color) {
    final pct = total == 0 ? 0 : (value / total * 100).round();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: _s700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${_fmtNum(value)} ',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _s800,
                ),
              ),
              TextSpan(
                text: '($pct%)',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w400,
                  color: _s400,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Daily Summary ──────────────────────────────────────────────────────────

  Widget _buildDailyHeader() {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _sectionLabel('Daily Summary'),
          Row(
            children: [
              _legendDot('Created', _created),
              const SizedBox(width: 12),
              _legendDot('Updated', _updated),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDailyList() {
    if (_daily.isEmpty) return _buildEmptyCard('No activity in this range');

    final rows = List<Map<String, dynamic>>.from(_daily)..sort(
      (a, b) =>
          (b['date'] ?? '').toString().compareTo((a['date'] ?? '').toString()),
    );

    return Column(
      children: [
        for (final d in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _dailyCard(d),
          ),
      ],
    );
  }

  Widget _dailyCard(Map<String, dynamic> d) {
    final dt = _parseApi((d['date'] ?? '').toString());
    final title = dt == null ? (d['date'] ?? '').toString() : _fmtDisplay(dt);

    final sc = _n(d['shops_created']), su = _n(d['shops_updated']);
    final pc = _n(d['products_created']), pu = _n(d['products_updated']);
    final vc = _n(d['velon_product_details_created']);
    final vu = _n(d['velon_product_details_updated']);
    final total = sc + su + pc + pu + vc + vu;

    return _card(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: _s400,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _s800,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: _toneShops.bg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: _toneShops.border),
                ),
                child: Text(
                  '$total change${total == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _dayChip('Shops', sc, su, _toneShops)),
              const SizedBox(width: 6),
              Expanded(child: _dayChip('Shop Products', pc, pu, _toneProducts)),
              const SizedBox(width: 6),
              Expanded(child: _dayChip('Velon Products', vc, vu, _toneVelon)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dayChip(String label, int created, int updated, _Tone tone) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: tone.bg.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tone.border.withOpacity(0.6)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: tone.label,
            ),
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$created',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _createdText,
                  ),
                ),
                const TextSpan(
                  text: ' / ',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _s400,
                  ),
                ),
                TextSpan(
                  text: '$updated',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _updatedText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── States ─────────────────────────────────────────────────────────────────

  Widget _buildErrorCard() {
    return _card(
      child: Column(
        children: [
          const Icon(Icons.error_outline_rounded, color: _danger, size: 32),
          const SizedBox(height: 10),
          Text(
            _error ?? 'Failed to load report',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: _inkLight),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: _load,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: _accent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Retry',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard(String message) {
    return _card(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(
        children: [
          const Icon(Icons.inbox_rounded, color: _inkLighter, size: 34),
          const SizedBox(height: 8),
          Text(message, style: const TextStyle(fontSize: 13, color: _inkLight)),
        ],
      ),
    );
  }

  // ── Reusable ───────────────────────────────────────────────────────────────

  Widget _legendDot(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: _s600,
          ),
        ),
      ],
    );
  }

  Widget _card({required Widget child, EdgeInsetsGeometry? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: child,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Data holders
// ─────────────────────────────────────────────────────────────────────────────

class _RangeTotals {
  int shopsCreated = 0;
  int shopsUpdated = 0;
  int productsCreated = 0;
  int productsUpdated = 0;
  int velonCreated = 0;
  int velonUpdated = 0;

  int get shopsTotal => shopsCreated + shopsUpdated;
  int get productsTotal => productsCreated + productsUpdated;
  int get velonTotal => velonCreated + velonUpdated;
}

class _Tone {
  final Color main, line, label, bg, border, border3, badge, text7, text8;
  const _Tone({
    required this.main,
    required this.line,
    required this.label,
    required this.bg,
    required this.border,
    required this.border3,
    required this.badge,
    required this.text7,
    required this.text8,
  });
}

class _DayPoint {
  final DateTime date;
  final int shopsCreated, shopsUpdated;
  final int productsCreated, productsUpdated;
  final int velonCreated, velonUpdated;

  _DayPoint({
    required this.date,
    required this.shopsCreated,
    required this.shopsUpdated,
    required this.productsCreated,
    required this.productsUpdated,
    required this.velonCreated,
    required this.velonUpdated,
  });

  int get shops => shopsCreated + shopsUpdated;
  int get products => productsCreated + productsUpdated;
  int get velon => velonCreated + velonUpdated;
  int get total => shops + products + velon;
}

// ─────────────────────────────────────────────────────────────────────────────
// Painters (no external chart package needed)
// ─────────────────────────────────────────────────────────────────────────────

class _LineChartPainter extends CustomPainter {
  final List<List<double>> series;
  final List<Color> colors;
  final List<bool> visible;
  final Map<int, String> xLabels;
  final int selected;
  final String selectedLabel;
  final Color gridColor;
  final Color baseColor;
  final Color labelColor;
  final Color xLabelColor;
  final Color accentColor;
  final Color guideColor;

  _LineChartPainter({
    required this.series,
    required this.colors,
    required this.visible,
    required this.xLabels,
    required this.selected,
    required this.selectedLabel,
    required this.gridColor,
    required this.baseColor,
    required this.labelColor,
    required this.xLabelColor,
    required this.accentColor,
    required this.guideColor,
  });

  static const double left = 28, right = 12, top = 10, bottom = 28;
  static const List<double> _widths = [2.5, 2.0, 2.5];

  /// Maps a touch x-position to the nearest data index.
  static int indexAt(double dx, double width, int n) {
    if (n <= 1) return 0;
    final w = width - left - right;
    if (w <= 0) return 0;
    final t = ((dx - left) / w).clamp(0.0, 1.0);
    return (t * (n - 1)).round();
  }

  TextPainter _tp(
    String text, {
    double size = 9,
    FontWeight weight = FontWeight.w500,
    required Color color,
  }) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: size, fontWeight: weight, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  void _dashedLine(
    Canvas canvas,
    Offset a,
    Offset b,
    Paint p, {
    double dash = 3,
    double gap = 3,
  }) {
    final dx = b.dx - a.dx, dy = b.dy - a.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len == 0) return;
    final ux = dx / len, uy = dy / len;
    double d = 0;
    while (d < len) {
      final e = math.min(d + dash, len);
      canvas.drawLine(
        Offset(a.dx + ux * d, a.dy + uy * d),
        Offset(a.dx + ux * e, a.dy + uy * e),
        p,
      );
      d += dash + gap;
    }
  }

  Path _smooth(List<Offset> pts) {
    final p = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final cx = (a.dx + b.dx) / 2;
      p.cubicTo(cx, a.dy, cx, b.dy, b.dx, b.dy);
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    final n = series.isEmpty ? 0 : series.first.length;
    if (n == 0 || w <= 0 || h <= 0) return;

    double maxV = 0;
    for (int si = 0; si < series.length; si++) {
      if (!visible[si]) continue;
      for (final v in series[si]) {
        maxV = math.max(maxV, v);
      }
    }
    final niceMax = maxV <= 4 ? 4.0 : (maxV / 4).ceil() * 4.0;

    double xAt(int i) => n == 1 ? left + w / 2 : left + w * i / (n - 1);
    double yAt(double v) => top + h - h * (v / niceMax);
    final baseY = top + h;

    // Grid (dashed) + y labels, solid baseline
    final gridPaint =
        Paint()
          ..color = gridColor
          ..strokeWidth = 1;
    for (int i = 1; i <= 4; i++) {
      final y = top + h - h * i / 4;
      _dashedLine(
        canvas,
        Offset(left, y),
        Offset(left + w, y),
        gridPaint,
        dash: 2,
        gap: 2,
      );
    }
    canvas.drawLine(
      Offset(left, baseY),
      Offset(left + w, baseY),
      Paint()
        ..color = baseColor
        ..strokeWidth = 1,
    );
    for (int i = 0; i <= 4; i++) {
      final y = top + h - h * i / 4;
      final tp = _tp((niceMax * i / 4).round().toString(), color: labelColor);
      tp.paint(canvas, Offset(left - 8 - tp.width, y - tp.height / 2));
    }

    // Selected-day guide
    final sx = xAt(selected);
    _dashedLine(
      canvas,
      Offset(sx, top),
      Offset(sx, baseY),
      Paint()
        ..color = guideColor
        ..strokeWidth = 1.5,
    );

    // Series lines
    final pts = <int, List<Offset>>{};
    for (int si = 0; si < series.length; si++) {
      if (!visible[si]) continue;
      pts[si] = [
        for (int i = 0; i < n; i++) Offset(xAt(i), yAt(series[si][i])),
      ];
    }

    if (n > 1) {
      pts.forEach((si, p) {
        canvas.drawPath(
          _smooth(p),
          Paint()
            ..color = colors[si]
            ..strokeWidth = _widths[si]
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      });
    }

    // Point markers (white ring); selected day is larger
    final ring = Paint()..color = const Color(0xFFFFFFFF);
    pts.forEach((si, p) {
      final dot = Paint()..color = colors[si];
      if (n <= 16) {
        for (int i = 0; i < n; i++) {
          if (i == selected) continue;
          canvas.drawCircle(p[i], 4.2, ring);
          canvas.drawCircle(p[i], 3.0, dot);
        }
      }
      canvas.drawCircle(p[selected], 6.2, ring);
      canvas.drawCircle(p[selected], 4.6, dot);
    });

    // X labels (skip any that would collide with the selected pill)
    xLabels.forEach((i, label) {
      final x = xAt(i);
      if ((x - sx).abs() < 34) return;
      final tp = _tp(label, color: xLabelColor);
      tp.paint(canvas, Offset(x - tp.width / 2, baseY + 13 - tp.height / 2));
    });

    // Selected date pill
    final pillText = _tp(
      selectedLabel,
      weight: FontWeight.w700,
      color: const Color(0xFFFFFFFF),
    );
    final pw = pillText.width + 14;
    const ph = 16.0;
    final px = (sx - pw / 2).clamp(0.0, size.width - pw);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(px, baseY + 13 - ph / 2, pw, ph),
        const Radius.circular(8),
      ),
      Paint()..color = accentColor,
    );
    pillText.paint(canvas, Offset(px + 7, baseY + 13 - pillText.height / 2));
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter old) => true;
}

class _DonutPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;
  final Color trackColor;

  _DonutPainter({
    required this.values,
    required this.colors,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 4.5 / 36; // same ratio as the HTML donut
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final total = values.fold<double>(0, (a, b) => a + b);

    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (total <= 0) return;

    double start = -math.pi / 2;
    final nonZero = values.where((v) => v > 0).length;
    final gap = nonZero > 1 ? 0.07 : 0.0;
    for (int i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = values[i] / total * math.pi * 2;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(0.02, sweep - gap),
        false,
        Paint()
          ..color = colors[i]
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.butt,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.values != values || old.colors != colors;
}
