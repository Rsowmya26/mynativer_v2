// lib/screens/departments/operations_department_screen.dart
import 'package:flutter/material.dart';
import '../../config/department_config.dart';
import '../LiveOrders/live_orders_list_screen.dart';
import '../LiveOrders/order_tracking_screen.dart'; // ← OrderTrackingScreen (table-wise stage tracker)
import '../LiveOrders/manage_trip_screen.dart'; // ← ManageClustersScreen (manual clusters)
import '../LiveOrders/assignment_list_screen.dart'; // ← AssignmentListScreen (delivery grouping/assignment)
import '../LiveOrders/intra_dcm_allocation_screen.dart'; // ← IntraDcmAllocationScreen
import '../PreOrders/preorders_list_screen.dart';
import '../package/package_orders_screen.dart'; // ← PackageOrdersScreen
import '../package/package_activation.dart';
import '../StockEntry/StockEntryScreen.dart';
import '../Projection/ProjectionScreen.dart';

import '../Packing/PackingScreen.dart' hide StockEntryScreen;
import '../Bills/BilledCancelledOrdersScreen.dart';
import '../ChangeLogApproval/ChangeLogApprovalScreen.dart';
import '../DeliveryApproval/DeliveryApprovalScreen.dart';
import '../Modifier/change_log_screen.dart';
import '../Return/order_return.dart';
import '../Payment/payment_approver.dart';
import '../LineUp/line_up_screen.dart';

class OperationsDepartmentScreen extends StatefulWidget {
  final List<String> activeModules;
  final bool loading;
  final Map<String, dynamic> employee; // Required for ProjectionScreen

  const OperationsDepartmentScreen({
    super.key,
    required this.activeModules,
    required this.employee,
    this.loading = false,
  });

  @override
  State<OperationsDepartmentScreen> createState() =>
      _OperationsDepartmentScreenState();
}

class _OperationsDepartmentScreenState
    extends State<OperationsDepartmentScreen> {
  // Guards against duplicate Navigator.push calls from a double-tap,
  // which is what was causing "Cannot hit test a render box that has
  // never been laid out" and pages appearing to stop working afterward.
  bool _isNavigating = false;

  List<String> get activeModules => widget.activeModules;
  bool get loading => widget.loading;
  Map<String, dynamic> get employee => widget.employee;

  // ── Route each page-id to its screen ─────────────────────────────────────
  Widget _buildPage(BuildContext context, String pageId) {
    switch (pageId) {
      case 'stock_entry':
        return const StockEntryScreen();

      case 'packing':
        return const PackingScreen();

      case 'billed_cancelled_orders':
        return const BilledCancelledOrdersScreen();

      case 'modifier_admin':
        return const ChangeLogApprovalScreen();

      case 'live_orders':
        return const LiveOrdersListScreen();

      case 'order_tracking':
        return const OrderTrackingScreen();

      case 'manage_clusters':
        return const ManageClustersScreen(); // Manual cluster management

      case 'manage_deliveries':
        return const AssignmentListScreen(); // Delivery grouping / assignment

      case 'delivery_approval':
        return const DeliveryApprovalScreen();

      case 'intra_dcm_allocation':
        return const IntraDcmAllocationScreen();

      case 'package_orders':
        return PackageOrdersScreen(employee: employee);
      case 'package_activation':
        return PackageActivationScreen(employee: employee);
      case 'pre_orders':
        return PreOrdersListScreen(employee: employee);

      case 'projection':
        return ProjectionScreen(employee: employee);

      case 'modifier':
        return const ChangeLogScreen();

      case 'order_return':
        return const OrderReturnScreen();

      case 'payment_approver':
        return const PaymentApproverScreen();

      case 'line_up':
        return const LineUpScreen();

      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dept = DepartmentConfig.all.firstWhere((d) => d.id == 'operations');
    final visiblePages = dept.visiblePages(activeModules);

    return _DeptScreenShell(
      dept: dept,
      loading: loading,
      visiblePages: visiblePages,
      onPageTap: (pageId) async {
        // Ignore taps that arrive while a push is already in flight
        // (e.g. a fast double-tap on the same card).
        if (_isNavigating) return;
        _isNavigating = true;

        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _buildPage(context, pageId)),
        );

        // Route has been popped back to this screen — allow taps again.
        if (mounted) {
          setState(() => _isNavigating = false);
        }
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

// Pages that should never appear in the menu (none right now).
const Set<String> _kHiddenFromMenu = {};

// Display-name overrides for menu tiles (page id -> label)
const Map<String, String> _kTitleOverrides = {
  'pre_orders': 'Requirements & PreOrders',
  'intra_dcm_allocation': 'Inter Delivery Center Transit',
};

const List<_SectionDef> _kSections = [
  // 1. ORDERS
  _SectionDef(
    title: 'Orders',
    subtitle: 'Live, pre, package & returns',
    colors: [Color(0xFF10B981), Color(0xFF059669)],
    pageIds: [
      'pre_orders',
      'live_orders',
      'order_tracking',
      'package_orders',
      'package_activation',
      'packing',
      'projection',
      'billed_cancelled_orders',
      'order_return',
    ],
  ),
  // 2. APPROVALS
  _SectionDef(
    title: 'Approvals',
    subtitle: 'Packing, delivery & payment',
    colors: [Color(0xFFEC4899), Color(0xFFDB2777)],
    pageIds: ['modifier_admin', 'delivery_approval', 'payment_approver'],
  ),
  // 3. OPERATIONS MANAGER
  _SectionDef(
    title: 'Operations Manager',
    subtitle: 'Clusters, delivery & line-up',
    colors: [Color(0xFF0EA5E9), Color(0xFF0369A1)],
    pageIds: [
      'manage_clusters',
      'manage_deliveries',
      'intra_dcm_allocation',
      'line_up',
    ],
  ),
  // 4. INVENTORY
  _SectionDef(
    title: 'Inventory',
    subtitle: 'Stock & product changes',
    colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
    pageIds: ['stock_entry', 'modifier'],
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
