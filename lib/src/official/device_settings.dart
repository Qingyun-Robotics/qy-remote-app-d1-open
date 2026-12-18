part of 'functions_view.dart';

class _AppSettingsPage extends StatefulWidget {
  const _AppSettingsPage({
    required this.account,
    required this.robot,
    required this.onLogout,
  });
  final String account;
  final RobotSdk robot;
  final VoidCallback onLogout;

  @override
  State<_AppSettingsPage> createState() => _AppSettingsPageState();
}

class _AppSettingsPageState extends State<_AppSettingsPage> {
  late final _version = widget.robot.version();

  @override
  Widget build(BuildContext context) {
    return ControlWorkspace(
      title: '设置',
      child: _SettingsSections(
        primary: _SettingsSection(
          title: '账号',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: ControlWorkspace.surfaceActive,
                    foregroundColor: ControlWorkspace.accent,
                    child: Icon(Icons.person_outline),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.account.isEmpty ? '已登录' : widget.account,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 28),
              TextButton.icon(
                onPressed: widget.onLogout,
                style: TextButton.styleFrom(
                  foregroundColor: ControlWorkspace.danger,
                ),
                icon: const Icon(Icons.logout, size: 18),
                label: const Text('退出登录'),
              ),
            ],
          ),
        ),
        secondary: _SettingsSection(
          title: '关于应用',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '擎云遥控',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              FutureBuilder<String>(
                future: _version,
                builder: (_, value) => Text('SDK 版本　${value.data ?? '暂未获取'}'),
              ),
              if (widget.robot.demo) ...[
                const SizedBox(height: 6),
                const Text('离线演示', style: TextStyle(color: _muted)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One scroll surface keeps both columns reachable when the keyboard resizes the page.
class _SettingsSections extends StatelessWidget {
  const _SettingsSections({required this.primary, required this.secondary});
  final Widget primary;
  final Widget secondary;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 640 * scale.clamp(1.0, 1.5);
        return ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            wide ? 28 : 16,
            wide ? 24 : 16,
            wide ? 28 : 16,
            24,
          ),
          children: [
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: primary),
                  const SizedBox(width: 18),
                  Expanded(flex: 2, child: secondary),
                ],
              )
            else ...[
              primary,
              const SizedBox(height: 16),
              secondary,
            ],
          ],
        );
      },
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ControlWorkspace.surface,
        border: Border.all(color: ControlWorkspace.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: ControlWorkspace.text,
              ),
            ),
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

/// 设备资料与连接状态来自 SDK 的最新列表，仅供查看。
class _DeviceSettingsPage extends StatelessWidget {
  const _DeviceSettingsPage({required this.device});
  final RobotDevice? device;

  @override
  Widget build(BuildContext context) {
    final current = device;
    return Theme(
      data: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: _accent,
          brightness: Brightness.light,
        ),
        textTheme: Theme.of(
          context,
        ).textTheme.apply(bodyColor: _ink, displayColor: _ink),
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      child: Scaffold(
        backgroundColor: _paper,
        appBar: AppBar(
          backgroundColor: const Color(0xffeaf0ec),
          foregroundColor: _ink,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: '关闭',
            onPressed: () => Navigator.maybePop(context),
          ),
          title: const Text('设备管理'),
        ),
        body: SafeArea(
          child: current == null
              ? const Center(child: Text('设备当前不可用'))
              : _body(context, current),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, RobotDevice device) {
    final width = MediaQuery.sizeOf(context).width;
    final shortLandscape =
        width >= 560 && MediaQuery.sizeOf(context).height < 460;
    final wide = width >= 720 || shortLandscape;
    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '设备资料',
          style: TextStyle(
            fontSize: 29,
            color: _ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 18),
        InputDecorator(
          decoration: const InputDecoration(labelText: '设备名称'),
          child: Text(_deviceName(device)),
        ),
        const SizedBox(height: 14),
        InputDecorator(
          decoration: const InputDecoration(labelText: '备注'),
          child: Text(
            device.remark.trim().isEmpty ? '暂无' : device.remark.trim(),
          ),
        ),
      ],
    );
    final settings = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '设备状态',
          style: TextStyle(
            fontSize: 22,
            color: _ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        for (final entry in {
          '设备型号': 'D1',
          '机身连接': _online(device) && device.dog ? '已连接' : '未连接',
          '电量': device.power == null ? '暂无' : '${device.power!.round()}%',
        }.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(entry.key, style: const TextStyle(color: _muted)),
                ),
                Flexible(child: Text(entry.value, textAlign: TextAlign.right)),
              ],
            ),
          ),
      ],
    );
    final visual = ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: const PatrolDogRender(),
    );
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Presence(device: device),
        const SizedBox(height: 8),
        Text(
          _deviceName(device),
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        const SizedBox(height: 5),
        SelectableText(device.sn, style: const TextStyle(color: _muted)),
      ],
    );
    final hero = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xffe8efeb),
        borderRadius: BorderRadius.circular(18),
      ),
      child: wide
          ? Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: identity,
                  ),
                ),
                Expanded(
                  child: SizedBox(
                    height: shortLandscape ? 108 : 200,
                    child: visual,
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: (width * .48).clamp(110.0, 230.0).toDouble(),
                  child: visual,
                ),
                const SizedBox(height: 12),
                identity,
              ],
            ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: wide ? 40 : 20, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              hero,
              const SizedBox(height: 24),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: form),
                    const SizedBox(width: 36),
                    Expanded(flex: 2, child: settings),
                  ],
                )
              else ...[
                form,
                const Divider(height: 36),
                settings,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
