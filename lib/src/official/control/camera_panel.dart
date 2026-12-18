import 'package:flutter/material.dart';

import '../../robot.dart';
import 'control_workspace.dart';

/// 嵌入遥控页。切镜头通过页面的停车流程，写配置前再次请求停止。
class CameraPanel extends StatefulWidget {
  const CameraPanel({
    super.key,
    required this.robot,
    required this.cameras,
    required this.onSelect,
    required this.onError,
    this.enabled = true,
    this.onBusy,
  });
  final RobotSdk robot;
  final Map? cameras;
  final ValueChanged<String> onSelect;
  final ValueChanged<RobotException> onError;
  final bool enabled;
  final ValueChanged<bool>? onBusy;

  @override
  State<CameraPanel> createState() => _CameraPanelState();
}

class _CameraPanelState extends State<CameraPanel> {
  CameraSettings? _settings;
  bool _reading = false, _saving = false;
  String? _error, _message;
  List<String> _directions = [];
  int? _editing;

  bool get _canEdit => widget.enabled && !_reading && !_saving;
  Map get _live => widget.cameras ?? const {};
  String? get _current => _live['current'] as String?;
  String _title(String mode) {
    final direction = (_live['directions'] as Map?)?[mode] ?? mode;
    final label = CameraSettings.directions[direction];
    if (label != null) return '$label视';
    return switch (mode) {
      'hd' => '高清',
      'lowLatency' => '低延迟',
      'single' => '单摄',
      _ => '主画面',
    };
  }

  @override
  void initState() {
    super.initState();
    _request(widget.robot.cameraInfo);
  }

