import 'package:d1_partner/src/official/monitor_wall.dart';
import 'package:d1_partner/src/robot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _DemoRobot extends RobotSdk {
  @override
  bool get demo => true;
}

List<RobotDevice> _devices(int count) => List.generate(
  count,
  (i) => RobotDevice(sn: 'DEMO-$i', name: '巡检设备 $i', online: true, dog: true),
);

final _feeds = find.byType(RobotVideo, skipOffstage: false);

List<String> _visible(WidgetTester tester) {
  final feeds = tester.widgetList<RobotVideo>(_feeds).toList();
  expect(feeds.length, lessThanOrEqualTo(9));
  expect(feeds.every((feed) => !feed.control), isTrue);
  return feeds.map((feed) => feed.sn).toList();
}

Widget _wall(
  RobotSdk robot,
  List<RobotDevice> devices, {
  ValueChanged<RobotDevice>? onOpen,
  VoidCallback? onBack,
  ValueChanged<RobotDevice>? onInfo,
  VoidCallback? onRefresh,
  bool initiallyPaused = false,
  ValueChanged<bool>? onPaused,
}) => MaterialApp(
  home: Scaffold(
    body: SafeArea(
      child: MonitorWall(
        robot: robot,
        devices: devices,
        onOpen: onOpen ?? (_) {},
        onBack: onBack ?? () {},
        onInfo: onInfo ?? (_) {},
        onRefresh: onRefresh ?? () {},
        initiallyPaused: initiallyPaused,
        onPaused: onPaused,
      ),
    ),
  ),
);

