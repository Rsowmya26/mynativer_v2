// lib/screens/departments/admin_department_screen.dart
import 'package:flutter/material.dart';
import '../../config/department_config.dart';
import '../UniversalProductCreation/UniversalProductCreationScreen.dart';
import '../Collection/collection_admin_screen.dart';
import '../Products/AllProductScreen.dart';
import '../Users/UserListScreen.dart';
import '../combo/combo_listing_screen.dart';
import '../UniversalProductCreation/BannerManagementScreen.dart';
import '../UniversalProductCreation/ProductCategoryManagementScreen.dart';
import '../logs/user_log_history.dart';
import '../SalesIntelReport/sales_intelligence_filter_screen.dart';
import '../OfferSmartReach/smart_reach_report_screen.dart';

class AdminDepartmentScreen extends StatelessWidget {
  final List<String> activeModules;
  final bool loading;
  final Map<String, dynamic> employee;

  const AdminDepartmentScreen({
    super.key,
    required this.activeModules,
    required this.employee,
    this.loading = false,
  });

  // Determine if user is admin
  bool get _isAdmin {
    return (employee['is_super_admin'] == true) ||
        (employee['is_admin'] == true);
  }

  // Route each page-id to its screen
  Widget _buildPage(BuildContext context, String pageId) {
    switch (pageId) {
      case 'universal_product_creation':
        return const UniversalProductCreationScreen();

      case 'collection':
        return const CollectionAdminScreen();

      case 'product_manager':
        return AllProductsScreen(isAdmin: _isAdmin);

      case 'combo_listing':
        return ComboListingScreen(isAdmin: _isAdmin);

      case 'user':
        return const UserListScreen();

      case 'banner_management':
        return const BannerManagementScreen();

      case 'product_category':
        return const ProductCategoryManagementScreen();

      case 'admin_logs_history':
        return const UserLogHistoryScreen();

      case 'admin_sales_intel_report':
        return const SalesIntelligenceFilterScreen();

      case 'admin_smart_reach_report':
        return const SmartReachReportScreen();

      default:
        // If we get here, show a fallback
        return Scaffold(
          appBar: AppBar(
            title: Text(pageId.replaceAll('_', ' ').toUpperCase()),
            backgroundColor: Colors.white,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.construction_rounded,
                  size: 64,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 16),
                Text(
                  'Coming Soon',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'This page is under development',
                  style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dept = DepartmentConfig.all.firstWhere((d) => d.id == 'admin');
    final visiblePages = dept.visiblePages(activeModules);

    return _DeptScreenShell(
      dept: dept,
      loading: loading,
      visiblePages: visiblePages,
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
  final void Function(String) onPageTap;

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

// ─────────────────────────────────────────────────────────────────────────────
// CARD WIDGET
// ─────────────────────────────────────────────────────────────────────────────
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