// lib/config/department_config.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// SINGLE SOURCE OF TRUTH — Department & Module Configuration
//
// All department names, icons, module tags, page titles, subtitles, gradients
// and navigation targets are defined HERE ONLY.
//
// To add a new department or page:
//   1. Add an entry in DepartmentConfig.all below.
//   2. Create the screen file.
//   3. Add the case in DeptPageRouter.build().
//
// home_screen.dart (_DepartmentsPage) and every dept screen read from this
// file — no duplication anywhere.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

/// One page/card inside a department screen.
class DeptPageConfig {
  final String id; // unique key, e.g. 'my_sop'
  final String moduleTag; // API access control tag
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> gradientColors;

  const DeptPageConfig({
    required this.id,
    required this.moduleTag,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.gradientColors,
  });
}

/// One department shown on the Departments tab.
class DeptConfig {
  final String id; // unique key, e.g. 'hr'
  final String label; // display name, e.g. 'HR'
  final IconData icon;
  final List<Color> gradientColors;
  final Color badgeColor;
  final List<DeptPageConfig> pages;

  const DeptConfig({
    required this.id,
    required this.label,
    required this.icon,
    required this.gradientColors,
    required this.badgeColor,
    required this.pages,
  });

  /// True if the user has access to at least one page in this dept.
  bool isVisible(List<String> activeModules) =>
      pages.any((p) => activeModules.contains(p.moduleTag));

  /// Pages the user can see.
  List<DeptPageConfig> visiblePages(List<String> activeModules) =>
      pages.where((p) => activeModules.contains(p.moduleTag)).toList();
}

// ─────────────────────────────────────────────────────────────────────────────
// CENTRAL CONFIG — edit this list to add / change departments & pages
// ─────────────────────────────────────────────────────────────────────────────

class DepartmentConfig {
  DepartmentConfig._();

