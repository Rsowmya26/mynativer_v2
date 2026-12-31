// lib/services/api_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/catalog_models.dart';
import '../models/customer_model.dart';
import '../models/filter_model.dart';
import '../models/notification_model.dart';
import '../main.dart'; // for navigatorKey
import '../utils/app_prefs.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

//http://localhost/crista/WEB_API.php
//https://ni.nativer.in/ac/gamma/crista/WEB_API.php
// ─────────────────────────────────────────────────────────────────────────────
// SESSION EXPIRED EXCEPTION
// Thrown by callApi whenever the server returns the "Session Expired" error.
// Screens catch this and redirect to /login automatically.
// ─────────────────────────────────────────────────────────────────────────────
class SessionExpiredException implements Exception {
  final String message;
  const SessionExpiredException([
    this.message = 'Session Expired! Please Login Again!',
  ]);
  @override
  String toString() => message;
}

class ApiService {
  static const String baseUrl =
      'https://ni.nativer.in/ac/gamma/crista/WEB_API.php';

  // Generic image upload (notifications etc.)
  static const String imageUploadUrl =
      'https://inferon.in/poc/spotcat/api/StockReport/StockImageUpload.php';

  // Stock image upload — dedicated endpoint
  static const String stockImageUploadUrl =
      'https://inferon.in/poc/spotcat/api/StockReport/StockImageUpload.php';

