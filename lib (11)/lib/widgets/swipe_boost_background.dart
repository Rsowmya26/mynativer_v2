// lib/widgets/swipe_boost_background.dart
import 'package:flutter/material.dart';
import 'cartoon_businessman.dart';

class SwipeBoostBackground extends StatelessWidget {
  final double swipeProgress; // 0.0 to 1.0

  const SwipeBoostBackground({super.key, this.swipeProgress = 0.0});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF1E3A5F), // Dark navy
            const Color(0xFF2D5A8C), // Lighter blue
          ],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E3A5F).withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Background pattern (subtle)
          Positioned.fill(
            child: Opacity(
              opacity: 0.05,
              child: Container(
                decoration: const BoxDecoration(
                  image: DecorationImage(
                    image: NetworkImage(
                      'https://www.transparenttextures.com/patterns/cubes.png',
                    ),
                    repeat: ImageRepeat.repeat,
                  ),
                ),
              ),
            ),
          ),

          // Main content
          Row(
            children: [
              // Cartoon character
              SizedBox(
                width: 100,
                height: 100,
                child: CartoonBusinessman(
                  size: 90,
                  isSwiping: swipeProgress > 0.3,
                ),
              ),

              const SizedBox(width: 8),

              // Boost text and tags
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Main boost text
                    AnimatedOpacity(
                      opacity: swipeProgress > 0.2 ? 1.0 : 0.7,
                      duration: const Duration(milliseconds: 100),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.rocket_launch,
                            color: Colors.white,
                            size: 16,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'BOOST YOUR DAY!',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 6),

                    // Tagline
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        '⚡ Complete & Shine',
                        style: TextStyle(
                          fontSize: 9,
                          color: Colors.white70,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),

                    const SizedBox(height: 6),

                    // Progress indicator while swiping
                    if (swipeProgress > 0)
                      TweenAnimationBuilder(
                        tween: Tween<double>(begin: 0, end: swipeProgress),
                        duration: const Duration(milliseconds: 100),
                        builder: (context, value, child) {
                          return Container(
                            width: 80 * value,
                            height: 3,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.3),
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: Container(
                              width: 80 * value,
                              height: 3,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          );
                        },
                      ),

                    // Motivational text that changes with swipe
                    if (swipeProgress > 0.5)
                      AnimatedOpacity(
                        opacity: 1.0,
                        duration: const Duration(milliseconds: 150),
                        child: const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Text(
                            'Almost there! 🎯',
                            style: TextStyle(
                              fontSize: 8,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Arrow indicator
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                margin: const EdgeInsets.only(right: 16),
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(
                    swipeProgress > 0 ? 0.25 : 0.15,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
