import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../robot.dart';
import 'app_background.dart';

const _background = Color(0xff050608);
const _surface = Color(0xff101720);
const _field = Color(0xff080d13);
const _border = Color(0xff344153);
const _primary = Color(0xff3981fc);
const _signal = Color(0xff00d8a1);
const _text = Color(0xfff5f8fc);
const _muted = Color(0xff94a3b8);

class LoginView extends StatefulWidget {
  const LoginView({super.key, required this.robot, required this.onSignedIn});

  final RobotSdk robot;
  final ValueChanged<String> onSignedIn;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _account = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;

  @override
  void dispose() {
    _account.dispose();
    _password.clear();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading) return;
    final demo = widget.robot.demo;
    final account = demo ? 'demo' : _account.text.trim();
    if (!demo && (account.isEmpty || _password.text.isEmpty)) {
      setState(() => _error = '请输入账号和密码');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _obscurePassword = true;
      _error = null;
    });
    try {
      final request = widget.robot.login(account, demo ? '' : _password.text);
      _password.clear();
      await request;
    } catch (error) {
      if (!mounted) return;
      _password.clear();
      setState(() {
        _loading = false;
        // 仅展示面向用户的提示，避免输出未处理的异常详情。
        _error = switch (error) {
          RobotException(message: '账号或密码错误' || '请检查账号和密码') => '账号或密码错误',
          RobotException(message: '网络请求失败，请检查网络连接' || '网络请求超时') =>
            '连接失败，请检查网络后重试',
          _ => '登录失败，请重试',
        };
      });
      return;
    }
    if (mounted) widget.onSignedIn(account);
  }

  @override
  Widget build(BuildContext context) {
    // 使用完整窗口尺寸，防止软键盘弹起后切换布局导致输入框丢失焦点。
    final windowSize = MediaQuery.sizeOf(context);
    return Scaffold(
      backgroundColor: _background,
      body: AppBackground(
        showGlow: true,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, _) {
              final width = windowSize.width;
              final height = windowSize.height;
              final isTablet = width >= 900 && height >= 500;
              final isLandscapePhone =
                  !isTablet && width >= 620 && width > height;
              final form = _buildForm(compact: isLandscapePhone);
              if (isTablet) return _TabletLayout(form: form);
              if (isLandscapePhone) return _LandscapePhoneLayout(form: form);
              return _PortraitPhoneLayout(form: form);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildForm({required bool compact}) {
    final demo = widget.robot.demo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: _signal,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: _signal, blurRadius: 7)],
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'CLOUDROOM ID',
              style: TextStyle(
                color: _muted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 8 : 13),
        Text(
          demo ? '离线演示' : '账号登录',
          style: TextStyle(
            color: _text,
            fontSize: compact ? 22 : 27,
            fontWeight: FontWeight.w800,
          ),
        ),
        SizedBox(height: compact ? 12 : 20),
        if (_error != null)
          Container(
            key: const Key('login-error'),
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xff351719),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xff743236)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: Color(0xffff8a8f),
                  size: 17,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xffffb2b5),
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (demo)
          const _DemoField(
            label: '账号',
            value: '演示账号',
            icon: Icons.person_outline_rounded,
          )
        else
          TextField(
            key: const Key('login-account'),
            controller: _account,
            style: const TextStyle(color: _text, fontSize: 15),
            cursorColor: _primary,
            enabled: !_loading,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            autofillHints: null,
            textInputAction: TextInputAction.next,
            decoration: _fieldDecoration(
              label: '账号',
              hint: '请输入账号',
              icon: Icons.person_outline_rounded,
            ),
          ),
        SizedBox(height: compact ? 11 : 14),
        if (demo)
          const _DemoField(
            label: '密码',
            value: '无需密码',
            icon: Icons.lock_outline_rounded,
            suffix: Icon(
              Icons.visibility_off_outlined,
              color: _muted,
              size: 20,
            ),
          )
        else
          TextField(
            key: const Key('login-password'),
            controller: _password,
            style: const TextStyle(color: _text, fontSize: 15),
            cursorColor: _primary,
            obscureText: _obscurePassword,
            enabled: !_loading,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            autofillHints: null,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _login(),
            decoration: _fieldDecoration(
              label: '密码',
              hint: '请输入密码',
              icon: Icons.lock_outline_rounded,
              suffix: IconButton(
                tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                onPressed: _loading
                    ? null
                    : () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: _muted,
                  size: 20,
                ),
              ),
            ),
          ),
        SizedBox(height: compact ? 14 : 18),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            key: const Key('login-submit'),
            onPressed: _loading ? null : _login,
            style: ElevatedButton.styleFrom(
              elevation: 0,
              backgroundColor: _primary,
              disabledBackgroundColor: _primary.withValues(alpha: 0.4),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_loading) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Text(
                  _loading
                      ? '正在连接...'
                      : demo
                      ? '体验演示'
                      : '进入设备列表',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (!_loading) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ],
            ),
          ),
        ),
        SizedBox(height: compact ? 10 : 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.shield_outlined, color: _muted, size: 14),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                demo ? '仅使用模拟设备，无需真实账号和密码' : '账号由管理员创建，并分配可控制的设备',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// 演示模式只保留表单外观，不创建输入框或请求自动填充。
