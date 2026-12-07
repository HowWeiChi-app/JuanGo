// 第一次打開時、新手導覽之前：開場動畫，再來是可以略過的登入。照 iOS 版 Welcome.swift。
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'account_page.dart';
import 'cloud.dart';
import 'onboarding.dart';
import 'settings.dart';
import 'theme.dart';
import 'widgets.dart';

class WelcomeGate extends StatefulWidget {
  const WelcomeGate({super.key});
  @override
  State<WelcomeGate> createState() => _WelcomeGateState();
}

class _WelcomeGateState extends State<WelcomeGate> {
  bool _login = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppSettings.shared,
    builder: (context, _) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: AppSettings.shared.welcomed
          ? const OnboardingView(key: ValueKey('onboarding'))
          : _login
          ? const _WelcomeLogin(key: ValueKey('login'))
          : _Intro(
              key: const ValueKey('intro'),
              onDone: () {
                if (Cloud.shared.signedIn) {
                  AppSettings.shared.update((s) => s.welcomed = true);
                } else {
                  setState(() => _login = true);
                }
              },
            ),
    ),
  );
}

/// 「捲字」兩個字捲上來定位，點一下跳過
class _Intro extends StatefulWidget {
  const _Intro({super.key, required this.onDone});
  final VoidCallback onDone;
  @override
  State<_Intro> createState() => _IntroState();
}

class _IntroState extends State<_Intro> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..forward();
  late final Timer _timer = Timer(const Duration(milliseconds: 2200), _finish);
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _timer; // 開始倒數
  }

  @override
  void dispose() {
    _timer.cancel();
    _c.dispose();
    super.dispose();
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.onDone();
  }

  double _t(double from, double to, [Curve curve = Curves.easeOutBack]) =>
      Interval(from, to, curve: curve).transform(_c.value);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final still = MediaQuery.of(context).disableAnimations;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _finish,
      child: Semantics(
        label: '捲字',
        child: ExcludeSemantics(
          child: Center(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, ch) in ['捲', '字'].indexed)
                        Opacity(
                          opacity: _t(i * .15, i * .15 + .4, Curves.easeOut),
                          child: Transform(
                            alignment: Alignment.bottomCenter,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, .0015)
                              ..rotateX(
                                still
                                    ? 0
                                    : (1 - _t(i * .15, i * .15 + .6)) * 1.5708,
                              ),
                            child: Text(ch, style: ts(72, w: w7, h: 1.2)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: 120 * _t(.45, .85, Curves.easeOut),
                    height: 5,
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Opacity(
                    opacity: _t(.65, 1, Curves.easeOut),
                    child: Text('JuanGo', style: ts(F.body, c: p.sec)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 用 Email 驗證碼登入，或略過。帳號已經有雲端備份的話，新手導覽也一起略過
class _WelcomeLogin extends StatefulWidget {
  const _WelcomeLogin({super.key});
  @override
  State<_WelcomeLogin> createState() => _WelcomeLoginState();
}

class _WelcomeLoginState extends State<_WelcomeLogin> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  String? _sentTo;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _email.addListener(_refresh);
    _code.addListener(_refresh);
    Cloud.shared.addListener(_refresh);
    Cloud.shared.loadPasskeysEnabled();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Cloud.shared.removeListener(_refresh);
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _canGo {
    if (_busy) return false;
    if (_sentTo != null) return _code.text.length == 6;
    return _email.text.contains('@') && _email.text.contains('.');
  }

  Future<void> _send() async {
    if (!_canGo) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final email = _email.text.trim();
    setState(() => _busy = true);
    try {
      await Cloud.shared.sendCode(email);
      _code.clear();
      _sentTo = email;
    } catch (e) {
      if (mounted) showAlert(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final email = _sentTo;
    if (email == null || !_canGo) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    try {
      _finish(await Cloud.shared.verify(email, _code.text));
    } catch (e) {
      _code.clear();
      if (mounted) showAlert(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _finish(String message) {
    // 「已同步」代表帳號本來就有備份，已經還原到這支手機
    final returning = message.contains('已同步');
    if (returning && mounted) showAlert(context, message);
    AppSettings.shared.update((s) {
      s.welcomed = true;
      if (returning) s.onboarded = true;
    });
  }

  Future<void> _usePasskey() async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    try {
      final message = await Cloud.shared.signInWithPasskey();
      if (message != null) _finish(message);
    } catch (e) {
      if (mounted) showAlert(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final media = MediaQuery.of(context);
    final sent = _sentTo;
    final label = sent == null
        ? (_busy ? '寄送中…' : '寄驗證碼')
        : (_busy ? '登入中…' : '登入');
    return Padding(
      padding: EdgeInsets.only(
        top: media.padding.top + 8,
        bottom: media.padding.bottom + media.viewInsets.bottom + 14,
      ),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
              children: [
                Text('登入', style: ts(34, w: w7, h: 1.2)),
                const SizedBox(height: 6),
                Text(
                  sent == null
                      ? '登入後可雲端同步和單字對戰。之後也能在設定裡登入。'
                      : '驗證碼已寄到 $sent。沒收到請查看垃圾郵件。',
                  style: ts(F.sub, c: p.sec),
                ),
                const SizedBox(height: 22),
                if (sent == null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(Radii.lg),
                    ),
                    child: TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email],
                      onSubmitted: (_) => _send(),
                      style: ts(F.body, c: p.ink),
                      decoration: InputDecoration(
                        hintText: 'Email',
                        hintStyle: ts(F.body, c: p.sec),
                        border: InputBorder.none,
                      ),
                    ),
                  )
                else ...[
                  CodeBoxes(controller: _code, onDone: _verify),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() {
                        _sentTo = null;
                        _code.clear();
                      }),
                      child: Text('換一個 Email', style: ts(F.sub, c: p.accent)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PrimaryButton(
                  label: label,
                  onTap: !_canGo ? null : (sent == null ? _send : _verify),
                ),
                const SizedBox(height: 6),
                if (sent == null && Cloud.shared.passkeysEnabled)
                  TextButton(
                    onPressed: _busy ? null : _usePasskey,
                    child: Text('用通行密鑰登入', style: ts(F.body, c: p.accent)),
                  ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () =>
                            AppSettings.shared.update((s) => s.welcomed = true),
                  child: Text('先不登入', style: ts(F.body, c: p.sec)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
