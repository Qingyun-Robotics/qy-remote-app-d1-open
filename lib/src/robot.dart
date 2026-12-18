import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    this.remark = '',
    this.enabled = true,
    this.online = false,
    this.dog = false,
    this.power,
  });
  final String sn, name, remark;
  final bool enabled, online, dog;
  final double? power;
  factory RobotDevice._from(Map m) => RobotDevice(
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

  bool _loggedIn = false, _locked = false;
  static const _samples = [
    RobotDevice(
      sn: 'DEMO-D1-01',
      name: '巡检一号',
      remark: '厂区东门',
      online: true,
      dog: true,
      power: 86,
    ),
    RobotDevice(
      sn: 'DEMO-D1-02',
      name: '巡检二号',
      remark: '仓储区',
      online: true,
      dog: true,
      power: 64,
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

  Future<void> login(String account, String password) async {
    if (!demo) {
      await _call('login', {
        'endpoint': _server,
        'account': account.trim(),
        'password': password,
      });
    }
    _loggedIn = true;
  }

  Future<void> logout() async {
    _loggedIn = false;
    _locked = false;
    if (!demo) await _call('logout');
  }

  Future<List<RobotDevice>> devices() async {
    if (!_loggedIn) throw const RobotException('请先登录', expired: true);
    if (demo) return _samples;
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
    _locked = false;
    if (!demo) await _call('leave');
  }

  Future<void> action(String name, [String value = '']) async {
    if (!demo) await _call('action', {'name': name, 'value': value});
  }

  Future<void> camera(String mode) async {
    if (demo) return;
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
    if (robot.demo) return _SampleFeed(sn);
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
