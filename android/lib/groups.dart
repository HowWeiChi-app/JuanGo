// 群組：積分榜和共同清單（伺服器端在 supabase/48_群組.sql）。和 iPhone 版 Groups.swift 相同。

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'add_ways.dart';
import 'battle.dart' show BattleSide;
import 'cloud.dart';
import 'dev_demo.dart';
import 'dictionary.dart';
import 'friends.dart' show QrView, RankRow, groupLink, ranked;
import 'models.dart';
import 'sf_icons.dart';
import 'sheets.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

// MARK: 傳給別人的單字（群組共同清單、課本投稿共用）

/// 只有單字、詞性、中文：不含例句、課文和學習進度
class SharedWord {
  const SharedWord(this.w, this.pos, this.zh);
  factory SharedWord.of(Word w) => SharedWord(w.term, w.pos, w.meanings);
  factory SharedWord.fromJson(Map<String, dynamic> j) => SharedWord(
    j['w'] as String,
    j['pos'] as String? ?? '',
    (j['zh'] as List?)?.cast<String>() ?? const [],
  );
  final String w, pos;
  final List<String> zh;

  Map<String, dynamic> toJson() => {'w': w, 'pos': pos, 'zh': zh};

  /// 做成和分享清單同一種檔案，加入時走同一套上限和合併規則
  static BackupFile file(String name, List<SharedWord> words) =>
      AppStore.parseMap({
        'app': 'JuanGo',
        'format': 1,
        'kind': 'list',
        'words': [
          for (final x in words)
            <String, dynamic>{
              'term': x.w,
              if (x.pos.isNotEmpty) 'pos': x.pos,
              if (x.zh.isNotEmpty) 'meanings': x.zh,
            },
        ],
        'lists': [
          {
            'name': name,
            'terms': [for (final x in words) x.w],
          },
        ],
      });
}

/// 一列單字：英文、詞性、中文
class SharedWordRow extends StatelessWidget {
  const SharedWordRow(this.word, {super.key, this.trailing, this.onTap});
  final SharedWord word;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => RowTile(
    title: word.w,
    subtitle: word.pos.isEmpty && word.zh.isEmpty
        ? null
        : '${word.pos} ${word.zh.join('・')}'.trim(),
    trailing: trailing,
    onTap: onTap,
  );
}

/// 選自己的哪個清單（我的單字，或其中一個清單）。
/// [quickList]：多一區「立即加入」，當場加的單字放進這個名稱的清單，加完直接選它；沒加任何字就不留下空清單
Future<void> pickOwnWords(
  BuildContext c,
  String title,
  void Function(String name, List<SharedWord> words) onPick, {
  String? quickList,
}) async {
  await presentSheet(c, (_) => _OwnWordsPage(title, onPick, quickList));
  final store = AppStore.shared;
  for (final l in [...store.lists]) {
    if (l.name == quickList && store.wordsIn(l).isEmpty) store.deleteList(l);
  }
}

class _OwnWordsPage extends StatefulWidget {
  const _OwnWordsPage(this.title, this.onPick, this.quickList);
  final String title;
  final void Function(String name, List<SharedWord> words) onPick;
  final String? quickList;
  @override
  State<_OwnWordsPage> createState() => _OwnWordsPageState();
}

class _OwnWordsPageState extends State<_OwnWordsPage> with AddWays {
  final _store = AppStore.shared;

  WordList? get _quick =>
      _store.lists.where((l) => l.name == widget.quickList).firstOrNull;

  /// 真的要加的時候才建清單
  @override
  WordList? get addTo => _quick ?? _store.createList(widget.quickList!);

  void _pick(String name, List<Word> words) {
    Navigator.of(context).pop();
    widget.onPick(name, [for (final w in words) SharedWord.of(w)]);
  }

