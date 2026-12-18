import 'dart:async';

import 'package:d1_partner/src/official/control/audio_panel.dart';
import 'package:d1_partner/src/robot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _sn = 'DEMO-D1-01';

class _AudioRobot extends RobotSdk {
  @override
  bool get demo => true;
  final actions = <String>[];
  Completer<void>? pending;

  @override
  Future<void> action(String name, [String value = '']) async {
    actions.add('$name:$value');
    if (name == 'speak') await pending?.future;
  }
}

class _WidgetRobot extends _AudioRobot {
  final preferences = <String, String>{};
  @override
  Future<String?> readPreferences(String key) async => preferences[key];
  @override
  Future<void> writePreferences(String key, String value) async {
    preferences[key] = value;
  }
}

Future<_AudioRobot> _signedIn({bool inMemory = false}) async {
  final robot = inMemory ? _WidgetRobot() : _AudioRobot();
  await robot.login('sample-one', '');
  return robot;
}

Widget _panel(_AudioRobot robot, {ValueChanged<bool>? onBusy}) => MaterialApp(
  home: Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: AudioPanel(
            robot: robot,
            sn: _sn,
            enabled: true,
            onError: (e) => fail(e.message),
            onBusy: onBusy ?? (_) {},
          ),
        ),
      ),
    ),
  ),
);

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('快捷语按账号保留排序、编辑及空列表', () async {
    final robot = await _signedIn();
    expect((await robot.readPhrases()).length, 6);
    await robot.writePhrases(['  巡检中  ', '请注意']);
    await robot.logout();
    await robot.login('sample-two', '');
    expect(await robot.readPhrases(), isNot(contains('巡检中')));
    await robot.writePhrases([]);
    await robot.logout();
    await robot.login('sample-one', '');
    expect(await robot.readPhrases(), ['巡检中', '请注意']);
    await expectLater(
      robot.writePhrases(['请注意', ' 请注意 ']),
      throwsA(isA<RobotException>()),
    );
    await robot.logout();
    await robot.login('sample-two', '');
    expect(await robot.readPhrases(), isEmpty);
  });

  test('演示上传只创建当前设备的素材，保存、播放和删除独立生效', () async {
    final robot = await _signedIn();
    final clip = (await robot.uploadAudio(_sn))!;
    expect(clip.saved, isFalse);
    expect((await robot.audioLibrary(_sn)).clips.length, 3);
    expect((await robot.audioLibrary('DEMO-D1-02')).clips.length, 2);
    await robot.saveAudio(_sn, clip.id);
    expect((await robot.audioLibrary(_sn)).clips.first.saved, isTrue);
    await robot.playAudio(_sn, clip.id, count: 1000, interval: 3600);
    await robot.stopAudio(_sn);
    await expectLater(
      robot.deleteAudio(_sn, clip.id, confirmed: false),
      throwsA(isA<RobotException>()),
    );
    await robot.deleteAudio(_sn, clip.id, confirmed: true);
    expect((await robot.audioLibrary(_sn)).clips.length, 2);
    await expectLater(
      robot.playAudio(_sn, clip.id),
      throwsA(isA<RobotException>()),
    );
    await robot.logout();
    await expectLater(robot.audioLibrary(_sn), throwsA(isA<RobotException>()));
  });

  test('校验有限循环、文本、音色和停止', () async {
    final robot = await _signedIn();
    final voice = (await robot.speechVoices(_sn)).single;
    for (final count in [0, -1, 1001]) {
      await expectLater(
        robot.speakText(_sn, '试音', count: count),
        throwsA(isA<RobotException>()),
      );
      await expectLater(
        robot.playAudio(_sn, 'sample-1', count: count),
        throwsA(isA<RobotException>()),
      );
    }
    for (final text in ['  ', '一\n二', '𠮷' * 51]) {
      await expectLater(
        robot.speakText(_sn, text),
        throwsA(isA<RobotException>()),
      );
    }
    await expectLater(
      robot.speakText(_sn, '试音', count: 2, voice: voice),
      throwsA(isA<RobotException>()),
    );
    await expectLater(
      robot.speakText(_sn, '试音', interval: 3601),
      throwsA(isA<RobotException>()),
    );
    expect(robot.actions, isEmpty);
    await robot.speakText(_sn, ' 测试 ', voice: voice);
    await robot.stopSpeech(_sn);
    expect(robot.actions, ['speak:测试', 'stopSpeak:']);
  });

  testWidgets('快捷语播报不覆盖草稿，等待回执时可停止且忽略迟到的成功状态', (t) async {
    final robot = await _signedIn(inMemory: true);
    final state = <bool>[];
    await t.pumpWidget(_panel(robot, onBusy: state.add));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '未提交内容');
    robot.pending = Completer<void>();
    await _tap(t, find.text('现场情况正常'));
    expect(robot.actions, ['speak:现场情况正常']);
    expect(state.last, isTrue);
    await _tap(t, find.text('停止播报'));
    expect(state.last, isFalse);
    robot.pending!.complete();
    await t.pumpAndSettle();
    expect(find.text('未提交内容'), findsOneWidget);
    expect(find.textContaining('已请求停止播报'), findsOneWidget);
    expect(robot.actions.last, 'stopSpeak:');
  });

  testWidgets('快捷语的新增、排序、修改和删除写入账号偏好', (t) async {
    final robot = await _signedIn(inMemory: true);
    await t.pumpWidget(_panel(robot));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '室内巡检');
    await _tap(t, find.text('存为快捷语'));
    await _tap(t, find.text('管理快捷语'));
    await _tap(t, find.byTooltip('下移').first);
    expect((await robot.readPhrases())[1], '室内巡检');
    await _tap(t, find.byTooltip('编辑快捷语').at(1));
    await t.enterText(find.byType(TextField), '室外巡检');
    await _tap(t, find.text('保存修改'));
    expect((await robot.readPhrases())[1], '室外巡检');
    await _tap(t, find.byTooltip('删除').at(1));
    await _tap(t, find.text('确认删除'));
    expect(await robot.readPhrases(), isNot(contains('室外巡检')));
  });

  for (final size in const [Size(320, 568), Size(568, 270), Size(1080, 720)]) {
    testWidgets('音频库与循环控件适配 $size', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final robot = await _signedIn(inMemory: true);
      await t.pumpWidget(_panel(robot));
      await t.pumpAndSettle();
      expect(find.text('模拟音色'), findsOneWidget);
      await _tap(t, find.text('有限循环'));
      expect(find.text('模拟音色'), findsNothing);
      await _tap(t, find.text('设备音频库'));
      expect(find.text('等待保存  ·  0.5 MB'), findsOneWidget);
      await _tap(t, find.text('保存到设备'));
      expect((await robot.audioLibrary(_sn)).clips.last.saved, isTrue);
      await _tap(t, find.text('播放').first);
      await _tap(t, find.text('停止播放'));
      await _tap(t, find.byTooltip('删除').first);
      await _tap(t, find.text('确认删除'));
      expect((await robot.audioLibrary(_sn)).clips.length, 1);
      expect(t.takeException(), isNull);
    });
  }
}