class _DemoField extends StatelessWidget {
  const _DemoField({
    required this.label,
    required this.value,
    required this.icon,
    this.suffix,
  });
  final String label;
  final String value;
  final IconData icon;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: _fieldDecoration(
        label: label,
        hint: '',
        icon: icon,
        suffix: suffix,
      ),
      child: Text(value, style: const TextStyle(color: _muted, fontSize: 15)),
    );
  }
}

class _TabletLayout extends StatelessWidget {
  const _TabletLayout({required this.form});

  final Widget form;

  @override
  Widget build(BuildContext context) {
    return _KeyboardAwareViewport(
      key: const Key('login-layout-tablet'),
      padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 40),
      maxWidth: 1100,
      child: Row(
        children: [
          const Expanded(child: _BrandStory(expanded: true)),
          const SizedBox(width: 68),
          SizedBox(width: 420, child: _LoginPanel(form: form, padding: 34)),
        ],
      ),
    );
  }
}

class _KeyboardAwareViewport extends StatelessWidget {
  const _KeyboardAwareViewport({
    super.key,
    required this.padding,
    required this.maxWidth,
    required this.child,
  });

  final EdgeInsets padding;
  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, viewport) {
        final minContentHeight = math.max(
          0.0,
          viewport.maxHeight - padding.vertical,
        );
        return SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const ClampingScrollPhysics(),
          padding: padding,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: minContentHeight,
                maxWidth: maxWidth,
              ),
              child: Center(child: child),
            ),
          ),
        );
      },
    );
  }
}

class _LandscapePhoneLayout extends StatelessWidget {
  const _LandscapePhoneLayout({required this.form});

  final Widget form;

