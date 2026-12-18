import 'dart:async';
import 'package:flutter/material.dart';
import '../robot.dart';

Future<void> showProvisioning(
  BuildContext context,
  RobotSdk robot,
  RobotDevice device, {
  void Function(DialogRoute<void>)? onRoute,
}) async {
  if (!robot.networkAdmin ||
      !device.enabled ||
      !device.supportsControl ||
      device.capabilities['ble'] != true) {
    return;
  }
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _Provisioning(robot: robot, device: device),
  );
  onRoute?.call(route);
  await Navigator.of(context).push(route);
}

class _Provisioning extends StatefulWidget {
  const _Provisioning({required this.robot, required this.device});
  final RobotSdk robot;
  final RobotDevice device;
  @override
  State<_Provisioning> createState() => _ProvisioningState();
}

class _ProvisioningState extends State<_Provisioning> {
  bool _busy = false;
  String? _message;
  @override
  void dispose() {
    if (_busy) unawaited(widget.robot.cancelProvisioning());
    super.dispose();
  }

  Future<void> _start(bool write) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = write ? '等待输入并核对设备…' : '检查蓝牙连接…';
    });
    try {
      final result = await widget.robot.provisionWifi(
        widget.device.sn,
        write: write,
      );
      if (mounted) setState(() => _message = result ?? '已取消');
    } on RobotException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      scrollable: true,
      title: const Text('蓝牙配网'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${widget.device.name} · ${widget.device.sn}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            widget.robot.demo
                ? '离线演示只模拟流程，不扫描附近设备，也不收集 Wi-Fi 密码。'
                : '确保机器狗已停稳并靠近手机。首次操作时请允许附近设备权限，核对机身序列号并完成系统配对。写入网络可能中断当前连接。',
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: LinearProgressIndicator(),
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_message!),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        OutlinedButton(
          onPressed: _busy ? null : () => _start(false),
          child: const Text('检查连接'),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _start(true),
          child: Text(widget.robot.demo ? '模拟配网' : '配置 Wi-Fi'),
        ),
      ],
    ),
  );
}
