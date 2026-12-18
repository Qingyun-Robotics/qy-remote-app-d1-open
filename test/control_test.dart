import 'dart:async';

import 'package:d1_partner/src/control.dart';
import 'package:d1_partner/src/robot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// 仅使用离线演示。记录的是公开 SDK 调用，不需要联网或启动机器人。
class _Robot extends RobotSdk {
  @override
  bool get demo => true;
  @override
  Future<String?> readPreferences(String key) async => null;
  final motions = <List<double>>[];
  final events = <String>[];
  bool video = true, dog = true, failStop = false, expired = false;
  String? error;
  Completer<void>? release, openMic, moving, stopping;

  @override
  Future<Map<String, dynamic>> status() async {
    if (expired) throw const RobotException('登录过期', expired: true);
    final snapshot = await super.status();
    if (!video) snapshot['video'] = false;
    if (!dog) snapshot['dog'] = false;
    if (error != null) snapshot['error'] = error!;
    return snapshot;
  }

  @override
  Future<void> move(List<double> axes) async {
    motions.add(axes);
    await moving?.future;
  }

  @override
  Future<void> camera(String mode) async {
    events.add('camera:$mode');
  }

  @override
  Future<void> stop() async {
    events.add('stop');
    await stopping?.future;
    if (failStop) throw const RobotException('设备离线');
  }

  @override
  Future<void> emergency() async {
    events.add('emergency');
    await super.emergency();
  }

  @override
  Future<void> mic(bool enabled) async {
    events.add('mic:$enabled');
    if (enabled) await openMic?.future;
  }

  @override
  Future<void> action(String name, [String value = '']) async {
    events.add('$name:$value');
  }

  @override
  Future<void> leave() async {
    events.add('leave');
    await release?.future;
    await super.leave();
  }
}

Future<_Robot> _open(
  WidgetTester t, {
  Size size = const Size(390, 844),
  bool compact = true,
}) async {
  final r = _Robot();
  await r.login('demo', 'demo');
  final d = (await r.devices()).first;
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData.dark(),
      routes: {
        '/control': (_) => ControlPage(robot: r, device: d, compact: compact),
      },
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).pushNamed('/control'),
            child: const Text('进入'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('进入'));
  await t.pumpAndSettle();
  expect(
    compact ? find.text('按住方向键操作，松开停止') : find.byKey(const Key('stick-left')),
    findsOneWidget,
  );
  return r;
}

Future<TestGesture> _press(WidgetTester t, String label) =>
    t.startGesture(t.getCenter(find.byKey(ValueKey('hold-$label'))));

