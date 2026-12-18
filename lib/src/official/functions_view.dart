import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../robot.dart';
import 'control/control_workspace.dart';
import 'monitor_wall.dart';
import 'patrol_dog_render.dart';
import 'provisioning.dart';

part 'device_settings.dart';

const _paper = Color(0xfff4f6f3);
const _ink = Color(0xff152d33);
const _muted = Color(0xff4f6666);
const _line = Color(0xffcadaD5);
const _accent = Color(0xff245c59);

/// Android 机器人列表。长按调整卡片顺序，按登录账号保存。
class FunctionsView extends StatefulWidget {
  const FunctionsView({
    super.key,
    required this.robot,
    required this.account,
    required this.onExit,
  });

  final RobotSdk robot;
  final String account;
  final VoidCallback onExit;

  @override
  State<FunctionsView> createState() => _FunctionsViewState();
}

class _FunctionsViewState extends State<FunctionsView>
    with WidgetsBindingObserver {
  late final Timer _timer;
  final _latest = ValueNotifier<List<RobotDevice>>([]);
  List<RobotDevice> get _devices => _latest.value;
  set _devices(List<RobotDevice> next) => _latest.value = next;

  MaterialPageRoute<void>? _page;
  List<String> _order = [];
  Map<String, String>? _aliases;
  late final Future<void> _initialAliases;
  DialogRoute<void>? _provisioning;
  String? _provisioningSn;
  Future<void> _orderWrite = Future.value();
  Future<void>? _refreshing;
  DialogRoute<bool>? _dialog;
  bool _failed = false, _watching = false, _searching = false;
  bool _busy = false, _hidden = false, _paused = false;
  int _visibilityEpoch = 0;
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadOrder());
    _initialAliases = _loadAliases();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
    final state = WidgetsBinding.instance.lifecycleState;
    _hidden = state != null && state != AppLifecycleState.resumed;
    _refresh();
  }

  @override
  void dispose() {
    _timer.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _latest.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final hidden = state != AppLifecycleState.resumed;
    if (_hidden == hidden) return;
    setState(() {
      _hidden = hidden;
      _visibilityEpoch++;
      // 恢复前台后，用本次刷新确认的设备列表重新挂载监看。
      if (_hidden && _watching && _page == null) _devices = [];
      if (_hidden && _searching) {
        _searching = false;
        _query = '';
      }
    });
    if (!_hidden) _refresh();
  }

  Future<void> _loadOrder() async {
    try {
      final raw = await widget.robot.readPreferences('order');
      if (raw == null || !mounted || _order.isNotEmpty) return;
      final values = jsonDecode(raw);
      if (values is List) {
        setState(() {
          _order = values.whereType<String>().toSet().toList();
          _devices = _ordered(_devices);
        });
      }
    } catch (_) {
      // 本地偏好不可用时，按服务返回的顺序展示。
    }
  }

  Future<void> _loadAliases() async {
    try {
      final aliases = await widget.robot.readDeviceAliases();
      if (!mounted || !_timer.isActive) return;
      setState(() {
        _aliases = aliases;
        _devices = _ordered(_devices);
      });
    } catch (_) {
      // 读取失败时展示原名，保存前重新读取以免覆盖其他设备的别名。
    }
  }

  Future<void> _saveAlias(String sn, String value) async {
    await _initialAliases;
    if (!mounted || !_timer.isActive) return;
    final previous = _aliases ?? await widget.robot.readDeviceAliases();
    if (!mounted || !_timer.isActive) return;
    if (!_devices.any((d) => d.sn == sn)) {
      throw const RobotException('设备已不在当前账号列表');
    }
    final next = Map.of(previous);
    final alias = value.trim();
    if (alias.isEmpty) {
      next.remove(sn);
    } else {
      next[sn] = alias;
    }
    await widget.robot.writeDeviceAliases(next);
    if (!mounted || !_timer.isActive) return;
    setState(() {
      _aliases = next;
      _devices = _ordered(_devices);
    });
  }

  List<RobotDevice> _ordered(List<RobotDevice> devices) {
    final bySn = {
      for (final item in devices)
        item.sn: item.withAlias(_aliases?[item.sn] ?? ''),
    };
    return [
      for (final sn in _order)
        if (bySn.remove(sn) case final device?) device,
      ...bySn.values,
    ];
  }

  Future<void> _provision(BuildContext pageContext, RobotDevice device) async {
    if (_provisioning != null || _hidden || _busy) return;
    _provisioningSn = device.sn;
    try {
      await showProvisioning(
        pageContext,
        widget.robot,
        device,
        onRoute: (route) => _provisioning = route,
      );
    } finally {
      _provisioning = null;
      _provisioningSn = null;
    }
  }

  void _dismissProvisioning() {
    final route = _provisioning;
    if (route != null && route.isActive) route.navigator?.removeRoute(route);
  }

  void _refresh() {
    if (_refreshing != null || _busy || _hidden) return;
    setState(() {
      _refreshing = _loadDevices(_visibilityEpoch);
    });
  }

  Future<void> _loadDevices(int epoch) async {
    try {
      final next = await widget.robot.devices();
      if (!mounted || _busy || epoch != _visibilityEpoch) return;
      if (_provisioning != null &&
          !next.any(
            (d) =>
                d.sn == _provisioningSn &&
                d.enabled &&
                d.supportsControl &&
                d.capabilities['ble'] == true,
          )) {
        _dismissProvisioning();
      }
      setState(() {
        _devices = _ordered(next);
        if (_devices.isEmpty) _watching = false;
        _failed = false;
      });
    } catch (error) {
      if (!mounted || _busy) return;
      if (error is RobotException && error.expired) {
        await _leave(expired: true);
      } else {
        // 失效时卸载监看，禁止沿用旧的在线状态进入控制。
        _dismissProvisioning();
        setState(() {
          _devices = [];
          _watching = false;
          _failed = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _refreshing = null);
        if (epoch != _visibilityEpoch) _refresh();
      }
    }
  }

  void _reorder(List<RobotDevice> visible, int from, int to) {
    if (from == to || _busy) return;
    // 搜索结果中的排序只交换可见项。用最新对象，避免覆盖刚刷新的状态。
    final bySn = {for (final d in _devices) d.sn: d};
    final ids = visible.map((d) => d.sn).toList();
    if (!ids.every(bySn.containsKey)) return;
    ids.insert(to, ids.removeAt(from));
    final slots = ids.toSet();
    var i = 0;
    setState(() {
      _devices = [
        for (final d in _devices)
          if (slots.contains(d.sn)) bySn[ids[i++]]! else d,
      ];
      _order = _devices.map((d) => d.sn).toList();
    });
    final saved = jsonEncode(_order);
    _orderWrite = _orderWrite.then((_) async {
      if (!mounted || !_timer.isActive) return;
      try {
        await widget.robot.writePreferences('order', saved);
      } catch (_) {
        if (mounted && _timer.isActive) _notify('本机未能保存排序');
      }
    });
  }

  Future<void> _leave({required bool expired}) async {
    if (!_timer.isActive) return;
    _timer.cancel();
    _dismissProvisioning();
    setState(() {
      _busy = true;
      _devices = [];
    });
    final dialog = _dialog;
    if (dialog != null && dialog.isActive)
      dialog.navigator?.removeRoute(dialog);
    final page = _page;
    if (page != null && page.isActive) page.navigator?.removeRoute(page);
    String? notice = expired ? '登录已过期，请重新登录' : null;
    try {
      await widget.robot.logout();
    } catch (_) {
      notice ??= '本机已退出，未能确认服务器注销结果';
    }
    if (!mounted) return;
    if (notice != null) _notify(notice);
    widget.onExit();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _showDialog({
    required IconData icon,
    required String title,
    required Widget content,
    required String action,
    bool danger = false,
  }) async {
    if (_busy || _hidden || _dialog != null) return false;
    FocusManager.instance.primaryFocus?.unfocus();
    final epoch = _visibilityEpoch;
    final dialog = DialogRoute<bool>(
      context: context,
      builder: (context) => Theme(
        data: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: _accent,
            primary: _accent,
            surface: ControlWorkspace.surface,
            onSurface: _ink,
          ),
        ),
        child: AlertDialog(
          scrollable: true,
          backgroundColor: ControlWorkspace.surface,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 12,
          ),
          constraints: const BoxConstraints(maxWidth: 480),
          title: Row(
            children: [
              Icon(icon, color: _accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.pop(context, false),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          content: SizedBox(width: 420, child: content),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: danger ? ControlWorkspace.danger : _accent,
              ),
              child: Text(action),
            ),
          ],
        ),
      ),
    );
    _dialog = dialog;
    final accepted = await Navigator.of(context).push(dialog);
    // 用户确认期间，刷新可能撤销权限或更新设备状态。
    if (accepted == true) await _refreshing;
    _dialog = null;
    return mounted &&
        accepted == true &&
        !_busy &&
        !_hidden &&
        epoch == _visibilityEpoch;
  }

  Future<void> _openPage(WidgetBuilder builder) async {
    if (_busy || _hidden || _dialog != null || _page != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final route = MaterialPageRoute<void>(builder: builder);
    setState(() => _page = route);
    try {
      await Navigator.of(context).push(route);
    } finally {
      if (mounted) setState(() => _page = null);
    }
  }

  void _openSettings() {
    _openPage(
      (context) => _AppSettingsPage(
        account: widget.account,
        robot: widget.robot,
        onLogout: () => _confirm(),
      ),
    );
  }

  void _bind() {
    _openPage((context) => _DeviceSettingsPage(owner: this, binding: true));
  }

  Future<void> _reloadAfterWrite() async {
    await _refreshing;
    if (!mounted || !_timer.isActive) return;
    _refresh();
    await _refreshing;
  }

  void _showDeviceDialog(RobotDevice device) {
    _openPage(
      (context) => ValueListenableBuilder<List<RobotDevice>>(
        valueListenable: _latest,
        builder: (context, items, _) => _DeviceSettingsPage(
          owner: this,
          device: items.where((item) => item.sn == device.sn).firstOrNull,
        ),
      ),
    );
  }

  Future<void> _confirm({RobotDevice? device}) async {
    if (device != null && !device.supportsControl) {
      _notify('此设备仅支持查看和监看');
      return;
    }
    if (device != null && !_online(device)) return;
    final confirmed = await _showDialog(
      icon: device == null ? Icons.logout_rounded : Icons.gamepad_outlined,
      title: device == null ? '退出登录？' : '进入设备控制？',
      content: Text(
        device == null
            ? '退出后将关闭全部视频。'
            : '${_deviceName(device)}\nSN  ${device.sn}\n\n进入控制会暂停监看，并可能接管其他终端的控制权。',
      ),
      action: device == null ? '确认退出' : '进入控制',
      danger: device == null,
    );
    if (!mounted || !confirmed) return;
    final current = device == null
        ? null
        : _devices
              .where(
                (d) => d.sn == device.sn && d.supportsControl && _online(d),
              )
              .firstOrNull;
    if (device != null && current == null) {
      _notify('设备当前不可用');
      return;
    }
    final epoch = _visibilityEpoch;
    setState(() => _busy = true);
    try {
      // 等待监看控件卸载，再由 SDK 确认释放，最后打开独占控制页。
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await widget.robot.stopMonitors();
      if (!mounted) return;
      if (current == null) {
        await _leave(expired: false);
      } else if (!_hidden && epoch == _visibilityEpoch) {
        await Navigator.of(context).pushNamed('/control', arguments: current);
      }
    } catch (error) {
      if (!mounted) return;
      if (error is RobotException && error.expired) {
        await _leave(expired: true);
      } else {
        _notify('切换会话失败，请重试');
      }
    } finally {
      if (mounted && _timer.isActive) {
        setState(() {
          _busy = false;
          if (_watching) _devices = [];
        });
        _refresh();
      }
    }
  }

  void _watch(bool value) {
    if (_busy || _hidden || _dialog != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _watching = value;
      _paused = false;
      _searching = false;
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final results = _devices
        .where(
          (device) => [
            device.alias,
            device.name,
            device.sn,
            device.remark,
          ].any((value) => value.toLowerCase().contains(_query)),
        )
        .toList();
    final wall =
        _watching &&
        !_busy &&
        !_hidden &&
        !_failed &&
        _page == null &&
        _devices.isNotEmpty;
    return PopScope<void>(
      canPop: !_busy && !_watching && !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _watch(false);
      },
      child: Scaffold(
        backgroundColor: _paper,
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: wall
              ? MonitorWall(
                  robot: widget.robot,
                  devices: _devices,
                  initiallyPaused: _paused,
                  onPaused: (value) => _paused = value,
                  onOpen: (d) => _confirm(device: d),
                  onBack: () => _watch(false),
                  onInfo: _showDeviceDialog,
                  onRefresh: _refresh,
                )
              : _busy || _hidden
              ? const Center(child: CircularProgressIndicator(color: _accent))
              : Column(
                  children: [
                    _Header(
                      onSettingsTap: _openSettings,
                      onBind: widget.robot.deviceAdmin ? _bind : null,
                      onRefresh: _refreshing == null ? _refresh : null,
                      onSearch: () => setState(() {
                        _searching = !_searching;
                        _query = '';
                      }),
                      searching: _searching,
                      onWatch: _devices.isEmpty ? null : () => _watch(true),
                    ),
                    if (_searching)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: TextField(
                          key: const Key('device-search'),
                          autofocus: true,
                          style: const TextStyle(color: _ink),
                          cursorColor: _accent,
                          onTapOutside: (_) =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                          onChanged: (text) => setState(
                            () => _query = text.trim().toLowerCase(),
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: Colors.white,
                            hintText: '搜索别名、名称、备注或 SN',
                            hintStyle: const TextStyle(color: _muted),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _line),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _accent),
                            ),
                          ),
                        ),
                      ),
                    Expanded(child: _body(results)),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _body(List<RobotDevice> results) {
    if (results.isEmpty) {
      if (_devices.isEmpty && !_failed && _refreshing != null) {
        return const Center(child: CircularProgressIndicator(color: _accent));
      }
      return Center(
        child: Text(
          _failed
              ? '加载失败，请刷新或重新登录'
              : _devices.isEmpty
              ? '当前账号没有设备'
              : '没有匹配的设备',
          style: const TextStyle(color: _muted),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final portrait =
            constraints.maxWidth < 580 ||
            (scale > 1.45 && constraints.maxWidth < 840);
        final width = portrait
            ? constraints.maxWidth - 40
            : (constraints.maxWidth * .36).clamp(260.0, 364.0).toDouble();

        return ReorderableListView.builder(
          key: ValueKey(_query),
          padding: const EdgeInsets.all(20),
          scrollDirection: portrait ? Axis.vertical : Axis.horizontal,
          buildDefaultDragHandles: false,
          onReorderItem: (from, to) => _reorder(results, from, to),
          itemCount: results.length,
          itemBuilder: (context, index) {
            final device = results[index];
            final remark = device.remark.trim();
            return Padding(
              key: ValueKey(device.sn),
              padding: EdgeInsets.only(
                right: portrait ? 0 : 16,
                bottom: portrait ? 12 : 0,
              ),
              child: ReorderableDelayedDragStartListener(
                index: index,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    height: portrait
                        ? (155.0 + (scale - 1).clamp(0, 2) * 68)
                        : (constraints.maxHeight - 40)
                              .clamp(1.0, 354.0)
                              .toDouble(),
                    child: _DeviceCard(
                      device: device,
                      displayName: _deviceName(device),
                      remark: remark.isEmpty ? null : remark,
                      modelLabel: device.model,
                      onTap: _online(device) && device.supportsControl
                          ? () => _confirm(device: device)
                          : null,
                      onSettingTap: () => _showDeviceDialog(device),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

bool _online(RobotDevice device) => device.enabled && device.online;
String _deviceName(RobotDevice device) => device.displayName;

class _Header extends StatelessWidget {
  const _Header({
    required this.onSettingsTap,
    required this.onBind,
    required this.searching,
    required this.onSearch,
    required this.onRefresh,
    required this.onWatch,
  });
  final VoidCallback onSettingsTap, onSearch;
  final VoidCallback? onBind;
  final VoidCallback? onRefresh, onWatch;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 650;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xffeaf0ec),
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 24,
          vertical: 6,
        ),
        child: Row(
          children: [
            if (!compact) ...[
              const Icon(Icons.pets_outlined, color: _accent, size: 22),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '机器人列表',
                  style: TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w700,
                    fontSize: compact ? 18 : 22,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: searching ? '关闭搜索' : '搜索设备',
              color: _accent,
              onPressed: onSearch,
              icon: Icon(
                searching ? Icons.close_rounded : Icons.search_rounded,
              ),
            ),
            IconButton(
              tooltip: '刷新设备',
              color: _accent,
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
            ),
            if (compact) ...[
              IconButton(
                tooltip: '绑定设备',
                color: _accent,
                onPressed: onBind,
                icon: const Icon(Icons.add_circle_outline),
              ),
              IconButton(
                tooltip: '监看',
                color: _accent,
                onPressed: onWatch,
                icon: const Icon(Icons.grid_view_rounded),
              ),
              IconButton(
                tooltip: '设置',
                icon: const Icon(Icons.settings_outlined),
                color: _accent,
                onPressed: onSettingsTap,
              ),
            ] else ...[
              TextButton.icon(
                onPressed: onBind,
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('绑定设备'),
                style: TextButton.styleFrom(foregroundColor: _accent),
              ),
              TextButton.icon(
                onPressed: onWatch,
                icon: const Icon(Icons.grid_view_rounded),
                label: const Text('监看'),
                style: TextButton.styleFrom(foregroundColor: _accent),
              ),
              TextButton.icon(
                onPressed: onSettingsTap,
                style: TextButton.styleFrom(foregroundColor: _accent),
                icon: const Icon(Icons.settings_outlined),
                label: const Text('设置'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device,
    required this.displayName,
    required this.remark,
    required this.modelLabel,
    required this.onTap,
    required this.onSettingTap,
  });
  final RobotDevice device;
  final String displayName;
  final String? remark;
  final String modelLabel;
  final VoidCallback? onTap;
  final VoidCallback onSettingTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: _line),
      ),
      clipBehavior: Clip.antiAlias,
      color: Colors.white,
      child: InkWell(
        key: ValueKey('control-${device.sn}'),
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, box) {
            final details = Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(child: _Presence(device: device)),
                      IconButton(
                        key: ValueKey('info-${device.sn}'),
                        tooltip: '设备管理',
                        onPressed: onSettingTap,
                        icon: const Icon(Icons.tune_rounded),
                        color: _accent,
                      ),
                    ],
                  ),
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$modelLabel  ·  ${device.sn}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                  if (remark != null && remark!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      remark!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 13),
                    ),
                  ],
                ],
              ),
            );
            if (box.maxHeight < 252 ||
                box.maxHeight <
                    MediaQuery.textScalerOf(context).scale(100) + 126) {
              return Row(
                children: [
                  SizedBox(
                    width: box.maxWidth * .36,
                    height: double.infinity,
                    child: const PatrolDogRender(),
                  ),
                  Expanded(child: SingleChildScrollView(child: details)),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Expanded(child: PatrolDogRender()),
                details,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Presence extends StatelessWidget {
  const _Presence({required this.device});
  final RobotDevice device;

  @override
  Widget build(BuildContext context) {
    final (label, color) = !device.enabled
        ? ('已停用', const Color(0xff806030))
        : device.online
        ? ('在线', _accent)
        : ('离线', _muted);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 7, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: TextStyle(color: color, fontSize: 13)),
          ),
        ),
      ],
    );
  }
}
