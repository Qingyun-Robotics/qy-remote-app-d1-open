import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../robot.dart';

/// 只读监看。点击画面后，由上级页面确认并处理进入控制的流程。
class MonitorWall extends StatefulWidget {
  const MonitorWall({
    super.key,
    required this.robot,
    required this.devices,
    required this.onOpen,
    required this.onBack,
    this.onInfo,
    this.onRefresh,
    this.initiallyPaused = false,
    this.onPaused,
  });

  final RobotSdk robot;
  final List<RobotDevice> devices;
  final ValueChanged<RobotDevice> onOpen;
  final VoidCallback onBack;
  final ValueChanged<RobotDevice>? onInfo;
  final VoidCallback? onRefresh;
  final bool initiallyPaused;
  final ValueChanged<bool>? onPaused;

  @override
  State<MonitorWall> createState() => _MonitorWallState();
}

class _MonitorWallState extends State<MonitorWall> {
  PageController _pages = PageController(keepPage: false);
  int _page = 0;
  late bool _paused = widget.initiallyPaused;
  bool _switching = false;
  int _columns = 3;
  int _rows = 3;
  int get _pageSize => _columns * _rows;
  int get _pageCount => math.max(1, (widget.devices.length / _pageSize).ceil());

  // 单台设备离线时，只释放该设备的画面，其余设备保持订阅。
  List<String> _sources(List<RobotDevice> devices) =>
      devices.skip(_page * _pageSize).take(_pageSize).map((d) => d.sn).toList();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
    final columns = size.width < 510 * scale
        ? 1
        : size.width < 740 * scale
        ? 2
        : 3;
    final rows = size.height < 360 * scale
        ? 1
        : size.height < 515 * scale
        ? 2
        : 3;
    if (columns == _columns && rows == _rows) return;
    final anchor = _page * _pageSize;
    _columns = columns;
    _rows = rows;
    if (_pages.hasClients) _repage(anchor);
  }

  @override
  void didUpdateWidget(covariant MonitorWall oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_page >= _pageCount) {
      _repage(_page * _pageSize);
    } else if (!listEquals(
      _sources(oldWidget.devices),
      _sources(widget.devices),
    )) {
      _switching = true;
    }
  }

  void _repage(int anchor) {
    _page = math.min(anchor ~/ _pageSize, _pageCount - 1);
    _switching = true;
    // 重排时直接定位新网格，避免翻页动画或旧页面范围覆盖目标页。
    final previous = _pages;
    _pages = PageController(initialPage: _page, keepPage: false);
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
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
    final devices = widget.devices;
    return Material(
      color: const Color(0xfff4f6f3),
      child: Column(
        children: [
          _header(),
          if (devices.isEmpty)
            const Expanded(
              child: Center(
                child: Text(
                  '当前账号没有设备',
                  style: TextStyle(color: Color(0xff476663)),
                ),
              ),
            )
          else ...[
            Expanded(
              child: ScrollConfiguration(
                key: ObjectKey(_pages),
                behavior: const MaterialScrollBehavior().copyWith(
                  dragDevices: {
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.touch,
                    PointerDeviceKind.trackpad,
                  },
                ),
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
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final tileHeight =
                            (constraints.maxHeight - 8 * (_rows - 1)) / _rows;
                        return GridView.builder(
                          primary: false,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: EdgeInsets.zero,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: _columns,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                                mainAxisExtent: math.max(1, tileHeight),
                              ),
                          itemCount: _pageSize,
                          itemBuilder: (context, offset) {
                            final index = page * _pageSize + offset;
                            if (index >= devices.length) {
                              return const _EmptyTile();
                            }
                            final device = devices[index];
                            final available = device.enabled && device.online;
                            return _MonitorTile(
                              key: ValueKey('monitor-${device.sn}'),
                              device: device,
                              paused: _paused,
                              video:
                                  page == _page &&
                                      !_switching &&
                                      !_paused &&
                                      available
                                  ? RobotVideo(
                                      robot: widget.robot,
                                      sn: device.sn,
                                      control: false,
                                    )
                                  : null,
                              onOpen: available && page == _page
                                  ? () => widget.onOpen(device)
                                  : null,
                              onInfo: widget.onInfo == null
                                  ? null
                                  : () => widget.onInfo!(device),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 42,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      _paused ? '已暂停视频订阅' : '默认静音 · 点击画面进入控制',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xff4d6463),
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    tooltip: '上一屏',
                    onPressed: _page == 0 ? null : () => _changePage(_page - 1),
                    icon: const Icon(Icons.keyboard_arrow_up),
                    color: const Color(0xff385955),
                    disabledColor: const Color(0x66385955),
                  ),
                  Text(
                    '${_page + 1} / $_pageCount',
                    style: const TextStyle(color: Color(0xff385955)),
                  ),
                  IconButton(
                    tooltip: '下一屏',
                    onPressed: _page + 1 >= _pageCount
                        ? null
                        : () => _changePage(_page + 1),
                    icon: const Icon(Icons.keyboard_arrow_down),
                    color: const Color(0xff385955),
                    disabledColor: const Color(0x66385955),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _header() {
    final compact = MediaQuery.sizeOf(context).width < 650;
    const accent = Color(0xff245c59);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xffeaf0ec),
        border: Border(bottom: BorderSide(color: Color(0xffcadad5))),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 24,
          vertical: 6,
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: '返回设备列表',
              color: accent,
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back),
            ),
            if (!compact) ...[
              const Icon(Icons.grid_view_rounded, color: accent, size: 22),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                'D1 设备监控',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: const Color(0xff152d33),
                  fontWeight: FontWeight.w700,
                  fontSize: compact ? 18 : 22,
                ),
              ),
            ),
            if (widget.onRefresh != null)
              IconButton(
                tooltip: '刷新设备',
                color: accent,
                onPressed: widget.onRefresh,
                icon: const Icon(Icons.refresh),
              ),
            if (widget.devices.isNotEmpty)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: accent),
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
          ],
        ),
      ),
    );
  }
}

