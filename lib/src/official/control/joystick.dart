import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// 同一侧只跟踪最先按下的手指。父页面清空输入时，摇杆随之回中。
class Joystick extends StatelessWidget {
  const Joystick({
    super.key,
    required this.label,
    required this.size,
    required this.showLabel,
    required this.value,
    required this.onChanged,
    required this.onEnd,
  });

  final String label;
  final double size;
  final bool showLabel;
  final Offset value;
  final void Function(int pointer, Offset value, bool start) onChanged;
  final void Function(int pointer, bool cancelled) onEnd;

  @override
  Widget build(BuildContext context) {
    final knobSize = size * 0.34;
    final radius = (size - knobSize) / 2;
    final knobOffset = Offset(value.dx, -value.dy) * radius;
    void update(PointerEvent e, bool start) {
      final point = e.localPosition;
      final offset = point - Offset(size / 2, size / 2);
      if (offset.distance > size / 2) {
        onEnd(e.pointer, true);
        return;
      }
      final delta = offset / radius;
      final distance = math.max(delta.distance, 1.0);
      onChanged(e.pointer, Offset(delta.dx, -delta.dy) / distance, start);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showLabel) ...[
          Container(
            decoration: BoxDecoration(
              color: const Color(0xff101820),
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            child: Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Listener(
          key: ValueKey('stick-$label'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (e.buttons == kPrimaryButton) update(e, true);
          },
          onPointerMove: (e) => update(e, false),
          onPointerUp: (e) => onEnd(e.pointer, false),
          onPointerCancel: (e) => onEnd(e.pointer, true),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.45),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.55),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 1,
                  height: size * 0.7,
                  color: Colors.white.withValues(alpha: 0.3),
                ),
                Transform.rotate(
                  angle: math.pi / 2,
                  child: Container(
                    width: 1,
                    height: size * 0.7,
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                ),
                Transform.translate(
                  offset: knobOffset,
                  child: Container(
                    width: knobSize,
                    height: knobSize,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xff3981fc),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
