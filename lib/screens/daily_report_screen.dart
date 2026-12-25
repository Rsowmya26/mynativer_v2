// lib/screens/daily_report_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../mixins/page_analytics_mixin.dart';
import 'Statistics/velostat_screen.dart';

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
  int _selectedTeamIndex = 0; // team shown from the dropdown
  static const int _veloStatOption = -1; // static dropdown entry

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
                : (_selectedTeamIndex == _veloStatOption
                    ? FadeTransition(
                      opacity: _fadeAnimation,
                      child: _buildBody(),
                    )
                    : RefreshIndicator(
                      color: _accent,
                      onRefresh: _loadData,
                      child: FadeTransition(
                        opacity: _fadeAnimation,
                        child: _buildBody(),
                      ),
                    )),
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
    final isVeloStat = _selectedTeamIndex == _veloStatOption;
    final selectedIndex =
        isVeloStat
            ? _veloStatOption
            : (byTeam.isEmpty
                ? 0
                : _selectedTeamIndex.clamp(0, byTeam.length - 1));

    if (byTeam.isEmpty) return const SizedBox.shrink();

    final header = Row(
      children: [
        Expanded(
          child: _buildSectionLabel(
            'Team Breakdown',
            Icons.groups_rounded,
            _teal,
          ),
        ),
        const SizedBox(width: 8),
        _buildTeamDropdown(byTeam, selectedIndex),
      ],
    );

    // VeloStat selected → show that page right here, under the dropdown
    if (isVeloStat) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: header,
          ),
          // No 'Product Summary' app bar here — just the page's cards
          const Expanded(child: VeloStatScreen(showHeader: false)),
        ],
      );
    }

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header,
          const SizedBox(height: 12),
          // Only the selected team's card is shown
          _buildTeamCard(byTeam[selectedIndex] as Map<String, dynamic>),
        ],
      ),
    );
  }

  Widget _buildTeamDropdown(List byTeam, int selectedIndex) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 165),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _border),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            value: selectedIndex,
            isDense: true,
            isExpanded: true,
            borderRadius: BorderRadius.circular(14),
            dropdownColor: _white,
            icon: const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: _inkLight,
            ),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
            items: [
              for (int i = 0; i < byTeam.length; i++)
                DropdownMenuItem<int>(
                  value: i,
                  child: Text(
                    (byTeam[i] as Map)['team_name']?.toString() ?? 'Unknown',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              // Static option, styled like the team options
              const DropdownMenuItem<int>(
                value: _veloStatOption,
                child: Text(
                  'Velon',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            onChanged: (i) {
              if (i != null) setState(() => _selectedTeamIndex = i);
            },
          ),
        ),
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
                  _buildChangeBadge(changePct),
                ],
              ),
            ),

            // ── Summary cards (hero + small cards) ─────────────────────────
            Container(height: 1, color: _border),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _buildTeamSummary(team, trajectory),
            ),
          ],
        ),
      ),
    );
  }

  /// Total revenue hero card + 6 small cards + monthly trajectory row.
  Widget _buildTeamSummary(Map team, Map trajectory) {
    final tiles = <Widget Function(double)>[
      (w) => _buildStatTile(
        width: w,
        label: 'Subscribers',
        metric: team['subscribers'] as Map? ?? {},
      ),
      (w) => _buildStatTile(
        width: w,
        label: 'App visitors',
        metric: team['app_unique_visitors'] as Map? ?? {},
      ),
      (w) => _buildStatTile(
        width: w,
        label: 'App revenue',
        metric: team['app_revenue'] as Map? ?? {},
        isCurrency: true,
      ),
      (w) => _buildStatTile(
        width: w,
        label: 'App orders',
        metric: team['app_orders_count'] as Map? ?? {},
      ),
      (w) => _buildStatTile(
        width: w,
        label: 'Stopped',
        metric: team['stopped_customers'] as Map? ?? {},
      ),
      (w) => _buildStatTile(
        width: w,
        label: 'Conversions',
        metric: team['daily_conversions'] as Map? ?? {},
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
              metric: team['total_revenue'] as Map? ?? {},
              trajectory: trajectory,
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

  // ─── Summary card widgets (same style as Sales department screen) ──────────

  Widget _buildDatePill(Map dates) {
    final yesterday = dates['yesterday']?.toString() ?? '';
    final dayBefore = dates['day_before']?.toString() ?? '';
    if (yesterday.isEmpty && dayBefore.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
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
            child: Text('vs', style: TextStyle(fontSize: 10, color: _inkLight)),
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
    );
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

  /// One half of the hero card: label, big amount, then badge + "vs previous".
  Widget _buildHeroHalf({
    required IconData icon,
    required String label,
    required double value,
    required double? previous,
    required double changePct,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: Colors.white.withOpacity(0.8)),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withOpacity(0.85),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: _rupeeText(value, size: 22, color: Colors.white),
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildChangeBadge(changePct, onDark: true),
              if (previous != null) ...[
                const SizedBox(width: 6),
                _rupeeText(
                  previous,
                  size: 10,
                  weight: FontWeight.w500,
                  color: Colors.white.withOpacity(0.7),
                  prefix: 'vs ',
                  symbolScale: 0.8,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Gradient card split into two halves: Total revenue | Monthly trajectory.
  Widget _buildHeroTile({
    required String label,
    required Map metric,
    Map? trajectory,
  }) {
    final dayBefore = metric['day_before'];
    final trajPrev = trajectory?['day_before'];

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_accent, _accentDeep],
          ),
        ),
        child: Stack(
          children: [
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
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _buildHeroHalf(
                        icon: Icons.account_balance_wallet_outlined,
                        label: label,
                        value: (metric['yesterday'] ?? 0).toDouble(),
                        previous:
                            dayBefore == null
                                ? null
                                : (dayBefore as num).toDouble(),
                        changePct: (metric['change_pct'] ?? 0).toDouble(),
                      ),
                    ),
                    if (trajectory != null) ...[
                      Container(
                        width: 1,
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        color: Colors.white.withOpacity(0.2),
                      ),
                      Expanded(
                        child: _buildHeroHalf(
                          icon: Icons.trending_up_rounded,
                          label: 'Monthly trajectory',
                          value: (trajectory['yesterday'] ?? 0).toDouble(),
                          previous:
                              trajPrev == null
                                  ? null
                                  : (trajPrev as num).toDouble(),
                          changePct: (trajectory['change_pct'] ?? 0).toDouble(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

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

  /// Indian number format without symbol: 2,64,074.02
  String _formatAmount(double val) =>
      _formatCurrency(val).replaceFirst('₹', '');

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