void main() {
  for (final (size, columns, rows) in const [
    (Size(320, 568), 1, 3),
    (Size(568, 320), 2, 1),
    (Size(740, 360), 3, 2),
    (Size(1200, 800), 3, 3),
  ]) {
    testWidgets('监看墙只显示当前屏的只读画面，可暂停、翻屏和恢复 $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final capacity = columns * rows;
      final devices = _devices(capacity * 2 + 1);
      await tester.pumpWidget(_wall(_DemoRobot(), devices));
      expect(find.text('D1 设备监控'), findsOneWidget);
      expect(find.text('默认静音 · 点击画面进入控制'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);
      final grid = tester.widget<GridView>(find.byType(GridView));
      final layout =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(layout.crossAxisCount, columns);
      expect(layout.mainAxisSpacing, 8);
      expect(layout.crossAxisSpacing, 8);
      expect(_visible(tester), devices.take(capacity).map((d) => d.sn));
      expect(
        find.text('DEMO-0'),
        size.width >= 1100 ? findsOneWidget : findsNothing,
      );
      expect(
        find.byIcon(Icons.volume_off_outlined),
        size.width >= 1100 ? findsNothing : findsNWidgets(capacity),
      );
      final previous = tester.elementList(_feeds).toList();
      await tester.tap(find.byTooltip('下一屏'));
      // 翻页动画的每一帧都只允许一屏，包含屏外预构建的页面。
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 30));
        final current = _visible(tester);
        if (current.contains('DEMO-$capacity')) {
          expect(previous.every((element) => !element.mounted), isTrue);
        }
      }
      expect(find.text('2 / 3'), findsOneWidget);
      expect(
        _visible(tester),
        devices.skip(capacity).take(capacity).map((d) => d.sn),
      );

      await tester.tap(find.text('暂停监看'));
      await tester.pumpAndSettle();
      expect(_feeds, findsNothing);
      expect(find.text('监看已暂停'), findsNWidgets(capacity));
      await tester.tap(find.byTooltip('下一屏'));
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
      expect(_feeds, findsNothing);
      await tester.tap(find.text('恢复监看'));
      await tester.pumpAndSettle();
      expect(_visible(tester), [devices.last.sn]);

      await tester.tap(find.byTooltip('上一屏'));
      await tester.pumpAndSettle();
      expect(
        _visible(tester),
        devices.skip(capacity).take(capacity).map((d) => d.sn),
      );
      final mounted = tester.elementList(_feeds).toList();
      await tester.pumpWidget(const SizedBox.shrink());
      expect(mounted.every((element) => !element.mounted), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('恢复已手动暂停的监看页时，需要点击恢复才会挂载视频', (tester) async {
    final robot = _DemoRobot();
    final changes = <bool>[];
    final devices = _devices(2);
    await tester.pumpWidget(_wall(robot, devices, onPaused: changes.add));
    await tester.tap(find.text('暂停监看'));
    await tester.pumpAndSettle();
    expect(changes, [true]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      _wall(
        robot,
        devices,
        initiallyPaused: changes.last,
        onPaused: changes.add,
      ),
    );
    expect(_feeds, findsNothing);
    await tester.tap(find.text('恢复监看'));
    await tester.pumpAndSettle();
    expect(changes, [true, false]);
    expect(_visible(tester), ['DEMO-0', 'DEMO-1']);
    final first = tester.elementList(_feeds).first;
    await tester.pumpWidget(
      _wall(robot, [
        devices.first,
        const RobotDevice(sn: 'DEMO-1', name: '设备二'),
      ]),
    );
    expect(_visible(tester), ['DEMO-0']);
    expect(tester.element(_feeds), first);
  });

  testWidgets('离线与停用设备不订阅，点击在线卡片仅通知上级', (tester) async {
    final devices = [
      ..._devices(1),
      const RobotDevice(sn: 'DEMO-1', name: '离线设备'),
      const RobotDevice(
        sn: 'DEMO-2',
        name: '停用设备',
        online: true,
        enabled: false,
      ),
    ];
    final selected = <RobotDevice>[];
    final info = <RobotDevice>[];
    var backs = 0, refreshes = 0;
    await tester.pumpWidget(
      _wall(
        _DemoRobot(),
        devices,
        onOpen: selected.add,
        onBack: () => backs++,
        onInfo: info.add,
        onRefresh: () => refreshes++,
      ),
    );
    await tester.tap(find.byTooltip('刷新设备'));
    expect(refreshes, 1);
    await tester.tap(find.byKey(const ValueKey('monitor-info-DEMO-0')));
    await tester.pumpAndSettle();
    expect(info, [devices.first]);
    expect(selected, isEmpty);
    expect(_visible(tester), ['DEMO-0']);
    expect(find.text('● 演示'), findsOneWidget);
    expect(find.text('设备离线'), findsOneWidget);
    expect(find.text('设备已停用'), findsOneWidget);
    for (final device in devices.reversed) {
      await tester.tap(find.byKey(ValueKey('monitor-${device.sn}')));
      await tester.pumpAndSettle();
    }
    expect(selected, [devices.first]);
    expect(_visible(tester), ['DEMO-0']);
    await tester.tap(find.byTooltip('返回设备列表'));
    expect(backs, 1);
  });

  testWidgets('纵向翻页、旋转和调大字号时保留原屏首台设备，支持设备数减少', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.reset);
    final robot = _DemoRobot();
    final devices = _devices(15);
    await tester.pumpWidget(_wall(robot, devices));
    await tester.drag(
      find.byKey(const Key('monitor-pages')),
      const Offset(0, -460),
    );
    await tester.pumpAndSettle();
    expect(_visible(tester), ['DEMO-3', 'DEMO-4', 'DEMO-5']);
    expect(find.text('2 / 5'), findsOneWidget);

    tester.view.physicalSize = const Size(720, 360);
    await tester.pumpAndSettle();
    expect(find.text('1 / 4'), findsOneWidget);
    expect(_visible(tester), devices.take(4).map((d) => d.sn));
    await tester.tap(find.byTooltip('下一屏'));
    await tester.pumpAndSettle();

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(find.text('5 / 15'), findsOneWidget);
    expect(_visible(tester), ['DEMO-4']);
    final previous = tester.elementList(_feeds).toList();
    await tester.pumpWidget(_wall(robot, _devices(15)));
    await tester.pumpAndSettle();
    expect(tester.elementList(_feeds), previous);
    await tester.pumpWidget(_wall(robot, _devices(2)));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(_visible(tester), ['DEMO-1']);
    await tester.pumpWidget(_wall(robot, []));
    await tester.pumpAndSettle();
    expect(_feeds, findsNothing);
    expect(find.text('当前账号没有设备'), findsOneWidget);
    expect(find.byTooltip('返回设备列表'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
