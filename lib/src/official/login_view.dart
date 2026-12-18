import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../robot.dart';
import 'patrol_dog_render.dart';

const _background = Color(0xfff4f6f3);
const _field = Colors.white;
const _border = Color(0xffb9c9c6);
const _primary = Color(0xff245c59);
const _text = Color(0xff152d33);
const _muted = Color(0xff4f6666);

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
    // Scaffold 会消费底部键盘高度，在构建它之前读取键盘状态。
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final tablet = windowSize.width >= 900 && windowSize.height >= 500;
    final landscape =
        windowSize.width >= 620 && windowSize.width > windowSize.height;
    final split = tablet || landscape;
    final compact = landscape && !tablet;
    final form = _buildForm(compact: compact);
    final formPane = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tablet ? 40 : 20,
        vertical: compact ? 10 : 22,
      ),
      child: Align(
        alignment: Alignment.center,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 408),
          child: form,
        ),
      ),
    );
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            const brand = Row(
              children: [
                Icon(Icons.control_camera_rounded, color: _primary, size: 23),
                SizedBox(width: 9),
                Text(
                  '擎云遥控',
                  style: TextStyle(
                    color: _text,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            );
            final hero = ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: const PatrolDogRender(),
            );
            final formScroll = _KeyboardAwareViewport(
              maxWidth: split ? 560 : 500,
              padding: EdgeInsets.zero,
              child: formPane,
            );
            return Column(
              key: Key(
                tablet
                    ? 'login-layout-tablet'
                    : landscape
                    ? 'login-layout-landscape'
                    : 'login-layout-mobile',
              ),
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tablet ? 36 : 20,
                    vertical: compact || keyboardVisible ? 6 : 14,
                  ),
                  child: brand,
                ),
                Expanded(
                  child: split
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 54,
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  tablet ? 20 : 10,
                                  0,
                                  0,
                                  tablet ? 20 : 10,
                                ),
                                child: hero,
                              ),
                            ),
                            Expanded(flex: 46, child: formScroll),
                          ],
                        )
                      : _KeyboardAwareViewport(
                          maxWidth: 500,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Visibility(
                                visible: !keyboardVisible,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: SizedBox(
                                    height: (viewport.maxHeight * .33)
                                        .clamp(125.0, 300.0)
                                        .toDouble(),
                                    child: hero,
                                  ),
                                ),
                              ),
                              formPane,
                            ],
                          ),
                        ),
                ),
              ],
            );
          },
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
        Text(
          demo ? '离线演示' : '账号登录',
          style: TextStyle(
            color: _text,
            fontSize: compact ? 25 : 34,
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
              color: const Color(0xfffbe9e8),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xffe5bcb9)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: Color(0xff993e3c),
                  size: 17,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xff80302f),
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
                borderRadius: BorderRadius.circular(26),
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

class _KeyboardAwareViewport extends StatelessWidget {
  const _KeyboardAwareViewport({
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
          padding: padding,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minContentHeight),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: child,
              ),
            ),
          ),
        );
      },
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
