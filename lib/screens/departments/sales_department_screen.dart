// lib/screens/departments/sales_department_screen.dart
import 'package:flutter/material.dart';
import '../../config/department_config.dart';
import '../../services/api_service.dart';
import '../natostat_screen.dart';
import '../daily_report_screen.dart';

class SalesDepartmentScreen extends StatefulWidget {
  final List<String> activeModules;
  final bool loading;

  const SalesDepartmentScreen({
    super.key,
    required this.activeModules,
    this.loading = false,
  });

  @override
  State<SalesDepartmentScreen> createState() => _SalesDepartmentScreenState();
}

class _SalesDepartmentScreenState extends State<SalesDepartmentScreen> {
  final ApiService _apiService = ApiService();

  bool _reportLoading = true;
  Map<String, dynamic> _reportData = {};

  // Design tokens
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _teal = Color(0xFF14B8A6);
  static const Color _tealDeep = Color(0xFF0F766E);

  // NatoStat button gradient, shared with the Total Revenue card
  static const List<Color> _natoGradient = [
    Color(0xFF3B6FFF),
    Color(0xFF6C4EFF),
  ];

  Widget _buildPage(BuildContext context, String pageId) {
    switch (pageId) {
      case 'natostat':
        return const NatoStatScreen();
      case 'reports':
        return const DailyReportScreen();
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  Future<void> _loadReport() async {
    if (!mounted) return;
    setState(() => _reportLoading = true);
    try {
      final data = await _apiService.getDailyReport();
      if (!mounted) return;
      if (data['error'] == false) {
        setState(() {
          _reportData = Map<String, dynamic>.from(data);
          _reportLoading = false;
        });
      } else {
        setState(() => _reportLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _reportLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dept = DepartmentConfig.all.firstWhere((d) => d.id == 'sales');
    final visiblePages = dept.visiblePages(widget.activeModules);

    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _ink, size: 24),
          onPressed: () => Navigator.pop(context),
          padding: EdgeInsets.zero,
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: dept.gradientColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(dept.icon, size: 18, color: _white),
            ),
            const SizedBox(width: 10),
            Text(
              dept.label,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
      ),
      body:
          widget.loading
              ? const Center(child: CircularProgressIndicator())
              : visiblePages.isEmpty
              ? const Center(
                child: Text(
                  'No pages accessible.',
                  style: TextStyle(color: Color(0xFF6B7280)),
                ),
              )
              : RefreshIndicator(
                color: _accent,
                onRefresh: _loadReport,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Dual nav buttons (NatoStat + Team Stat)
                      _buildDualNavCard(context),
                      const SizedBox(height: 12),
                      // Inline report summary
                      _buildInlineSummary(),
                    ],
                  ),
                ),
              ),
    );
  }

  // ── Dual Nav Card ─────────────────────────────────────────────────────────────

  Widget _buildDualNavCard(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildNavButton(
                context,
                label: 'NatoStat',
                icon: Icons.insert_chart_rounded,
                gradientColors: _natoGradient,
                pageId: 'natostat',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildNavButton(
                context,
                label: 'Team Stat',
                icon: Icons.groups_rounded,
                gradientColors: const [Color(0xFF14B8A6), Color(0xFF0F766E)],
                pageId: 'reports',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNavButton(
    BuildContext context, {
    required String label,
    required IconData icon,
    required List<Color> gradientColors,
    List<double>? gradientStops,
    required String pageId,
  }) {
    return GestureDetector(
      onTap:
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => _buildPage(context, pageId)),
          ),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradientColors,
            stops: gradientStops,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: gradientColors.first.withOpacity(0.3),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: _white, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _white,
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Inline Summary Section ─────────────────────────────────────────────────

  Widget _buildInlineSummary() {
    if (_reportLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: CircularProgressIndicator(color: _accent, strokeWidth: 2.5),
        ),
      );
    }
    if (_reportData.isEmpty) return const SizedBox.shrink();

    final dates = _reportData['dates'] as Map? ?? {};
    final overall = _reportData['overall'] as Map? ?? {};
    final traj = overall['trajectory'] as Map? ?? {};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionHeader(
                'Overall Summary',
                Icons.bar_chart_rounded,
                _accent,
                dates,
              ),
              const SizedBox(height: 12),
              _buildOverallCard(overall),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _buildSectionLabel(
          'Monthly Trajectory',
          Icons.trending_up_rounded,
          _purple,
        ),
        const SizedBox(height: 10),
        _buildTrajectoryCard(traj),
      ],
    );
  }

  // ── Section Headers ────────────────────────────────────────────────────────

  Widget _buildSectionHeader(
    String title,
    IconData icon,
    Color color,
    Map dates,
  ) {
    final yesterday = dates['yesterday']?.toString() ?? '';
    final dayBefore = dates['day_before']?.toString() ?? '';
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 16),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
        ),
        if (yesterday.isNotEmpty || dayBefore.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatDate(yesterday),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'vs',
                    style: TextStyle(fontSize: 10, color: _inkLight),
                  ),
                ),
                Text(
                  _formatDate(dayBefore),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSectionLabel(String title, IconData icon, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 16),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
      ],
    );
  }

  // ── Overall Card ───────────────────────────────────────────────────────────

  Widget _buildOverallCard(Map overall) {
    final tiles = <Widget Function(double)>[
      (w) => _buildStatTile(
        width: w,
        label: 'Subscribers',
        metric: overall['subscribers'] as Map? ?? {},
      ),
      (w) => _buildStatTile(
        width: w,
        label: 'App visitors',
        metric: overall['app_unique_visitors'] as Map? ?? {},
      ),
      (w) => _buildStatTile(
        width: w,
        label: 'App revenue',
        metric: overall['app_revenue'] as Map? ?? {},
        isCurrency: true,
      ),
      (w) => _buildStatTile(
        width: w,
        label: 'App orders',
        metric: overall['app_orders_count'] as Map? ?? {},
      ),
      (w) => _buildStatTile(
        width: w,
        label: 'Stopped',
        metric: overall['stopped_customers'] as Map? ?? {},
      ),
      (w) => _buildStatTile(
        width: w,
        label: 'Conversions',
        metric: overall['daily_conversions'] as Map? ?? {},
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        const cols = 3;
        final third = (constraints.maxWidth - gap * (cols - 1)) / cols;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeroTile(
              label: 'Total revenue',
              metric: overall['total_revenue'] as Map? ?? {},
            ),
            const SizedBox(height: gap),
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [for (final t in tiles) t(third)],
            ),
          ],
        );
      },
    );
  }

  // ── Change badge (pill with arrow) ─────────────────────────────────────────

  Widget _buildChangeBadge(double changePct, {bool onDark = false}) {
    final isZero = changePct == 0;
    final isUp = changePct > 0;

    final Color fg;
    final Color bg;
    if (isZero) {
      fg = onDark ? Colors.white : _inkLight;
      bg = onDark ? Colors.white.withOpacity(0.16) : _surface;
    } else if (isUp) {
      fg = onDark ? const Color(0xFF6EE7B7) : _success;
      bg = onDark ? Colors.white.withOpacity(0.16) : _success.withOpacity(0.12);
    } else {
      fg = onDark ? const Color(0xFFFCA5A5) : _danger;
      bg = onDark ? Colors.white.withOpacity(0.16) : _danger.withOpacity(0.10);
    }
    final icon =
        isZero
            ? Icons.remove_rounded
            : (isUp ? Icons.north_east_rounded : Icons.south_east_rounded);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: fg),
          const SizedBox(width: 2),
          Text(
            '${changePct.abs().toStringAsFixed(0)}%',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  // ── Hero card (Total Revenue, dark gradient) ───────────────────────────────

  Widget _buildHeroTile({required String label, required Map metric}) {
    final yesterday = (metric['yesterday'] ?? 0).toDouble();
    final dayBefore = metric['day_before'];
    final changePct = (metric['change_pct'] ?? 0).toDouble();

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: _natoGradient,
          ),
        ),
        child: Stack(
          children: [
            // decorative ring
            Positioned(
              right: -40,
              bottom: -70,
              child: Container(
                width: 170,
                height: 170,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withOpacity(0.07),
                    width: 18,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 15,
                        color: Colors.white.withOpacity(0.8),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withOpacity(0.85),
                          ),
                        ),
                      ),
                      _buildChangeBadge(changePct, onDark: true),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: _rupeeText(
                            yesterday,
                            size: 34,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (dayBefore != null) ...[
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: _rupeeText(
                            (dayBefore as num).toDouble(),
                            size: 11,
                            weight: FontWeight.w500,
                            color: Colors.white.withOpacity(0.7),
                            prefix: 'vs ',
                            symbolScale: 0.8,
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
    );
  }

  // ── Small stat tile (white, bordered) ──────────────────────────────────────

  Widget _buildStatTile({
    required double width,
    required String label,
    required Map metric,
    bool isCurrency = false,
  }) {
    final yesterday = (metric['yesterday'] ?? 0).toDouble();
    final dayBefore = metric['day_before'];
    final changePct = (metric['change_pct'] ?? 0).toDouble();

    String fmt(double v) =>
        v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

    Widget valueText(double v) =>
        isCurrency
            ? _rupeeText(v, size: 19, color: _ink)
            : Text(
              fmt(v),
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            );

    Widget prevText(double v) =>
        isCurrency
            ? _rupeeText(
              v,
              size: 9.5,
              weight: FontWeight.w400,
              color: _inkLight,
              prefix: 'vs ',
              symbolScale: 0.8,
            )
            : Text(
              'vs ${fmt(v)}',
              style: const TextStyle(fontSize: 9.5, color: _inkLight),
            );

    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: _inkLight,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              _buildChangeBadge(changePct),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                valueText(yesterday),
                if (dayBefore != null) ...[
                  const SizedBox(width: 4),
                  prevText((dayBefore as num).toDouble()),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Trajectory Card ────────────────────────────────────────────────────────

  Widget _buildTrajectoryCard(Map trajectory) {
    final yesterday = (trajectory['yesterday'] ?? 0).toDouble();
    final dayBefore = (trajectory['day_before'] ?? 0).toDouble();
    final changePct = (trajectory['change_pct'] ?? 0).toDouble();
    final isPositive = changePct >= 0;
    final changeColor = isPositive ? _success : _danger;
    final changeIcon =
        isPositive ? Icons.trending_up_rounded : Icons.trending_down_rounded;

    return _card(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildTrajectoryValue(
                  label: 'Yesterday',
                  value: yesterday,
                  accent: _purple,
                ),
              ),
              Container(width: 1, height: 48, color: _border),
              Expanded(
                child: _buildTrajectoryValue(
                  label: 'Day Before',
                  value: dayBefore,
                  accent: _inkLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: changeColor.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(changeIcon, color: changeColor, size: 18),
                const SizedBox(width: 6),
                Text(
                  '${isPositive ? '+' : ''}${changePct.toStringAsFixed(0)}% from day before',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: changeColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Projected monthly revenue based on daily run-rate',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: _inkLight),
          ),
        ],
      ),
    );
  }

  Widget _buildTrajectoryValue({
    required String label,
    required double value,
    required Color accent,
  }) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: _inkLight)),
        const SizedBox(height: 4),
        _rupeeText(value, size: 15, color: accent),
      ],
    );
  }

  // ── Reusable Widgets ───────────────────────────────────────────────────────

  Widget _card({required Widget child, EdgeInsetsGeometry? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  String _formatDate(String dateStr) {
    if (dateStr.isEmpty) return '';
    try {
      final parts = dateStr.split('-');
      if (parts.length == 3) {
        const months = [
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
        final m = int.tryParse(parts[1]) ?? 0;
        return '${parts[2]} ${months[m]}';
      }
    } catch (_) {}
    return dateStr;
  }

  /// Rupee amount with a smaller ₹ symbol and a space before the value.
  Widget _rupeeText(
    double val, {
    required double size,
    FontWeight weight = FontWeight.w800,
    Color color = _ink,
    String prefix = '',
    double symbolScale = 0.6,
  }) {
    return Text.rich(
      TextSpan(
        children: [
          if (prefix.isNotEmpty) TextSpan(text: prefix),
          TextSpan(
            text: '₹',
            style: TextStyle(
              fontSize: size * symbolScale,
              fontWeight: FontWeight.w600,
            ),
          ),
          TextSpan(text: ' ${_formatAmount(val)}'),
        ],
      ),
      style: TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.1,
      ),
    );
  }

  String _formatAmount(double val) {
    final decimalStr = val.toStringAsFixed(2);
    final parts = decimalStr.split('.');
    String intPart = parts[0];
    final decPart = parts[1];
    if (intPart.length > 3) {
      final last3 = intPart.substring(intPart.length - 3);
      String rest = intPart.substring(0, intPart.length - 3);
      final buffer = StringBuffer();
      for (int i = 0; i < rest.length; i++) {
        if (i > 0 && (rest.length - i) % 2 == 0) buffer.write(',');
        buffer.write(rest[i]);
      }
      intPart = '${buffer.toString()},$last3';
    }
    return '$intPart.$decPart';
  }
}
