import 'dart:math' as math;

import 'package:flutter/material.dart';

class RobotBottomBar extends StatelessWidget {
  const RobotBottomBar({
    super.key,
    required this.status,
    required this.actions,
  });

  final Widget status;

  final Widget actions;

  static const double gap = 12;

  static const double statusMaxFraction = 0.45;

  static const String _statusId = 'status';
  static const String _actionsId = 'actions';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 9),
      child: SizedBox(
        height: 44,
        child: CustomMultiChildLayout(
          delegate: _RobotBottomBarLayout(gap: gap),
          children: [
            LayoutId(
              id: _statusId,
              child: ClipRect(child: status),
            ),
            LayoutId(
              id: _actionsId,
              child: FittedBox(fit: BoxFit.scaleDown, child: actions),
            ),
          ],
        ),
      ),
    );
  }
}

class _RobotBottomBarLayout extends MultiChildLayoutDelegate {
  _RobotBottomBarLayout({required this.gap});

  final double gap;

  @override
  void performLayout(Size size) {
    final status = layoutChild(
      RobotBottomBar._statusId,
      BoxConstraints.loose(
        Size(size.width * RobotBottomBar.statusMaxFraction, size.height),
      ),
    );
    positionChild(
      RobotBottomBar._statusId,
      Offset(0, (size.height - status.height) / 2),
    );

    final actions = layoutChild(
      RobotBottomBar._actionsId,
      BoxConstraints.loose(
        Size(math.max(0, size.width - status.width - gap), size.height),
      ),
    );

    final maxLeft = math.max(0.0, size.width - actions.width);
    final minLeft = math.min(status.width + gap, maxLeft);
    final left = ((size.width - actions.width) / 2).clamp(minLeft, maxLeft);
    positionChild(
      RobotBottomBar._actionsId,
      Offset(left, (size.height - actions.height) / 2),
    );
  }

  @override
  bool shouldRelayout(covariant _RobotBottomBarLayout oldDelegate) =>
      oldDelegate.gap != gap;
}
