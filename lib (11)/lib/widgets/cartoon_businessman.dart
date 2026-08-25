// lib/widgets/cartoon_businessman.dart
import 'package:flutter/material.dart';

class CartoonBusinessman extends StatelessWidget {
  final double size;
  final bool isSwiping;

  const CartoonBusinessman({super.key, this.size = 80, this.isSwiping = false});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      child: Stack(
        children: [
          // Body (Suit)
          Positioned(
            left: size * 0.25,
            top: size * 0.4,
            child: Container(
              width: size * 0.5,
              height: size * 0.45,
              decoration: BoxDecoration(
                color: const Color(0xFF1E3A5F), // Navy blue suit
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(size * 0.08),
                  topRight: Radius.circular(size * 0.08),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),

          // Left Arm (Hand on Hip)
          Positioned(
            left: size * 0.18,
            top: size * 0.48,
            child: Transform.rotate(
              angle: -0.3,
              child: Container(
                width: size * 0.18,
                height: size * 0.22,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E3A5F),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(size * 0.06),
                    bottomLeft: Radius.circular(size * 0.06),
                  ),
                ),
              ),
            ),
          ),

          // Left Hand (on hip)
          Positioned(
            left: size * 0.16,
            top: size * 0.65,
            child: Container(
              width: size * 0.12,
              height: size * 0.1,
              decoration: BoxDecoration(
                color: const Color(0xFFFFCCAA), // Skin color
                borderRadius: BorderRadius.circular(size * 0.05),
              ),
            ),
          ),

          // Right Arm (Reaching/Pushing forward)
          Positioned(
            left: size * 0.68,
            top: size * 0.48,
            child: Transform.rotate(
              angle: 0.2,
              child: Container(
                width: size * 0.2,
                height: size * 0.2,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E3A5F),
                  borderRadius: BorderRadius.only(
                    topRight: Radius.circular(size * 0.06),
                    bottomRight: Radius.circular(size * 0.06),
                  ),
                ),
              ),
            ),
          ),

          // Right Hand (open, welcoming)
          Positioned(
            left: size * 0.82,
            top: size * 0.6,
            child: Container(
              width: size * 0.1,
              height: size * 0.09,
              decoration: BoxDecoration(
                color: const Color(0xFFFFCCAA),
                borderRadius: BorderRadius.circular(size * 0.04),
              ),
            ),
          ),

          // Fingers on right hand
          Positioned(
            left: size * 0.86,
            top: size * 0.58,
            child: Container(
              width: size * 0.05,
              height: size * 0.04,
              decoration: BoxDecoration(
                color: const Color(0xFFFFCCAA),
                borderRadius: BorderRadius.circular(size * 0.02),
              ),
            ),
          ),

          // White Shirt (triangle visible)
          Positioned(
            left: size * 0.43,
            top: size * 0.55,
            child: Container(
              width: size * 0.14,
              height: size * 0.15,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.rectangle,
              ),
            ),
          ),

          // Tie
          Positioned(
            left: size * 0.47,
            top: size * 0.62,
            child: Container(
              width: size * 0.06,
              height: size * 0.12,
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444), // Red tie
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(size * 0.02),
                ),
              ),
            ),
          ),

          // Head
          Positioned(
            left: size * 0.3,
            top: size * 0.1,
            child: Container(
              width: size * 0.4,
              height: size * 0.35,
              decoration: BoxDecoration(
                color: const Color(0xFFFFCCAA),
                borderRadius: BorderRadius.circular(size * 0.2),
              ),
            ),
          ),

          // Hair
          Positioned(
            left: size * 0.28,
            top: size * 0.07,
            child: Container(
              width: size * 0.44,
              height: size * 0.12,
              decoration: BoxDecoration(
                color: const Color(0xFF3E2723),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(size * 0.1),
                  topRight: Radius.circular(size * 0.1),
                ),
              ),
            ),
          ),

          // Hair side left
          Positioned(
            left: size * 0.27,
            top: size * 0.12,
            child: Container(
              width: size * 0.07,
              height: size * 0.1,
              decoration: const BoxDecoration(color: Color(0xFF3E2723)),
            ),
          ),

          // Hair side right
          Positioned(
            left: size * 0.66,
            top: size * 0.12,
            child: Container(
              width: size * 0.07,
              height: size * 0.1,
              decoration: const BoxDecoration(color: Color(0xFF3E2723)),
            ),
          ),

          // Sunglasses
          Positioned(
            left: size * 0.32,
            top: size * 0.22,
            child: Container(
              width: size * 0.16,
              height: size * 0.07,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(size * 0.03),
                boxShadow: [
                  BoxShadow(color: Colors.blue.withOpacity(0.3), blurRadius: 2),
                ],
              ),
            ),
          ),

          Positioned(
            left: size * 0.52,
            top: size * 0.22,
            child: Container(
              width: size * 0.16,
              height: size * 0.07,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(size * 0.03),
              ),
            ),
          ),

          // Sunglasses bridge
          Positioned(
            left: size * 0.475,
            top: size * 0.245,
            child: Container(
              width: size * 0.05,
              height: size * 0.02,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(size * 0.01),
              ),
            ),
          ),

          // Sunglasses reflection
          Positioned(
            left: size * 0.35,
            top: size * 0.23,
            child: Container(
              width: size * 0.06,
              height: size * 0.03,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.3),
                borderRadius: BorderRadius.circular(size * 0.01),
              ),
            ),
          ),

          Positioned(
            left: size * 0.55,
            top: size * 0.23,
            child: Container(
              width: size * 0.06,
              height: size * 0.03,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.3),
                borderRadius: BorderRadius.circular(size * 0.01),
              ),
            ),
          ),

          // Smile
          Positioned(
            left: size * 0.42,
            top: size * 0.33,
            child: Container(
              width: size * 0.16,
              height: size * 0.08,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFC68642), width: 2),
                borderRadius: BorderRadius.circular(size * 0.04),
              ),
            ),
          ),

          // Teeth (optional - for bigger smile)
          Positioned(
            left: size * 0.45,
            top: size * 0.34,
            child: Container(
              width: size * 0.1,
              height: size * 0.035,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(size * 0.01),
              ),
            ),
          ),

          // Speech bubble / boost text
          if (isSwiping)
            Positioned(
              left: size * 0.75,
              top: size * 0.05,
              child: _buildSpeechBubble(size),
            ),
        ],
      ),
    );
  }

  Widget _buildSpeechBubble(double size) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: size * 0.08,
        vertical: size * 0.04,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.06),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bolt, color: Color(0xFFF59E0B), size: 12),
          const SizedBox(width: 4),
          Text(
            'Boost!',
            style: TextStyle(
              fontSize: size * 0.08,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1E3A5F),
            ),
          ),
        ],
      ),
    );
  }
}
