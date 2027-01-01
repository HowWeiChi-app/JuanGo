// 好友和公開房間：好友代碼（就是對戰的 pid）、連結、QR code、Instagram 限時動態圖片。
// 伺服器端在 supabase/08_對戰社交.sql。連結格式：juango://friend/<好友代碼>、juango://room/<房間代碼>、juango://group/<群組代碼>。

import 'dart:async';
import 'dart:io' show File, Platform;
import 'dart:math';

import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, MethodChannel;
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';
import 'package:share_plus/share_plus.dart';

import 'ink.dart';
import 'battle.dart';
import 'cloud.dart';
import 'dev_demo.dart';
import 'groups.dart';
import 'settings.dart';
import 'story_card.dart';
import 'theme.dart';
import 'widgets.dart';
import 'word_quota.dart' show appNavigator;
import 'sf_icons.dart';

/// 好友代碼：pid 轉大寫，比較好念、好輸入
String friendCode(String pid) => pid.toUpperCase();
String friendLink(String code) => 'juango://friend/${code.toUpperCase()}';
String roomLink(String code) => 'juango://room/${code.toUpperCase()}';
String groupLink(String code) => 'juango://group/${code.toUpperCase()}';

class Friend extends BattleSide {
  Friend(super.j)
    : room = j['room'] as String?,
      status = j['status'] as String?;

  /// online 開著 App、playing 正在對戰、offline 不在；伺服器還沒更新時是 null（不知道）
  final String? status;

  /// 不在線上或正在對戰就不能邀請；不知道的話照樣可以按，由伺服器決定
  bool get canInvite => status == null || status == 'online';

  String? get statusText => room != null
      ? '在房間等待'
      : switch (status) {
          'online' => '在線上',
          'playing' => '對戰中',
          'offline' => '離線',
          _ => null,
        };

  /// 好友現在開著、還在等人的房間代碼
  final String? room;
}

class PublicRoom extends BattleSide {
  PublicRoom(super.j) : code = j['code'] as String;
  final String code;
}

class Social {
  static Future<List<Friend>> friends() async {
    final j =
        devDemo('battle_friend_list') ??
        await Cloud.shared.rpc(
          'battle_friend_list',
          const {},
          const Duration(seconds: 10),
        );
    return [
      for (final x in (j as List? ?? const []))
        Friend(x as Map<String, dynamic>),
    ];
  }

  static Future<Friend> add(String code) async {
    final j = await Cloud.shared.rpc('battle_add_friend', {
      'p_code': code,
    }, const Duration(seconds: 10));
    return Friend(j as Map<String, dynamic>);
  }

  static Future<void> remove(String pid) => Cloud.shared.rpc(
    'battle_remove_friend',
    {'p_pid': pid},
    const Duration(seconds: 10),
  );

  static Future<List<PublicRoom>> publicRooms() async {
    final j = await Cloud.shared.rpc(
      'battle_public_rooms',
      const {},
      const Duration(seconds: 10),
    );
    return [
      for (final x in (j as List? ?? const []))
        PublicRoom(x as Map<String, dynamic>),
    ];
  }

  /// 自己的對戰資料（個人資料卡、好友代碼）
  static Future<BattlePlayer> me() async {
    final j =
        devDemo('battle_me') ??
        await Cloud.shared.rpc('battle_me', {
          'p_level': null,
        }, const Duration(seconds: 10));
    return BattlePlayer(j as Map<String, dynamic>);
  }

  /// 改對戰名稱（好友、對戰、排行榜都看到這個名字）；回傳改好的資料
  static Future<BattlePlayer> rename(String name) async {
    if (devDemo('battle_me') case final Map<String, dynamic> j) {
      return BattlePlayer({...j, 'name': name});
    }
    return BattlePlayer(
      await Cloud.shared.rpc('battle_set_name', {
        'p_name': name,
        'p_level': null,
      }, const Duration(seconds: 10)) as Map<String, dynamic>,
    );
  }
}

// MARK: 積分榜

