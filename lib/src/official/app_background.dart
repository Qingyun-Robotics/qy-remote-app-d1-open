import 'package:flutter/material.dart';

class AppBackground extends StatelessWidget {
  const AppBackground({super.key, this.child, this.showGlow = false});

  final Widget? child;
  final bool showGlow;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: Color(0xff050608)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showGlow) ...[
            const Positioned(
              top: -220,
              left: -120,
              width: 520,
              height: 520,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [Color(0x293981fc), Color(0x003981fc)],
                  ),
                ),
              ),
            ),
            const Positioned(
              right: -180,
              bottom: -260,
              width: 620,
              height: 620,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [Color(0x1f00d8a1), Color(0x0000d8a1)],
                  ),
                ),
              ),
            ),
          ],
          const CustomPaint(painter: _LinePatternPainter()),
          if (child != null) child!,
        ],
      ),
    );
  }
}

class _LinePatternPainter extends CustomPainter {
  const _LinePatternPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.035)
      ..strokeWidth = 1;
    for (double x = -size.height; x < size.width; x += 12) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