  void _type() => promptText(
    context,
    '輸入單字',
    hint: '英文單字或片語',
    confirm: '查詢',
    valid: (t) => RegExp('^[A-Za-z]').hasMatch(t.trim()),
    onDone: (t) {
      final term = t.trim().toLowerCase();
      // 字庫已有的字：確認頁只會出現「取消加入」，所以直接放進清單
      if (_store.word(term) case final w?) {
        _store
          ..file(w, addTo)
          ..save();
      } else {
        showWordConfirm(context, term, destination: addTo, onAdded: (_) {});
      }
    },
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final p = Palette.of(context);
      final quick = _quick;
      final added = quick == null ? const <Word>[] : _store.wordsIn(quick);
      Widget row(IconData icon, String name, List<Word> words, [String? sub]) =>
          RowTile(
            leading: Icon(icon, size: 22, color: p.accent),
            title: name,
            subtitle: sub,
            value: '${words.length}',
            onTap: words.isEmpty ? null : () => _pick(name, words),
          );
      final page = NavPage(
        title: widget.title,
        large: true,
        close: true,
        slivers: [
          if (added.isNotEmpty)
            Sec(
              footer: '已存入清單「${quick!.name}」。可以繼續加入，完成後再投稿。',
              children: [
                RowTile(
                  leading: Icon(
                    SFIcons.checkmarkCircleFill,
                    size: 22,
                    color: p.accent,
                  ),
                  title: '投稿剛加入的 ${added.length} 個單字',
                  titleStyle: ts(F.headline, w: w6, c: p.accent),
                  chevron: true,
                  onTap: () => _pick(quick.name, added),
                ),
              ],
            ),
          if (widget.quickList != null)
            Sec(
              header: '立即加入',
              children: [
                RowTile(
                  leading: Icon(SFIcons.pencil, size: 22, color: p.accent),
                  title: '輸入單字',
                  onTap: _type,
                ),
                ...addWays(p),
              ],
            ),
          Sec(
            header: widget.quickList == null ? null : '從字庫選擇',
            children: [
              row(SFIcons.trayFullFill, '我的單字', [
                for (final w in _store.words)
                  if (w.inMyWords) w,
              ]),
              for (final l in _store.lists)
                if (added.isEmpty ? l.name != widget.quickList : l != quick)
                  row(
                    SFIcons.listBulletRectangle,
                    l.name,
                    _store.wordsIn(l),
                    l.folder.isEmpty ? null : FolderPath.display(l.folder),
                  ),
            ],
          ),
        ],
      );
      return Stack(children: [page, if (reading) const BusyOverlay('正在辨識文字…')]);
    },
  );
}

// MARK: 資料

class GroupMember extends BattleSide {
  GroupMember(super.j)
    : owner = j['owner'] as bool? ?? false,
      me = j['me'] as bool? ?? false;
  final bool owner, me;
}

class GroupList {
  GroupList(Map<String, dynamic> j)
    : id = j['id'] as int,
      name = j['name'] as String,
      count = j['count'] as int? ?? 0;
  final int id, count;
  final String name;
}

class Group {
  Group(Map<String, dynamic> j)
    : id = j['id'] as String,
      name = j['name'] as String,
      code = j['code'] as String,
      owner = j['owner'] as bool? ?? false,
      members = [
        for (final m in j['members'] as List? ?? const [])
          GroupMember(m as Map<String, dynamic>),
      ],
      lists = [
        for (final l in j['lists'] as List? ?? const [])
          GroupList(l as Map<String, dynamic>),
      ];
  final String id, name, code;

  /// 自己是不是管理者
  final bool owner;
  final List<GroupMember> members;
  final List<GroupList> lists;
}

/// 我的群組。每個動作做完都重讀一次，畫面和伺服器一致
class Groups extends ChangeNotifier {
  Groups._();
  static final shared = Groups._();

  List<Group>? all;
  String? failed;

  Group? byId(String id) => all?.where((g) => g.id == id).firstOrNull;

  /// 換帳號時清掉上一個人的
  String? _account;

  static Future<Object?> _rpc(
    String name, [
    Map<String, dynamic>? args,
  ]) async =>
      devDemo(name) ??
      await Cloud.shared.rpc(
        name,
        args ?? const {},
        const Duration(seconds: 15),
      );

  Future<void> load() async {
    final account = Cloud.shared.session?.email;
    if (account != _account) {
      _account = account;
      all = failed = null;
    }
    if (!Cloud.shared.signedIn) return;
    try {
      final j = await _rpc('group_mine');
      all = [
        for (final g in j as List? ?? const [])
          Group(g as Map<String, dynamic>),
      ];
      failed = null;
    } catch (e) {
      failed = serverMessage(e);
    }
    notifyListeners();
  }

  /// 做一件事再重讀；失敗時跳出原因。成功回傳伺服器的結果
  Future<({bool ok, Object? value})> run(
    BuildContext c,
    String name, [
    Map<String, dynamic>? args,
  ]) async {
    try {
      final v = await _rpc(name, args);
      await load();
      return (ok: true, value: v);
    } catch (e) {
      if (c.mounted) await showAlert(c, '無法完成', message: serverMessage(e));
      return (ok: false, value: null);
    }
  }

  static Future<List<SharedWord>> words(int list) async {
    final j = await _rpc('group_list_words', {'p_list': list});
    return [
      for (final x in j as List? ?? const [])
        SharedWord.fromJson(x as Map<String, dynamic>),
    ];
  }

