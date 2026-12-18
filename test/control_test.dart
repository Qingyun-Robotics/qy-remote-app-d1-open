import 'dart:async';

import 'package:d1_partner/src/control.dart';
import 'package:d1_partner/src/robot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// 仅使用离线演示。记录的是公开 SDK 调用，不需要联网或启动机器人。
class _Robot extends RobotSdk {
  @override
  bool get demo => true;
  final motions = <List<double>>[];
  final events = <String>[];
  bool video = true, failStop = false;
  String? error;
  Completer<void>? release, openMic;

  @override
  Future<Map<String, dynamic>> status() async {
    final snapshot = await super.status();
    if (!video) snapshot['video'] = false;
    if (error != null) snapshot['error'] = error!;
    return snapshot;
  }

  @override
  Future<void> move(List<double> axes) async {
    motions.add(axes);
  }

  @override
  Future<void> camera(String mode) async {
    events.add('camera:$mode');
  }

  @override
  Future<void> stop() async {
    events.add('stop');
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

Future<_Robot> _open(WidgetTester t, {Size size = const Size(390, 844)}) async {
  final r = _Robot();
  await r.login('demo', 'demo');
  final d = (await r.devices()).first;
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData.dark(),
      routes: {'/control': (_) => ControlPage(robot: r, device: d)},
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
  expect(find.text('按住方向键操作，松开停止'), findsOneWidget);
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
}
