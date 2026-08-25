// lib/config/smart_reach_config.dart
//
// Smart Reach — monthly usage limits per communication channel.
//
// Used to render "used / limit" under each of the 5 channel action
// buttons (Call / SMS / Email / Notification / WhatsApp) on the customer
// card. "Used" comes from the API response's `this_month_counts` object
// on each customer; "limit" comes from here.
//
// Keys match the API's `this_month_counts` object exactly:
//   call, sms, email, push (= Notification), whatsapp
// ─────────────────────────────────────────────────────────────────────────

class SmartReachConfig {
  SmartReachConfig._(); // no instances — static config only

  static const int callMonthlyLimit = 5;
  static const int smsMonthlyLimit = 30;
  static const int emailMonthlyLimit = 4;
  static const int pushMonthlyLimit = 100; // "Notification" button
  static const int whatsappMonthlyLimit = 30;

  static const Map<String, int> monthlyLimits = {
    'call': callMonthlyLimit,
    'sms': smsMonthlyLimit,
    'email': emailMonthlyLimit,
    'push': pushMonthlyLimit,
    'whatsapp': whatsappMonthlyLimit,
  };

  /// Returns the monthly limit for a channel key ('call' / 'sms' /
  /// 'email' / 'push' / 'whatsapp'), or 0 if the key is unrecognised.
  static int limitFor(String channel) => monthlyLimits[channel] ?? 0;
}
