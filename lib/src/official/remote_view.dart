part of '../control.dart';

const _ink = ControlGlass.ink;
const _teal = ControlWorkspace.accent;
const _danger = Color(0xff933d42);

enum _OverlayPanel { camera, lights, volume, speech, status }

/// 保持同一视频控件挂载，工具栏只展示公开 SDK 支持的操作。
extension _RemoteView on _ControlPageState {
  Widget _actions(List<Widget> items) =>
      Row(mainAxisSize: MainAxisSize.min, children: items);

  Widget _device(bool compact) {
    final power = _status['power'] ?? widget.device.power;
    final status = _lock != null
        ? '已锁定'
        : _movable
        ? '控制中'
        : '未就绪';
    return ControlGlass(
      child: _actions([
        _Button(
          icon: Icons.chevron_left,
          tooltip: '结束控制',
          onTap: _leaving ? null : _leave,
        ),
        if (!compact)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: Tooltip(
              message: widget.device.sn,
              child: Text(
                widget.device.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        _Button(text: status, selected: _movable),
        if (power is num)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              '${power.toStringAsFixed(0)}%',
              style: const TextStyle(color: _ink, fontWeight: FontWeight.w600),
            ),
          ),
      ]),
    );
  }

  Widget _posture() {
    final enabled = _idle && _movable && _overlay == null;
    return ControlGlass(
      child: _actions([
        _Button(
          text: '站立',
          icon: Icons.accessibility_new_outlined,
          onTap: enabled ? () => _action('stand', '站立') : null,
        ),
        _Button(
          key: const Key('movement-mode'),
          text: _stay ? '原地' : '移动',
          icon: Icons.sync_alt,
          onTap: !enabled
              ? null
              : () => _stay ? _action('move', '移动模式') : _action('stay', '原地模式'),
        ),
      ]),
    );
  }

