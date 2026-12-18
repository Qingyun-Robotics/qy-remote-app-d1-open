import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

part 'device_tools.dart';
part 'audio_tools.dart';
part 'camera_tools.dart';
part 'board_tools.dart';

/// SDK 的公开 Flutter 接口。页面只使用业务对象，无需保管会话凭证。
class RobotException implements Exception {
  const RobotException(this.message, {this.expired = false});
  final bool expired;
  final String message;
  @override
  String toString() => message;
}

class RobotDevice {
  const RobotDevice({
    required this.sn,
    required this.name,
    this.alias = '',
    this.remark = '',
    this.enabled = true,
    this.online = false,
    this.dog = false,
    this.power,
    this.model = 'D1',
    this.capabilities = const {},
  });
  final String sn, name, remark, model;

  /// 本机当前账号给该设备设置的显示名，始终与服务端的 name 分开。
  final String alias;
  String get displayName {
    if (alias.trim().isNotEmpty) return alias.trim();
    final original = name.trim();
    return original.isEmpty || original == '未命名' ? sn : original;
  }

  RobotDevice withAlias(String value) => alias == value
      ? this
      : RobotDevice(
          sn: sn,
          name: name,
          alias: value,
          remark: remark,
          enabled: enabled,
          online: online,
          dog: dog,
          power: power,
          model: model,
          capabilities: capabilities,
        );

  final Map<String, dynamic> capabilities;
  bool get supportsControl => model == 'D1' && capabilities['control'] != false;
  final bool enabled, online, dog;
  final double? power;
  factory RobotDevice._from(Map m) => RobotDevice(
    model: m['model'] as String? ?? 'unknown',
    capabilities: Map<String, dynamic>.unmodifiable(
      Map<String, dynamic>.from(m['capabilities'] as Map? ?? const {}),
    ),
    sn: m['sn'] as String,
    name: m['name'] as String,
    remark: m['remark'] as String? ?? '',
    enabled: m['enabled'] == true,
    online: m['online'] == true,
    dog: m['dog'] == true,
    power: (m['power'] as num?)?.toDouble(),
  );
}

/// 单个 Flutter 引擎使用一个实例。服务地址由项目方提供，空值仅演示界面。
class RobotSdk {
  static const _channel = MethodChannel('com.qyrobot.sdk/v1');
  static const _server = String.fromEnvironment('QY_SERVER');
  static bool get liveConfigured => _server.isNotEmpty;
  bool get demo => !liveConfigured;

  /// 构建时限定维护入口。服务端仍须独立校验账号、设备和操作权限。
  bool get deviceAdmin => demo || const bool.fromEnvironment('QY_DEVICE_ADMIN');
  bool get networkAdmin =>
      demo || const bool.fromEnvironment('QY_NETWORK_ADMIN');
  bool get otaAdmin => demo || const bool.fromEnvironment('QY_OTA_ADMIN');

  bool _loggedIn = false, _locked = false;
  List<RobotDevice> _demoDevices = [..._samples];
  String _demoUser = '';
  final _fallback = <String, String>{};
  static const _samples = [
    RobotDevice(
      sn: 'DEMO-D1-01',
      name: '巡检一号',
      remark: '厂区东门',
      online: true,
      dog: true,
      power: 86,
      capabilities: {
        'control': true,
        'cameras': 4,
        'temperature': 37.6,
        'cpuTemperature': 45.3,
        'ble': true,
      },
    ),
    RobotDevice(
      sn: 'DEMO-D1-02',
      name: '巡检二号',
      remark: '仓储区',
      online: true,
      dog: true,
      power: 64,
      capabilities: {'control': true, 'cameras': 1, 'ble': true},
    ),
    RobotDevice(sn: 'DEMO-D1-03', name: '巡检三号', remark: '充电区'),
  ];

  /// 在 Android 上做本地二进制自检，不连接服务器。
  Future<String> version() async => await _call('version') as String;

  Future<dynamic> _call(
    String method, [
    Map<String, Object> args = const {},
  ]) async {
    try {
      return await _channel.invokeMethod<dynamic>(method, args);
    } on PlatformException catch (e) {
      if (e.code == 'EXPIRED') _loggedIn = false;
      throw RobotException(e.message ?? '操作未完成', expired: e.code == 'EXPIRED');
    } on MissingPluginException {
      throw const RobotException('请在 Android 工程中安装并注册机器人 SDK');
    }
  }

  Future<dynamic> _feature(String name, Map<String, Object> args) async {
    if (!_loggedIn) throw const RobotException('请先登录', expired: true);
    if (demo) throw const RobotException('演示数据不可用');
    final permitted = switch (name) {
      'deviceBind' || 'deviceUnbind' || 'deviceUpdate' => deviceAdmin,
      'networkSwitch' || 'wifiProvision' || 'wifiCheck' => networkAdmin,
      'deviceOtaStart' || 'deviceOtaCancel' => otaAdmin,
      _ => true,
    };
    if (!permitted) throw const RobotException('当前应用未启用此维护功能');
    return _call(name, args);
  }

  /// 仅用于界面偏好，按服务和登录账号隔离。请勿写入凭据或个人资料。
  Future<String?> readPreferences(String key) async {
    if (!_loggedIn) return null;
    final args = {'key': key, if (demo) 'demo': _demoUser};
    try {
      return await _channel.invokeMethod<String>('readPreferences', args);
    } on MissingPluginException {
      return _fallback['$_demoUser/$key'];
    } on PlatformException {
      throw const RobotException('读取偏好失败');
    }
  }

