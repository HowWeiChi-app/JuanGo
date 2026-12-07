// 設定 › 帳號。排版照 iOS 版 AccountView。

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'cloud.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _sending = false;
  bool _verifying = false;
  bool _deleting = false;
  String? _sentTo;

  Cloud get _cloud => Cloud.shared;
  bool _passkeyBusy = false;
  List<Passkey> _passkeys = const [];
  String? _passkeysFor;
  List<SharedList>? _lists;
  String? _listsFor;

  /// 登入後讀一次自己分享的清單（換帳號會重讀）
  Future<void> _loadLists() async {
    final id = _cloud.session?.userId;
    _listsFor = id;
    if (id == null) return;
    try {
      final l = await _cloud.myLists();
      if (mounted && _listsFor == id) setState(() => _lists = l);
    } catch (_) {}
  }

  /// 目前帳號的通行密鑰；登入、換帳號或伺服器剛開放時讀一次
  Future<void> _loadPasskeys() async {
    final id = _passkeysFor;
    if (id == null) return;
    try {
      final k = await _cloud.passkeys();
      if (mounted && _passkeysFor == id) setState(() => _passkeys = k);
    } catch (_) {}
  }

  Future<void> _passkey(Future<String?> Function() run) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _passkeyBusy = true);
    try {
      final msg = await run();
      if (mounted && msg != null) showAlert(context, msg);
    } catch (e) {
      if (mounted) showAlert(context, '$e');
    } finally {
      if (mounted) setState(() => _passkeyBusy = false);
    }
  }

  Future<String?> _addPasskey() async {
    if (!await _cloud.addPasskey()) return null;
    await _loadPasskeys();
    return '已新增通行密鑰';
  }

  void _openPasskey(Passkey k) => showAlert(
    context,
    '刪除通行密鑰？',
    message: '刪除後無法再用「${k.name}」登入。手機密碼管理工具裡的紀錄要另外刪除。',
    actions: [
      const AlertAction('取消'),
      AlertAction(
        '刪除',
        destructive: true,
        bold: true,
        onTap: () async {
          try {
            await _cloud.deletePasskey(k.id);
          } catch (e) {
            if (mounted) showAlert(context, '$e');
          }
          await _loadPasskeys();
        },
      ),
    ],
  );

  Widget _passkeySection(Palette p) => Sec(
    header: '通行密鑰',
    footer: '下次可用指紋、臉部或螢幕鎖定登入，不用收驗證碼。',
    children: [
      for (final k in _passkeys)
        RowTile(
          title: k.name,
          value: k.createdAt == null
              ? null
              : '${k.createdAt!.year}/${k.createdAt!.month}/${k.createdAt!.day}',
          onTap: () => _openPasskey(k),
        ),
      RowTile(
        title: _passkeyBusy ? '處理中…' : '新增通行密鑰',
        titleColor: _passkeyBusy ? p.sec : p.accent,
        onTap: _passkeyBusy ? null : () => _passkey(_addPasskey),
      ),
    ],
  );

  void _openList(SharedList l) {
    final code = Cloud.pretty(l.code);
    showAlert(
      context,
      l.name,
      message: '代碼 $code・${l.wordCount} 個字・剩 ${l.hoursLeft} 小時',
      actions: [
        AlertAction(
          '拷貝代碼',
          onTap: () => Clipboard.setData(ClipboardData(text: code)),
        ),
        AlertAction(
          '停止分享',
          destructive: true,
          onTap: () async {
            try {
              await _cloud.deleteList(l.code);
            } catch (e) {
              if (mounted) showAlert(context, '$e');
            }
            await _loadLists();
          },
        ),
        const AlertAction('好', bold: true),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _code.addListener(() {
      if (mounted) setState(() {});
    });
    if (_cloud.signedIn && _cloud.account == null) _cloud.loadAccount();
    _cloud.loadPasskeysEnabled();
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _validEmail {
    final t = _email.text.trim();
    return t.contains('@') && t.contains('.');
  }

  Future<void> _send() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final email = _email.text.trim();
    setState(() => _sending = true);
    try {
      await _cloud.sendCode(email);
      if (mounted) {
        setState(() {
          _sentTo = email;
          _code.clear();
        });
      }
    } catch (e) {
      if (mounted) showAlert(context, '$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _verify() async {
    final email = _sentTo;
    if (email == null || _code.text.length != 6 || _verifying) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _verifying = true);
    try {
      final msg = await _cloud.verify(email, _code.text);
      _sentTo = null;
      _code.clear();
      if (mounted) showAlert(context, msg);
    } catch (e) {
      _code.clear();
      if (mounted) showAlert(context, '$e');
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _confirmDelete() => showAlert(
    context,
    '刪除帳號？',
    message:
        '會永久刪除這個帳號和雲端上的所有資料，無法復原。這台裝置上的單字和進度會保留。有訂閱的話，要另外到 Google Play 取消。',
    actions: [
      const AlertAction('取消'),
      AlertAction('刪除帳號', destructive: true, bold: true, onTap: _delete),
    ],
  );

  Future<void> _delete() async {
    setState(() => _deleting = true);
    try {
      await _cloud.deleteAccount();
      if (mounted) showAlert(context, '帳號已刪除');
    } catch (e) {
      if (mounted) showAlert(context, '$e');
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  bool _signingOut = false;

  void _confirmSignOut() => showAlert(
    context,
    '登出？',
    message: '會先把資料傳到雲端，再從這台裝置移除這個帳號的單字、紀錄和設定。再登入同一個帳號就會回來。',
    actions: [
      const AlertAction('取消'),
      AlertAction('登出', destructive: true, bold: true, onTap: _signOut),
    ],
  );

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await _cloud.signOut();
    } catch (e) {
      if (mounted) showAlert(context, '沒有登出：資料還沒傳到雲端（$e）。連上網路再試一次。');
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Future<void> _sync() async {
    try {
      final r = await _cloud.sync();
      if (mounted && r.isNotEmpty) showAlert(context, r);
    } catch (e) {
      if (mounted) showAlert(context, '$e');
    }
  }

  String _time(DateTime? d) =>
      d == null ? '還沒同步' : '${d.year}/${d.month}/${d.day} ${hourMinute(d)}';

  List<Widget> _signedIn(Palette p, CloudSession s) => [
    Sec(
      footer: '同一個 Email 的裝置會自動同步。點使用者 ID 可拷貝。',
      children: [
        RowTile(title: 'Email', value: s.email),
        RowTile(title: '上次同步', value: _time(_cloud.lastSync)),
        RowTile(
          title: _cloud.syncing ? '同步中…' : '立即同步',
          titleColor: _cloud.syncing ? p.sec : p.accent,
          onTap: _cloud.syncing ? null : _sync,
        ),
        RowTile(
          title: '使用者 ID',
          value: _cloud.accountId ?? '讀取中…',
          onTap: _cloud.accountId == null
              ? null
              : () {
                  Clipboard.setData(ClipboardData(text: _cloud.accountId!));
                  showAlert(context, '已拷貝使用者 ID');
                },
        ),
      ],
    ),
    if (_cloud.passkeysEnabled) _passkeySection(p),
    _sharedLists(p),
    Sec(
      footer: '登出會移除這台裝置上的帳號資料，再登入就回來。刪除帳號會刪掉雲端資料，這台裝置的單字會保留。',
      children: [
        RowTile(
          title: _signingOut ? '登出中…' : '登出',
          titleColor: p.destructive,
          onTap: _signingOut ? null : _confirmSignOut,
        ),
        RowTile(
          title: _deleting ? '刪除中…' : '刪除帳號',
          titleColor: p.destructive,
          onTap: _deleting ? null : _confirmDelete,
        ),
      ],
    ),
  ];

  Widget _sharedLists(Palette p) {
    final live = (_lists ?? const <SharedList>[])
        .where((l) => l.hoursLeft > 0)
        .toList();
    return Sec(
      header: '我分享的清單',
      footer: '代碼 72 小時後失效。點一下可拷貝或停止分享。',
      children: [
        if (live.isEmpty)
          RowTile(
            title: _lists == null ? '讀取中…' : '目前沒有分享中的清單',
            titleColor: p.sec,
          )
        else
          for (final l in live)
            RowTile(
              title: l.name,
              subtitle: '${l.wordCount} 個字・剩 ${l.hoursLeft} 小時',
              value: Cloud.pretty(l.code),
              onTap: () => _openList(l),
            ),
      ],
    );
  }

  List<Widget> _signedOut(Palette p) {
    final canSend = !_sending && _validEmail;
    final sent = _sentTo;
    return [
      Sec(
        header: '登入',
        footer: '登入後可雲端同步和單字對戰。',
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _email,
              enabled: sent == null,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.send,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.email],
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (canSend) _send();
              },
              style: ts(F.body, c: p.ink),
              decoration: InputDecoration(
                hintText: 'Email',
                hintStyle: ts(F.body, c: p.sec),
                border: InputBorder.none,
              ),
            ),
          ),
          if (sent == null)
            RowTile(
              title: _sending ? '寄送中…' : '寄驗證碼',
              titleColor: canSend ? p.accent : p.sec,
              onTap: canSend ? _send : null,
            ),
        ],
      ),
      if (sent == null && _cloud.passkeysEnabled)
        Sec(
          footer: '已在帳號裡新增過通行密鑰才能使用。',
          children: [
            RowTile(
              title: _passkeyBusy ? '登入中…' : '用通行密鑰登入',
              titleColor: _passkeyBusy ? p.sec : p.accent,
              onTap: _passkeyBusy
                  ? null
                  : () => _passkey(_cloud.signInWithPasskey),
            ),
          ],
        ),
      if (sent != null)
        Sec(
          header: '輸入驗證碼',
          footer: '已寄到 $sent。沒收到請查看垃圾郵件。',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: CodeBoxes(controller: _code, onDone: _verify),
            ),
            RowTile(
              title: _verifying ? '登入中…' : '登入',
              titleColor: !_verifying && _code.text.length == 6
                  ? p.accent
                  : p.sec,
              onTap: !_verifying && _code.text.length == 6 ? _verify : null,
            ),
            RowTile(
              title: '重新寄驗證碼',
              titleColor: _sending ? p.sec : p.accent,
              onTap: _sending ? null : _send,
            ),
            RowTile(
              title: '換一個 Email',
              titleColor: p.accent,
              onTap: () => setState(() {
                _sentTo = null;
                _code.clear();
              }),
            ),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _cloud,
      builder: (context, _) {
        final p = Palette.of(context);
        final s = _cloud.session;
        if (s?.userId != _listsFor) {
          _lists = null;
          _loadLists();
        }
        final owner = _cloud.passkeysEnabled ? s?.userId : null;
        if (owner != _passkeysFor) {
          _passkeys = const [];
          _passkeysFor = owner;
          _loadPasskeys();
        }
        return NavPage(
          title: '帳號',
          slivers: s == null ? _signedOut(p) : _signedIn(p, s),
        );
      },
    );
  }
}

/// 6 格驗證碼：一個看不到的輸入框接收打字（和鍵盤建議的簡訊／信件驗證碼），上面畫 6 格
class CodeBoxes extends StatefulWidget {
  const CodeBoxes({super.key, required this.controller, required this.onDone});
  final TextEditingController controller;
  final VoidCallback onDone;
  @override
  State<CodeBoxes> createState() => _CodeBoxesState();
}

class _CodeBoxesState extends State<CodeBoxes> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final code = widget.controller.text;
    return Semantics(
      label: '6 位數驗證碼',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _focus.requestFocus,
        child: Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: 0,
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  showCursor: false,
                  onChanged: (v) {
                    if (v.length == 6) widget.onDone();
                  },
                ),
              ),
            ),
            IgnorePointer(
              child: ListenableBuilder(
                listenable: _focus,
                builder: (context, _) => Row(
                  children: [
                    for (var i = 0; i < 6; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: p.fill,
                            borderRadius: BorderRadius.circular(Radii.md),
                            border: Border.all(
                              color: _focus.hasFocus &&
                                      i == (code.length < 6 ? code.length : 5)
                                  ? p.accent
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: Text(
                            i < code.length ? code[i] : '',
                            style: ts(24, w: w7, c: p.ink),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
