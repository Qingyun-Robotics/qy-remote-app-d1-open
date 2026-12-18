import 'dart:async';

import 'package:d1_partner/src/official/functions_view.dart';
import 'package:d1_partner/src/official/monitor_wall.dart';
import 'package:d1_partner/src/official/patrol_dog_render.dart';
import 'package:d1_partner/src/robot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// 所有设备和状态变化来自离线演示，接管只进入记录参数的测试路由。
class _Robot extends RobotSdk {
  @override
  bool get demo => true;
  @override
  Future<String> version() async => '1.1.0';
  int requests = 0, stops = 0, exits = 0;
  Completer<List<RobotDevice>>? pending;
  Completer<void>? stopped;

  @override
  Future<List<RobotDevice>> devices() {
    requests++;
    return pending?.future ?? super.devices();
  }

  @override
  Future<void> stopMonitors() async {
    stops++;
    await stopped?.future;
  }

  @override
  Future<void> logout() async {
    exits++;
    await super.logout();
  }
}

Future<_Robot> _show(WidgetTester t, {Size size = const Size(800, 390)}) async {
  final robot = _Robot();
  await robot.login('demo', '');
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  var ended = false;
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData.light(),
      home: StatefulBuilder(
        builder: (context, update) => ended
            ? const Scaffold(body: Text('已退出'))
            : FunctionsView(
                robot: robot,
                account: '测试账号',
                onExit: () => update(() => ended = true),
              ),
      ),
      routes: {
        '/control': (context) {
          final device =
              ModalRoute.of(context)!.settings.arguments! as RobotDevice;
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('结束 ${device.name}'),
              ),
            ),
          );
        },
      },
    ),
  );
  await _frame(t);
  expect(find.text('机器人列表'), findsOneWidget);
  expect(find.text('巡检一号'), findsOneWidget);
  return robot;
}

Future<void> _frame(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.tap(target);
  await _frame(t);
}