class _MonitorTile extends StatelessWidget {
  const _MonitorTile({
    super.key,
    required this.device,
    required this.video,
    required this.paused,
    required this.onOpen,
    required this.onInfo,
  });

  final RobotDevice device;
  final RobotVideo? video;
  final bool paused;
  final VoidCallback? onOpen;
  final VoidCallback? onInfo;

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
      color: const Color(0xffeef3f1),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xffccd9d4)),
      ),
      child: InkWell(
        onTap: onOpen,
        child: LayoutBuilder(
          builder: (context, box) {
            final preview = Stack(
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
                            color: const Color(0xff708984),
                            size: 24,
                          ),
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              status,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xff4d6463),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (video != null)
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
            );
            final title = Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xff172f2c),
                fontWeight: FontWeight.w700,
              ),
            );
            final settings = onInfo == null
                ? const SizedBox.shrink()
                : IconButton(
                    key: ValueKey('monitor-info-${device.sn}'),
                    onPressed: onInfo,
                    tooltip: '设备信息',
                    icon: const Icon(
                      Icons.more_horiz,
                      size: 19,
                      color: Color(0xff476663),
                    ),
                  );
            if (box.maxWidth >= 340 && box.maxHeight >= 94) {
              return Row(
                children: [
                  Expanded(flex: 6, child: SizedBox.expand(child: preview)),
                  Expanded(
                    flex: 4,
                    child: ColoredBox(
                      color: const Color(0xfffbfcfb),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(child: title),
                            Flexible(
                              child: Text(
                                device.sn,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xff526965),
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            settings,
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }
            return Column(
              children: [
                Expanded(child: preview),
                Container(
                  color: const Color(0xfffbfcfb),
                  constraints: BoxConstraints(
                    minHeight: math.min(48.0, box.maxHeight * 0.5),
                    maxHeight: math.max(0, box.maxHeight * 0.5),
                  ),
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(
                    children: [
                      Expanded(child: title),
                      const Icon(
                        Icons.volume_off_outlined,
                        size: 15,
                        color: Color(0xff56716d),
                      ),
                      settings,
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
      color: const Color(0xffe7edea),
      border: Border.all(color: const Color(0xffd3dfda)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Center(
      child: Icon(Icons.videocam_outlined, color: Color(0xffa0b1ac)),
    ),
  );
}
