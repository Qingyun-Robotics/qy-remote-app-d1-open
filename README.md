# D1 机器狗遥控 App · Android

使用 Flutter 开发的 D1 机器狗遥控示例。你可以修改登录、设备列表、多路监看和横竖屏遥控界面。默认使用离线演示数据，无需账号或实机即可体验。

**[界面源码与文档采用 MIT 许可证](LICENSE)**。设备通信、鉴权、实时控制和音视频由[闭源 Android SDK 1.0.0](android/app/libs/README.md) 提供，仓库包含 AAR 二进制文件。真实服务和设备访问需要单独授权。

## 界面预览

以下截图来自 Android 模拟器的离线演示，画面为模拟数据。

<p>
  <img src="docs/screenshots/devices.png" width="224" alt="设备列表与在线状态">
  <img src="docs/screenshots/monitor.png" width="224" alt="多路视频监看">
</p>

<img src="docs/screenshots/control.png" width="660" alt="横屏控制界面与急停入口">

## 跑通演示

准备 Flutter 3.44.9（Dart 3.12.2）、JDK 17、Android SDK Platform 36、Build Tools 35.0.0 和 36.0.0、NDK 28.2.13676358、CMake 3.22.1。示例使用 Gradle 8.14、AGP 8.11.1、Kotlin 2.2.20。支持 Android 7.0（API 24）及以上的 arm64-v8a 和 x86_64 系统。首次构建需要联网获取依赖。

启动 Android 模拟器或连接一台已开启调试的手机。已下载源码的开发者可直接从工程根目录执行 `flutter doctor -v` 及后续步骤。

```sh
git clone https://github.com/Qingyun-Robotics/qy-remote-app-d1-open.git
cd qy-remote-app-d1-open
flutter doctor -v
flutter pub get --enforce-lockfile
dart analyze --fatal-infos
flutter test
flutter run
```

如有多个设备，先执行 `flutter devices`，再用 `flutter run -d 设备ID`。启动时会校验 SDK 二进制版本。点击「体验演示」，打开「监看」，选择巡检一号并确认接管。按住方向、松开、点击急停，再退出。演示模式使用三台模拟设备和示意画面，音视频、账号和动作均不会连接真实服务。

## 改界面

| 想修改的内容 | 文件与入口 |
| --- | --- |
| 主题、入口、控制页路由 | `lib/main.dart` 的 `PartnerApp` |
| 登录页、账号和密码输入 | `lib/src/home.dart` 的 `_SignIn` |
| 搜索、列表和设备卡片 | `lib/src/home.dart` 的 `_Station`、`_DeviceCard` |
| 监看布局、翻页、暂停 | `lib/src/home.dart` 的 `_MonitorGrid` |
| 横竖屏、方向键、对讲、灯光、播报和急停 | `lib/src/control.dart` 的 `ControlPage` |
| 公共接口和模拟数据 | `lib/src/robot.dart` 的 `RobotSdk`、`RobotVideo` |
| Android 标题、图标 | `android/app/src/main/AndroidManifest.xml` 和 `res/drawable/ic_d1.xml` |

先阅读 [二次开发指南](docs/二次开发.md)，其中包含接入示例、接口表、失焦处理、故障排查和联调清单。第三方组件说明见 [依赖与许可](docs/第三方组件.md)。

## 连接测试环境

向项目方获取环境地址、专用测试账号及已授权的 D1。下方域名仅作格式示例。替换为实际 HTTPS 服务地址，仅填写协议、主机及可选端口。首次联调安排现场人员，先测试只读监看。

```sh
flutter run --dart-define=QY_SERVER=https://d1.example.invalid
```

更换环境后停止应用并重新构建。禁止把密码、访问令牌或签名密钥写入源码、构建参数、日志或版本库。服务地址会进入安装包。确认页面已显示账号密码框，再使用测试账号。

## 构建 APK

```sh
flutter build apk --release --target-platform android-arm64,android-x64
```

默认生成离线演示包 `build/app/outputs/flutter-apk/app-release.apk`。要构建联调包，追加上文的 `--dart-define=QY_SERVER=…` 参数。示例使用调试签名，供开发验证。正式上架前替换示例包名 `com.example.d1_partner`、应用标识、版本和签名，完成真机、权限、断网及现场停机验证。

## 文件完整性

`android/app/libs/qyrobot-1.0.0.aar` 已随工程提供。保留 AAR、Gradle Wrapper、依赖版本和插件注册。升级时配套更新 AAR、Flutter 接口、版本检查和文档。不要在本工程执行覆盖式模板生成。

## 许可与反馈

- 自有 Flutter 界面、示例源码和文档适用 [MIT](LICENSE)。
- `qyrobot-1.0.0.aar` 为闭源二进制，详见 [SDK 说明与校验值](android/app/libs/README.md)。第三方组件保留[各自的许可](docs/第三方组件.md)。
- 提交问题时请提供复现步骤和系统版本，先移除账号、设备序列号、访问令牌和真实视频。实机联调前请阅读[验收清单](docs/二次开发.md)。
