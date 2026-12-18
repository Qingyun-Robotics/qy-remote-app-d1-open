import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../robot.dart';

enum _MonitorLayout {
  single(1, 1),
  four(2, 2),
  nine(3, 3),
  twelve(4, 3);

  const _MonitorLayout(this.columns, this.rows);
  final int columns;
  final int rows;
  int get capacity => columns * rows;

  static _MonitorLayout forFleet(int devices) {
    if (devices <= 4) return four;
    if (devices <= 9) return nine;
    return twelve;
  }
}

/// 只读监看。点击画面后，由上级页面确认并处理进入控制的流程。
class MonitorWall extends StatefulWidget {
  const MonitorWall({
    super.key,
    required this.robot,
    required this.devices,
    required this.onOpen,
    required this.onBack,
    this.initiallyPaused = false,
    this.onPaused,
  });

  final RobotSdk robot;
  final List<RobotDevice> devices;
  final ValueChanged<RobotDevice> onOpen;
  final VoidCallback onBack;
  final bool initiallyPaused;
  final ValueChanged<bool>? onPaused;

  @override
  State<MonitorWall> createState() => _MonitorWallState();
}

class _MonitorWallState extends State<MonitorWall> {
  final _pages = PageController(keepPage: false);
  int _page = 0;
  late bool _paused = widget.initiallyPaused;
  bool _switching = false;
  _MonitorLayout? _chosenLayout;

  _MonitorLayout get _layout =>
      _chosenLayout ?? _MonitorLayout.forFleet(widget.devices.length);
  int get _capacity => _layout.capacity;
  int get _pageCount => math.max(1, (widget.devices.length / _capacity).ceil());

  // 单台设备离线时，只释放该设备的画面，其余设备保持订阅。
  List<String> _sources(List<RobotDevice> devices) =>
      devices.skip(_page * _capacity).take(_capacity).map((d) => d.sn).toList();

  @override
  void didUpdateWidget(covariant MonitorWall oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldLayout =
        _chosenLayout ?? _MonitorLayout.forFleet(oldWidget.devices.length);
    if (oldLayout != _layout || _page >= _pageCount) {
      _repage(oldLayout.capacity);
    } else if (!listEquals(
      _sources(oldWidget.devices),
      _sources(widget.devices),
    )) {
      _switching = true;
    }
  }