void main() {
  for (final size in [
    const Size(320, 568),
    const Size(568, 270),
    const Size(1200, 800),
  ]) {
    testWidgets('设备详情、搜索、刷新和账号退出 $size', (t) async {
      final r = await _show(t, size: size);
      expect(find.byType(PatrolDogRender), findsWidgets);
      final list = t.widget<ReorderableListView>(
        find.byType(ReorderableListView),
      );
      expect(
        list.scrollDirection,
        size.width < 580 ? Axis.vertical : Axis.horizontal,
      );
      await _tap(t, find.byKey(const Key('info-DEMO-D1-01')));
      expect(find.text('设备管理'), findsOneWidget);
      expect(find.text('设备资料'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('86%'), findsOneWidget);
      await _tap(t, find.byTooltip('关闭'));
      await t.pumpAndSettle();
      await _tap(t, find.byTooltip('刷新设备'));
      expect(r.requests, 2);
      await _tap(t, find.byTooltip('搜索设备'));
      final text = find.byKey(const Key('device-search'));
      t.view.viewInsets = const FakeViewPadding(bottom: 210);
      for (final input in [' 二号 ', '仓储', 'demo-d1-02']) {
        await t.enterText(text, input);
        await t.pump();
        expect(find.text('巡检二号'), findsOneWidget);
        expect(find.text('巡检一号'), findsNothing);
      }
      await t.enterText(text, '无此设备');
      await t.pump();
      expect(find.text('没有匹配的设备'), findsOneWidget);
      t.view.resetViewInsets();
      await _tap(t, find.byTooltip('关闭搜索'));
      await _tap(t, find.byIcon(Icons.settings_outlined));
      expect(find.text('测试账号'), findsOneWidget);
      await t.ensureVisible(find.text('关于应用', skipOffstage: false));
      await _frame(t);
      expect(find.text('SDK 版本　1.1.0'), findsOneWidget);
      await t.ensureVisible(find.text('退出登录', skipOffstage: false));
      await _frame(t);
      await _tap(t, find.text('退出登录'));
      expect(r.exits, 0);
      await _tap(t, find.text('确认退出'));
      await _frame(t);
      expect(r.exits, 1);
      expect(find.text('已退出'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('横向长按排序后刷新保留位置，离线卡片不能控制', (t) async {
    await _show(t);
    final first = find.text('巡检一号'), second = find.text('巡检二号');
    await _tap(t, find.text('巡检三号'));
    expect(find.text('进入设备控制？'), findsNothing);
    final drag = await t.startGesture(t.getCenter(first));
    await t.pump(const Duration(milliseconds: 600));
    await t.pumpAndSettle();
    for (var i = 0; i < 7; i++) {
      await drag.moveBy(const Offset(40, 0));
      await t.pump(const Duration(milliseconds: 40));
    }
    await _frame(t);
    await drag.up();
    await t.pumpAndSettle();
    expect(t.getCenter(first).dx, greaterThan(t.getCenter(second).dx));
    await t.pump(const Duration(seconds: 5));
    await _frame(t);
    expect(t.getCenter(first).dx, greaterThan(t.getCenter(second).dx));
    await _tap(t, first);
    expect(find.text('进入设备控制？'), findsOneWidget);
    await _tap(t, find.text('取消'));
    expect(find.text('结束 巡检一号'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('小屏横竖切换和系统大字体下仍能搜索与查看详情', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await _show(t, size: const Size(320, 568));
    await _tap(t, find.byTooltip('搜索设备'));
    t.view.physicalSize = const Size(520, 235);
    await _frame(t);
    await t.enterText(find.byKey(const Key('device-search')), '一号');
    await _frame(t);
    await _tap(t, find.byKey(const Key('info-DEMO-D1-01')));
    expect(find.text('设备管理'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('从搜索进入完整监看，切后台时卸载视频并保留手动暂停', (t) async {
    await _show(t);
    await _tap(t, find.byTooltip('搜索设备'));
    await t.enterText(find.byKey(const Key('device-search')), '一号');
    await _frame(t);
    await _tap(t, find.text('监看'));
    expect(find.byType(RobotVideo), findsNWidgets(2));
    await _tap(t, find.text('暂停监看'));
    expect(find.byType(RobotVideo), findsNothing);
    for (final paused in [true, false]) {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await _frame(t);
      expect(find.byType(MonitorWall, skipOffstage: false), findsNothing);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _frame(t);
      expect(find.byType(RobotVideo), paused ? findsNothing : findsNWidgets(2));
      if (paused) await _tap(t, find.text('恢复监看'));
    }
    await t.binding.handlePopRoute();
    await _frame(t);
    expect(find.byType(RobotVideo), findsNothing);
    expect(find.byType(TextField), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('先卸载监看并等待 SDK 释放，再进入独占控制', (t) async {
    final r = await _show(t);
    r.stopped = Completer<void>();
    await _tap(t, find.text('监看'));
    await _tap(t, find.byKey(const Key('monitor-DEMO-D1-01')));
    expect(find.text('进入设备控制？'), findsOneWidget);
    await _tap(t, find.text('进入控制'));
    expect(r.stops, 1);
    expect(find.byType(MonitorWall, skipOffstage: false), findsNothing);
    expect(find.text('结束 巡检一号'), findsNothing);
    r.stopped!.complete();
    await _frame(t);
    await _frame(t);
    await _tap(t, find.text('结束 巡检一号'));
    await _frame(t);
    expect(find.byType(RobotVideo), findsNWidgets(2));
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('确认期间设备离线或应用退到后台，取消接管', (t) async {
    final r = await _show(t);
    await _tap(t, find.text('巡检一号'));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await _frame(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _frame(t);
    await _tap(t, find.text('进入控制'));
    expect(r.stops, 0);
    r.pending = Completer<List<RobotDevice>>();
    await _tap(t, find.byTooltip('刷新设备'));
    await _tap(t, find.text('巡检一号'));
    await _tap(t, find.text('进入控制'));
    r.pending!.complete([const RobotDevice(sn: 'DEMO-D1-01', name: '巡检一号')]);
    await _frame(t);
    expect(find.text('设备当前不可用'), findsOneWidget);
    expect(r.stops, 0);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('监看期间列表刷新失败，卸载视频并允许手动刷新', (t) async {
    final r = await _show(t);
    await _tap(t, find.text('监看'));
    r.pending = Completer<List<RobotDevice>>();
    await t.pump(const Duration(seconds: 5));
    r.pending!.completeError(const RobotException('请求失败'));
    await _frame(t);
    expect(find.byType(RobotVideo, skipOffstage: false), findsNothing);
    expect(find.text('加载失败，请刷新或重新登录'), findsOneWidget);
    r.pending = null;
    await _tap(t, find.byTooltip('刷新设备'));
    expect(find.text('巡检一号'), findsOneWidget);
    expect(find.byType(RobotVideo), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('监看页可打开详情并跟踪最新状态，设备移除后清空资料', (t) async {
    final r = await _show(t);
    await _tap(t, find.text('监看'));
    await _tap(t, find.byTooltip('刷新设备'));
    expect(r.requests, 2);
    await _tap(t, find.byKey(const Key('monitor-info-DEMO-D1-01')));
    expect(find.text('设备管理'), findsOneWidget);
    expect(find.byType(RobotVideo, skipOffstage: false), findsNothing);
    expect(find.text('86%'), findsOneWidget);
    r.pending = Completer<List<RobotDevice>>();
    await t.pump(const Duration(seconds: 5));
    r.pending!.complete([
      const RobotDevice(
        sn: 'DEMO-D1-01',
        name: '巡检一号',
        online: true,
        power: 68,
      ),
    ]);
    await _frame(t);
    expect(find.text('68%'), findsOneWidget);
    expect(find.text('未连接'), findsOneWidget);
    r.pending = Completer<List<RobotDevice>>();
    await t.pump(const Duration(seconds: 5));
    r.pending!.complete([]);
    await _frame(t);
    expect(find.text('设备当前不可用'), findsOneWidget);
    expect(find.text('巡检一号'), findsNothing);
    await _tap(t, find.byTooltip('关闭'));
    await t.pumpAndSettle();
    expect(find.text('当前账号没有设备'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('账号过期同时关闭设置页和退出确认框', (t) async {
    final r = await _show(t);
    await _tap(t, find.text('设置'));
    await _tap(t, find.text('退出登录'));
    r.pending = Completer<List<RobotDevice>>();
    await t.pump(const Duration(seconds: 5));
    r.pending!.completeError(const RobotException('过期', expired: true));
    await _frame(t);
    await _frame(t);
    expect(find.text('设置'), findsNothing);
    expect(find.text('确认退出'), findsNothing);
    expect(find.text('已退出'), findsOneWidget);
    expect(r.exits, 1);
  });

  for (final confirmed in [false, true]) {
    testWidgets('过期时卸载监看并撤销待处理的接管，已确认 $confirmed', (t) async {
      final r = await _show(t);
      r.pending = Completer<List<RobotDevice>>();
      await _tap(t, find.text('监看'));
      await t.pump(const Duration(seconds: 5));
      await _tap(t, find.byKey(const Key('monitor-DEMO-D1-01')));
      if (confirmed) await _tap(t, find.text('进入控制'));
      r.pending!.completeError(const RobotException('已过期', expired: true));
      await _frame(t);
      await _frame(t);
      expect(find.text('登录已过期，请重新登录'), findsOneWidget);
      expect(find.byType(MonitorWall, skipOffstage: false), findsNothing);
      expect(find.text('进入控制'), findsNothing);
      expect(find.text('已退出'), findsOneWidget);
      expect(r.exits, 1);
      expect(r.stops, 0);
    });
  }
}
