import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../robot.dart';
import 'app_background.dart';
import 'monitor_wall.dart';

/// Android 机器人列表。长按卡片调整本次登录期间的顺序。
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
  List<RobotDevice> _devices = [];
  List<String> _order = [];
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
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
    final state = WidgetsBinding.instance.lifecycleState;
    _hidden = state != null && state != AppLifecycleState.resumed;
    _refresh();
  }

  @override
  void dispose() {
    _timer.cancel();
    WidgetsBinding.instance.removeObserver(this);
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
      if (_hidden && _watching) _devices = [];
      if (_hidden && _searching) {
        _searching = false;
        _query = '';
      }
    });
    if (!_hidden) _refresh();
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
      final bySn = {for (final item in next) item.sn: item};
      setState(() {
        _devices = [
          for (final sn in _order)
            if (bySn.remove(sn) case final device?) device,
          ...bySn.values,
        ];
        if (_devices.isEmpty) _watching = false;
        _failed = false;
      });
    } catch (error) {
      if (!mounted || _busy) return;
      if (error is RobotException && error.expired) {
        await _leave(expired: true);
      } else {
        // 失效时卸载监看，禁止沿用旧的在线状态进入控制。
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
  }

  Future<void> _leave({required bool expired}) async {
    _timer.cancel();
    setState(() {
      _busy = true;
      _devices = [];
    });
    final dialog = _dialog;
    if (dialog != null && dialog.isActive)
      dialog.navigator?.removeRoute(dialog);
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
    String? action,
    bool danger = false,
  }) async {
    if (_busy || _hidden || _dialog != null) return false;
    FocusManager.instance.primaryFocus?.unfocus();
    final epoch = _visibilityEpoch;
    final dialog = DialogRoute<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        backgroundColor: const Color(0xff0d1218),
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        constraints: const BoxConstraints(maxWidth: 430),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0x2effffff)),
        ),
        title: Row(
          children: [
            Icon(icon, color: const Color(0xff3b82f6), size: 21),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        content: content,
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(action == null ? '关闭' : '取消'),
          ),
          if (action != null)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: danger
                  ? FilledButton.styleFrom(
                      backgroundColor: const Color(0xffc73741),
                      foregroundColor: Colors.white,
                    )
                  : null,
              child: Text(action),
            ),
        ],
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

  Future<void> _showAccountDialog() async {
    final logout = await _showDialog(
      icon: Icons.account_circle_outlined,
      title: '擎云远控账号',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.account.isEmpty ? '已登录' : widget.account,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            widget.robot.demo ? '离线演示账号' : '当前登录的擎云远控账号',
            style: const TextStyle(fontSize: 13, color: Colors.white54),
          ),
        ],
      ),
      action: '退出登录',
      danger: true,
    );
    if (mounted && logout) await _confirm();
  }

  void _showDeviceDialog(RobotDevice device) {
    _showDialog(
      icon: Icons.info_outline_rounded,
      title: '设备信息',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in {
            '设备名称': _deviceName(device),
            '设备型号': 'D1',
            'SN 码': device.sn,
            '备注': device.remark.trim().isEmpty ? '暂无' : device.remark,
            '设备状态': _status(device),
            '机身连接': _online(device) && device.dog ? '已连接' : '未连接',
            if (device.power != null) '电量': '${device.power!.round()}%',
          }.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 80,
                    child: Text(
                      entry.key,
                      style: const TextStyle(color: Colors.white54),
                    ),
                  ),
                  Expanded(child: Text(entry.value)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirm({RobotDevice? device}) async {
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
        : _devices.where((d) => d.sn == device.sn && _online(d)).firstOrNull;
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
            device.name,
            device.sn,
            device.remark,
          ].any((value) => value.toLowerCase().contains(_query)),
        )
        .toList();
    final wall =
        _watching && !_busy && !_hidden && !_failed && _devices.isNotEmpty;
    return PopScope<void>(
      canPop: !_busy && !_watching && !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _watch(false);
      },
      child: Scaffold(
        backgroundColor: const Color(0xff080b0f),
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: Stack(
            children: [
              const Positioned.fill(child: AppBackground()),
              if (wall)
                Positioned.fill(
                  child: MonitorWall(
                    robot: widget.robot,
                    devices: _devices,
                    initiallyPaused: _paused,
                    onPaused: (value) => _paused = value,
                    onOpen: (d) => _confirm(device: d),
                    onBack: () => _watch(false),
                  ),
                )
              else if (_busy || _hidden)
                const Center(child: CircularProgressIndicator())
              else
                Column(
                  children: [
                    _Header(
                      account: widget.robot.demo ? '离线演示' : widget.account,
                      onAccountTap: _showAccountDialog,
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
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: TextField(
                          key: const Key('device-search'),
                          autofocus: true,
                          onTapOutside: (_) =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                          onChanged: (text) => setState(
                            () => _query = text.trim().toLowerCase(),
                          ),
                          decoration: const InputDecoration(
                            isDense: true,
                            hintText: '搜索名称、备注或 SN',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    Expanded(child: _body(results)),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(List<RobotDevice> results) {
    if (results.isEmpty) {
      if (_devices.isEmpty && !_failed && _refreshing != null) {
        return const Center(child: CircularProgressIndicator());
      }
      return Center(
        child: Text(
          _failed
              ? '加载失败，请刷新或重新登录'
              : _devices.isEmpty
              ? '当前账号没有设备'
              : '没有匹配的设备',
          style: const TextStyle(color: Colors.white60),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final portrait = box.maxWidth < box.maxHeight;
        final width = portrait
            ? (box.maxWidth * .68).clamp(196.0, 300.0)
            : (box.maxWidth * 152 / 668).clamp(162.0, 300.0);
        final gap = (box.maxWidth * 14 / 668).clamp(12.0, 22.0);
        final margin = (box.maxWidth * 30 / 668).clamp(18.0, 42.0);
        final vertical = math.max(
          (box.maxHeight - width * 2.1) / 2,
          (box.maxHeight * .067).clamp(3.0, 30.0),
        );
        return ReorderableListView.builder(
          key: ValueKey(_query),
          padding: EdgeInsets.symmetric(horizontal: margin, vertical: vertical),
          scrollDirection: Axis.horizontal,
          buildDefaultDragHandles: false,
          onReorderItem: (from, to) => _reorder(results, from, to),
          proxyDecorator: (child, index, animation) {
            return AnimatedBuilder(
              animation: animation,
              child: child,
              builder: (context, child) {
                final lift = Curves.easeOut.transform(animation.value);
                return Transform.scale(
                  scale: 1 + (0.035 * lift),
                  child: Material(
                    color: Colors.transparent,
                    elevation: 10 * lift,
                    shadowColor: Colors.black54,
                    borderRadius: BorderRadius.circular(10),
                    child: child,
                  ),
                );
              },
            );
          },
          itemCount: results.length,
          itemBuilder: (context, index) {
            final device = results[index];
            return Padding(
              key: ValueKey(device.sn),
              padding: EdgeInsets.only(
                right: index == results.length - 1 ? 0 : gap,
              ),
              child: ReorderableDelayedDragStartListener(
                index: index,
                child: _DeviceCard(
                  device: device,
                  width: width,
                  onTap: _online(device)
                      ? () => _confirm(device: device)
                      : null,
                  onSettingTap: () => _showDeviceDialog(device),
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
String _status(RobotDevice device) => !device.enabled
    ? '已停用'
    : device.online
    ? '在线'
    : '离线';
String _deviceName(RobotDevice device) =>
    device.name.trim().isEmpty ? '未命名' : device.name.trim();

class _Header extends StatelessWidget {
  const _Header({
    required this.account,
    required this.searching,
    required this.onAccountTap,
    required this.onSearch,
    required this.onRefresh,
    required this.onWatch,
  });

  final String account;
  final bool searching;
  final VoidCallback onAccountTap, onSearch;
  final VoidCallback? onRefresh, onWatch;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 550;
        final tablet = box.maxWidth >= 960;
        final padding = wide ? 18.0 : 6.0;
        final right = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: searching ? '关闭搜索' : '搜索设备',
              onPressed: onSearch,
              icon: Icon(
                searching ? Icons.close_rounded : Icons.search_rounded,
              ),
            ),
            IconButton(
              tooltip: '刷新设备',
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
            if (wide)
              Tooltip(
                message: '擎云远控账号',
                child: TextButton.icon(
                  onPressed: onAccountTap,
                  icon: const Icon(
                    Icons.account_circle,
                    color: Colors.white70,
                    size: 18,
                  ),
                  label: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: tablet ? 140 : 72),
                    child: Text(
                      account.isEmpty ? '已登录' : account,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: tablet ? 15 : 12,
                      ),
                    ),
                  ),
                ),
              )
            else
              IconButton(
                tooltip: '擎云远控账号',
                onPressed: onAccountTap,
                icon: const Icon(Icons.account_circle),
              ),
          ],
        );
        final title = FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '机器人列表',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: tablet ? 19 : 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
        return SizedBox(
          width: double.infinity,
          height: tablet ? 62 : 50,
          child: IconButtonTheme(
            data: IconButtonThemeData(
              style: IconButton.styleFrom(
                visualDensity: wide
                    ? VisualDensity.standard
                    : VisualDensity.compact,
                iconSize: tablet ? 23 : 20,
                foregroundColor: Colors.white70,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (wide) title,
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: padding),
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: onWatch,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 9),
                          foregroundColor: const Color(0xffeaf3ff),
                          backgroundColor: const Color(0xff1d314c),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.grid_view_rounded, size: 17),
                        label: const Text('监看', style: TextStyle(fontSize: 13)),
                      ),
                      if (wide)
                        const Spacer()
                      else
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: title,
                          ),
                        ),
                      right,
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device,
    required this.width,
    required this.onTap,
    required this.onSettingTap,
  });

  final RobotDevice device;
  final double width;
  final VoidCallback? onTap;
  final VoidCallback onSettingTap;

  @override
  Widget build(BuildContext context) {
    final online = _online(device);
    final statusColor = online ? const Color(0xff00f579) : Colors.grey;
    final cardBorderColor = online
        ? const Color(0xff00d86a).withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.12);
    final cardBackground = online
        ? const Color(0xff0b2d1d).withValues(alpha: 0.94)
        : const Color(0xff18211f).withValues(alpha: 0.94);
    final scale = (width / 168).clamp(1.0, 1.48);
    final radius = BorderRadius.circular(10 * scale);
    final remark = device.remark.trim();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('control-${device.sn}'),
        borderRadius: radius,
        onTap: onTap,
        child: Ink(
          width: width,
          decoration: BoxDecoration(
            color: cardBackground,
            borderRadius: radius,
            border: Border.all(color: cardBorderColor, width: online ? 1.2 : 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final compact = box.maxHeight < 184;
              final inset = compact ? 4.0 : 10.0 * scale;
              // 小屏或大字体时优先保留状态、名称和详情入口。
              final font = MediaQuery.textScalerOf(context).scale(17 * scale);
              final showSerial = box.maxHeight >= 78 + font * 2;
              final showRemark = box.maxHeight >= 86 + font * 3;
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  12 * scale,
                  inset,
                  8 * scale,
                  inset,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: statusColor.withValues(alpha: 0.32),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.circle,
                                    color: statusColor,
                                    size: 6 * scale,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _status(device),
                                    style: TextStyle(
                                      color: statusColor,
                                      fontSize: 11 * scale,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          key: ValueKey('info-${device.sn}'),
                          tooltip: '设备信息',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          icon: Icon(Icons.more_horiz, size: 20 * scale),
                          color: Colors.white.withValues(alpha: 0.72),
                          onPressed: onSettingTap,
                        ),
                      ],
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                _deviceName(device),
                                maxLines: compact ? 1 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17 * scale,
                                  height: 1.12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (showRemark && remark.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(
                                remark,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.58),
                                  fontSize: 11 * scale,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (showSerial) ...[
                      Container(
                        height: 1,
                        margin: const EdgeInsets.only(right: 4, bottom: 8),
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.12),
                                ),
                              ),
                              child: Text(
                                'D1',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  fontSize: 10 * scale,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                device.sn,
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.5),
                                  fontSize: 10 * scale,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
