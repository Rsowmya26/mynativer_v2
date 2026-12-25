// lib/widgets/app_logo_avatar.dart
import 'package:flutter/material.dart';

/// Round logo for a target app ("velon" / "hyviun").
/// Uses the same assets as the product creation screen.
/// Falls back to a neutral icon for "default" / unknown values.
class AppLogoAvatar extends StatelessWidget {
  final String? app;
  final double size;

  const AppLogoAvatar({super.key, required this.app, this.size = 28});

  static const Map<String, String> _assets = {
    'hyviun': 'assets/hyviun.png',
    'velon': 'assets/velon.jpeg',
  };

  static const Map<String, Color> _colors = {
    'hyviun': Color(0xFF2563EB),
    'velon': Color(0xFF7C3AED),
  };

  @override
  Widget build(BuildContext context) {
    final key = (app ?? '').trim().toLowerCase();
    final asset = _assets[key];
    final color = _colors[key] ?? const Color(0xFFE4E8F0);

    final fallback = Container(
      color: const Color(0xFFF2F4FA),
      alignment: Alignment.center,
      child: Icon(
        Icons.apps_rounded,
        size: size * 0.5,
        color: const Color(0xFF6B7280),
      ),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: color.withOpacity(0.35), width: 1.2),
      ),
      child: ClipOval(
        child:
            asset == null
                ? fallback
                : Image.asset(
                  asset,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => fallback,
                ),
      ),
    );
  }
}