  @visibleForTesting
  void seed(List<Group>? groups) {
    all = groups;
    notifyListeners();
  }
}

Widget _loading() => const Padding(
  padding: EdgeInsets.all(18),
  child: Center(child: CircularProgressIndicator()),
);

Widget _note(Palette p, String text) => NoteRow(text);

/// 貼上整段邀請訊息、連結或只有代碼都可以。群組代碼 8 碼、沒有 0 1 I L O。和 iOS 的 BattleLink.groupCode 相同
String groupCodeIn(String text) {
  final t = text.toUpperCase();
  const a = '[2-9A-HJKMNP-Z]';
  for (final pattern in [
    '(?<=GROUP/)$a{8}',
    '(?<![A-Z0-9])$a{4}-?$a{4}(?![A-Z0-9])',
  ]) {
    final m = RegExp(pattern).firstMatch(t);
    if (m != null) return m[0]!;
  }
  return t.trim();
}

// MARK: 我的群組

class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key});
  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  final _groups = Groups.shared;

  @override
  void initState() {
    super.initState();
    unawaited(_groups.load());
  }

  /// 建立或加入之後直接打開那個群組
  Future<void> _enter(String name, Map<String, dynamic> args) async {
    final r = await _groups.run(context, name, args);
    final id = r.value;
    if (mounted && id is String && _groups.byId(id) != null) {
      unawaited(pushPage(context, GroupPage(id: id)));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _groups,
    builder: (context, _) {
      final p = Palette.of(context);
      final all = _groups.all;
      return NavPage(
        title: '我的群組',
        large: true,
        slivers: [
          Sec(
            children: [
              RowTile(
                leading: Icon(
                  SFIcons.plusCircleFill,
                  size: 23,
                  color: p.accent,
                ),
                title: '建立群組',
                titleStyle: ts(F.headline, w: w6, c: p.accent),
                onTap: () => promptText(
                  context,
                  '建立群組',
                  hint: '群組名稱，例如「二年三班」',
                  confirm: '建立',
                  valid: (t) =>
                      t.trim().isNotEmpty && t.trim().characters.length <= 30,
                  onDone: (t) =>
                      unawaited(_enter('group_create', {'p_name': t.trim()})),
                ),
              ),
              RowTile(
                leading: Icon(SFIcons.number, size: 21, color: p.accent),
                title: '輸入群組代碼',
                onTap: () => promptText(
                  context,
                  '輸入群組代碼',
                  hint: '例如 K7Q3-P9XM',
                  message: '向群組成員索取代碼，或直接貼上邀請訊息。',
                  confirm: '加入',
                  valid: (t) => t.trim().isNotEmpty,
                  onDone: (t) => unawaited(
                    _enter('group_join', {'p_code': groupCodeIn(t)}),
                  ),
                ),
              ),
            ],
          ),
          Sec(
            header: '群組',
            children: [
              if (all == null && _groups.failed == null)
                _loading()
              else if (all == null || all.isEmpty)
                _note(p, all == null ? _groups.failed! : '尚未加入任何群組。')
              else
                for (final g in all)
                  RowTile(
                    leading: Icon(
                      SFIcons.person3Fill,
                      size: 22,
                      color: p.accent,
                    ),
                    title: g.name,
                    subtitle: '${g.members.length} 人・${g.lists.length} 個共同清單',
                    chevron: true,
                    onTap: () => pushPage(context, GroupPage(id: g.id)),
                  ),
            ],
          ),
        ],
      );
    },
  );
}

// MARK: 一個群組

