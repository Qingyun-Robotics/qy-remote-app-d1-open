# D1 Android SDK 1.1.0 Flutter 接口指南

本文配套 Flutter 示例工程 1.3.0。接入已有工程时，按[二次开发指南](二次开发.md)注册 Android 插件，使用同一版本的 AAR、[robot.dart](../lib/src/robot.dart) 和它引用的四个 Dart 文件。最低 Android API 24，支持 `arm64-v8a` 和 `x86_64`。每个 Flutter 引擎注册一次插件，登录、设备列表、监看和控制页共用一个 `RobotSdk` 实例。

## 从登录到设备列表

在 `WidgetsFlutterBinding.ensureInitialized()` 之后执行版本检查。下面的代码只读取设备，不会打开视频或接管设备。

```dart
import 'package:d1_partner/src/robot.dart';

final robot = RobotSdk();

Future<List<RobotDevice>> signIn(String account, String password) async {
  if (await robot.version() != '1.1.0') {
    throw const RobotException('请检查 Android SDK 版本');
  }
  await robot.login(account, password);
  return robot.devices();
}
```

在构建时按项目方提供的配置设置 `QY_SERVER`。未设置或为空时，`RobotSdk.liveConfigured` 为 `false`，`robot.demo` 为 `true`。配置存在仅表示选择了实机模式，仍需登录并获取设备授权。不要把账号、密码或激活码写入构建参数、源码、偏好或日志。

下文省略接收者 `robot.`。方法均为异步调用，使用 `await` 等待结果。扩展方法与 `RobotSdk` 一同导入，无需单独导入各个文件。

| 调用 | 结果和使用条件 |
| --- | --- |
| `version()` | 返回 Android SDK 版本字符串。本地检查无需登录或联网。 |
| `login(account, password)`、`logout()` | 登录后再读取业务数据。切换账号前停止输入、释放视频、退出登录并清空页面数据。 |
| `devices()` | 返回当前账号的 `List<RobotDevice>`。按 `sn` 定位设备，刷新后重新查找目标，避免用旧列表下标操作。 |
| `readPreferences(key)`、`writePreferences(key, value)` | 本机界面偏好，按服务和登录账号隔离。支持设备顺序 `order`、本机别名 `aliases` 和快捷语 `phrases`，单个字符串上限 128 KiB。未保存时读取返回 `null`。快捷语建议使用下文的专用方法。 |

`readDeviceAliases()` 读取以设备 `sn` 为键的本机别名表。调用 `writeDeviceAliases(values)` 保存完整映射。单个别名最多 40 个字符。`withAlias(value)` 返回带别名的设备对象，`displayName` 依次选用别名、服务端原名、设备标识。`devices()` 返回服务端资料，默认界面在刷新后合并别名。

`RobotDevice` 提供 `sn`、`name`、`remark`、`model` 和可空的电量百分比 `power`。`enabled` 表示已启用，`online` 表示在线，`dog` 表示列表最近一次获取的机身连接状态。只有 `supportsControl` 为真、已启用且在线的设备才展示控制入口，是否能控制还取决于当前授权与实时状态。

`capabilities` 中的 `control`、`ble`、`cameras`、`temperature`、`boardTemperature`、`cpuTemperature` 均可能缺失。未上报的数值显示为「未知」。镜头数量只适合做概要展示，切换时使用当前的可选镜头。

## 设备列表中的操作

