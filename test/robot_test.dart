import 'dart:async';

import 'package:d1_partner/src/robot.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// 走原生接口分支，所有调用均由测试进程拦截，无需 Android 设备或网络。
class _ChannelRobot extends RobotSdk {
  @override
  bool get demo => false;
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('com.qyrobot.sdk/v1');
  final expired = throwsA(
    isA<RobotException>().having((e) => e.expired, 'expired', isTrue),
  );
  late _ChannelRobot robot;
  late List<MethodCall> calls;
  late Map<String, Object?> replies;
  Iterable<String> methods() => calls.map((call) => call.method);

  setUp(() {
    robot = _ChannelRobot();
    calls = [];
    replies = {'devices': []};
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final result = replies[call.method];
      if (result is PlatformException) throw result;
      return result;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('版本自检无需登录，未安装插件时给出中文提示', () async {
    replies['version'] = 'test-1.0';
    expect(await robot.version(), 'test-1.0');
    expect(methods(), ['version']);
    messenger.setMockMethodCallHandler(channel, null);
    await expectLater(
      robot.version(),
      throwsA(
        isA<RobotException>().having(
          (e) => e.message,
          'message',
          contains('注册机器人 SDK'),
        ),
      ),
    );
  });

  test('登录只去掉账号首尾空格，设备解析兼容整数电量及缺省字段', () async {
    replies['devices'] = [
      {
        'sn': 'TEST-01',
        'name': '一号',
        'remark': '东门',
        'enabled': true,
        'online': true,
        'dog': true,
        'power': 87,
      },
      {'sn': 'TEST-02', 'name': '二号'},
    ];
    await expectLater(robot.devices(), expired);
    expect(calls, isEmpty);
    await robot.login('  user  ', ' sample ');
    final devices = await robot.devices();
    expect(methods(), ['login', 'devices']);
    expect(calls.first.arguments, {
      'endpoint': const String.fromEnvironment('QY_SERVER'),
      'account': 'user',
      'password': ' sample ',
    });
    final first = devices.first;
    expect([first.sn, first.name, first.remark], ['TEST-01', '一号', '东门']);
    expect(first.enabled && first.online && first.dog, isTrue);
    expect(first.power, 87.0);
    expect(devices.last.remark, isEmpty);
    expect(devices.last.power, isNull);
    expect(
      devices.last.enabled || devices.last.online || devices.last.dog,
      isFalse,
    );
  });

  test('普通业务错误允许重试，登录过期后阻止再次请求，直到重新登录', () async {
    await robot.login('user', 'sample');
    replies['devices'] = PlatformException(code: 'FAILED', message: '加载失败');
    await expectLater(
      robot.devices(),
      throwsA(
        isA<RobotException>()
            .having((e) => e.expired, 'expired', isFalse)
            .having((e) => e.toString(), 'message', '加载失败'),
      ),
    );
    replies['devices'] = PlatformException(code: 'EXPIRED', message: '登录过期');
    await expectLater(robot.devices(), expired);
    await expectLater(robot.devices(), expired);
    expect(methods(), ['login', 'devices', 'devices']);
    replies['devices'] = [];
    await robot.login('user', 'sample');
    expect(await robot.devices(), isEmpty);
  });

  test('运动分量包含边界值时按底盘四轴转发', () async {
    const drive = [1.0, -1.0, 0.0, 0.25];
    await robot.move(drive);
    await robot.stop();
    expect(methods(), ['move', 'stop']);
    expect(calls[0].arguments, {'axes': drive});
  });

  test('无效分量先等待停止完成，再报告异常，禁止转发运动', () async {
    final stopped = Completer<void>();
    replies['stop'] = stopped.future;
    final invalid = throwsA(
      isA<RobotException>().having((e) => e.message, 'message', contains('分量')),
    );
    var finished = false;
    final result = expectLater(
      robot.move([0, 0, 0]),
      invalid,
    ).then((_) => finished = true);
    await Future<void>.delayed(Duration.zero);
    expect(methods(), ['stop']);
    expect(finished, isFalse);
    stopped.complete();
    await result;
    await expectLater(robot.move([double.nan, 0, 0, 0]), invalid);
    await expectLater(robot.move([0, 0, -1.01, 0]), invalid);
    await expectLater(robot.move([0, 0, 0, double.infinity]), invalid);
    await expectLater(robot.move([0, 0, 0, 0, 0]), invalid);
    expect(methods(), List.filled(5, 'stop'));
  });

  test('监看、控制、急停、离开会话与退出账号分别调用对应接口', () async {
    replies['status'] = {'ready': true, 'video': true};
    await robot.login('user', 'sample');
    await robot.stopMonitors();
    expect(await robot.status(), replies['status']);
    await robot.mic(true);
    await robot.action('speak', '测试播报');
    await robot.mic(false);
    await robot.emergency();
    await robot.leave();
    expect(await robot.devices(), isEmpty);
    await robot.logout();
    await expectLater(robot.devices(), expired);
    expect(methods(), [
      'login',
      'stopMonitors',
      'status',
      'mic',
      'action',
      'mic',
      'emergency',
      'leave',
      'devices',
      'logout',
    ]);
    expect(calls[3].arguments, {'enabled': true});
    expect(calls[4].arguments, {'name': 'speak', 'value': '测试播报'});
    expect(calls[5].arguments, {'enabled': false});
  });
}
