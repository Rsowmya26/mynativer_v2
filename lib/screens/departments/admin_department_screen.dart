// lib/screens/departments/admin_department_screen.dart
import 'package:flutter/material.dart';
import '../../config/department_config.dart';
import '../UniversalProductCreation/UniversalProductCreationScreen.dart';
import '../Collection/collection_admin_screen.dart';
import '../Products/AllProductScreen.dart';
import '../Users/UserListScreen.dart';
import '../combo/combo_listing_screen.dart';
import '../ProductApproval/ProductApprovalScreen.dart';
import '../UniversalProductCreation/BannerManagementScreen.dart';
import '../UniversalProductCreation/ProductCategoryManagementScreen.dart';
import '../logs/user_log_history.dart';
import '../SalesIntelReport/sales_intelligence_filter_screen.dart';
import '../OfferSmartReach/smart_reach_report_screen.dart';
import '../Package/package_listing_screen.dart';
import '../Cashback/cashback_screen.dart';
import '../StockApproval/stock_approval_screen.dart';
import '../coupens/coupon_management_screen.dart';

// ── SUPPLIER BILL IMPORTS ──────────────────────────────────────────────────
import '../supplierbill/supplierbill.dart';
import '../supplierbill/downloadsupplierbill.dart';
import '../supplierbill/managesupplierbill.dart';
import '../supplierbill/allsupplierbill.dart';

// ── EXPENSE IMPORTS ────────────────────────────────────────────────────────
import '../expenses/expense_list_screen.dart';
import '../expenses/ExpenseCategoryScreen.dart';
import '../expenses/ExpenseLedgerScreen.dart';
import '../expenses/ExpenseReportScreen.dart';
import '../expenses/SupplierLedgerScreen.dart';

// ───────────────────────────────────────────────────────────────────────────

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
        return AllProductsScreen(isAdmin: _isAdmin, employee: employee);

      case 'package_management':
        return PackageListingScreen(employee: employee, isSuperAdmin: _isAdmin);

      case 'product_approval':
        return ProductApprovalScreen(employee: employee);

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

      case 'cashback':
        return CashbackScreen(employee: employee);

      case 'coupons':
        return const CouponManagementScreen();

      case 'stock_approval':
        return StockApprovalScreen(employee: employee);

      // ── SUPPLIER BILL CASES ──────────────────────────────────────────────
      case 'supplier_bill':
        return const SupplierBillScreen();

      case 'download_supplier_bill':
        return const DownloadBillScreen();

      case 'manage_supplier_bill':
        return const ManageSupplierBillScreen();

      case 'weekly_supplier_bill':
        return const AllSupplierBillScreen();

      // ── EXPENSE CASES ────────────────────────────────────────────────────
      case 'expense_entry':
        return const ExpenseListScreen();

      case 'expense_ledger':
        return const ExpenseLedgerScreen();

      case 'expense_report':
        return const ExpenseReportScreen();

      case 'supplier_ledger':
        return const SupplierLedgerScreen();

      case 'expense_category':
        return const ExpenseCategoryScreen();

      default:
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
// SECTION DEFINITIONS  (order here = order on screen)
// ─────────────────────────────────────────────────────────────────────────────
class _SectionDef {
  final String title;
  final String subtitle;
  final List<Color> colors;
  final List<String> pageIds;

  const _SectionDef({
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.pageIds,
  });
}

// Pages now opened from the Products screen (not shown in the admin menu).
const Set<String> _kHiddenFromMenu = {
  'product_category',
  'banner_management',
  'combo_listing',
  'package_management',
  'collection',
  'expense_category',
  'expense_ledger',
  'expense_report',
};

// Display-name overrides for menu tiles (page id -> label)
const Map<String, String> _kTitleOverrides = {
  'expense_entry': 'Day Book',
  'product_approval': 'Listing Approval',
};

