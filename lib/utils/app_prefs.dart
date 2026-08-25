// lib/utils/app_prefs.dart

import 'package:shared_preferences/shared_preferences.dart';

class AppPrefs {
  static final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  // =============================================
  // TOKEN METHODS
  // =============================================
  static Future<void> saveBearerToken(String token) async {
    await _prefs.setString('bearer_token', token);
    await _prefs.setBool('is_logged_in', true);
    print('✅ Token saved');
  }

  static Future<String?> getBearerToken() async {
    return await _prefs.getString('bearer_token');
  }

  static Future<void> clearToken() async {
    await _prefs.remove('bearer_token');
    await _prefs.setBool('is_logged_in', false);
    print('✅ Token cleared');
  }

  // =============================================
  // EMPLOYEE DATA METHODS
  // =============================================
  static Future<void> saveEmployeeData({
    required String employeeId,
    required String employeeName,
    String employeeEmail = '',
    String designation = '',
  }) async {
    await _prefs.setString('employee_id', employeeId);
    await _prefs.setString('employee_name', employeeName);
    await _prefs.setString('employee_email', employeeEmail);
    await _prefs.setString('employee_designation', designation);
  }

  static Future<Map<String, String>> getEmployeeData() async {
    return {
      'employee_id': await _prefs.getString('employee_id') ?? '',
      'employee_name': await _prefs.getString('employee_name') ?? '',
      'employee_email': await _prefs.getString('employee_email') ?? '',
      'employee_designation':
          await _prefs.getString('employee_designation') ?? '',
    };
  }

  // =============================================
  // CHECK LOGIN STATUS
  // =============================================
  static Future<bool> isLoggedIn() async {
    final token = await _prefs.getString('bearer_token');
    final isLoggedIn = await _prefs.getBool('is_logged_in') ?? false;
    return token != null && token.isNotEmpty && isLoggedIn;
  }

  // =============================================
  // CLEAR ALL (LOGOUT)
  // =============================================
  static Future<void> clearAll() async {
    await _prefs.remove('bearer_token');
    await _prefs.remove('is_logged_in');
    await _prefs.remove('employee_id');
    await _prefs.remove('employee_name');
    await _prefs.remove('employee_email');
    await _prefs.remove('employee_designation');
    await _prefs.remove('role_access');
    await _prefs.remove('active_roles');
    print('✅ All preferences cleared');
  }

  // =============================================
  // GENERIC METHODS
  // =============================================
  static Future<void> putString(String key, String value) async {
    await _prefs.setString(key, value);
  }

  static Future<String> getString(String key) async {
    return await _prefs.getString(key) ?? '';
  }

  static Future<void> putBoolean(String key, bool value) async {
    await _prefs.setBool(key, value);
  }

  static Future<bool> getBoolean(String key) async {
    return await _prefs.getBool(key) ?? false;
  }

  static Future<void> remove(String key) async {
    await _prefs.remove(key);
  }
}
