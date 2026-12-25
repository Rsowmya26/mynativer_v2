// lib/screens/departments/sales_department_screen.dart
import 'package:flutter/material.dart';
import '../../config/department_config.dart';
import '../../services/api_service.dart';
import '../natostat_screen.dart';
import '../Statistics/velostat_screen.dart';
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

  Widget _buildPage(BuildContext context, String pageId) {
    switch (pageId) {
      case 'natostat':
        return const NatoStatScreen();
      case 'velostat':
        return const VeloStatScreen();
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
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Dual nav buttons (NatoStat + Team Stat)
                      _buildDualNavCard(context),
                      const SizedBox(height: 20),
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
                gradientColors: const [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
                pageId: 'natostat',
              ),
            ),
            const SizedBox(width: 10),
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
        // VeloStat — only for users with the 'velostat_crista' module tag
        if (widget.activeModules.contains('velostat_crista')) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: _buildNavButton(
              context,
              label: 'VeloStat',
              icon: Icons.insights_rounded,
              gradientColors: const [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
              pageId: 'velostat',
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildNavButton(
    BuildContext context, {
    required String label,
    required IconData icon,
    required List<Color> gradientColors,
    required String pageId,
  }) {
    return GestureDetector(
      onTap:
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => _buildPage(context, pageId)),
          ),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradientColors,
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
        _buildSectionHeader(
          'Overall Summary',
          Icons.bar_chart_rounded,
          _accent,
          dates,
        ),
        const SizedBox(height: 10),
        _buildOverallCard(overall),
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
        const Spacer(),
        if (yesterday.isNotEmpty || dayBefore.isNotEmpty)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _formatDate(yesterday),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Text(
                  'vs',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: _inkLighter,
                  ),
                ),
              ),
              Text(
                _formatDate(dayBefore),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _inkLight,
                ),
              ),
            ],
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
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildMetricRow(
            icon: Icons.people_alt_rounded,
            iconColor: _accent,
            label: 'Subscribers',
            metric: overall['subscribers'] as Map? ?? {},
            isCount: true,
          ),
          _buildDivider(),
          _buildMetricRow(
            icon: Icons.visibility_rounded,
            iconColor: _teal,
            label: 'App Unique Visitors',
            metric: overall['app_unique_visitors'] as Map? ?? {},
            isCount: true,
          ),
          _buildDivider(),
          _buildMetricRow(
            icon: Icons.currency_rupee_rounded,
            iconColor: _success,
            label: 'App Revenue',
            metric: overall['app_revenue'] as Map? ?? {},
            isCurrency: true,
          ),
          _buildDivider(),
          _buildMetricRow(
            icon: Icons.shopping_bag_rounded,
            iconColor: _purple,
            label: 'App Orders',
            metric: overall['app_orders_count'] as Map? ?? {},
            isCount: true,
          ),
          _buildDivider(),
          _buildMetricRow(
            icon: Icons.person_off_rounded,
            iconColor: _danger,
            label: 'Stopped Customers',
            metric: overall['stopped_customers'] as Map? ?? {},
            isCount: true,
          ),
          _buildDivider(),
          _buildMetricRow(
            icon: Icons.account_balance_wallet_rounded,
            iconColor: _warning,
            label: 'Total Revenue',
            metric: overall['total_revenue'] as Map? ?? {},
            isCurrency: true,
          ),
          _buildDivider(),
          _buildMetricRow(
            icon: Icons.swap_horiz_rounded,
            iconColor: _tealDeep,
            label: 'Daily Conversions',
            metric: overall['daily_conversions'] as Map? ?? {},
            isCount: true,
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
                  value: _formatCurrency(yesterday),
                  accent: _purple,
                ),
              ),
              Container(width: 1, height: 48, color: _border),
              Expanded(
                child: _buildTrajectoryValue(
                  label: 'Day Before',
                  value: _formatCurrency(dayBefore),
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
    required String value,
    required Color accent,
  }) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: _inkLight)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: accent,
          ),
        ),
      ],
    );
  }

  // ── Metric Row ─────────────────────────────────────────────────────────────

  Widget _buildMetricRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required Map metric,
    bool isCount = false,
    bool isCurrency = false,
  }) {
    final yesterday = (metric['yesterday'] ?? 0).toDouble();
    final changePct = (metric['change_pct'] ?? 0).toDouble();
    final isPositive = changePct >= 0;
    final changeColor =
        changePct == 0 ? _inkLight : (isPositive ? _success : _danger);

    final String valueStr;
    if (isCurrency) {
      valueStr = _formatCurrency(yesterday);
    } else {
      valueStr =
          yesterday == yesterday.truncateToDouble()
              ? yesterday.toInt().toString()
              : yesterday.toStringAsFixed(1);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: iconColor, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
          ),
          Text(
            valueStr,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(width: 10),
          _buildChangePill(changePct, changeColor),
        ],
      ),
    );
  }

  // ── Reusable Widgets ───────────────────────────────────────────────────────

  Widget _buildChangePill(double changePct, Color color) {
    final isZero = changePct == 0;
    final prefix = changePct > 0 ? '+' : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        isZero ? '—' : '$prefix${changePct.toStringAsFixed(0)}%',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildDivider() => Container(height: 1, color: _border);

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

  String _formatCurrency(double val) {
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
    return '₹$intPart.$decPart';
  }
}