// lib/screens/sales_details_screen.dart
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../models/customer_model.dart';

class SalesDetailsScreen extends StatefulWidget {
  final Customer customer;

  const SalesDetailsScreen({super.key, required this.customer});

  @override
  State<SalesDetailsScreen> createState() => _SalesDetailsScreenState();
}

class _SalesDetailsScreenState extends State<SalesDetailsScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();

  bool _isLoading = true;
  String _errorMessage = '';
  Map<String, dynamic> _data = {};

  // ── Design tokens (identical to customers_screen) ─────────────────────────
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
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _teal = Color(0xFF14B8A6);

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    // Guard: do not call API with empty userId
    if (widget.customer.userId.isEmpty) {
      setState(() {
        _errorMessage = 'Invalid customer ID';
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final data = await _apiService.getSalesDetails(widget.customer.userId);
      setState(() {
        _data = data;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
      debugPrint('Error loading sales details: $e');
    }
  }

  // ─── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        title: Text(
          widget.customer.username,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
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
      ),
      body:
          _isLoading
              ? const Center(child: CircularProgressIndicator(color: _accent))
              : _errorMessage.isNotEmpty
              ? _buildError()
              : _data.isEmpty
              ? _buildEmpty()
              : RefreshIndicator(
                color: _accent,
                onRefresh: _loadData,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  child: Column(
                    children: [
                      _buildCustomerHeader(),
                      const SizedBox(height: 12),
                      _buildSummaryCards(),
                      const SizedBox(height: 12),
                      _buildTodayOrders(),
                      const SizedBox(height: 12),
                      _buildSubscriptionDetails(),
                      const SizedBox(height: 12),
                      _buildPackageDetails(),
                      const SizedBox(height: 12),
                      _buildTopSuggestions(),
                      const SizedBox(height: 12),
                      _buildCategoryBreakdown(),
                      const SizedBox(height: 12),
                      _buildProductInsights(),
                      const SizedBox(height: 12),
                      _buildRecentTransactions(),
                    ],
                  ),
                ),
              ),
    );
  }

  // ─── Error / Empty ─────────────────────────────────────────────────────────

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _danger.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: _danger,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _inkLight, fontSize: 14),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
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

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _accentSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.bar_chart_rounded,
              color: _accent,
              size: 40,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No sales data available',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: _ink,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'This customer has no recorded transactions yet',
            style: TextStyle(fontSize: 13, color: _inkLight),
          ),
        ],
      ),
    );
  }

  // ─── Customer Header Card ──────────────────────────────────────────────────

  Widget _buildCustomerHeader() {
    final c = widget.customer;

    return _card(
      child: Column(
        children: [
          // Avatar + name row
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, _accentDeep],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text(
                    c.username.isNotEmpty ? c.username[0].toUpperCase() : '?',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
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
                      c.username,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      c.userId,
                      style: const TextStyle(
                        fontSize: 12,
                        color: _inkLight,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              // Active badge
              _buildBadge(
                c.isActive ? 'Active' : 'Inactive',
                c.isActive ? _success : _danger,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(color: _border, height: 1),
          const SizedBox(height: 12),

          // Info grid
          Row(
            children: [
              Expanded(
                child: _infoChip(
                  icon: Icons.phone_rounded,
                  label: 'Mobile',
                  value: c.mobileNumber,
                  color: _teal,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _infoChip(
                  icon: Icons.location_on_rounded,
                  label: 'Cluster',
                  value:
                      (c.clusterName != null && c.clusterName!.isNotEmpty)
                          ? c.clusterName!
                          : '-',
                  color: _teal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _infoChip(
                  icon: Icons.currency_rupee_rounded,
                  label: 'Balance',
                  value: '₹${c.closingBalance.toStringAsFixed(2)}',
                  color: c.closingBalance < 0 ? _danger : _success,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _infoChip(
                  icon: Icons.workspace_premium_rounded,
                  label: 'Group',
                  value: _groupLabel(c.customerGroup),
                  color: _groupColor(c.customerGroup),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _infoChip(
                  icon: Icons.trending_up_rounded,
                  label: 'Last Month',
                  value: '₹${c.lastMonthSales.toStringAsFixed(0)}',
                  color: _success,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _infoChip(
                  icon: Icons.speed_rounded,
                  label: 'Daily Usage',
                  value: '₹${c.dailyUsage.toStringAsFixed(0)}',
                  color: _purple,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Summary Cards ─────────────────────────────────────────────────────────

  Widget _buildSummaryCards() {
    final currentMonth = _data['overall_totals']?['current_month'] ?? {};
    final lastMonth = _data['overall_totals']?['last_month'] ?? {};
    final currentLabel =
        _data['date_ranges']?['current_month']?['label'] ?? 'Current Month';
    final lastLabel =
        _data['date_ranges']?['last_month']?['label'] ?? 'Last Month';

    return Row(
      children: [
        Expanded(
          child: _summaryCard(
            label: currentLabel,
            amount: _toD(currentMonth['total_value']),
            orders: currentMonth['transaction_count'] ?? 0,
            fulfillment: currentMonth['fulfillment_rate'] ?? 0,
            amountColor: _accent,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _summaryCard(
            label: lastLabel,
            amount: _toD(lastMonth['total_value']),
            orders: lastMonth['transaction_count'] ?? 0,
            fulfillment: lastMonth['fulfillment_rate'] ?? 0,
            amountColor: _success,
          ),
        ),
      ],
    );
  }

  Widget _summaryCard({
    required String label,
    required double amount,
    required dynamic orders,
    required dynamic fulfillment,
    required Color amountColor,
  }) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _inkLight,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '₹${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: amountColor,
            ),
          ),
          const SizedBox(height: 6),
          _statRow(Icons.receipt_long_rounded, '$orders orders', _inkLight),
          const SizedBox(height: 3),
          _statRow(
            Icons.check_circle_outline_rounded,
            '$fulfillment% fulfilled',
            _success,
          ),
        ],
      ),
    );
  }

  Widget _statRow(IconData icon, String text, Color color) {
    return Row(
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 12,
            color: color,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  // ─── Top Suggestions ───────────────────────────────────────────────────────

  Widget _buildTopSuggestions() {
    final suggestionsRaw = _data['suggestions'];
    final suggestions =
        suggestionsRaw is Map
            ? Map<String, dynamic>.from(suggestionsRaw)
            : null;
    if (suggestions == null) return const SizedBox.shrink();

    final topProducts =
        (suggestions['top_products'] is List
                ? suggestions['top_products'] as List
                : [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    if (topProducts.isEmpty) return const SizedBox.shrink();

    // Split by priority tier
    final urgent =
        topProducts.where((p) {
          final gapRaw = p['qty_gap'];
          final gap = gapRaw is Map ? Map<String, dynamic>.from(gapRaw) : null;
          final momRaw = p['mom_trend'];
          final curQty = _toD(p['current_month']?['qty']);
          final lastQty =
              gap?['last_month_qty'] != null
                  ? _toD(gap!['last_month_qty'])
                  : 0.0;
          // Urgent: bought last month, zero this month (re-engagement)
          return lastQty > 0 && curQty == 0;
        }).toList();

    final growing =
        topProducts.where((p) {
          final momRaw2 = p['mom_trend'];
          final mom =
              momRaw2 is Map ? momRaw2['direction']?.toString() ?? '' : '';
          return mom == 'up';
        }).toList();

    final gapProducts =
        topProducts.where((p) {
          final gapRaw2 = p['qty_gap'];
          final gap =
              gapRaw2 is Map ? Map<String, dynamic>.from(gapRaw2) : null;
          final curQty = _toD(p['current_month']?['qty']);
          final remainQty = _toD(gap?['remaining_qty']);
          return curQty > 0 && remainQty > 0;
        }).toList();

    return _card(
      padding: const EdgeInsets.all(0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _purple.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: _purple,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Product Suggestions',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      Text(
                        'Ranked by score · push these products',
                        style: TextStyle(fontSize: 11, color: _inkLight),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _purple.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${topProducts.length} products',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _purple,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Divider(color: _border, height: 1),
          const SizedBox(height: 10),

          // ── Re-engagement (urgent) ──────────────────────────────────────────
          if (urgent.isNotEmpty) ...[
            _suggestionSectionLabel(
              'RE-ENGAGE — Not ordered this month',
              Icons.person_search_rounded,
              _danger,
            ),
            const SizedBox(height: 8),
            ...urgent.map(_buildSuggestionTile),
            const SizedBox(height: 10),
          ],

          // ── Qty gap ─────────────────────────────────────────────────────────
          if (gapProducts.isNotEmpty) ...[
            _suggestionSectionLabel(
              'QTY GAP — Push remaining units',
              Icons.moving_rounded,
              _warning,
            ),
            const SizedBox(height: 8),
            ...gapProducts.map(_buildSuggestionTile),
            const SizedBox(height: 10),
          ],

          // ── Growing demand ──────────────────────────────────────────────────
          if (growing.isNotEmpty) ...[
            _suggestionSectionLabel(
              'GROWING — Upsell & offer more',
              Icons.trending_up_rounded,
              _success,
            ),
            const SizedBox(height: 8),
            ...growing.map(_buildSuggestionTile),
          ],

          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _suggestionSectionLabel(String label, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Divider(color: color.withOpacity(0.25), height: 1)),
        ],
      ),
    );
  }

  Widget _buildSuggestionTile(Map<String, dynamic> p) {
    final productName = p['product_name']?.toString() ?? '-';
    final score = _toD(p['score']);
    final reason = p['reason']?.toString() ?? '';
    final occurrences = p['total_occurrences'] as int? ?? 0;
    final gapRaw3 = p['qty_gap'];
    final gap = gapRaw3 is Map ? Map<String, dynamic>.from(gapRaw3) : null;
    final momTrendRaw = p['mom_trend'];
    final momTrend =
        momTrendRaw is Map ? Map<String, dynamic>.from(momTrendRaw) : null;
    final momDir = momTrend?['direction']?.toString() ?? '';
    final momPct = _toD(momTrend?['qty_change_pct']);

    final lastQty = _toD(gap?['last_month_qty']);
    final curQty = _toD(gap?['current_month_qty']);
    final remainQty = _toD(gap?['remaining_qty']);
    final remainPct = _toD(gap?['remaining_pct']);
    final unitName = gap?['unit_name']?.toString() ?? 'units';
    final gapValue = _toD(gap?['qty_gap_value']);
    final suggestPushQty = _toD(gap?['suggested_push_qty']);
    final gapLabel = gap?['label']?.toString() ?? '';

    // Color based on situation
    Color tileAccent;
    if (lastQty > 0 && curQty == 0) {
      tileAccent = _danger;
    } else if (momDir == 'up') {
      tileAccent = _success;
    } else if (remainQty > 0) {
      tileAccent = _warning;
    } else {
      tileAccent = _accent;
    }

    final hasGap =
        remainQty > 0 &&
        gapLabel != 'Full qty matched or exceeded' &&
        gapLabel != 'No data';
    final progress =
        lastQty > 0
            ? (curQty / lastQty).clamp(0.0, 1.0)
            : (curQty > 0 ? 1.0 : 0.0);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tileAccent.withOpacity(0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tileAccent.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top row: name + score badge ──────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Score circle
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: tileAccent.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  score.toInt().toString(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: tileAccent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      productName,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      reason,
                      style: const TextStyle(
                        fontSize: 11,
                        color: _inkLight,
                        height: 1.4,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // MoM badge
              if (momDir == 'up' || momDir == 'down') ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color:
                        momDir == 'up'
                            ? _success.withOpacity(0.1)
                            : _danger.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        momDir == 'up'
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 10,
                        color: momDir == 'up' ? _success : _danger,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${momPct.abs().toStringAsFixed(0)}%',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: momDir == 'up' ? _success : _danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 10),

          // ── Qty chips row ────────────────────────────────────────────────
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _qtyChip(
                label: 'Last month',
                value:
                    '${lastQty % 1 == 0 ? lastQty.toInt() : lastQty.toStringAsFixed(1)} $unitName',
                color: _inkLight,
              ),
              _qtyChip(
                label: 'This month',
                value:
                    '${curQty % 1 == 0 ? curQty.toInt() : curQty.toStringAsFixed(1)} $unitName',
                color: tileAccent,
              ),
              if (hasGap)
                _qtyChip(
                  label: 'Gap',
                  value:
                      '${remainQty % 1 == 0 ? remainQty.toInt() : remainQty.toStringAsFixed(1)} $unitName',
                  color: _danger,
                  isBold: true,
                ),
              if (hasGap && gapValue > 0)
                _qtyChip(
                  label: 'At stake',
                  value: '₹${gapValue.toStringAsFixed(0)}',
                  color: _warning,
                  isBold: true,
                ),
              if (suggestPushQty > 0)
                _qtyChip(
                  label: 'Push',
                  value:
                      '${suggestPushQty % 1 == 0 ? suggestPushQty.toInt() : suggestPushQty.toStringAsFixed(1)} $unitName',
                  color: _accent,
                  isBold: true,
                ),
              _qtyChip(
                label: 'Visits',
                value: '$occurrences in 90d',
                color: _inkLighter,
              ),
            ],
          ),

          // ── Progress bar (only when there's a gap) ───────────────────────
          if (hasGap) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${(progress * 100).toStringAsFixed(0)}% ordered',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: tileAccent,
                  ),
                ),
                Text(
                  '${remainPct.toStringAsFixed(0)}% remaining',
                  style: const TextStyle(fontSize: 10, color: _inkLight),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: tileAccent.withOpacity(0.12),
                valueColor: AlwaysStoppedAnimation<Color>(tileAccent),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _qtyChip({
    required String label,
    required String value,
    required Color color,
    bool isBold = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label  ',
              style: TextStyle(
                fontSize: 10,
                color: color.withOpacity(0.7),
                fontWeight: FontWeight.w500,
              ),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Today Deliveries ─────────────────────────────────────────────────────

  Widget _buildTodayOrders() {
    final rawDeliveries = _data['today_deliveries'];
    final todayDeliveries =
        rawDeliveries is Map ? Map<String, dynamic>.from(rawDeliveries) : null;
    if (todayDeliveries == null) return const SizedBox.shrink();

    final summary =
        todayDeliveries['summary'] is Map
            ? Map<String, dynamic>.from(todayDeliveries['summary'] as Map)
            : <String, dynamic>{};
    final items =
        (todayDeliveries['items'] is List
                ? todayDeliveries['items'] as List
                : [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

    final totalCount = summary['total'] as int? ?? 0;
    final deliveredCount = summary['delivered'] as int? ?? 0;
    final packedCount = summary['packed'] as int? ?? 0;
    final pendingCount = summary['pending'] as int? ?? 0;
    final canceledCount = summary['canceled'] as int? ?? 0;
    final totalOrderValue = _toD(summary['total_order_value']);
    final date = todayDeliveries['date']?.toString() ?? '';

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ────────────────────────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _warning.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.local_shipping_rounded,
                  size: 16,
                  color: _warning,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Today's Deliveries",
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    if (date.isNotEmpty)
                      Text(
                        date,
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                      ),
                  ],
                ),
              ),
              // ── Total order value badge ──────────────────────────────────
              if (totalOrderValue > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _accent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '₹${totalOrderValue.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // ── Summary pill row ──────────────────────────────────────────────
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _miniPill('$totalCount Total', _accent),
              if (deliveredCount > 0)
                _miniPill('$deliveredCount Delivered', _success),
              if (packedCount > 0) _miniPill('$packedCount Packed', _teal),
              if (pendingCount > 0)
                _miniPill('$pendingCount Pending', _warning),
              if (canceledCount > 0)
                _miniPill('$canceledCount Canceled', _danger),
            ],
          ),
          const SizedBox(height: 12),

          // ── Items ─────────────────────────────────────────────────────────
          if (items.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              alignment: Alignment.center,
              child: const Text(
                'No deliveries today',
                style: TextStyle(fontSize: 13, color: _inkLighter),
              ),
            )
          else
            ...items.map(_buildTodayOrderRow),
        ],
      ),
    );
  }

  Widget _buildTodayOrderRow(Map<String, dynamic> order) {
    final productName = order['product_name']?.toString() ?? '-';
    final qty = _toD(order['qty']);
    final value = _toD(order['value']);
    final categoryName = order['category_name']?.toString() ?? '';
    final status = order['delivery_status']?.toString() ?? '';
    final isDelivered =
        status.toLowerCase().contains('delivered') &&
        !status.toLowerCase().contains('waiting');
    final isPending = status.toLowerCase() == 'pending';
    final isPacked = status.toLowerCase() == 'packed';
    final isCanceled = status.toLowerCase().contains('cancel');

    Color statusColor;
    IconData statusIcon;
    String statusLabel;
    if (isDelivered) {
      statusColor = _success;
      statusIcon = Icons.check_circle_rounded;
      statusLabel = 'Delivered';
    } else if (isPacked) {
      statusColor = _teal;
      statusIcon = Icons.inventory_2_rounded;
      statusLabel = 'Packed';
    } else if (isCanceled) {
      statusColor = _danger;
      statusIcon = Icons.cancel_rounded;
      statusLabel = 'Canceled';
    } else {
      statusColor = _warning;
      statusIcon = Icons.schedule_rounded;
      statusLabel = 'Pending';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: statusColor.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Row 1: status dot + product name + badge ──────────────────────
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  productName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              // Status badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 10, color: statusColor),
                    const SizedBox(width: 3),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // ── Row 2: qty + price ────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.only(top: 5, left: 16),
            child: Row(
              children: [
                Icon(Icons.scale_rounded, size: 11, color: _inkLighter),
                const SizedBox(width: 4),
                Text(
                  'Qty: ${qty % 1 == 0 ? qty.toInt() : qty.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: _inkLight,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (value > 0) ...[
                  const SizedBox(width: 12),
                  Icon(
                    Icons.currency_rupee_rounded,
                    size: 11,
                    color: _inkLighter,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    value.toStringAsFixed(0),
                    style: const TextStyle(
                      fontSize: 12,
                      color: _inkLight,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  // ─── Subscription Details ──────────────────────────────────────────────────

  Widget _buildSubscriptionDetails() {
    final subDetails =
        _data['subscription_details'] is Map
            ? Map<String, dynamic>.from(_data['subscription_details'] as Map)
            : null;
    if (subDetails == null) return const SizedBox.shrink();

    final subscriptions =
        (subDetails['subscriptions'] is List
                ? subDetails['subscriptions'] as List
                : [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    final total = subscriptions.length;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _teal.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.repeat_rounded, size: 16, color: _teal),
              ),
              const SizedBox(width: 10),
              Text(
                'Subscriptions ($total)',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (subscriptions.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              alignment: Alignment.center,
              child: const Text(
                'No active subscriptions',
                style: TextStyle(fontSize: 13, color: _inkLighter),
              ),
            )
          else
            ...subscriptions.map(_buildSubscriptionCard),
        ],
      ),
    );
  }

  Widget _buildSubscriptionCard(Map<String, dynamic> sub) {
    final productName = sub['product_name']?.toString() ?? '-';
    final categoryName = sub['product_category_name']?.toString() ?? '';
    final qty = _toD(sub['qty']);
    final unitName = sub['unit_name']?.toString() ?? '';
    final noon = sub['noon']?.toString() ?? '';
    final interval = sub['order_interval_name']?.toString() ?? '';
    final status = sub['current_status']?.toString() ?? '';
    final statusLabel = sub['current_status_label']?.toString() ?? '';
    final reason = sub['reason']?.toString() ?? '';
    final updatedAt = sub['updated_at']?.toString() ?? '';

    Color statusColor;
    Color statusBg;
    IconData statusIcon;
    switch (status.toLowerCase()) {
      case 'active':
        statusColor = _success;
        statusBg = _success.withOpacity(0.1);
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'skip':
        statusColor = _warning;
        statusBg = _warning.withOpacity(0.1);
        statusIcon = Icons.skip_next_rounded;
        break;
      case 'pause':
        statusColor = _inkLight;
        statusBg = _surface;
        statusIcon = Icons.pause_circle_rounded;
        break;
      default:
        statusColor = _inkLighter;
        statusBg = _surface;
        statusIcon = Icons.help_outline_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      productName,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    if (categoryName.isNotEmpty)
                      Text(
                        categoryName,
                        style: const TextStyle(fontSize: 11, color: _inkLight),
                      ),
                  ],
                ),
              ),
              // Status badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 12, color: statusColor),
                    const SizedBox(width: 4),
                    Text(
                      status,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _subChip(
                Icons.scale_rounded,
                '${qty % 1 == 0 ? qty.toInt() : qty} $unitName',
              ),
              if (noon.isNotEmpty) _subChip(Icons.wb_sunny_rounded, noon),
              if (interval.isNotEmpty)
                _subChip(Icons.calendar_today_rounded, interval),
              if (reason.isNotEmpty && reason != 'null')
                _subChip(Icons.info_outline_rounded, reason),
            ],
          ),
          if (statusLabel.isNotEmpty && statusLabel != status) ...[
            const SizedBox(height: 4),
            Text(
              statusLabel,
              style: TextStyle(
                fontSize: 10,
                color: statusColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (updatedAt.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Updated: $updatedAt',
              style: const TextStyle(fontSize: 10, color: _inkLighter),
            ),
          ],
        ],
      ),
    );
  }

  Widget _subChip(IconData icon, String text) {
    if (text.isEmpty || text == 'null') return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11, color: _inkLight),
        const SizedBox(width: 3),
        Text(text, style: const TextStyle(fontSize: 11, color: _inkLight)),
      ],
    );
  }

  // ─── Package Details ───────────────────────────────────────────────────────

  Widget _buildPackageDetails() {
    final _pkgRaw = _data['package_details'];
    final pkgDetails =
        _pkgRaw is Map ? Map<String, dynamic>.from(_pkgRaw) : null;
    if (pkgDetails == null) return const SizedBox.shrink();

    final packages =
        (pkgDetails['packages'] is List ? pkgDetails['packages'] as List : [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    final total = pkgDetails['total'] as int? ?? 0;
    final activePackage = pkgDetails['active_package'];

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _purple.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.inventory_2_rounded,
                  size: 16,
                  color: _purple,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Package Details ($total)',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ),
              if (activePackage != null) _miniPill('Active', _success),
            ],
          ),
          const SizedBox(height: 12),
          if (packages.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              alignment: Alignment.center,
              child: const Text(
                'No packages enrolled',
                style: TextStyle(fontSize: 13, color: _inkLighter),
              ),
            )
          else
            ...packages.map((pkg) {
              final name =
                  pkg['package_name']?.toString() ??
                  pkg['name']?.toString() ??
                  '-';
              final status = pkg['status']?.toString() ?? '';
              final isActive = status.toLowerCase() == 'active';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isActive ? _purple.withOpacity(0.3) : _border,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _purple.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.inventory_2_rounded,
                        size: 16,
                        color: _purple,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _ink,
                        ),
                      ),
                    ),
                    if (status.isNotEmpty)
                      _miniPill(status, isActive ? _success : _inkLight),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ─── Category Breakdown ────────────────────────────────────────────────────

  Widget _buildCategoryBreakdown() {
    final currentCategories =
        (_data['category_totals']?['current_month'] is List
            ? _data['category_totals']!['current_month'] as List
            : []);
    final lastCategories =
        (_data['category_totals']?['last_month'] is List
            ? _data['category_totals']!['last_month'] as List
            : []);

    return _card(
      padding: EdgeInsets.zero,
      child: DefaultTabController(
        length: 2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: _accentSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.category_rounded,
                      color: _accent,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Category Breakdown',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TabBar(
              indicatorColor: _accent,
              labelColor: _accent,
              unselectedLabelColor: _inkLight,
              labelStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              tabs: const [Tab(text: 'Current Month'), Tab(text: 'Last Month')],
            ),
            SizedBox(
              height: 280,
              child: TabBarView(
                children: [
                  _buildCategoryTable(currentCategories),
                  _buildCategoryTable(lastCategories),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryTable(List<dynamic> categories) {
    if (categories.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_rounded, color: _inkLighter, size: 32),
            const SizedBox(height: 8),
            const Text(
              'No data available',
              style: TextStyle(color: _inkLight, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(_surface),
          headingTextStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _inkLight,
          ),
          dataTextStyle: const TextStyle(fontSize: 12, color: _ink),
          columnSpacing: 20,
          columns: const [
            DataColumn(label: Text('Category')),
            DataColumn(label: Text('Qty'), numeric: true),
            DataColumn(label: Text('Value'), numeric: true),
            DataColumn(label: Text('Orders'), numeric: true),
            DataColumn(label: Text('Fulfil%'), numeric: true),
          ],
          rows:
              categories
                  .map(
                    (cat) => DataRow(
                      cells: [
                        DataCell(Text(cat['category_name'] ?? '-')),
                        DataCell(
                          Text('${(cat['total_qty'] ?? 0).toStringAsFixed(1)}'),
                        ),
                        DataCell(
                          Text(
                            '₹${(cat['total_value'] ?? 0).toStringAsFixed(0)}',
                          ),
                        ),
                        DataCell(Text('${cat['transaction_count'] ?? 0}')),
                        DataCell(Text('${cat['fulfillment_rate'] ?? 0}%')),
                      ],
                    ),
                  )
                  .toList(),
        ),
      ),
    );
  }

  // ─── Product Insights ──────────────────────────────────────────────────────

  Widget _buildProductInsights() {
    final products =
        (_data['product_insights']?['products'] is List
            ? _data['product_insights']!['products'] as List
            : []);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _purple.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  color: _purple,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Product Insights',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _border),
                ),
                child: const Text(
                  'Last 90 Days',
                  style: TextStyle(fontSize: 10, color: _inkLight),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (products.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      color: _inkLighter,
                      size: 32,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'No product insights',
                      style: TextStyle(color: _inkLight, fontSize: 13),
                    ),
                  ],
                ),
              ),
            )
          else
            ...products.take(5).map((product) => _buildProductTile(product)),
        ],
      ),
    );
  }

  Widget _buildProductTile(Map<String, dynamic> product) {
    final name = product['product_name'] ?? '-';
    final orders = product['total_occurrences'] ?? 0;
    final value = _toD(product['total_value']);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _purple.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.shopping_bag_outlined,
              color: _purple,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  '$orders orders',
                  style: const TextStyle(fontSize: 11, color: _inkLight),
                ),
              ],
            ),
          ),
          Text(
            '₹${value.toStringAsFixed(0)}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _success,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Recent Transactions ───────────────────────────────────────────────────

  Widget _buildRecentTransactions() {
    final transactions =
        (_data['transactions']?['current_month'] is List
            ? _data['transactions']!['current_month'] as List
            : []);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _success.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  color: _success,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Recent Transactions',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const Spacer(),
              if (transactions.isNotEmpty)
                Text(
                  '${transactions.length > 10 ? 10 : transactions.length} shown',
                  style: const TextStyle(fontSize: 11, color: _inkLight),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (transactions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.receipt_outlined, color: _inkLighter, size: 32),
                    const SizedBox(height: 8),
                    const Text(
                      'No recent transactions',
                      style: TextStyle(color: _inkLight, fontSize: 13),
                    ),
                  ],
                ),
              ),
            )
          else
            ...transactions.take(10).map(_buildTransactionTile),
        ],
      ),
    );
  }

  Widget _buildTransactionTile(dynamic t) {
    final date = (t['bill_date']?.toString() ?? '-').split(' ')[0];
    final product = t['product_name'] ?? '-';
    final category = t['category_name'] ?? '-';
    final qty = _toD(t['qs_qty']);
    final price = _toD(t['price']);
    final total = qty * price;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          // Date badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: _accentSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _formatDate(date),
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: _accent,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '$category · ${qty.toStringAsFixed(1)} qty',
                  style: const TextStyle(fontSize: 11, color: _inkLight),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${total.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              Text(
                '@ ₹${price.toStringAsFixed(0)}',
                style: const TextStyle(fontSize: 10, color: _inkLight),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Reusable Widgets ──────────────────────────────────────────────────────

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

  Widget _buildBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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

  Widget _infoChip({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 13, color: color.withOpacity(0.8)),
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: _inkLighter,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────

  String _formatDate(String date) {
    try {
      final parts = date.split('-');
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
    return date;
  }

  String _groupLabel(dynamic group) {
    switch (group) {
      case 1:
        return 'Premium';
      case 2:
        return 'Elite';
      case 3:
        return 'Starter';
      default:
        return '-';
    }
  }

  Color _groupColor(dynamic group) {
    switch (group) {
      case 1:
        return _success;
      case 2:
        return _warning;
      case 3:
        return _teal;
      default:
        return _inkLight;
    }
  }

  // ─── Safe numeric helper ───────────────────────────────────────────────────
  /// Converts any JSON numeric value (num, String, null) safely to double.
  static double _toD(dynamic v, [double fallback = 0.0]) {
    if (v == null) return fallback;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }
}