/// 依積分排名次，同分同名次（好友積分榜、群組積分榜）
List<({int rank, T side})> ranked<T extends BattleSide>(Iterable<T> sides) {
  final list = [...sides]..sort((a, b) => b.rating.compareTo(a.rating));
  return [
    for (final s in list)
      (rank: list.indexWhere((x) => x.rating == s.rating) + 1, side: s),
  ];
}

/// 積分榜的一列：名次、頭像、名字、段位（和狀態）、積分；和賽季排行同一個樣子
class RankRow extends StatelessWidget {
  const RankRow({
    super.key,
    required this.rank,
    required this.side,
    this.me = false,
    this.note,
    this.online = false,
    this.onTap,
  });
  final int rank;
  final BattleSide side;
  final bool me, online;

  /// 接在段位後面的字：在線上、管理者
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '$rank',
              style: ts(F.headline, w: w7, c: rank <= 3 ? p.accent : p.ink),
            ),
          ),
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: me ? p.accent : p.sec.withValues(alpha: .3),
              shape: BoxShape.circle,
            ),
            child: Text(
              side.name.isEmpty ? '?' : side.name.characters.first,
              style: ts(F.sub, w: w7, c: me ? p.onAccent : p.ink),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  me ? '${side.name}（您）' : side.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(F.sub, w: w6, c: p.ink),
                ),
                Text.rich(
                  TextSpan(
                    text: side.tierText,
                    children: [
                      if (note != null)
                        TextSpan(
                          text: '・$note',
                          style: online ? ts(F.cap, w: w6, c: p.accent) : null,
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(F.cap, c: p.sec),
                ),
              ],
            ),
          ),
          Text(
            '${side.rating}',
            style: ts(F.headline, w: w7, c: p.ink),
          ),
        ],
      ),
    );
    return onTap == null ? row : Tap(dim: false, onTap: onTap, child: row);
  }
}

// MARK: 連結

/// App 被好友／房間連結打開時：加好友，或直接進那個房間
void listenForShareLinks() {
  Cloud.onShareLink = (uri) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = appNavigator.currentContext;
      if (c != null && c.mounted) unawaited(openShareLink(c, uri));
    });
  };
  final pending = Cloud.pendingShareLink;
  Cloud.pendingShareLink = null;
  if (pending != null) Cloud.onShareLink!(pending);
}

Future<void> openShareLink(BuildContext c, Uri uri) async {
  final code = uri.pathSegments.isEmpty
      ? ''
      : uri.pathSegments.first.toUpperCase().replaceAll(
          RegExp('[^A-Z0-9]'),
          '',
        );
  if (code.isEmpty) return;
  if (uri.host == 'room') {
    await presentFull(c, BattlePage(joinCode: code));
    return;
  }
  await presentFull(
    c,
    uri.host == 'group'
        ? FriendsPage(groupCode: code)
        : FriendsPage(addCode: code),
  );
}

/// 進好友的房間：對戰首頁已經開著就用那一頁，不然蓋一個上來，離開後回到原本的地方
void joinRoom(String code) {
  if (BattlePage.joinFromOpenPage(code)) return;
  final c = appNavigator.currentContext;
  if (c != null && c.mounted) {
    unawaited(presentFull(c, BattlePage(joinCode: code)));
  }
}

// MARK: 好友邀請

bool _inviteShowing = false;
bool _inviteChecking = false;

/// 好友在房間裡按「邀請」：App 在前景、已登入、沒在配對／房間／對戰中時（停在對戰首頁也算），每 2 秒查一次，跳出邀請
/// （supabase/47_好友上線與邀請.sql 的 battle_my_invites，也靠這個知道我在線上）。和 iPhone 版 RootView 的邀請相同。
/// 上一次還沒查完就跳過這次，避免網路慢時同一個邀請跳兩次。
void listenForInvites() {
  Timer.periodic(const Duration(seconds: 2), (_) async {
    if (_inviteChecking) return;
    _inviteChecking = true;
    try {
      await _checkInvites();
    } finally {
      _inviteChecking = false;
    }
  });
}

