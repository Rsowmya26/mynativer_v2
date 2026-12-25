// lib/widgets/google_button_web.dart
import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

/// Google's official sign-in button. On web, google_sign_in 6.x cannot open
/// the account chooser from signIn(); this button does it, and the result
/// arrives through GoogleSignIn.onCurrentUserChanged.
Widget buildGoogleWebButton() {
  return web.renderButton(
    configuration: web.GSIButtonConfiguration(
      type: web.GSIButtonType.standard,
      theme: web.GSIButtonTheme.outline,
      size: web.GSIButtonSize.large,
      text: web.GSIButtonText.continueWith,
      shape: web.GSIButtonShape.rectangular,
      minimumWidth: 280,
    ),
  );
}