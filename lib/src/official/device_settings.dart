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
              TextButton(
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: '擎云遥控',
                  applicationVersion: '1.3.0',
                ),
                child: const Text('第三方许可'),
              ),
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

enum _Section { details, alias, edit, bind, unbind, ota }

class _DeviceSettingsPage extends StatefulWidget {
  const _DeviceSettingsPage({
    required this.owner,
    this.device,
    this.binding = false,
  });
  final _FunctionsViewState owner;
  final RobotDevice? device;
  final bool binding;
  @override
  State<_DeviceSettingsPage> createState() => _DeviceSettingsPageState();
}

class _DeviceSettingsPageState extends State<_DeviceSettingsPage>
    with WidgetsBindingObserver {
  final _sn = TextEditingController();
  final _name = TextEditingController();
  final _alias = TextEditingController();
  final _remark = TextEditingController();
  final _secret = TextEditingController();
  _FunctionsViewState get owner => widget.owner;
  RobotSdk get robot => owner.widget.robot;
  late _Section _section;
  bool _busy = false, _reading = false, _hidden = false;
  bool _submitting = false;
  ActivationCodeAction _codeAction = ActivationCodeAction.reset;
  RobotOtaStatus? _ota;
  String? _error;
  Timer? _poll;
  String? _pendingCancellation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _section = widget.binding ? _Section.bind : _Section.details;
    if (widget.binding && robot.demo) {
      var index = 4;
      while (owner._devices.any((d) => d.sn == 'DEMO-D1-$index')) {
        index++;
      }
      _sn.text = 'DEMO-D1-$index';
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _hidden = state != AppLifecycleState.resumed;
    if (_hidden) {
      _secret.clear();
    } else if (_section == _Section.ota) {
      _readOta();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _sn.dispose();
    _name.dispose();
    _alias.dispose();
    _remark.dispose();
    _secret.clear();
    _secret.dispose();
    super.dispose();
  }

  void _switch(_Section section) {
    if (_busy) return;
    _poll?.cancel();
    _secret.clear();
    if (section == _Section.alias) _alias.text = widget.device!.alias;
    if (section == _Section.edit) {
      _name.text = widget.device!.name;
      _remark.text = widget.device!.remark;
    }
    setState(() {
      _error = null;
      _section = section;
      _codeAction = ActivationCodeAction.reset;
    });
    if (section == _Section.ota) {
      _readOta();
      _poll = Timer.periodic(const Duration(seconds: 4), (_) {
        if (_ota?.hasActiveTask == true && _error == null) _readOta();
      });
    }
  }

  bool get _canMaintain =>
      widget.binding || widget.device?.supportsControl == true;
  void _back() {
    if (_busy) return;
    if (_section == _Section.bind || _section == _Section.details) {
      Navigator.maybePop(context);
    } else {
      _switch(_Section.details);
    }
  }

  void _failure(Object error) {
    if (!mounted) return;
    if (error is RobotException && error.expired) {
      if (owner.mounted) unawaited(owner._leave(expired: true));
      return;
    }
    setState(
      () => _error = error is RobotException ? error.message : '操作未完成，请刷新后检查结果',
    );
  }

  Future<void> _readOta() async {
    final d = widget.device;
    if (d == null ||
        !_canMaintain ||
        _hidden ||
        _reading ||
        _busy ||
        _section != _Section.ota)
      return;
    setState(() => _reading = true);
    try {
      final state = await robot.otaStatus(d.sn);
      if (!mounted || _section != _Section.ota || d.sn != widget.device?.sn)
        return;
      setState(() {
        _ota = state;
        _error = null;
        if (!state.tasks.any(
          (task) => task.id == _pendingCancellation && !task.finished,
        ))
          _pendingCancellation = null;
      });
    } catch (error) {
      if (mounted && _section == _Section.ota) _failure(error);
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Widget _permission() => Text(
    robot.demo ? '离线演示，操作只影响本次模拟设备。' : '维护功能需应用启用且账号获授权。执行结果以服务端为准。',
    style: const TextStyle(color: _muted, height: 1.5),
  );

  Future<void> _submit({
    required String title,
    required String description,
    required String button,
    required Future<String?> Function() run,
    bool danger = false,
    bool refresh = false,
    bool close = false,
  }) async {
    if (_busy || _hidden || !_canMaintain || _reading) return;
    final currentSn = widget.binding
        ? _sn.text.trim().toUpperCase()
        : widget.device!.sn;
    setState(() {
      _busy = true;
      _error = null;
    });
    bool reload = false;
    try {
      final accepted = await owner._showDialog(
        icon: danger ? Icons.warning_amber : Icons.verified_user_outlined,
        title: title,
        content: Text('SN  $currentSn\n\n$description'),
        action: button,
        danger: danger,
      );
      if (!accepted ||
          !mounted ||
          _hidden ||
          !_canMaintain ||
          (!widget.binding && widget.device?.sn != currentSn))
        return;
      if (!widget.binding &&
          !owner._devices.any((d) => d.sn == currentSn && d.supportsControl))
        return;
      setState(() => _submitting = true);
      final operation = run();
      _secret.clear();
      final message = await operation;
      if (refresh && mounted) await owner._reloadAfterWrite();
      if (!mounted || !owner.mounted || !owner._timer.isActive) return;
      if (message != null) owner._notify(message);
      reload = _section == _Section.ota;
      if (close) {
        Navigator.of(context).pop();
      } else if (_section == _Section.edit) {
        setState(() => _section = _Section.details);
      }
    } catch (error) {
      _failure(error);
    } finally {
      if (mounted) {
        _secret.clear();
        setState(() {
          _busy = false;
          _submitting = false;
        });
        if (reload) _readOta();
      }
    }
  }

  Future<void> _upload(RobotDevice device) => _submit(
    title: '上传音频？',
    description: '所选文件将上传至该设备的音频库。请确认文件可供使用。',
    button: '确认上传',
    run: () async {
      final clip = await robot.uploadAudio(device.sn);
      return clip == null ? null : '${clip.name} 已上传，进入控制后可保存到设备或播放';
    },
  );

  void _save() {
    final sn = _sn.text.trim().toUpperCase();
    final remark = _remark.text.trim();
    final name = _name.text.trim();
    final d = widget.device;
    if (widget.binding) {
      if (!robot.demo &&
          (!RegExp(r'^[A-Z0-9]{13,16}$').hasMatch(sn) ||
              _secret.text.trim().length != 8)) {
        setState(() => _error = '请检查设备序列号和 8 位激活码');
        return;
      }
      _submit(
        title: '绑定设备？',
        description: '将该设备绑定到当前账号。请核对机身序列号。',
        button: '确认绑定',
        refresh: true,
        close: true,
        run: () async {
          await robot.bindDevice(
            sn,
            activationCode: _secret.text,
            remark: remark,
            confirmed: true,
          );
          return '已绑定设备';
        },
      );
    } else if (d != null && _section == _Section.edit) {
      if (name.isEmpty) {
        setState(() => _error = '请填写设备名称');
        return;
      }
      if (name == d.name && remark == d.remark) {
        setState(() => _error = '资料没有变化');
        return;
      }
      _submit(
        title: '保存修改？',
        description:
            '设备名称　$name\n备注　${remark.isEmpty ? '清空' : remark}\n请确认以上资料。',
        button: '确认保存',
        refresh: true,
        run: () async {
          await robot.updateDevice(
            d.sn,
            name: name == d.name ? null : name,
            remark: remark == d.remark ? null : remark,
            confirmed: true,
          );
          return '设备资料已更新';
        },
      );
    } else if (d != null && _section == _Section.unbind) {
      if (!robot.demo && _secret.text.isEmpty) {
        setState(() => _error = '请输入当前账号密码');
        return;
      }
      final reset = _codeAction == ActivationCodeAction.reset;
      _submit(
        title: '确认解绑？',
        description:
            '将解除当前账号与「${_deviceName(d)}」的绑定。\n${reset ? '原激活码将失效，请向管理员获取新码。' : '原激活码仍可用，持有人可重新绑定。'}',
        button: '确认解绑',
        danger: true,
        refresh: true,
        close: true,
        run: () async {
          await robot.unbindDevice(
            d.sn,
            password: _secret.text,
            activationCodeAction: _codeAction,
            confirmed: true,
          );
          return '设备已解绑';
        },
      );
    }
  }

  void _start(RobotDevice device, RobotRelease release) {
    _submit(
      title: '更新至 ${release.version}？',
      description: '升级将中断视频和控制。请确认设备已停止运动、供电和网络稳定，其他操作员已退出监看和控制。离开此页不会取消升级。',
      button: '确认更新',
      danger: true,
      run: () async {
        await robot.stopMonitors();
        if (!mounted ||
            _hidden ||
            !_canMaintain ||
            widget.device?.sn != device.sn)
          return null;
        await robot.startOta(device.sn, release.id, confirmed: true);
        return '升级任务已提交，请查看设备回报';
      },
    );
  }

  void _cancel(RobotDevice device, RobotOtaTask task) {
    _submit(
      title: '取消升级任务？',
      description: '目标版本 ${task.version}。设备进入安装阶段后不能取消。',
      button: '确认取消任务',
      danger: true,
      run: () async {
        await robot.cancelOta(device.sn, task.id, confirmed: true);
        _pendingCancellation = task.id;
        return '已请求取消，请等待设备确认';
      },
    );
  }

  Future<void> _setAlias(String value) async {
    final device = widget.device;
    if (_busy || _hidden || device == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await owner._saveAlias(device.sn, value);
      if (!mounted || !owner.mounted || !owner._timer.isActive) return;
      setState(() => _section = _Section.details);
      owner._notify(value.trim().isEmpty ? '已恢复设备原名' : '已保存本机别名');
    } catch (error) {
      _failure(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _editAlias(RobotDevice device) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('设备原名　${device.name}'),
        Text('SN　${device.sn}'),
        const SizedBox(height: 18),
        TextField(
          key: const Key('device-alias'),
          controller: _alias,
          enabled: !_busy,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: '本机别名',
            hintText: '留空恢复设备原名',
          ),
          onSubmitted: _setAlias,
        ),
        FilledButton(
          onPressed: _busy ? null : () => _setAlias(_alias.text),
          child: const Text('保存别名'),
        ),
        if (device.alias.isNotEmpty)
          TextButton(
            onPressed: _busy ? null : () => _setAlias(''),
            child: const Text('清除别名'),
          ),
      ],
    );
  }

  Widget _edit() {
    final unbind = _section == _Section.unbind;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.binding)
          TextField(
            key: const Key('bind-sn'),
            controller: _sn,
            enabled: !robot.demo && !_busy,
            textCapitalization: TextCapitalization.characters,
            maxLength: 16,
            autocorrect: false,
            decoration: const InputDecoration(labelText: '设备序列号'),
          )
        else
          Text(
            '${widget.device!.name}  ·  ${widget.device!.sn}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        const SizedBox(height: 16),
        if (_section == _Section.edit)
          TextField(
            key: const Key('device-name'),
            controller: _name,
            enabled: !_busy,
            maxLength: 100,
            decoration: const InputDecoration(labelText: '设备名称'),
          )
        else if (!robot.demo)
          TextField(
            key: const Key('device-secret'),
            controller: _secret,
            enabled: !_busy,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            autofillHints: null,
            maxLength: unbind ? 64 : 8,
            decoration: InputDecoration(
              labelText: unbind ? '当前账号密码' : '8 位设备激活码',
            ),
          ),
        if (unbind) ...[
          DropdownButtonFormField<ActivationCodeAction>(
            initialValue: _codeAction,
            isExpanded: true,
            decoration: const InputDecoration(labelText: '解绑后的激活码'),
            items: const [
              DropdownMenuItem(
                value: ActivationCodeAction.reset,
                child: Text('作废原码并重新生成'),
              ),
              DropdownMenuItem(
                value: ActivationCodeAction.reuse,
                child: Text('保留原码供再次绑定'),
              ),
            ],
            onChanged: _busy
                ? null
                : (mode) {
                    if (mode != null) setState(() => _codeAction = mode);
                  },
          ),
        ] else
          TextField(
            key: const Key('device-remark'),
            controller: _remark,
            enabled: !_busy,
            maxLength: 255,
            decoration: const InputDecoration(labelText: '备注'),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: unbind ? ControlWorkspace.danger : _accent,
          ),
          child: Text(
            widget.binding
                ? '绑定'
                : unbind
                ? '解绑'
                : '保存修改',
          ),
        ),
      ],
    );
  }

  String _time(DateTime? value) =>
      value == null ? '暂无回报' : value.toLocal().toString().split('.').first;
  Widget _upgrade(RobotDevice d) {
    final state = _ota;
    final enabled =
        state != null &&
        robot.otaAdmin &&
        state.ready &&
        !state.hasActiveTask &&
        _error == null &&
        !_busy &&
        !_reading;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                robot.otaAdmin ? d.displayName : "${d.displayName} · 只读",
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            IconButton(
              onPressed: _busy || _reading ? null : _readOta,
              tooltip: '刷新升级状态',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        Text(d.sn),
        if (_reading) const LinearProgressIndicator(),
        if (state != null) ...[
          const SizedBox(height: 14),
          _SettingsSection(
            title: '当前版本',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.currentVersion.isEmpty ? '尚未获取' : state.currentVersion,
                ),
                Text('最近上报　${_time(state.lastSeenAt)}'),
                Text(state.ready ? '升级服务已就绪' : '升级服务未就绪，请检查设备和连接'),
              ],
            ),
          ),
          if (state.hasActiveTask)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Text('已有升级任务，设备会独立执行。安装期间不能取消；设备失联时请等待回报。'),
            ),
          if (!state.hasActiveTask) ...[
            const SizedBox(height: 20),
            _SettingsSection(
              title: '可用版本',
              child: Column(
                children: [
                  if (state.releases.isEmpty) const Text('暂无已批准的新版本'),
                  for (final release in state.releases)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(release.version),
                      subtitle: Text(
                        '${(release.size / 1048576).toStringAsFixed(1)} MB',
                      ),
                      trailing: FilledButton(
                        onPressed: enabled ? () => _start(d, release) : null,
                        child: const Text('更新机器人'),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          _SettingsSection(
            title: '升级记录',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.tasks.isEmpty) const Text('暂无升级记录'),
                for (final task in state.tasks) ...[
                  Text('${task.version} · ${task.label}　${task.progress}%'),
                  LinearProgressIndicator(value: task.progress / 100),
                  Text(
                    '最近更新　${_time(task.updatedAt)}',
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                  if (!task.finished &&
                      (task.lastReportedAt == null ||
                          DateTime.now()
                                  .difference(task.lastReportedAt!)
                                  .inSeconds >
                              90))
                    const Text('等待设备回报，当前结果尚未确认'),
                  if (task.id == _pendingCancellation && !task.finished)
                    const Text('取消申请待确认')
                  else if (task.canCancel && robot.otaAdmin)
                    TextButton(
                      onPressed: _busy || _reading || _error != null
                          ? null
                          : () => _cancel(d, task),
                      child: const Text('取消任务'),
                    ),
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.device;
    final detail = _section == _Section.details;
    final title = switch (_section) {
      _Section.details => '设备管理',
      _Section.alias => '本机别名',
      _Section.bind => '绑定设备',
      _Section.edit => '编辑资料',
      _Section.ota => '机器人升级',
      _Section.unbind => '解绑设备',
    };
    return PopScope<void>(
      canPop: !_busy && (widget.binding || detail),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_busy) _back();
      },
      child: Theme(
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
              tooltip: detail || widget.binding ? '关闭' : '返回设备资料',
              onPressed: _busy ? null : _back,
            ),
            title: Text(title),
          ),
          body: SafeArea(
            child: current == null && !widget.binding
                ? const Center(child: Text('设备当前不可用'))
                : detail
                ? _body(context, current!)
                : !_canMaintain && _section != _Section.alias
                ? const Center(child: Text('此设备没有维护权限'))
                : SingleChildScrollView(
                    key: ValueKey(_section),
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 610),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_section == _Section.alias)
                              const Text(
                                '仅对本机当前账号生效，不会修改设备原名和备注。',
                                style: TextStyle(color: _muted),
                              )
                            else
                              _permission(),
                            const SizedBox(height: 16),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: ControlWorkspace.danger,
                                  ),
                                ),
                              ),
                            if (_section == _Section.ota)
                              _upgrade(current!)
                            else if (_section == _Section.alias)
                              _editAlias(current!)
                            else
                              _edit(),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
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
          child: Text(device.name.trim().isEmpty ? '未命名' : device.name),
        ),
        const SizedBox(height: 14),
        InputDecorator(
          decoration: const InputDecoration(labelText: '备注'),
          child: Text(
            device.remark.trim().isEmpty ? '暂无' : device.remark.trim(),
          ),
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          key: const Key('edit-alias'),
          onPressed: _busy ? null : () => _switch(_Section.alias),
          icon: const Icon(Icons.label_outline),
          label: Text(device.alias.isEmpty ? '设置本机别名' : '修改本机别名'),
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
          '设备型号': device.model,
          '授权范围': device.supportsControl ? '可申请控制' : '仅查看和监看',
          if (device.capabilities['cameras'] case final int count)
            '摄像头': '$count 路',
          if (device.capabilities['firmware'] case final String version)
            '固件版本': version,
          if (device.capabilities['temperature'] case final num value)
            '机身温度': '${value.toStringAsFixed(1)} ℃',
          if (device.capabilities['boardTemperature'] case final num value)
            '板卡温度': '${value.toStringAsFixed(1)} ℃',
          if (device.capabilities['cpuTemperature'] case final num value)
            '处理器温度': '${value.toStringAsFixed(1)} ℃',
          if (device.capabilities['ble'] case final bool available)
            '蓝牙配网能力': available ? '支持' : '不支持',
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
              const Divider(height: 36),
              if (device.supportsControl) ...[
                const Text(
                  '设备维护',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                _permission(),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy || !robot.deviceAdmin
                          ? null
                          : () => _switch(_Section.edit),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('编辑资料'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _switch(_Section.ota),
                      icon: const Icon(Icons.system_update_alt),
                      label: const Text('机器人升级'),
                    ),
                    if (device.capabilities['ble'] == true)
                      OutlinedButton.icon(
                        onPressed:
                            robot.networkAdmin && !_busy && device.enabled
                            ? () => owner._provision(context, device)
                            : null,
                        icon: const Icon(Icons.bluetooth),
                        label: const Text('蓝牙配网'),
                      ),
                    OutlinedButton.icon(
                      onPressed: !_busy && device.enabled
                          ? () => _upload(device)
                          : null,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('上传音频'),
                    ),
                    TextButton.icon(
                      onPressed: _busy || !robot.deviceAdmin
                          ? null
                          : () => _switch(_Section.unbind),
                      icon: const Icon(Icons.link_off),
                      style: TextButton.styleFrom(
                        foregroundColor: ControlWorkspace.danger,
                      ),
                      label: const Text('解绑设备'),
                    ),
                  ],
                ),
                if (_submitting) const LinearProgressIndicator(),
                if (_error != null)
                  Text(
                    _error!,
                    style: const TextStyle(color: ControlWorkspace.danger),
                  ),
              ] else
                const Text('此型号仅支持查看资料和只读监看。'),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