  static const List<DeptConfig> all = [
    // ── CRM ──────────────────────────────────────────────────────────────────
    DeptConfig(
      id: 'crm',
      label: 'CRM',
      icon: Icons.people_alt_rounded,
      gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
      badgeColor: Color(0xFF3B6FFF),
      pages: [
        DeptPageConfig(
          id: 'customers',
          moduleTag: 'crm_crista',
          icon: Icons.person_search_rounded,
          title: 'Customers',
          subtitle: 'Manage customer accounts',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
        DeptPageConfig(
          id: 'notifications',
          moduleTag: 'notifications_crista',
          icon: Icons.notifications_active_rounded,
          title: 'Notifications',
          subtitle: 'Dashboard & alert history',
          gradientColors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
        ),
        // ── NEW PRICE LIST ────────────────────────────────────────────────
        DeptPageConfig(
          id: 'price_list',
          moduleTag: 'sales_price_list_crista',
          icon: Icons.sell_rounded,
          title: 'Price List',
          subtitle: 'View product SPU & offer prices',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
        // ── NEW COLLECTION (view-only) ──────────────────────────────────────
        DeptPageConfig(
          id: 'crm_collection',
          moduleTag: 'collection_crm_crista',
          icon: Icons.account_balance_wallet_rounded,
          title: 'Collection',
          subtitle: 'View customer billing & collection history',
          gradientColors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
        ),
      ],
    ),

    // ── Sales ─────────────────────────────────────────────────────────────────
    DeptConfig(
      id: 'sales',
      label: 'Sales',
      icon: Icons.trending_up_rounded,
      gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
      badgeColor: Color(0xFF10B981),
      pages: [
        DeptPageConfig(
          id: 'natostat',
          moduleTag: 'natostat_crista',
          icon: Icons.analytics_rounded,
          title: 'Nato Stat',
          subtitle: 'Sales statistics & KPIs',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
        DeptPageConfig(
          id: 'reports',
          moduleTag: 'daily_reports_crista',
          icon: Icons.receipt_long_rounded,
          title: 'Reports',
          subtitle: 'Daily & periodic reports',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
      ],
    ),

    // ── HR ────────────────────────────────────────────────────────────────────
    DeptConfig(
      id: 'hr',
      label: 'HR',
      icon: Icons.people_rounded,
      gradientColors: [Color(0xFFEC4899), Color(0xFFDB2777)],
      badgeColor: Color(0xFFEC4899),
      pages: [
        DeptPageConfig(
          id: 'my_sop',
          moduleTag: 'my_sop_crista',
          icon: Icons.verified_user_rounded,
          title: 'My SOP',
          subtitle: 'View your standard operating procedures',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
        DeptPageConfig(
          id: 'sop_manager',
          moduleTag: 'sop_review_crista',
          icon: Icons.assignment_turned_in_rounded,
          title: 'SOP Manager',
          subtitle: 'Manage Standard Operating Procedures',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
        DeptPageConfig(
          id: 'sop_review',
          moduleTag: 'sop_review_crista',
          icon: Icons.rate_review_rounded,
          title: 'SOP Review',
          subtitle: 'Review & approve SOPs',
          gradientColors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
        ),
        DeptPageConfig(
          id: 'employee_report',
          moduleTag: 'admin_employee_report_crista',
          icon: Icons.assessment_rounded,
          title: 'Employee Report',
          subtitle: 'Bulk performance & SOP analysis',
          gradientColors: [Color(0xFFEC4899), Color(0xFFDB2777)],
        ),
      ],
    ),
    DeptConfig(
      id: 'admin',
      label: 'Admin',
      icon: Icons.admin_panel_settings_rounded,
      gradientColors: [Color(0xFF7C3AED), Color(0xFF4F46E5)], // Purple gradient
      badgeColor: Color(0xFF7C3AED),
      pages: [
        DeptPageConfig(
          id: 'universal_product_creation',
          moduleTag: 'universal_product_crista',
          icon: Icons.app_registration_rounded,
          title: 'Universal Product Creation',
          subtitle: 'Create & manage products across all categories',
          gradientColors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
        ),
        DeptPageConfig(
          id: 'collection',
          moduleTag: 'collection_admin_crista',
          icon: Icons.account_balance_wallet_rounded,
          title: 'Collection',
          subtitle: 'View staff-wise daily collection history',
          gradientColors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
        ),
        // ── NEW PRODUCT MANAGER ─────────────────────────────────────────────
        DeptPageConfig(
          id: 'product_manager',
          moduleTag: 'product_manager_crista',
          icon: Icons.inventory_rounded,
          title: 'Product Manager',
          subtitle: 'View & manage all products',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
        // ── NEW USER ─────────────────────────────────────────────────────────
        DeptPageConfig(
          id: 'user',
          moduleTag: 'user_list_crista',
          icon: Icons.manage_accounts_rounded,
          title: 'User',
          subtitle: 'Manage staff & user accounts',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
      ],
    ),
    // ── Operations ────────────────────────────────────────────────────────────
    DeptConfig(
      id: 'operations',
      label: 'Operations',
      icon: Icons.precision_manufacturing_rounded,
      gradientColors: [Color(0xFF0EA5E9), Color(0xFF0369A1)],
      badgeColor: Color(0xFF0EA5E9),
      pages: [
        DeptPageConfig(
          id: 'stock_entry',
          moduleTag: 'stock_entry_crista',
          icon: Icons.inventory_2_rounded,
          title: 'Stock Entry',
          subtitle: 'Record & manage stock movements',
          gradientColors: [Color(0xFF0EA5E9), Color(0xFF0369A1)],
        ),
        DeptPageConfig(
          id: 'live_orders',
          moduleTag: 'live_orders_crista',
          icon: Icons.receipt_long_rounded,
          title: 'Live Orders',
          subtitle: 'Track & manage real-time orders',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
        DeptPageConfig(
          id: 'packing',
          moduleTag: 'packing_crista',
          icon: Icons.all_inbox_rounded,
          title: 'Packing',
          subtitle: 'Manage packing & dispatch',
          gradientColors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
        ),
        DeptPageConfig(
          id: 'modifier_admin',
          moduleTag: 'modifier_admin_crista',
          icon: Icons.tune_rounded,
          title: 'Delivery Approval',
          subtitle: 'Verify and approve dispatches',
          gradientColors: [Color(0xFFEC4899), Color(0xFFDB2777)],
        ),
        // ── NEW ───────────────────────────────────────────────────────────────
        DeptPageConfig(
          id: 'projection',
          moduleTag: 'projection_crista',
          icon: Icons.show_chart_rounded,
          title: 'Projection',
          subtitle: 'View sales & demand projections',
          gradientColors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
        ),
        // ── NEW QUICK DELIVERY ───────────────────────────────────────────────
        DeptPageConfig(
          id: 'quick_delivery',
          moduleTag: 'quick_delivery_crista',
          icon: Icons.delivery_dining_rounded,
          title: 'Quick Delivery',
          subtitle: 'Manage & dispatch deliveries quickly',
          gradientColors: [Color(0xFFF97316), Color(0xFFEA580C)],
        ),
        // ── NEW MODIFIER (Change Log) ────────────────────────────────────────
        DeptPageConfig(
          id: 'modifier',
          moduleTag: 'modifier_crista',
          icon: Icons.edit_note_rounded,
          title: 'Modifier',
          subtitle: 'View & manage product change logs',
          gradientColors: [Color(0xFF6366F1), Color(0xFF4338CA)],
        ),
      ],
    ),
  ];
}