Future<void> _checkInvites() async {
  if (_inviteShowing || !Cloud.shared.signedIn || BattlePage.inMatch) return;
  if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
    return;
  }
  final List<dynamic> list;
  try {
    list =
        await Cloud.shared.rpc(
          'battle_my_invites',
          const {},
          const Duration(seconds: 8),
        ) as List? ??
        const [];
  } catch (_) {
    return;
  }
  if (list.isEmpty || BattlePage.inMatch) return;
  final x = list.first as Map<String, dynamic>;
  final code = x['code'] as String;
  final c = appNavigator.currentContext;
  if (c == null || !c.mounted) return;
  _inviteShowing = true;
  // 告訴對方「已看到」，同一次邀請不再跳
  Future<Object?> tell(String name, [Map<String, dynamic> more = const {}]) =>
      Cloud.shared
          .rpc(name, {'p_id': x['id'], ...more}, const Duration(seconds: 8))
          .catchError((_) => null);
  final seen = tell('battle_invite_dismiss');
  // 等「已看到」送完才回覆，不然會把答案蓋掉
  void answer(bool yes) => unawaited(
    seen.then((_) => tell('battle_invite_answer', {'p_accept': yes})),
  );
  try {
    // iOS：對戰首頁上的邀請是「不要」，其他畫面（RootView）是「拒絕」
    final onBattleHome = BattlePage.open > 0;
    await showAlert(
      c,
      '${x['name']} 邀請您對戰',
      message: '房間代碼 $code',
      actions: [
        AlertAction(
          '加入',
          bold: true,
          onTap: () {
            answer(true);
            joinRoom(code);
          },
        ),
        AlertAction(onBattleHome ? '不要' : '拒絕', onTap: () => answer(false)),
      ],
    );
  } finally {
    _inviteShowing = false;
  }
}

// MARK: QR code

/// 捲字風格的 QR code：圓點、圓角定位框、中間一個小卷軸。iOS 的在 Friends.swift 的 QR.draw，兩邊要一樣。
/// 糾錯用最高級（可以遮掉三成），中間蓋掉的不到 5%；一律深色畫在白底上，相機才掃得到。
void paintQr(Canvas canvas, String data, Rect r, Color accent) {
  final qr = QrImage(
    QrCode(
      payload: QrPayload.fromString(data),
      errorCorrectLevel: QrErrorCorrectLevel.high,
    ),
  );
  final n = qr.moduleCount;
  const ink = Color(0xFF2B2024), hole = 7;
  bool eye(int x, int y) =>
      (x < 7 || x >= n - 7) && y < 7 || x < 7 && y >= n - 7;
  bool center(int x, int y) =>
      (x - n ~/ 2).abs() <= hole ~/ 2 && (y - n ~/ 2).abs() <= hole ~/ 2;
  canvas
    ..save()
    ..translate(r.left, r.top)
    ..scale(r.width / n);
  final dots = Path();
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (!qr.isDark(y, x) || eye(x, y) || center(x, y)) continue;
      dots.addOval(
        Rect.fromCircle(center: Offset(x + .5, y + .5), radius: .46),
      );
    }
  }
  final fill = Paint()..color = ink;
  canvas.drawPath(dots, fill);
  for (final o in [Offset.zero, Offset(n - 7.0, 0), Offset(0, n - 7.0)]) {
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          (o + const Offset(.5, .5)) & const Size.square(6),
          const Radius.circular(1.8),
        ),
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          (o + const Offset(2, 2)) & const Size.square(3),
          const Radius.circular(1),
        ),
        Paint()..color = accent,
      );
  }
  // 小卷軸：紙和上下兩根軸
  final c = n / 2;
  final pen = Paint()
    ..color = ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = .45
    ..strokeJoin = StrokeJoin.round;
  final paper = Rect.fromLTRB(c - 2, c - 2, c + 2, c + 2);
  canvas
    ..drawRect(paper, Paint()..color = const Color(0xFFFFF8EA))
    ..drawRect(paper, pen);
  final star = Path();
  for (var k = 0; k < 10; k++) {
    final l = k.isEven ? 1.15 : .5, a = k * pi / 5;
    final v = Offset(c + sin(a) * l, c - cos(a) * l);
    k == 0 ? star.moveTo(v.dx, v.dy) : star.lineTo(v.dx, v.dy);
  }
  canvas.drawPath(star..close(), Paint()..color = accent);
  for (final y in [c - 2.7, c + 1.3]) {
    final rod = RRect.fromRectAndRadius(
      Rect.fromLTWH(c - 2.8, y, 5.6, 1.4),
      const Radius.circular(.7),
    );
    canvas
      ..drawRRect(rod, Paint()..color = const Color(0xFFF0DAB2))
      ..drawRRect(rod, pen);
  }
  canvas.restore();
}

