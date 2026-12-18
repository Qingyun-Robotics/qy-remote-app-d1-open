import 'package:flutter/material.dart';

class FullScreenCrossLines extends StatelessWidget {
  const FullScreenCrossLines({
    super.key,
    this.color = Colors.white,
    this.opacity = 0.65,
    this.strokeWidth = 1,
  });

  final Color color;
  final double opacity;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Semantics(
        label: '屏幕中心十字参考线',
        child: SizedBox.expand(
          child: CustomPaint(
            painter: _FullScreenCrossLinesPainter(
              color: color.withValues(alpha: opacity),
              strokeWidth: strokeWidth,
            ),
          ),
        ),
      ),
    );
  }
}

class _FullScreenCrossLinesPainter extends CustomPainter {
  const _FullScreenCrossLinesPainter({
    required this.color,
    required this.strokeWidth,
  });

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth;

    canvas
      ..drawLine(Offset(0, center.dy), Offset(size.width, center.dy), paint)
      ..drawLine(Offset(center.dx, 0), Offset(center.dx, size.height), paint);
  }

  @override
  bool shouldRepaint(covariant _FullScreenCrossLinesPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
  }
}
