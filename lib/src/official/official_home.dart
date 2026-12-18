import 'package:flutter/material.dart';
import '../robot.dart';
import 'functions_view.dart';
import 'login_view.dart';

/// 登录与设备列表共享同一个 SDK 实例。退出后销毁账号页面。
class OfficialHome extends StatefulWidget {
  const OfficialHome({super.key, required this.robot});
  final RobotSdk robot;

  @override
  State<OfficialHome> createState() => _OfficialHomeState();
}

class _OfficialHomeState extends State<OfficialHome> {
  String? _account;

  @override
  Widget build(BuildContext context) {
    final account = _account;
    if (account == null) {
      return LoginView(
        robot: widget.robot,
        onSignedIn: (name) => setState(() => _account = name),
      );
    }
    return FunctionsView(
      robot: widget.robot,
      account: account,
      onExit: () => setState(() => _account = null),
    );
  }
}