  // Build display URL for a saved stock image.
  // PHP saves to: crums/stock/YYYY/MM/DD/<fileName>
  static String stockImageUrl(String fileName) {
    return 'https://inferon.in/poc/crums/$fileName';
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // CATEGORY ICON PROXY
  // ─────────────────────────────────────────────────────────────────────────────
  // Category icon proxy — same pattern as packingImageProxyUrl.
  // The proxy relays the request through the server to avoid CORS / auth issues.
  static String categoryImageProxyUrl(String categoryId) {
    final encoded = Uri.encodeComponent(categoryId);
    return 'https://ni.nativer.in/ac/gamma/crista/api/ProductCategory/category_image_proxy.php?category_id=$encoded';
  }

  // Dedicated category icon upload endpoint
  static const String categoryIconUploadUrl =
      'https://ni.nativer.in/ac/gamma/crista/api/Product/UploadCategory.php';

  // Standalone proxy — bypasses CORS without touching WEB_API.php
  static String stockImageProxyUrl(String fileName) {
    final clean = fileName.replaceAll('\\', '/');
    final encoded = Uri.encodeComponent(clean);
    return 'https://ni.nativer.in/ac/gamma/crista/api/StockReport/stock_image_proxy.php?image_path=$encoded';
  }

  // Packing image proxy — same pattern as stockImageProxyUrl.
  // PHP saves packing images to: crums/packing/YYYY/MM/DD/<fileName>
  // The proxy relays the request through the server to avoid CORS / auth issues.
  static String packingImageProxyUrl(String fileName) {
    final clean = fileName.replaceAll('\\', '/');
    final encoded = Uri.encodeComponent(clean);
    return 'https://ni.nativer.in/ac/gamma/crista/api/Packing/packing_image_proxy.php?image_path=$encoded';
  }

  // Purchase QC image proxy — same pattern as packingImageProxyUrl.
  // Handles purchase item photos, bill photos, and QC photos alike — they're
  // all just relative paths (e.g. "purchase/YYYY/MM/DD/<fileName>") returned
  // by get_purchase_qc_list, and the proxy relays the request through the
  // server to avoid CORS / auth issues.
  static String purchaseImageProxyUrl(String fileName) {
    final clean = fileName.replaceAll('\\', '/');
    final encoded = Uri.encodeComponent(clean);
    return 'https://ni.nativer.in/ac/gamma/crista/api/Purchase/purchase_image_proxy.php?image_path=$encoded';
  }

  // Shop logo proxy — same pattern as purchaseImageProxyUrl.
  // [logoPath] is the `logo` value from get_shops_list, e.g.
  // "uploads/shops/VELN_00000177/logo/VELN_00000177.jpeg"
  static String shopLogoProxyUrl(String logoPath) {
    final clean = logoPath.replaceAll('\\', '/');
    final encoded = Uri.encodeComponent(clean);
    return 'https://ni.nativer.in/ac/gamma/crista/api/Shops/get_shop_logo.php?image_path=$encoded';
  }

  // Shop banner and document proxies — same idea as the logo proxy.
  static String shopBannerProxyUrl(String path) =>
      _shopProxyUrl('get_shop_banner.php', path);

  static String shopDocumentProxyUrl(String path) =>
      _shopProxyUrl('get_shop_document.php', path);

  // Accepts a relative path or a full mobility URL.
  static String _shopProxyUrl(String script, String path) {
    const mobilityBase = 'https://ni.nativer.in/ac/gamma/mobility/';
    var clean = path.replaceAll('\\', '/');
    if (clean.startsWith(mobilityBase)) {
      clean = clean.substring(mobilityBase.length);
    }
    final encoded = Uri.encodeComponent(clean);
    return 'https://ni.nativer.in/ac/gamma/crista/api/Shops/$script?image_path=$encoded';
  }

  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  // ── GLOBAL SESSION-EXPIRY REDIRECT ───────────────────────────────────────
  // Uses the app-level navigatorKey — no Flutter UI imports needed here.
  // The login screen reads 'session_expired' from SharedPreferences and
  // shows a banner itself, keeping ApiService free of widget dependencies.
  Future<void> _redirectToLogin() async {
    // Flag so LoginScreen can show "Session expired" message on arrival
    await _prefs.setBool('session_expired', true);

    // pushNamedAndRemoveUntil clears the entire back-stack so the user
    // cannot press Back to return to a screen with stale/empty data.
    navigatorKey.currentState?.pushNamedAndRemoveUntil(
      '/login',
          (route) => false,
    );
  }

  // firebase
  Future<String> getFcmToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _prefs.setString('fcm_token', token);
        print('🔥 FCM token fetched: ${token.substring(0, 20)}...');
        return token;
      }
    } catch (e) {
      print('⚠️ Failed to fetch FCM token: $e');
    }
    return await _prefs.getString('fcm_token') ?? '';
  }
  // ============ AUTHENTICATION METHODS ============

  Future<Map<String, String>> getAuthContext() async {
    final employeeId = await _prefs.getString('employee_id') ?? '';
    final bearerToken = await _prefs.getString('bearer_token') ?? '';
    final employeeName = await _prefs.getString('employee_name') ?? '';
    final employeeDesignation =
        await _prefs.getString('employee_designation') ?? '';

    final maskedToken =
    bearerToken.isEmpty
        ? '(none)'
        : '••••${bearerToken.substring(bearerToken.length > 8 ? bearerToken.length - 8 : 0)}';
    print('🔐 Auth Context - Employee ID: $employeeId');
    print('🔐 Auth Context - Bearer Token: $maskedToken');
    print('🔐 Auth Context - Employee Name: $employeeName');

    return {
      'employee_id': employeeId,
      'bearer_token': bearerToken,
      'employee_name': employeeName,
      'employee_designation': employeeDesignation,
    };
  }

  /// ✅ UPDATE isLoggedIn() TO USE AppPrefs
  Future<bool> isLoggedIn() async {
    return await AppPrefs.isLoggedIn();
  }

  /// ✅ UPDATE getEmployeeProfile() TO USE AppPrefs
  Future<Map<String, dynamic>> getEmployeeProfile() async {
    final data = await AppPrefs.getEmployeeData();
    return {
      'name': data['employee_name'] ?? '',
      'email': data['employee_email'] ?? '',
      'designation': data['employee_designation'] ?? '',
      'employee_id': data['employee_id'] ?? '',
      'is_super_admin': await AppPrefs.getBoolean('is_super_admin'),
      'is_admin': await AppPrefs.getBoolean('is_admin'),
      // 'hyviun' | 'velon' | '' — saved at login, updated by the toggle
      'current_business_type':
      await _prefs.getString('current_business_type') ?? '',
    };
  }

  /// Persists the employee's current business type locally so the Hyviun /
  /// Velon toggle shows the right value after an app restart.
  Future<void> saveCurrentBusinessType(String businessType) async {
    await _prefs.setString('current_business_type', businessType);
  }

  Future<void> saveSession({
    required String employeeId,
    required String bearerToken,
    required String employeeName,
    String employeeEmail = '',
    String employeeDesignation = '',
    String tokenExpiry = '',
    bool isSuperAdmin = false,
    bool isAdmin = false,
    String currentBusinessType = '',
  }) async {
    await _prefs.setString('employee_id', employeeId);
    await _prefs.setString('bearer_token', bearerToken);
    await _prefs.setString('token_expiry', tokenExpiry);
    await _prefs.setString('employee_name', employeeName);
    await _prefs.setString('employee_email', employeeEmail);
    await _prefs.setString('employee_designation', employeeDesignation);
    await _prefs.setBool('is_super_admin', isSuperAdmin);
    await _prefs.setBool('is_admin', isAdmin); // ← ADD THIS LINE (if missing)
    await _prefs.setBool('is_logged_in', true);
    await _prefs.setString('current_business_type', currentBusinessType);

    print('💾 Session saved - Business Type: $currentBusinessType');
    print('💾 Session saved - Employee ID: $employeeId');
    print(
      '💾 Session saved - Bearer Token: ${bearerToken.isEmpty ? "(none)" : "received"}',
    );
    print('💾 Session saved - Token Expiry: $tokenExpiry');
    print('💾 Session saved - Employee Name: $employeeName');
    print('💾 Session saved - Employee Email: $employeeEmail');
    print('💾 Session saved - Designation: $employeeDesignation');
    print('💾 Session saved - Super Admin: $isSuperAdmin');
    print('💾 Session saved - Admin: $isAdmin'); // ← ADD THIS LINE
  }
  // ============ ACTIVE MODULES / ACCESS CONTROL ============

  /// Fetches accessible modules for the logged-in employee from the API
  /// and persists them to SharedPreferences.
  /// Call this immediately after a successful login.
  Future<List<String>> fetchAndSaveActiveModules() async {
    try {
      final authContext = await getAuthContext();
      final employeeId = authContext['employee_id'] ?? '';

      // vcon must include employee_id so the server knows which employee
      // to look up — matching the required format:
      // { "redir": {...}, "acon": { "employee_id": "..." }, "vcon": { "employee_id": "..." } }
      // (auth itself is carried in the Authorization: Bearer header, not acon)
      final response = await callApi(
        requestTag: 'user_management',
        vcon: {'employee_id': employeeId},
        requireAuth: true,
      );
      final content = response['content'];
      if (content != null && content['error'] == false) {
        final modules = List<String>.from(content['active_modules'] ?? []);
        // Persist as a comma-separated string
        await _prefs.setString('active_modules', modules.join(','));
        print('✅ Active modules saved: ${modules.length} modules');
        return modules;
      }
    } catch (e) {
      print('❌ Failed to fetch active modules: $e');
    }
    return [];
  }

  /// Returns the cached list of active modules from SharedPreferences.
  Future<List<String>> getActiveModules() async {
    final raw = await _prefs.getString('active_modules') ?? '';
    if (raw.isEmpty) return [];
    return raw.split(',');
  }

  /// Returns true if the given module tag is in the user's active modules.
  Future<bool> hasAccess(String moduleTag) async {
    final modules = await getActiveModules();
    return modules.contains(moduleTag);
  }

  // ============ B2O ACCESS (driven by config.php -> B2O_ACCESS) ============

  /// Loads the B2O access map ({required_role: {hyviun: admin, velon: superadmin},
  /// role_rank: {...}}) defined in config.php. Cached in prefs; pass
  /// [forceRefresh] to re-fetch. Returns an empty map if it cannot be loaded.
  Future<Map<String, dynamic>> getB2OAccessConfig({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final raw = await _prefs.getString('b2o_access_config') ?? '';
      if (raw.isNotEmpty) {
        try {
          return Map<String, dynamic>.from(jsonDecode(raw));
        } catch (_) {}
      }
    }
    try {
      final response = await callApi(
        requestTag: 'b2o_access',
        vcon: {},
        requireAuth: true,
      );
      final content = response['content'];
      if (content != null && content['error'] == false) {
        final cfg = Map<String, dynamic>.from(content['b2o_access'] ?? {});
        if (cfg.isNotEmpty) {
          await _prefs.setString('b2o_access_config', jsonEncode(cfg));
          return cfg;
        }
      }
    } catch (e) {
      print('❌ Failed to fetch B2O access config: $e');
    }
    return {};
  }

  /// True when the logged-in employee may approve / place B2O pre-orders for
  /// their CURRENT business type, per the map in config.php. No role names are
  /// hardcoded here. Missing config / unknown business type -> false.
  Future<bool> hasB2OAccess({String? businessType}) async {
    final cfg = await getB2OAccessConfig();
    final required =
        (cfg['required_role'] as Map?)?.cast<String, dynamic>() ?? {};
    final rank = (cfg['role_rank'] as Map?)?.cast<String, dynamic>() ?? {};
    if (required.isEmpty || rank.isEmpty) return false;

    final bt =
    (businessType ?? await _prefs.getString('current_business_type') ?? '')
        .trim()
        .toLowerCase();
    final neededRole = required[bt]?.toString();
    if (neededRole == null || !rank.containsKey(neededRole)) return false;

    final isSuperAdmin = await AppPrefs.getBoolean('is_super_admin');
    final isAdmin = await AppPrefs.getBoolean('is_admin');
    final has =
    isSuperAdmin
        ? (rank['superadmin'] as num? ?? 0)
        : (isAdmin ? (rank['admin'] as num? ?? 0) : 0);
    return has >= (rank[neededRole] as num);
  }

  /// Clears active modules on logout.
  Future<void> clearActiveModules() async {
    await _prefs.remove('active_modules');
    await _prefs.remove('b2o_access_config');
  }

  /// Get full employee profile from session (used by the sidebar)

  // ============ LOGIN API ============
  /// Two ways to log in (the server picks the flow from what is sent):
  ///  • Google flow  → pass [email] + [googleIdToken] (no password)
  ///    (server verifies the token, then checks employee_profile.employee_mail_id)
  ///  • Mobile flow  → pass [mobileNumber] + [password] (legacy, still works)
  /// [password] is optional and is only sent when provided.
  Future<Map<String, dynamic>> login({
    String? mobileNumber,
    String? email,
    String? googleIdToken,
    String? password,
  }) async {
    final isEmailLogin = email != null && email.trim().isNotEmpty;
    print('📞 Attempting login for: ${isEmailLogin ? email : mobileNumber}');

    // 🔥 Fetch FCM token before building the request
    final fcmToken = await getFcmToken();
    print('🔥 FCM token included: ${fcmToken.isNotEmpty ? "yes" : "no"}');

    final vcon = <String, dynamic>{
      if (isEmailLogin) ...{
        'email': email!.trim().toLowerCase(),
        'google_id_token': googleIdToken ?? '',
      } else
        'mobile_number': mobileNumber ?? '',
      if (password != null && password.isNotEmpty) 'password': password,
      'platform': 'my_nativer', // ← matches your backend spec
      'fcm_token': fcmToken, // ← the actual token string
    };

    final response = await callApi(
      requestTag: 'staff_login',
      vcon: vcon,
      requireAuth: false,
    );

    final content = response['content'];
    print('📦 Login response content: $content');

    if (content != null && content['error'] == false) {
      final employeeId = content['employee_id']?.toString() ?? '';
      final bearerToken = content['bearer_token']?.toString() ?? '';
      final tokenExpiry = content['token_expiry']?.toString() ?? '';
      final employeeName = content['employee_name']?.toString() ?? '';
      final employeeEmail =
          content['employee_mail_id']?.toString() ??
              content['employee_email']?.toString() ??
              '';
      final employeeDesignation =
          content['designation_name']?.toString() ??
              content['designation']?.toString() ??
              content['employee_designation']?.toString() ??
              '';
      final roleAccess =
          (content['role_access'] as Map<String, dynamic>?) ?? {};
      final isSuperAdmin = roleAccess['super_admin'] == true;
      final isAdmin = roleAccess['admin'] == true;
      final currentBusinessType =
          content['current_business_type']?.toString().trim().toLowerCase() ??
              '';

      print('✅ Login successful - Employee ID: $employeeId');

      if (employeeId.isNotEmpty && bearerToken.isNotEmpty) {
        await saveSession(
          employeeId: employeeId,
          bearerToken: bearerToken,
          employeeName: employeeName,
          employeeEmail: employeeEmail,
          employeeDesignation: employeeDesignation,
          tokenExpiry: tokenExpiry,
          isSuperAdmin: isSuperAdmin,
          isAdmin: isAdmin,
          currentBusinessType: currentBusinessType,
        );
        await fetchAndSaveActiveModules();
        await getB2OAccessConfig(forceRefresh: true);
        print('✅ Session saved + modules loaded');
      }
    } else {
      print('❌ Login failed: ${content?['message']}');
    }

    return response;
  }

  // Add these methods to ApiService class in api_service.dart

  // ============ REVENUE DASHBOARD API ============

  Future<Map<String, dynamic>> getRevenueDashboard() async {
    final response = await callApi(
      requestTag: 'get_revenue',
      vcon: {},
      requireAuth: true,
    );
    return response;
  }

  /// Add page visit log
  Future<void> addLogs(Map<String, dynamic> vcon) async {
    try {
      await callApi(requestTag: 'add_logs', vcon: vcon, requireAuth: true);
    } catch (e) {
      // Silently fail
    }
  }

  /// Logout - Clear all local session data
  Future<void> logout() async {
    await AppPrefs.clearAll();
    print('🚪 Logged out - Session cleared');
  }
  // ============ WEB LOGOUT API ============

  // lib/services/api_service.dart

  // Replace your existing logoutWeb method with this:

  Future<Map<String, dynamic>> logoutWeb() async {
    print('🚪 Logging out...');

    // Make sure we have auth context before calling
    final authContext = await getAuthContext();
    print('📤 Logout Auth Context: $authContext');

    // Even if auth context is empty, we should still try to logout
    // But let's pass whatever we have

    final response = await callApi(
      requestTag: 'staff_logout_web',
      vcon: {}, // Empty vcon is fine
      requireAuth: true, // This will include aкон
    );

    print('📥 Logout response: $response');

    // Clear local session regardless of API response
    // This ensures user is logged out locally even if API fails
    await logout(); // Call existing logout method to clear prefs

    return response;
  }
  // In the callApi method, add special handling for logout:

  Future<Map<String, dynamic>> callApi({
    required String requestTag,
    required Map<String, dynamic> vcon,
    String forType = 'web',
    bool requireAuth = true,
  }) async {
    Map<String, dynamic> requestBody = {
      'redir': {'for': forType, 'request': requestTag},
      'vcon': vcon,
    };

    final headers = <String, String>{'Content-Type': 'application/json'};

    if (requireAuth) {
      final authContext = await getAuthContext();
      final bearerToken = authContext['bearer_token'] ?? '';

      if (authContext['employee_id']?.isNotEmpty == true &&
          bearerToken.isNotEmpty) {
        // Bearer token is sent both ways: as the standard Authorization
        // header, AND inside acon.bearer_token — WEB_API.php actually reads
        // it from acon (see the working staff_login → delivery_person_task
        // Postman flow), so leaving it out of acon is what was producing
        // "Missing authentication token! Please Login Again!" on every call
        // despite the header being attached correctly.
        headers['Authorization'] = 'Bearer $bearerToken';
        requestBody['acon'] = {
          'employee_id': authContext['employee_id'],
          'employee_name': authContext['employee_name'],
          'bearer_token': bearerToken,
        };
        print('🔐 Bearer token attached for $requestTag');
      } else if (requestTag != 'staff_logout_web') {
        // Only warn for non-logout requests
        print('⚠️ Warning: No valid auth context for $requestTag');
      }
    }

    print('📤 API Call: $requestTag');
    print('📤 Request Body: ${jsonEncode(requestBody)}');

    try {
      final response = await http.post(
        Uri.parse(baseUrl),
        headers: headers,
        body: jsonEncode(requestBody),
      );

      print('📥 Response Status: ${response.statusCode}');
      print('📥 Response Body: ${response.body}');

      // Parse the response body for ALL status codes.
      // The server returns a proper JSON body (with error + message) even on
      // 4xx responses (e.g. 402 for pending balance). Throwing "HTTP Error: 4xx"
      // before reading the body discards that message, so we always decode first.
      final data = jsonDecode(response.body);

      // ── AUTH EXPIRY DETECTION ──────────────────────────────────────────
      // Any response with error:true and a message indicating the token/
      // session is no longer valid means the server rejected it (e.g.
      // expired after 24hrs, or logged in elsewhere invalidated it). We
      // clear local storage and redirect to /login globally via
      // navigatorKey — no per-screen handling needed anywhere in the app.
      if (requestTag != 'staff_logout_web' &&
          data['content']?['error'] == true) {
        final msg =
        ((data['content']['message'] ?? '') as String).toLowerCase();
        final isAuthExpired =
            msg.contains('session expired') ||
                msg.contains('token expired') ||
                msg.contains('invalid token') ||
                msg.contains('missing authentication token') ||
                msg.contains('please login again');
        if (isAuthExpired) {
          await logout(); // wipe local session
          await _redirectToLogin(); // global redirect — works from any screen
          throw const SessionExpiredException();
        }
        // For non-session errors (e.g. 402 pending balance), return the full
        // response so the calling screen can read content['message'] itself.
        return data;
      }

      // For unexpected HTTP errors with no parseable body, throw as before.
      if (response.statusCode != 200 && data['content'] == null) {
        throw Exception('HTTP Error: ${response.statusCode}');
      }

      return data;
    } catch (e) {
      print('❌ API Error: $e');
      // For logout, don't rethrow - just return a response
      if (requestTag == 'staff_logout_web') {
        return {
          'content': {'error': false, 'message': 'Logged out locally'},
        };
      }
      rethrow;
    }
  }
  // Add these methods to ApiService class

  // ============ CLUSTER LIST API ============

  Future<List<Map<String, dynamic>>> getClusterList() async {
    final response = await callApi(
      requestTag: 'get_cluster_list',
      vcon: {},
      requireAuth: true,
    );

    final clusters = response['content']?['clusters'] as List? ?? [];
    return clusters.map((c) => Map<String, dynamic>.from(c)).toList();
  }

  // ============ ALERT USER LIST API ============

  Future<Map<String, dynamic>> getAlertUserList({
    int page = 1,
    int perPage = 25,
    String? search,
    String? clusterId,
    bool? isActive,
    bool? hasFcm,
    List<int>? customerGroups,
    List<String>? subscriptionTiers,
    List<String>? packageTiers,
    double? minBalance,
    double? maxBalance,
    String? userRole,
    String? billingType,
    int? subscriptionBalanceDays,
    int? packageBalanceDays,
  }) async {
    final vcon = {
      'page': page,
      'per_page': perPage,
      'pass': 'both',
      'user_ids': [],
      if (search != null && search.isNotEmpty) 'search': search,
      if (clusterId != null && clusterId.isNotEmpty) 'cluster_id': [clusterId],
      if (isActive != null) 'is_active': isActive ? 1 : 0,
      if (hasFcm != null) 'has_fcm': hasFcm,
      if (customerGroups != null && customerGroups.isNotEmpty)
        'customer_group': customerGroups,
      if (subscriptionTiers != null && subscriptionTiers.isNotEmpty)
        'subscription_tier': subscriptionTiers,
      if (packageTiers != null && packageTiers.isNotEmpty)
        'package_tier': packageTiers,
      if (billingType != null) 'billing_type': billingType,
      if (minBalance != null) 'min_balance': minBalance,
      if (maxBalance != null) 'max_balance': maxBalance,
      if (userRole != null && userRole.isNotEmpty) 'user_role': userRole,
      if (subscriptionBalanceDays != null)
        'subscription_balance_days': subscriptionBalanceDays,
      if (packageBalanceDays != null)
        'package_balance_days': packageBalanceDays,
    };

    final response = await callApi(
      requestTag: 'user_alert_list',
      vcon: vcon,
      requireAuth: true,
    );

    return {
      'data': response['content']?['data'] as List? ?? [],
      'pagination': response['content']?['pagination'] as Map? ?? {},
    };
  }
  // combo //

  /// get_supplier_latest_products -> the recent products this supplier has
  /// been billed for, so they can be re-added to a new purchase with a
  /// single tap. The backend has been observed returning either a list of
  /// entries under a plural key (e.g. 'latest_purchases') — each shaped like
  /// {latest_purchase: {...}, quick_store_product: {...}} — or, for
  /// suppliers with only one prior product, a single top-level
  /// 'latest_purchase' + 'quick_store_product' pair. This normalizes either
  /// shape into a flat list of product maps compatible with _addProduct /
  /// _PurchaseLineItem (category_id, category_name, unit_id, unit,
  /// product_id, product_name), plus the last qty/rate so the purchase
  /// form can be prefilled.
  Future<List<Map<String, dynamic>>> getSupplierLatestProducts(
      String supplierId,
      ) async {
    final response = await callApi(
      requestTag: 'get_supplier_latest_products',
      vcon: {'supplier_id': supplierId},
      requireAuth: true,
    );
    final content = response['content'];
    if (content == null || content['error'] == true) return [];

    List<dynamic> rawEntries;
    final listCandidate =
        content['latest_purchases'] ??
            content['recent_purchases'] ??
            content['products'];
    if (listCandidate is List) {
      rawEntries = listCandidate;
    } else if (content['latest_purchase'] is Map) {
      rawEntries = [
        {
          'latest_purchase': content['latest_purchase'],
          'quick_store_product': content['quick_store_product'],
        },
      ];
    } else {
      rawEntries = [];
    }

    final normalized =
    rawEntries
        .map<Map<String, dynamic>>((raw) {
      final entry =
      raw is Map
          ? Map<String, dynamic>.from(raw)
          : <String, dynamic>{};
      final purchase =
      entry['latest_purchase'] is Map
          ? Map<String, dynamic>.from(entry['latest_purchase'])
          : entry;
      final catalog =
      entry['quick_store_product'] is Map
          ? Map<String, dynamic>.from(entry['quick_store_product'])
          : <String, dynamic>{};

      return <String, dynamic>{
        'product_id':
        (catalog['product_id'] ?? purchase['product_id'] ?? '')
            .toString(),
        'product_name':
        (catalog['product_name'] ??
            catalog['display_name'] ??
            purchase['product_name'] ??
            '')
            .toString(),
        'category_id':
        (catalog['category_id'] ??
            purchase['product_category_id'] ??
            '')
            .toString(),
        'category_name':
        (catalog['category_name'] ??
            purchase['product_category_name'] ??
            '')
            .toString(),
        'unit_id':
        (catalog['unit_id'] ?? purchase['unit_id'] ?? '')
            .toString(),
        'unit':
        (catalog['unit'] ?? purchase['unit_name'] ?? '').toString(),
        'last_qty': purchase['qty']?.toString() ?? '',
        'last_rate': purchase['rate']?.toString() ?? '',
        'last_price': purchase['calculated_price']?.toString() ?? '',
        'last_bill_date': purchase['bill_date']?.toString() ?? '',
      };
    })
        .where((m) => (m['product_id'] as String).isNotEmpty)
        .toList();

    // De-dupe by product_id in case the same product appears more than once
    // across entries (e.g. multiple bills for the same item).
    final seen = <String>{};
    final result = <Map<String, dynamic>>[];
    for (final m in normalized) {
      final id = m['product_id'] as String;
      if (seen.add(id)) result.add(m);
    }
    return result;
  }

  // ============ USER ALERT NOTIFICATION API ============

  Future<Map<String, dynamic>> sendUserAlertNotification({
    required List<String> userIds,
    required String sentById,
    required String sentByName,
  }) async {
    final vcon = {
      'user_ids': userIds,
      'pass': 'both',
      'sent_by_id': sentById,
      'sent_by_name': sentByName,
    };

    final response = await callApi(
      requestTag: 'user_alert_notification',
      vcon: vcon,
      requireAuth: true,
    );

    return response;
  }

  // ============ NOTIFICATION DASHBOARD APIs ============
  // Note: notification_dashboard returns { "error": false, "data": {...} }
  // directly at the top level — NOT wrapped under "content" like other APIs.

  /// Overview stats — total notifications, open rates, FCM/Email breakdown
  Future<Map<String, dynamic>> getNotificationOverview({
    required String dateFrom,
    required String dateTo,
    String categoryType = '',
    String sentById = '',
  }) async {
    final response = await callApi(
      requestTag: 'notification_dashboard',
      vcon: {
        'view': 'overview',
        'date_from': dateFrom,
        'date_to': dateTo,
        if (categoryType.isNotEmpty) 'category_type': categoryType,
        if (sentById.isNotEmpty) 'sent_by_id': sentById,
      },
      requireAuth: true,
    );
    return response['data'] ?? response['content']?['data'] ?? {};
  }

  /// Paginated notification list
  Future<Map<String, dynamic>> getNotificationList({
    required String dateFrom,
    required String dateTo,
    int page = 1,
    int perPage = 20,
    String categoryType = '',
    String sentById = '',
  }) async {
    final response = await callApi(
      requestTag: 'notification_dashboard',
      vcon: {
        'view': 'notification_list',
        'date_from': dateFrom,
        'date_to': dateTo,
        'page': page,
        'per_page': perPage,
        if (categoryType.isNotEmpty) 'category_type': categoryType,
        if (sentById.isNotEmpty) 'sent_by_id': sentById,
      },
      requireAuth: true,
    );
    return response['data'] ?? response['content']?['data'] ?? {};
  }

  /// Per-user notification detail
  Future<Map<String, dynamic>> getUserNotificationDetail({
    required String userId,
    required String dateFrom,
    required String dateTo,
  }) async {
    final response = await callApi(
      requestTag: 'notification_dashboard',
      vcon: {
        'view': 'user_detail',
        'user_id': userId,
        'date_from': dateFrom,
        'date_to': dateTo,
      },
      requireAuth: true,
    );
    return response['data'] ?? response['content']?['data'] ?? {};
  }

  // ============ USER DROPDOWN API ============

  /// Flat list of all users for autocomplete/search
  /// Response: { "content": { "users": [{ "user_id": "TFMU_...", "first_name": "..." }] } }
  Future<List<Map<String, dynamic>>> getUserDropdownList() async {
    final response = await callApi(
      requestTag: 'user_dropdown_list',
      vcon: {},
      requireAuth: true,
    );
    final users = response['content']?['users'] as List? ?? [];
    return users.map((u) => Map<String, dynamic>.from(u as Map)).toList();
  }
  // ============ CUSTOMER APIs ============

  Future<CustomerResponse> getCustomers({
    required int page,
    required int limit,
    String search = '',
    FilterState? filters,
  }) async {
    final vcon = {
      'page': page,
      'limit': limit,
      'search': search,
      ...?filters?.toJson(),
    };

    final response = await callApi(requestTag: 'get_user_filter', vcon: vcon);
    return CustomerResponse.fromJson(response['content']);
  }

  // ============ CATEGORY APIs ============

  Future<List<Category>> getCategories() async {
    final response = await callApi(
      requestTag: 'get_product_category_list',
      vcon: {},
    );
    final List<dynamic> categories =
        response['content']['product_category'] ?? [];
    return categories.map((json) => Category.fromJson(json)).toList();
  }

  Future<Map<String, dynamic>> getProductCategoryList({
    String statusFilter = 'all',
  }) async {
    final response = await callApi(
      requestTag: 'get_product_category_list',
      vcon: {'status_filter': statusFilter},
      requireAuth: true,
    );
    return response;
  }

  // ============ PRODUCT APIs ============

  Future<List<Product>> getSPUProducts({
    String? currentDate,
    String? categoryId,
  }) async {
    final response = await callApi(
      requestTag: 'get_spu',
      vcon: {
        'current_date':
        currentDate ?? DateTime.now().toIso8601String().split('T')[0],
      },
    );

    List<dynamic> products = response['content']['spu_list'] ?? [];
    if (categoryId != null && categoryId.isNotEmpty) {
      products =
          products
              .where((p) => p['category_id']?.toString() == categoryId)
              .toList();
    }
    return products.map((json) => Product.fromJson(json)).toList();
  }

  Future<List<OfferProduct>> getOfferProducts({
    String? startDate,
    String? categoryId,
  }) async {
    final response = await callApi(
      requestTag: 'get_offer_list',
      vcon: {
        'start_date':
        startDate ?? DateTime.now().toIso8601String().split('T')[0],
      },
    );

    List<dynamic> offers = response['content']['offers_list'] ?? [];
    if (categoryId != null && categoryId.isNotEmpty) {
      offers =
          offers
              .where((o) => o['category_id']?.toString() == categoryId)
              .toList();
    }
    return offers.map((json) => OfferProduct.fromJson(json)).toList();
  }

  // ============ TEAMS & CLUSTERS APIs ============

  Future<List<Team>> getTeams() async {
    final response = await callApi(
      requestTag: 'get_team',
      vcon: {
        'page': 1,
        'limit': 1000,
        'sort_by': 'team_name',
        'sort_order': 'ASC',
      },
    );
    final List<dynamic> teams = response['content']['teams'] ?? [];
    return teams.map((json) => Team.fromJson(json)).toList();
  }

  Future<List<Cluster>> getClusters() async {
    final response = await callApi(
      requestTag: 'get_clusters',
      vcon: {'page': 1, 'limit': 1000, 'sort_by': 'name', 'sort_order': 'ASC'},
    );
    final List<dynamic> clusters = response['content']['data'] ?? [];
    return clusters.map((json) => Cluster.fromJson(json)).toList();
  }

  Future<List<Product>> getAllProducts() async {
    final response = await callApi(
      requestTag: 'get_product_dropdown_list',
      vcon: {},
    );
    final List<dynamic> products = response['content']['products'] ?? [];
    return products
        .map(
          (json) => Product(
        spuId: json['product_id']?.toString() ?? '',
        productId: json['product_id']?.toString() ?? '',
        name: json['product_name'] ?? '',
      ),
    )
        .toList();
  }

  // ============ SAVED FILTERS APIs ============

  Future<List<SavedFilter>> getSavedFilters() async {
    final response = await callApi(
      requestTag: 'get_saved_filter',
      vcon: {'page_name': 'user_frequency'},
    );
    final List<dynamic> filters = response['content']['data'] ?? [];
    return filters.map((json) => SavedFilter.fromJson(json)).toList();
  }

  Future<void> saveFilter(String name, FilterState filters) async {
    await callApi(
      requestTag: 'save_filter',
      vcon: {
        'filter_name': name,
        'page_name': 'user_frequency',
        'filter_data': filters.toJson(),
      },
    );
  }

  Future<void> deleteFilter(String filterId) async {
    await callApi(requestTag: 'delete_filter', vcon: {'filter_id': filterId});
  }

  // ============ NOTIFICATION APIs ============

  Future<void> sendNotification(NotificationData notification) async {
    await callApi(
      requestTag: 'push_notification',
      vcon: {
        'notifications': [notification.toJson()],
      },
    );
  }
  // ===============Image allownace uplaod =============//

  // Inside ApiService class - add these constants
  static const String allowanceImageUploadUrl =
      'https://inferon.in/poc/spotcat/api/Allowance/AllowanceImageUpload.php';

  static String allowanceImageProxyUrl(String fileName) {
    final clean = fileName.replaceAll('\\', '/');
    final encoded = Uri.encodeComponent(clean);
    return 'https://ni.nativer.in/ac/gamma/crista/api/Purchase/purchase_image_proxy.php?image_path=$encoded';
  }

  // ── ALLOWANCE APIs ──────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getAllowance({
    String? fromDate,
    String? toDate,
    String? dcmType,
    String? taskName,
    String? session,
    int? approved,
  }) async {
    final vcon = <String, dynamic>{};
    if (fromDate != null && fromDate.isNotEmpty) vcon['from_date'] = fromDate;
    if (toDate != null && toDate.isNotEmpty) vcon['to_date'] = toDate;
    if (dcmType != null && dcmType.isNotEmpty) vcon['dcm_type'] = dcmType;
    if (taskName != null && taskName.isNotEmpty) vcon['task_name'] = taskName;
    if (session != null && session.isNotEmpty) vcon['session'] = session;
    if (approved != null) vcon['approved'] = approved;

    final response = await callApi(
      requestTag: 'get_allowance',
      vcon: vcon,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  Future<Map<String, dynamic>> createAllowance(
      Map<String, dynamic> vcon,
      ) async {
    final response = await callApi(
      requestTag: 'create_allowance',
      vcon: vcon,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  Future<List<Map<String, dynamic>>> getVehicleList() async {
    final response = await callApi(
      requestTag: 'get_vehicle_list',
      vcon: {},
      requireAuth: true,
    );
    // CHANGE: 'vehicles' → 'data'
    final list = response['content']?['data'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> getEmployeesForAllowance() async {
    final response = await callApi(
      requestTag: 'get_employees',
      vcon: {},
      requireAuth: true,
    );
    final list = response['content']?['data'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> getPurchaseLines() async {
    final response = await callApi(
      requestTag: 'get_purchase_cluster',
      vcon: {},
      requireAuth: true,
    );
    final list = response['content']?['data'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> getDeliveryClusters() async {
    final response = await callApi(
      requestTag: 'get_clusters',
      vcon: {},
      requireAuth: true,
    );
    final list = response['content']?['data'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<String> uploadAllowanceImage(
      List<int> imageBytes,
      String fileName,
      ) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(allowanceImageUploadUrl),
    );
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    print('📤 Allowance image upload → fileName: $fileName');
    print(
      '📤 Allowance image upload → fileSize: ${imageBytes.length ~/ 1024} KB',
    );

    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();

    print('📥 Allowance image upload → status: ${streamed.statusCode}');
    print('📥 Allowance image upload → body: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception(
        'Allowance image upload HTTP error: ${streamed.statusCode}',
      );
    }

    final jsonStart = responseData.indexOf('{');
    final jsonEnd = responseData.lastIndexOf('}') + 1;
    final cleanJson =
    (jsonStart >= 0 && jsonEnd > jsonStart)
        ? responseData.substring(jsonStart, jsonEnd)
        : responseData;

    final jsonData = jsonDecode(cleanJson);
    if (jsonData['error'] == true) {
      throw Exception(jsonData['message'] ?? 'Allowance image upload failed');
    }

    final saved = (jsonData['fileName'] as String?)?.trim();
    if (saved == null || saved.isEmpty) {
      throw Exception('Server did not return a fileName for allowance image');
    }
    print('✅ Allowance image upload → saved fileName: $saved');
    return saved;
  }
  // ============ IMAGE UPLOAD ============
  // 👇 FIXED: Using live server URL

  Future<String> uploadImage(List<int> imageBytes, String fileName) async {
    var request = http.MultipartRequest(
      'POST',
      Uri.parse(imageUploadUrl), // Now using the correct live URL
    );

    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    try {
      final response = await request.send();
      if (response.statusCode == 200) {
        final responseData = await response.stream.bytesToString();
        final jsonData = jsonDecode(responseData);
        if (jsonData['error'] == true) {
          throw Exception(jsonData['message'] ?? 'Upload failed');
        }
        // Use filename returned by PHP (may differ if duplicate was renamed)
        return (jsonData['fileName'] as String?) ?? fileName;
      } else {
        throw Exception('Upload failed: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ Image upload error: $e');
      rethrow; // Let caller handle — don't silently swallow upload failures
    }
  }

  // ============ STOCK IMAGE UPLOAD ============
  // Dedicated method for StockEntryScreen.
  // Calls StockImageUpload.php and returns the ACTUAL fileName from PHP response.
  Future<String> uploadStockImage(List<int> imageBytes, String fileName) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(stockImageUploadUrl),
    );
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();

    print('📤 Stock image upload response: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception('Image upload HTTP error: ${streamed.statusCode}');
    }

    final jsonData = jsonDecode(responseData);
    if (jsonData['error'] == true) {
      throw Exception(jsonData['message'] ?? 'Image upload failed');
    }

    // PHP returns the actual saved fileName (may be renamed if duplicate)
    final saved = (jsonData['fileName'] as String?)?.trim();
    if (saved == null || saved.isEmpty) {
      throw Exception('PHP did not return a fileName');
    }
    return saved;
  }

  // Add these methods to ApiService class in api_service.dart

  // lib/services/api_service.dart - Add/Update these methods
  Future<Map<String, dynamic>> getUserMetricsThree() async {
    final response = await callApi(
      requestTag: 'get_user_metrics_three',
      vcon: {},
      requireAuth: true,
    );
    // Return the FULL response so we can access both analytics and other data
    return response;
  }

  Future<Map<String, dynamic>> getUserMetrics() async {
    final response = await callApi(
      requestTag: 'get_user_metrics',
      vcon: {},
      requireAuth: true,
    );
    // Return the FULL response
    return response;
  }

  // ============ NATO STAT API ============
  // Use the correct API tag from your routing.php
  Future<Map<String, dynamic>> getNatoStat() async {
    final response = await callApi(
      requestTag: 'natostat',
      vcon: {},
      requireAuth: true,
    );
    // Return the FULL response, not just content
    return response;
  }

  // Alternative: Use sales_stat if natostat doesn't work
  Future<Map<String, dynamic>> getSalesStat() async {
    final response = await callApi(
      requestTag: 'sales_stat',
      vcon: {},
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  // ============ DAILY REPORT API ============

  Future<Map<String, dynamic>> getDailyReport() async {
    final response = await callApi(
      requestTag: 'get_daily_report',
      vcon: {},
      requireAuth: true,
      // heavy DB query needs extra time
    );
    return response;
  }

  // ============ VELOSTAT (VELON PRODUCT SUMMARY) API ============

  /// Overall totals + date-wise created/updated counts for VELN_ shops,
  /// shop products and velon product details.
  /// [fromDate] / [toDate] must be 'YYYY-MM-DD'.
  /// Returns the `content` map: { error, message, filters, report }.
  Future<Map<String, dynamic>> getVelonProductSummary({
    required String fromDate,
    required String toDate,
  }) async {
    final response = await callApi(
      requestTag: 'velon_product_summary',
      vcon: {'from_date': fromDate, 'to_date': toDate},
      requireAuth: true,
    );
    final content = response['content'];
    if (content is Map) return Map<String, dynamic>.from(content);
    return {'error': true, 'message': 'Invalid response from server'};
  }
  // ============ SALES DETAILS API ============

  Future<Map<String, dynamic>> getSalesDetails(String userId) async {
    final response = await callApi(
      requestTag: 'get_crm_user_sales_details',
      vcon: {'user_id': userId},
    );
    return response['content']?['data'] ?? {};
  }

  // ============ CRM CALL LOG APIs ============

  /// Fetch call log history for a user.
  /// Mirrors PHP: redir.request = 'get_call_logs', vcon.user_id
  Future<Map<String, dynamic>> getCallLogs(String userId) async {
    final response = await callApi(
      requestTag: 'get_call_logs',
      vcon: {'user_id': userId},
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  // ============ EMPLOYEE APIs ============

  Future<List<Map<String, dynamic>>> getEmployees() async {
    final response = await callApi(
      requestTag: 'get_employees',
      vcon: {'app': 'base_access', 'is_web_console': 'true'},
      requireAuth: true,
    );

    final data = response['content']?['data'] as List? ?? [];
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// Delivery-eligible staff (Delivery Executive / Delivery and Operation,
  /// per `designation_filter` in the response) — used to power the
  /// "Assign Delivery Person" autocomplete on the live order detail screen.
  /// Only `active == "1"` employees are returned by the server.
  Future<List<Map<String, dynamic>>> getDeliveryEmployeeList() async {
    final response = await callApi(
      requestTag: 'delivery_employee_list',
      vcon: {},
      requireAuth: true,
    );

    final content = response['content'] as Map<String, dynamic>? ?? {};
    if (content['error'] == true) {
      throw Exception(
        content['message'] ?? 'Failed to load delivery employees',
      );
    }

    final data = content['employees'] as List? ?? [];
    return data
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((e) => '${e['active'] ?? '1'}' == '1')
        .toList();
  }

  Future<Map<String, dynamic>> getAllTaskReport({
    required String fromDate,
    required String toDate,
  }) async {
    final response = await callApi(
      requestTag: 'all_task_report',
      vcon: {'from_date': fromDate, 'to_date': toDate},
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  // Flattens a nested map into PHP-style form data keys
  // e.g. {'redir': {'for': 'web'}} → {'redir[for]': 'web'}
  Map<String, String> _flattenToFormData(
      Map<String, dynamic> map, [
        String prefix = '',
      ]) {
    final result = <String, String>{};
    map.forEach((key, value) {
      final fullKey = prefix.isEmpty ? key : '$prefix[$key]';
      if (value is Map<String, dynamic>) {
        result.addAll(_flattenToFormData(value, fullKey));
      } else if (value is List) {
        for (int i = 0; i < value.length; i++) {
          final item = value[i];
          if (item is Map<String, dynamic>) {
            result.addAll(_flattenToFormData(item, '$fullKey[$i]'));
          } else {
            result['$fullKey[$i]'] = item.toString();
          }
        }
      } else {
        result[fullKey] = value.toString();
      }
    });
    return result;
  }

  /// Add a new call log entry.
  /// Mirrors PHP: redir.request = 'add_crm_call_logs', vcon = form data
  Future<Map<String, dynamic>> addCallLog(Map<String, dynamic> data) async {
    final response = await callApi(
      requestTag: 'add_crm_call_logs',
      vcon: data,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }
  // lib/services/api_service.dart

  /// Logout - Clear token on server and local
  Future<Map<String, dynamic>> logoutEmployee() async {
    print('🚪 Logging out employee...');

    try {
      // Get saved token using AppPrefs
      final token = await AppPrefs.getBearerToken();
      final employeeId = await AppPrefs.getString('employee_id');

      // Call logout API with token
      final response = await callApi(
        requestTag: 'staff_logout_web',
        vcon: {'token': token ?? '', 'employee_id': employeeId ?? ''},
        requireAuth: false, // No auth required for logout
      );

      print('📥 Logout response: $response');

      // Always clear local storage
      await _clearLocalSession();

      return response;
    } catch (e) {
      print('❌ Logout error: $e');
      // Even if API fails, clear local storage
      await _clearLocalSession();
      rethrow;
    }
  }

  /// Clear local session data
  Future<void> _clearLocalSession() async {
    // ✅ USE AppPrefs.clearAll() instead of direct SharedPreferences
    await AppPrefs.clearAll();
    print('✅ Local session cleared');
  }
  // ============ EMPLOYEE BULK REPORT (Yesterday Task Snapshot) ============

  /// Fetches the logged-in employee's task report for a given date.
  /// Used by the Home screen to show yesterday's performance snapshot.
  Future<Map<String, dynamic>> getEmployeeBulkReport({
    required String employeeId,
    required String fromDate,
    required String toDate,
  }) async {
    final response = await callApi(
      requestTag: 'get_employee_bulk_report',
      vcon: {
        'employee_id': employeeId,
        'from_date': fromDate,
        'to_date': toDate,
      },
      requireAuth: true,
    );
    return response['content'] ?? {};
  }
  //modifier admin //
  // ─────────────────────────────────────────────────────────────────────────────
  // MODIFIER ADMIN APIs
  // Paste this block inside the ApiService class in api_service.dart,
  // just after the existing PACKING APIs section (around line 1121).
  // ─────────────────────────────────────────────────────────────────────────────

  // ============ MODIFIER ADMIN APIs ============

  /// Fetch paginated modifier list.
  ///
  /// [page]          page number (1-based)
  /// [perPage]       records per page (default 5)
  /// [search]        optional search string (modifier name / type)
  /// [statusFilter]  'active' | 'inactive' — omit key for all
  Future<Map<String, dynamic>> getModifierAdminList({
    int page = 1,
    int perPage = 5,
    String? search,
    String? statusFilter,
  }) async {
    final vcon = <String, dynamic>{'page': page, 'per_page': perPage};
    if (search != null && search.isNotEmpty) vcon['search'] = search;
    if (statusFilter != null && statusFilter.isNotEmpty)
      vcon['status_filter'] = statusFilter;

    final response = await callApi(
      requestTag: 'get_modifier_admin_list',
      vcon: vcon,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// Add a new modifier.
  ///
  /// Required vcon fields:
  ///   modifier_name, modifier_type, description, price, unit,
  ///   added_staff_id, added_staff_name
  Future<Map<String, dynamic>> addModifierAdmin(
      Map<String, dynamic> data,
      ) async {
    final response = await callApi(
      requestTag: 'add_modifier_admin',
      vcon: data,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// Update an existing modifier.
  ///
  /// Required vcon fields:
  ///   modifier_id + same fields as addModifierAdmin
  Future<Map<String, dynamic>> updateModifierAdmin(
      Map<String, dynamic> data,
      ) async {
    final response = await callApi(
      requestTag: 'update_modifier_admin',
      vcon: data,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// Toggle a modifier's active state.
  ///
  /// [modifierId] the ID to toggle
  /// [isActive]   true = enable, false = disable
  Future<Map<String, dynamic>> toggleModifierAdmin({
    required String modifierId,
    required bool isActive,
  }) async {
    final response = await callApi(
      requestTag: 'toggle_modifier_admin',
      vcon: {'modifier_id': modifierId, 'is_active': isActive ? '1' : '0'},
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// Delete a modifier permanently.
  ///
  /// [modifierId] the modifier to delete
  Future<Map<String, dynamic>> deleteModifierAdmin({
    required String modifierId,
  }) async {
    final response = await callApi(
      requestTag: 'delete_modifier_admin',
      vcon: {'modifier_id': modifierId},
      requireAuth: true,
    );
    return response['content'] ?? {};
  }
  // ============ CHANGE LOG APPROVER APIs ============

  /// Fetch change log history for approver.
  /// Mirrors PHP: redir.request = 'get_change_log_approver_history'
  /// vcon: { change_log_date, change_log_noon, page, per_page }
  Future<Map<String, dynamic>> getChangeLogApproverHistory({
    required String changeLogDate,
    required String changeLogNoon,
    int page = 1,
    int perPage = 20,
    String categoryType = 'Milk',
    String search = '',
  }) async {
    final response = await callApi(
      requestTag: 'get_change_log_approver_history',
      vcon: {
        'change_log_date': changeLogDate,
        'change_log_noon': changeLogNoon,
        'page': page,
        'per_page': perPage,
        'category_type': categoryType,
        if (search.isNotEmpty) 'search': search,
      },
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// Approve or Cancel a change log item.
  /// Mirrors PHP: redir.request = 'update_change_log_approver'
  Future<Map<String, dynamic>> updateChangeLogApprover({
    required Map<String, dynamic> vcon,
  }) async {
    final response = await callApi(
      requestTag: 'update_change_log_approver',
      vcon: vcon,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// Update qty / packet fields for a milk change log item.
  /// Mirrors PHP: redir.request = 'update_change_log'
  /// vcon: { change_log_id, user_id, user_name, product_category_id,
  ///          product_category_name, product_id, product_name,
  ///          requested_qty, qty, packet_quarter, packet_half, packet_full,
  ///          status, added_staff_id, added_staff_name }
  Future<Map<String, dynamic>> updateChangeLog({
    required Map<String, dynamic> vcon,
  }) async {
    final response = await callApi(
      requestTag: 'update_change_log',
      vcon: vcon,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }
  //

  // ============ BANNER APIs ============
  // ─────────────────────────────────────────────────────────────────────────────
  // BANNER MANAGEMENT APIs - Direct calls to PHP files
  // These methods bypass WEB_API.php and call the PHP files directly
  // ─────────────────────────────────────────────────────────────────────────────

  /// Fetches banners directly from GetBanner.php
  Future<Map<String, dynamic>> getBannersDirect() async {
    try {
      final url =
          'https://ni.nativer.in/ac/gamma/crista/api/Product/GetBanner.php?t=${DateTime.now().millisecondsSinceEpoch}';

      final response = await http.get(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );

      print('📥 GetBanner Response Status: ${response.statusCode}');
      print('📥 GetBanner Response Body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {'content': data};
      } else {
        throw Exception('HTTP Error: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ GetBanner Error: $e');
      rethrow;
    }
  }

  //// expense photo upload
  // ── Expense Bill Image Upload ──────────────────────────────────────────
  static const String expenseBillImageUploadUrl =
      'https://inferon.in/poc/spotcat/api/Expense/ExpenseImageUpload.php';

  /// Direct URL of a saved expense bill: https://inferon.in/poc/crums/<image_name>
  static String expenseImageUrl(String imageName) {
    return 'https://inferon.in/poc/crums/$imageName';
  }

  /// Proxy URL for displaying an expense bill (same pattern as the stock /
  /// product icons). [imagePath] is the image_path returned in the expense
  /// response. NOTE: reuses purchase_image_proxy.php (like allowanceImageProxyUrl)
  /// — swap the script name here if a dedicated expense proxy is created.
  static String expenseImageProxyUrl(String imagePath) {
    final clean = imagePath.replaceAll('\\', '/');
    final encoded = Uri.encodeComponent(clean);
    return 'https://ni.nativer.in/ac/gamma/crista/api/Purchase/purchase_image_proxy.php?image_path=$encoded';
  }

  Future<String> uploadExpenseBillImage(
      List<int> imageBytes,
      String fileName,
      ) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(expenseBillImageUploadUrl),
    );
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    print('📤 Expense Bill upload → fileName: $fileName');
    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();
    print('📥 Expense Bill upload → status: ${streamed.statusCode}');
    print('📥 Expense Bill upload → body: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception('Expense Bill upload HTTP error: ${streamed.statusCode}');
    }

    final jsonStart = responseData.indexOf('{');
    final jsonEnd = responseData.lastIndexOf('}') + 1;
    final cleanJson =
    (jsonStart >= 0 && jsonEnd > jsonStart)
        ? responseData.substring(jsonStart, jsonEnd)
        : responseData;

    final jsonData = jsonDecode(cleanJson);
    if (jsonData['error'] == true) {
      throw Exception(
        jsonData['message'] ?? 'Expense Bill image upload failed',
      );
    }

    final saved = (jsonData['fileName'] as String?)?.trim();
    if (saved == null || saved.isEmpty) {
      throw Exception('PHP did not return a fileName for expense bill image');
    }
    return saved;
  }

  /// Reorder banners - Direct call to ReorderBanner.php
  Future<Map<String, dynamic>> reorderBannersDirect(
      List<Map<String, dynamic>> orderData,
      ) async {
    try {
      final url =
          'https://ni.nativer.in/ac/gamma/crista/api/Product/ReorderBanner.php';

      final response = await http.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({'order': orderData}),
      );

      print('📥 ReorderBanner Response Status: ${response.statusCode}');
      print('📥 ReorderBanner Response Body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {'content': data};
      } else {
        throw Exception('HTTP Error: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ ReorderBanner Error: $e');
      rethrow;
    }
  }

  /// Delete a banner - Direct call to DeleteBanner.php
  Future<Map<String, dynamic>> deleteBannerDirect(String filename) async {
    try {
      final url =
          'https://ni.nativer.in/ac/gamma/crista/api/Product/DeleteBanner.php';

      // Use FormData as per the PHP file expects
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.fields['filename'] = filename;

      final response = await request.send();
      final responseBody = await response.stream.bytesToString();

      print('📥 DeleteBanner Response Status: ${response.statusCode}');
      print('📥 DeleteBanner Response Body: $responseBody');

      if (response.statusCode == 200) {
        final data = jsonDecode(responseBody);
        return {'content': data};
      } else {
        throw Exception('HTTP Error: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ DeleteBanner Error: $e');
      rethrow;
    }
  }

  /// Rename a banner - Direct call to RenameBanner.php
  Future<Map<String, dynamic>> renameBannerDirect(
      String oldName,
      String newName,
      ) async {
    try {
      final url =
          'https://ni.nativer.in/ac/gamma/crista/api/Product/RenameBanner.php';

      // Use FormData as per the PHP file expects
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.fields['oldName'] = oldName;
      request.fields['newName'] = newName;

      final response = await request.send();
      final responseBody = await response.stream.bytesToString();

      print('📥 RenameBanner Response Status: ${response.statusCode}');
      print('📥 RenameBanner Response Body: $responseBody');

      if (response.statusCode == 200) {
        final data = jsonDecode(responseBody);
        return {'content': data};
      } else {
        throw Exception('HTTP Error: ${response.statusCode}');
      }
    } catch (e) {
      print('❌ RenameBanner Error: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateProductCategoryStatus({
    required String categoryId,
    required bool enable,
  }) async {
    final response = await callApi(
      requestTag: 'update_product_category_status',
      vcon: {'category_id': categoryId, 'status': enable ? 'true' : 'false'},
      requireAuth: true,
    );
    return response;
  }
  // lib/services/api_service.dart

  // Add this method alongside the existing image proxy methods

  /// Product icon proxy — same pattern as packingImageProxyUrl.
  /// PHP saves product icons to: mobility/products/<productId>.jpg
  /// The proxy relays the request through the server to avoid CORS / auth issues.
  static String productIconProxyUrl(String productId, {String? extension}) {
    final ext = extension ?? 'png';
    final imagePath = 'products/$productId.$ext';
    final encoded = Uri.encodeComponent(imagePath);
    return 'https://ni.nativer.in/ac/gamma/crista/api/Product/product_icon_proxy.php?image_path=$encoded';
  }

  // Dedicated product icon upload endpoint
  static const String productIconUploadUrl =
      'https://ni.nativer.in/ac/gamma/crista/api/Product/UploadIcon.php';

  // ── Package icon proxy — mirrors productIconProxyUrl, but points at the
  // dedicated package proxy endpoint.
  // PHP saves package icons to: mobility/products/<productId>.<ext>
  // (same physical folder as product icons — only the proxy script differs).
  // The proxy relays the request through the server to avoid CORS / auth issues.
  static String packageIconProxyUrl(String productId, {String? extension}) {
    final ext = extension ?? 'jpg';
    final imagePath = 'package/$productId.$ext';
    final encoded = Uri.encodeComponent(imagePath);
    return 'https://ni.nativer.in/ac/gamma/crista/api/Product/'
        'product_icon_proxy.php?image_path=$encoded';
  }

  /// Upload a product icon to UploadIcon.php.
  ///
  /// Mirrors the Postman request — POSTs multipart/form-data with:
  ///   product_id    → the plain product id (PID_01245) — never PID_01245_2
  ///                   (the slot is carried only by the image file name)
  ///   employee_id   → logged-in employee (from session)
  ///   employee_name → logged-in employee name (from session)
  ///   image         → the image file (PNG), with its own original file name
  ///   product_image_name → ONLY when replacing an existing icon: that icon's
  ///                   current name from `product_image` (e.g. PID_01245_2,
  ///                   no extension). Omitted when the slot is empty.
  ///
  /// Throws on HTTP error or if the server returns error=true.
  Future<void> uploadProductIcon(
      String productId,
      List<int> imageBytes,
      String fileName, {
        String? productImageName,
      }) async {
    final authContext = await getAuthContext();

    final request = http.MultipartRequest(
      'POST',
      Uri.parse(productIconUploadUrl),
    );
    request.fields['product_id'] = productId;
    request.fields['employee_id'] = authContext['employee_id'] ?? '';
    request.fields['employee_name'] = authContext['employee_name'] ?? '';
    if (productImageName != null && productImageName.isNotEmpty) {
      request.fields['product_image_name'] = productImageName;
    }
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    print('📤 Icon upload → productId: $productId');
    print(
      '📤 Icon upload → product_image_name: ${productImageName ?? '(new)'}',
    );
    print(
      '📤 Icon upload → employee: ${authContext['employee_id']} / ${authContext['employee_name']}',
    );
    print('📤 Icon upload → fileName: $fileName');
    print('📤 Icon upload → fileSize: ${imageBytes.length ~/ 1024} KB');

    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();

    print('📥 Icon upload → HTTP status: ${streamed.statusCode}');
    print('📥 Icon upload → Raw response: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception('Icon upload HTTP error: ${streamed.statusCode}');
    }

    // Strip any stray PHP notices/warnings before JSON
    final jsonStart = responseData.indexOf('{');
    final jsonEnd = responseData.lastIndexOf('}') + 1;
    final cleanJson =
    (jsonStart >= 0 && jsonEnd > jsonStart)
        ? responseData.substring(jsonStart, jsonEnd)
        : responseData;

    print('📥 Icon upload → Clean JSON: $cleanJson');

    final jsonData = jsonDecode(cleanJson);
    if (jsonData['error'] == true || jsonData['error'] == 1) {
      throw Exception(jsonData['message'] ?? 'Icon upload failed');
    }

    print('✅ Icon upload → success for productId: $productId');
  }

  // ============ PRODUCT AUDIO + VIDEO ============
  static const String productAudioVideoUpdateUrl =
      'https://ni.nativer.in/ac/gamma/crista/api/Product/product_audio_video_update.php';

  /// Upload / update a product's audio file and video URLs.
  ///
  /// multipart/form-data, same keys as the working Postman request:
  ///   vcon[product_id]     → product id
  ///   vcon[product_name]   → product name
  ///   vcon[product_video]  → JSON array string of video URLs
  ///   vcon[remove_audio]   → '1' only when the user removed the saved audio
  ///   acon[employee_id]    → logged-in employee id
  ///   acon[employee_name]  → logged-in employee name
  ///   product_audio[]      → audio file (only when a new one was picked)
  ///
  /// Throws on HTTP error or if the server returns content.error = true.
  Future<void> uploadProductAudioVideo({
    required String productId,
    required String productName,
    List<int>? audioBytes,
    String? audioFileName,
    required List<String> videoUrls,
    bool removeAudio = false,
  }) async {
    final auth = await getAuthContext();

    final request = http.MultipartRequest(
      'POST',
      Uri.parse(productAudioVideoUpdateUrl),
    );
    request.fields['vcon[product_id]'] = productId;
    request.fields['vcon[product_name]'] = productName;
    request.fields['vcon[product_video]'] = jsonEncode(videoUrls);
    if (removeAudio && audioBytes == null) {
      request.fields['vcon[remove_audio]'] = '1';
    }
    request.fields['acon[employee_id]'] = auth['employee_id'] ?? '';
    request.fields['acon[employee_name]'] = auth['employee_name'] ?? '';

    if (audioBytes != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'product_audio[]',
          audioBytes,
          filename: audioFileName ?? 'audio.mp3',
        ),
      );
    }

    print('📤 AV upload → productId: $productId ($productName)');
    print(
      '📤 AV upload → employee: ${auth['employee_id']} / ${auth['employee_name']}',
    );
    print(
      '📤 AV upload → audio: ${audioFileName ?? '-'} '
          '(${audioBytes == null ? 0 : audioBytes.length ~/ 1024} KB)',
    );
    print('📤 AV upload → videos: ${videoUrls.length}');

    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();

    print('📥 AV upload → HTTP status: ${streamed.statusCode}');
    print('📥 AV upload → Raw response: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception('Audio/Video upload HTTP error: ${streamed.statusCode}');
    }

    // Strip any stray PHP notices/warnings before JSON
    final jsonStart = responseData.indexOf('{');
    final jsonEnd = responseData.lastIndexOf('}') + 1;
    final cleanJson =
    (jsonStart >= 0 && jsonEnd > jsonStart)
        ? responseData.substring(jsonStart, jsonEnd)
        : responseData;

    final jsonData = jsonDecode(cleanJson);
    // Response shape: { "acon": {...}, "content": { "error": false, ... } }
    final content =
    (jsonData is Map && jsonData['content'] is Map)
        ? jsonData['content']
        : jsonData;
    if (content['error'] == true || content['error'] == 1) {
      throw Exception(content['message'] ?? 'Audio/Video upload failed');
    }
    print('✅ AV upload → success for productId: $productId');
  }

  // ============ UPLOAD CATEGORY ICON ============

  Future<bool> uploadCategoryIcon({
    required String categoryId,
    required String filePath,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(categoryIconUploadUrl),
    );
    request.fields['category_id'] = categoryId;
    request.files.add(await http.MultipartFile.fromPath('image', filePath));

    print('📤 Category icon upload → URL: $categoryIconUploadUrl');
    print('📤 Category icon upload → category_id: $categoryId');

    final streamed = await request.send();
    final responseBody = await streamed.stream.bytesToString();

    print('📥 Category icon upload → HTTP status: ${streamed.statusCode}');
    print('📥 Category icon upload → Raw response: $responseBody');

    if (streamed.statusCode != 200) {
      throw Exception(
        'Category icon upload HTTP error: ${streamed.statusCode} | Response: $responseBody',
      );
    }

    final jsonStart = responseBody.indexOf('{');
    final jsonEnd = responseBody.lastIndexOf('}') + 1;
    final cleanJson =
    (jsonStart >= 0 && jsonEnd > jsonStart)
        ? responseBody.substring(jsonStart, jsonEnd)
        : responseBody;

    final jsonData = jsonDecode(cleanJson);
    if (jsonData['error'] == true) {
      throw Exception(jsonData['message'] ?? 'Category icon upload failed');
    }

    return true;
  }

  // Dedicated banner upload endpoint — mirrors JS: ../../api/Product/UploadBanner.php
  static const String bannerUploadUrl =
      'https://ni.nativer.in/ac/gamma/crista/api/Product/UploadBanner.php';

  // Velon business-type banners use their own upload endpoint.
  static const String velonBannerUploadUrl =
      'https://ni.nativer.in/ac/gamma/crista/api/velon_banner_management/velon_banner_upload.php';

  /// Upload a product banner to UploadBanner.php.
  ///
  /// Mirrors the PHP/JS uploadBannerBtn handler — POSTs multipart with:
  ///   image         → the image file bytes
  ///   type          → 'spu' or 'offer'
  ///   id            → spu_id or offer_id
  ///   product_id    → the product's ID
  ///   employee_id   → from session
  ///   employee_name → from session
  ///
  /// Throws on HTTP error or if the server returns error=true.
  Future<void> uploadProductBanner({
    required String productId,
    required String type, // 'spu' or 'offer'
    required String id, // spu_id or offer_id
    required List<int> imageBytes,
    required String fileName,
    String businessType = 'hyviun', // 'hyviun' → old path, 'velon' → velon path
  }) async {
    final authContext = await getAuthContext();

    final isVelon = businessType.trim().toLowerCase() == 'velon';
    final uploadUrl = isVelon ? velonBannerUploadUrl : bannerUploadUrl;
    print('📤 Banner upload → businessType: $businessType | URL: $uploadUrl');

    final request = http.MultipartRequest('POST', Uri.parse(uploadUrl));
    request.fields['product_id'] = productId;
    request.fields['type'] = type;
    request.fields['id'] = id;
    request.fields['employee_id'] = authContext['employee_id'] ?? '';
    request.fields['employee_name'] = authContext['employee_name'] ?? '';
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    print('📤 Banner upload → productId: $productId');
    print('📤 Banner upload → type: $type | id: $id');
    print('📤 Banner upload → fileName: $fileName');
    print('📤 Banner upload → fileSize: ${imageBytes.length ~/ 1024} KB');

    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();

    print('📥 Banner upload → HTTP status: ${streamed.statusCode}');
    print('📥 Banner upload → Raw response: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception('Banner upload HTTP error: ${streamed.statusCode}');
    }

    // Strip any stray PHP notices/warnings before JSON
    final jsonStart = responseData.indexOf('{');
    final jsonEnd = responseData.lastIndexOf('}') + 1;
    final cleanJson =
    (jsonStart >= 0 && jsonEnd > jsonStart)
        ? responseData.substring(jsonStart, jsonEnd)
        : responseData;

    print('📥 Banner upload → Clean JSON: $cleanJson');

    final jsonData = jsonDecode(cleanJson);
    if (jsonData['error'] == true || jsonData['error'] == 1) {
      throw Exception(jsonData['message'] ?? 'Banner upload failed');
    }

    print('✅ Banner upload → success for productId: $productId, type: $type');
  }

  // ============ PACKAGE ICON / BANNER UPLOAD ============
  // Same request shape as uploadProductIcon / uploadProductBanner — only the
  // endpoint path differs (…/api/Package/ instead of …/api/Product/).

  // Dedicated package icon upload endpoint
  static const String packageIconUploadUrl =
      'https://ni.nativer.in/ac/gamma/crista/api/package/UploadIcon.php';

  // Dedicated package banner upload endpoint
  static const String packageBannerUploadUrl =
      'https://ni.nativer.in/ac/gamma/crista/api/package/UploadBanner.php';

  /// Strips stray PHP notices/warnings around the JSON body.
  String _cleanUploadJson(String raw) {
    final jsonStart = raw.indexOf('{');
    final jsonEnd = raw.lastIndexOf('}') + 1;
    return (jsonStart >= 0 && jsonEnd > jsonStart)
        ? raw.substring(jsonStart, jsonEnd)
        : raw;
  }

  /// Upload a package icon to Package/UploadIcon.php.
  ///
  /// POSTs multipart with:
  ///   image      → the image file bytes
  ///   product_id → the package's product ID
  ///
  /// Throws on HTTP error or if the server returns error=true.
  Future<void> uploadPackageIcon(
      String productId,
      List<int> imageBytes,
      String fileName,
      ) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(packageIconUploadUrl),
    );
    request.fields['product_id'] = productId;
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    print('📤 Package icon upload → URL: $packageIconUploadUrl');
    print('📤 Package icon upload → productId: $productId');
    print('📤 Package icon upload → fileName: $fileName');
    print('📤 Package icon upload → fileSize: ${imageBytes.length ~/ 1024} KB');

    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();

    print('📥 Package icon upload → HTTP status: ${streamed.statusCode}');
    print('📥 Package icon upload → Raw response: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception('Package icon upload HTTP error: ${streamed.statusCode}');
    }

    final jsonData = jsonDecode(_cleanUploadJson(responseData));
    if (jsonData['error'] == true || jsonData['error'] == 1) {
      throw Exception(jsonData['message'] ?? 'Package icon upload failed');
    }

    print('✅ Package icon upload → success for productId: $productId');
  }

  /// Upload a package banner to Package/UploadBanner.php.
  ///
  /// POSTs multipart with:
  ///   image         → the image file bytes
  ///   type          → 'spu' or 'offer'
  ///   id            → spu_id or offer_id
  ///   product_id    → the package's product ID
  ///   employee_id   → from session
  ///   employee_name → from session
  ///
  /// Throws on HTTP error or if the server returns error=true.
  Future<void> uploadPackageBanner({
    required String productId,
    required String type, // 'spu' or 'offer'
    required String id, // spu_id or offer_id
    required List<int> imageBytes,
    required String fileName,
  }) async {
    final authContext = await getAuthContext();

    final request = http.MultipartRequest(
      'POST',
      Uri.parse(packageBannerUploadUrl),
    );
    request.fields['product_id'] = productId;
    request.fields['type'] = type;
    request.fields['id'] = id;
    request.fields['employee_id'] = authContext['employee_id'] ?? '';
    request.fields['employee_name'] = authContext['employee_name'] ?? '';
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    print('📤 Package banner upload → URL: $packageBannerUploadUrl');
    print('📤 Package banner upload → productId: $productId');
    print('📤 Package banner upload → type: $type | id: $id');
    print('📤 Package banner upload → fileName: $fileName');
    print(
      '📤 Package banner upload → fileSize: ${imageBytes.length ~/ 1024} KB',
    );

    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();

    print('📥 Package banner upload → HTTP status: ${streamed.statusCode}');
    print('📥 Package banner upload → Raw response: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception(
        'Package banner upload HTTP error: ${streamed.statusCode}',
      );
    }

    final jsonData = jsonDecode(_cleanUploadJson(responseData));
    if (jsonData['error'] == true || jsonData['error'] == 1) {
      throw Exception(jsonData['message'] ?? 'Package banner upload failed');
    }

    print('✅ Package banner upload → success for productId: $productId');
  }

  // ── Banner image proxy — same pattern as packingImageProxyUrl / productIconProxyUrl.
  // PHP serves banner images from: mobility/banner/
  // The proxy relays the request through the server to avoid CORS / auth issues.
  //
  // Also used by Velon banner images (see velonBannerImageUrl below) — the
  // proxy serves the bytes with CORS headers so Image.network works on
  // Flutter web, where the direct static file URL is blocked.
  static String bannerImageProxyUrl(
      String filename, {
        String businessType = 'hyviun', // kept for compatibility — ignored
      }) {
    final clean = filename.split('/').last;
    final encoded = Uri.encodeComponent(clean);
    return 'https://ni.nativer.in/ac/gamma/crista/api/Product/'
        'banner_image_proxy.php?banner_name=$encoded';
  }

  // ── Package banner proxy — packages only. Same idea as bannerImageProxyUrl,
  // but served by the dedicated package endpoint (api/package/...), so package
  // banners never go through the shared Product/banner_image_proxy.php.
  static String packageBannerImageProxyUrl(String filename) {
    final clean = filename.split('/').last;
    final encoded = Uri.encodeComponent(clean);
    return 'https://ni.nativer.in/ac/gamma/crista/api/package/'
        'banner_image_proxy_package.php?banner_name=$encoded';
  }

  // ── GetBannerById — mirrors JS checkBannerExists() / GET GetBannerById.php ──
  // Returns the first banner record if it exists, or null if none found.
  // Throws on HTTP / parse errors.
  //
  // [type]  'spu' or 'offer'
  // [id]    raw ID (with or without SPU_ / OFR_ prefix — stripped here)
  //
  // Response shape (from PHP):
  // ── GetBannerById — mirrors JS checkBannerExists() ──────────────────────────
  Future<Map<String, dynamic>?> getBannerById({
    required String type,
    required String id,
  }) async {
    // Strip SPU_ / OFR_ prefix — mirrors JS
    final cleanId = id.replaceAll(RegExp(r'^(SPU_|OFR_)'), '');
    final cacheBust = DateTime.now().millisecondsSinceEpoch;

    final uri = Uri.parse(
      'https://ni.nativer.in/ac/gamma/crista/api/Product/GetBannerById.php'
          '?id=$cleanId&type=$type&t=$cacheBust',
    );

    print('🔍 getBannerById → GET $uri');

    try {
      // Use the SAME http client with proper headers
      final response = await http
          .get(
        uri,
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      )
          .timeout(const Duration(seconds: 10));

      print('📥 getBannerById → HTTP ${response.statusCode}');
      print('📥 getBannerById → body: ${response.body}');

      if (response.statusCode != 200) {
        throw Exception('getBannerById HTTP error: ${response.statusCode}');
      }

      // Strip any stray PHP notices/HTML before JSON
      final body = response.body;
      final jsonStart = body.indexOf('{');
      final jsonEnd = body.lastIndexOf('}') + 1;
      final cleanJson =
      (jsonStart >= 0 && jsonEnd > jsonStart)
          ? body.substring(jsonStart, jsonEnd)
          : body;

      final data = jsonDecode(cleanJson) as Map<String, dynamic>;

      if (data['success'] == true &&
          data['banners'] is List &&
          (data['banners'] as List).isNotEmpty) {
        final first = (data['banners'] as List).first as Map<String, dynamic>;
        print('✅ getBannerById → found banner: $first');
        return {
          'url': first['url']?.toString() ?? '',
          'filename': first['filename']?.toString() ?? '',
          'priority': first['priority'],
          'clean_id': cleanId,
        };
      }

      print('ℹ️ getBannerById → no banner found for type=$type id=$cleanId');
      return null;
    } on http.ClientException catch (e) {
      print('❌ getBannerById → ClientException: $e');
      // Return null instead of throwing, so the widget shows placeholder
      return null;
    } catch (e) {
      print('❌ getBannerById → error: $e');
      return null;
    }
  }
  // ============ PACKING APIs ============

  // Dedicated packing image upload endpoint
  static const String packingImageUploadUrl =
      'https://inferon.in/poc/spotcat/api/Packing/PackingImageUpload.php';

  // Build display URL for a saved packing image (primary CDN).
  // Use PackingScreen._kPrimaryImageBase / _kFallbackImageBase for display.
  static String packingImageUrl(String fileName) {
    return 'https://inferon.in/poc/crums/$fileName';
  }

  /// Fetch paginated packing history.
  ///
  /// [packingDate]  YYYY-MM-DD
  /// [packingNoon]  'AM' | 'PM'
  /// [page]         page number (1-based)
  /// [perPage]      records per page (default 20)
  /// [search]       optional search string (customer / product name)
  /// [packedFilter] 'packed' | 'unpacked' — omit for all
  Future<Map<String, dynamic>> getPackingHistory({
    required String packingDate,
    required String packingNoon,
    int page = 1,
    int perPage = 20,
    String? search,
    String? packedFilter,
  }) async {
    final vcon = <String, dynamic>{
      'packing_date': packingDate,
      'packing_noon': packingNoon,
      'page': page,
      'per_page': perPage,
    };
    if (search != null && search.isNotEmpty) vcon['search'] = search;
    if (packedFilter != null && packedFilter.isNotEmpty)
      vcon['packed_filter'] = packedFilter;

    final response = await callApi(
      requestTag: 'get_packing_history',
      vcon: vcon,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// Upload a compressed packing image (JPEG bytes) to PackingImageUpload.php.
  ///
  /// [imageBytes]  JPEG-compressed bytes from flutter_image_compress
  /// [fileName]    pre-built filename: CLID_XXXXXXXX_DD_MM_YYYY_PM_name_before_resize.jpg
  ///
  /// Returns the actual [fileName] saved by PHP (may differ if a duplicate was
  /// renamed). Throws on any upload or parse error.
  Future<String> uploadPackingImage(
      List<int> imageBytes,
      String fileName,
      ) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(packingImageUploadUrl),
    );
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    print('📤 Packing upload → URL: $packingImageUploadUrl');
    print('📤 Packing upload → fileName: $fileName');
    print('📤 Packing upload → fileSize: ${imageBytes.length ~/ 1024} KB');

    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();

    print('📥 Packing upload → HTTP status: ${streamed.statusCode}');
    print('📥 Packing upload → Raw response: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception(
        'Packing image upload HTTP error: ${streamed.statusCode} | Response: $responseData',
      );
    }

    // Strip any stray HTML/PHP notices before JSON
    final jsonStart = responseData.indexOf('{');
    final jsonEnd = responseData.lastIndexOf('}') + 1;
    final cleanJson =
    (jsonStart >= 0 && jsonEnd > jsonStart)
        ? responseData.substring(jsonStart, jsonEnd)
        : responseData;

    print('📥 Packing upload → Clean JSON: $cleanJson');

    final jsonData = jsonDecode(cleanJson);
    if (jsonData['error'] == true) {
      throw Exception(jsonData['message'] ?? 'Packing image upload failed');
    }

    final saved = (jsonData['fileName'] as String?)?.trim();
    if (saved == null || saved.isEmpty) {
      throw Exception('PHP did not return a fileName for packing image');
    }
    print('✅ Packing upload → saved fileName: $saved');
    return saved;
  }

  /// Update the packed image filename in the DB.
  ///
  /// Mirrors PHP: redir.request = 'update_packing_image_name'
  /// vcon: { change_log_id, packed_image_name }
  Future<Map<String, dynamic>> updatePackingImageName({
    required String changeLogId,
    required String packedImageName,
  }) async {
    final response = await callApi(
      requestTag: 'update_packing_image_name',
      vcon: {
        'change_log_id': changeLogId,
        'packed_image_name': packedImageName,
      },
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// Update the packed quantity in the DB.
  ///
  /// Mirrors PHP: redir.request = 'update_packing_qty'
  /// [packedQty] is the STORED quantity (already divided by qs_qty).
  /// [packedStaffId]   employee_id of the packing staff
  /// [packedStaffName] name of the packing staff
  Future<Map<String, dynamic>> updatePackingQty({
    required String changeLogId,
    required double packedQty,
    required String packedStaffId,
    required String packedStaffName,
  }) async {
    final response = await callApi(
      requestTag: 'update_packing_qty',
      vcon: {
        'change_log_id': changeLogId,
        'packed_qty': packedQty.toStringAsFixed(6),
        'packed_staff_id': packedStaffId,
        'packed_staff_name': packedStaffName,
      },
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  // ============ USER AUTOCOMPLETE API ============
  // Mirrors PHP: redir.request = 'auto_complete_user_list'
  //              vcon[search_term] = term
  // Response: { error: false, data: [ { user_id, first_name, last_name,
  //             mobile_number, ... }, ... ] }
  Future<List<Map<String, dynamic>>> getUserAutocomplete(String term) async {
    final response = await callApi(
      requestTag: 'auto_complete_user_list',
      vcon: {'search_term': term},
      requireAuth: true,
    );
    // Top-level response shape: { error: false, data: [...] }
    // (not wrapped under "content" like most other APIs)
    final rawData = response['data'] ?? response['content']?['data'];
    if (rawData is List) {
      return rawData.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [];
  }

  // ═════════════════════════════════════════════════════════════════════════
  // PURCHASE MODULE
  // Mirrors PurchaseEntry.php + today_purchase_list.php (redir[for] = 'web').
  // ═════════════════════════════════════════════════════════════════════════

  // Dedicated purchase image upload endpoint (product photos + bill photos)
  static const String purchaseImageUploadUrl =
      'https://inferon.in/poc/spotcat/api/Purchase/PurchaseImageUpload.php';

  // Dedicated purchase QC image upload endpoint — mirrors
  // PurchaseQualityControl.php's saveQualityData(), which posts the quality
  // check photo to this endpoint (separate from the product/bill photo
  // upload endpoint above) before calling update_purchase_qc.
  static const String purchaseQcImageUploadUrl =
      'https://inferon.in/poc/spotcat/api/PurchaseQualityControl/PurchaseQCImageUpload.php';

  /// today_purchase_list — approved purchase requirements for a date,
  /// grouped by supplier. Mirrors the exact vcon shape sent by
  /// today_purchase_list.php's loadPurchaseData().
  ///
  /// Response content shape:
  ///   content.data: [ { supplier_id, supplier_name, total_products,
  ///                      pending_products, total_purchase_value,
  ///                      products: [ { qs_product_id, qs_product_name,
  ///                        product_category_id, product_category_name,
  ///                        approved_qty, unit_id, unit_name, rate, price,
  ///                        purchase_date, pur_req_id, purchase_completed } ] } ]
  ///   content.summary: { total_suppliers, total_products, total_approved_qty,
  ///                       total_price, total_completed_items, total_pending_items }
  Future<Map<String, dynamic>> getTodayPurchaseList({
    required String purchaseDate,
    String isApproved = '1',
    String purchaseCompleted = '0',
  }) async {
    final response = await callApi(
      requestTag: 'today_purchase_list',
      vcon: {
        'purchase_date': purchaseDate,
        'is_approved': isApproved,
        'purchase_completed': purchaseCompleted,
        'group_by_supplier': 'true',
      },
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// get_product_category_list -> content.product_category: [{category_id, category_name}]
  Future<List<Map<String, dynamic>>> getPurchaseCategoryList() async {
    final response = await callApi(
      requestTag: 'get_product_category_list',
      vcon: {},
      requireAuth: true,
    );
    final list = response['content']?['product_category'];
    return list is List ? List<Map<String, dynamic>>.from(list) : [];
  }

  /// get_quick_store_product_list -> content.products:
  /// [{product_id, product_name, category_id, category_name, unit_id, unit}]
  /// Mirrors PurchaseActivity.kt's getQuickStoreProductListRequestObject —
  /// fetches the entire product catalog in one call. Category and unit ride
  /// along on each product record, so PurchaseEntryScreen derives them
  /// straight from the chosen product instead of separate dropdowns.
  ///
  /// [businessType] ('hyviun' | 'velon') filters the catalog server-side via
  /// vcon.business_type. When null/empty no filter is sent (all products).
  Future<List<Map<String, dynamic>>> getQuickStoreProductList({
    String? businessType,
  }) async {
    final bt = businessType?.trim() ?? '';
    final response = await callApi(
      requestTag: 'get_quick_store_product_list',
      vcon: {if (bt.isNotEmpty) 'business_type': bt},
      requireAuth: true,
    );
    final list = response['content']?['products'];
    return list is List ? List<Map<String, dynamic>>.from(list) : [];
  }

  /// get_product_category (products within a category) ->
  /// content.products: [{product_id, product_name, category_id, unit_id, unit}]
  Future<List<Map<String, dynamic>>> getProductsByCategory(
      String categoryId,
      ) async {
    final response = await callApi(
      requestTag: 'get_product_category',
      vcon: {'category_id': categoryId},
      requireAuth: true,
    );
    final list = response['content']?['products'];
    return list is List ? List<Map<String, dynamic>>.from(list) : [];
  }

  /// get_suppliers_list -> content.supplier: [{user_id, first_name, last_name}]
  Future<List<Map<String, dynamic>>> getPurchaseSuppliersList() async {
    final response = await callApi(
      requestTag: 'get_suppliers_list',
      vcon: {},
      requireAuth: true,
    );
    final list = response['content']?['supplier'];
    return list is List ? List<Map<String, dynamic>>.from(list) : [];
  }

  /// get_milk_can_list -> content.milk_can: [{milk_can_id, milk_can_name, milk_can_weight}]
  Future<List<Map<String, dynamic>>> getMilkCanList() async {
    final response = await callApi(
      requestTag: 'get_milk_can_list',
      vcon: {},
      requireAuth: true,
    );
    final list = response['content']?['milk_can'];
    return list is List ? List<Map<String, dynamic>>.from(list) : [];
  }

  /// get_units_list -> content.units: [{unit_id, unit_name}]
  Future<List<Map<String, dynamic>>> getPurchaseUnitsList() async {
    final response = await callApi(
      requestTag: 'get_units_list',
      vcon: {},
      requireAuth: true,
    );
    final list = response['content']?['units'];
    return list is List ? List<Map<String, dynamic>>.from(list) : [];
  }

  /// add_purchase — creates a purchase entry. Pass the fully-built vcon map
  /// (see PurchaseEntryScreen._buildVcon) mirroring PurchaseEntry.php's
  /// form-submit payload exactly (milk vs non-milk fields, image names, etc).
  Future<Map<String, dynamic>> addPurchase(Map<String, dynamic> vcon) async {
    final response = await callApi(
      requestTag: 'add_purchase',
      vcon: vcon,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  // ============ VELON BANNER APIs ============
  // ─────────────────────────────────────────────────────────────────────────
  // Endpoints used by velon_banner_management_ui.php:
  //   • list / rename / delete  → WEB_API.php (via callApi, auth reused)
  //   • upload                  → dedicated velon_banner_upload.php
  //   • display                 → dedicated velon_banner_proxy.php
  //                                (CORS-safe; the direct static folder is
  //                                 blocked by browser CORS on Flutter web)
  //
  // IMPORTANT — response shapes vary:
  //   list   → { "velon_banner": [...] }                    (no "content")
  //   delete → { "error": false, "message": "...", ... }     (no "content")
  //   rename → { "error": false, "message": "...", ... }     (no "content")
  // Every method below unwraps `content` if present and falls back to the
  // top-level map otherwise, so it works regardless of envelope.
  // ─────────────────────────────────────────────────────────────────────────

  /// Direct folder (kept for reference — bypasses CORS only on native,
  /// blocked on Flutter web):
  ///   https://ni.nativer.in/hc/mobility/velon_banner/<file>
  static const String velonBannerImageBaseUrl =
      'https://ni.nativer.in/hc/mobility/velon_banner/';

  /// Dedicated Velon banner proxy — serves the bytes with CORS headers so
  /// Image.network works on Flutter web. Deploy velon_banner_proxy.php
  /// next to banner_image_proxy.php on the server.
  static const String velonBannerProxyUrl =
      'https://ni.nativer.in/ac/gamma/crista/api/Product/'
      'velon_banner_proxy.php';

  /// Build the CORS-safe URL for a Velon banner image.
  /// `Uri.encodeComponent` is required — Velon filenames contain spaces and
  /// parentheses; without encoding `Image.network` throws before any request.
  static String velonBannerImageUrl(String filename) {
    final clean = filename.split('/').last;
    final encoded = Uri.encodeComponent(clean);
    final ts = DateTime.now().millisecondsSinceEpoch;
    return '$velonBannerProxyUrl?banner_name=$encoded&t=$ts';
  }

  /// Some Velon endpoints return `{...}` at the top level, others wrap it in
  /// `{"content": {...}}`. This returns the payload map regardless of shape.
  Map<String, dynamic> _unwrapVelonResponse(Map<String, dynamic> response) {
    final c = response['content'];
    if (c is Map) return Map<String, dynamic>.from(c);
    return Map<String, dynamic>.from(response);
  }

  /// Returns true when the map represents an *error* (any of the truthy
  /// representations the backend sometimes uses). A response that lacks the
  /// key entirely, or has it as false/0/"false"/null, is treated as success.
  bool _isVelonError(Map<String, dynamic> data) {
    final v = data['error'];
    return v == true || v == 1 || v == '1' || v == 'true';
  }

  /// velon_list_banners — returns the list of banner filenames.
  /// Accepts both { velon_banner: [...] } and { content: { velon_banner: [...] } }.
  Future<List<String>> getVelonBannersList() async {
    final response = await callApi(
      requestTag: 'velon_list_banners',
      vcon: {},
      requireAuth: true,
    );

    final data = _unwrapVelonResponse(response);
    if (_isVelonError(data)) {
      throw Exception(data['message'] ?? 'Failed to load Velon banners');
    }
    final list = data['velon_banner'];
    if (list is List) return list.map((e) => e.toString()).toList();
    return [];
  }

  /// velon_rename_banner — renames a banner file server-side.
  /// Returns the unwrapped response map. Check `isVelonResponseError(...)`
  /// on the caller side to decide success vs failure.
  Future<Map<String, dynamic>> renameVelonBanner({
    required String oldName,
    required String newName,
  }) async {
    final response = await callApi(
      requestTag: 'velon_rename_banner',
      vcon: {'old_name': oldName, 'new_name': newName},
      requireAuth: true,
    );
    return _unwrapVelonResponse(response);
  }

  /// velon_delete_banner — deletes a banner file.
  /// Returns the unwrapped response map. Check `isVelonResponseError(...)`
  /// on the caller side to decide success vs failure.
  Future<Map<String, dynamic>> deleteVelonBanner(String fileName) async {
    final response = await callApi(
      requestTag: 'velon_delete_banner',
      vcon: {'file_name': fileName},
      requireAuth: true,
    );
    return _unwrapVelonResponse(response);
  }

  /// velon_banner_upload.php — uploads a new Velon banner (PNG only, ≤ 350 KB
  /// enforced client-side; the server also validates).
  Future<Map<String, dynamic>> uploadVelonBanner({
    required List<int> imageBytes,
    required String fileName,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(velonBannerUploadUrl),
    );
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    print('📤 Velon banner upload → URL: $velonBannerUploadUrl');
    print('📤 Velon banner upload → fileName: $fileName');
    print('📤 Velon banner upload → size: ${imageBytes.length ~/ 1024} KB');

    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();

    print('📥 Velon banner upload → HTTP ${streamed.statusCode}');
    print('📥 Velon banner upload → body: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception('Velon banner upload HTTP error: ${streamed.statusCode}');
    }

    // Strip stray PHP notices around JSON, same pattern as the other uploaders.
    final jsonStart = responseData.indexOf('{');
    final jsonEnd = responseData.lastIndexOf('}') + 1;
    final cleanJson =
    (jsonStart >= 0 && jsonEnd > jsonStart)
        ? responseData.substring(jsonStart, jsonEnd)
        : responseData;

    final jsonData = jsonDecode(cleanJson) as Map<String, dynamic>;
    if (_isVelonError(jsonData)) {
      throw Exception(jsonData['message'] ?? 'Velon banner upload failed');
    }
    print('✅ Velon banner upload → success: ${jsonData['file_name']}');
    return jsonData;
  }

  /// Public helper so screens can inspect a Velon response's success state
  /// without re-implementing the truthy-error logic.
  bool isVelonResponseError(Map<String, dynamic> data) => _isVelonError(data);

  /// get_purchase_requirement — lists purchase requirements for the
  /// Approve Purchase Requirement screen. Pass vcon keys as needed:
  /// from_date, to_date, is_approved (0|1), product_name (search).
  /// content.data.purchase_requirements: [{pur_req_id, qs_product_id,
  /// qs_product_name, product_category_id, product_category_name,
  /// required_qty, approved_qty, created_at, is_approved,
  /// purchase_completed, preorder_summary, preorders}]
  Future<Map<String, dynamic>> getPurchaseRequirements(
      Map<String, dynamic> vcon,
      ) async {
    final response = await callApi(
      requestTag: 'get_purchase_requirement',
      vcon: vcon,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// get_shops_by_product — suppliers who can fulfil a specific product,
  /// used to populate the "Suggested Suppliers" list in the approve modal.
  /// content.data.shops: [{user_id, company_name, user_name, price, moq,
  /// shelf_life, active_till_date, is_price_active, approval_status}]
  /// content.data.product_info: {max_price}
  Future<Map<String, dynamic>> getShopsByProduct(String productId) async {
    final response = await callApi(
      requestTag: 'get_shops_by_product',
      vcon: {'product_id': productId},
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// approve_purchase_requirement — approves (or tops up) a purchase
  /// requirement with a chosen supplier, quantity and rate. Pass vcon:
  /// pur_req_id, approved_qty, supplier_id, supplier_name, rate, price.
  Future<Map<String, dynamic>> approvePurchaseRequirement(
      Map<String, dynamic> vcon,
      ) async {
    final response = await callApi(
      requestTag: 'approve_purchase_requirement',
      vcon: vcon,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// edit_purchase_person — reassigns the purchase person on an existing
  /// purchase requirement without touching qty/rate/supplier/approval
  /// fields. Fails server-side if the requirement is already
  /// purchase_completed. Pass vcon: pur_req_id, assigned_purchase_person_id,
  /// assigned_purchased_person_name, updated_by_id, updated_by_name.
  Future<Map<String, dynamic>> editPurchasePerson(
      Map<String, dynamic> vcon,
      ) async {
    final response = await callApi(
      requestTag: 'edit_purchase_person',
      vcon: vcon,
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  /// Uploads one purchase/bill photo. Mirrors PurchaseEntry.php: the file is
  /// renamed client-side to `<supplierId>_<DD_MM_YYYY>_<AM|PM>_<original>`
  /// *before* calling this, and that same name is what gets stored against
  /// the purchase entry — so the caller should pass that pre-built fileName.
  Future<String> uploadPurchaseImage(
      List<int> imageBytes,
      String fileName,
      ) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(purchaseImageUploadUrl),
    );
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    print('📤 Purchase image upload → fileName: $fileName');
    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();
    print('📥 Purchase image upload → status: ${streamed.statusCode}');
    print('📥 Purchase image upload → body: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception(
        'Purchase image upload HTTP error: ${streamed.statusCode}',
      );
    }

    final jsonStart = responseData.indexOf('{');
    final jsonEnd = responseData.lastIndexOf('}') + 1;
    final cleanJson =
    (jsonStart >= 0 && jsonEnd > jsonStart)
        ? responseData.substring(jsonStart, jsonEnd)
        : responseData;

    final jsonData = jsonDecode(cleanJson);
    if (jsonData['error'] == true) {
      throw Exception(jsonData['message'] ?? 'Purchase image upload failed');
    }

    // Mirrors the PHP UI: always trust our own pre-built fileName over
    // whatever the server echoes back, so it matches what we send to
    // add_purchase.
    return fileName;
  }

  /// Uploads a quality-check photo to the dedicated QC image endpoint.
  /// Mirrors PurchaseQualityControl.php's saveQualityData(): the file is
  /// renamed client-side to `<purchaseId>_<DD_MM_YYYY>_<AM|PM>_<original>`
  /// *before* calling this, and that same name is what gets stored against
  /// the purchase entry via updatePurchaseQc() — so the caller should pass
  /// that pre-built fileName.
  Future<String> uploadPurchaseQcImage(
      List<int> imageBytes,
      String fileName,
      ) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(purchaseQcImageUploadUrl),
    );
    request.files.add(
      http.MultipartFile.fromBytes('image', imageBytes, filename: fileName),
    );

    print('📤 Purchase QC image upload → fileName: $fileName');
    final streamed = await request.send();
    final responseData = await streamed.stream.bytesToString();
    print('📥 Purchase QC image upload → status: ${streamed.statusCode}');
    print('📥 Purchase QC image upload → body: $responseData');

    if (streamed.statusCode != 200) {
      throw Exception(
        'Purchase QC image upload HTTP error: ${streamed.statusCode}',
      );
    }

    final jsonStart = responseData.indexOf('{');
    final jsonEnd = responseData.lastIndexOf('}') + 1;
    final cleanJson =
    (jsonStart >= 0 && jsonEnd > jsonStart)
        ? responseData.substring(jsonStart, jsonEnd)
        : responseData;

    final jsonData = jsonDecode(cleanJson);
    if (jsonData['error'] == true) {
      throw Exception(jsonData['message'] ?? 'Purchase QC image upload failed');
    }

    return fileName;
  }

  /// update_purchase_qc — saves quality-check readings (and/or the QC image
  /// name) against a purchase entry. Mirrors PurchaseQualityControl.php's
  /// saveQualityData(): non-milk products always send zeroed readings, and
  /// the QC image name is only overwritten when a new photo was uploaded
  /// (callers should pass the existing qc_image_name through untouched
  /// otherwise so it isn't cleared server-side).
  Future<Map<String, dynamic>> updatePurchaseQc({
    required String purchaseId,
    required String qcImageName,
    required bool isMilk,
    double fat = 0,
    double snf = 0,
    double degree = 0,
    double waterContent = 0,
    double clr = 0,
  }) async {
    final response = await callApi(
      requestTag: 'update_purchase_qc',
      vcon: {
        'purchase_id': purchaseId,
        'qc_image_name': qcImageName,
        'fat': isMilk ? fat : 0,
        'snf': isMilk ? snf : 0,
        'degree': isMilk ? degree : 0,
        'water_content': isMilk ? waterContent : 0,
        'clr': isMilk ? clr : 0,
      },
      requireAuth: true,
    );
    return response['content'] ?? {};
  }

  // ═════════════════════════════════════════════════════════════════════════
  // SLOT LIST API
  // Used by the Payment Approver screen's slot filter. Returns the list of
  // delivery slots (Early Morning, Morning, Noon, Afternoon, Evening) so the
  // approval list can be narrowed to a specific slot_id (e.g. 'SLT_0002').
  //
  // Request:
  //   redir: { for: 'web', request: 'get_slots' }
  //   vcon:  {}
  //   acon:  { employee_id, session_id }  (attached automatically by callApi)
  //
  // Response content.data:
  //   [{ id, slot_id, slot_name, start_time, end_time,
  //      start_time_formatted, end_time_formatted, created_at, updated_at }]
  // ═════════════════════════════════════════════════════════════════════════
  Future<List<Map<String, dynamic>>> getSlots() async {
    final response = await callApi(
      requestTag: 'get_slots',
      vcon: {},
      requireAuth: true,
    );

    final content =
        (response['content'] as Map?)?.cast<String, dynamic>() ?? {};

    if (content['error'] == true) {
      throw Exception(content['message'] ?? 'Failed to load slots');
    }

    final list = content['data'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
}