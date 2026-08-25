// lib/screens/daily_report_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../mixins/page_analytics_mixin.dart';

class DailyReportScreen extends StatefulWidget {
  const DailyReportScreen({super.key});

  @override
  State<DailyReportScreen> createState() => _DailyReportScreenState();
}

class _DailyReportScreenState extends State<DailyReportScreen>
    with TickerProviderStateMixin, PageAnalyticsMixin {
  // ✅ ADD PageAnalyticsMixin

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Sales';

  @override
  String getAnalyticsPageName() => 'DailyReports';
  final ApiService _apiService = ApiService();

  bool _isLoading = true;
  String _errorMessage = '';
  Map<String, dynamic> _reportData = {};

  // Animation
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  // ── Design tokens (identical to home_screen / sales_details_screen) ─────────
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _accentDeep = Color(0xFF6C4EFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _successDeep = Color(0xFF059669);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _warningDeep = Color(0xFFD97706);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _dangerDeep = Color(0xFFDC2626);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _purpleDeep = Color(0xFF6D28D9);
  static const Color _teal = Color(0xFF14B8A6);
  static const Color _tealDeep = Color(0xFF0F766E);

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _loadData();
  }

  @override
  void dispose() {
    _fadeController.stop();
    _fadeController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });
    try {
      final response = await _apiService.getDailyReport();
      if (!mounted) return;
      // callApi() returns the raw decoded JSON directly (see api_service.dart line 191: return data)
      // For get_daily_report, the server sends error/dates/overall/by_team at the TOP level.
      // There is NO 'content' wrapper — so we read response itself.
      final data = response;
      if (data['error'] == false) {
        setState(() {
          _reportData = Map<String, dynamic>.from(data);
          _isLoading = false;
        });
        if (mounted) _fadeController.forward(from: 0);
      } else {
        throw Exception(data['message'] ?? 'Failed to load report');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
      debugPrint('❌ DailyReport error: $e');
    }
  }

  // ─── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: _surface,
        appBar: _buildAppBar(),
        body:
            _isLoading
                ? _buildLoader()
                : _errorMessage.isNotEmpty
                ? _buildError()
                : RefreshIndicator(
                  color: _accent,
                  onRefresh: _loadData,
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: _buildBody(),
                  ),
                ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: const Text(
        'Team Stat Data Analysis',
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
      ),
      backgroundColor: _white,
      foregroundColor: _ink,
      elevation: 0,
      centerTitle: false,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _border),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _loadData,
          tooltip: 'Refresh',
        ),
      ],
    );
  }

  Widget _buildGeneratedAtBadge() {
    final generatedAt = _reportData['generated_at']?.toString() ?? '';
    if (generatedAt.isEmpty) return const SizedBox.shrink();
    final time =
        generatedAt.split(' ').length > 1
            ? generatedAt.split(' ')[1].substring(0, 5)
            : generatedAt;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: _accentSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.schedule_rounded, size: 12, color: _accent),
          const SizedBox(width: 4),
          Text(
            time,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoader() {
    return const Center(
      child: CircularProgressIndicator(color: _accent, strokeWidth: 2.5),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: _danger,
                size: 34,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Failed to load report',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _inkLight),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Try Again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: _white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTeamSummaryRow(List byTeam) {
    // Build rows of 2
    final List<Widget> rows = [];
    for (int i = 0; i < byTeam.length; i += 2) {
      final items = byTeam.sublist(
        i,
        i + 2 > byTeam.length ? byTeam.length : i + 2,
      );
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + 2 < byTeam.length ? 10 : 0),
          child: Row(
            children:
                items.map<Widget>((t) {
                  final team = t as Map<String, dynamic>;
                  final teamName = team['team_name']?.toString() ?? 'Unknown';
                  final teamId = team['team_id']?.toString() ?? '';
                  final trajectory = team['trajectory'] as Map? ?? {};
                  final changePct = (trajectory['change_pct'] ?? 0).toDouble();
                  final isPositive = changePct >= 0;
                  final gradient = _teamGradient(teamId);
                  final pctText =
                      '${isPositive ? '+' : ''}${changePct.toStringAsFixed(0)}%';

                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: items.last == t ? 0 : 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: gradient,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: gradient[0].withOpacity(0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              teamName,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white70,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              pctText,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: _white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _buildBody() {
    final byTeam = (_reportData['by_team'] as List?) ?? [];

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (byTeam.isNotEmpty) ...[
            // ── Team Breakdown ────────────────────────────────────────────
            _buildSectionLabel('Team Breakdown', Icons.groups_rounded, _teal),
            const SizedBox(height: 12),
            ...byTeam.map(
              (team) => _buildTeamCard(team as Map<String, dynamic>),
            ),
          ],
        ],
      ),
    );
  }

  // ─── Date Subtitle ─────────────────────────────────────────────────────────

  Widget _buildDateSubtitle(Map dates) {
    final yesterday = dates['yesterday']?.toString() ?? '';
    final dayBefore = dates['day_before']?.toString() ?? '';
    if (yesterday.isEmpty && dayBefore.isEmpty) return const SizedBox.shrink();

    return Row(
      children: [
        const SizedBox(width: 2),
        Text(
          _formatDate(yesterday),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _ink,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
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
    );
  }

  // ─── Overall Card ──────────────────────────────────────────────────────────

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

  // ─── Trajectory Card ───────────────────────────────────────────────────────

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
          Text(
            'Projected monthly revenue based on daily run-rate',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: _inkLight),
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

  // ─── Team Card ─────────────────────────────────────────────────────────────

  Widget _buildTeamCard(Map<String, dynamic> team) {
    final teamId = team['team_id']?.toString() ?? '';
    final teamName = team['team_name']?.toString() ?? 'Unknown';

    final trajectory = team['trajectory'] as Map? ?? {};
    final changePct = (trajectory['change_pct'] ?? 0).toDouble();
    final isPositive = changePct >= 0;
    final changeColor = isPositive ? _success : _danger;

    final subscribers = (team['subscribers'] as Map?)?['yesterday'] ?? 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _card(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            // ── Header row ─────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(
                children: [
                  // Team avatar
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: _teamGradient(teamId),
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        teamName.isNotEmpty ? teamName[0].toUpperCase() : '?',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          teamName,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$subscribers subscribers',
                          style: const TextStyle(
                            fontSize: 12,
                            color: _inkLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Trajectory badge
                  _buildBadge(
                    '${isPositive ? '+' : ''}${changePct.toStringAsFixed(0)}%',
                    changeColor,
                  ),
                ],
              ),
            ),

            // ── Always-visible content ─────────────────────────────────────
            Container(height: 1, color: _border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                children: [
                  _buildMetricRow(
                    icon: Icons.people_alt_rounded,
                    iconColor: _accent,
                    label: 'Subscribers',
                    metric: team['subscribers'] as Map? ?? {},
                    isCount: true,
                  ),
                  _buildDivider(),
                  _buildMetricRow(
                    icon: Icons.visibility_rounded,
                    iconColor: _teal,
                    label: 'App Unique Visitors',
                    metric: team['app_unique_visitors'] as Map? ?? {},
                    isCount: true,
                  ),
                  _buildDivider(),
                  _buildMetricRow(
                    icon: Icons.currency_rupee_rounded,
                    iconColor: _success,
                    label: 'App Revenue',
                    metric: team['app_revenue'] as Map? ?? {},
                    isCurrency: true,
                  ),
                  _buildDivider(),
                  _buildMetricRow(
                    icon: Icons.shopping_bag_rounded,
                    iconColor: _purple,
                    label: 'App Orders',
                    metric: team['app_orders_count'] as Map? ?? {},
                    isCount: true,
                  ),
                  _buildDivider(),
                  _buildMetricRow(
                    icon: Icons.person_off_rounded,
                    iconColor: _danger,
                    label: 'Stopped Customers',
                    metric: team['stopped_customers'] as Map? ?? {},
                    isCount: true,
                  ),
                  _buildDivider(),
                  _buildMetricRow(
                    icon: Icons.account_balance_wallet_rounded,
                    iconColor: _warning,
                    label: 'Total Revenue',
                    metric: team['total_revenue'] as Map? ?? {},
                    isCurrency: true,
                  ),
                  _buildDivider(),
                  _buildMetricRow(
                    icon: Icons.swap_horiz_rounded,
                    iconColor: _tealDeep,
                    label: 'Daily Conversions',
                    metric: team['daily_conversions'] as Map? ?? {},
                    isCount: true,
                  ),
                  _buildDivider(),
                  // Trajectory row for team
                  _buildTeamTrajectoryRow(trajectory),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTeamTrajectoryRow(Map trajectory) {
    final yesterday = (trajectory['yesterday'] ?? 0).toDouble();
    final changePct = (trajectory['change_pct'] ?? 0).toDouble();
    final isPositive = changePct >= 0;
    final changeColor = isPositive ? _success : _danger;

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _purple.withOpacity(0.1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.trending_up_rounded,
              color: _purple,
              size: 16,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Monthly Trajectory',
                  style: TextStyle(fontSize: 13, color: _inkLight),
                ),
                Text(
                  _formatCurrency(yesterday),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),
          _buildChangePill(changePct, changeColor),
        ],
      ),
    );
  }

  // ─── Metric Row ────────────────────────────────────────────────────────────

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

    String valueStr;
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

  // ─── Reusable Widgets ──────────────────────────────────────────────────────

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

  Widget _buildSectionLabelWithDate(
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

  Widget _buildBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildDivider() {
    return Container(height: 1, color: _border);
  }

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

  // ─── Helpers ───────────────────────────────────────────────────────────────

  List<Color> _teamGradient(String teamId) {
    // All team summary cards use the same mild blue colour
    return [const Color(0xFF5B8DEF), const Color(0xFF3B6FFF)];
  }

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

  /// Indian number format: ₹2,64,074.02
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