  void _repage(int oldCapacity) {
    _page = math.min(_page * oldCapacity ~/ _capacity, _pageCount - 1);
    _switching = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pages.hasClients) _pages.jumpToPage(_page);
    });
  }

  void _selectLayout(_MonitorLayout layout) {
    final previous = _layout;
    setState(() {
      _chosenLayout = layout;
      if (previous != layout) _repage(previous.capacity);
    });
  }

  void _changePage(int page) => _pages.animateToPage(
    page,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 先让上一屏的平台视图卸载，再为新屏创建视图。预构建的相邻页只画占位卡片。
    if (_switching) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _switching) setState(() => _switching = false);
      });
    }
    return Material(
      color: const Color(0xff090e15),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final portrait = constraints.maxWidth < constraints.maxHeight;
          final compact = constraints.maxWidth < 720;
          final margin = compact ? 6.0 : 14.0;
          return Column(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: margin),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '返回设备列表',
                      color: Colors.white,
                      onPressed: widget.onBack,
                      icon: const Icon(Icons.arrow_back),
                    ),
                    const Expanded(
                      child: Text(
                        '多路监看',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    if (widget.devices.isNotEmpty && compact) ..._pager(),
                  ],
                ),
              ),
              if (widget.devices.isEmpty)
                const Expanded(
                  child: Center(
                    child: Text(
                      '当前账号没有设备',
                      style: TextStyle(color: Colors.white60),
                    ),
                  ),
                )
              else ...[
                Expanded(
                  child: PageView.builder(
                    key: const Key('monitor-pages'),
                    controller: _pages,
                    scrollDirection: Axis.vertical,
                    itemCount: _pageCount,
                    onPageChanged: (value) {
                      if (value == _page) return;
                      setState(() {
                        _page = value;
                        _switching = true;
                      });
                    },
                    itemBuilder: (context, page) => Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: margin,
                        vertical: 4,
                      ),
                      child: _grid(page, portrait, compact ? 4 : 8),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: margin),
                  child: _toolbar(portrait, compact, constraints.maxWidth),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _grid(int page, bool portrait, double gap) => LayoutBuilder(
    builder: (context, constraints) {
      final rows = portrait ? _layout.columns : _layout.rows;
      final columns = portrait ? _layout.rows : _layout.columns;
      final tileHeight = (constraints.maxHeight - gap * (rows - 1)) / rows;
      return GridView.builder(
        primary: false,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: gap,
          mainAxisSpacing: gap,
          mainAxisExtent: math.max(1, tileHeight),
        ),
        itemCount: _capacity,
        itemBuilder: (context, offset) {
          final index = page * _capacity + offset;
          if (index >= widget.devices.length) return const _EmptyTile();
          final device = widget.devices[index];
          final available = device.enabled && device.online;
          return _MonitorTile(
            key: ValueKey('monitor-${device.sn}'),
            device: device,
            paused: _paused,
            video: page == _page && !_switching && !_paused && available
                ? RobotVideo(robot: widget.robot, sn: device.sn, control: false)
                : null,
            onOpen: available && page == _page
                ? () => widget.onOpen(device)
                : null,
          );
        },
      );
    },
  );

  List<Widget> _pager() => [
    IconButton(
      tooltip: '上一屏',
      onPressed: _page == 0 ? null : () => _changePage(_page - 1),
      icon: const Icon(Icons.keyboard_arrow_up),
      color: Colors.white70,
      disabledColor: Colors.white24,
    ),
    Text(
      '${_page + 1} / $_pageCount',
      style: const TextStyle(color: Colors.white70),
    ),
    IconButton(
      tooltip: '下一屏',
      onPressed: _page + 1 >= _pageCount ? null : () => _changePage(_page + 1),
      icon: const Icon(Icons.keyboard_arrow_down),
      color: Colors.white70,
      disabledColor: Colors.white24,
    ),
  ];

  Widget _toolbar(bool portrait, bool compact, double width) => SizedBox(
    height: 52,
    child: Row(
      children: [
        TextButton.icon(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            foregroundColor: _paused
                ? const Color(0xff78bcff)
                : const Color(0xffc3d1e0),
          ),
          onPressed: () {
            setState(() => _paused = !_paused);
            widget.onPaused?.call(_paused);
          },
          icon: Icon(
            _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            size: 18,
          ),
          label: Text(_paused ? '恢复监看' : '暂停监看'),
        ),
        if (width >= 520)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(
                _paused ? '已暂停视频订阅' : '静音监看 · 点击画面进入控制',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xff97a8bc), fontSize: 12),
              ),
            ),
          ),
        for (final layout in _MonitorLayout.values)
          Flexible(
            flex: width >= 520 ? 0 : 1,
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: TextButton(
                key: ValueKey('layout-${layout.capacity}'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  backgroundColor: layout == _layout
                      ? const Color(0xff2459b7)
                      : const Color(0xff151f2e),
                  foregroundColor: layout == _layout
                      ? Colors.white
                      : const Color(0xffc3d1e0),
                ),
                onPressed: () => _selectLayout(layout),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    portrait
                        ? '${layout.rows}×${layout.columns}'
                        : '${layout.columns}×${layout.rows}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (!compact) ...[const SizedBox(width: 12), ..._pager()],
      ],
    ),
  );
}

class _MonitorTile extends StatelessWidget {
  const _MonitorTile({
    super.key,
    required this.device,
    required this.video,
    required this.paused,
    required this.onOpen,
  });

  final RobotDevice device;
  final RobotVideo? video;
  final bool paused;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final online = device.enabled && device.online;
    final name = device.name.trim().isEmpty || device.name == '未命名'
        ? device.sn
        : device.name;
    final status = !device.enabled
        ? '设备已停用'
        : !device.online
        ? '设备离线'
        : paused
        ? '监看已暂停'
        : '等待连接';
    return Material(
      color: const Color(0xff111820),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: Color(0xff28323d)),
      ),
      child: InkWell(
        onTap: onOpen,
        child: LayoutBuilder(
          builder: (context, box) {
            final small = box.maxHeight < 126 || box.maxWidth < 150;
            return Column(
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (video != null)
                        IgnorePointer(child: video)
                      else
                        Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  online
                                      ? Icons.videocam_outlined
                                      : Icons.videocam_off_outlined,
                                  color: Colors.white24,
                                  size: 24,
                                ),
                                const SizedBox(height: 6),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Text(
                                    status,
                                    style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (video != null && !small)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            color: Colors.black54,
                            child: Text(
                              video!.robot.demo ? '● 演示' : '● 在线',
                              style: const TextStyle(
                                color: Color(0xff60d7a9),
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  height: math.min(small ? 22 : 36, box.maxHeight * .36),
                  color: const Color(0xff18212b),
                  padding: EdgeInsets.symmetric(horizontal: small ? 5 : 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 6,
                        color: online
                            ? const Color(0xff55e6b6)
                            : const Color(0xff8695a6),
                      ),
                      SizedBox(width: small ? 4 : 8),
                      Expanded(
                        child: Tooltip(
                          message: [name, device.sn].join('  ·  '),
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: small ? 11 : 13,
                            ),
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.volume_off_outlined,
                        size: 15,
                        color: Colors.white38,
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
}

class _EmptyTile extends StatelessWidget {
  const _EmptyTile();

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: const Color(0xff0d1218),
      border: Border.all(color: const Color(0xff1c252f)),
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Center(
      child: Icon(Icons.videocam_outlined, color: Color(0xff202b36)),
    ),
  );
}
