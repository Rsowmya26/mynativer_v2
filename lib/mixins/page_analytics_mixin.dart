// lib/mixins/page_analytics_mixin.dart

import 'package:flutter/material.dart';
import '../services/analytics_service.dart';

/// 📊 Page Analytics Mixin
///
/// Automatically logs page visits when a screen is opened.
/// Just override getAnalyticsDepartment() and getAnalyticsPageName().
///
/// Example:
/// ```dart
/// class _MyScreenState extends State<MyScreen> with PageAnalyticsMixin {
///   @override
///   String getAnalyticsDepartment() => 'HR';
///   @override
///   String getAnalyticsPageName() => 'MySOP';
/// }
/// ```
mixin PageAnalyticsMixin<T extends StatefulWidget> on State<T> {
  /// The department name (e.g., 'HR', 'CRM', 'Sales', 'Admin')
  String getAnalyticsDepartment();

  /// The page name (e.g., 'MySOP', 'Customers', 'NatoStat')
  String getAnalyticsPageName();

  /// Whether to log this page (default: true)
  bool get shouldLogAnalytics => true;

  @override
  void initState() {
    super.initState();

    if (shouldLogAnalytics) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _logPageVisit();
      });
    }
  }

  void _logPageVisit() {
    try {
      final department = getAnalyticsDepartment();
      final pageName = getAnalyticsPageName();

      if (department.isNotEmpty && pageName.isNotEmpty) {
        AnalyticsService().logPageVisit(
          department: department,
          pageName: pageName,
        );
      }
    } catch (e) {
      // Silently fail - analytics should never crash the app
    }
  }
}