  @override
  Widget build(BuildContext context) {
    return _KeyboardAwareViewport(
      key: const Key('login-layout-landscape'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      maxWidth: 820,
      child: DecoratedBox(
        decoration: _panelDecoration(radius: 18),
        child: IntrinsicHeight(
          child: Row(
            children: [
              const SizedBox(
                width: 248,
                child: Padding(
                  padding: EdgeInsets.all(26),
                  child: _BrandStory(expanded: false),
                ),
              ),
              Container(width: 1, color: Colors.white10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 22, 28, 24),
                  child: form,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PortraitPhoneLayout extends StatelessWidget {
  const _PortraitPhoneLayout({required this.form});

  final Widget form;

  @override
  Widget build(BuildContext context) {
    return _KeyboardAwareViewport(
      key: const Key('login-layout-mobile'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      maxWidth: 460,
      child: _LoginPanel(
        form: form,
        padding: MediaQuery.sizeOf(context).width < 360 ? 20 : 26,
        showCompactBrand: true,
      ),
    );
  }
}

class _LoginPanel extends StatelessWidget {
  const _LoginPanel({
    required this.form,
    required this.padding,
    this.showCompactBrand = false,
  });

  final Widget form;
  final double padding;
  final bool showCompactBrand;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _panelDecoration(radius: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showCompactBrand)
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: _CompactBrandHeader(),
            ),
          Padding(padding: EdgeInsets.all(padding), child: form),
        ],
      ),
    );
  }
}

BoxDecoration _panelDecoration({required double radius}) {
  return BoxDecoration(
    color: _surface.withValues(alpha: 0.94),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
    boxShadow: const [
      BoxShadow(
        color: Color(0x66000000),
        blurRadius: 40,
        offset: Offset(0, 20),
      ),
    ],
  );
}

class _BrandStory extends StatelessWidget {
  const _BrandStory({required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _ControlMark(),
        SizedBox(height: expanded ? 30 : 20),
        Text(
          expanded ? '连接你的\n机器人' : '擎云遥控',
          style: TextStyle(
            color: _text,
            fontSize: expanded ? 46 : 25,
            height: expanded ? 1.12 : 1.2,
            fontWeight: FontWeight.w800,
            letterSpacing: expanded ? -1.2 : 0,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          expanded ? '一个账号管理已分配的设备，进入实时画面并开始远程控制。' : '登录后查看已分配设备',
          style: TextStyle(
            color: _muted,
            fontSize: expanded ? 16 : 13,
            height: 1.6,
          ),
        ),
        SizedBox(height: expanded ? 34 : 22),
        const FittedBox(fit: BoxFit.scaleDown, child: _SignalPath()),
      ],
    );
  }
}

class _CompactBrandHeader extends StatelessWidget {
  const _CompactBrandHeader();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        _ControlMark(size: 44),
        SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '擎云遥控',
                style: TextStyle(
                  color: _text,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 3),
              Text('连接并控制你的机器人', style: TextStyle(color: _muted, fontSize: 12)),
            ],
          ),
        ),
      ],
    );
  }
}

class _ControlMark extends StatelessWidget {
  const _ControlMark({this.size = 58});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(size * 0.28),
              border: Border.all(color: _primary.withValues(alpha: 0.7)),
            ),
          ),
          Icon(Icons.control_camera_rounded, color: _text, size: size * 0.48),
          Positioned(
            right: size * 0.08,
            top: size * 0.08,
            child: Container(
              width: size * 0.16,
              height: size * 0.16,
              decoration: const BoxDecoration(
                color: _signal,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: _signal, blurRadius: 8)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SignalPath extends StatelessWidget {
  const _SignalPath();

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SignalNode(icon: Icons.person_outline_rounded, label: '账号'),
        _SignalLink(),
        _SignalNode(icon: Icons.smart_toy_outlined, label: '设备'),
        _SignalLink(),
        _SignalNode(icon: Icons.gamepad_outlined, label: '控制'),
      ],
    );
  }
}

class _SignalNode extends StatelessWidget {
  const _SignalNode({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.055),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white12),
          ),
          child: Icon(icon, size: 17, color: _text),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(color: _muted, fontSize: 10)),
      ],
    );
  }
}

class _SignalLink extends StatelessWidget {
  const _SignalLink();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 1,
      margin: const EdgeInsets.only(left: 6, right: 6, bottom: 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0x333981fc), _primary, Color(0x3300d8a1)],
        ),
      ),
    );
  }
}

InputDecoration _fieldDecoration({
  required String label,
  required String hint,
  required IconData icon,
  Widget? suffix,
}) {
  OutlineInputBorder border(Color color, [double width = 1]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  return InputDecoration(
    labelText: label,
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xff5f6d7e), fontSize: 14),
    labelStyle: const TextStyle(color: _muted, fontSize: 13),
    floatingLabelStyle: const TextStyle(color: _primary, fontSize: 13),
    prefixIcon: Icon(icon, color: _muted, size: 20),
    suffixIcon: suffix,
    filled: true,
    fillColor: _field,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    enabledBorder: border(_border),
    disabledBorder: border(_border),
    focusedBorder: border(_primary, 1.4),
    errorBorder: border(const Color(0xffff6b70)),
  );
}
