// lib/widgets/swipe_character_painter.dart
import 'package:flutter/material.dart';

class SwipeCharacterPainter extends CustomPainter {
  final double progress; // 0.0 to 1.0 - for subtle animation while swiping

  SwipeCharacterPainter({this.progress = 0.5});

  @override
  void paint(Canvas canvas, Size size) {
    // Initialize paints
    final skinPaint =
        Paint()
          ..color = const Color(0xFFF5C5A3)
          ..style = PaintingStyle.fill;

    final suitPaint =
        Paint()
          ..color = const Color(0xFF1E293B)
          ..style = PaintingStyle.fill;

    final shirtPaint =
        Paint()
          ..color = const Color(0xFFF1F5F9)
          ..style = PaintingStyle.fill;

    final tiePaint =
        Paint()
          ..color = const Color(0xFF3B82F6)
          ..style = PaintingStyle.fill;

    final hairPaint =
        Paint()
          ..color = const Color(0xFF3E2723)
          ..style = PaintingStyle.fill;

    final sunglassesPaint =
        Paint()
          ..color = const Color(0xFF1A1A2E)
          ..style = PaintingStyle.fill;

    final lensPaint =
        Paint()
          ..color = const Color(0xFF16213E).withOpacity(0.8)
          ..style = PaintingStyle.fill;

    final glassPaint =
        Paint()
          ..color = Colors.white.withOpacity(0.3)
          ..style = PaintingStyle.fill;

    final linePaint =
        Paint()
          ..color = Colors.white
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke;

    final shadowPaint =
        Paint()
          ..color = Colors.black.withOpacity(0.1)
          ..style = PaintingStyle.fill;

    // ========== BODY ==========
    // Body shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.32,
          size.height * 0.28,
          size.width * 0.36,
          size.height * 0.5,
        ),
        const Radius.circular(12),
      ),
      shadowPaint,
    );

    // Suit body
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.3,
          size.height * 0.26,
          size.width * 0.4,
          size.height * 0.5,
        ),
        const Radius.circular(12),
      ),
      suitPaint,
    );

    // Suit lapels (V shape)
    final lapelPath = Path();
    lapelPath.moveTo(size.width * 0.5, size.height * 0.45);
    lapelPath.lineTo(size.width * 0.38, size.height * 0.35);
    lapelPath.lineTo(size.width * 0.42, size.height * 0.32);
    lapelPath.lineTo(size.width * 0.5, size.height * 0.42);
    lapelPath.lineTo(size.width * 0.58, size.height * 0.32);
    lapelPath.lineTo(size.width * 0.62, size.height * 0.35);
    lapelPath.close();
    canvas.drawPath(lapelPath, shirtPaint);

    // Tie
    final tiePath = Path();
    tiePath.moveTo(size.width * 0.48, size.height * 0.44);
    tiePath.lineTo(size.width * 0.52, size.height * 0.44);
    tiePath.lineTo(size.width * 0.51, size.height * 0.58);
    tiePath.lineTo(size.width * 0.5, size.height * 0.62);
    tiePath.lineTo(size.width * 0.49, size.height * 0.58);
    tiePath.close();
    canvas.drawPath(tiePath, tiePaint);

    // White shirt underneath
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.42,
        size.height * 0.5,
        size.width * 0.16,
        size.height * 0.2,
      ),
      shirtPaint,
    );

    // ========== HEAD ==========
    // Head shadow
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.22),
      size.width * 0.13,
      shadowPaint,
    );

    // Head base
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.22),
      size.width * 0.12,
      skinPaint,
    );

    // Hair
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(size.width * 0.5, size.height * 0.19),
        radius: size.width * 0.13,
      ),
      -3.14,
      3.14,
      false,
      hairPaint,
    );

    // Sideburns / hair sides
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.38,
        size.height * 0.17,
        size.width * 0.06,
        size.height * 0.08,
      ),
      hairPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.56,
        size.height * 0.17,
        size.width * 0.06,
        size.height * 0.08,
      ),
      hairPaint,
    );

    // ========== SUNGLASSES ==========
    // Sunglasses bridge
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.47,
        size.height * 0.20,
        size.width * 0.06,
        size.height * 0.02,
      ),
      sunglassesPaint,
    );

    // Left lens
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.39,
          size.height * 0.17,
          size.width * 0.1,
          size.height * 0.07,
        ),
        const Radius.circular(6),
      ),
      sunglassesPaint,
    );

    // Right lens
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.51,
          size.height * 0.17,
          size.width * 0.1,
          size.height * 0.07,
        ),
        const Radius.circular(6),
      ),
      sunglassesPaint,
    );

    // Lens shine/reflection
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.41,
          size.height * 0.18,
          size.width * 0.04,
          size.height * 0.03,
        ),
        const Radius.circular(2),
      ),
      glassPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.53,
          size.height * 0.18,
          size.width * 0.04,
          size.height * 0.03,
        ),
        const Radius.circular(2),
      ),
      glassPaint,
    );

    // Sunglasses frame arms (to ears)
    canvas.drawLine(
      Offset(size.width * 0.38, size.height * 0.20),
      Offset(size.width * 0.33, size.height * 0.18),
      linePaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.62, size.height * 0.20),
      Offset(size.width * 0.67, size.height * 0.18),
      linePaint,
    );

    // ========== FACE DETAILS ==========
    // Nose
    final nosePaint = Paint()..color = const Color(0xFFE8B08D);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.48,
          size.height * 0.24,
          size.width * 0.04,
          size.height * 0.04,
        ),
        const Radius.circular(2),
      ),
      nosePaint,
    );

    // Smile (confident, slight smirk)
    final smilePaint =
        Paint()
          ..color = const Color(0xFFC17A5C)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke;

    final smilePath = Path();
    smilePath.moveTo(size.width * 0.44, size.height * 0.28);
    smilePath.quadraticBezierTo(
      size.width * 0.5,
      size.height * 0.31,
      size.width * 0.56,
      size.height * 0.28,
    );
    canvas.drawPath(smilePath, smilePaint);

    // ========== LEFT ARM (Hand on Hip) ==========
    // Upper arm
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.22,
          size.height * 0.3,
          size.width * 0.1,
          size.height * 0.18,
        ),
        const Radius.circular(8),
      ),
      suitPaint,
    );

    // Forearm (bent, hand on hip)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.18,
          size.height * 0.45,
          size.width * 0.12,
          size.height * 0.12,
        ),
        const Radius.circular(8),
      ),
      suitPaint,
    );

    // Hand on hip
    canvas.drawCircle(
      Offset(size.width * 0.24, size.height * 0.5),
      size.width * 0.04,
      skinPaint,
    );

    // Cuff
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.27,
        size.height * 0.47,
        size.width * 0.04,
        size.height * 0.06,
      ),
      shirtPaint,
    );

    // ========== RIGHT ARM (Reaching forward/pushing) ==========
    // Upper arm
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.68,
          size.height * 0.3,
          size.width * 0.1,
          size.height * 0.18,
        ),
        const Radius.circular(8),
      ),
      suitPaint,
    );

    // Forearm (extended forward and down)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.73,
          size.height * 0.44,
          size.width * 0.15,
          size.height * 0.12,
        ),
        const Radius.circular(8),
      ),
      suitPaint,
    );

    // Hand (open, pushing motion)
    canvas.drawCircle(
      Offset(size.width * 0.87, size.height * 0.48),
      size.width * 0.045,
      skinPaint,
    );

    // Fingers
    final fingerPaint = Paint()..color = skinPaint.color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.86,
          size.height * 0.47,
          size.width * 0.04,
          size.height * 0.03,
        ),
        const Radius.circular(2),
      ),
      fingerPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.87,
          size.height * 0.485,
          size.width * 0.04,
          size.height * 0.03,
        ),
        const Radius.circular(2),
      ),
      fingerPaint,
    );

    // Cuff
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.69,
        size.height * 0.47,
        size.width * 0.07,
        size.height * 0.06,
      ),
      shirtPaint,
    );

    // ========== TIE DETAIL ==========
    // Tie knot
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.48,
          size.height * 0.43,
          size.width * 0.04,
          size.height * 0.03,
        ),
        const Radius.circular(2),
      ),
      tiePaint,
    );

    // ========== POCKET SQUARE ==========
    final pocketPaint = Paint()..color = Colors.white;
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.58,
        size.height * 0.48,
        size.width * 0.05,
        size.height * 0.04,
      ),
      pocketPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.59, size.height * 0.48),
      Offset(size.width * 0.59, size.height * 0.52),
      Paint()..color = Colors.grey,
    );
  }

  @override
  bool shouldRepaint(covariant SwipeCharacterPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
