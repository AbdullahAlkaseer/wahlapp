import 'package:flutter/material.dart';

/// Decorative background for dark premium pages; ignores all pointer events.
class PremiumBackground extends StatelessWidget {
  const PremiumBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF102B4B), Color(0xFF071326), Color(0xFF0A1932)],
              ),
            ),
          ),
          Positioned(
            top: -190,
            right: -160,
            child: Container(
              width: 470,
              height: 470,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [Color(0x2A287BFF), Color(0x00287BFF)]),
              ),
            ),
          ),
          Positioned(
            bottom: -220,
            left: -160,
            child: Container(
              width: 500,
              height: 500,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [Color(0x1B16A7CF), Color(0x0016A7CF)]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