  @override
  void didUpdateWidget(covariant CameraPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.enabled &&
        widget.enabled &&
        _settings == null &&
        _error == null) {
      _request(widget.robot.cameraInfo);
    }
  }

  Future<void> _request(
    Future<CameraSettings?> Function() load, {
    String? success,
  }) async {
    if (_reading || _saving || !widget.enabled) return;
    setState(() {
      _reading = success == null;
      _saving = !_reading;
      _error = null;
      _message = null;
    });
    final onBusy = _saving ? widget.onBusy : null;
    try {
      if (_saving) {
        onBusy?.call(true);
        await widget.robot.stop();
        if (!mounted || !widget.enabled) return;
      }
      final next = await load();
      if (!mounted) return;
      _settings = next;
      _directions = [
        for (final lens in next?.cameras ?? const <CameraLens>[])
          lens.direction,
      ];
      _editing = null;
      _message = success;
    } catch (e) {
      if (!mounted) return;
      final error = e is RobotException
          ? e
          : const RobotException('无法确认镜头设置，请重新读取');
      _error = error.message;
      if (error.expired) widget.onError(error);
    } finally {
      if (mounted) {
        setState(() {
          _reading = false;
          _saving = false;
        });
        onBusy?.call(false);
      }
    }
  }

  void _assign(int number, String direction) {
    final index = number - 1;
    final occupied = _directions.indexOf(direction);
    setState(() {
      if (occupied >= 0) _directions[occupied] = _directions[index];
      _directions[index] = direction;
      _message = null;
    });
  }

  Widget _streamButtons() {
    final choices =
        (_live['choices'] as List?)?.whereType<String>().toList() ?? [];
    final pip = _live['pip'] == true;
    final canSelect = widget.enabled && !_saving;
    Widget select(String mode, String title) => ChoiceChip(
      key: ValueKey('camera-$mode'),
      label: Text(title),
      selected: mode == _current,
      selectedColor: ControlWorkspace.surfaceActive,
      onSelected: canSelect ? (_) => widget.onSelect(mode) : null,
    );
    return Wrap(
      spacing: 6,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (choices.length != 1 || _current == null) select('auto', '自动'),
        if (widget.robot.demo && choices.length > 1) select('hd', '高清优先'),
        for (final mode in choices) select(mode, _title(mode)),
        if (pip || _live['canPip'] == true)
          FilterChip(
            key: const Key('camera-pip'),
            selected: pip,
            avatar: const Icon(Icons.picture_in_picture_alt_outlined, size: 17),
            label: Text(
              !pip
                  ? '画中画'
                  : _live['inset'] == null
                  ? '小窗等待中'
                  : '${_title(_live['inset'])}小窗',
            ),
            onSelected: canSelect
                ? (v) => widget.onSelect(v ? 'pipOn' : 'pipOff')
                : null,
          ),
      ],
    );
  }

  Widget _lens(CameraSettings s, CameraLens lens) {
    final actual = lens.negotiated;
    final active = s.streaming(lens.direction);
    final isSide =
        s.sides != null &&
        (lens.direction == 'left' || lens.direction == 'right');
    return Container(
      key: ValueKey('lens-${lens.number}'),
      margin: const EdgeInsets.only(top: 7),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: ControlWorkspace.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ControlWorkspace.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '摄像头 ${lens.number}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              DropdownButton<String>(
                key: ValueKey('direction-${lens.number}'),
                value: _directions[lens.number - 1],
                isDense: true,
                items: [
                  for (final d in CameraSettings.directions.entries)
                    DropdownMenuItem(value: d.key, child: Text('${d.value}视')),
                ],
                onChanged: _canEdit
                    ? (v) {
                        if (v != null) _assign(lens.number, v);
                      }
                    : null,
              ),
              if (lens.mode == _current)
                const Text(
                  '主画面',
                  style: TextStyle(color: ControlWorkspace.accent),
                ),
              if (isSide)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('推流'),
                    Switch.adaptive(
                      key: ValueKey('stream-${lens.direction}'),
                      value: active,
                      onChanged: !_canEdit || lens.mode == _current || _dirty(s)
                          ? null
                          : (v) => _request(
                              () => widget.robot.cameraSides(
                                s,
                                left: lens.direction == 'left'
                                    ? v
                                    : s.sides!.left,
                                right: lens.direction == 'right'
                                    ? v
                                    : s.sides!.right,
                              ),
                              success: '侧摄推流设置已确认',
                            ),
                    ),
                  ],
                ),
            ],
          ),
          if (isSide && lens.mode == _current) _note('如需关闭此路，请先切换主画面。'),
          if (s.quality) ...[
            _note('目标  ${lens.target ?? "自动"}'),
            _note(
              !active
                  ? '该方向已停止推流'
                  : actual == null
                  ? widget.robot.demo
                        ? '演示不提供协商数据'
                        : '协商中，可稍后重新读取'
                  : '协商  ${actual.width} × ${actual.height} · ${actual.fps.toStringAsFixed(1)} 帧/秒 · ${actual.kbps} kbps',
            ),
            Wrap(
              spacing: 6,
              children: [
                TextButton(
                  key: ValueKey('edit-quality-${lens.number}'),
                  onPressed: !_canEdit || _dirty(s)
                      ? null
                      : () => setState(
                          () => _editing = _editing == lens.number
                              ? null
                              : lens.number,
                        ),
                  child: Text(_editing == lens.number ? '收起画质' : '设置画质'),
                ),
                if (s.focus && active && (lens.target?.kbps ?? 0) > 1600)
                  TextButton(
                    onPressed: !_canEdit || _dirty(s)
                        ? null
                        : () => _request(
                            () => widget.robot.cameraFocus(s, lens.number),
                            success: '本次控制优先分配码率给摄像头 ${lens.number}',
                          ),
                    child: const Text('码率优先'),
                  ),
              ],
            ),
            if (_editing == lens.number)
              _QualityEditor(
                key: ValueKey('quality-${lens.number}'),
                initial: lens.target,
                enabled: _canEdit && !_dirty(s),
                onSave: (target) => _request(
                  () => widget.robot.cameraQuality(s, lens.number, target),
                  success: '目标画质已确认，实际值以协商结果为准',
                ),
              ),
          ],
        ],
      ),
    );
  }

  bool _dirty(CameraSettings s) =>
      s.cameras.any((lens) => lens.direction != _directions[lens.number - 1]);
  Widget _note(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: ControlWorkspace.textMuted),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    final legacy =
        !widget.robot.demo &&
        _current == 'single' &&
        !_reading &&
        (s == null || !s.quality);
    final dirty = s != null && _dirty(s);
    return Material(
      color: ControlWorkspace.background,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: ControlWorkspace.accent,
            primary: ControlWorkspace.accent,
            surface: ControlWorkspace.surface,
            onSurface: ControlWorkspace.text,
          ),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _streamButtons(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _saving
                          ? '等待设备确认…'
                          : _reading
                          ? '读取镜头设置…'
                          : '镜头设置',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: '重新读取镜头设置',
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: _canEdit
                        ? () => _request(widget.robot.cameraInfo)
                        : null,
                  ),
                ],
              ),
              if (_reading || _saving)
                const LinearProgressIndicator(minHeight: 2),
              if (_error != null)
                Text(
                  _error!,
                  style: const TextStyle(color: ControlWorkspace.danger),
                ),
              if (_message != null) _note(_message!),
              if (s != null && s.cameras.isNotEmpty) ...[
                _note('更改配置可能导致画面中断，请保持设备静止。调整已占用方向会交换两个镜头。'),
                for (final lens in s.cameras) _lens(s, lens),
                if (dirty)
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(
                        key: const Key('apply-directions'),
                        onPressed: _canEdit
                            ? () => _request(
                                () => widget.robot.cameraLayout(s, _directions),
                                success: '设备已确认镜头方向',
                              )
                            : null,
                        child: const Text('保存方向'),
                      ),
                      TextButton(
                        onPressed: _canEdit
                            ? () => setState(
                                () => _directions = [
                                  for (final lens in s.cameras) lens.direction,
                                ],
                              )
                            : null,
                        child: const Text('撤销调整'),
                      ),
                    ],
                  ),
                if (s.focus &&
                    s.cameras.any((lens) => (lens.target?.kbps ?? 0) > 1600))
                  TextButton(
                    onPressed: _canEdit && !dirty
                        ? () => _request(
                            () => widget.robot.cameraFocus(s, 0),
                            success: '已取消码率优先',
                          )
                        : null,
                    child: const Text('取消码率优先'),
                  ),
              ],
              if (legacy) ...[
                _note('兼容旧单路摄像头。应用后可能断流，请保持设备静止。该模式无法回读协商值。'),
                _QualityEditor(
                  legacy: true,
                  enabled: _canEdit && !dirty,
                  onSave: (target) => _request(() async {
                    await widget.robot.cameraProfile(target!);
                    return s;
                  }, success: '已收到单路画质设置回执'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QualityEditor extends StatefulWidget {
  const _QualityEditor({
    super.key,
    this.initial,
    this.legacy = false,
    required this.enabled,
    required this.onSave,
  });
  final CameraQuality? initial;
  final bool legacy, enabled;
  final ValueChanged<CameraQuality?> onSave;
  @override
  State<_QualityEditor> createState() => _QualityEditorState();
}

class _QualityEditorState extends State<_QualityEditor> {
  late int resolution = widget.initial?.resolution ?? 720;
  late int fps = widget.initial?.fps ?? 30;
  late int kbps = widget.initial?.kbps ?? (widget.legacy ? 0 : 1200);

  Widget _picker(
    String key,
    int value,
    List<int> choices,
    String unit,
    ValueChanged<int> change,
  ) => DropdownButton<int>(
    key: ValueKey(key),
    value: value,
    onChanged: widget.enabled
        ? (v) {
            if (v != null) setState(() => change(v));
          }
        : null,
    items: [
      for (final n in choices)
        DropdownMenuItem(value: n, child: Text(n == 0 ? '自动码率' : '$n$unit')),
    ],
  );

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      _picker(
        'resolution',
        resolution,
        widget.legacy
            ? CameraQuality.singleResolutions
            : CameraQuality.resolutions,
        'p',
        (v) {
          resolution = v;
          if (widget.legacy && resolution == 1080) fps = 30;
        },
      ),
      _picker(
        'fps',
        fps,
        widget.legacy && resolution == 1080
            ? const [30]
            : CameraQuality.frameRates,
        ' 帧/秒',
        (v) => fps = v,
      ),
      _picker(
        'kbps',
        kbps,
        widget.legacy ? CameraQuality.singleBitrates : CameraQuality.bitrates,
        ' kbps',
        (v) => kbps = v,
      ),
      FilledButton(
        key: const Key('save-quality'),
        onPressed: widget.enabled
            ? () => widget.onSave(CameraQuality(resolution, fps, kbps))
            : null,
        child: Text(widget.legacy ? '应用单路画质' : '应用画质'),
      ),
      if (!widget.legacy)
        TextButton(
          onPressed: widget.enabled ? () => widget.onSave(null) : null,
          child: const Text('恢复自动'),
        ),
    ],
  );
}
