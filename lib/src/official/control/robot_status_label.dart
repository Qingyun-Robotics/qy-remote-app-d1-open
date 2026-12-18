import 'package:flutter/material.dart';

import 'robot_control_button.dart';

class RobotStatusLabel extends StatelessWidget {
  const RobotStatusLabel({
    super.key,
    required this.label,
    this.icon,
    this.active = true,
  });

  final String label;
  final IconData? icon;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active
        ? RobotControlStyle.text.withValues(alpha: 0.82)
        : RobotControlStyle.textMuted;
    return SizedBox(
      height: 38,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: active
                  ? const Color(0xFF62C98D)
                  : RobotControlStyle.textMuted,
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(width: 7),
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
