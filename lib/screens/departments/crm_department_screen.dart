// lib/screens/departments/crm_department_screen.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../config/department_config.dart';
import '../customers_screen.dart';
import '../notification_dashboard_screen.dart';
import '../OfferSmartReach/OfferSmartReachScreen.dart';
import '../Collection/collection_admin_screen.dart';
import '../CrmList/price_list_screen.dart';
import '../package/razorpay_package_link_screen.dart';
import '../package/razorpay_payment_history_screen.dart';

class CrmDepartmentScreen extends StatefulWidget {
  final List<String> activeModules;
  final bool loading;

  const CrmDepartmentScreen({
    super.key,
    required this.activeModules,
    this.loading = false,
  });

  @override
  State<CrmDepartmentScreen> createState() => _CrmDepartmentScreenState();
}

class _CrmDepartmentScreenState extends State<CrmDepartmentScreen> {
  static const Color _primary = Color(0xFF2563EB);
  static const Color _success = Color(0xFF10B981);
  static const Color _danger = Color(0xFFEF4444);

  final _api = ApiService();
  bool _refreshing = false;

  static Widget _buildPage(BuildContext context, String pageId) {
    switch (pageId) {
      case 'customers':
        return const CustomersScreen();
      case 'offer_smart_reach':
        return const SmartReachScreen();
      case 'notifications':
        return const NotificationDashboardScreen();
      case 'crm_collection':
        return const CollectionAdminScreen(isCrmMode: true);
      case 'price_list':
        return const PriceListScreen();
      case 'razorpay_payment_link':
        return const RazorpayPackageLinkScreen();
      case 'razorpay_payment_history':
        return const RazorpayPaymentHistoryScreen();
      default:
        return const SizedBox.shrink();
    }
  }

  // ─── Refresh CRM data ───────────────────────────────────────────────────
  // 1) save_team_stat1          { date: <today> }
  // 2) update_crm_user_details  {}
  // Run one after another; each reports its own result.
  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);

    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final errors = <String>[];
    String? detailsInfo;

    // Step 1 – team stats
    try {
      final data = await _api.callApi(
        requestTag: 'save_team_stat1',
        vcon: {'date': today},
      );
      final c = data['content'];
      if (c == null || c['error'] == true) {
        errors.add('Team stats: ${c?['message'] ?? 'failed'}');
      }
    } catch (e) {
      errors.add('Team stats: $e');
    }

    // Step 2 – CRM user details
    try {
      final data = await _api.callApi(
        requestTag: 'update_crm_user_details',
        vcon: {},
      );
      final c = data['content'];
      if (c == null || c['error'] == true) {
        errors.add('CRM details: ${c?['message'] ?? 'failed'}');
      } else {
        final n = c['records_processed'];
        detailsInfo = n != null ? '$n users' : null;
      }
    } catch (e) {
      errors.add('CRM details: $e');
    }

    if (!mounted) return;
    setState(() => _refreshing = false);

    final ok = errors.isEmpty;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'CRM refreshed${detailsInfo != null ? ' · $detailsInfo updated' : ''}'
                : errors.join('\n'),
          ),
          backgroundColor: ok ? _success : _danger,
          behavior: SnackBarBehavior.floating,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final dept = DepartmentConfig.all.firstWhere((d) => d.id == 'crm');
    final visiblePages = dept.visiblePages(widget.activeModules);

    return _DeptScreenShell(
      dept: dept,
      loading: widget.loading,
      visiblePages: visiblePages,
      actions: [
        IconButton(
          tooltip: 'Refresh CRM data',
          icon:
              _refreshing
                  ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _primary,
                    ),
                  )
                  : const Icon(
                    Icons.refresh_rounded,
                    size: 22,
                    color: _primary,
                  ),
          onPressed: _refreshing ? null : _refresh,
        ),
        const SizedBox(width: 4),
      ],
      onPageTap: (pageId) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _buildPage(context, pageId)),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED SHELL
// ─────────────────────────────────────────────────────────────────────────────
class _DeptScreenShell extends StatelessWidget {
  final DeptConfig dept;
  final bool loading;
  final List<DeptPageConfig> visiblePages;
  final void Function(String pageId) onPageTap;
  final List<Widget>? actions;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  const _DeptScreenShell({
    required this.dept,
    required this.loading,
    required this.visiblePages,
    required this.onPageTap,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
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
        actions: actions,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _border),
        ),
      ),
      body:
          loading
              ? const Center(child: CircularProgressIndicator())
              : visiblePages.isEmpty
              ? const Center(
                child: Text(
                  'No pages accessible.',
                  style: TextStyle(color: Color(0xFF6B7280)),
                ),
              )
              : SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int i = 0; i < visiblePages.length; i++) ...[
                      if (i > 0) const SizedBox(height: 14),
                      _DeptCard(
                        page: visiblePages[i],
                        onTap: () => onPageTap(visiblePages[i].id),
                      ),
                    ],
                  ],
                ),
              ),
    );
  }
}

class _DeptCard extends StatelessWidget {
  final DeptPageConfig page;
  final VoidCallback onTap;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  const _DeptCard({required this.page, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _border),
          boxShadow: [
            BoxShadow(
              color: page.gradientColors.first.withOpacity(0.08),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: page.gradientColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(15),
                boxShadow: [
                  BoxShadow(
                    color: page.gradientColors.first.withOpacity(0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(page.icon, color: _white, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    page.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    page.subtitle,
                    style: const TextStyle(fontSize: 12, color: _inkLight),
                  ),
                ],
              ),
            ),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: _inkLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
