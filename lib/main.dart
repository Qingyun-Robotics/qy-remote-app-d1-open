import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'src/control.dart';
import 'src/official/control/control_workspace.dart';
import 'src/official/official_home.dart';
import 'src/home.dart';
import 'src/robot.dart';

const compactUi = bool.fromEnvironment('QY_COMPACT_UI');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    const components = {
      'Go.txt': ['Go'],
      'Gorilla-WebSocket.txt': ['Gorilla WebSocket'],
      'WebRTC.txt': ['WebRTC'],
      'Apache-2.0.txt': ['LiveKit Android', 'Kotlin Coroutines Android'],
    };
    for (final entry in components.entries) {
      yield LicenseEntryWithLineBreaks(
        entry.value,
        await rootBundle.loadString('docs/licenses/${entry.key}'),
      );
    }
  });
  if (!compactUi) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  final robot = RobotSdk();
  // 演示版也加载 AAR，通过本地版本查询确认 JNI 和 ABI 可用性。
  try {
    if (await robot.version() != '1.1.0') throw const RobotException('版本不兼容');
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Center(child: Text('机器人 SDK 初始化失败，请核对 AAR 版本和设备架构。')),
          ),
        ),
      ),
    );
    return;
  }
  runApp(PartnerApp(robot: robot));
}

class PartnerApp extends StatelessWidget {
  const PartnerApp({super.key, required this.robot, this.compact = compactUi});
  final bool compact;
  final RobotSdk robot;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '擎云遥控 D1',
    debugShowCheckedModeBanner: false,
    theme: compact
        ? ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xff09121e),
            colorScheme:
                ColorScheme.fromSeed(
                  seedColor: const Color(0xff357bff),
                  brightness: Brightness.dark,
                ).copyWith(
                  primary: const Color(0xff548fff),
                  onPrimary: Colors.white,
                  surface: const Color(0xff111e2e),
                ),
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: const Color(0xff357bff),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          )
        : ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: ControlWorkspace.accent,
              primary: ControlWorkspace.accent,
              surface: ControlWorkspace.surface,
              onSurface: ControlWorkspace.text,
            ),
            scaffoldBackgroundColor: ControlWorkspace.background,
            textSelectionTheme: const TextSelectionThemeData(
              cursorColor: ControlWorkspace.accent,
              selectionColor: Color(0x553f8b82),
              selectionHandleColor: ControlWorkspace.accent,
            ),
          ),
    home: compact ? PartnerHome(robot: robot) : OfficialHome(robot: robot),
    onGenerateRoute: (settings) {
      if (settings.name != '/control' || settings.arguments is! RobotDevice)
        return null;
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => ControlPage(
          compact: compact,
          robot: robot,
          device: settings.arguments! as RobotDevice,
        ),
      );
    },
  );
}
