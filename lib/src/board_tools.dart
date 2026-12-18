part of 'robot.dart';

/// 仅返回已确认的灯态，调用失败时由界面显示「未知」。
class RobotLights {
  const RobotLights({this.near = false, this.far = false, this.warn = false});
  final bool near, far, warn;
  factory RobotLights._from(Map m) {
    if (m['near'] is! bool || m['far'] is! bool || m['warn'] is! bool) {
      throw const RobotException('灯态未确认');
    }
    return RobotLights(near: m['near'], far: m['far'], warn: m['warn']);
  }
}

class RobotNetwork {
  const RobotNetwork(
    this.network, {
    required this.wifi,
    required this.cellular,
    required this.ready,
  });
  final String network;
  final bool wifi, cellular, ready;
  String get label => switch (network) {
    'wifi' => 'Wi-Fi',
    'cellular' => '蜂窝网络',
    _ => '未知',
  };
  factory RobotNetwork._from(Map m) => RobotNetwork(
    m['network'] as String? ?? 'unknown',
    wifi: m['wifi'] == true,
    cellular: m['cellular'] == true,
    ready: m['ready'] == true,
  );
}

extension BoardTools on RobotSdk {
  static final _sampleLights = Expando<RobotLights>();
  static final _sampleNetwork = Expando<RobotNetwork>();
  Future<void> cancelProvisioning() async {
    if (demo) return;
    try {
      await _call('wifiCancel');
    } on RobotException {
      /* 会话可能已关闭 */
    }
  }

  void _resetBoardDemo() {
    _sampleLights[this] = null;
    _sampleNetwork[this] = null;
  }

  void _checkBoard() {
    if (!_loggedIn) throw const RobotException('请先登录', expired: true);
    if (_locked) throw const RobotException('控制已锁定');
  }

  Future<RobotLights> lightStatus() async {
    _checkBoard();
    if (demo) return _sampleLights[this] ?? const RobotLights();
    return RobotLights._from(await _feature('lightStatus', {}));
  }

  Future<RobotLights> setLight(String name) async {
    _checkBoard();
    if (!const {
      'nearOn',
      'nearOff',
      'farOn',
      'farOff',
      'warnOn',
      'warnOff',
      'warnMode',
      'allOff',
    }.contains(name)) {
      throw const RobotException('不支持的灯光操作');
    }
    if (!demo)
      return RobotLights._from(await _feature('lightSet', {'name': name}));
    final old = await lightStatus();
    await action(name);
    return _sampleLights[this] = switch (name) {
      'allOff' => const RobotLights(),
      'nearOn' => RobotLights(near: true, warn: old.warn),
      'farOn' => RobotLights(far: true, warn: old.warn),
      _ => RobotLights(
        near: old.near && name != 'nearOff',
        far: old.far && name != 'farOff',
        warn: name == 'warnOn' || old.warn && name != 'warnOff',
      ),
    };
  }

  Future<RobotNetwork> networkStatus() async {
    _checkBoard();
    if (demo)
      return _sampleNetwork[this] ??
          const RobotNetwork('wifi', wifi: true, cellular: true, ready: true);
    return RobotNetwork._from(await _feature('networkStatus', {}));
  }

  Future<RobotNetwork> switchNetwork({
    required bool wifi,
    required bool confirmed,
  }) async {
    _checkBoard();
    if (!confirmed) throw const RobotException('需要确认切换网络');
    if (demo)
      return _sampleNetwork[this] = RobotNetwork(
        wifi ? 'wifi' : 'cellular',
        wifi: wifi,
        cellular: true,
        ready: true,
      );
    return RobotNetwork._from(
      await _feature('networkSwitch', {'wifi': wifi, 'confirmed': true}),
    );
  }

  /// 密码只在 Android SDK 提供的原生窗口中输入。
  Future<String?> provisionWifi(String sn, {required bool write}) async {
    if (!_loggedIn) throw const RobotException('请先登录', expired: true);
    if (demo) return write ? '离线演示完成，未写入设备' : '离线演示 · 已连接 Wi-Fi';
    return await _feature(write ? 'wifiProvision' : 'wifiCheck', {'sn': sn})
        as String?;
  }
}
