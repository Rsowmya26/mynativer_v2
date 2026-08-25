// lib/screens/natostat_screen.dart
// Self-contained: no external model file needed.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/excel_downloader.dart';
import 'package:excel/excel.dart' as excel_lib;
import '../services/api_service.dart';
import '../mixins/page_analytics_mixin.dart';
// ─────────────────────────────────────────────
// Data model (inline)
// ─────────────────────────────────────────────

class _MetricItem {
  final String title;
  final String value;
  final String desc;
  final IconData icon;
  final Color color;
  const _MetricItem({
    required this.title,
    required this.value,
    required this.desc,
    required this.icon,
    required this.color,
  });
}

class _NatoData {
  final Map<String, dynamic> _raw;

  _NatoData(this._raw);

  // Get the analytics object from content
  Map<String, dynamic> get _analytics {
    final content = _raw['content'];
    if (content is Map<String, dynamic>) {
      final analytics = content['analytics'];
      return analytics is Map<String, dynamic> ? analytics : {};
    }
    return {};
  }

  // Helper to safely get nested maps — handles Map<dynamic,dynamic> from JSON
  Map<String, dynamic> _getMap(String key) {
    final val = _analytics[key];
    if (val is Map<String, dynamic>) return val;
    if (val is Map) return val.cast<String, dynamic>();
    return {};
  }

  // Helper to safely get a sub-map from an already-resolved map
  Map<String, dynamic> _subMap(Map<String, dynamic> parent, String key) {
    final val = parent[key];
    if (val is Map<String, dynamic>) return val;
    if (val is Map) return val.cast<String, dynamic>();
    return {};
  }

