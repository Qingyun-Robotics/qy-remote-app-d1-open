import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'control_glass.dart';
import 'control_workspace.dart';

/// 初次触摸建立原点，拖动后才发出指令。右侧仅接收水平位移。
class FloatingJoystick extends StatefulWidget {
  const FloatingJoystick({
    super.key,
    required this.label,
    required this.pointer,
    required this.value,
    required this.horizontalOnly,
    required this.onChanged,
    required this.onEnd,
  });
  final String label;
  final int? pointer;
  final Offset value;
  final bool horizontalOnly;
  final void Function(int id, Offset value, bool start) onChanged;
  final void Function(int id, bool cancelled) onEnd;

  @override
  State<FloatingJoystick> createState() => _FloatingJoystickState();
}

class _FloatingJoystickState extends State<FloatingJoystick> {
  int? _pointer;
  Offset _origin = Offset.zero;

  @override
  void didUpdateWidget(FloatingJoystick oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pointer != _pointer) _pointer = null;
  }

  void _finish(PointerEvent event, bool cancelled) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    widget.onEnd(event.pointer, cancelled);
  }

  @override
  Widget build(BuildContext context) {
    final inputDiameter = (MediaQuery.sizeOf(context).shortestSide * .25).clamp(
      112.0,
      144.0,
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final available = bounds.biggest.shortestSide;
        final diameter = math.min(inputDiameter * 7 / 6, available);
        if (diameter <= 0) return const SizedBox.shrink();
        final travel = math.min(inputDiameter, available) * .32;
        final deflection = Offset(widget.value.dx, -widget.value.dy);
        final pressed = widget.pointer != null;
        final center = Offset(diameter / 2, diameter / 2);
        bool inside(Offset point) => (point - center).distance <= diameter / 2;
        return Align(
          alignment: Alignment(widget.horizontalOnly ? .36 : -.36, .44),
          child: Semantics(
            label: widget.label,
            child: Listener(
              key: ValueKey(
                widget.horizontalOnly ? 'stick-right' : 'stick-left',
              ),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) {
                if (_pointer != null ||
                    event.buttons != kPrimaryButton ||
                    !inside(event.localPosition))
                  return;
                _origin = event.localPosition;
                _pointer = event.pointer;
                widget.onChanged(event.pointer, Offset.zero, true);
              },
              onPointerMove: (event) {
                if (_pointer != event.pointer) return;
                if (!inside(event.localPosition)) {
                  _finish(event, true);
                  return;
                }
                final drag = event.localPosition - _origin;
                final d = Offset(drag.dx, widget.horizontalOnly ? 0 : -drag.dy);
                widget.onChanged(
                  event.pointer,
                  d / math.max(travel, d.distance),
                  false,
                );
              },
              onPointerUp: (e) => _finish(e, false),
              onPointerCancel: (e) => _finish(e, true),
              child: SizedBox.square(
                dimension: diameter,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x3512282a),
                              offset: Offset(0, 4),
                              blurRadius: 14,
                            ),
                          ],
                        ),
                        child: ControlGlass(
                          circular: true,
                          child: CustomPaint(
                            painter: _DirectionScale(
                              deflection,
                              widget.horizontalOnly,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: deflection * (diameter * .265),
                      child: _Thumb(diameter: diameter * .40, pressed: pressed),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.diameter, required this.pressed});

  final double diameter;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diameter,
      height: diameter,
      padding: EdgeInsets.all(diameter * .045),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xffaac3c0), Color(0xfff1fffb)],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x50102325),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
          BoxShadow(
            color: Color(0x50102325),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ControlGlass.edge, width: .8),
          gradient: LinearGradient(
            begin: const Alignment(-.3, -1),
            end: Alignment.bottomRight,
            colors: pressed
                ? const [
                    Color(0xff428780),
                    ControlWorkspace.accent,
                    Color(0xff123a3e),
                  ]
                : const [Colors.white, Color(0xffeef6f4), Color(0xffcfdfdc)],
          ),
        ),
      ),
    );
  }
}

class _DirectionScale extends CustomPainter {
  const _DirectionScale(this.deflection, this.horizontalOnly);

  final Offset deflection;
  final bool horizontalOnly;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final rim = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0x50102528),
            Color(0x37102528),
            Color(0x00102528),
            Color(0x16ffffff),
            Color(0x00ffffff),
            Color(0x54ffffff),
          ],
          stops: [0, .45, .69, .7, .94, 1],
        ).createShader(rim),
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    final arrow = Path()
      ..moveTo(-radius * .078, -radius * .786)
      ..lineTo(0, -radius * .852)
      ..lineTo(radius * .078, -radius * .786);
    for (var quadrant = 0; quadrant < 4; quadrant++) {
      if (!horizontalOnly || quadrant.isOdd) {
        stroke
          ..strokeWidth = radius * .036
          ..color = const Color(0x55102225);
        canvas.drawPath(arrow.shift(const Offset(0, .8)), stroke);
        stroke
          ..strokeWidth = radius * .030
          ..color = const Color(0xf5ffffff);
        canvas.drawPath(arrow, stroke);
      }
      for (var i = 2; i <= 10; i++) {
        final angle = i * math.pi / 24;
        final direction = Offset.fromDirection(angle - math.pi / 2);
        final major = i == 6;
        stroke
          ..strokeWidth = major ? 1.6 : 1.1
          ..color = major ? const Color(0xbbffffff) : const Color(0x75ffffff);
        canvas.drawLine(
          direction * (radius * (major ? .78 : .816)),
          direction * (radius * .85),
          stroke,
        );
      }
      canvas.rotate(math.pi / 2);
    }
    canvas.restore();

    if (deflection.distanceSquared > 0) {
      final extent = .12 + .34 * deflection.distance;
      final arc = rim.deflate(radius * .058);
      stroke
        ..strokeWidth = radius * .056
        ..color = ControlWorkspace.accent;
      canvas.drawArc(
        arc,
        deflection.direction - extent,
        extent * 2,
        false,
        stroke,
      );
      stroke
        ..strokeWidth = radius * .03
        ..color = const Color(0xff91f4dd);
      canvas.drawArc(
        arc,
        deflection.direction - extent,
        extent * 2,
        false,
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_DirectionScale oldDelegate) =>
      oldDelegate.deflection != deflection ||
      oldDelegate.horizontalOnly != horizontalOnly;
}