  Future<void> writePreferences(String key, String value) async {
    if (!_loggedIn) throw const RobotException('请先登录', expired: true);
    final args = {'key': key, 'value': value, if (demo) 'demo': _demoUser};
    try {
      await _channel.invokeMethod<void>('writePreferences', args);
    } on MissingPluginException {
      _fallback['$_demoUser/$key'] = value;
    } on PlatformException {
      throw const RobotException('保存偏好失败');
    }
  }

  Future<void> login(String account, String password) async {
    if (!demo) {
      await _call('login', {
        'endpoint': _server,
        'account': account.trim(),
        'password': password,
        if (deviceAdmin) 'deviceAdmin': true,
        if (networkAdmin) 'networkAdmin': true,
        if (otaAdmin) 'otaAdmin': true,
      });
    }
    if (demo) {
      _resetDemoCamera();
      _resetBoardDemo();
      _locked = false;
    }
    _demoUser = demo ? account.trim() : '';
    _demoDevices = [..._samples];
    _loggedIn = true;
  }

  Future<void> logout() async {
    _loggedIn = false;
    if (demo) {
      _resetDemoCamera();
      _resetBoardDemo();
    }
    _demoUser = '';
    _demoDevices = [..._samples];
    _locked = false;
    if (!demo) await _call('logout');
  }

  Future<List<RobotDevice>> devices() async {
    if (!_loggedIn) throw const RobotException('请先登录', expired: true);
    if (demo) return List.unmodifiable(_demoDevices);
    final items = await _call('devices') as List;
    return items
        .map((x) => RobotDevice._from(x as Map))
        .toList(growable: false);
  }

  Future<void> stopMonitors() async {
    if (!demo) await _call('stopMonitors');
  }

  Future<Map<String, dynamic>> status() async {
    if (demo) {
      final ready = _loggedIn && !_locked;
      return {
        'ready': ready,
        'dog': ready,
        'temp': 37.6,
        'cameras': _demoCameraStatus,
        'video': ready,
        if (_locked) 'error': '模拟急停，请退出后重新进入',
      };
    }
    return Map<String, dynamic>.from(await _call('status') as Map);
  }

  /// 按住时每 100 ms 更新，松开必须立即 stop。实际执行以设备为准。
  Future<void> move(List<double> axes) async {
    if (axes.length != 4 || axes.any((v) => !v.isFinite || v.abs() > 1)) {
      await stop();
      throw const RobotException('方向分量或数量无效');
    }
    if (!demo) await _call('move', {'axes': List<double>.of(axes)});
  }

  Future<void> stop() async {
    if (!demo) await _call('stop');
  }

  Future<void> emergency() async {
    if (demo) {
      _locked = true;
      return;
    }
    await _call('emergency');
  }

  Future<void> leave() async {
    if (demo) {
      _resetDemoCamera();
      _resetBoardDemo();
    }
    _locked = false;
    if (!demo) await _call('leave');
  }

  Future<void> action(String name, [String value = '']) async {
    if (!demo) await _call('action', {'name': name, 'value': value});
  }

  Future<void> camera(String mode) async {
    if (demo) {
      _checkBoard();
      _demoSelectCamera(mode);
      return;
    }
    await _call('camera', {'mode': mode});
  }

  Future<void> mic(bool enabled) async {
    if (!demo) await _call('mic', {'enabled': enabled});
  }
}

/// 视频控件具有会话生命周期。control=true 仅在用户明确同意接管后使用。
class RobotVideo extends StatelessWidget {
  const RobotVideo({
    super.key,
    required this.robot,
    required this.sn,
    this.control = false,
  });
  final RobotSdk robot;
  final String sn;
  final bool control;
  @override
  Widget build(BuildContext context) {
    if (robot.demo)
      return control ? DemoCameraInset(robot: robot, sn: sn) : _SampleFeed(sn);
    return AndroidView(
      key: ValueKey((sn, control)),
      viewType: 'com.qyrobot.sdk/video',
      creationParamsCodec: const StandardMessageCodec(),
      creationParams: {'sn': sn, 'control': control},
    );
  }
}

class _SampleFeed extends StatelessWidget {
  const _SampleFeed(this.sn);
  final String sn;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final small = box.maxHeight < 150;
      return ColoredBox(
        color: const Color(0xff0c1b2e),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _Grid(sn.endsWith('1'))),
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.videocam_outlined,
                      size: small ? 24 : 38,
                      color: const Color(0xff95bce2),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '模拟画面 · ${sn.split('-').last}',
                      style: TextStyle(
                        color: const Color(0xffc0daf3),
                        fontSize: small ? 11 : 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Grid extends CustomPainter {
  _Grid(this.teal);
  final bool teal;
  @override
  void paint(Canvas c, Size s) {
    final center = s.center(Offset.zero);
    final p = Paint()
      ..shader = RadialGradient(
        colors: [
          teal ? const Color(0xff133e46) : const Color(0xff183a60),
          const Color(0xff0a1420),
        ],
        radius: .78,
      ).createShader(Offset.zero & s);
    c.drawRect(Offset.zero & s, p);
    final lines = Paint()
      ..color = const Color(0x154aa8e6)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (double x = center.dx % 26; x < s.width; x += 26) {
      c.drawLine(Offset(x, 0), Offset(x, s.height), lines);
    }
    for (double y = center.dy % 26; y < s.height; y += 26) {
      c.drawLine(Offset(0, y), Offset(s.width, y), lines);
    }
    for (final r in [.31, .43]) {
      c.drawCircle(center, s.shortestSide * r, lines);
    }
  }

  @override
  bool shouldRepaint(_Grid old) => old.teal != teal;
}