class GroupPage extends StatefulWidget {
  const GroupPage({super.key, required this.id});
  final String id;
  @override
  State<GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<GroupPage> {
  final _groups = Groups.shared;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    // 其他人加入或改清單時，開著的畫面也跟著更新
    _refresh = Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(_groups.load()),
    );
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  void _share(BuildContext c, Group g) {
    final code = Cloud.pretty(g.code);
    final box = c.findRenderObject() as RenderBox?;
    unawaited(
      SharePlus.instance.share(
        ShareParams(
          text:
              '加入我的捲字 JuanGo 群組「${g.name}」\n群組代碼：$code\n${groupLink(g.code)}\n連結打不開的話，到捲字「好友與群組」貼上代碼。',
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      ),
    );
  }

  Future<void> _leave(Group g) async {
    final r = await _groups.run(context, 'group_leave', {'p_group': g.id});
    if (r.ok && mounted) Navigator.of(context).pop();
  }

  void _newList(Group g) => chooseAction(
    context,
    '新增共同清單',
    message: '群組成員都能看到清單，並可加入或移除單字。',
    actions: [
      AlertAction(
        '從我的清單複製',
        onTap: () => unawaited(
          pickOwnWords(
            context,
            '選擇要共用的清單',
            (name, words) => unawaited(
              _groups.run(context, 'group_list_add', {
                'p_group': g.id,
                'p_name': name,
                'p_words': words,
              }),
            ),
          ),
        ),
      ),
      AlertAction(
        '建立空白清單',
        onTap: () => unawaited(
          promptText(
            context,
            '建立共同清單',
            hint: '清單名稱',
            confirm: '建立',
            valid: (t) =>
                t.trim().isNotEmpty && !g.lists.any((l) => l.name == t.trim()),
            onDone: (t) => unawaited(
              _groups.run(context, 'group_list_add', {
                'p_group': g.id,
                'p_name': t.trim(),
              }),
            ),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _groups,
    builder: (context, _) {
      final p = Palette.of(context);
      final g = _groups.byId(widget.id);
      if (g == null) {
        return NavPage(
          title: '群組',
          large: true,
          slivers: [
            Sec(children: [_note(p, '您已不在此群組。')]),
          ],
        );
      }
      return NavPage(
        title: g.name,
        large: true,
        slivers: [
          Sec(
            footer: '掃描 QR code、點邀請連結或輸入代碼，即可加入此群組。',
            children: [
              RowTile(
                title: '群組代碼',
                trailing: Text(
                  Cloud.pretty(g.code),
                  style: ts(F.body, w: w6, c: p.ink, mono: true),
                ),
                onTap: () async {
                  await Clipboard.setData(
                    ClipboardData(text: Cloud.pretty(g.code)),
                  );
                  if (context.mounted) await showAlert(context, '已拷貝群組代碼');
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: QrView(data: groupLink(g.code), size: 150),
                ),
              ),
              Builder(
                builder: (c) => RowTile(
                  leading: Icon(
                    SFIcons.squareArrowUp,
                    size: 21,
                    color: p.accent,
                  ),
                  title: '邀請成員',
                  titleColor: p.accent,
                  onTap: () => _share(c, g),
                ),
              ),
            ],
          ),
          Sec(
            header: '共同清單',
            footer: '群組成員都能加入或移除單字；存到「我的單字」後才會排入複習。',
            children: [
              for (final l in g.lists)
                SwipeRow(
                  actions: [
                    SwipeAction(
                      '刪除',
                      SFIcons.trash,
                      p.destructive,
                      () => confirmAction(
                        context,
                        '刪除共同清單「${l.name}」？',
                        message: '所有成員都將無法再看到此清單，已存到自己字庫的單字不受影響。',
                        label: '刪除',
                        onConfirm: () => unawaited(
                          _groups.run(context, 'group_list_remove', {
                            'p_list': l.id,
                          }),
                        ),
                      ),
                    ),
                  ],
                  child: RowTile(
                    leading: Icon(
                      SFIcons.listBulletRectangle,
                      size: 22,
                      color: p.accent,
                    ),
                    title: l.name,
                    value: '${l.count}',
                    chevron: true,
                    onTap: () => pushPage(
                      context,
                      GroupListPage(group: g.id, list: l.id, name: l.name),
                    ),
                  ),
                ),
              RowTile(
                leading: Icon(
                  SFIcons.plusCircleFill,
                  size: 23,
                  color: p.accent,
                ),
                title: '新增共同清單',
                titleColor: p.accent,
                onTap: () => _newList(g),
              ),
            ],
          ),
          Sec(
            header: '群組積分榜・${g.members.length} 人',
            footer: g.owner ? '依單字對戰積分排序。點選成員可請他離開群組。' : '依單字對戰積分排序。',
            children: [
              for (final x in ranked(g.members))
                RankRow(
                  rank: x.rank,
                  side: x.side,
                  me: x.side.me,
                  note: x.side.owner ? '管理者' : null,
                  onTap: g.owner && !x.side.me && x.side.pid != null
                      ? () => confirmAction(
                          context,
                          '請 ${x.side.name} 離開群組？',
                          message: '群組代碼會一併更換，對方無法再以舊代碼加入。',
                          label: '請他離開',
                          onConfirm: () => unawaited(
                            _groups.run(context, 'group_kick', {
                              'p_group': g.id,
                              'p_pid': x.side.pid,
                            }),
                          ),
                        )
                      : null,
                ),
            ],
          ),
          Sec(
            children: [
              if (g.owner)
                RowTile(
                  title: '重新命名',
                  titleColor: p.accent,
                  onTap: () => promptText(
                    context,
                    '重新命名群組',
                    hint: '群組名稱',
                    initial: g.name,
                    confirm: '儲存',
                    valid: (t) =>
                        t.trim().isNotEmpty && t.trim().characters.length <= 30,
                    onDone: (t) => unawaited(
                      _groups.run(context, 'group_rename', {
                        'p_group': g.id,
                        'p_name': t.trim(),
                      }),
                    ),
                  ),
                ),
              RowTile(
                title: '離開群組',
                titleColor: p.destructive,
                onTap: () => confirmAction(
                  context,
                  '離開「${g.name}」？',
                  message: g.members.length == 1
                      ? '您是最後一位成員，離開後群組和共同清單將一併刪除。'
                      : '已存到自己字庫的單字不受影響。',
                  label: '離開',
                  onConfirm: () => unawaited(_leave(g)),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

// MARK: 共同清單

class GroupListPage extends StatefulWidget {
  const GroupListPage({
    super.key,
    required this.group,
    required this.list,
    required this.name,
  });
  final String group, name;
  final int list;
  @override
  State<GroupListPage> createState() => _GroupListPageState();
}

class _GroupListPageState extends State<GroupListPage> {
  List<SharedWord>? _words;
  String? _failed;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final w = await Groups.words(widget.list);
      if (mounted) {
        setState(() {
          _words = w;
          _failed = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _failed = serverMessage(e));
    }
  }

  Future<void> _change(String name, Map<String, dynamic> args) async {
    final r = await Groups.shared.run(context, name, {
      'p_list': widget.list,
      ...args,
    });
    if (r.ok) await _load();
    if (r.value case final int n when mounted) {
      await showAlert(context, n == 0 ? '這些單字都已在共同清單' : '已加入 $n 個單字');
    }
  }

  void _addWords() => chooseAction(
    context,
    '加入單字到「${widget.name}」',
    actions: [
      AlertAction(
        '從我的清單加入',
        onTap: () => unawaited(
          pickOwnWords(
            context,
            '選擇要加入的清單',
            (_, words) =>
                unawaited(_change('group_words_add', {'p_words': words})),
          ),
        ),
      ),
      AlertAction(
        '輸入一個單字',
        onTap: () => unawaited(
          promptText(
            context,
            '加入單字',
            hint: '英文單字或片語',
            confirm: '加入',
            valid: (t) => RegExp('^[A-Za-z]').hasMatch(t.trim()),
            onDone: (t) {
              final e = AppStore.shared.word(t.trim().toLowerCase());
              final d = Dict.lookup(t.trim());
              unawaited(
                _change('group_words_add', {
                  'p_words': [
                    if (e != null)
                      SharedWord.of(e)
                    else if (d != null)
                      SharedWord(d.w, d.pos, d.zh)
                    else
                      SharedWord(t.trim(), '', const []),
                  ],
                }),
              );
            },
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final words = _words;
    return NavPage(
      title: widget.name,
      large: true,
      actions: [
        BarIcon(
          icon: SFIcons.plus,
          label: '加入單字',
          color: p.accent,
          onTap: _addWords,
        ),
      ],
      slivers: [
        if (words != null && words.isNotEmpty)
          Sec(
            footer: '將加入「我的單字」與同名清單，進度只屬於您。',
            children: [
              RowTile(
                leading: Icon(SFIcons.plusCircle, size: 22, color: p.accent),
                title: '存到我的字庫（${words.length} 個）',
                titleColor: p.accent,
                onTap: () => unawaited(
                  confirmImport(
                    context,
                    SharedWord.file(widget.name, words),
                    (m) => unawaited(showAlert(context, m)),
                  ),
                ),
              ),
            ],
          ),
        if (words == null || words.isEmpty)
          Sec(
            children: [
              if (words == null && _failed == null)
                _loading()
              else
                _note(p, words == null ? _failed! : '尚無單字。點選右上角「＋」加入。'),
            ],
          )
        else
          Sec(
            header: '單字',
            count: words.length,
            builder: (_, i) => SwipeRow(
              actions: [
                SwipeAction(
                  '移除',
                  SFIcons.trash,
                  p.destructive,
                  () => unawaited(
                    _change('group_words_remove', {
                      'p_terms': [words[i].w],
                    }),
                  ),
                ),
              ],
              child: SharedWordRow(
                words[i],
                onTap: () => showWordConfirm(context, words[i].w),
              ),
            ),
          ),
      ],
    );
  }
}
