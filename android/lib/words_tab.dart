// 字庫：全部單字、清單、內建字庫，以及單字頁。排版照 iOS 版 WordsTab。

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'ink.dart';
import 'cloud.dart';
import 'cloud_ai.dart';
import 'dictionary.dart';
import 'duplicates.dart';
import 'exam.dart';
import 'folders.dart';
import 'models.dart';
import 'services.dart';
import 'settings.dart';
import 'sheets.dart';
import 'store.dart';
import 'textbook.dart';
import 'textbook_pages.dart';
import 'study_flow.dart';
import 'theme.dart';
import 'widgets.dart';
import 'word_families.dart';
import 'word_quota.dart';
import 'word_report.dart';
import 'squircle.dart';
import 'sf_icons.dart';

AppStore get _store => AppStore.shared;

enum WordSort {
  byList('依清單'),
  newest('最新加入'),
  oldest('最早加入'),
  alpha('A → Z'),
  level('熟練度'),
  due('下次複習');

  const WordSort(this.label);
  final String label;
}

Future<void> shareJson(Map<String, dynamic> data) async {
  final file = await _store.writeShareFile(data);
  await SharePlus.instance.share(
    ShareParams(files: [XFile(file.path, mimeType: 'application/json')]),
  );
}

class WordsTab extends StatefulWidget {
  const WordsTab({super.key});
  @override
  State<WordsTab> createState() => _WordsTabState();
}

