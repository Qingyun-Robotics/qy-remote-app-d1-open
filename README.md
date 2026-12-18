# D1 机器狗遥控 App · Android

1.2.0 默认使用「擎云遥控」Android 浅色界面。登录、设备卡片、设置、多路监看和全屏遥控均提供 Flutter 源码。支持横竖屏，首次运行进入离线演示，无需账号或实机。

**[界面源码与文档采用 MIT 许可证](LICENSE)**。设备通信、鉴权、实时控制和音视频由[闭源 Android SDK 1.0.0](android/app/libs/README.md) 提供，仓库包含 AAR 二进制文件。真实服务和设备访问需要单独授权。

> **从 1.1.0 升级时请先确认摇杆方向。** 左杆上下控制前后，左右控制转向。右杆只控制左右平移。按下后拖动才发出运动指令。请先在离线演示中熟悉操作，再在隔离区域核对实机方向和制动。

## 界面预览

以下是 Android 模拟器上的离线演示，视频区域为模拟画面。

| 登录 | 设备列表 |
| --- | --- |
| [![擎云遥控登录](docs/screenshots/login.png)](docs/screenshots/login.png) | [![设备卡片与在线状态](docs/screenshots/devices.png)](docs/screenshots/devices.png) |
| **多路监看** | **全屏遥控** |
| [![自适应只读监看](docs/screenshots/monitor.png)](docs/screenshots/monitor.png) | [![双摇杆与急停入口](docs/screenshots/control.png)](docs/screenshots/control.png) |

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

如有多个设备，先执行 `flutter devices`，再用 `flutter run -d 设备ID`。启动时会校验 SDK 二进制版本。点击「体验演示」，打开「监看」，选择巡检一号并确认接管。拖动左摇杆前进和转向，用右摇杆平移。松开两侧后点击右上角「急停」，再点左上角返回箭头结束控制。演示模式使用三台模拟设备和示意画面，音视频、账号和动作均不会连接真实服务。

## 改界面

| 想修改的内容 | 文件与入口 |
| --- | --- |
| 主题、沉浸模式、界面选择、控制页路由 | [lib/main.dart](lib/main.dart) |
| 登录、账号密码和产品图 | [login_view.dart](lib/src/official/login_view.dart)、[patrol_dog_render.dart](lib/src/official/patrol_dog_render.dart) |
| 登录状态、设备卡片、搜索和拖动排序 | [official_home.dart](lib/src/official/official_home.dart)、[functions_view.dart](lib/src/official/functions_view.dart) |
| 账号设置、设备管理与只读资料 | [device_settings.dart](lib/src/official/device_settings.dart) |
| 自适应监看、翻页和暂停，单页最多 9 路 | [monitor_wall.dart](lib/src/official/monitor_wall.dart) |
| 全屏遥控、对讲、灯光、音量和喊话 | [remote_view.dart](lib/src/official/remote_view.dart)、[摇杆和按钮组件](lib/src/official/control/) |
| 输入、断流、退出和急停处理 | [control.dart](lib/src/control.dart) 的 `ControlPage` |
| 公共接口和模拟数据 | [robot.dart](lib/src/robot.dart) 的 `RobotSdk`、`RobotVideo` |
| Android 标题、图标 | `android/app/src/main/AndroidManifest.xml` 和 `res/drawable/ic_d1.xml` |

需要参考早期精简示例和方向键时，运行 `flutter run --dart-define=QY_COMPACT_UI=true`。精简示例的登录、设备和监看页面在 [home.dart](lib/src/home.dart)。两套界面共用同一份 SDK，切换样式后需重新运行应用。

先阅读 [二次开发指南](docs/二次开发.md)，其中包含接入示例、接口表、失焦处理、故障排查和联调清单。第三方组件说明见 [依赖与许可](docs/第三方组件.md)。

## 公开 SDK 的功能范围

底栏提供自动选镜头、高清优先、灯光、音量、文字喊话和按住对讲。设备详情为只读。单台设备的多摄方向配置、画中画、蓝牙配网、音频库管理与固件升级尚未提供公开接口。监看墙展示的是多台设备。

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
