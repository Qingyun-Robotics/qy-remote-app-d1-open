import 'package:flutter/material.dart';

abstract final class RobotControlStyle {
  static const accent = Color(0xFF3B82F6);
  static const danger = Color(0xFFDC4C4C);
  static const surface = Color(0xCC11161D);
  static const surfaceActive = Color(0xE61A2636);
  static const surfaceMuted = Color(0x9911161D);
  static const border = Color(0x2EFFFFFF);
  static const text = Color(0xFFF4F7FA);
  static const textMuted = Color(0xFF9BA7B4);
  static const radius = 12.0;
}

enum RobotControlTone { neutral, active, danger }

class RobotControlButton extends StatelessWidget {
  const RobotControlButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.tone = RobotControlTone.neutral,
    this.enabled = true,
    this.busy = false,
    this.compact = false,

    this.onPointerDown,
    this.onPointerUp,
    this.onPointerMove,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final RobotControlTone tone;
  final bool enabled;
  final bool busy;
  final bool compact;

  final ValueChanged<PointerEvent>? onPointerDown;
  final ValueChanged<PointerEvent>? onPointerUp;
  final ValueChanged<PointerMoveEvent>? onPointerMove;

  Color get _background => switch (tone) {
    RobotControlTone.neutral => RobotControlStyle.surface,
    RobotControlTone.active => RobotControlStyle.surfaceActive,
    RobotControlTone.danger => RobotControlStyle.danger,
  };

  Color get _foreground => switch (tone) {
    RobotControlTone.neutral => RobotControlStyle.text,
    RobotControlTone.active => const Color(0xFF8CB8FF),
    RobotControlTone.danger => Colors.white,
  };

  @override
  Widget build(BuildContext context) {
    final height = compact ? 36.0 : 42.0;
    const radius = RobotControlStyle.radius;
    final iconSize = compact ? 15.0 : 17.0;
    final fontSize = compact ? 11.0 : 13.0;
    final button = IgnorePointer(
      ignoring: !enabled || busy,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 120),
        opacity: enabled ? 1 : 0.42,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(radius),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              height: height,
              padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 12),
              decoration: BoxDecoration(
                color: _background,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: tone == RobotControlTone.active
                      ? RobotControlStyle.accent.withValues(alpha: 0.48)
                      : RobotControlStyle.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (busy)
                    SizedBox(
                      width: iconSize,
                      height: iconSize,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: _foreground,
                      ),
                    )
                  else if (icon != null)
                    Icon(icon, size: iconSize, color: _foreground),
                  if (busy || icon != null) SizedBox(width: 6),

                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: TextStyle(
                        color: _foreground,
                        fontSize: fontSize,
                        height: 1,
                        fontWeight: tone == RobotControlTone.neutral
                            ? FontWeight.w500
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (onPointerDown == null && onPointerUp == null) return button;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: onPointerDown == null
          ? null
          : (event) => onPointerDown!(event),
      onPointerUp: onPointerUp == null ? null : (event) => onPointerUp!(event),
      onPointerCancel: (event) => onPointerUp?.call(event),
      onPointerMove: onPointerMove,
      child: button,
    );
  }
}
