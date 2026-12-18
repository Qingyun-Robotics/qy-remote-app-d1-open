// 可替换的控制界面。只通过公开 SDK 发起操作，画面与控制由同一会话管理。
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'robot.dart';
import 'official/control/audio_panel.dart';
import 'official/control/camera_panel.dart';
import 'official/control/control_glass.dart';
import 'official/control/control_workspace.dart';
import 'official/control/floating_joystick.dart';
import 'official/control/robot_gain_slider.dart';

part 'official/remote_view.dart';

const _blue = Color(0xff357bff);
const _mint = Color(0xff39dcb6);
const _muted = Color(0xff9eb5cd);
const _panel = Color(0xff122135);
const _background = Color(0xff09121e);
const _red = Color(0xffe13446);

// 松手、手指移出、失焦或画面中断都要取消输入。
typedef _Direction = (String, IconData, List<double>);

const _directions = <_Direction>[
  ('左转', Icons.rotate_left_rounded, [0, 0, -.4, 0]),
  ('前进', Icons.arrow_upward_rounded, [0, .4, 0, 0]),
  ('右转', Icons.rotate_right_rounded, [0, 0, .4, 0]),
  ('左移', Icons.arrow_back_rounded, [-.4, 0, 0, 0]),
  ('右移', Icons.arrow_forward_rounded, [.4, 0, 0, 0]),
  ('后退', Icons.arrow_downward_rounded, [0, -.4, 0, 0]),
];

enum _Pane { pad, tools, broadcast }

class ControlPage extends StatefulWidget {
  const ControlPage({
    super.key,
    required this.robot,
    required this.device,
    this.compact = false,
  });
  final bool compact;
  final RobotSdk robot;
  final RobotDevice device;

  @override
  State<ControlPage> createState() => _ControlPageState();
}

class _ControlPageState extends State<ControlPage> with WidgetsBindingObserver {
  final _text = TextEditingController();
  final _statusAge = Stopwatch();
  final _inputAge = Stopwatch();
  late final Timer _watch;
  Timer? _repeat;
  _Pane _pane = _Pane.pad;
  Map<String, dynamic> _status = {};
  int? _pointer;
  _Direction? _motion;
  // 全屏界面允许每侧一个触点。两侧共用一次运动会话和一个续发计时器。
  final _hands = <int, int>{};
  final _positions = [Offset.zero, Offset.zero];
  Future<void> Function()? _sampleNow;
  _OverlayPanel? _overlay;
  bool _stay = false, _panelBusy = false, _confirmNetwork = false;
  RobotNetwork? _network;
  RobotLights? _lamp;
  final _gains = <String, double>{};
  bool _motionStarted = false;
  int _revision = 0;
  bool _active = true, _focused = true, _visible = true;
  bool _leaving = false, _closing = false, _working = false, _polling = false;
  bool _speaking = false, _micOpening = false;
  Future<void>? _stopping;
  String? _notice, _lock;

  bool get _foreground => _active && _focused && _visible && !_leaving;
  bool get _fresh =>
      _statusAge.isRunning && _statusAge.elapsedMilliseconds < 950;
  String? get _fault {
    final message = _status['error'];
    return message is String && message.isNotEmpty ? message : null;
  }

