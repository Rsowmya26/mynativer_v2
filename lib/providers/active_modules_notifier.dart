// lib/providers/active_modules_notifier.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// ACTIVE MODULES NOTIFIER
//
// A ChangeNotifier that holds the logged-in user's active module list.
//
// • HomeScreen creates one instance and calls refresh() in initState.
//   This hits the real API every time the app opens — so new permissions
//   show up instantly without needing logout/login.
//
// • Every dept screen (HR, CRM, Sales) listens to this notifier via
//   context.watch<ActiveModulesNotifier>() and rebuilds automatically
//   when the list changes.
//
// • On logout, call clear() so stale data is never shown.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import '../services/api_service.dart';

class ActiveModulesNotifier extends ChangeNotifier {
  final ApiService _apiService;

  List<String> _modules = [];
  bool _loading = true;
  String? _error;

  ActiveModulesNotifier(this._apiService);

  // ── Getters ─────────────────────────────────────────────────────────────────
  List<String> get modules => _modules;
  bool get loading => _loading;
  String? get error => _error;

  bool hasAccess(String moduleTag) => _modules.contains(moduleTag);

  // ── Fetch fresh from API (call on every HomeScreen initState) ───────────────
  Future<void> refresh() async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      // fetchAndSaveActiveModules hits the real API AND saves to SharedPrefs.
      final fresh = await _apiService.fetchAndSaveActiveModules();
      if (fresh.isNotEmpty) {
        _modules = fresh;
      } else {
        // API returned empty — fall back to cached value so UI doesn't blank out.
        _modules = await _apiService.getActiveModules();
      }
    } catch (e) {
      _error = e.toString();
      // On error, fall back to cached modules so the app still works offline.
      _modules = await _apiService.getActiveModules();
    }

    _loading = false;
    notifyListeners();
  }

  // ── Call on logout to wipe state ─────────────────────────────────────────────
  void clear() {
    _modules = [];
    _loading = false;
    _error = null;
    notifyListeners();
  }
}
