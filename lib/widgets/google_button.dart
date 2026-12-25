// lib/widgets/google_button.dart
// Picks the right implementation at compile time:
//  • Flutter web  → google_button_web.dart  (Google's official rendered button)
//  • Android/iOS  → google_button_stub.dart (empty; login screen uses its own button)
export 'google_button_stub.dart'
    if (dart.library.js_interop) 'google_button_web.dart';