import 'dart:async';

import 'package:d1_partner/src/official/functions_view.dart';
import 'package:d1_partner/src/robot.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _DemoRobot extends RobotSdk {
  @override
  bool get demo => true;
}

class _ChangingRobot extends _DemoRobot {
  bool expired = false, revoked = false;
  @override
  Future<List<RobotDevice>> devices() async {
    if (expired) throw const RobotException('登录已过期', expired: true);
    if (revoked) return [];
    return super.devices();
  }
}

class _ReadOnlyRobot extends _DemoRobot {
  @override
  Future<List<RobotDevice>> devices() async => [
    const RobotDevice(
      sn: 'DEMO-RO',
      name: '观察设备',
      model: 'X9',
      online: true,
      capabilities: {'control': false},
    ),
  ];
}

class _ChannelRobot extends RobotSdk {
  @override
  bool get demo => false;
  @override
  bool get deviceAdmin => true;
  @override
  bool get otaAdmin => true;
}

Future<void> _open(
  WidgetTester tester,
  RobotSdk robot, {
  Size size = const Size(390, 780),
  String account = 'demo',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await robot.login(account, '');
  var signedIn = true;
  await tester.pumpWidget(
    MaterialApp(
      routes: {
        '/control': (context) {
          final d = ModalRoute.of(context)!.settings.arguments! as RobotDevice;
          return Scaffold(body: Text('控制 ${d.displayName} · ${d.name}'));
        },
      },
      home: StatefulBuilder(
        builder: (_, update) => signedIn
            ? FunctionsView(
                robot: robot,
                account: account,
                onExit: () => update(() => signedIn = false),
              )
            : const Scaffold(body: Text('请登录')),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('本机别名按账号及设备隔离，原名可独立编辑，监看和接管传递显示名', (t) async {
    final robot = _DemoRobot();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('com.qyrobot.sdk/v1');
    final prefs = <String, String>{};
    messenger.setMockMethodCallHandler(channel, (call) async {
      final key = '${call.arguments["demo"]}/${call.arguments["key"]}';
      if (call.method == 'readPreferences') return prefs[key];
      if (call.method == 'writePreferences') {
        prefs[key] = call.arguments['value'] as String;
        return null;
      }
      throw StateError('本机别名不应发起服务端调用');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await _open(t, robot);
    final detail = find.byKey(const Key('info-DEMO-D1-01'));
    final aliasButton = find.byKey(const Key('edit-alias'));
    await _tap(t, detail);
    await _tap(t, aliasButton);
    await t.enterText(find.byKey(const Key('device-alias')), ' 西门岗 ');
    await _tap(t, find.text('保存别名'));
    expect(find.text('西门岗'), findsOneWidget);
    expect(find.text('巡检一号'), findsOneWidget);
    expect((await robot.devices()).first.name, '巡检一号');
    expect(await robot.readDeviceAliases(), {'DEMO-D1-01': '西门岗'});
    await _tap(t, find.text('编辑资料'));
    final name = find.byKey(const Key('device-name'));
    expect(t.widget<TextField>(name).controller!.text, '巡检一号');
    await t.enterText(name, '新设备名');
    await _tap(t, find.text('保存修改'));
    await _tap(t, find.text('确认保存'));
    expect(find.text('西门岗'), findsOneWidget);
    expect(find.text('新设备名'), findsOneWidget);
    await _tap(t, find.byTooltip('关闭'));
    await _tap(t, find.byTooltip('刷新设备'));
    expect(find.text('西门岗'), findsOneWidget);
    expect(find.text('巡检二号'), findsOneWidget);
    await _tap(t, find.byTooltip('搜索设备'));
    final search = find.byKey(const Key('device-search'));
    for (final query in ['西门岗', '新设备名']) {
      await t.enterText(search, query);
      await t.pumpAndSettle();
      expect(
        find
            .text('西门岗', findRichText: false)
            .evaluate()
            .where((x) => x.widget is Text),
        hasLength(1),
      );
      expect(find.text('巡检二号'), findsNothing);
    }
    await _tap(t, find.byTooltip('关闭搜索'));
    await _tap(t, find.byTooltip('监看'));
    expect(find.text('西门岗'), findsOneWidget);
    await _tap(t, find.byKey(const Key('monitor-DEMO-D1-01')));
    await _tap(t, find.text('进入控制'));
    expect(find.text('控制 西门岗 · 新设备名'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await robot.logout();
    await _open(t, robot, account: 'second');
    expect(find.text('西门岗'), findsNothing);
    expect(find.text('巡检一号'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await robot.logout();
    await _open(t, robot);
    expect(find.text('西门岗'), findsOneWidget);
    await _tap(t, detail);
    await _tap(t, aliasButton);
    await _tap(t, find.text('清除别名'));
    expect(await robot.readDeviceAliases(), isEmpty);
    expect(find.text('西门岗'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  for (final expired in [true, false]) {
    testWidgets('配网过程中撤销设备或登录权限，自动关闭配网弹窗（过期 $expired）', (t) async {
      final robot = _ChangingRobot();
      await _open(t, robot);
      await _tap(t, find.byKey(const Key('info-DEMO-D1-01')));
      await _tap(t, find.text('蓝牙配网'));
      expect(find.text('模拟配网'), findsOneWidget);
      robot.expired = expired;
      robot.revoked = true;
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.text('模拟配网'), findsNothing);
      if (expired) {
        expect(find.text('设备管理'), findsNothing);
        expect(find.text('请登录'), findsOneWidget);
      } else {
        expect(find.text('设备当前不可用'), findsOneWidget);
      }
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('系统文件选择期间退到后台，回来后保留账号和详情并确认上传结果', (t) async {
    final robot = _ChannelRobot();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('com.qyrobot.sdk/v1');
    final picked = Completer<Map<String, Object>>();
    var calls = 0;
    const sn = 'TESTD1000000001';
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'audioUpload') {
        calls++;
        return picked.future;
      }
      if (call.method == 'devices')
        return [
          {
            'sn': sn,
            'name': '上传测试',
            'model': 'D1',
            'enabled': true,
            'online': true,
            'capabilities': {'control': true},
          },
        ];
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await _open(t, robot);
    await _tap(t, find.byKey(const Key('info-$sn')));
    await _tap(t, find.text('上传音频'));
    expect(calls, 0);
    await t.tap(find.text('确认上传'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(calls, 1);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    picked.complete({'id': 'sample', 'name': '测试音频.mp3', 'size': 3000});
    await t.pumpAndSettle();
    expect(find.textContaining('已上传，进入控制后'), findsOneWidget);
    expect(find.text('设备管理'), findsOneWidget);
    expect((await robot.devices()).single.sn, sn);
    await t.pumpWidget(const SizedBox.shrink());
  });

  test('仅明确确认后可写入，离线变更在登出后清除', () async {
    final robot = _DemoRobot();
    const sn = 'DEMO-D1-01';
    await expectLater(robot.otaStatus(sn), throwsA(isA<RobotException>()));
    await robot.login('demo', '');
    await expectLater(
      robot.updateDevice(sn, name: '新名称', confirmed: false),
      throwsA(isA<RobotException>()),
    );
    expect((await robot.devices()).first.name, '巡检一号');
    await robot.updateDevice(sn, name: ' 新名称 ', remark: '', confirmed: true);
    final device = (await robot.devices()).first;
    expect(device.name, '新名称');
    expect(device.remark, '');
    expect(device.capabilities['cameras'], 4);
    await robot.bindDevice(
      'DEMO-NEW',
      activationCode: '',
      remark: '新设备',
      confirmed: true,
    );
    expect((await robot.devices()).first.sn, 'DEMO-NEW');
    await robot.unbindDevice(
      'DEMO-NEW',
      password: '',
      activationCodeAction: ActivationCodeAction.reset,
      confirmed: true,
    );
    expect((await robot.devices()).length, 3);
    await robot.logout();
    await robot.login('other', '');
    expect((await robot.devices()).first.name, '巡检一号');
  });

  test('离线升级拒绝重复发起，取消后有终态，安装阶段不可取消', () async {
    final robot = _DemoRobot();
    const sn = 'DEMO-D1-01';
    await robot.login('demo', '');
    final release = (await robot.otaStatus(sn)).releases.single;
    await robot.startOta(sn, release.id, confirmed: true);
    final active = await robot.otaStatus(sn);
    expect(active.hasActiveTask, isTrue);
    await expectLater(
      robot.startOta(sn, release.id, confirmed: true),
      throwsA(isA<RobotException>()),
    );
    await expectLater(
      robot.cancelOta(sn, 'other', confirmed: true),
      throwsA(isA<RobotException>()),
    );
    await robot.cancelOta(sn, active.tasks.first.id, confirmed: true);
    final done = await robot.otaStatus(sn);
    expect(done.tasks.first.status, 'cancelled');
    expect(done.hasActiveTask, isFalse);
    expect(
      const RobotOtaTask(
        id: 'test',
        version: '2',
        status: 'installing',
        progress: 77,
      ).canCancel,
      isFalse,
    );
    expect((await robot.otaStatus('DEMO-D1-03')).ready, isFalse);
  });

  test('通过内存通道核对设备维护参数、可用版本和任务进度', () async {
    final robot = _ChannelRobot();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('com.qyrobot.sdk/v1');
    const sn = 'TESTD1000000001';
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'deviceOtaStatus') {
        return {
          'currentVersion': '1.1',
          'ready': true,
          'releases': [
            {'version': '1.2', 'id': '2', 'size': 16000000},
          ],
          'tasks': [
            {
              'id': 'task',
              'version': '1.2',
              'progress': 41,
              'status': 'downloading',
            },
          ],
        };
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await robot.login('user', 'sample');
    await robot.bindDevice(sn, activationCode: 'abcdefgh', confirmed: true);
    await robot.updateDevice(sn, remark: '备注', confirmed: true);
    final state = await robot.otaStatus(sn);
    expect(state.currentVersion, '1.1');
    expect(state.tasks.single.progress, 41);
    await robot.cancelOta(sn, state.tasks.single.id, confirmed: true);
    await robot.startOta(sn, state.releases.single.id, confirmed: true);
    await robot.unbindDevice(
      sn,
      password: 'sample',
      activationCodeAction: ActivationCodeAction.reuse,
      confirmed: true,
    );
    expect(calls.map((e) => e.method), [
      'login',
      'deviceBind',
      'deviceUpdate',
      'deviceOtaStatus',
      'deviceOtaCancel',
      'deviceOtaStart',
      'deviceUnbind',
    ]);
    expect(calls[1].arguments['activationCode'], 'ABCDEFGH');
    expect(calls[2].arguments, {'sn': sn, 'remark': '备注', 'confirmed': true});
    expect(calls[4].arguments['taskId'], 'task');
    expect(calls[5].arguments['releaseId'], '2');
    expect(calls[6].arguments['activationCodeAction'], 'reuse');
  });

  testWidgets('绑定仅使用模拟设备，取消确认不写入，解绑后返回列表', (t) async {
    final robot = _DemoRobot();
    await _open(t, robot);
    await _tap(t, find.byTooltip('绑定设备'));
    expect(find.byKey(const Key('device-secret')), findsNothing);
    await _tap(t, find.text('绑定'));
    await _tap(t, find.text('取消'));
    expect((await robot.devices()).length, 3);
    await _tap(t, find.text('绑定'));
    await _tap(t, find.text('确认绑定'));
    expect((await robot.devices()).length, 4);
    final first = (await robot.devices()).first;
    await _tap(t, find.byKey(Key('info-${first.sn}')));
    await _tap(t, find.text('解绑设备'));
    expect(find.byKey(const Key('device-secret')), findsNothing);
    await _tap(t, find.text('解绑'));
    await _tap(t, find.text('确认解绑'));
    expect((await robot.devices()).length, 3);
    expect(find.text('机器人列表'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('小屏资料编辑、升级确认与取消任务', (t) async {
    final robot = _DemoRobot();
    await _open(t, robot, size: const Size(320, 568));
    await _tap(t, find.byKey(const Key('info-DEMO-D1-01')));
    expect(find.text('4 路'), findsOneWidget);
    await _tap(t, find.text('编辑资料'));
    await t.enterText(find.byKey(const Key('device-name')), '巡检西门');
    await _tap(t, find.text('保存修改'));
    await _tap(t, find.text('确认保存'));
    expect((await robot.devices()).first.name, '巡检西门');
    await _tap(t, find.text('机器人升级'));
    await _tap(t, find.text('更新机器人'));
    await _tap(t, find.text('确认更新'));
    await _tap(t, find.text('取消任务'));
    await _tap(t, find.text('确认取消任务'));
    expect(find.textContaining('已取消'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('无控制授权的型号不显示写入入口且不能接管', (t) async {
    await _open(t, _ReadOnlyRobot(), size: const Size(768, 380));
    final card = t.widget<InkWell>(find.byKey(const Key('control-DEMO-RO')));
    expect(card.onTap, isNull);
    await _tap(t, find.byKey(const Key('info-DEMO-RO')));
    expect(find.text('X9'), findsOneWidget);
    expect(find.text('编辑资料'), findsNothing);
    expect(find.text('解绑设备'), findsNothing);
    expect(find.text('机器人升级'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
