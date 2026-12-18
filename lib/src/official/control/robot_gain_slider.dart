import 'package:flutter/material.dart';
import 'robot_control_button.dart';

class RobotGainSlider extends StatelessWidget {
  const RobotGainSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              value.toStringAsFixed(1),
              style: TextStyle(
                color: RobotControlStyle.accent,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      SliderTheme(
        data: SliderThemeData(
          trackHeight: 3,
          activeTrackColor: RobotControlStyle.accent.withValues(alpha: 0.8),
          inactiveTrackColor: Colors.white.withValues(alpha: 0.1),
          thumbColor: RobotControlStyle.accent,
          overlayColor: RobotControlStyle.accent.withValues(alpha: 0.15),
        ),
        child: Slider(
          value: value,
          min: 0,
          max: 10,
          divisions: 20,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      ),
    ],
  );
}