const List<_SectionDef> _kSections = [
  // 1. PRODUCTS
  _SectionDef(
    title: 'Products',
    subtitle: 'Catalogue, stock & offers',
    colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
    pageIds: [
      'universal_product_creation',
      'product_manager',
      'product_approval',
      'stock_approval',
    ],
  ),
  // 2. FINANCE
  _SectionDef(
    title: 'Finance',
    subtitle: 'Supplier bills & expenses',
    colors: [Color(0xFF10B981), Color(0xFF059669)],
    pageIds: [
      'supplier_bill',
      'download_supplier_bill',
      'manage_supplier_bill',
      'weekly_supplier_bill',
      'supplier_ledger',
      'expense_entry',
      'cashback',
      'coupons',
    ],
  ),
  // 3. USERS
  _SectionDef(
    title: 'Users',
    subtitle: 'Manage app users',
    colors: [Color(0xFF3B82F6), Color(0xFF2563EB)],
    pageIds: ['user'],
  ),
  // 4. INTELLIGENCE
  _SectionDef(
    title: 'Intelligence',
    subtitle: 'Sales insights & reports',
    colors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
    pageIds: ['admin_sales_intel_report'],
  ),
  // 5. SMART REACH
  _SectionDef(
    title: 'Smart Reach',
    subtitle: 'Offers & customer reach',
    colors: [Color(0xFFEC4899), Color(0xFFF43F5E)],
    pageIds: ['admin_smart_reach_report'],
  ),
  // 6. LOGS
  _SectionDef(
    title: 'Logs',
    subtitle: 'Activity & history',
    colors: [Color(0xFF64748B), Color(0xFF334155)],
    pageIds: ['admin_logs_history'],
  ),
];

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
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);

  const _DeptScreenShell({
    required this.dept,
    required this.loading,
    required this.visiblePages,
    required this.onPageTap,
  });

  /// Builds the list of sections, keeping only pages the user can see.
  /// Any visible page that isn't mapped to a section goes into "More".
  List<Widget> _buildSections() {
    final byId = {for (final p in visiblePages) p.id: p};
    final used = <String>{};
    final widgets = <Widget>[];

    for (final s in _kSections) {
      final pages = <DeptPageConfig>[
        for (final id in s.pageIds)
          if (byId.containsKey(id)) byId[id]!,
      ];
      used.addAll(s.pageIds);
      if (pages.isEmpty) continue;

      widgets.add(
        _SectionCard(
          title: s.title,
          subtitle: s.subtitle,
          colors: s.colors,
          pages: pages,
          onPageTap: onPageTap,
        ),
      );
    }

    // Safety net: pages not assigned to any section
    final leftovers =
        visiblePages
            .where(
              (p) => !used.contains(p.id) && !_kHiddenFromMenu.contains(p.id),
            )
            .toList();
    if (leftovers.isNotEmpty) {
      widgets.add(
        _SectionCard(
          title: 'More',
          subtitle: 'Other tools',
          colors: const [Color(0xFF14B8A6), Color(0xFF0D9488)],
          pages: leftovers,
          onPageTap: onPageTap,
        ),
      );
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final sections =
        loading || visiblePages.isEmpty ? <Widget>[] : _buildSections();

    return Scaffold(
      backgroundColor: _white,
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
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int i = 0; i < sections.length; i++) ...[
                      if (i > 0) const SizedBox(height: 16),
                      sections[i],
                    ],
                  ],
                ),
              ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SECTION CARD  (big card holding small menu tiles)
// ─────────────────────────────────────────────────────────────────────────────
class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Color> colors;
  final List<DeptPageConfig> pages;
  final void Function(String) onPageTap;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _border = Color(0xFFE4E8F0);

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.pages,
    required this.onPageTap,
  });

  @override
  Widget build(BuildContext context) {
    const int columns = 2;
    const double gap = 10;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: _inkLight),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── Small menu tiles ──
          LayoutBuilder(
            builder: (context, constraints) {
              final tileWidth =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final p in pages)
                    SizedBox(
                      width: tileWidth,
                      child: _MenuTile(
                        page: p,
                        accent: colors.first,
                        onTap: () => onPageTap(p.id),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MENU TILE  (mini version of the full-width list card: icon + title + arrow)
// ─────────────────────────────────────────────────────────────────────────────
class _MenuTile extends StatelessWidget {
  final DeptPageConfig page;
  final Color accent;
  final VoidCallback onTap;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _chevBg = Color(0xFFF2F4FA);

  const _MenuTile({
    required this.page,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              // Gradient icon
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: page.gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(page.icon, color: _white, size: 19),
              ),
              const SizedBox(width: 10),

              // Title
              Expanded(
                child: Text(
                  _kTitleOverrides[page.id] ?? page.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ),
              const SizedBox(width: 4),

              // Chevron
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: _chevBg,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: Color(0xFF6B7280),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
