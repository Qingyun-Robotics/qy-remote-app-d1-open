part of '../control.dart';

enum _OverlayPanel { lights, volume, speech }

/// 原版全屏布局。视频视图在同一会话内保持挂载，所有操作都经公开 SDK 发送。
extension _RemoteView on _ControlPageState {
  Widget _officialView() => Scaffold(
    backgroundColor: Colors.black,
    body: Stack(
      fit: StackFit.expand,
      children: [
        RobotVideo(robot: widget.robot, sn: widget.device.sn, control: true),
        const FullScreenCrossLines(),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final small = box.maxWidth < 600;
              final height = box.maxHeight;
              final top = small ? 92.0 : 56.0;
              final controls = height >= top + 156 && box.maxWidth >= 300;
              return MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Stack(
                  children: [
                    if (controls) ...[
                      Positioned(
                        top: top,
                        left: 10,
                        right: 10,
                        bottom: 56,
                        child: _joysticksArea(),
                      ),
                      Positioned(top: top, left: 9, child: _telemetryBadge()),
                      Positioned(
                        top: top,
                        right: 9,
                        child: _iconChip(
                          icon: Icons.campaign_outlined,
                          label: '文字喊话',
                          onTap: () => _openOverlay(_OverlayPanel.speech),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _bottomBar(small),
                      ),
                    ],
                    if (_overlay != null)
                      Positioned(
                        top: math.min(height, top),
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: _sheet(_overlay!),
                      ),
                    if (height >= top + 30 && _overlay == null)
                      Positioned(
                        left: small ? 50 : 135,
                        right: small ? 50 : 135,
                        top: top + 3,
                        child: _banner(
                          controls || _lock != null ? _hint : '请扩大窗口后操作',
                        ),
                      ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: _commandButtonsBar(small, height),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _banner(String message) {
    if (message.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: Center(
        child: Container(
          decoration: BoxDecoration(
            color: _lock != null || _fault != null
                ? RobotControlStyle.danger
                : Colors.black87,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(
            message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ),
      ),
    );
  }

  Widget _iconChip({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool active = false,
    bool always = false,
  }) {
    final enabled = always || (_ready && _idle && _video);
    return Tooltip(
      message: label,
      child: Opacity(
        opacity: enabled ? 1 : .45,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(RobotControlStyle.radius),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: active
                    ? RobotControlStyle.surfaceActive
                    : RobotControlStyle.surface,
                borderRadius: BorderRadius.circular(RobotControlStyle.radius),
                border: Border.all(
                  color: active
                      ? RobotControlStyle.accent.withValues(alpha: .48)
                      : RobotControlStyle.border,
                ),
              ),
              child: Icon(
                icon,
                size: 20,
                color: active
                    ? const Color(0xff8cb8ff)
                    : RobotControlStyle.text,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _commandButtonsBar(bool small, double height) {
    final enabled = _idle && _movable && _overlay == null;
    final commands = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RobotControlButton(
          icon: Icons.volume_up_rounded,
          label: '音量',
          enabled: _ready && _idle && _video,
          compact: small,
          onTap: () => _openOverlay(_OverlayPanel.volume),
        ),
        const SizedBox(width: 8),
        RobotControlButton(
          icon: Icons.accessibility_new_outlined,
          label: '站立',
          compact: small,
          enabled: enabled,
          onTap: () => _action('stand', '站立'),
        ),
        if (!small) ...[const SizedBox(width: 8), _emergencyButton()],
        const SizedBox(width: 8),
        RobotControlButton(
          icon: Icons.sync_alt_outlined,
          label: _stay ? '原地' : '移动',
          enabled: enabled,
          compact: small,
          key: const ValueKey('movement-mode'),
          onTap: () =>
              _stay ? _action('move', '移动模式') : _action('stay', '原地模式'),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _iconChip(
                icon: Icons.arrow_back_ios_new_rounded,
                label: '退出控制',
                onTap: _leave,
                always: true,
              ),
              const SizedBox(width: 8),
              _iconChip(
                icon: Icons.lightbulb_outline,
                label: '上装灯光',
                active: _lights.isNotEmpty,
                onTap: () => _openOverlay(_OverlayPanel.lights),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  [
                    widget.device.name,
                    if (widget.robot.demo) '离线演示',
                  ].join(' · '),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white,
                    shadows: [Shadow(color: Colors.black, blurRadius: 5)],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              if (small) _emergencyButton() else commands,
            ],
          ),
          if (small && height >= 92)
            Align(
              alignment: Alignment.centerRight,
              child: FittedBox(fit: BoxFit.scaleDown, child: commands),
            ),
        ],
      ),
    );
  }

  Widget _emergencyButton() => RobotControlButton(
    key: const ValueKey('official-emergency'),
    icon: Icons.warning_amber_rounded,
    label: '急停',
    tone: RobotControlTone.danger,
    onTap: _emergency,
  );

  Widget _telemetryBadge() {
    final power = _status['power'] ?? widget.device.power;
    final temp = _status['temp'];
    final lines = [
      power is num ? '电量 ${power.toStringAsFixed(0)}%' : '电量 --',
      temp is num ? '温度 ${temp.toStringAsFixed(1)}℃' : '温度 --',
    ];
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black45,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Text(
            lines.join('\n'),
            style: const TextStyle(
              fontSize: 11,
              color: Colors.white,
              height: 1.3,
            ),
          ),
        ),
      ),
    );
  }

  Widget _joysticksArea() => LayoutBuilder(
    builder: (_, constraints) {
      final w = constraints.maxWidth;
      final h = constraints.maxHeight;
      // 小窗口优先保留触控圆盘及顶部状态，隐藏摇杆文字。
      final showLabel = h >= 136;
      final size = math.min(
        (w * (w >= h ? .16 : .27)).clamp(84.0, 180.0),
        h - (showLabel ? 80 : 46),
      );
      final enabled =
          _movable && _overlay == null && (_idle || _hands.isNotEmpty);
      return Align(
        alignment: Alignment.bottomCenter,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final side in [0, 1])
              IgnorePointer(
                ignoring: !enabled,
                child: Opacity(
                  opacity: enabled ? 1 : .45,
                  child: Joystick(
                    label: side == 0 ? '移动' : '转向',
                    size: size,
                    showLabel: showLabel,
                    value: _positions[side],
                    onChanged: (p, v, start) => _stickChange(side, p, v, start),
                    onEnd: (p, cancelled) => _stickEnd(side, p, cancelled),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  Widget _bottomBar(bool small) => RobotBottomBar(
    status: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!small) ...[
          Flexible(
            child: RobotStatusLabel(
              label: _status['dog'] == true && _ready ? '在线' : '未就绪',
              active: _status['dog'] == true && _ready,
            ),
          ),
          const SizedBox(width: 12),
        ],
        Flexible(
          child: RobotStatusLabel(
            active: _ready && _video,
            label: _lock != null
                ? '已锁定'
                : _ready && _video
                ? '控制中'
                : '等待连接',
            icon: small ? null : Icons.sports_esports_rounded,
          ),
        ),
      ],
    ),
    actions: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RobotControlButton(
          icon: Icons.tune_rounded,
          label: _hd ? '高清' : '自动',
          compact: small,
          enabled: _ready && _idle,
          onTap: () => _selectCamera(_hd ? 'auto' : 'hd'),
        ),
        const SizedBox(width: 10),
        Builder(
          builder: (ctx) => RobotControlButton(
            key: const ValueKey('official-ptt'),
            icon: _speaking ? Icons.mic_rounded : Icons.mic_off_rounded,
            label: _speaking ? '松开结束' : '按住说话',
            compact: small,
            tone: _speaking
                ? RobotControlTone.active
                : RobotControlTone.neutral,
            onTap: () {},
            enabled:
                _ready &&
                _video &&
                (_idle || _pointer != null && _motion == null),
            onPointerDown: (event) {
              if (event.buttons == kPrimaryButton) _hold(event.pointer, null);
            },
            onPointerMove: (event) {
              final size = ctx.size;
              if (_motion == null &&
                  event.pointer == _pointer &&
                  size != null &&
                  !(Offset.zero & size).contains(event.localPosition)) {
                unawaited(_release());
              }
            },
            onPointerUp: (event) {
              if (_motion == null && event.pointer == _pointer)
                unawaited(_release());
            },
          ),
        ),
        const SizedBox(width: 10),
        RobotControlButton(
          icon: Icons.logout_rounded,
          label: '结束',
          compact: small,
          tone: RobotControlTone.danger,
          onTap: _leave,
        ),
      ],
    ),
  );

  // 在当前路由内展示面板，保留顶部急停和返回入口。
  Widget _sheet(_OverlayPanel panel) {
    final (title, icon) = switch (panel) {
      _OverlayPanel.lights => ('上装灯光', Icons.lightbulb_outline),
      _OverlayPanel.volume => ('机器人音量', Icons.volume_up_rounded),
      _OverlayPanel.speech => ('文字喊话', Icons.campaign_outlined),
    };
    final enabled = _idle && _ready && _video;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => _openOverlay(null),
            child: const ColoredBox(color: Colors.black38),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Material(
              color: robotSheetBackground,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      key: ValueKey(panel),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RobotActionSheetHeader(
                            icon: icon,
                            title: title,
                            onClose: () => _openOverlay(null),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            child: IgnorePointer(
                              ignoring: !enabled,
                              child: Opacity(
                                opacity: enabled ? 1 : .52,
                                child: switch (panel) {
                                  _OverlayPanel.lights => _lightPanel(),
                                  _OverlayPanel.volume => _volumePanel(),
                                  _OverlayPanel.speech => _speechPanel(),
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_hint.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _banner(_hint),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _lightPanel() => LayoutBuilder(
    builder: (_, box) {
      final columns = box.maxWidth >= 760 ? 4 : 2;
      final width = (box.maxWidth - 8 * (columns - 1)) / columns;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (name, label, icon) in [
            ('near', '近光灯', Icons.light_mode_rounded),
            ('far', '远光灯', Icons.highlight_rounded),
            ('warn', '红蓝警灯', Icons.local_police_rounded),
          ])
            SizedBox(
              width: width,
              child: SheetActionCard(
                icon: icon,
                active: _lights.contains(name),
                label: '$label ${_lights.contains(name) ? '开' : '关'}',
                onTap: () => _action(
                  '$name${_lights.contains(name) ? 'Off' : 'On'}',
                  label,
                ),
              ),
            ),
          SizedBox(
            width: width,
            child: SheetActionCard(
              icon: Icons.autorenew_rounded,
              label: '警灯模式',
              onTap: () => _action('warnMode', '警灯模式'),
            ),
          ),
        ],
      );
    },
  );

  Widget _volumePanel() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const RobotSheetSectionLabel('设备增益 · 松手后发送，初始位置为示例值'),
      for (final mic in [true, false])
        RobotGainSlider(
          label: mic ? '麦克风' : '扬声器总音量',
          value: mic ? _micGain : _speakerGain,
          onChanged: (v) => _gain(mic, v),
          onChangeEnd: (v) => _action(
            mic ? 'micGain' : 'speakerGain',
            mic ? '麦克风增益' : '扬声器增益',
            v.toStringAsFixed(1),
          ),
        ),
    ],
  );

  Widget _speechPanel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _text,
        maxLength: 100,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          hintText: '输入喊话内容',
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: 6,
        runSpacing: 6,
        children: [
          TextButton(
            onPressed: () => _changePhrase(_text.text),
            child: const Text('存为快捷语'),
          ),
          TextButton(
            onPressed: () => _action('stopSpeak', '停止播报'),
            child: const Text('停止播报'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.send_rounded, size: 16),
            label: const Text('发送'),
            onPressed: () {
              final value = _text.text.trim();
              if (value.isEmpty || value.length > 100) {
                _message('请输入 1 到 100 个字符');
                return;
              }
              _action('speak', '文字喊话', value);
            },
          ),
        ],
      ),
      const RobotSheetSectionLabel('本次会话快捷语 · 点击播报'),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final phrase in _phrases)
            InputChip(
              label: Text(phrase, maxLines: 1, overflow: TextOverflow.ellipsis),
              onPressed: () => _action('speak', '文字喊话', phrase),
              onDeleted: () => _changePhrase(phrase, remove: true),
            ),
        ],
      ),
    ],
  );
}