/// QR code 裡用的主題色：固定用淺色模式的（比較深），深色模式下白底一樣掃得到
Color get qrAccent => Palette.forTheme(AppSettings.shared.theme, false).accent;

class QrView extends StatelessWidget {
  const QrView({super.key, required this.data, this.size = 160});
  final String data;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'QR code',
    child: Container(
      width: size + 24,
      height: size + 24,
      padding: const EdgeInsets.all(12),
      decoration: inkDecoration(
        Palette.of(context),
        fill: Color.alphaBlend(
          const Color(0xFFFFFFFF),
          Palette.of(context).card,
        ),
        radius: 16,
      ),
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(size),
          painter: _QrPainter(data, qrAccent),
        ),
      ),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data, this.accent);
  final String data;
  final Color accent;
  @override
  void paint(Canvas canvas, Size size) =>
      paintQr(canvas, data, Offset.zero & size, accent);
  @override
  bool shouldRepaint(_QrPainter old) =>
      old.data != data || old.accent != accent;
}

// MARK: 分享圖片

/// 分享圖片和連結文字（系統分享選單）
Future<void> shareCard(
  BuildContext context, {
  required String title,
  required String code,
  required String link,
  required String hint,
  required String text,
}) async {
  final box = context.findRenderObject() as RenderBox?;
  try {
    final f = await renderStory(
      context,
      InviteCard(title: title, code: code, link: link, hint: hint),
      'juango-$code',
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'image/png')],
        text: text.isEmpty ? null : text,
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  } catch (e) {
    if (context.mounted)
      await showAlert(context, '無法分享', message: serverMessage(e));
  }
}

/// Meta App ID（developers.facebook.com 建立的 App），ADD_TO_STORY 要帶。開不起來時 Android 依序改用
/// Instagram 自己的「限時動態」分享入口、系統分享選單。iOS 版填在 ios/Info.plist 的 FacebookAppID。
const facebookAppId = '1816801362954680';

const _instagram = MethodChannel('juango/instagram');

/// 把圖片送進 Instagram 限時動態的編輯畫面；做不到就跳系統分享選單。[file] 要在暫存資料夾裡。
/// Instagram 只讓 Meta 的合作夥伴帶可以點的連結，加好友靠圖上的 QR code。
Future<void> sendToStory(BuildContext context, File file) async {
  final box = context.findRenderObject() as RenderBox?;
  final r = Platform.isAndroid
      ? await _instagram.invokeMethod<String>('shareStory', {
          'path': file.path,
          'appId': facebookAppId,
        })
      : 'noEntry';
  if (!context.mounted) return;
  if (r == 'notInstalled') {
    await showAlert(context, '此裝置未安裝 Instagram');
  } else if (r != 'opened') {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }
}

/// 好友代碼／房間代碼的 1080×1920 分享圖，送進限時動態
Future<void> shareToStory(
  BuildContext context, {
  required String title,
  required String code,
  required String link,
  required String hint,
}) async {
  try {
    final f = await renderStory(
      context,
      InviteCard(title: title, code: code, link: link, hint: hint),
      'juango-$code',
    );
    if (context.mounted) await sendToStory(context, f);
  } catch (e) {
    if (context.mounted)
      await showAlert(context, '無法分享', message: serverMessage(e));
  }
}

// MARK: 好友頁

