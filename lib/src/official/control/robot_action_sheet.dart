import 'package:flutter/material.dart';

import 'robot_control_button.dart';

const robotSheetBackground = Color(0xFF0D1218);

class RobotActionSheetHeader extends StatelessWidget {
  const RobotActionSheetHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.onClose,
  });

  final IconData icon;
  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      padding: EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: RobotControlStyle.border)),
      ),
      child: Row(
        children: [
          Icon(icon, color: RobotControlStyle.accent, size: 17),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: RobotControlStyle.text,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onClose,
              borderRadius: BorderRadius.circular(RobotControlStyle.radius),
              child: SizedBox(
                width: 34,
                height: 34,
                child: Icon(
                  Icons.close_rounded,
                  color: RobotControlStyle.textMuted,
                  size: 17,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RobotSheetSectionLabel extends StatelessWidget {
  const RobotSheetSectionLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: 12, bottom: 7),
      child: Text(
        label,
        style: TextStyle(
          color: RobotControlStyle.textMuted,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class SheetActionCard extends StatelessWidget {
  const SheetActionCard({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            color: active
                ? RobotControlStyle.surfaceActive
                : RobotControlStyle.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active
                  ? RobotControlStyle.accent.withValues(alpha: 0.55)
                  : RobotControlStyle.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: active
                    ? RobotControlStyle.accent
                    : RobotControlStyle.textMuted,
              ),
              SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active
                        ? const Color(0xFF8CB8FF)
                        : RobotControlStyle.text,
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