  bool get _ready =>
      _foreground &&
      _fresh &&
      _lock == null &&
      _fault == null &&
      _status['ready'] == true;
  bool get _video => _status['video'] == true;
  bool get _movable => _ready && _video && _status['dog'] == true;
  bool get _idle =>
      _pointer == null &&
      !_panelBusy &&
      !_working &&
      !_micOpening &&
      _stopping == null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watch = Timer.periodic(const Duration(milliseconds: 400), (_) => _poll());
    WidgetsBinding.instance.addPostFrameCallback((_) => _poll());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = ModalRoute.isCurrentOf(context) ?? true;
    if (!_visible) _interrupt();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (!_active) _interrupt();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_leave());
    }
    if (_active) unawaited(_poll());
  }

  @override
  void didChangeViewFocus(ui.ViewFocusEvent event) {
    _focused = event.state == ui.ViewFocusState.focused;
    if (!_focused) _interrupt();
    if (_focused) unawaited(_poll());
  }

  @override
  void didChangeMetrics() {
    // 旋转屏幕时旧触点不能在新布局继续发出动作。
    if (_pointer != null) unawaited(_release());
  }

  void _interrupt() {
    _revision++;
    _statusAge.stop();
    if (_pointer != null) unawaited(_release());
  }

  Future<void> _poll() async {
    if (!mounted || !_foreground || _polling || _lock != null) return;
    _polling = true;
    final revision = _revision;
    Map<String, dynamic> next;
    try {
      next = await widget.robot.status().timeout(
        const Duration(milliseconds: 800),
      );
    } catch (e) {
      if (_exitIfExpired(e)) return;
      next = {'error': _error(e)};
    } finally {
      _polling = false;
    }
    if (!mounted || !_foreground || revision != _revision) return;
    _statusAge
      ..reset()
      ..start();
    setState(() => _status = next);
    if (_pointer != null &&
        (!_ready || !_video || (_motion != null && !_movable))) {
      unawaited(_release());
    }
  }

  // SDK 标记登录失效后，先释放当前会话。上级页面刷新设备时会返回登录页。
  bool _exitIfExpired(Object error) {
    if (error is! RobotException || !error.expired) return false;
    if (mounted && !_leaving) unawaited(_leave());
    return true;
  }

  String _error(Object error) =>
      error is RobotException ? error.toString() : '请求未完成，请检查连接';

  void _message(String message) {
    if (mounted && !_leaving && _lock == null)
      setState(() => _notice = message);
  }

  _Direction get _combined {
    double axis(double v) => v.abs() < 0.05 ? 0 : v * 0.4;
    return (
      '摇杆控制中',
      Icons.gamepad_outlined,
      [
        // 机身四轴依次是平移、前后、转向、保留。左杆负责前后和转向。
        axis(_positions[1].dx),
        axis(_positions[0].dy),
        axis(_positions[0].dx),
        0,
      ],
    );
  }

  void _stickChange(int side, int id, Offset value, bool start) {
    if (!_movable || _overlay != null || _pane != _Pane.pad) return;
    if (start) {
      if (_hands.containsKey(side) || (_hands.isEmpty && !_idle)) return;
      _hands[side] = id;
    } else if (_hands[side] != id) {
      // 不承接失焦、断流或急停之前的旧手指。
      return;
    }
    _positions[side] = side == 0 ? value : Offset(value.dx, 0);
    if (start && _hands.length == 1) {
      _hold(id, _combined);
      if (_pointer == null) {
        _hands.clear();
        _positions[side] = Offset.zero;
      }
    } else {
      final wasZero = _motion!.$3.every((v) => v == 0);
      setState(() => _motion = _combined);
      if (start || wasZero != _motion!.$3.every((v) => v == 0)) {
        unawaited(_sampleNow?.call());
      }
    }
  }

  void _stickEnd(int side, int id, bool cancelled) {
    if (_hands[side] != id) return;
    if (cancelled || _hands.length == 1) {
      unawaited(_release());
      return;
    }
    _hands.remove(side);
    _positions[side] = Offset.zero;
    setState(() => _motion = _combined);
    unawaited(_sampleNow?.call());
  }

  // 每次取最新轴值。调用未返回时不排队，不在停顿后补发旧动作。
  void _hold(int pointer, _Direction? motion) {
    if (_overlay != null || _pane != _Pane.pad || !_idle || !_ready || !_video)
      return;
    if (motion != null && !_movable) return;
    setState(() {
      _notice = null;
      _pointer = pointer;
      _motion = motion;
    });
    if (motion == null) {
      unawaited(_talk(pointer));
      return;
    }
    _inputAge
      ..reset()
      ..start();
    var sending = false;
    var zero = true;
    var braking = false;
    Future<void> sample() async {
      if (_pointer != pointer) return;
      if (_pane != _Pane.pad ||
          !_movable ||
          _inputAge.elapsedMilliseconds > 250) {
        await _release();
        return;
      }
      final axes = _motion!.$3;
      final idle = axes.every((x) => x == 0);
      // 回中或松开最后一个偏移的摇杆时，停止请求不能被尚未返回的运动请求挡住。
      if (braking || (sending && !idle)) return;
      _inputAge.reset();
      if (idle && zero) return;
      zero = idle;
      if (idle) {
        braking = true;
      } else {
        sending = true;
      }
      try {
        if (idle) {
          await widget.robot.stop();
        } else {
          _motionStarted = true;
          await widget.robot.move(axes);
        }
      } catch (e) {
        if (_exitIfExpired(e)) return;
        if (_pointer == pointer) {
          if (idle) _lock ??= '停止未确认，请现场检查并退出';
          await _release();
          _message(_error(e));
        }
      } finally {
        if (idle) {
          braking = false;
        } else {
          sending = false;
        }
      }
    }

    _sampleNow = sample;
    _repeat = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => sample(),
    );
    unawaited(sample());
  }

  Future<void> _talk(int pointer) async {
    _micOpening = true;
    try {
      await widget.robot.mic(true);
      if (!mounted || _leaving) return;
      if (_pointer != pointer || !_foreground || !_ready || !_video) {
        await widget.robot.mic(false);
      } else {
        setState(() => _speaking = true);
      }
    } catch (e) {
      if (_exitIfExpired(e)) return;
      if (_pointer == pointer) await _release();
      _message(_error(e));
    } finally {
      _micOpening = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _release({bool brake = false}) {
    final talking = _pointer != null && _motion == null;
    final moving = _motion != null && _motionStarted;
    final held = _pointer != null;
    _motionStarted = false;
    _repeat?.cancel();
    _pointer = null;
    _motion = null;
    _sampleNow = null;
    _hands.clear();
    _positions[0] = _positions[1] = Offset.zero;
    _speaking = false;
    if (_stopping != null) return _stopping!;
    if (mounted && held) setState(() {});
    if (!brake && !moving && !talking) return Future.value();
    return _stopping =
        Future.wait([
              if (moving || brake) widget.robot.stop(),
              if (talking) widget.robot.mic(false),
            ])
            .timeout(const Duration(seconds: 3))
            .then<void>((_) {
              if (brake) _message('已发送停止请求');
            })
            .catchError((Object error) {
              if (_exitIfExpired(error)) return;
              _lock ??= '停止未确认，请现场检查并退出';
            })
            .whenComplete(() {
              _stopping = null;
              if (mounted) setState(() {});
            });
  }

  Future<void> _emergency() async {
    // 等待停车回执期间仍可急停。中断退出，保留当前会话供用户核对结果。
    if (_closing) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _leaving = false;
      _overlay = null;
      _panelBusy = false;
      _lock = '正在请求急停，控制已锁定';
    });
    unawaited(_release());
    try {
      await widget.robot.emergency();
      if (mounted) {
        setState(() => _lock = '已请求急停，请确认现场并退出');
      }
    } catch (e) {
      if (_exitIfExpired(e)) return;
      if (mounted) setState(() => _lock = '急停未确认，请现场停机');
    }
  }

  Future<void> _leave() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    _watch.cancel();
    await _release();
    if (!mounted || !_leaving || _closing) return;
    setState(() => _closing = true);
    try {
      await widget.robot.leave().timeout(const Duration(seconds: 10));
    } catch (_) {
      if (mounted) {
        setState(() {
          _closing = false;
          _lock = '控制释放未确认，请重试退出';
          _leaving = false;
        });
      }
      return;
    }
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent == true) {
      Navigator.of(context).pop();
    } else if (route?.isActive == true) {
      Navigator.of(context).removeRoute(route!);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watch.cancel();
    _repeat?.cancel();
    _pointer = null;
    if (!_leaving) unawaited(widget.robot.leave().catchError((Object _) {}));
    _text.dispose();
    super.dispose();
  }

  void _openOverlay(_OverlayPanel? next) {
    if (_panelBusy || _working) return;
    if (next != null) {
      if (!_idle || !_foreground || _lock != null) return;
      if (next != _OverlayPanel.status && !_ready) return;
      if (next != _OverlayPanel.status &&
          next != _OverlayPanel.camera &&
          !_video)
        return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _notice = null;
      _overlay = next;
      _confirmNetwork = false;
      _lamp = null;
      _network = null;
    });
    if (next == _OverlayPanel.lights) unawaited(_changeLights());
    if (next == _OverlayPanel.status) unawaited(_readNetwork());
  }

  void _panelStatus(bool busy) {
    if (mounted && _lock == null) setState(() => _panelBusy = busy);
  }

  void _panelError(RobotException e) {
    if (!_exitIfExpired(e)) _message(e.message);
  }

  Future<void> _changeLights([String? name]) async {
    if (!_ready || !_idle || !_video || _overlay != _OverlayPanel.lights)
      return;
    setState(() {
      _working = true;
      _notice = '正在核对灯态';
      _lamp = null;
    });
    try {
      final state = name == null
          ? await widget.robot.lightStatus()
          : await widget.robot.setLight(name);
      if (!mounted || !_foreground || _lock != null) return;
      _lamp = state;
      _notice = '已读取灯态';
    } catch (e) {
      if (!_exitIfExpired(e)) _message(_error(e));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _changeNetwork() {
    if (!_ready || !_idle || !_video || _overlay != _OverlayPanel.status)
      return;
    if (!widget.robot.networkAdmin) return;
    final status = _network;
    if (status == null || !status.ready || status.wifi && !status.cellular)
      return;
    if (!_confirmNetwork) {
      setState(() => _confirmNetwork = true);
      return;
    }
    unawaited(_readNetwork(wifi: !status.wifi));
  }

  Future<void> _readNetwork({bool? wifi}) async {
    if (!_ready || !_idle || !_video || _overlay != _OverlayPanel.status)
      return;
    setState(() {
      _working = true;
      _confirmNetwork = false;
      _notice = wifi == null ? '正在获取网络状态' : '正在停车并切换网络';
      _network = null;
    });
    try {
      if (wifi != null) {
        await _release(brake: true);
        if (!mounted || !_ready || !_video) return;
      }
      final state = wifi == null
          ? await widget.robot.networkStatus()
          : await widget.robot.switchNetwork(wifi: wifi, confirmed: true);
      if (!mounted || !_foreground || _lock != null) return;
      _network = state;
      _notice = wifi == null ? null : '已切换到${state.label}';
    } catch (e) {
      if (!_exitIfExpired(e)) _message(_error(e));
    } finally {
      if (mounted)
        setState(() {
          if (_lock != null) _overlay = null;
          _working = false;
        });
    }
  }

  void _show(_Pane pane) {
    // 同一帧内可能有第二个手指触发按钮，不能在按住方向键时移除它。
    if (!_idle || !_foreground || _lock != null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _pane = pane;
      _notice = null;
    });
  }

  Future<void> _action(String name, String label, [String value = '']) async {
    if (!_ready || !_idle || !_video) return;
    if (const {'stand', 'move', 'stay'}.contains(name) && !_movable) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _working = true;
      _notice = '正在请求$label';
    });
    try {
      await widget.robot.action(name, value);
      if (!mounted) return;
      if (_lock != null || _leaving) return;
      if (name == 'speak' && _text.text.trim() == value) _text.clear();
      if (name == 'micGain' || name == 'speakerGain') {
        _gains[name] = double.parse(value);
      }
      if (name == 'stay' || name == 'move') _stay = name == 'stay';
      _pane = _Pane.pad;
      _message('已发送$label请求');
    } catch (e) {
      _gains.remove(name);
      if (!_exitIfExpired(e)) _message(_error(e));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _selectCamera(String camera) async {
    if (!_ready || !_idle) return;
    setState(() {
      _working = true;
      _notice = '正在切换画面';
    });
    _revision++;
    try {
      await _release(brake: true);
      if (!_foreground || _lock != null) return;
      await widget.robot.camera(camera);
      if (!mounted || _lock != null || _leaving) return;
      _overlay = null;
      _pane = _Pane.pad;
      _notice = null;
    } catch (e) {
      if (!_exitIfExpired(e)) _message(_error(e));
    } finally {
      _revision++;
      _statusAge.stop();
      if (mounted) {
        setState(() {
          if (_lock != null) _overlay = null;
          _working = false;
        });
        unawaited(_poll());
      }
    }
  }

  String get _hint {
    if (_leaving) return '正在释放控制权';
    if (_lock != null) return _lock!;
    if (_fault != null) return _fault!;
    if (!_ready) return '正在等待控制连接';
    if (!_video) return '等待实时画面，运动已禁用';
    if (_pointer != null)
      return _motion?.$1 ?? (_speaking ? '对讲中，松开结束' : '正在开启麦克风');
    if (!_movable) return '运动通道未就绪';
    if (_notice != null) return _notice!;
    return widget.compact ? '按住方向键操作，松开停止' : '';
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (_overlay != null) {
        _openOverlay(null);
      } else {
        unawaited(_leave());
      }
    },
    child: !widget.compact
        ? _officialView()
        : Scaffold(
            backgroundColor: _background,
            body: SafeArea(
              child: Column(
                children: [
                  _header(),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final wide =
                            box.maxWidth >= 480 && box.maxWidth > box.maxHeight;
                        return Flex(
                          direction: wide ? Axis.horizontal : Axis.vertical,
                          children: [
                            Expanded(
                              flex: wide ? 6 : 4,
                              child: ColoredBox(
                                color: Colors.black,
                                child: RobotVideo(
                                  robot: widget.robot,
                                  sn: widget.device.sn,
                                  control: true,
                                ),
                              ),
                            ),
                            Expanded(flex: wide ? 5 : 6, child: _panelBody()),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
  );

  Widget _header() => SizedBox(
    height: 58,
    child: Row(
      children: [
        IconButton(
          tooltip: '退出控制',
          onPressed: _leaving ? null : _leave,
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                widget.device.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (MediaQuery.textScalerOf(context).scale(16) <= 22)
                Text(
                  '${widget.robot.demo ? '离线演示' : '独占控制'}  ·  ${widget.device.sn}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          key: const Key('emergency'),
          onPressed: _closing ? null : _emergency,
          icon: const Icon(Icons.stop_circle_outlined, size: 22),
          label: const Text(
            '急停',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: _red,
            foregroundColor: Colors.white,
            minimumSize: const Size(88, 42),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(width: 12),
      ],
    ),
  );

  Widget _panelBody() {
    final onPad = _pane == _Pane.pad;
    final color = _lock != null
        ? const Color(0xffff858c)
        : _movable
        ? _mint
        : const Color(0xffffc266);
    return LayoutBuilder(
      builder: (_, box) {
        if (box.maxHeight < 96 && _pane == _Pane.broadcast) return _broadcast();
        if (box.maxHeight < 96)
          return Center(
            child: Text(_hint, style: TextStyle(color: color)),
          );
        final compact = box.maxHeight < 235;
        return Padding(
          padding: compact
              ? const EdgeInsets.fromLTRB(6, 0, 6, 2)
              : const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: Column(
            children: [
              SizedBox(
                height: compact ? 38 : 40,
                child: Row(
                  children: [
                    Icon(Icons.circle, color: color, size: 7),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        compact
                            ? _hint
                            : switch (_pane) {
                                _Pane.pad => '机器狗',
                                _Pane.tools => '快捷操作',
                                _Pane.broadcast => '文字播报',
                              },
                        style: TextStyle(
                          fontSize: compact ? 11 : 16,
                          color: compact ? color : Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: compact ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (!compact && _status['power'] is num) ...[
                      const Icon(
                        Icons.battery_std_rounded,
                        size: 15,
                        color: _mint,
                      ),
                      Text(
                        '${(_status['power'] as num).round()}%',
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                    TextButton.icon(
                      key: const Key('tools'),
                      onPressed: !_idle || _leaving || _lock != null
                          ? null
                          : () => _show(onPad ? _Pane.tools : _Pane.pad),
                      icon: Icon(
                        onPad ? Icons.tune_rounded : Icons.close_rounded,
                        size: 17,
                      ),
                      label: Text(onPad ? '操作' : '返回'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: switch (_pane) {
                  _Pane.pad => _pad(),
                  _Pane.tools => _tools(),
                  _Pane.broadcast => _broadcast(),
                },
              ),
              if (!compact)
                SizedBox(
                  height: 28,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _hint,
                        style: TextStyle(color: color, fontSize: 13),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _pad() {
    const d = _directions;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 336),
        child: LayoutBuilder(
          builder: (_, box) {
            if (box.maxHeight < 135)
              return const Center(child: Text('请扩大控制区域'));
            final keys = <Widget>[
              for (final item in d.take(4)) _holdKey(item),
              _button(
                '停止',
                Icons.stop_rounded,
                () => _release(brake: true),
                accent: true,
              ),
              _holdKey(d[4]),
              _holdKey(null),
              _holdKey(d[5]),
              _button(
                '播报',
                Icons.campaign_outlined,
                _idle && _ready && _video ? () => _show(_Pane.broadcast) : null,
              ),
            ];
            return Column(
              children: [
                for (int i = 0; i < 3; i++)
                  Expanded(
                    child: Row(
                      children: [
                        for (int j = 0; j < 3; j++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: keys[3 * i + j],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _button(
    String name,
    IconData icon,
    VoidCallback? action, {
    bool accent = false,
  }) {
    return FilledButton(
      onPressed: action,
      style: FilledButton.styleFrom(
        padding: EdgeInsets.zero,
        backgroundColor: accent ? _blue : _panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        foregroundColor: Colors.white,
        disabledBackgroundColor: _panel,
        disabledForegroundColor: _muted.withValues(alpha: .45),
      ),
      child: _face(icon, name),
    );
  }

  Widget _holdKey(_Direction? motion) {
    final name = motion?.$1 ?? '按住说话';
    final held = _pointer != null && _motion == motion;
    final enabled = _idle && (motion == null ? _ready && _video : _movable);
    final color = held
        ? Colors.white
        : enabled
        ? const Color(0xffd8e9ff)
        : const Color(0xff52657c);
    return LayoutBuilder(
      builder: (_, size) => Semantics(
        label: name,
        button: true,
        enabled: held || enabled,
        child: Listener(
          key: ValueKey('hold-$name'),
          onPointerDown: (e) {
            if (enabled && e.buttons == kPrimaryButton)
              _hold(e.pointer, motion);
          },
          onPointerMove: (e) {
            if (e.pointer == _pointer &&
                !(Offset.zero & size.biggest).contains(e.localPosition))
              unawaited(_release());
          },
          onPointerUp: (e) {
            if (e.pointer == _pointer) unawaited(_release());
          },
          onPointerCancel: (e) {
            if (e.pointer == _pointer) unawaited(_release());
          },
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: held ? _blue : _panel,
              border: Border.all(
                color: held ? Colors.white54 : const Color(0xff20344b),
              ),
            ),
            child: DefaultTextStyle(
              style: TextStyle(color: color),
              child: IconTheme(
                data: IconThemeData(
                  color: motion == null && enabled ? _mint : color,
                ),
                child: _face(motion?.$2 ?? Icons.mic_none_rounded, name),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _face(IconData icon, String text) => LayoutBuilder(
    builder: (_, box) => Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Flex(
          direction: box.maxHeight >= 62 ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24),
            const SizedBox(width: 4, height: 3),
            Text(
              text,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _tools() {
    final choose = _ready && _idle;
    return SingleChildScrollView(
      child: Wrap(
        spacing: 8,
        runSpacing: 5,
        alignment: WrapAlignment.center,
        children: [
          for (final item in {'auto': '机身 · 自动', 'hd': '机身 · 高清'}.entries)
            OutlinedButton(
              onPressed: choose ? () => _selectCamera(item.key) : null,
              child: Text(item.value),
            ),
          for (final item in {
            'stand': '站起',
            'move': '移动模式',
            'stay': '原地模式',
          }.entries)
            FilledButton.tonal(
              onPressed: _idle && _movable
                  ? () => _action(item.key, item.value)
                  : null,
              child: Text(item.value),
            ),
          for (final item in {'nearOn': '开启近光灯', 'nearOff': '关闭近光灯'}.entries)
            FilledButton.tonal(
              onPressed: choose && _video
                  ? () => _action(item.key, item.value)
                  : null,
              child: Text(item.value),
            ),
        ],
      ),
    );
  }

  Widget _broadcast() => SingleChildScrollView(
    child: Column(
      children: [
        TextField(
          controller: _text,
          maxLength: 100,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: '输入要由机器人播报的文字',
          ),
        ),
        FilledButton.icon(
          onPressed: !_idle || !_ready || !_video
              ? null
              : () {
                  final value = _text.text.trim().replaceAll(
                    RegExp(r'[\r\n\t]+'),
                    ' ',
                  );
                  if (value.isEmpty) {
                    _message('请填写播报内容');
                    return;
                  }
                  if (value.length > 100) {
                    _message('播报内容过长，请缩短后重试');
                    return;
                  }
                  unawaited(_action('speak', '播报', value));
                },
          icon: const Icon(Icons.send_rounded),
          label: const Text('发送播报'),
        ),
      ],
    ),
  );
}