离线模式下三项维护开关均开启。连接真实环境时请先阅读[构建参数说明](../README.md#启用获授权的维护功能)。`robot.deviceAdmin` 对应绑定、资料写入、解绑，`robot.networkAdmin` 对应蓝牙和网络切换，`robot.otaAdmin` 对应升级发起和取消。三者只表达本次构建启用的功能。SDK 每次登录时读取这些开关，最终执行需要服务端与设备授权。

在应用前台、已退出控制、没有其他配网操作时调用。每个带 `confirmed` 的方法都应先展示目标设备、具体操作和影响，用户明确同意后才传 `true`。绑定、修改或解绑后重新获取 `devices()`。

| 调用 | 说明 |
| --- | --- |
| `bindDevice(sn, activationCode: code, remark: note, confirmed: true)` | 实机序列号为 13 至 16 位大写字母或数字，按设备提供的 8 位激活码绑定。备注可省略。 |
| `updateDevice(sn, name: name, remark: note, confirmed: true)` | 至少传入一项。名称 1 至 100 字符，备注最多 255 字符。省略的字段保留原值，传入空备注可清除。 |
| `unbindDevice(sn, password: password, activationCodeAction: choice, confirmed: true)` | 需当前账号密码。`ActivationCodeAction.reset` 使原激活码失效，`ActivationCodeAction.reuse` 允许持有原码的人重新绑定。 |
| `otaStatus(sn)` | 返回 `RobotOtaStatus`，包含当前版本 `currentVersion`、最近在线时间 `lastSeenAt`、可选版本 `releases` 和任务 `tasks`。 |
| `startOta(sn, releaseId, confirmed: true)` | 先停稳设备并释放监看。仅在 `ready` 为真且 `hasActiveTask` 为假时，选用最新列表中 `RobotRelease.id` 发起升级。 |
| `cancelOta(sn, taskId, confirmed: true)` | 仅在 `RobotOtaTask.canCancel` 为真时传入该任务的 `id`。安装中不可取消。 |
| `provisionWifi(sn, write: false)`、`provisionWifi(sn, write: true)` | 前者通过附近蓝牙检查连接，后者打开 Android 原生窗口输入并写入 Wi-Fi 配置。返回提示文字，用户取消输入时可返回 `null`。离开配网页时可调用 `cancelProvisioning()` 结束等待。 |
| `uploadAudio(sn)` | 先确认目标设备和上传意图，再打开系统文件选择器。取消选择返回 `null`，成功返回 `AudioClip`。上传后进入控制页保存到设备或播放。 |

**升级进度**　发起或取消成功只表示申请已提交。重新查询 `otaStatus(sn)`，按任务的 `label`、`progress`、`lastReportedAt` 和 `finished` 更新界面。任务结束还需查看 `status` 与实际版本，区分成功、失败、回退和取消。

**蓝牙配网**　仅为已启用、支持控制且 `capabilities['ble'] == true` 的设备显示入口。手机需要联网核对授权，靠近已停稳的设备并开启蓝牙。Android 12 及以上需附近设备权限，较早系统需定位权限。授权后由用户重新操作。核对机身序列号并按系统提示配对，网络更改可能中断连接。取消等待后应重新检查实际连接。

## 只读监看与接管

1. 对每台可见、已启用且在线的设备挂载 `RobotVideo(robot: robot, sn: device.sn)`。默认只读，不开启对讲或播放设备声音。[监看页](../lib/src/official/monitor_wall.dart)每页最多 9 路，SDK 同时最多接收 12 个监看控件。按终端解码能力减少路数，暂停、翻页和离开时卸载旧控件。
2. 进入控制前展示设备名和序列号，告知用户可能接管其他终端的控制权。用户确认后重新核对可用状态，卸载监看控件，等待 `WidgetsBinding.instance.endOfFrame`，再执行 `await robot.stopMonitors()`。若页面已离开或进入后台，终止切换。
3. 前台仅挂载一个 `RobotVideo(robot: robot, sn: device.sn, control: true)`。该控件会申请控制，避免在预加载、隐藏页面或列表中创建。控制期间保持控件稳定。
4. 退出时停止输入、关闭对讲，卸载控制控件并等待 `leave()`。完成释放后再恢复监看或切换设备。断线或急停后需要用户重新确认进入。

## 运动、急停与对讲

`status()` 返回 `Map<String, dynamic>`。参考[控制页](../lib/src/control.dart)，每 400 毫秒查询一次，避免请求重叠。仅当前台、有焦点、页面可见、未锁定、状态无错误且最近一次有效状态未满 950 毫秒时，允许根据下表开放操作。

| 字段 | 判断方式 |
| --- | --- |
| `ready`、`video`、`dog` | 分别表示控制连接可用、主画面实时可用、机身可控。运动必须三项都等于 `true`。 |
| `error`、`moving` | 出现非空错误时停止输入。移动中不修改镜头、灯光、网络或音频设置。 |
| `latencyMs` | 可选的控制网关往返时间，单位为毫秒。无可靠样本时省略。视频延迟和设备动作延迟需单独测量。 |
| `power`、`temp`、`cameras` | 可选电量、温度及镜头状态。不要依赖这些字段始终存在。 |

| 调用 | 交互要求 |
| --- | --- |
| `move(axes)` | 传入 4 个范围在 -1 至 1 的有限 `double`，依次为平移、前后、转向、保留位。正向依次为右移、前进、右转，保留位填 0。左杆负责前后与转向，右杆负责平移。按住期间每 100 毫秒取最新值，避免排队补发。 |
| `stop()` | 松开最后一个触点、滑出、触摸取消、失焦、旋转、离页、画面或状态失效时立即停止续发并停车。双杆正常松开一侧时，立即将该侧分量清零。 |
| `emergency()` | 急停按钮应始终可触达。立即清空触点、锁定输入并发起急停，不能等待面板操作结束。失败或结果未知时仍保持锁定，核实现场状态后退出并手动重新进入。 |
| `mic(true)`、`mic(false)` | 需当前会话获得对讲授权，首次授权手机录音后需重新按下。按住开启原声对讲，松开或中断立即关闭。开启请求尚未完成时也要关闭，并在迟到的成功结果返回后再次核对触点。 |
| `action(name, [value])` | 发送单项操作，除文本和增益外省略第二个参数。返回成功后仍需核对实际设备状态。 |

机身动作同样要求 `ready`、`video`、`dog` 均为真，支持 `stand`（站立）、`lowSpeed`（低速）、`move`（移动模式）、`stay`（原地模式）。`action('move')` 只切换模式，连续运动由 `move(axes)` 处理。麦克风和扬声器增益使用 `micGain`、`speakerGain`，第二个参数传 0 至 10 的数字字符串。

兼容旧界面的 `action` 还支持 `balanced`、`hd` 画质预设，`nearOn`、`nearOff`、`farOn`、`farOff`、`warnOn`、`warnOff`、`warnMode` 灯控，以及 `speak`（附文本）、`stopSpeak`。新界面优先使用下文的专用接口，便于核对设置、灯态和播放结果。

## 镜头、画中画和画质

切换前先停稳设备。`status()['cameras']` 中的 `choices` 是当前可选模式，`directions` 表示已知方向。调用 `camera(mode)` 时可传入其中一项，或传 `auto` 恢复自动选择。常见模式有 `front`、`rear`、`left`、`right`、`single`、`hd`、`lowLatency`。旧双摄的清晰度标识无法单独确定安装朝向。

`canPip == true` 时可调用 `camera('pipOn')`，使用 `camera('pipOff')` 关闭。`pip` 表示是否请求了小窗，`inset` 表示实际显示的小窗镜头。切换后等待 `current` 对应目标主镜头且 `video == true`，再允许运动。

以下设置以及灯光、网络和音频库操作均需要**当前控制会话、实时画面和静止的设备**。每次修改镜头设置都使用最近一次读取或成功修改后返回的 `CameraSettings`，下表用 `s` 表示。提示配置变化时重新读取，让用户重新核对。

| 调用 | 适用条件和结果 |
| --- | --- |
| `cameraInfo()` | 返回 `CameraSettings`。`s.cameras` 列出镜头编号 `number`、模式 `mode`、方向 `direction`、目标画质 `target` 和可空的实际协商参数 `negotiated`。 |
| `cameraLayout(s, directions)` | 按编号从 1 开始排列，方向取自 `CameraSettings.directions` 的键，数量与镜头数一致，且不重复。 |
| `cameraQuality(s, number, target)` | 仅当 `s.quality` 为真。传入 `CameraQuality(resolution, fps, kbps)` 或用 `null` 恢复自动。选项取自 `CameraQuality.resolutions`、`frameRates`、`bitrates`。 |
| `cameraSides(s, left: left, right: right)` | 仅当 `s.sides` 非空。设置左右侧摄是否推流，使用 `s.streaming(direction)` 检查开关。 |
| `cameraFocus(s, number)` | 仅当 `s.focus` 为真。指定已开启镜头优先获得较高码率，编号 0 取消。仅当前控制会话生效。 |
| `cameraProfile(target)` | 旧单路设备使用，要求当前模式为 `single`。使用 `CameraQuality.singleResolutions`、`frameRates`、`singleBitrates`，1080p 仅支持 30 帧/秒，码率 0 表示自动。此方法只确认设置回执。 |

## 灯光和网络切换

- `lightStatus()` 和 `setLight(name)` 返回 `RobotLights`，包含近光 `near`、远光 `far` 和警灯 `warn`。可用上文的灯控名称，另支持 `allOff` 全关。读取失败时显示未知，避免凭点击结果推断当前灯态。
- `networkStatus()` 返回 `RobotNetwork`。`network` 和 `label` 表示当前链路，`wifi` 表示 Wi-Fi 开关，`cellular` 表示蜂窝链路是否就绪，`ready` 表示控制端是否具备切换条件。
- 当 `ready` 为真时，先提示切换可能中断控制，再按用户选择调用 `switchNetwork(wifi: enabled, confirmed: true)`。关闭 Wi-Fi 前还需确认 `cellular == true`。成功时使用返回的网络状态，连接中断时停止输入并重新检查。旧版服务可能不接受切换授权，请保留原连接，勿自动重试。首次填写 Wi-Fi 信息使用设备列表的 `provisionWifi`。

## 音频库、快捷语和文字播报

在设备详情上传本机音频，单文件最大 100 MiB。可选择 MP3、WAV、M4A 等常见格式，具体以服务限额和设备解码能力为准。只上传已获授权的内容。进入控制后，音频和播报方法的 `sn` 必须与当前设备一致。

| 调用 | 说明 |
| --- | --- |
| `audioLibrary(sn)` | 返回 `AudioLibrary`，包含 `clips`、数量上限 `capacity`、已用字节 `used` 和字节上限 `limit`。按 `AudioClip.id` 操作，查看 `name`、`size`、是否已保存到设备 `saved` 和是否已过期 `expired`。 |
| `saveAudio(sn, id)`、`deleteAudio(sn, id, confirmed: true)` | 将有效音频保存到设备，或在用户确认后移除文件与目录记录。完成后刷新音频库。 |
| `playAudio(sn, id, count: 1, interval: 0)`、`stopAudio(sn)` | 启动和停止音频文件播放。 |
| `speechVoices(sn)` | 返回可选的 `List<SpeechVoice>`。为空或服务暂不可用时隐藏音色选择，保留默认播报。 |
| `speakText(sn, text, count: 1, interval: 0, voice: voice)`、`stopSpeech(sn)` | 启动和停止文字播报。省略 `voice` 使用默认音色。选择列表中的音色时只支持单次播报，对讲仍使用原声。 |
| `readPhrases()`、`writePhrases(phrases)` | 登录后即可管理本机快捷语，与控制会话无关。增删、编辑、排序后写入完整的 `List<String>`。内容不得重复，空列表表示清空。 |

快捷语和播报文本去除首尾空白后长度为 1 至 100，按 Dart 的 `String.length` 计算，不含控制字符。`count` 默认为 1，取 1 至 1000，包含首次播放。`interval` 默认为 0，取 0 至 3600 秒。循环由设备执行，需要停止时在退出控制前调用对应的停止方法。关闭面板后仍可能继续播放。

## 异常处理和离线验证

| 情况 | 建议处理 |
| --- | --- |
| `RobotException.expired == true` | 停止输入与轮询，释放视频和控制，退出登录，清空账号相关页面并返回登录页。重新登录后由用户重新选择操作。 |
| 权限、设备或参数不符合要求 | 展示 `RobotException.message`，重新读取设备或能力，禁用不可用项。用户完成授权后再操作。 |
| 更新、上传、删除或切换超时 | 标记结果未知。先刷新设备、任务或资源列表，核实结果后再由用户决定是否重试。 |
| 画面冻结、状态过期、失焦或连接中断 | 立即取消输入与对讲。停车未确认时保持锁定并核实现场状态，禁止自动恢复之前的运动。 |
| 页面关闭或账号已切换 | 忽略旧请求返回的界面更新，确保清理动作完成，避免延迟结果作用于新设备。 |

离线模式可用虚构账号演练登录、设备管理、监看布局、单摄与多摄界面、控制交互、灯光、网络、音频库和升级进度。示例启动时仍会检查 Android SDK 版本。设备和任务为模拟数据，画面为示意图，上传只新增模拟条目，配网不会扫描蓝牙或收集密码。快捷语、别名和设备顺序可保留在本机。

离线模式无法验证实机权限、指令执行、音视频质量、音色服务、蓝牙连接、升级结果或断线停车。部分模拟方法会直接返回成功。上线前请在授权测试设备上逐项验收，尤其检查松手、滑出、失焦、切后台、断流、急停和手动重新进入。