  // Safe int — handles int, double, num, String
  int _int(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  // Safe double
  double _dbl(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }

  // customer_types: API sends "count " with trailing space
  int _ctCount(String typeKey) {
    final m = _subMap(_getMap('customer_types'), typeKey);
    return _int(m['count'] ?? m['count ']);
  }

  // subscribers: API sends keys with trailing space e.g. "milk_subscribers "
  int _sub(String key) {
    final m = _getMap('subscribers');
    return _int(m[key] ?? m['$key ']);
  }

  // active_users_by_period: API sends keys with trailing space e.g. "monthly "
  int _period(String key) {
    final m = _getMap('active_users_by_period');
    return _int(m[key] ?? m['$key ']);
  }

  // Format integer with Indian commas
  String _fmtInt(int v) => _indianFormat(v);

  // Indian number formatting e.g. 144565 -> 1,44,565 | 1234567 -> 12,34,567
  String _indianFormat(num v) {
    if (v == 0) return '0';
    final bool isNegative = v < 0;
    final num absVal = v.abs();
    final bool hasDecimal = absVal.truncateToDouble() != absVal;
    final String decimalPart =
        hasDecimal ? '.${absVal.toStringAsFixed(2).split('.')[1]}' : '';
    final String intPart = absVal.truncate().toInt().toString();

    if (intPart.length <= 3) {
      return '${isNegative ? '-' : ''}$intPart$decimalPart';
    }

    // Last 3 digits always form the rightmost group
    final String last3 = intPart.substring(intPart.length - 3);
    String rest = intPart.substring(0, intPart.length - 3);

    // Remaining digits grouped in pairs from the right
    final List<String> parts = [];
    while (rest.length > 2) {
      parts.add(rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.add(rest);

    final String prefix = parts.reversed.join(',');
    return '${isNegative ? '-' : ''}$prefix,$last3$decimalPart';
  }

  // Format numbers
  String _fmt(num v) => _indianFormat(v);
  String _fmtCurrency(num v) => '₹${_indianFormat(v)}';

  // Returns ALL 31 metrics
  List<_MetricItem> metrics() {
    // Pre-resolve all nested maps once — avoids dynamic ?. access which throws at runtime
    final appUsers = _getMap('app_users');
    final appRevenue = _getMap('app_revenue');
    final mau = _getMap('monthly_active_users');
    final userTypes = _getMap('user_types');
    final inactive = _getMap('inactive_users_analysis');
    final totalPurchase = _getMap('total_purchase');
    final milkPurchase = _subMap(totalPurchase, 'milk');
    final nonMilkPurchase = _subMap(totalPurchase, 'non_milk');
    final homeDelivery = _getMap('milk_home_delivery');
    final commercial = _getMap('milk_commercial');
    final commSales = _subMap(commercial, 'sales');
    final commPurchase = _subMap(commercial, 'purchase');
    final mktSamples = _getMap('marketing_samples');
    final intConsump = _getMap('internal_consumption');
    final custSeg = _getMap('customer_segmentation');
    final premCust = _subMap(custSeg, 'premium_customers');
    final eliteCust = _subMap(custSeg, 'elite_customers');
    final startCust = _subMap(custSeg, 'starter_customers');

    // alternate_day: top-level key has trailing space in API
    final altDay = _int(
      _analytics['alternate_day_milk_subscribers'] ??
          _analytics['alternate_day_milk_subscribers '],
    );

    return [
      // ========== TABLE 1 METRICS (10 items) ==========
      _MetricItem(
        title: 'App Users',
        value:
            '${_fmtInt(_int(appUsers['yesterday']))} / ${_fmtInt(_int(appUsers['total']))}',
        desc: 'Yesterday / Total users',
        icon: Icons.phone_android,
        color: Colors.indigo,
      ),
      _MetricItem(
        title: 'App Revenue',
        value:
            '${_fmtCurrency(_dbl(appRevenue['yesterday']))} / ${_fmtCurrency(_dbl(appRevenue['monthly']))}',
        desc: 'Yesterday / Monthly revenue',
        icon: Icons.currency_rupee,
        color: Colors.green,
      ),
      _MetricItem(
        title: 'Yesterday Conversions',
        value: '${_fmtInt(_int(_analytics['yesterday_conversions']))}',
        desc: 'Converted users yesterday (Milk)',
        icon: Icons.person_add,
        color: Colors.purple,
      ),
      _MetricItem(
        title: 'Current Month Conversions',
        value: '${_fmtInt(_int(_analytics['current_month_conversions']))}',
        desc: 'Converted users this month',
        icon: Icons.trending_up,
        color: Colors.orange,
      ),
      _MetricItem(
        title: 'Yesterday Samples',
        value: '${_fmtInt(_int(_analytics['yesterday_samples']))}',
        desc: 'Samples distributed yesterday',
        icon: Icons.science,
        color: Colors.pink,
      ),
      _MetricItem(
        title: 'Stopped Users',
        value: '${_fmtInt(_int(_analytics['current_month_stopped_users']))}',
        desc: 'Users who stopped this month',
        icon: Icons.person_off,
        color: Colors.red,
      ),
      _MetricItem(
        title: 'Monthly Active Users',
        value: '${_fmtInt(_int(mau['count']))}',
        desc:
            'Active in last 30 days (${_fmtInt(_int(mau['conversions']))} conversions)',
        icon: Icons.people_outline,
        color: Colors.indigo,
      ),
      _MetricItem(
        title: 'Prepaid Users',
        value: '${_fmtInt(_int(userTypes['prepaid']))}',
        desc: 'Total prepaid customers (180 days)',
        icon: Icons.wallet,
        color: Colors.teal,
      ),
      _MetricItem(
        title: 'Postpaid Users',
        value: '${_fmtInt(_int(userTypes['postpaid']))}',
        desc: 'Total postpaid customers (180 days)',
        icon: Icons.receipt_long,
        color: Colors.cyan,
      ),
      _MetricItem(
        title: 'Inactive Users',
        value: '${_fmtInt(_int(inactive['total_inactive_users']))}',
        desc: 'Inactive for 30+ days',
        icon: Icons.timer_off,
        color: Colors.redAccent,
      ),

      // ========== TABLE 2 METRICS (10 items) ==========
      _MetricItem(
        title: 'Total Milk Purchase',
        value:
            '${_fmt(_dbl(milkPurchase['qty']))}L / ${_fmtCurrency(_dbl(milkPurchase['value']))}',
        desc: 'Milk qty & value (MTD)',
        icon: Icons.local_drink,
        color: Colors.blue,
      ),
      _MetricItem(
        title: 'Total Non-Milk Purchase',
        value: _fmtCurrency(_dbl(nonMilkPurchase['value'])),
        desc: 'Non-Milk purchase value (MTD)',
        icon: Icons.shopping_bag,
        color: Colors.green,
      ),
      _MetricItem(
        title: 'Milk Home Delivery',
        value:
            '${_fmt(_dbl(homeDelivery['qty']))}L / ${_fmtCurrency(_dbl(homeDelivery['value']))}',
        desc: 'Home delivery qty & value',
        icon: Icons.local_shipping,
        color: Colors.purple,
      ),
      _MetricItem(
        title: 'Milk Commercial',
        value:
            '${_fmt(_dbl(commSales['qty']))}L / ${_fmtCurrency(_dbl(commPurchase['value']))}',
        desc: 'Sales qty / Purchase value',
        icon: Icons.store,
        color: Colors.orange,
      ),
      _MetricItem(
        title: 'Marketing Samples',
        value:
            '${_fmt(_dbl(mktSamples['qty']))}L / ${_fmtCurrency(_dbl(mktSamples['value']))}',
        desc: 'Samples distributed (MTD)',
        icon: Icons.card_giftcard,
        color: Colors.pink,
      ),
      _MetricItem(
        title: 'Office Usage',
        value:
            '${_fmt(_dbl(intConsump['qty']))}L / ${_fmtCurrency(_dbl(intConsump['value']))}',
        desc: 'Internal consumption',
        icon: Icons.business_center,
        color: Colors.grey,
      ),
      _MetricItem(
        title: 'Premium Customers',
        value: '${_fmtInt(_int(premCust['count']))}',
        desc: premCust['criteria']?.toString() ?? 'Last month sales > 4000',
        icon: Icons.workspace_premium,
        color: Colors.amber,
      ),
      _MetricItem(
        title: 'Elite Customers',
        value: '${_fmtInt(_int(eliteCust['count']))}',
        desc: eliteCust['criteria']?.toString() ?? 'Last month sales 2500-4000',
        icon: Icons.emoji_events,
        color: Colors.teal,
      ),
      _MetricItem(
        title: 'Starter Customers',
        value: '${_fmtInt(_int(startCust['count']))}',
        desc: startCust['criteria']?.toString() ?? 'Last month sales < 2500',
        icon: Icons.eco,
        color: Colors.green,
      ),
      _MetricItem(
        title: 'New Customers',
        value: '${_fmtInt(_ctCount('new_customers'))}',
        desc: 'First purchase within last 30 days',
        icon: Icons.fiber_new,
        color: Colors.green,
      ),

      // ========== TABLE 3 METRICS (11 items) ==========
      _MetricItem(
        title: 'Milk Customers',
        value: '${_fmtInt(_ctCount('milk_customers'))}',
        desc: 'Purchased milk in last 30 days but not subscribed',
        icon: Icons.local_drink,
        color: Colors.blue,
      ),
      _MetricItem(
        title: 'Non-Milk Customers',
        value: '${_fmtInt(_ctCount('non_milk_customers'))}',
        desc: 'Purchased only non-milk products',
        icon: Icons.shopping_bag,
        color: Colors.purple,
      ),
      _MetricItem(
        title: 'Reactivated Customers',
        value: '${_fmtInt(_ctCount('reactivated_customers'))}',
        desc: 'Reactivated after 30-day inactive',
        icon: Icons.refresh,
        color: Colors.orange,
      ),
      _MetricItem(
        title: 'Milk Subscribers',
        value: '${_fmtInt(_sub('milk_subscribers'))}',
        desc: 'Active milk subscriptions',
        icon: Icons.event_repeat,
        color: Colors.blue,
      ),
      _MetricItem(
        title: 'Non Daily Users',
        value: '${_fmtInt(altDay)}',
        desc: 'Alternate day milk subscriptions',
        icon: Icons.calendar_today,
        color: Colors.indigo,
      ),
      _MetricItem(
        title: 'Non-Milk Subscribers',
        value: '${_fmtInt(_sub('non_milk_subscribers'))}',
        desc: 'Active non-milk subscriptions',
        icon: Icons.inventory_2,
        color: Colors.green,
      ),
      _MetricItem(
        title: 'Paused Subscribers',
        value: '${_fmtInt(_sub('paused_subscribers'))}',
        desc: 'Temporarily paused subscriptions',
        icon: Icons.pause_circle,
        color: Colors.grey,
      ),
      _MetricItem(
        title: 'Monthly Active',
        value: '${_fmtInt(_period('monthly'))}',
        desc: 'Active in last 30 days',
        icon: Icons.calendar_month,
        color: Colors.indigo,
      ),
      _MetricItem(
        title: 'Quarterly Active',
        value: '${_fmtInt(_period('quarterly'))}',
        desc: 'Active in last 90 days',
        icon: Icons.calendar_view_month,
        color: Colors.teal,
      ),
      _MetricItem(
        title: 'Half-Yearly Active',
        value: '${_fmtInt(_period('half_yearly'))}',
        desc: 'Active in last 180 days',
        icon: Icons.calendar_view_week,
        color: Colors.green,
      ),
      _MetricItem(
        title: 'Yearly Active',
        value: '${_fmtInt(_period('yearly'))}',
        desc: 'Active in last 365 days',
        icon: Icons.calendar_today,
        color: Colors.blue,
      ),
    ];
  }
}

// ─────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────

class NatoStatScreen extends StatefulWidget {
  const NatoStatScreen({super.key});

  @override
  State<NatoStatScreen> createState() => _NatoStatScreenState();
}

class _NatoStatScreenState extends State<NatoStatScreen>
    with TickerProviderStateMixin, PageAnalyticsMixin {
  // ✅ ADD PageAnalyticsMixin

  // ✅ ADD THESE TWO OVERRIDES
  @override
  String getAnalyticsDepartment() => 'Sales';

  @override
  String getAnalyticsPageName() => 'NatoStat';
  final ApiService _apiService = ApiService();

  bool _isLoading = true;
  bool _isExporting = false;
  String? _errorMessage;
  _NatoData? _data;
  DateTime _lastUpdated = DateTime.now();

  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _accentSoft = Color(0xFFEAEEFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _borderColor = Color(0xFFE4E8F0);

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
    _fadeController.dispose();
    super.dispose();
  }

  // ============ LOAD DATA - Calls ALL 3 APIs ============
  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      // Call ALL THREE APIs in parallel
      final results = await Future.wait([
        _apiService.getUserMetricsThree(),
        _apiService.getUserMetrics(),
        _apiService.getNatoStat(),
      ]);

      // Merge data from all three APIs
      final Map<String, dynamic> mergedAnalytics = {};

      // 1. Merge get_user_metrics_three
      final metricsThree = results[0];
      if (metricsThree.isNotEmpty) {
        final content = metricsThree['content'] as Map<String, dynamic>?;
        if (content != null && content['error'] != true) {
          final analytics = content['analytics'] as Map<String, dynamic>?;
          if (analytics != null) {
            mergedAnalytics.addAll(analytics);
            print('📊 getUserMetricsThree: ${analytics.keys}');
          }
        }
      }

      // 2. Merge get_user_metrics
      final metricsData = results[1];
      if (metricsData.isNotEmpty) {
        final content = metricsData['content'] as Map<String, dynamic>?;
        if (content != null && content['error'] != true) {
          final analytics = content['analytics'] as Map<String, dynamic>?;
          if (analytics != null) {
            mergedAnalytics.addAll(analytics);
            print('📊 getUserMetrics: ${analytics.keys}');
          }
        }
      }

      // 3. Merge natostat (takes precedence - overrides any conflicting keys)
      final natoData = results[2];
      if (natoData.isNotEmpty) {
        final content = natoData['content'] as Map<String, dynamic>?;
        if (content != null && content['error'] != true) {
          final analytics = content['analytics'] as Map<String, dynamic>?;
          if (analytics != null) {
            mergedAnalytics.addAll(analytics);
            print('📊 getNatoStat: ${analytics.keys}');
          }
        }
      }

      // Check if we got any data at all
      if (mergedAnalytics.isEmpty) {
        throw Exception('No data received from any API');
      }

      print('✅ Combined data keys: ${mergedAnalytics.keys}');

      // Create final response structure
      final finalResponse = {
        'content': {'analytics': mergedAnalytics, 'error': false},
      };

      setState(() {
        _data = _NatoData(finalResponse);
        _isLoading = false;
        _lastUpdated = DateTime.now();
      });
      _fadeController.forward(from: 0);
    } catch (e) {
      print('❌ Error loading NatoStat: $e');
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  // ============ REFRESH DATA - Calls ALL 3 APIs ============
  Future<void> _refreshData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Call ALL THREE APIs in parallel
      final results = await Future.wait([
        _apiService.getUserMetricsThree(),
        _apiService.getUserMetrics(),
        _apiService.getNatoStat(),
      ]);

      final Map<String, dynamic> mergedAnalytics = {};

      // 1. Merge get_user_metrics_three
      final metricsThree = results[0];
      if (metricsThree.isNotEmpty) {
        final content = metricsThree['content'] as Map<String, dynamic>?;
        if (content != null && content['error'] != true) {
          final analytics = content['analytics'] as Map<String, dynamic>?;
          if (analytics != null) {
            mergedAnalytics.addAll(analytics);
          }
        }
      }

      // 2. Merge get_user_metrics
      final metricsData = results[1];
      if (metricsData.isNotEmpty) {
        final content = metricsData['content'] as Map<String, dynamic>?;
        if (content != null && content['error'] != true) {
          final analytics = content['analytics'] as Map<String, dynamic>?;
          if (analytics != null) {
            mergedAnalytics.addAll(analytics);
          }
        }
      }

      // 3. Merge natostat (takes precedence)
      final natoData = results[2];
      if (natoData.isNotEmpty) {
        final content = natoData['content'] as Map<String, dynamic>?;
        if (content != null && content['error'] != true) {
          final analytics = content['analytics'] as Map<String, dynamic>?;
          if (analytics != null) {
            mergedAnalytics.addAll(analytics);
          }
        }
      }

      if (mergedAnalytics.isEmpty) {
        throw Exception('No data received from any API');
      }

      final finalResponse = {
        'content': {'analytics': mergedAnalytics, 'error': false},
      };

      setState(() {
        _data = _NatoData(finalResponse);
        _isLoading = false;
        _lastUpdated = DateTime.now();
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Data refreshed successfully'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      print('❌ Error refreshing data: $e');
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Refresh failed: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _exportToExcel() async {
    if (_data == null) return;
    setState(() => _isExporting = true);
    try {
      final excelDoc = excel_lib.Excel.createExcel();
      excelDoc.delete('Sheet1');
      final sheet = excelDoc['NatoStat Report'];
      sheet.appendRow([
        excel_lib.TextCellValue('NatoStat Report'),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
      ]);
      sheet.appendRow([
        excel_lib.TextCellValue('Generated: ${_formatDateTime(_lastUpdated)}'),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
      ]);
      sheet.appendRow([
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
      ]);
      sheet.appendRow([
        excel_lib.TextCellValue('Metric'),
        excel_lib.TextCellValue('Value'),
        excel_lib.TextCellValue('Description'),
        excel_lib.TextCellValue(''),
      ]);
      sheet.appendRow([
        excel_lib.TextCellValue('========'),
        excel_lib.TextCellValue('========='),
        excel_lib.TextCellValue('============='),
        excel_lib.TextCellValue(''),
      ]);
      for (final m in _data!.metrics()) {
        sheet.appendRow([
          excel_lib.TextCellValue(m.title),
          excel_lib.TextCellValue(m.value),
          excel_lib.TextCellValue(m.desc),
          excel_lib.TextCellValue(''),
        ]);
      }
      sheet.appendRow([
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
      ]);
      sheet.appendRow([
        excel_lib.TextCellValue('SUMMARY'),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
      ]);
      sheet.appendRow([
        excel_lib.TextCellValue('Total Metrics'),
        excel_lib.TextCellValue('${_data!.metrics().length}'),
        excel_lib.TextCellValue(''),
        excel_lib.TextCellValue(''),
      ]);
      excelDoc.setDefaultSheet('NatoStat Report');
      final bytes = excelDoc.encode()!;
      await downloadExcelFile(
        bytes,
        'NatoStat_Report_${_formatDateForFile(_lastUpdated)}.xlsx',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Report downloaded successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: _surface,
        body: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              Expanded(
                child:
                    _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : _errorMessage != null
                        ? _buildErrorView()
                        : FadeTransition(
                          opacity: _fadeAnimation,
                          child: _buildBody(),
                        ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: _white,
        border: Border(bottom: BorderSide(color: _borderColor, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: _borderColor),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
            ),
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
                  ),
                  borderRadius: BorderRadius.all(Radius.circular(10)),
                ),
                child: const Icon(
                  Icons.analytics_rounded,
                  color: _white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'NatoStat',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
          Row(
            children: [
              GestureDetector(
                onTap: _isExporting ? null : _exportToExcel,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: _borderColor),
                  ),
                  child:
                      _isExporting
                          ? const Padding(
                            padding: EdgeInsets.all(10),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : const Icon(
                            Icons.file_download_rounded,
                            color: Colors.green,
                          ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _refreshData,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _accentSoft,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: _borderColor),
                  ),
                  child: const Icon(Icons.refresh_rounded, color: _accent),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final metrics = _data!.metrics();
    final int per = (metrics.length / 3).ceil();
    final groups = [
      metrics.sublist(0, per.clamp(0, metrics.length)),
      metrics.sublist(
        per.clamp(0, metrics.length),
        (per * 2).clamp(0, metrics.length),
      ),
      metrics.sublist((per * 2).clamp(0, metrics.length), metrics.length),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.bar_chart_rounded,
                  size: 16,
                  color: _accent,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Key Metrics',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  Text(
                    'Last updated: ${_formatDateTime(_lastUpdated)}',
                    style: const TextStyle(fontSize: 14, color: _inkLight),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 900) {
                return Column(
                  children: [
                    for (int i = 0; i < groups.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: _buildTable(groups[i], i + 1),
                      ),
                  ],
                );
              } else {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int i = 0; i < groups.length; i++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: i < groups.length - 1 ? 16 : 0,
                          ),
                          child: _buildTable(groups[i], i + 1),
                        ),
                      ),
                  ],
                );
              }
            },
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _borderColor),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 14,
                  color: _inkLight,
                ),
                const SizedBox(width: 8),
                Text(
                  'Data as of ${_formatDateTime(_lastUpdated)}',
                  style: const TextStyle(fontSize: 15, color: _inkLight),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTable(List<_MetricItem> items, int tableNumber) {
    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            decoration: const BoxDecoration(
              color: _accent,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$tableNumber',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: _white,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Metrics Group',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _white,
                  ),
                ),
              ],
            ),
          ),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            separatorBuilder:
                (_, __) => Divider(height: 1, color: _borderColor),
            itemBuilder: (context, index) {
              final m = items[index];
              final bool hasTwoValues = m.value.contains(' / ');

              if (hasTwoValues) {
                // Split into two separate value chips
                final parts = m.value.split(' / ');
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top row: icon + title + desc
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: m.color.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(m.icon, size: 16, color: m.color),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.title,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  m.desc,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: _inkLight,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Bottom row: two value chips side by side
                      Row(
                        children: [
                          const SizedBox(width: 44), // align with text
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children:
                                  parts
                                      .map(
                                        (part) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: m.color.withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            part.trim(),
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                              color: m.color,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }

              // Single value — original compact row layout
              return Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: m.color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(m.icon, size: 16, color: m.color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.title,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            m.desc,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _inkLight,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: m.color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        m.value,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: m.color,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F1),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 36,
                color: Color(0xFFEF4444),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Failed to load data',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _errorMessage ?? 'Unknown error occurred',
              style: const TextStyle(fontSize: 15, color: _inkLight),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _refreshData,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    const months = [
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
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ampm = dt.hour < 12 ? 'AM' : 'PM';
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $hour:${dt.minute.toString().padLeft(2, '0')} $ampm';
  }

  String _formatDateForFile(DateTime dt) {
    return '${dt.year}_${dt.month.toString().padLeft(2, '0')}_${dt.day.toString().padLeft(2, '0')}_${dt.hour.toString().padLeft(2, '0')}${dt.minute.toString().padLeft(2, '0')}';
  }
}