class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key, this.addCode, this.groupCode});

  /// 從群組邀請連結打開：先問再加入
  final String? groupCode;

  /// 從好友連結或 QR code 打開時，自動加這個代碼
  final String? addCode;
  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  final _code = TextEditingController(), _groupText = TextEditingController();
  BattlePlayer? _me;
  bool _meFailed = false;
  List<Friend>? _friends;
  String? _failed;
  bool _busy = false;
  Timer? _refresh;

  String get _clean =>
      _code.text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

  @override
  void initState() {
    super.initState();
    if (!Cloud.shared.signedIn) return;
    unawaited(_load());
    unawaited(_loadMe());
    final add = widget.addCode;
    if (add != null && add.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_add(add)));
    }
    final group = widget.groupCode;
    if (group != null && group.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          showAlert(
            context,
            '加入群組？',
            message: '群組代碼 ${Cloud.pretty(group)}。加入後，成員看得到您的對戰名稱與積分。',
            actions: [
              const AlertAction('取消'),
              AlertAction(
                '加入',
                bold: true,
                onTap: () => unawaited(_join(group)),
              ),
            ],
          ),
        );
      });
    }
    // 好友開房間時「加入房間」要及時出現
    _refresh = Timer.periodic(
      const Duration(seconds: 8),
      (_) => unawaited(_load()),
    );
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _code.dispose();
    _groupText.dispose();
    super.dispose();
  }

  Future<void> _join(String text) async {
    final code = groupCodeIn(text);
    if (code.isEmpty) return;
    final r = await Groups.shared.run(context, 'group_join', {'p_code': code});
    if (!mounted || !r.ok) return;
    _groupText.clear();
    setState(() {});
    final id = r.value;
    if (id is String && Groups.shared.byId(id) != null) {
      unawaited(pushPage(context, GroupPage(id: id)));
    }
  }

  Future<void> _loadMe() async {
    setState(() => _meFailed = false);
    try {
      final m = await Social.me();
      if (mounted) setState(() => _me = m);
    } catch (_) {
      if (mounted) setState(() => _meFailed = true);
    }
  }

  Future<String?> _rename(String name) async {
    try {
      final m = await Social.rename(name);
      if (mounted) setState(() => _me = m);
      return null;
    } catch (e) {
      return serverMessage(e);
    }
  }

  Future<void> _load() async {
    try {
      final f = await Social.friends();
      if (mounted) {
        setState(() {
          _friends = f;
          _failed = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _failed = serverMessage(e));
    }
  }

  Future<void> _add(String code) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final f = await Social.add(code);
      _code.clear();
      await _load();
      if (mounted) await showAlert(context, '已將 ${f.name} 加為好友');
    } catch (e) {
      if (mounted) {
        // 伺服器的訊息可能已經寫了「無法新增好友」，就不要重複
        final m = serverMessage(e);
        await showAlert(context, m.startsWith('無法新增好友') ? m : '無法新增好友：$m');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _hint = '以相機掃描 QR code，\n或於捲字「好友與群組」輸入代碼';

  /// 分享按鈕：跳出面板選分享方式
  Future<void> _share(BuildContext c, String code) => chooseAction(
    context,
    '分享好友代碼',
    actions: [
      AlertAction(
        '複製代碼',
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: code));
          if (mounted) await showAlert(context, '已複製好友代碼');
        },
      ),
      AlertAction(
        '分享連結',
        onTap: () {
          final box = c.findRenderObject() as RenderBox?;
          unawaited(
            SharePlus.instance.share(
              ShareParams(
                text: '加我捲字 JuanGo 好友，一起背單字！\n好友代碼：$code\n${friendLink(code)}',
                sharePositionOrigin: box == null
                    ? null
                    : box.localToGlobal(Offset.zero) & box.size,
              ),
            ),
          );
        },
      ),
      AlertAction(
        '分享 QR code 圖片',
        onTap: () => unawaited(
          shareCard(
            c,
            title: '加我好友',
            code: code,
            link: friendLink(code),
            hint: _hint,
            text: '加我捲字 JuanGo 好友：$code\n${friendLink(code)}',
          ),
        ),
      ),
      AlertAction(
        '分享到 Instagram 限時動態',
        onTap: () => unawaited(
          shareToStory(
            c,
            title: '加我好友',
            code: code,
            link: friendLink(code),
            hint: _hint,
          ),
        ),
      ),
    ],
  );

  /// 點好友：iOS 是長按的選單（沒有取消鈕），這裡用和分享選單相同的底部面板
  void _tapFriend(Friend f) => chooseAction(
    context,
    '${f.name}　${f.tierText}・${f.rating}',
    actions: [
      if (f.room != null)
        AlertAction('加入房間', bold: true, onTap: () => joinRoom(f.room!)),
      AlertAction(
        '刪除好友',
        destructive: true,
        onTap: () => confirmAction(
          context,
          '刪除好友「${f.name}」？',
          message: '對方的好友列表也會移除您。',
          label: '刪除',
          onConfirm: () async {
            final pid = f.pid;
            if (pid == null) return;
            try {
              await Social.remove(pid);
            } catch (e) {
              if (mounted) {
                await showAlert(context, '無法刪除好友', message: serverMessage(e));
              }
            }
            await _load();
          },
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    if (!Cloud.shared.signedIn) {
      return NavPage(
        title: '好友與群組',
        large: true,
        close: widget.addCode != null || widget.groupCode != null,
        slivers: [
          Sec(
            children: [
              NoteRow(
                widget.groupCode == null
                    ? '登入後即可新增好友、查看好友積分榜，並與群組共用單字清單。'
                    : '請先到「我的 › 設定」登入，再打開一次邀請連結加入群組。',
                font: F.sub,
              ),
            ],
          ),
        ],
      );
    }
    final me = _me;
    final pid = me?.pid;
    final code = pid == null ? null : friendCode(pid);
    final friends = _friends;
    return NavPage(
      title: '好友與群組',
      large: true,
      close: widget.addCode != null || widget.groupCode != null,
      slivers: [
        // 個人資料卡：和單字對戰首頁的戰績相同
        Sec(
          children: [
            if (me == null && _meFailed)
              RowTile(
                title: '無法讀取個人資料，請再試一次',
                titleColor: p.accent,
                onTap: () => unawaited(_loadMe()),
              )
            else
              Padding(
                padding: const EdgeInsets.all(16),
                child: me == null
                    ? const SizedBox(
                        height: 96,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        me.name,
                                        style: ts(F.headline, w: w6, c: p.ink),
                                      ),
                                    ),
                                    Semantics(
                                      button: true,
                                      label: '修改對戰名稱',
                                      child: Tap(
                                        onTap: () => presentSheet(
                                          context,
                                          (_) => RenamePage(
                                            name: me.name,
                                            save: _rename,
                                          ),
                                          height:
                                              MediaQuery.sizeOf(context)
                                                  .height *
                                              .5,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Icon(
                                            SFIcons.pencil,
                                            size: 18,
                                            color: p.accent,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                me.tierText,
                                style: ts(F.sub, w: w6, c: p.accent),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${me.rating}',
                            style: ts(44, w: w7, c: p.ink, h: 1.15),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${me.wins} 勝　${me.losses} 敗　${me.draws} 和',
                            style: ts(F.sub, c: p.sec),
                          ),
                        ],
                      ),
              ),
          ],
        ),
        Sec(
          header: '好友積分榜',
          footer: friends == null || friends.isEmpty
              ? null
              : '依單字對戰積分排序。點選好友可加入房間或刪除。',
          children: [
            if (friends == null && _failed == null)
              const Padding(
                padding: EdgeInsets.all(18),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (friends == null || friends.isEmpty)
              NoteRow(_failed ?? '尚無好友。輸入好友代碼即可新增。')
            else
              for (final x in ranked<BattleSide>([?me, ...friends]))
                RankRow(
                  rank: x.rank,
                  side: x.side,
                  me: x.side is! Friend,
                  note: x.side is Friend ? (x.side as Friend).statusText : null,
                  online:
                      x.side is Friend &&
                      ((x.side as Friend).room != null ||
                          (x.side as Friend).status == 'online'),
                  onTap: x.side is Friend
                      ? () => _tapFriend(x.side as Friend)
                      : null,
                ),
          ],
        ),
        Sec(
          header: '群組',
          footer: '與同學、朋友建立群組，查看群組積分榜並共用單字清單。',
          children: [
            RowTile(
              leading: Icon(SFIcons.person3Fill, size: 22, color: p.accent),
              title: '我的群組',
              chevron: true,
              onTap: () => pushPage(context, const GroupsPage()),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _groupText,
                      textCapitalization: TextCapitalization.characters,
                      autocorrect: false,
                      enableSuggestions: false,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (t) => unawaited(_join(t)),
                      style: ts(F.body, c: p.ink),
                      decoration: InputDecoration(
                        hintText: '貼上群組代碼或邀請訊息',
                        hintStyle: ts(F.body, c: p.hint),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  Tap(
                    onTap: _groupText.text.trim().isEmpty
                        ? null
                        : () => unawaited(_join(_groupText.text)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      child: Text('加入群組', style: ts(F.body, c: p.accent)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        // 加好友：輸入朋友的代碼，或把自己的 QR code／代碼分享出去
        Sec(
          header: '加好友',
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _code,
                      textCapitalization: TextCapitalization.characters,
                      autocorrect: false,
                      enableSuggestions: false,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) {
                        if (_clean.length >= 6) unawaited(_add(_clean));
                      },
                      style: ts(F.body, c: p.ink),
                      decoration: InputDecoration(
                        hintText: '輸入朋友的好友代碼',
                        hintStyle: ts(F.body, c: p.hint),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  Tap(
                    onTap: _clean.length >= 6 && !_busy
                        ? () => unawaited(_add(_clean))
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      child: Text('加好友', style: ts(F.body, c: p.accent)),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: code == null
                    ? const SizedBox(
                        height: 120,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : Column(
                        children: [
                          QrView(data: friendLink(code), size: 150),
                          const SizedBox(height: 12),
                          SelectableText(
                            code,
                            style: ts(
                              26,
                              w: w7,
                              c: p.ink,
                              mono: true,
                            ).copyWith(letterSpacing: 3),
                          ),
                        ],
                      ),
              ),
            ),
            if (code != null)
              Builder(
                builder: (c) => RowTile(
                  leading: Icon(
                    SFIcons.squareArrowUp,
                    size: 21,
                    color: p.accent,
                  ),
                  title: '分享我的好友代碼',
                  titleColor: p.accent,
                  onTap: () => unawaited(_share(c, code)),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// MARK: 公開房間

class PublicRoomsPage extends StatefulWidget {
  const PublicRoomsPage({super.key});
  @override
  State<PublicRoomsPage> createState() => _PublicRoomsPageState();
}

class _PublicRoomsPageState extends State<PublicRoomsPage> {
  List<PublicRoom>? _rooms;
  String? _failed;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _refresh = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_load()),
    );
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Social.publicRooms();
      if (mounted) {
        setState(() {
          _rooms = r;
          _failed = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _failed = serverMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final rooms = _rooms;
    return NavPage(
      title: '公開房間',
      large: true,
      slivers: [
        Sec(
          footer: rooms == null || rooms.isEmpty ? null : '房間對戰不影響積分。',
          children: [
            if (rooms == null && _failed == null)
              const Padding(
                padding: EdgeInsets.all(18),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (rooms == null || rooms.isEmpty)
              NoteRow(_failed ?? '目前沒有公開房間。'),
            for (final r in rooms ?? const <PublicRoom>[])
              RowTile(
                title: r.name,
                subtitle: '${r.tierText}・${r.rating}',
                trailing: Text(
                  '加入',
                  style: ts(F.body, w: w6, c: p.accent),
                ),
                onTap: () => Navigator.of(context).pop(r.code),
              ),
          ],
        ),
      ],
    );
  }
}
