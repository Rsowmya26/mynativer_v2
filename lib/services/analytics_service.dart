// lib/services/analytics_service.dart

import 'package:unique_device_identifier/unique_device_identifier.dart';
import 'api_service.dart';
import '../utils/app_prefs.dart';

class AnalyticsService {
  static final AnalyticsService _instance = AnalyticsService._internal();
  factory AnalyticsService() => _instance;
  AnalyticsService._internal();

  final ApiService _apiService = ApiService();
  String? _deviceId;

  /// Get Device ID
  Future<String> getDeviceId() async {
    if (_deviceId != null) return _deviceId!;
    try {
      _deviceId = await UniqueDeviceIdentifier.getUniqueIdentifier();
      if (_deviceId == null || _deviceId!.isEmpty) {
        _deviceId = 'UNKNOWN_${DateTime.now().millisecondsSinceEpoch}';
      }
      return _deviceId!;
    } catch (e) {
      _deviceId = 'UNKNOWN_${DateTime.now().millisecondsSinceEpoch}';
      return _deviceId!;
    }
  }

  /// Log page visit
  Future<void> logPageVisit({
    required String department,
    required String pageName,
  }) async {
    try {
      final employeeId = await AppPrefs.getString('employee_id');
      final employeeName = await AppPrefs.getString('employee_name');

      if (employeeId.isEmpty) return;

      final deviceId = await getDeviceId();

      final vcon = {
        'employee_id': employeeId,
        'employee_name': employeeName,
        'department': department,
        'description': pageName,
        'device_id': deviceId,
      };

      // Fire and forget - don't block UI
      _apiService.addLogs(vcon).catchError((e) {
        // Silently fail
      });
    } catch (e) {
      // Silently fail
    }
  }
}