void main() {
  testWidgets('按住方向持续更新，滑出和取消触点后停止', (t) async {
    final r = await _open(t);
    final press = await _press(t, '前进');
    await t.pump(const Duration(milliseconds: 210));
    expect(r.motions.length, greaterThanOrEqualTo(2));
    expect(r.motions.first, [0, .4, 0, 0]);
    await press.moveBy(const Offset(130, 0));
    await t.pump();
    expect(r.events, ['stop']);
    final count = r.motions.length;
    await t.pump(const Duration(milliseconds: 300));
    expect(r.motions.length, count);
    await press.up();
    final next = await _press(t, '左转');
    expect(r.motions.last, [0, 0, -.4, 0]);
    await next.cancel();
    await t.pump();
    expect(r.events, ['stop', 'stop']);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('急停立即取消按住状态，重新入场前锁定运动', (t) async {
    final r = await _open(t);
    final press = await _press(t, '右移');
    await t.pump();
    await t.tap(find.byKey(const Key('emergency')));
    await t.pump();
    expect(r.events, containsAllInOrder(['stop', 'emergency']));
    expect(find.textContaining('已请求急停'), findsOneWidget);
    await press.up();
    final count = r.motions.length;
    await (await _press(t, '前进')).up();
    await t.pump(const Duration(milliseconds: 800));
    expect(r.motions.length, count);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('停止未确认时锁定输入，保留急停入口', (t) async {
    final r = await _open(t);
    r.failStop = true;
    await (await _press(t, '后退')).up();
    await t.pump();
    expect(find.textContaining('停止未确认'), findsOneWidget);
    await (await _press(t, '前进')).up();
    expect(r.motions.length, 1);
    await t.tap(find.byKey(const Key('emergency')));
    await t.pump();
    expect(r.events.last, 'emergency');
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('第二触点不切换面板，故障状态覆盖就绪标志', (t) async {
    final r = await _open(t);
    final press = await _press(t, '前进');
    await t.tap(find.byKey(const Key('tools')));
    await t.pump();
    expect(find.text('快捷操作'), findsNothing);
    r.error = '控制连接已中断';
    await t.pump(const Duration(milliseconds: 410));
    expect(r.events, ['stop']);
    expect(find.text('控制连接已中断'), findsOneWidget);
    final sent = r.motions.length;
    await press.up();
    await (await _press(t, '右转')).up();
    expect(r.motions.length, sent);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('控制权仍在时，断流也要停，画面恢复不重放', (t) async {
    final r = await _open(t);
    final press = await _press(t, '后退');
    r.video = false;
    await t.pump(const Duration(milliseconds: 450));
    expect(r.events, ['stop']);
    final count = r.motions.length;
    r.video = true;
    await t.pump(const Duration(milliseconds: 800));
    expect(r.motions.length, count);
    await press.up();
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('失焦取消运动，后台退出等到 SDK 释放后才返回', (t) async {
    final r = await _open(t);
    final press = await _press(t, '左移');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(r.events, ['stop']);
    await press.up();
    r.release = Completer<void>();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    expect(r.events, ['stop', 'leave']);
    expect(find.byType(ControlPage), findsOneWidget);
    r.release!.complete();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('进入'), findsOneWidget);
  });

  testWidgets('切换机身镜头先停止，等待新画面时禁止运动', (t) async {
    final r = await _open(t);
    await t.tap(find.byKey(const Key('tools')));
    await t.pumpAndSettle();
    r.video = false;
    await t.tap(find.text('机身 · 高清'));
    await t.pumpAndSettle();
    expect(r.events, ['stop', 'camera:hd']);
    expect(find.text('等待实时画面，运动已禁用'), findsOneWidget);
    await (await _press(t, '前进')).up();
    expect(r.motions, isEmpty);
    r.video = true;
    await t.pump(const Duration(milliseconds: 450));
    await (await _press(t, '前进')).up();
    await t.pump();
    expect(r.motions.single, [0, .4, 0, 0]);
    await t.tap(find.byKey(const Key('tools')));
    await t.pumpAndSettle();
    await t.tap(find.text('机身 · 自动'));
    await t.pumpAndSettle();
    expect(r.events, ['stop', 'camera:hd', 'stop', 'stop', 'camera:auto']);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('对讲松开后收到迟到的开麦结果，保持关闭', (t) async {
    final r = await _open(t);
    r.openMic = Completer<void>();
    final press = await _press(t, '按住说话');
    await press.up();
    await t.pump();
    expect(r.events, ['mic:true', 'mic:false']);
    r.openMic!.complete();
    await t.pump();
    expect(r.events.last, 'mic:false');
    expect(find.textContaining('对讲中'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('横竖屏、机身操作、播报及系统返回', (t) async {
    final r = await _open(t);
    for (final size in [
      const Size(320, 568),
      const Size(568, 320),
      const Size(520, 248),
      const Size(640, 320),
      const Size(1080, 1920),
      const Size(1200, 760),
    ]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(find.byKey(const Key('hold-前进')), findsOneWidget);
      expect(find.byKey(const Key('emergency')), findsOneWidget);
      await t.tap(find.byKey(const Key('tools')));
      await t.pumpAndSettle();
      expect(find.text('机身 · 自动'), findsOneWidget);
      expect(find.text('机身 · 高清'), findsOneWidget);
      await t.tap(find.byKey(const Key('tools')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    await t.tap(find.text('播报'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '  前方施工  ');
    await t.tap(find.text('发送播报'));
    await t.pumpAndSettle();
    expect(r.events, ['speak:前方施工']);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(r.events.last, 'leave');
    expect(find.text('进入'), findsOneWidget);
  });

  const landscape = Size(960, 480);
  final left = find.byKey(const Key('stick-left'));
  final right = find.byKey(const Key('stick-right'));
  final emergency = find.byKey(const Key('official-emergency'));

  Future<TestGesture> drag(WidgetTester t, Finder side, Offset delta) async {
    final gesture = await t.startGesture(t.getCenter(side));
    await gesture.moveBy(delta);
    await t.pump();
    return gesture;
  }

  Future<void> selectHD(WidgetTester t) async {
    await t.tap(find.byTooltip('切换镜头'));
    await t.pumpAndSettle();
    await t.tap(find.text('高清优先'));
    await t.pumpAndSettle();
  }

  testWidgets('触摸不移动，左杆水平为转向，右杆垂直无效，右杆水平为平移', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    final a = await t.startGesture(t.getCenter(left) + const Offset(-14, 7));
    await t.pump(const Duration(milliseconds: 110));
    expect(r.motions, isEmpty);
    await a.moveBy(const Offset(-15, 0));
    await t.pump();
    expect(r.motions.last, [0, 0, lessThan(0), 0]);
    await a.up();
    await t.pump();
    final b = await drag(t, right, const Offset(0, -15));
    expect(r.motions, hasLength(1));
    await b.moveBy(const Offset(14, 0));
    await t.pump();
    expect(r.motions.last, [greaterThan(0), 0, 0, 0]);
    await b.up();
    await t.pump();
    expect(r.events, ['stop', 'stop']);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('音量滑动只在松手时提交，初始显示未确认', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    await t.tap(find.byTooltip('音量'));
    await t.pumpAndSettle();
    expect(find.text('板端未确认'), findsNWidgets(2));
    final g = await t.startGesture(t.getCenter(find.byType(Slider).first));
    await g.moveBy(const Offset(20, 0));
    await t.pump();
    expect(r.events, isEmpty);
    await g.up();
    await t.pumpAndSettle();
    expect(r.events.single, startsWith('micGain:'));
    expect(find.textContaining('上次设置'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('全屏双摇杆同时控制，单侧松手只清该侧，双侧松手立即停车', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    final a = await drag(t, left, const Offset(12, -20));
    await t.pump();
    expect(r.motions.single[1], greaterThan(0));
    final b = await drag(t, right, const Offset(30, -15));
    await t.pump(const Duration(milliseconds: 110));
    expect(r.motions.last, [greaterThan(0), greaterThan(0), greaterThan(0), 0]);
    expect(r.motions.expand((a) => a).every((v) => v.abs() <= .4), isTrue);
    await a.up();
    await t.pump();
    expect(r.motions.last, [greaterThan(0), 0, 0, 0]);
    await b.up();
    await t.pump();
    expect(r.events, ['stop']);
    final count = r.motions.length;
    await t.pump(const Duration(milliseconds: 220));
    expect(r.motions.length, count);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('全屏摇杆滑出、断流和急停均撤销旧触点', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    final a = await drag(t, left, const Offset(0, -20));
    await t.pump();
    await a.moveBy(const Offset(150, 0));
    await t.pump();
    await a.moveBy(const Offset(-150, 0));
    await a.up();
    expect(r.events, ['stop']);
    expect(r.motions, hasLength(1));
    final b = await drag(t, right, const Offset(20, 0));
    r.video = false;
    await t.pump(const Duration(milliseconds: 410));
    expect(r.events, ['stop', 'stop']);
    final count = r.motions.length;
    r.video = true;
    await t.pump(const Duration(milliseconds: 410));
    await b.moveBy(const Offset(10, 0));
    await t.pump(const Duration(milliseconds: 110));
    expect(r.motions.length, count);
    await b.up();
    final c = await drag(t, left, const Offset(10, -20));
    await t.pump();
    await t.tap(emergency);
    await t.pump();
    await c.cancel();
    expect(r.events, ['stop', 'stop', 'stop', 'emergency']);
    expect(find.textContaining('已请求急停'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('全屏对讲滑动关闭、切换清晰度、灯光、喊话及面板中的急停', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    final talk = await t.startGesture(
      t.getCenter(find.byKey(const Key('official-ptt'))),
    );
    await t.pump();
    await talk.moveBy(const Offset(0, -100));
    await talk.up();
    await t.pump();
    expect(r.events, ['mic:true', 'mic:false']);
    await selectHD(t);
    expect(r.events.last, 'camera:hd');
    await t.tap(find.byTooltip('灯光'));
    await t.pumpAndSettle();
    await t.tap(find.text('近光灯'));
    await t.pumpAndSettle();
    expect(r.events.last, 'nearOn:');
    await t.tap(find.text('近光灯'));
    await t.pumpAndSettle();
    expect(r.events.last, 'nearOff:');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('文字喊话'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), ' 请让行 ');
    await t.tap(find.text('发送'));
    await t.pumpAndSettle();
    expect(r.events.last, 'speak:请让行');
    await t.tap(emergency);
    await t.pump();
    expect(r.events.last, 'emergency');
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('全屏控制页在横屏、窄屏、平板和输入法弹出时保留急停', (t) async {
    await _open(t, compact: false, size: landscape);
    for (final size in const [
      Size(320, 568),
      Size(568, 320),
      Size(520, 248),
      Size(568, 270),
      Size(600, 320),
      Size(720, 360),
      Size(1280, 800),
    ]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(emergency.hitTestable(), findsOneWidget);
      expect(left.hitTestable(), findsOneWidget);
      await t.tap(find.byTooltip('音量'));
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    t.view.physicalSize = const Size(640, 320);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('文字喊话'));
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 180);
    await t.pumpAndSettle();
    expect(emergency.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('透明角落滑入摇杆不接管，圆盘内移出边界会停车', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    final corner = t.getTopLeft(left) + const Offset(3, 3);
    final a = await t.startGesture(corner);
    await a.moveTo(t.getCenter(left) + const Offset(0, -20));
    await t.pump(const Duration(milliseconds: 120));
    await a.up();
    expect(r.motions, isEmpty);
    final b = await drag(t, left, const Offset(0, -20));
    await b.moveTo(corner);
    await t.pump();
    expect(r.events, ['stop']);
    await b.up();
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('另一侧居中，松开移动摇杆时不等待在途运动返回', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    r.moving = Completer<void>();
    final a = await drag(t, left, const Offset(0, -20));
    final b = await t.startGesture(t.getCenter(right));
    await a.up();
    await t.pump();
    expect(r.events, ['stop']);
    r.moving!.complete();
    await t.pump(const Duration(milliseconds: 210));
    expect(r.motions, hasLength(1));
    await b.up();
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('全屏控制期间登录失效会先停车，再退出接管', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    final a = await drag(t, left, const Offset(0, -20));
    r.expired = true;
    await t.pump(const Duration(milliseconds: 410));
    await t.pumpAndSettle();
    expect(r.events, ['stop', 'leave']);
    expect(find.text('进入'), findsOneWidget);
    await a.up();
  });

  testWidgets('切换画面前停止失败会锁定控制并阻止切换', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    r.failStop = true;
    await selectHD(t);
    expect(r.events, ['stop']);
    expect(find.textContaining('停止未确认'), findsOneWidget);
    expect(emergency.hitTestable(), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('等待停车时允许急停，保持锁定到再次确认退出', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    r.stopping = Completer<void>();
    final gesture = await drag(t, left, const Offset(0, -10));
    await t.tap(find.byTooltip('结束控制'));
    await t.pump();
    expect(r.events, ['stop']);
    await t.tap(emergency);
    await t.pump();
    expect(r.events, ['stop', 'emergency']);
    r.stopping!.complete();
    await gesture.up();
    await t.pumpAndSettle();
    expect(find.textContaining('已请求急停'), findsOneWidget);
    await t.tap(find.byTooltip('结束控制'));
    await t.pumpAndSettle();
    expect(r.events, ['stop', 'emergency', 'leave']);
  });

  testWidgets('停止超时保持锁定，迟到的回执不解锁', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    r.stopping = Completer<void>();
    final gesture = await drag(t, left, const Offset(0, -10));
    await gesture.up();
    await t.pump(const Duration(seconds: 4));
    r.stopping!.complete();
    await t.pumpAndSettle();
    expect(find.textContaining('停止未确认'), findsOneWidget);
    expect(emergency.hitTestable(), findsOneWidget);
    expect(left.hitTestable(), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('切换链路必须确认并先停车，关闭工具后重新读取状态', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    await t.tap(find.byTooltip('连接状态'));
    await t.pumpAndSettle();
    expect(find.text('当前网络　Wi-Fi'), findsOneWidget);
    await t.tap(find.text('切换到蜂窝网络'));
    await t.pumpAndSettle();
    expect(r.events, isEmpty);
    await t.tap(find.text('确认切换'));
    await t.pumpAndSettle();
    expect(r.events, ['stop']);
    expect(find.text('当前网络　蜂窝网络'), findsOneWidget);
    await t.tap(find.byTooltip('收起工具'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('连接状态'));
    await t.pumpAndSettle();
    expect(find.text('切换到 Wi-Fi'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('网络切换等待停车时可急停，忽略后到的结果', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    r.stopping = Completer<void>();
    await t.tap(find.byTooltip('连接状态'));
    await t.pumpAndSettle();
    await t.tap(find.text('切换到蜂窝网络'));
    await t.pumpAndSettle();
    await t.tap(find.text('确认切换'));
    await t.pump();
    await t.binding.handlePopRoute();
    await t.pump();
    expect(find.byTooltip('收起工具'), findsOneWidget);
    await t.tap(emergency);
    await t.pump();
    r.stopping!.complete();
    await t.pumpAndSettle();
    expect(r.events, ['stop', 'emergency']);
    expect(find.textContaining('已请求急停'), findsOneWidget);
    expect(find.textContaining('已切换到'), findsNothing);
    expect(left.hitTestable(), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('播报快捷语保留输入草稿，机身离线覆盖旧通知', (t) async {
    final r = await _open(t, compact: false, size: landscape);
    await t.tap(find.byTooltip('文字喊话'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '未发布的草稿');
    await t.ensureVisible(find.text('前方施工，请绕行'));
    await t.pumpAndSettle();
    await t.tap(find.text('前方施工，请绕行'));
    await t.pumpAndSettle();
    expect(r.events.last, 'speak:前方施工，请绕行');
    expect(find.text('未发布的草稿'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.text('站立'));
    await t.pumpAndSettle();
    r.dog = false;
    await t.pump(const Duration(milliseconds: 410));
    expect(find.text('运动通道未就绪'), findsOneWidget);
    expect(find.text('控制中'), findsNothing);
    expect(left.hitTestable(), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
