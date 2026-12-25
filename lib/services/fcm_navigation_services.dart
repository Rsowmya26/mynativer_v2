// lib/services/fcm_navigation_service.dart
//
// Routes FCM notification taps to the correct screen based on the
// `notification_type` key in the FCM "data" payload:
//   - 'live_order'        -> LiveOrderDetailScreen(guoruId: ...)   (new order needs approval)
//   - 'packing'           -> PackingScreen()                        (order approved, needs packing)
//   - 'packing_approval'  -> ChangeLogApprovalScreen()               (order fully packed, needs packing approval — modifier_admin_crista staff)
//   - 'assignment'        -> AssignmentListScreen()                  (order approved, needs delivery grouping — manage_trip_crista staff)
//   - 'delivery_approval' -> DeliveryApprovalScreen()                 (delivery grouped, needs approval — delivery_approval_crista staff)
//   - 'payment_approval'  -> PaymentApprover()                        (payment received, needs approval — payment_approver_crista staff)
// Requires the server-side NotifyStaff.php fix that forwards extraData
// (guoru_id, notification_type, etc.) into sendFCMNotification's data
// payload, instead of dropping everything except product_id.
//
// SETUP (in main.dart):
//
//   1. Create a single global navigator key and pass it to MaterialApp:
//
//        final navigatorKey = GlobalKey<NavigatorState>();
//
//        MaterialApp(
//          navigatorKey: navigatorKey,
//          ...
//        )
//
//   2. After Firebase.initializeApp() in main(), call:
//
//        await setupFCMNavigation(navigatorKey);
//
//   That's it — this file handles all three notification-tap scenarios:
//     - App in background, user taps notification  -> onMessageOpenedApp
//     - App terminated, user taps notification      -> getInitialMessage
//     - App in foreground                            -> not auto-navigated;
//       see the NOTE at the bottom for why, and what to do if you want it.

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

// Adjust these import paths to match where the files actually live in your project.
import '../screens/LiveOrders/live_order_detail_screen.dart';
import '../screens/Packing/PackingScreen.dart';
import '../screens/ChangeLogApproval/ChangeLogApprovalScreen.dart';
import '../screens/LiveOrders/assignment_list_screen.dart';
import '../screens/DeliveryApproval/DeliveryApprovalScreen.dart';
import '../screens/Payment/payment_approver.dart';

/// Call once, after Firebase.initializeApp(), passing your app's
/// GlobalKey<NavigatorState> (the same one given to MaterialApp).
Future<void> setupFCMNavigation(GlobalKey<NavigatorState> navigatorKey) async {
  // Case 1 — app was in the background (not terminated) when the
  // notification was tapped.
  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    _navigateFromMessage(navigatorKey, message);
  });

  // Case 2 — app was fully terminated; this notification is what launched
  // it. getInitialMessage() returns null if the app was opened normally.
  final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
  if (initialMessage != null) {
    // Delay slightly so the navigator/root route is mounted before we push.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigateFromMessage(navigatorKey, initialMessage);
    });
  }
}

void _navigateFromMessage(
  GlobalKey<NavigatorState> navigatorKey,
  RemoteMessage message,
) {
  final navState = navigatorKey.currentState;
  if (navState == null) {
    debugPrint('FCM tap: navigator not ready yet.');
    return;
  }

  final notificationType = message.data['notification_type'];
  final guoruId = message.data['guoru_id'];

  switch (notificationType) {
    case 'packing':
      // Order approved — packing_crista staff should go to the packing
      // queue. PackingScreen takes no params; it lists everything ready
      // to pack, so no guoru_id is needed here.
      navState.push(
        MaterialPageRoute(builder: (_) => const PackingScreen()),
      );
      break;

    case 'payment_approval':
      // Payment received — payment_approver_crista staff should go verify
      // and approve it. PaymentApprover takes no params; it lists
      // everything pending approval, so no guoru_id is needed here.
      navState.push(
        MaterialPageRoute(builder: (_) => const PaymentApproverScreen()),
      );
      break;

    case 'delivery_approval':
      // Delivery grouped into a cluster — delivery_approval_crista staff
      // should go review and approve it. DeliveryApprovalScreen takes no
      // params; it lists everything pending approval, so no cluster_id is
      // needed here.
      navState.push(
        MaterialPageRoute(builder: (_) => const DeliveryApprovalScreen()),
      );
      break;

    case 'assignment':
      // Order approved — manage_trip_crista staff should go group this
      // delivery. AssignmentListScreen takes no params; it lists everything
      // pending grouping, so no guoru_id is needed here.
      navState.push(
        MaterialPageRoute(builder: (_) => const AssignmentListScreen()),
      );
      break;

    case 'packing_approval':
      // Order fully packed — modifier_admin_crista staff should go review
      // and approve it. ChangeLogApprovalScreen takes no params; it lists
      // everything pending approval, so no guoru_id is needed here.
      navState.push(
        MaterialPageRoute(builder: (_) => const ChangeLogApprovalScreen()),
      );
      break;

    case 'live_order':
      if (guoruId == null || guoruId.toString().isEmpty) {
        debugPrint('FCM tap: notification_type=live_order but no guoru_id — nothing to open.');
        return;
      }
      navState.push(
        MaterialPageRoute(
          builder: (_) => LiveOrderDetailScreen(
            guoruId: guoruId.toString(),
            // orderSummary and mode are optional — LiveOrderDetailScreen
            // fetches everything fresh from guoruId, so this is all we need.
          ),
        ),
      );
      break;

    default:
      // Unknown or missing notification_type — fall back to the order
      // detail screen if we at least have a guoru_id, otherwise do nothing.
      if (guoruId != null && guoruId.toString().isNotEmpty) {
        debugPrint('FCM tap: unrecognized notification_type "$notificationType" — falling back to LiveOrderDetailScreen.');
        navState.push(
          MaterialPageRoute(
            builder: (_) => LiveOrderDetailScreen(guoruId: guoruId.toString()),
          ),
        );
      } else {
        debugPrint('FCM tap: unrecognized notification_type "$notificationType" and no guoru_id — nothing to open.');
      }
  }
}

// NOTE on foreground taps:
// FirebaseMessaging.onMessage fires while the app is open, but it does NOT
// show a system tray notification and there's nothing for the user to
// "tap" — the OS only shows a notification (and thus something tappable)
// when the app is backgrounded or terminated. If you want a visible
// notification while the app is open too (e.g. a heads-up banner the user
// can tap), you'll need flutter_local_notifications: show a local
// notification inside the onMessage listener, and handle its tap via
// onDidReceiveNotificationResponse, calling _navigateFromMessage-style logic
// with the local notification's payload (you'd encode guoru_id into that
// payload string yourself, since it's not a RemoteMessage at that point).r