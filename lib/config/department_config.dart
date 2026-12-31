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
        // ── NEW OFFER SMART REACH (2nd menu) ───────────────────────────────
        DeptPageConfig(
          id: 'offer_smart_reach',
          moduleTag: 'offer_smart_reach_crista',
          icon: Icons.campaign_rounded,
          title: 'Offer Smart Reach',
          subtitle: 'Reach customers with offers via call, WhatsApp & SMS',
          gradientColors: [Color(0xFFEC4899), Color(0xFF7C3AED)],
        ),
        DeptPageConfig(
          id: 'notifications',
          moduleTag: 'notifications_crista',
          icon: Icons.notifications_active_rounded,
          title: 'Campaign Manager',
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
        // ── NEW RAZORPAY PAYMENT LINK ─────────────────────────────────────
        DeptPageConfig(
          id: 'razorpay_payment_link',
          moduleTag: 'razorpay_payment_link_crista',
          icon: Icons.payments_rounded,
          title: 'Razorpay Package Payment Link',
          subtitle: 'Generate package payment links & view history',
          gradientColors: [Color(0xFF0EA5E9), Color(0xFF2563EB)],
        ),
        // ── NEW RAZORPAY PAYMENT HISTORY (same access key as payment link) ─
        DeptPageConfig(
          id: 'razorpay_payment_history',
          moduleTag: 'razorpay_payment_link_crista',
          icon: Icons.history_rounded,
          title: 'Razorpay Payment History',
          subtitle: 'View paid, pending & expired payment records',
          gradientColors: [Color(0xFF6366F1), Color(0xFF4338CA)],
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
        // ── NEW MY WORKSPACE ─────────────────────────────────────────────────
        DeptPageConfig(
          id: 'my_workspace',
          moduleTag: 'my_workspace_crista',
          icon: Icons.dashboard_rounded,
          title: 'My Workspace',
          subtitle: 'View your attendance & daily work summary',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF8B5CF6)],
        ),
        // ── NEW MY LEAVE ─────────────────────────────────────────────────
        DeptPageConfig(
          id: 'my_leave',
          moduleTag: 'employee_leave_crista',
          icon: Icons.event_busy_rounded,
          title: 'My Leave',
          subtitle: 'Apply for & track your leave requests',
          gradientColors: [Color(0xFF06B6D4), Color(0xFF0891B2)],
        ),
        // ── NEW LEAVE APPROVAL ────────────────────────────────────────────
        DeptPageConfig(
          id: 'leave_approval',
          moduleTag: 'admin_leave_crista',
          icon: Icons.fact_check_rounded,
          title: 'Leave Approval',
          subtitle: 'Review & approve employee leave requests',
          gradientColors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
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

    // ── Admin ─────────────────────────────────────────────────────────────────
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
        // ── NEW PACKAGE MANAGEMENT ──────────────────────────────────────────
        DeptPageConfig(
          id: 'package_management',
          moduleTag: 'package_management_crista',
          icon: Icons.inventory_2_rounded,
          title: 'Package Management',
          subtitle: 'Create, edit & manage all packages',
          gradientColors: [Color(0xFF16803C), Color(0xFF0F5F2B)],
        ),
        // ── NEW PRODUCT APPROVAL ─────────────────────────────────────────────
        DeptPageConfig(
          id: 'product_approval',
          moduleTag: 'product_approval_crista',
          icon: Icons.fact_check_rounded,
          title: 'Product Approval',
          subtitle: 'Review & approve pending product and price changes',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
        // ── NEW SUPPLIER BILLS GROUP ────────────────────────────────────────
        DeptPageConfig(
          id: 'supplier_bill',
          moduleTag: 'supplier_bill_crista',
          icon: Icons.receipt_long_rounded,
          title: 'Supplier Bill',
          subtitle: 'View & manage supplier bill rates',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
        DeptPageConfig(
          id: 'download_supplier_bill',
          moduleTag: 'download_supplier_bill_crista',
          icon: Icons.download_rounded,
          title: 'Download Supplier Bill',
          subtitle: 'View & download supplier bill PDF reports',
          gradientColors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
        ),
        DeptPageConfig(
          id: 'manage_supplier_bill',
          moduleTag: 'manage_supplier_bill_crista',
          icon: Icons.tune_rounded,
          title: 'Manage Supplier Bill',
          subtitle: 'Delete or hide supplier bill entries',
          gradientColors: [Color(0xFFEF4444), Color(0xFFB91C1C)],
        ),
        DeptPageConfig(
          id: 'weekly_supplier_bill',
          moduleTag: 'weekly_supplier_bill_crista',
          icon: Icons.assignment_rounded,
          title: 'Weekly Supplier Bill',
          subtitle: 'Generate & download weekly all-supplier bills',
          gradientColors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
        ),
        DeptPageConfig(
          id: 'expense_entry',
          moduleTag: 'expense_crista', // ✅ Matches DB
          icon: Icons.receipt_long_rounded,
          title: 'Expense',
          subtitle: 'Record & manage daily expenses',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
        DeptPageConfig(
          id: 'expense_ledger',
          moduleTag: 'expense_ledger_crista', // ✅ Matches DB
          icon: Icons.account_balance_wallet_rounded,
          title: 'Expense Ledger',
          subtitle: 'View detailed expense ledger',
          gradientColors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
        ),
        DeptPageConfig(
          id: 'expense_report',
          moduleTag: 'expense_ledger_crista', // ✅ Shares key with ledger
          icon: Icons.table_chart_rounded,
          title: 'Expense Report',
          subtitle: 'Grouped expense summary by category',
          gradientColors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
        ),
        DeptPageConfig(
          id: 'supplier_ledger',
          moduleTag: 'expense_ledger_crista', // ✅ Shares key with ledger
          icon: Icons.local_shipping_rounded,
          title: 'Supplier Ledger',
          subtitle: 'View supplier-wise expense ledger',
          gradientColors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
        ),
        DeptPageConfig(
          id: 'expense_category',
          moduleTag: 'expense_category_crista', // ✅ Matches DB
          icon: Icons.category_rounded,
          title: 'Expense Category',
          subtitle: 'Manage expense categories & types',
          gradientColors: [Color(0xFF06B6D4), Color(0xFF0891B2)],
        ),
        // ── NEW COMBO LISTING ────────────────────────────────────────────────
        DeptPageConfig(
          id: 'combo_listing',
          moduleTag: 'combo_crista',
          icon: Icons.style_rounded,
          title: 'Combo Listing',
          subtitle: 'View & manage combo offers',
          gradientColors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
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
        // ── NEW BANNER MANAGEMENT ───────────────────────────────────────────
        DeptPageConfig(
          id: 'banner_management',
          moduleTag: 'banner_management_crista',
          icon: Icons.image_rounded,
          title: 'Banner Management',
          subtitle: 'Upload, reorder & manage product banners',
          gradientColors: [Color(0xFFEC4899), Color(0xFFDB2777)],
        ),
        // ── NEW PRODUCT CATEGORY ─────────────────────────────────────────────
        DeptPageConfig(
          id: 'product_category',
          moduleTag: 'product_category_crista',
          icon: Icons.category_rounded,
          title: 'Product Category',
          subtitle: 'Manage product categories & icons',
          gradientColors: [Color(0xFF0EA5E9), Color(0xFF0369A1)],
        ),
        // ── NEW MY NATIVE LOGS HISTORY ────────────────────────────────────────
        DeptPageConfig(
          id: 'admin_logs_history',
          moduleTag: 'admin_logs_history',
          icon: Icons.history_rounded,
          title: 'Native Logs History',
          subtitle: 'View employee login & activity logs',
          gradientColors: [Color(0xFF64748B), Color(0xFF334155)],
        ),
        // ── NEW SALES INTELLIGENCE REPORT ───────────────────────────────────
        DeptPageConfig(
          id: 'admin_sales_intel_report',
          moduleTag: 'admin_sales_intel_report',
          icon: Icons.insights_rounded,
          title: 'Sales Intelligence Report',
          subtitle: 'Filter & analyze sales intelligence data',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
        // ── NEW SMART REACH REPORT ──────────────────────────────────────────
        DeptPageConfig(
          id: 'admin_smart_reach_report',
          moduleTag: 'admin_smart_reach_report',
          icon: Icons.campaign_rounded,
          title: 'Smart Reach Report',
          subtitle: 'Campaign, employee & daily communication totals',
          gradientColors: [Color(0xFFEC4899), Color(0xFF7C3AED)],
        ),
        // ── NEW CASHBACK ────────────────────────────────────────────────────
        DeptPageConfig(
          id: 'cashback',
          moduleTag: 'cashback_crista',
          icon: Icons.currency_rupee_rounded,
          title: 'Cashback',
          subtitle: 'Approve & disburse customer cashback refunds',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
        // ── NEW COUPONS ─────────────────────────────────────────────────────
        DeptPageConfig(
          id: 'coupons',
          moduleTag: 'coupons_crista',
          icon: Icons.confirmation_number_rounded,
          title: 'Coupons',
          subtitle: 'Manage coupon campaigns & customer coupons',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
        // ── NEW STOCK APPROVAL (Manual vs Live Stock) ───────────────────────
        DeptPageConfig(
          id: 'stock_approval',
          moduleTag: 'stock_approval_crista',
          icon: Icons.rule_rounded,
          title: 'Stock Approval',
          subtitle: 'Compare manual vs live stock & approve differences',
          gradientColors: [Color(0xFF14B8A6), Color(0xFF0F766E)],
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
          id: 'pre_orders',
          moduleTag: 'pre_orders_crista',
          icon: Icons.event_note_rounded,
          title: 'PreOrders',
          subtitle: 'View & manage upcoming pre-orders',
          gradientColors: [Color(0xFF14B8A6), Color(0xFF0F766E)],
        ),
        DeptPageConfig(
          id: 'live_orders',
          moduleTag: 'live_orders_crista',
          icon: Icons.receipt_long_rounded,
          title: 'Live Orders',
          subtitle: 'Track & manage real-time orders',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
        // ── PACKAGE ORDERS ──────────────────────────────────────────────────
        DeptPageConfig(
          id: 'package_orders',
          moduleTag: 'package_orders_crista',
          icon: Icons.inventory_rounded,
          title: 'Package Orders',
          subtitle: 'Manage live packages, schedules & cancellations',
          gradientColors: [Color(0xFF16803C), Color(0xFF0F5F2B)],
        ),
        // ── NEW PACKAGE ACTIVATION ──────────────────────────────────────────
        DeptPageConfig(
          id: 'package_activation',
          moduleTag: 'package_activation_crista',
          icon: Icons.playlist_add_check_circle_rounded,
          title: 'Package Activation',
          subtitle: 'Browse active packages & place package orders',
          gradientColors: [Color(0xFF16803C), Color(0xFF0F5F2B)],
        ),
        // ── NEW ORDER TRACKING ──────────────────────────────────────────────
        DeptPageConfig(
          id: 'order_tracking',
          moduleTag: 'order_tracking_crista',
          icon: Icons.timeline_rounded,
          title: 'Order Tracking',
          subtitle: 'Track every order across pipeline stages, table-wise',
          gradientColors: [Color(0xFF0EA5E9), Color(0xFF0369A1)],
        ),
        DeptPageConfig(
          id: 'packing',
          moduleTag: 'packing_crista',
          icon: Icons.all_inbox_rounded,
          title: 'Packing',
          subtitle: 'Manage packing & dispatch',
          gradientColors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
        ),
        // ── NEW BILLS (Billed / Cancelled orders) ─────────────────────────
        DeptPageConfig(
          id: 'billed_cancelled_orders',
          moduleTag: 'billed_cancelled_orders_crista',
          icon: Icons.receipt_long_rounded,
          title: 'Bills',
          subtitle: 'View billed & cancelled orders',
          gradientColors: [Color(0xFF475569), Color(0xFF1E293B)],
        ),
        DeptPageConfig(
          id: 'modifier_admin',
          moduleTag: 'modifier_admin_crista',
          icon: Icons.tune_rounded,
          title: 'Packing Approval',
          subtitle: 'Verify and approve dispatches',
          gradientColors: [Color(0xFFEC4899), Color(0xFFDB2777)],
        ),
        DeptPageConfig(
          id: 'manage_clusters',
          moduleTag: 'manage_trip_crista',
          icon: Icons.workspaces_rounded,
          title: 'Manage Clusters',
          subtitle: 'Create & manage manual delivery clusters',
          gradientColors: [Color(0xFF0EA5E9), Color(0xFF0369A1)],
        ),
        DeptPageConfig(
          id: 'manage_deliveries',
          moduleTag: 'manage_trip_crista',
          icon: Icons.local_shipping_rounded,
          title: 'Delivery Grouping',
          subtitle: 'Assign & track eligible delivery orders',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
        // ── NEW DELIVERY APPROVAL ────────────────────────────────────────
        DeptPageConfig(
          id: 'delivery_approval',
          moduleTag: 'delivery_approval_crista',
          icon: Icons.fact_check_rounded,
          title: 'Delivery Approval',
          subtitle: 'Review & approve orders for delivery',
          gradientColors: [Color(0xFF06B6D4), Color(0xFF0891B2)],
        ),
        DeptPageConfig(
          id: 'projection',
          moduleTag: 'projection_crista',
          icon: Icons.show_chart_rounded,
          title: 'Projection',
          subtitle: 'View sales & demand projections',
          gradientColors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
        ),
        DeptPageConfig(
          id: 'payment_approver',
          moduleTag: 'payment_approver_crista',
          icon: Icons.price_check_rounded,
          title: 'Payment Approval',
          subtitle: 'Review & approve payment requests',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
        DeptPageConfig(
          id: 'order_return',
          moduleTag: 'order_return_crista',
          icon: Icons.assignment_return_rounded,
          title: 'Order Return',
          subtitle: 'Track & manage customer order returns',
          gradientColors: [Color(0xFFEF4444), Color(0xFFB91C1C)],
        ),
        DeptPageConfig(
          id: 'modifier',
          moduleTag: 'modifier_crista',
          icon: Icons.edit_note_rounded,
          title: 'Modifier',
          subtitle: 'View & manage product change logs',
          gradientColors: [Color(0xFF6366F1), Color(0xFF4338CA)],
        ),
        DeptPageConfig(
          id: 'intra_dcm_allocation',
          moduleTag: 'intra_dcm_allocation',
          icon: Icons.compare_arrows_rounded,
          title: 'Inter DCM Allocation',
          subtitle: 'Move stock between DCMs & track handovers',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
        DeptPageConfig(
          id: 'stock_entry',
          moduleTag: 'stock_entry_crista',
          icon: Icons.inventory_2_rounded,
          title: 'Stock Entry',
          subtitle: 'Record & manage stock movements',
          gradientColors: [Color(0xFF0EA5E9), Color(0xFF0369A1)],
        ),
        // ── NEW LINE UP ─────────────────────────────────────────────────
        DeptPageConfig(
          id: 'line_up',
          moduleTag: 'line_up_crista',
          icon: Icons.format_list_numbered_rounded,
          title: 'Line Up',
          subtitle: 'Manage delivery & purchase line-up order',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
      ],
    ),

    // ── Procurement ───────────────────────────────────────────────────────────
    DeptConfig(
      id: 'procurement',
      label: 'Procurement',
      icon: Icons.shopping_cart_rounded,
      gradientColors: [Color(0xFF0891B2), Color(0xFF155E75)],
      badgeColor: Color(0xFF0891B2),
      pages: [
        // ── NEW PURCHASE ENTRY ────────────────────────────────────────────
        DeptPageConfig(
          id: 'purchase_entry',
          moduleTag: 'purchase_entry_crista',
          icon: Icons.receipt_long_rounded,
          title: 'Purchase Entry',
          subtitle: 'Record & manage purchase entries',
          gradientColors: [Color(0xFF0891B2), Color(0xFF155E75)],
        ),
        // ── NEW QUALITY CHECK ─────────────────────────────────────────────
        DeptPageConfig(
          id: 'quality_check',
          moduleTag: 'quality_check_crista',
          icon: Icons.fact_check_rounded,
          title: 'Quality Check',
          subtitle: 'Review purchase QC & approvals',
          gradientColors: [Color(0xFF0EA5E9), Color(0xFF0369A1)],
        ),
        // ── NEW PURCHASE APPROVER ─────────────────────────────────────────
        DeptPageConfig(
          id: 'purchase_approver',
          moduleTag: 'purchase_approver_crista',
          icon: Icons.verified_rounded,
          title: 'Purchase Approver',
          subtitle: 'Approve purchase entries & review images',
          gradientColors: [Color(0xFF0891B2), Color(0xFF155E75)],
        ),
        // ── NEW REQUIREMENT ANALYSIS ───────────────────────────────────────
        DeptPageConfig(
          id: 'requirement_analysis',
          moduleTag: 'requirement_analysis_crista',
          icon: Icons.assignment_rounded,
          title: 'Requirement Analysis',
          subtitle: 'Analyze & raise purchase requirements',
          gradientColors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
        ),
        // ── NEW APPROVE PURCHASE REQUIREMENT ────────────────────────────────
        DeptPageConfig(
          id: 'approve_purchase_requirement',
          moduleTag: 'approve_purchase_requirement_crista',
          icon: Icons.playlist_add_check_rounded,
          title: 'Approve Purchase Requirement',
          subtitle: 'Review & approve raised purchase requirements',
          gradientColors: [Color(0xFF10B981), Color(0xFF059669)],
        ),
      ],
    ),

    // ── Nativer Shops ─────────────────────────────────────────────────────────
    DeptConfig(
      id: 'nativer_shops',
      label: 'Nativer Shops',
      icon: Icons.storefront_rounded,
      gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
      badgeColor: Color(0xFF3B6FFF),
      pages: [
        DeptPageConfig(
          id: 'shop_management',
          moduleTag: 'shop_management_crista',
          icon: Icons.store_mall_directory_rounded,
          title: 'Shop Management',
          subtitle: 'View & filter registered shops',
          gradientColors: [Color(0xFF3B6FFF), Color(0xFF6C4EFF)],
        ),
      ],
    ),
  ];
}