  Widget _telemetry(String message, {bool warning = false}) => IgnorePointer(
    child: ControlGlass(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        child: Text(
          message,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: warning ? _danger : _ink,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );

  Widget _header(double width, double height) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final narrow = width < 690 * scale;
    final compact = width < 495 * scale;
    final temp = _status['temp'];
    final details = _overlay == _OverlayPanel.status;
    final message = _hint;
    final warning = _lock != null || _fault != null;
    final status = widget.robot.demo
        ? '离线演示'
        : _ready
        ? '控制已连接'
        : '等待连接';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: _device(compact),
                ),
              ),
            ),
            const SizedBox(width: 5),
            if (!narrow) ...[_posture(), const SizedBox(width: 5)],
            if (width >= 280)
              ControlGlass(
                child: _Button(
                  icon: widget.robot.demo
                      ? Icons.offline_bolt_outlined
                      : _ready
                      ? Icons.wifi
                      : Icons.wifi_off,
                  text: compact ? null : status,
                  tooltip: '连接状态',
                  selected: details,
                  onTap: details
                      ? () => _openOverlay(null)
                      : _idle && _overlay == null && _lock == null
                      ? () => _openOverlay(_OverlayPanel.status)
                      : null,
                ),
              ),
            const SizedBox(width: 5),
            ControlGlass(
              child: _Button(
                key: const Key('official-emergency'),
                icon: Icons.stop_circle_outlined,
                text: '急停',
                danger: true,
                onTap: _closing ? null : _emergency,
              ),
            ),
          ],
        ),
        if (height >= 108 && !_showWorkspace) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              if (narrow && !warning) ...[_posture(), const SizedBox(width: 5)],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: _telemetry(
                    message.isNotEmpty
                        ? message
                        : details
                        ? '$status · ${_video ? '视频就绪' : '等待视频'} · ${_movable ? '机身就绪' : '机身未就绪'}'
                        : '温度  ${temp is num && temp.isFinite ? temp.toStringAsFixed(2) : '--'} °C${compact && widget.robot.demo ? '  ·  离线演示' : ''}',
                    warning: warning,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _holdToTalk(bool compact) => Builder(
    builder: (ctx) {
      final available =
          _ready &&
          _video &&
          _overlay == null &&
          (_idle || _pointer != null && _motion == null);
      final label = _speaking
          ? '松开结束'
          : _micOpening
          ? '正在准备'
          : '按住说话';
      void end(PointerEvent event) {
        if (_motion == null && _pointer == event.pointer) unawaited(_release());
      }

      return Listener(
        key: const Key('official-ptt'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (available && event.buttons == kPrimaryButton)
            _hold(event.pointer, null);
        },
        onPointerMove: (event) {
          final size = ctx.size;
          if (size != null &&
              !(Offset.zero & size).contains(event.localPosition))
            end(event);
        },
        onPointerUp: end,
        onPointerCancel: end,
        child: Opacity(
          opacity: available ? 1 : .52,
          child: Semantics(
            label: '对讲，按住说话，松开结束',
            enabled: available,
            excludeSemantics: true,
            child: _Button(
              icon: _speaking ? Icons.mic : Icons.mic_none,
              text: compact ? null : label,
              tooltip: label,
              selected: true,
            ),
          ),
        ),
      );
    },
  );

  List<Widget> _lightControls(bool enabled) => [
    for (final (name, label, active) in [
      ('near', '近光灯', _lamp?.near ?? false),
      ('far', '远光灯', _lamp?.far ?? false),
      ('warn', '红蓝警灯', _lamp?.warn ?? false),
    ])
      _Button(
        text: label,
        selected: active,
        onTap: enabled && _lamp != null
            ? () => _changeLights('$name${active ? 'Off' : 'On'}')
            : null,
      ),
    _Button(
      text: '警灯模式',
      onTap: enabled && _lamp != null ? () => _changeLights('warnMode') : null,
    ),
    _Button(
      text: '全部关闭',
      onTap: enabled ? () => _changeLights('allOff') : null,
    ),
    _Button(text: '刷新灯态', onTap: enabled ? () => _changeLights() : null),
  ];

  Widget _toolbar(double width) {
    final compact =
        width < 510 * MediaQuery.textScalerOf(context).scale(14) / 14;
    final enabled = _ready && _video && _idle;
    final camera = _ready && _idle;
    final controls = <Widget>[];
    switch (_overlay) {
      case _OverlayPanel.lights:
        controls.addAll(_lightControls(enabled));
      case _OverlayPanel.volume:
        final sliderWidth = (width * .33).clamp(176.0, 280.0);
        for (final (name, label) in [
          ('micGain', '麦克风'),
          ('speakerGain', '扬声器'),
        ]) {
          controls.add(
            SizedBox(
              width: sliderWidth,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: RobotGainSlider(
                  key: ValueKey(name),
                  label: label,
                  confirmed: _gains[name],
                  onApply: enabled && _overlay == _OverlayPanel.volume
                      ? (v) {
                          if (_overlay == _OverlayPanel.volume) {
                            _action(name, '$label增益', v.toStringAsFixed(1));
                          }
                        }
                      : null,
                ),
              ),
            ),
          );
        }
      case _OverlayPanel.camera:
      case _OverlayPanel.speech:
      case _OverlayPanel.status:
      case null:
        controls.addAll([
          _Button(
            icon: Icons.videocam_outlined,
            text: compact ? null : '摄像头',
            tooltip: '切换镜头',
            onTap: camera ? () => _openOverlay(_OverlayPanel.camera) : null,
          ),
          _Button(
            icon: Icons.lightbulb_outline,
            text: compact ? null : '灯光',
            tooltip: '灯光',
            onTap: enabled ? () => _openOverlay(_OverlayPanel.lights) : null,
          ),
          _Button(
            icon: Icons.volume_up_outlined,
            text: compact ? null : '音量',
            tooltip: '音量',
            onTap: enabled ? () => _openOverlay(_OverlayPanel.volume) : null,
          ),
          _Button(
            icon: Icons.campaign_outlined,
            text: compact ? null : '文字喊话',
            tooltip: '文字喊话',
            onTap: enabled ? () => _openOverlay(_OverlayPanel.speech) : null,
          ),
        ]);
    }
    return ControlGlass(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_overlay != null)
              _Button(
                icon: Icons.close_rounded,
                tooltip: '收起工具',
                onTap: () => _openOverlay(null),
              ),
            Flexible(
              child: SingleChildScrollView(
                key: ValueKey(_overlay),
                scrollDirection: Axis.horizontal,
                child: _actions(controls),
              ),
            ),
            if (_overlay == null || width >= 510)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: _holdToTalk(compact),
              ),
          ],
        ),
      ),
    );
  }

  Widget _workArea(double margin, Size size) {
    final active = _movable && _overlay == null && (_idle || _hands.isNotEmpty);
    final narrow =
        size.width < 690 * MediaQuery.textScalerOf(context).scale(14) / 14;
    final headerHeight = narrow ? 104.0 : 92.0;
    final bottomInset = size.height < 305
        ? 8.0
        : (size.height * .055).clamp(20.0, 44.0);
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final maxHeight = box.maxHeight - headerHeight;
              if (maxHeight < 48 || size.width < 250) {
                return Align(
                  alignment: Alignment.bottomCenter,
                  child: _telemetry('请扩大窗口后操作'),
                );
              }
              return Stack(
                fit: StackFit.expand,
                children: [
                  for (final side in [0, 1])
                    Align(
                      alignment: side == 0
                          ? Alignment.bottomLeft
                          : Alignment.bottomRight,
                      child: SizedBox(
                        width: box.maxWidth * .35,
                        height: math.min(maxHeight, box.maxHeight * .65),
                        child: IgnorePointer(
                          ignoring: !active,
                          child: Opacity(
                            opacity: active ? 1 : .44,
                            child: FloatingJoystick(
                              key: ValueKey(side),
                              pointer: _hands[side],
                              value: _positions[side],
                              label: side == 0 ? '前进后退、左右转向' : '左右平移',
                              horizontalOnly: side == 1,
                              onChanged: (id, value, start) =>
                                  _stickChange(side, id, value, start),
                              onEnd: (id, cancelled) =>
                                  _stickEnd(side, id, cancelled),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        if (size.height >= 190) ...[
          const SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: margin),
            child: _toolbar(size.width - margin * 2),
          ),
          SizedBox(height: bottomInset),
        ],
      ],
    );
  }

  Widget _officialView() => Scaffold(
    backgroundColor: Colors.black,
    body: Stack(
      fit: StackFit.expand,
      children: [
        RobotVideo(robot: widget.robot, sn: widget.device.sn, control: true),
        SafeArea(
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: LayoutBuilder(
              builder: (context, box) {
                final margin = box.maxWidth < 600 ? 6.0 : 14.0;
                return Stack(
                  children: [
                    if (_showWorkspace)
                      Positioned(
                        top: math.min(56, box.maxHeight),
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _workspace(),
                      )
                    else
                      Positioned.fill(child: _workArea(margin, box.biggest)),
                    Positioned(
                      top: 6,
                      left: margin,
                      right: margin,
                      child: _header(box.maxWidth, box.maxHeight),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    ),
  );

  bool get _showWorkspace =>
      _overlay == _OverlayPanel.camera ||
      _overlay == _OverlayPanel.speech ||
      _overlay == _OverlayPanel.status;

  Widget _networkPanel() {
    final link = _network;
    final latency = _status['latencyMs'];
    final enabled = _ready && _video && _idle;
    final canChange =
        widget.robot.networkAdmin &&
        enabled &&
        link != null &&
        link.ready &&
        (!link.wifi || link.cellular);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_video ? "视频就绪" : "等待视频"}  ·  ${_movable ? "机身就绪" : "机身未就绪"}',
          style: const TextStyle(color: _teal),
        ),
        const SizedBox(height: 8),
        Text(
          '控制网关往返　${_ready && latency is num && latency.isFinite && latency >= 0 ? "${latency.round()} ms" : "未知"}',
        ),
        const SizedBox(height: 16),
        Text(
          '当前网络　${link?.label ?? "未知"}',
          style: const TextStyle(
            fontSize: 20,
            color: _ink,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        if (link != null)
          Text(
            'Wi-Fi ${link.wifi ? "已开启" : "已关闭"}　·　蜂窝网络${link.cellular ? "就绪" : "未就绪"}',
          ),
        const SizedBox(height: 12),
        if (_confirmNetwork)
          const Text(
            '切换前将请求停车。视频和控制可能中断，请确认设备已停稳、周围安全，并有人能在现场接管。',
            style: TextStyle(color: Colors.amber),
          ),
        if (!widget.robot.networkAdmin)
          const Text("当前应用仅可查看网络状态。")
        else if (link != null && !canChange)
          const Text('请确认设备支持切换，且控制、视频和备用网络均已就绪。'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            _Button(
              text: _confirmNetwork ? '取消并刷新' : '刷新网络',
              onTap: enabled ? () => _readNetwork() : null,
            ),
            if (link != null)
              _Button(
                text: _confirmNetwork
                    ? '确认切换'
                    : link.wifi
                    ? '切换到蜂窝网络'
                    : '切换到 Wi-Fi',
                selected: _confirmNetwork,
                onTap: canChange ? _changeNetwork : null,
              ),
          ],
        ),
      ],
    );
  }

  Widget _workspace() {
    final camera = _overlay == _OverlayPanel.camera;
    final speech = _overlay == _OverlayPanel.speech;
    final panel = camera
        ? CameraPanel(
            robot: widget.robot,
            cameras: _status['cameras'] as Map?,
            onSelect: _selectCamera,
            enabled: _ready && !_working,
            onError: _panelError,
            onBusy: _panelStatus,
          )
        : speech
        ? AudioPanel(
            robot: widget.robot,
            sn: widget.device.sn,
            enabled: _ready && _video,
            onError: _panelError,
            onBusy: _panelStatus,
          )
        : _networkPanel();
    return Material(
      color: ControlWorkspace.background,
      child: LayoutBuilder(
        builder: (context, size) => Column(
          children: [
            if (size.maxHeight >= 46)
              SizedBox(
                height: 44,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '收起工具',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: _panelBusy || _working
                          ? null
                          : () => _openOverlay(null),
                    ),
                    Flexible(
                      flex: 2,
                      child: Text(
                        camera
                            ? '镜头与画质'
                            : speech
                            ? '文字喊话'
                            : '连接状态',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (_hint.isNotEmpty)
                      Flexible(
                        flex: 4,
                        child: Text(
                          _hint,
                          style: const TextStyle(color: _teal),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: camera
                  ? panel
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 880),
                          child: SizedBox(width: double.infinity, child: panel),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({
    super.key,
    this.text,
    this.icon,
    this.tooltip,
    this.onTap,
    this.selected = false,
    this.danger = false,
  });
  final String? text, tooltip;

  final IconData? icon;
  final VoidCallback? onTap;
  final bool selected, danger;

  @override
  Widget build(BuildContext context) {
    final background = danger
        ? _danger
        : selected
        ? _teal
        : Colors.transparent;
    final foreground = danger || selected ? Colors.white : _ink;
    Widget button = Semantics(
      button: true,
      enabled: onTap != null,
      label: tooltip ?? text,
      selected: selected,
      onTap: onTap,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40, minWidth: 40),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: text == null ? 7 : 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) Icon(icon, size: 17, color: foreground),
                    if (text != null && icon != null) const SizedBox(width: 5),
                    if (text != null)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: double.infinity),
                        child: Text(
                          text!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: foreground,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (onTap == null && !selected) {
      button = Opacity(opacity: .52, child: button);
    }
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}