class _WordsTabState extends State<WordsTab> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  int _segment = 0;
  WordSort get _sort =>
      WordSort.values.asNameMap()[AppSettings.shared.wordSort] ??
      WordSort.byList;
  bool _selecting = false;
  final _selection = <String>{};

  String get _q => _search.text;

  @override
  void initState() {
    super.initState();
    // 先讀好課文書架，切到「課文」時才不會先閃一下空的
    unawaited(Shelf.shared.load());
    // 搜尋框有焦點時，右邊出現 ×（和 iOS 一樣），點了收鍵盤並清空
    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  List<Word> _filtered() {
    var ws = _store.wordList;
    if (_q.isNotEmpty) {
      // 打的每個字都要出現，順序不拘："keep alive" 找得到 "keep sth alive"
      final parts = _q
          .replaceAll('’', "'")
          .toLowerCase()
          .split(' ')
          .where((s) => s.isNotEmpty)
          .toList();
      ws = ws.where((w) {
        final term = w.term.replaceAll('’', "'").toLowerCase();
        return parts.every(
          (p) => term.contains(p) || w.meanings.any((m) => m.contains(p)),
        );
      }).toList();
    }
    int byTerm(Word a, Word b) =>
        a.term.toLowerCase().compareTo(b.term.toLowerCase());
    final far = DateTime(1970);
    ws.sort(switch (_sort) {
      WordSort.byList ||
      WordSort.newest => (a, b) => b.addedAt.compareTo(a.addedAt),
      WordSort.oldest => (a, b) => a.addedAt.compareTo(b.addedAt),
      WordSort.alpha => byTerm,
      WordSort.level => (
        a,
        b,
      ) => a.srsLevel != b.srsLevel ? a.srsLevel - b.srsLevel : byTerm(a, b),
      WordSort.due => (a, b) {
        if (a.isNew != b.isNew) return a.isNew ? 1 : -1;
        final c = (a.dueDate ?? far).compareTo(b.dueDate ?? far);
        return c != 0 ? c : byTerm(a, b);
      },
    });
    return ws;
  }

  String _dayLabel(DateTime d) {
    final today = startOfDay(DateTime.now());
    if (d == today) return '今天';
    if (d == addDays(today, -1)) return '昨天';
    return monthDay(d);
  }

  void _toggleSel(Word w) => setState(
    () => _selection.contains(w.term)
        ? _selection.remove(w.term)
        : _selection.add(w.term),
  );

  List<Word> get _selected =>
      _selection.map(_store.word).whereType<Word>().toList();

  void _endSelection() => setState(() {
    _selecting = false;
    _selection.clear();
  });

  /// [sub]：同字族裡縮排在原字下面的字
  Widget _row(Palette p, Word w, [bool sub = false]) {
    final on = _selection.contains(w.term);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          if (_selecting) ...[
            Icon(
              on ? SFIcons.checkmarkCircleFill : SFIcons.circle,
              size: 23,
              color: on ? p.accent : p.sec,
            ),
            const SizedBox(width: 10),
          ],
          if (sub) ...[_familyMark(p), const SizedBox(width: 10)],
          Column(
            children: [
              for (var k = 5; k >= 1; k--)
                Container(
                  width: 4,
                  height: 5,
                  margin: const EdgeInsets.symmetric(vertical: 1),
                  decoration: ShapeDecoration(
                    color: k <= w.srsLevel
                        ? p.accent
                        : p.sec.withValues(alpha: .18),
                    shape: SquircleBorder(radius: 1, side: BorderSide.none),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        w.term,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ts(F.headline, w: w7),
                      ),
                    ),
                    if (w.pos.trim().isNotEmpty) ...[
                      const SizedBox(width: 6),
                      PosChip(text: w.pos),
                    ],
                  ],
                ),
                if (AppSettings.shared.listShowMeaning) ...[
                  const SizedBox(height: 2),
                  Text(
                    w.meaningLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(F.sub, c: p.sec),
                  ),
                ],
              ],
            ),
          ),
          if (w.favorite) ...[
            Icon(
              SFIcons.heartFill,
              size: 13,
              color: p.accent,
              semanticLabel: '喜歡',
            ),
            const SizedBox(width: 8),
          ],
          Text(
            _sort == WordSort.due && !w.isNew
                ? (w.dueDate == null ? '已到期' : dueText(w.dueDate!))
                : levelName(w.srsLevel),
            style: ts(F.cap, w: w6, c: p.sec),
          ),
          if (!_selecting) ...[
            const SizedBox(width: 4),
            Icon(SFIcons.chevronRight, size: 17, color: p.ter),
          ],
        ],
      ),
    );
    final tap = Builder(
      builder: (bc) => Tap(
        dim: false,
        onTap: _selecting
            ? () => _toggleSel(w)
            : () => pushPage(context, WordDetailPage(word: w)),
        // iOS 的 appContextMenu：按住出現喜歡、念出來、刪除
        onLongPress: _selecting
            ? null
            : () => showAppMenu(bc, [
                MenuEntry(
                  w.favorite ? '取消喜歡' : '喜歡',
                  icon: w.favorite ? CupertinoIcons.heart_slash : SFIcons.heart,
                  onTap: () => _store.toggleFavorite(w),
                ),
                MenuEntry(
                  '念出來',
                  icon: CupertinoIcons.speaker_2,
                  onTap: () => Speech.say(w.term),
                ),
                MenuEntry(
                  '刪除',
                  icon: SFIcons.trash,
                  destructive: true,
                  onTap: () => _store.remove(w),
                ),
              ]),
        child: content,
      ),
    );
    if (_selecting) return tap;
    // iOS 的 SwipeToDeleteRow 只露出刪除
    return SwipeRow(
      key: ValueKey(w.term),
      actions: [
        SwipeAction('刪除', SFIcons.trash, p.againInk, () => _store.remove(w)),
      ],
      child: tap,
    );
  }

  List<Widget> _allWords(Palette p) {
    if (_store.words.isEmpty) {
      return const [
        SliverToBoxAdapter(
          child: EmptyState(
            '尚無單字',
            icon: SFIcons.booksVertical,
            message: '請至「新增」或「探索」收集第一個單字。',
          ),
        ),
      ];
    }
    final dups = _q.isEmpty && !_selecting
        ? _duplicates()
        : const <Duplicate>[];
    return [if (dups.isNotEmpty) _duplicateNotice(p, dups), ..._sortedWords(p)];
  }

  /// 每個字都要查字典，字數或「不用」的名單沒變就用上次的
  String? _dupKey;
  List<Duplicate> _dups = const [];
  List<Duplicate> _duplicates() {
    final key =
        '${_store.words.length}|${AppSettings.shared.dismissedDuplicates.length}';
    if (key != _dupKey) {
      _dupKey = key;
      _dups = Duplicates.scan(_store);
    }
    return _dups;
  }

  Widget _duplicateNotice(Palette p, List<Duplicate> dups) => Sec(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(CupertinoIcons.doc_on_doc, size: 20, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${dups.length} 個因掃描時與音標相連而重複的單字',
                    style: ts(F.headline, w: w6, c: p.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final d in dups)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '${d.junk.term} → ${d.keep.term}',
                  style: ts(F.sub, c: p.sec),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                PillButton(
                  label: '不用',
                  fill: p.card,
                  fg: p.accent,
                  height: 44,
                  width: 90,
                  onTap: () => setState(() => Duplicates.dismiss(dups)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PillButton(
                    label: '合併至正確的單字',
                    fill: p.accent,
                    fg: p.onAccent,
                    height: 44,
                    onTap: () => confirmAction(
                      context,
                      '合併 ${dups.length} 個重複字？',
                      message: '清單、收藏、中文意思與練習紀錄將移至正確的單字，並刪除與音標相連的項目。',
                      label: '合併並刪除重複的 ${dups.length} 筆',
                      // 確認時重找一次：視窗開著時同步可能換掉了單字
                      onConfirm: () =>
                          Duplicates.merge(_store, Duplicates.scan(_store)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  );

  List<Widget> _sortedWords(Palette p) {
    final ws = _filtered();
    if (ws.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: EmptyState(
            '查無「$_q」',
            icon: SFIcons.search,
            message: '請至「新增」查詢字典單字。',
          ),
        ),
      ];
    }
    // 還沒有清單就照加入的日子分
    if (_sort == WordSort.byList && _store.lists.isNotEmpty) {
      return _byList(p, ws);
    }
    if (![WordSort.byList, WordSort.newest, WordSort.oldest].contains(_sort)) {
      final rows = _sort == WordSort.alpha
          ? WordFamilies.arrange(ws, (w) => w.term)
          : [for (final w in ws) (w, false)];
      return [
        Sec(
          count: rows.length,
          builder: (_, i) => _row(p, rows[i].$1, rows[i].$2),
        ),
      ];
    }
    final byDay = <DateTime, List<Word>>{};
    for (final w in ws) {
      (byDay[startOfDay(w.addedAt)] ??= []).add(w);
    }
    return [
      for (final e in byDay.entries)
        Sec(
          header: _dayLabel(e.key),
          count: e.value.length,
          builder: (_, i) => _row(p, e.value[i]),
        ),
    ];
  }

  /// 照清單收納：資料夾裡的清單在前，沒放進清單的字最後。點標題收合；同時在幾個清單裡的字，每個清單都看得到
  List<Widget> _byList(Palette p, List<Word> ws) {
    final lists = [
      for (final f in [..._store.folderNames, '']) ..._store.listsInFolder(f),
    ];
    final groups = [
      for (final l in lists)
        (
          name: l.name,
          place: FolderPath.display(l.folder),
          icon: SFIcons.listBulletRectangle,
          words: ws.where((w) => w.lists.contains(l.id)).toList(),
        ),
      (
        name: '未放入清單',
        place: '',
        icon: SFIcons.tray,
        words: ws.where((w) => w.lists.isEmpty).toList(),
      ),
    ];
    return [
      for (final g in groups)
        if (g.words.isNotEmpty)
          () {
            final closed =
                _q.isEmpty && AppSettings.shared.closedLists.contains(g.name);
            final rows = WordFamilies.arrange(g.words, (w) => w.term);
            return Sec(
              key: ValueKey('group ${g.name}'),
              count: closed ? 1 : g.words.length + 1,
              builder: (_, i) => i > 0
                  ? _row(p, rows[i - 1].$1, rows[i - 1].$2)
                  : Semantics(
                      expanded: !closed,
                      child: RowTile(
                        leading: Icon(g.icon, size: 22, color: p.accent),
                        title: g.name,
                        titleStyle: ts(F.headline, w: w6),
                        subtitle: g.place.isEmpty ? null : g.place,
                        value: '${g.words.length}',
                        trailing: Icon(
                          closed ? SFIcons.chevronRight : SFIcons.chevronDown,
                          size: 17,
                          color: p.ter,
                        ),
                        onTap: () => AppSettings.shared.update(
                          (x) => x.closedLists.remove(g.name)
                              ? null
                              : x.closedLists.add(g.name),
                        ),
                      ),
                    ),
            );
          }(),
    ];
  }

  bool _matches(String name) {
    final q = _q.trim().toLowerCase();
    return q.isEmpty || name.toLowerCase().contains(q);
  }

  Widget _listLabel(
    Palette p,
    String name,
    IconData icon,
    int n,
    VoidCallback onTap,
  ) => RowTile(
    leading: Icon(icon, size: 22, color: p.accent),
    title: name,
    value: '$n',
    chevron: true,
    onTap: onTap,
  );

  void _open(ListRoute r) => pushPage(context, ListWordsPage(route: r));

  List<Widget> _myLists(Palette p) {
    // 放進資料夾的清單只在資料夾裡看得到；搜尋時全部都找
    final lists = _store.lists
        .where((l) => _q.isEmpty ? l.folder.isEmpty : _matches(l.name))
        .toList();
    return [
      if (_q.isEmpty) ...[const NewItemRows(''), ...folderSection('')],
      Sec(
        header: '清單',
        children: [
          if (_matches('我的單字'))
            _listLabel(
              p,
              '我的單字',
              SFIcons.trayFullFill,
              _store.words.where((w) => w.inMyWords).length,
              () => _open(const ListRoute.myWords()),
            ),
          if (_matches('喜歡'))
            _listLabel(
              p,
              '喜歡',
              SFIcons.heartFill,
              _store.words.where((w) => w.favorite).length,
              () => _open(const ListRoute.favorites()),
            ),
          for (final l in lists) ListTileRow(l, key: ValueKey(l.id)),
        ],
      ),
    ];
  }

  List<Widget> _decks(Palette p) {
    final have = _store.words
        .where((w) => w.inMyWords)
        .map((w) => w.term)
        .toSet();
    Widget link(Deck d) {
      final all = Dict.entriesOfDeck(d);
      final added = have.isEmpty
          ? 0
          : all.where((e) => have.contains(e.w)).length;
      return RowTile(
        titleWidget: Text(d.label, style: ts(F.headline, w: w6)),
        subtitle:
            '${grouped(all.length)} 個單字${added > 0 ? '・已加入 ${grouped(added)}' : ''}・${d.subtitle}',
        subtitleStyle: ts(F.cap, c: p.sec),
        chevron: true,
        onTap: () => _open(ListRoute.deck(d)),
      );
    }

    final exam = Deck.examDecks.where((d) => _matches(d.label)).toList();
    final test = Deck.testDecks.where((d) => _matches(d.label)).toList();
    final lvs = examLevels.where((l) => _matches(levelLabel(l))).toList();
    return [
      if (exam.isNotEmpty)
        Sec(header: '大考詞彙', children: exam.map(link).toList()),
      if (test.isNotEmpty)
        Sec(header: '國中小・檢定考試', children: test.map(link).toList()),
      if (lvs.isNotEmpty)
        Sec(
          header: '依等級',
          children: [
            for (final lv in lvs)
              _listLabel(
                p,
                levelLabel(lv),
                CupertinoIcons.chart_bar_fill,
                Dict.entriesOfLevel(lv).length,
                () => _open(ListRoute.level(lv)),
              ),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([appData, Shelf.shared]),
      builder: (context, _) {
        final n = _selection.length;
        return Stack(
          children: [
            LargePage(
              title: '字庫',
              search: SearchBox(
                controller: _search,
                focus: _searchFocus,
                hint: '搜尋英文或中文',
                onChanged: (_) => setState(() {}),
              ),
              actions: [
                if (_segment == 0)
                  // 右上角同一顆膠囊（照 iOS 的 ownBarItems）：排序從膠囊本身展開成選單，選取切換選取模式
                  MenuBtn(
                    entries: () => [
                      for (final s in WordSort.values)
                        MenuEntry(
                          s.label,
                          checked: s == _sort,
                          onTap: () => AppSettings.shared.update(
                            (x) => x.wordSort = s.name,
                          ),
                        ),
                    ],
                    button: (open) => OwnBar(
                      children: [
                        OwnBarIcon(
                          icon: SFIcons.arrowUpArrowDown,
                          label: '排序',
                          onTap: open,
                          color: Palette.of(context).accent,
                        ),
                        OwnBarIcon(
                          icon: _selecting
                              ? SFIcons.checkmark
                              : SFIcons.checklist,
                          label: _selecting ? '完成' : '選取',
                          color: Palette.of(context).accent,
                          onTap: () => setState(() {
                            _selecting = !_selecting;
                            _selection.clear();
                          }),
                        ),
                      ],
                    ),
                  ),
                if (_segment == 2)
                  OwnBar(
                    children: [
                      OwnBarIcon(
                        icon: SFIcons.plus,
                        label: '新增書籍',
                        onTap: () => addShelfBook(context),
                      ),
                    ],
                  ),
              ],
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(pageX, 0, pageX, 18),
                    child: Segmented<int>(
                      items: [
                        (0, '全部 ${_store.words.length}'),
                        (1, '清單'),
                        (2, '課文'),
                        (3, '內建字庫'),
                      ],
                      value: _segment,
                      onChanged: (v) {
                        setState(() => _segment = v);
                      },
                    ),
                  ),
                ),
                ...switch (_segment) {
                  0 => _allWords(p),
                  1 => _myLists(p),
                  2 => bookshelfCoverSlivers(context),
                  _ => _decks(p),
                },
              ],
            ),
            if (_selecting && n > 0)
              Positioned(
                left: 16,
                right: 16,
                bottom: BottomInset.of(context),
                child: Row(
                  children: [
                    // iOS：兩個按鈕各自依內容寬度，左右貼邊
                    IntrinsicWidth(
                      child: PillButton(
                        label: '加入清單',
                        icon: SFIcons.textBadgePlus,
                        fill: p.card,
                        fg: p.accent,
                        onTap: () => showAddToList(context, (list) {
                          for (final w in _selected) {
                            if (!WordQuota.admit(w)) break;
                            _store.file(w, list);
                          }
                          _store.save();
                          _endSelection();
                        }),
                      ),
                    ),
                    const Spacer(),
                    IntrinsicWidth(
                      child: PillButton(
                        label: '刪除 $n 個',
                        icon: SFIcons.trash,
                        fill: p.card,
                        fg: p.destructive,
                        onTap: () => confirmAction(
                          context,
                          '刪除 $n 個單字？',
                          message: '這些單字的學習進度將一併刪除；每日練習紀錄會保留。',
                          label: '刪除',
                          onConfirm: () {
                            _store.removeAll(_selected);
                            _endSelection();
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

enum RouteKind { myWords, favorites, custom, deck, level }

class ListRoute {
  const ListRoute.myWords() : this._(RouteKind.myWords);
  const ListRoute.favorites() : this._(RouteKind.favorites);
  const ListRoute.custom(WordList l) : this._(RouteKind.custom, list: l);
  const ListRoute.deck(Deck d) : this._(RouteKind.deck, deck: d);
  const ListRoute.level(String lv) : this._(RouteKind.level, level: lv);
  const ListRoute._(this.kind, {this.list, this.deck, this.level});
  final RouteKind kind;
  final WordList? list;
  final Deck? deck;
  final String? level;
}

/// 同字族的延伸字前面的轉折箭頭
Widget _familyMark(Palette p) =>
    Icon(CupertinoIcons.arrow_turn_down_right, size: 16, color: p.ter);

class ListWordsPage extends StatefulWidget {
  const ListWordsPage({super.key, required this.route});
  final ListRoute route;
  @override
  State<ListWordsPage> createState() => _ListWordsPageState();
}

class _ListWordsPageState extends State<ListWordsPage> {
  final _query = TextEditingController();
  bool _onlyNew = false;

  ListRoute get r => widget.route;
  bool get _isDeck => r.kind == RouteKind.deck || r.kind == RouteKind.level;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _sharing = false;

  /// 同一個清單每次分享都用同一個代碼
  String get _shareKey =>
      '${r.kind.name}:${r.list?.id ?? r.deck?.name ?? r.level ?? ''}';

  bool get isCustom => r.kind == RouteKind.custom;

  /// iOS 的分享選項：產生分享代碼（number）、分享成檔案（doc）
  List<MenuEntry> _shareEntries(List<Word> words) => [
    MenuEntry(
      '產生分享代碼',
      icon: CupertinoIcons.number,
      onTap: () {
        if (!Cloud.shared.signedIn) {
          showAlert(
            context,
            '分享清單',
            message: '請先至「設定 › 帳號」登入以產生分享代碼，或改用「分享成檔案」。',
          );
          return;
        }
        showShareHours(context, (h) => unawaited(_shareCode(words, h)));
      },
    ),
    MenuEntry(
      '分享成檔案',
      icon: SFIcons.doc,
      onTap: () => shareJson(_store.listFile(_title, words)),
    ),
  ];

  Future<void> _shareCode(List<Word> words, int hours) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final title = _title;
    try {
      final made = await Cloud.shared.share(
        _store.listFile(title, words),
        _shareKey,
        hours: hours,
      );
      final code = Cloud.pretty(made.code);
      if (!mounted) return;
      showAlert(
        context,
        '已建立分享代碼',
        message:
            '分享代碼：$code\n他人於「新增 › 輸入分享代碼」輸入即可加入此清單（${words.length} 個字）。代碼 ${hoursText(made.hoursLeft)}後失效，再次分享將更新內容並重新計時。',
        actions: [
          AlertAction(
            '拷貝代碼',
            bold: true,
            onTap: () => Clipboard.setData(ClipboardData(text: code)),
          ),
          AlertAction(
            '傳給朋友',
            bold: true,
            onTap: () => SharePlus.instance.share(
              ShareParams(text: '於 JuanGo 輸入分享代碼 $code，加入我的單字清單「$title」'),
            ),
          ),
          const AlertAction('好'),
        ],
      );
    } catch (e) {
      if (mounted) showAlert(context, '分享清單', message: '$e');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  String get _title => switch (r.kind) {
    RouteKind.myWords => '我的單字',
    RouteKind.favorites => '喜歡',
    RouteKind.custom => r.list!.name,
    RouteKind.deck => r.deck!.label,
    RouteKind.level => '大考詞彙${levelLabel(r.level!)}',
  };

  List<DictEntry> _entries() {
    final all = r.kind == RouteKind.deck
        ? Dict.entriesOfDeck(r.deck!)
        : Dict.entriesOfLevel(r.level!);
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all
        .where(
          (e) =>
              e.w.toLowerCase().startsWith(q) || e.zh.any((z) => z.contains(q)),
        )
        .toList();
  }

  List<Word> _routeWords() => switch (r.kind) {
    RouteKind.myWords =>
      _store.words.where((w) => w.inMyWords).toList()
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt)),
    RouteKind.favorites => _store.words.where((w) => w.favorite).toList(),
    RouteKind.custom => _store.wordsIn(
      r.list!,
    )..sort((a, b) => a.term.compareTo(b.term)),
    _ => const [],
  };

  void _removeFromRoute(Word w) {
    switch (r.kind) {
      case RouteKind.myWords:
        _store.unfile(w, null);
      case RouteKind.favorites:
        _store.setFavorite(w, false);
      case RouteKind.custom:
        _store.unfile(w, r.list);
      default:
        break;
    }
    _store.save();
  }

  Widget _termWithPos(String term, String pos) => Row(
    children: [
      Flexible(
        child: Text(
          term,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ts(F.headline, w: w6),
        ),
      ),
      if (pos.trim().isNotEmpty) ...[
        const SizedBox(width: 6),
        PosChip(text: pos),
      ],
    ],
  );

  Widget _entryRow(Palette p, DictEntry e) {
    final saved = _store.word(e.w) != null;
    return RowTile(
      titleWidget: _termWithPos(e.w, e.pos),
      subtitle: e.zh.join('・'),
      subtitleStyle: ts(F.sub, c: p.sec),
      subtitleLines: 2,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            levelLabel(e.lv),
            style: ts(F.cap, w: w7, c: p.sec),
          ),
          const SizedBox(width: 8),
          Tap(
            label: saved ? '已加入我的單字' : '加入我的單字',
            dim: false,
            onTap: () {
              if (!saved) _store.add(e);
            },
            child: Icon(
              saved ? SFIcons.checkmarkCircleFill : SFIcons.plusCircleFill,
              size: 26,
              color: saved ? p.knowInk : p.accent,
            ),
          ),
        ],
      ),
      onTap: () => showWordConfirm(context, e.w),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: appData,
      builder: (context, _) {
        final words = _isDeck ? const <Word>[] : _routeWords();
        // 自己的清單才排在一起；我的單字、喜歡照加入順序
        final rows = r.kind == RouteKind.custom
            ? WordFamilies.arrange(words, (w) => w.term)
            : [for (final w in words) (w, false)];
        var entries = _isDeck ? _entries() : const <DictEntry>[];
        if (_onlyNew) {
          entries = entries.where((e) => _store.word(e.w) == null).toList();
        }
        return Stack(
          children: [
            NavPage(
              title: _title,
              large: true,
              search: _isDeck
                  ? SearchBox(
                      controller: _query,
                      hint: '搜尋英文或中文',
                      onChanged: (_) => setState(() {}),
                    )
                  : null,
              actions: [
                // 同一顆膠囊（照 iOS 的 ownBarItems）：只看未加入、練習、分享清單選單
                if (_isDeck || isCustom || words.isNotEmpty)
                  OwnBar(
                    children: [
                      if (_isDeck)
                        OwnBarIcon(
                          icon: _onlyNew
                              ? SFIcons.lineHorizontal3DecreaseCircleFill
                              : SFIcons.lineHorizontal3DecreaseCircle,
                          label: _onlyNew ? '顯示全部' : '僅顯示未加入',
                          onTap: () => setState(() => _onlyNew = !_onlyNew),
                        ),
                      if (words.isNotEmpty)
                        OwnBarIcon(
                          icon: SFIcons.playFill,
                          label: '練習',
                          onTap: () => startStudy(
                            context,
                            _title,
                            List.of(words)..shuffle(),
                          ),
                        ),
                      if (isCustom || words.isNotEmpty)
                        Builder(
                          builder: (bc) => Tap(
                            dim: false,
                            // iOS：自訂清單是「清單選項」，其他是「分享清單」
                            label: isCustom ? '清單選項' : '分享清單',
                            onTap: () => showAppMenu(bc, [
                              if (isCustom)
                                ...listEditEntries(context, r.list!),
                              if (words.isNotEmpty) ..._shareEntries(words),
                            ]),
                            child: Center(
                              child: Icon(
                                isCustom
                                    ? SFIcons.ellipsisCircle
                                    : SFIcons.squareArrowUp,
                                size: 22,
                                color: Palette.of(bc).accent,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
              slivers: _isDeck
                  ? [
                      if (entries.isEmpty && _onlyNew)
                        SliverToBoxAdapter(
                          child: EmptyState(
                            _query.text.isEmpty ? '此字庫單字已全部加入' : '沒有尚未加入的單字',
                            icon: SFIcons.checkmarkCircle,
                          ),
                        ),
                      if (entries.isNotEmpty)
                        Sec(
                          count: entries.length,
                          builder: (_, i) => _entryRow(p, entries[i]),
                        ),
                    ]
                  : [
                      if (r.kind == RouteKind.myWords && QuotaBanner.showing)
                        const SliverPadding(
                          padding: EdgeInsets.fromLTRB(pageX, 8, pageX, 8),
                          sliver: SliverToBoxAdapter(child: QuotaBanner()),
                        ),
                      if (words.isEmpty)
                        const SliverToBoxAdapter(
                          child: EmptyState('清單內尚無內容', icon: SFIcons.tray),
                        ),
                      if (words.isNotEmpty)
                        Sec(
                          header: r.kind == RouteKind.myWords
                              ? WordQuota.usage(
                                  WordQuota.used(),
                                  unlimited: WordQuota.unlimited,
                                )
                              : null,
                          count: rows.length,
                          builder: (c, i) {
                            final (w, sub) = rows[i];
                            return SwipeRow(
                              key: ValueKey(w.term),
                              actions: [
                                SwipeAction(
                                  '移出清單',
                                  SFIcons.trash,
                                  p.againInk,
                                  () => _removeFromRoute(w),
                                ),
                              ],
                              child: RowTile(
                                leading: sub ? _familyMark(p) : null,
                                titleWidget: _termWithPos(w.term, w.pos),
                                subtitle: w.meaningLine,
                                subtitleStyle: ts(F.sub, c: p.sec),
                                chevron: true,
                                onTap: () =>
                                    pushPage(context, WordDetailPage(word: w)),
                              ),
                            );
                          },
                        ),
                    ],
            ),
            // iOS 的 overlay：分享代碼上傳時顯示「上傳中…」
            if (_sharing)
              Positioned.fill(
                child: AbsorbPointer(child: Center(child: _BusyCard())),
              ),
          ],
        );
      },
    );
  }
}

class _BusyCard extends StatelessWidget {
  const _BusyCard();
  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: inkDecoration(p, fill: p.card, radius: Radii.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: p.accent),
          const SizedBox(height: 12),
          Text('上傳中…', style: ts(F.sub, c: p.ink)),
        ],
      ),
    );
  }
}

// MARK: 單字頁

class WordDetailPage extends StatefulWidget {
  const WordDetailPage({super.key, required this.word, this.inSheet = false});
  final Word word;
  final bool inSheet;
  @override
  State<WordDetailPage> createState() => _WordDetailPageState();
}

class _WordDetailPageState extends State<WordDetailPage> {
  bool _showTranslation = true;
  bool _swapping = false;

  /// 換一句：字典內建的另一句優先，沒有或跟現在一樣再問雲端 AI（依字級、避開舊句）
  Future<void> _swapExample(Word w) async {
    final d = Dict.lookup(w.term);
    if (d != null && d.ex2.isNotEmpty && d.ex2 != w.example) {
      w
        ..example = d.ex2
        ..exampleZh = d.ex2Zh;
      _store.save();
      setState(() {});
      return;
    }
    if (d == null || !CloudAI.available) return;
    setState(() => _swapping = true);
    try {
      final r = await CloudAI.rewrite(d, w.example);
      if (r != null && mounted) {
        w
          ..example = r.en
          ..exampleZh = r.zh;
        _store.save();
      }
    } catch (e) {
      if (mounted) unawaited(showAlert(context, '$e'));
    }
    if (mounted) setState(() => _swapping = false);
  }

  /// 打開時選一次；每次重畫都換的話，字詞會在手指底下跳掉
  late final List<DictEntry> _related = () {
    final lv = cefrToExam[w.cefr] ?? w.cefr;
    final syn = _synonyms.map((e) => e.w).toSet();
    final pool =
        Dict.entriesOfLevel(lv)
            .where(
              (e) =>
                  e.w != w.term &&
                  !syn.contains(e.w) &&
                  _store.word(e.w) == null,
            )
            .toList()
          ..shuffle(rng);
    return pool.take(4).toList();
  }();

  /// 這個字的所有中文意思：自己存的在前，字典的補在後面（同義字配對用）
  List<String> get _wordMeanings => [
    ...w.meanings,
    for (final z in Dict.lookup(w.term)?.zh ?? const <String>[])
      if (!w.meanings.contains(z)) z,
  ];

  List<DictEntry> get _synonyms => Dict.similar(w.term, _wordMeanings, w.pos);

  Word get w => widget.word;

  @override
  void initState() {
    super.initState();
    if (AppSettings.shared.detailSpeaks) Speech.say(w.term);
  }

  List<String>? get _dictMeanings {
    final d = Dict.lookup(w.term);
    if (d == null ||
        d.w.toLowerCase() != w.term.toLowerCase() ||
        d.zh.isEmpty) {
      return null;
    }
    if (d.zh.length == w.meanings.length &&
        List.generate(
          d.zh.length,
          (i) => d.zh[i] == w.meanings[i],
        ).every((b) => b)) {
      return null;
    }
    return d.zh;
  }

  void _edit() {
    final merged = {
      ...w.meanings,
      ...(Dict.lookup(w.term)?.zh ?? const <String>[]),
    }.toList();
    int rank(String m) {
      final i = w.meanings.indexOf(m);
      return i < 0 ? 99 : i;
    }

    merged.sort((a, b) => rank(a) - rank(b));
    final entry = DictEntry(
      w: w.term,
      ipa: w.ipa,
      pos: w.pos,
      zh: merged,
      def: w.definition,
      ex: w.example,
      exZh: w.exampleZh,
      lv: w.cefr,
    );
    showEditWord(context, entry, w.meanings, (e, m) {
      w
        ..ipa = e.ipa
        ..pos = e.pos
        ..meanings = m
        ..definition = e.def
        ..example = e.ex
        ..exampleZh = e.exZh;
      _store.save();
    });
  }

  List<MenuEntry> _more() {
    final dict = _dictMeanings;
    return [
      MenuEntry('編輯詳細資料', icon: SFIcons.squarePencil, onTap: _edit),
      if (dict != null)
        MenuEntry(
          '改用字典的解釋',
          icon: SFIcons.book,
          onTap: () {
            confirmAction(
              context,
              '改用字典的解釋？',
              message: '目前：${w.meanings.join('、')}\n字典：${dict.join('、')}',
              label: '改用',
              destructive: false,
              onConfirm: () {
                w.meanings = List.of(dict);
                _store.save();
              },
            );
          },
        ),
      MenuEntry(
        '重設學習進度',
        icon: SFIcons.arrowCounterclockwise,
        onTap: () {
          confirmAction(
            context,
            '重設「${w.term}」的學習進度？',
            message: '此單字將回到「未學」狀態，之後視為新單字重新練習。',
            label: '重設',
            onConfirm: () {
              w
                ..srsLevel = 0
                ..dueDate = null
                ..reviewCount = 0;
              _store.save();
            },
          );
        },
      ),
      MenuEntry(
        '回報問題',
        icon: SFIcons.exclamationmarkBubble,
        onTap: () => showWordReport(context, w),
      ),
      MenuEntry(
        '刪除單字',
        icon: SFIcons.trash,
        destructive: true,
        onTap: () {
          confirmAction(
            context,
            '刪除「${w.term}」？',
            message: '此單字的學習進度將一併刪除；每日練習紀錄會保留。',
            label: '刪除',
            onConfirm: () {
              Navigator.of(context).pop();
              _store.remove(w);
            },
          );
        },
      ),
    ];
  }

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(t, style: ts(F.sub, w: w7)),
  );

  Widget _wordGrid(
    Palette p,
    String title,
    List<DictEntry> entries, {
    List<String>? matchMeanings,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _title(title),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in entries)
            Tap(
              dim: false,
              onTap: () => showWordConfirm(context, e.w),
              card: (shift) => Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: inkDecoration(
                  p,
                  fill: p.card,
                  radius: Radii.section,
                  shift: shift,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(e.w, style: ts(F.sub, w: w7)),
                              ),
                              if (e.pos.trim().isNotEmpty) ...[
                                const SizedBox(width: 5),
                                PosChip(text: e.pos),
                              ],
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            matchMeanings != null
                                ? Dict.matchingMeaning(e, matchMeanings)
                                : (e.zh.isEmpty ? '' : e.zh.first),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(F.cap, c: p.sec),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Builder(
                      builder: (_) {
                        final added = _store.word(e.w)?.inMyWords ?? false;
                        return Tap(
                          label: added ? '已加入我的單字' : '加入我的單字',
                          dim: false,
                          onTap: () {
                            if (!added) _store.add(e);
                          },
                          child: Icon(
                            added ? SFIcons.checkmark : SFIcons.plus,
                            size: 18,
                            color: added ? p.sec : p.accent,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ],
  );

  Widget _info(Palette p, String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k, style: ts(F.sub)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            v,
            textAlign: TextAlign.right,
            style: ts(F.sub, c: p.sec),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: AppStore.shared,
      builder: (context, _) {
        final lv = cefrToExam[w.cefr] ?? w.cefr;
        final synonyms = _synonyms;
        final lists = _store.lists
            .where((l) => w.lists.contains(l.id))
            .map((l) => l.name)
            .toList();
        final a = w.addedAt;
        const gap = SizedBox(height: 18);
        return NavPage(
          close: widget.inSheet,
          actions: [
            // 同一顆膠囊（照 iOS 的 ownBarItems）：加入清單、喜歡，最後是更多選單
            OwnBar(
              children: [
                OwnBarIcon(
                  icon: SFIcons.folder,
                  label: '加入清單',
                  onTap: () => showAddToList(context, (list) {
                    if (!WordQuota.admit(w)) return;
                    _store.file(w, list);
                    _store.save();
                  }),
                ),
                OwnBarIcon(
                  icon: w.favorite ? SFIcons.heartFill : SFIcons.heart,
                  label: '喜歡',
                  onTap: () => _store.toggleFavorite(w),
                ),
                MenuBtn(
                  label: '更多',
                  entries: _more,
                  child: Center(
                    child: Icon(
                      SFIcons.ellipsis,
                      size: 22,
                      color: Palette.of(context).accent,
                    ),
                  ),
                ),
              ],
            ),
          ],
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: FitText(w.term, style: ts(42, w: w7)),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        SpeakButton(w.term),
                        const SizedBox(width: 8),
                        if (w.ipa.isNotEmpty)
                          Expanded(
                            child: Text(
                              '/${w.ipa}/',
                              style: ts(F.sub, c: p.sec),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (w.pos.isNotEmpty)
                          DetailTag(w.pos, radius: Radii.section),
                        if (lv.isNotEmpty && lv != '—')
                          DetailTag(levelLabel(lv), radius: Radii.section),
                        DetailTag(levelName(w.srsLevel), radius: Radii.section),
                        ExamYearsTag(term: w.term),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Container(height: .5, color: p.separator),
                    ),
                    for (final (k, m) in w.meanings.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 14,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${k + 1}',
                                  style: ts(F.cap, w: w7, c: p.accent),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                m,
                                // iOS：第一個意思較大並加底線，中文字型沒有粗體
                                style: k == 0
                                    ? ts(F.title3).copyWith(
                                        decoration: TextDecoration.underline,
                                      )
                                    : ts(F.body),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (w.example.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text('例句', style: ts(F.sub, w: w7)),
                          const SizedBox(width: 6),
                          SpeakButton(w.example, size: 16),
                          const Spacer(),
                          if (_swapping)
                            const Padding(
                              padding: EdgeInsets.only(right: 12),
                              child: SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          else if (CloudAI.available ||
                              ((Dict.lookup(w.term)?.ex2 ?? '').isNotEmpty &&
                                  Dict.lookup(w.term)!.ex2 != w.example))
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: Tap(
                                onTap: () => unawaited(_swapExample(w)),
                                child: Row(
                                  children: [
                                    Icon(
                                      SFIcons.arrow2Circlepath,
                                      size: 16,
                                      color: p.accent,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '換一句',
                                      style: ts(F.cap, w: w7, c: p.accent),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (w.exampleZh.isNotEmpty)
                            Tap(
                              onTap: () => setState(
                                () => _showTranslation = !_showTranslation,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    _showTranslation
                                        ? SFIcons.chevronUp
                                        : SFIcons.chevronDown,
                                    size: 15,
                                    color: p.accent,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '翻譯',
                                    style: ts(F.cap, w: w7, c: p.accent),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      CardBox(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TappableSentence(
                              echo: p.echo,
                              sentence: w.example,
                              highlight: w.term,
                              style: ts(F.callout, w: w6),
                              onTap: (t) => showWordConfirm(context, t),
                            ),
                            if (_showTranslation && w.exampleZh.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                w.exampleZh,
                                style: ts(F.foot, w: w6, c: p.sec),
                              ),
                            ],
                          ],
                        ),
                      ),
                      gap,
                    ],
                    if (synonyms.isNotEmpty) ...[
                      _wordGrid(
                        p,
                        '同義字',
                        synonyms,
                        matchMeanings: _wordMeanings,
                      ),
                      gap,
                    ],
                    if (_related.isNotEmpty) ...[
                      _wordGrid(p, '相同程度', _related),
                      gap,
                    ],
                    if (w.definition.isNotEmpty) ...[
                      _title('英文解釋'),
                      CardBox(child: Text(w.definition, style: ts(F.body))),
                      gap,
                    ],
                    _title('學習狀態'),
                    CardBox(
                      child: Column(
                        children: [
                          _info(p, '加入日期', '${a.year}年${a.month}月${a.day}日'),
                          _info(p, '複習次數', '${w.reviewCount}'),
                          if (w.dueDate != null)
                            _info(p, '下次複習', dueText(w.dueDate!)),
                          if (lists.isNotEmpty) _info(p, '清單', lists.join('、')),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 詞性標籤（iOS 的 PosChip）：caption 粗體、正文色字、主題色 18% 底，每個主題都看得清楚
class PosChip extends StatelessWidget {
  const PosChip({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: p.accent.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: ts(F.cap, w: w7, c: p.ink),
      ),
    );
  }
}
