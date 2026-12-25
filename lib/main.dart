// lib/main.dart
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'services/api_service.dart';
import 'services/fcm_navigation_services.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GLOBAL NAVIGATOR KEY
// Allows ApiService to redirect to /login from anywhere in the app without
// needing a BuildContext. Any screen that gets a SessionExpiredException will
// automatically be redirected — no per-screen handling needed.
// ─────────────────────────────────────────────────────────────────────────────
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

// ─────────────────────────────────────────────────────────────────────────────
// SAFE FIREBASE INIT
// On Android the google-services plugin already creates the [DEFAULT] app
// natively. Calling initializeApp again can throw [core/duplicate-app], which
// stops main() before runApp() and leaves the app stuck on the splash screen.
// ─────────────────────────────────────────────────────────────────────────────
Future<void> _initFirebase() async {
  if (Firebase.apps.isNotEmpty) return;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') rethrow;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FCM BACKGROUND HANDLER
// Must be a top-level function (outside any class) and annotated with
// @pragma('vm:entry-point') so it isn't stripped in release builds.
// ─────────────────────────────────────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await _initFirebase();
  print('🔔 Background message: ${message.messageId}');
  print('🔔 Title: ${message.notification?.title}');
  print('🔔 Body: ${message.notification?.body}');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ── Initialize Firebase ──────────────────────────────────────────────────
  await _initFirebase();

  // ── FCM setup ────────────────────────────────────────────────────────────
  // Wrapped in try/catch so that a push-notification problem on web
  // (missing service worker, permission blocked, etc.) never prevents the
  // app from starting.
  try {
    // Background handler is NOT supported on web → mobile only
    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );
    }

    // Request notification permission (Android 13+ / iOS / web)
    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // Listen for token refresh so backend stays in sync
    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
      print('🔄 FCM token refreshed: ${newToken.substring(0, 20)}...');
      final prefs = SharedPreferencesAsync();
      await prefs.setString('fcm_token', newToken);
      // Optional: if user is already logged in, you can call an API here
      // to update the token on the backend. Example:
      // await ApiService().updateFcmToken(newToken);
    });

    // Handle foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print('🔔 Foreground message: ${message.notification?.title}');
      print('🔔 Body: ${message.notification?.body}');
      // You can show a snackbar / local notification here if needed
    });

    // Handle notification taps (from background AND terminated states)
    // setupFCMNavigation registers its own onMessageOpenedApp listener and
    // also checks getInitialMessage() for the case where this notification
    // is what launched the app from fully terminated. It navigates straight
    // to LiveOrderDetailScreen using data['guoru_id'] from the FCM payload.
    await setupFCMNavigation(navigatorKey);
  } catch (e) {
    print('⚠️ FCM setup failed: $e');
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  /// Max width of the "phone" shown in the center on web / desktop browsers.
  static const double _phoneWidth = 430;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hyviun Admin',
      navigatorKey: navigatorKey, // ← wire in the global key
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),

      // ── Phone-style layout on web only ────────────────────────────────────
      // Wraps every screen, dialog and bottom sheet, so nothing else changes.
      builder: (context, child) {
        if (!kIsWeb || child == null) return child ?? const SizedBox();

        final mq = MediaQuery.of(context);
        final width = mq.size.width < _phoneWidth ? mq.size.width : _phoneWidth;

        return Container(
          color: const Color(0xFFE0E0E0), // background on left & right sides
          alignment: Alignment.center,
          child: Container(
            width: width,
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 20),
              ],
            ),
            child: MediaQuery(
              // Makes MediaQuery.size.width inside screens return the phone
              // width instead of the full browser width.
              data: mq.copyWith(size: Size(width, mq.size.height)),
              child: ClipRect(child: child),
            ),
          ),
        );
      },

      initialRoute: '/',
      routes: {
        '/': (context) => const AuthWrapper(),
        '/login': (context) => const LoginScreen(),
        '/home': (context) => const HomeScreen(),
      },
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: ApiService().isLoggedIn(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(child: Text('Error: ${snapshot.error}')),
          );
        }
        return snapshot.data == true ? const HomeScreen() : const LoginScreen();
      },
    );
  }
}
