// 到處都會用到的底部頁面：確認單字、加入清單、編輯單字、學習紀錄、匯入檔案。

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'ai_translate.dart';
import 'settings.dart';
import 'ink.dart';
import 'dictionary.dart';
import 'models.dart';
import 'sense_views.dart';
import 'senses.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'words_tab.dart';
import 'word_quota.dart';
import 'sf_icons.dart';

AppStore get _store => AppStore.shared;

// MARK: 確認單字

Future<void> showWordConfirm(
  BuildContext c,
  String term, {
  WordList? destination,
  ValueChanged<Word>? onAdded,

  /// 指定的意思（同形異義字按了哪一個意思）；有就用它，不查字典
  DictEntry? preset,
}) => presentSheet(
  c,
  (_) => WordConfirmSheet(
    term: term,
    destination: destination,
    onAdded: onAdded,
    preset: preset,
  ),
  height: 500,
);

class WordConfirmSheet extends StatefulWidget {
  const WordConfirmSheet({
    super.key,
    required this.term,
    this.destination,
    this.onAdded,
    this.preset,
  });
  final String term;
  final WordList? destination;
  final ValueChanged<Word>? onAdded;
  final DictEntry? preset;
  @override
  State<WordConfirmSheet> createState() => _WordConfirmSheetState();
}

class _WordConfirmSheetState extends State<WordConfirmSheet> {
  late DictEntry entry;
  late List<String> chosen;
  Word? saved;

  /// 查不到時，拼字只差一個字母的內建字
  String? spelling;

  /// 字典沒有的字：開著 AI 翻譯就先用離線翻譯（ML Kit）填一個意思，和 iPhone 的自動翻譯一樣，之後還能改
  bool _translating = false;
  String? _aiSource;

  @override
  void initState() {
    super.initState();
    saved = _store.word(widget.term);
    final d = saved == null ? Dict.lookup(widget.term) : null;
    if (widget.preset != null) {
      entry = widget.preset!;
      chosen = List.of(entry.zh);
    } else if (saved != null) {
      entry = saved!.toEntry();
      chosen = List.of(saved!.meanings);
    } else if (d != null) {
      entry = d;
      chosen = List.of(d.zh);
    } else {
      // 字典沒有的字：先給空白，使用者自己填或按 AI 翻譯（設定裡可以關掉）
      entry = DictEntry.custom(widget.term, '');
      chosen = [];
      spelling = Dict.nearSpelling(widget.term);
      if (AppSettings.shared.aiTranslate) {
        _autoTranslate();
      }
    }
  }

  /// 離線翻譯失敗（模型還沒下載、不支援）就維持空白，使用者自己填
  Future<void> _autoTranslate() async {
    setState(() => _translating = true);
    final r = await AiTranslate.translate(widget.term);
    if (!mounted) return;
    setState(() {
      _translating = false;
      // ML Kit 遇到查不到的字會原樣傳回來（或只剩英文），這種不算翻譯結果
      final ok =
          r != null &&
          RegExp(r'[\u4e00-\u9fff]').hasMatch(r) &&
          r.trim().toLowerCase() != widget.term.trim().toLowerCase();
      if (ok && chosen.isEmpty) {
        entry = DictEntry.custom(widget.term, r);
        chosen = [r];
        _aiSource = 'Google ML Kit';
      }
    });
  }

  /// iOS：沒有意思（全部是空白）就不能加入
  bool get _noMeaning => chosen.every((m) => m.trim().isEmpty);

  void _add() {
    final w = _store.add(entry, meanings: chosen, list: widget.destination);
    if (w == null) return;
    saved = w;
    widget.onAdded?.call(w);
    Navigator.of(context).pop();
  }

  void _unsave(Word w) {
    final removed = w.lists.isEmpty && !w.favorite;
    _store.removeFromMyWords(w);
    setState(() => saved = removed ? null : w);
  }

  Widget _meaning(Palette p) {
    final style = ts(F.title3, w: w6, c: p.sec);
    if (_translating) {
      return Text('正在翻譯…', textAlign: TextAlign.center, style: style);
    }
    if (entry.pos.isNotEmpty && entry.zh.length <= 1 && chosen.isNotEmpty) {
      return Text(
        '${entry.pos} ${chosen.first}',
        textAlign: TextAlign.center,
        style: style,
      );
    }
    if (entry.zh.length > 1) {
      final current = chosen.isEmpty ? entry.zh.first : chosen.first;
      return MenuBtn(
        entries: () => [
          for (final m in entry.zh)
            MenuEntry(
              m,
              checked: current == m,
              onTap: () {
                setState(() => chosen = [m, ...entry.zh.where((z) => z != m)]);
              },
            ),
          MenuEntry('選擇多個意思…', icon: SFIcons.checklist, onTap: _edit),
        ],
        // iOS：subheadline 半粗、主要文字色，墨線硬陰影膠囊；有 AI 翻譯時前面加詞性
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: inkDecoration(p, fill: p.card, radius: 18),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  (_aiSource != null && entry.pos.isNotEmpty
                          ? '${entry.pos} '
                          : '') +
                      current,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(F.sub, w: w6, c: p.ink),
                ),
              ),
              const SizedBox(width: 4),
              Icon(SFIcons.chevronUpDown, size: 13, color: p.ink),
            ],
          ),
        ),
      );
    }
    return Text(
      chosen.isEmpty ? '查無解釋，可自行編輯' : chosen.first,
      textAlign: TextAlign.center,
      style: style,
    );
  }

  void _edit() => showEditWord(
    context,
    entry,
    chosen,
    (e, m) => setState(() {
      entry = e;
      chosen = m;
    }),
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = saved;
    // 橫向手機放不下整頁時可以捲
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: IntrinsicHeight(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                22,
                22,
                22,
                22 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                children: [
                  // iOS：導覽列上的置中標題「確認單字」，左上角 48 的關閉鈕
                  SizedBox(
                    height: 48,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text('確認單字', style: ts(F.headline, w: w6)),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: CircleBtn(
                            icon: SFIcons.xmark,
                            size: 48,
                            label: '關閉',
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  FitText(
                    entry.w,
                    alignment: Alignment.center,
                    style: ts(40, w: w6),
                  ),
                  // iOS：拼字提示在單字正下方（字典查不到時才有）
                  if (spelling != null) ...[
                    const SizedBox(height: 18),
                    Text(
                      '您是否要查詢「$spelling」？',
                      textAlign: TextAlign.center,
                      style: ts(F.foot, c: p.sec),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (entry.ipa.isNotEmpty)
                        Flexible(
                          child: Text(
                            '/${entry.ipa}/',
                            style: ts(F.body, c: p.sec),
                          ),
                        ),
                      const SizedBox(width: 10),
                      SpeakButton(entry.w, size: 20),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _meaning(p),
                  if (_aiSource != null && !_translating) ...[
                    const SizedBox(height: 18),
                    Text(
                      'AI 生成・非內建字庫（$_aiSource），可能有誤',
                      textAlign: TextAlign.center,
                      style: ts(F.cap, c: p.ter),
                    ),
                  ],
                  const Spacer(),
                  // iOS：翻譯中或沒有意思時「加入」停用；沒有意思時「加入其他清單」也停用
                  if (s != null && s.inMyWords)
                    PillButton(label: '取消加入', onTap: () => _unsave(s))
                  else
                    PrimaryButton(
                      label: widget.destination != null
                          ? '加入「${widget.destination!.name}」'
                          : '加入我的單字',
                      onTap: (_translating || _noMeaning) ? null : _add,
                    ),
                  const SizedBox(height: 18),
                  PillButton(
                    label: '加入其他清單',
                    icon: SFIcons.textBadgePlus,
                    onTap: _noMeaning
                        ? null
                        : () => showAddToList(context, (list) {
                            final w = _store.add(
                              entry,
                              meanings: chosen,
                              list: list,
                              myWords: list == null || (s?.inMyWords ?? false),
                            );
                            if (w != null) setState(() => saved = w);
                          }),
                  ),
                  const SizedBox(height: 18),
                  PillButton(
                    label: '編輯詳細資料',
                    icon: SFIcons.squarePencil,
                    onTap: _edit,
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

// MARK: 加入清單

Future<void> showAddToList(BuildContext c, ValueChanged<WordList?> onPick) =>
    presentSheet(c, (_) => _AddToListSheet(onPick));

class _AddToListSheet extends StatefulWidget {
  const _AddToListSheet(this.onPick);
  final ValueChanged<WordList?> onPick;
  @override
  State<_AddToListSheet> createState() => _AddToListSheetState();
}

class _AddToListSheetState extends State<_AddToListSheet> {
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _pick(WordList? l) {
    Navigator.of(context).pop();
    widget.onPick(l);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final q = _search.text.toLowerCase();
        final lists = _store.lists
            .where((l) => q.isEmpty || l.name.toLowerCase().contains(q))
            .toList();
        return NavPage(
          title: '加入其他清單',
          close: true,
          search: SearchBox(
            controller: _search,
            hint: '搜尋清單',
            onChanged: (_) => setState(() {}),
          ),
          slivers: [
            Sec(
              children: [
                RowTile(
                  leading: Icon(
                    SFIcons.plusCircleFill,
                    color: p.accent,
                    size: 23,
                  ),
                  title: '建立新清單',
                  titleStyle: ts(F.headline, w: w6, c: p.accent),
                  onTap: () => promptText(
                    context,
                    '建立新清單',
                    hint: '清單名稱',
                    confirm: '建立',
                    valid: _store.isNewListName,
                    onDone: _store.createList,
                  ),
                ),
              ],
            ),
            Sec(
              count: lists.length + 1,
              builder: (c, i) {
                if (i == 0) {
                  return RowTile(
                    leading: Icon(
                      SFIcons.trayFullFill,
                      color: p.accent,
                      size: 22,
                    ),
                    title: '我的單字',
                    onTap: () => _pick(null),
                  );
                }
                final l = lists[i - 1];
                return SwipeRow(
                  actions: [
                    SwipeAction(
                      '刪除',
                      SFIcons.trash,
                      p.destructive,
                      () => _store.deleteList(l),
                    ),
                  ],
                  child: RowTile(
                    leading: Icon(
                      SFIcons.listBulletRectangle,
                      color: p.accent,
                      size: 22,
                    ),
                    title: l.name,
                    value: '${_store.wordsIn(l).length}',
                    onTap: () => _pick(l),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

// MARK: 編輯單字

Future<void> showEditWord(
  BuildContext c,
  DictEntry entry,
  List<String> selected,
  void Function(DictEntry, List<String>) onSave,
) => presentSheet(c, (_) => _EditWordSheet(entry, selected, onSave));

class _EditWordSheet extends StatefulWidget {
  const _EditWordSheet(this.entry, this.selected, this.onSave);
  final DictEntry entry;
  final List<String> selected;
  final void Function(DictEntry, List<String>) onSave;
  @override
  State<_EditWordSheet> createState() => _EditWordSheetState();
}

class _EditWordSheetState extends State<_EditWordSheet> {
  late final _w = TextEditingController(text: widget.entry.w);
  late final _pos = TextEditingController(text: widget.entry.pos);
  late final _ipa = TextEditingController(text: widget.entry.ipa);
  late final _def = TextEditingController(text: widget.entry.def);
  late final _ex = TextEditingController(text: widget.entry.ex);
  late final _exZh = TextEditingController(text: widget.entry.exZh);
  final _custom = TextEditingController();
  late final _zh = List.of(widget.entry.zh);
  late final _selected = List.of(widget.selected);

  @override
  void dispose() {
    for (final c in [_w, _pos, _ipa, _def, _ex, _exZh, _custom]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(
    TextEditingController c,
    String hint, {
    TextStyle? style,
    int? lines = 1,
  }) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: TextField(
        controller: c,
        minLines: 1,
        maxLines: lines,
        autocorrect: false,
        onChanged: (_) => setState(() {}),
        style: style ?? ts(F.body, c: p.ink),
        decoration: InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          hintText: hint,
          hintStyle: ts(F.body, c: p.ter),
        ),
      ),
    );
  }

  void _addCustom() {
    final m = _custom.text.trim();
    if (m.isEmpty) return;
    setState(() {
      _zh.add(m);
      _selected.add(m);
      _custom.clear();
    });
  }

  void _done() {
    final e = DictEntry(
      w: _w.text.trim().toLowerCase(),
      ipa: _ipa.text.trim(),
      pos: _pos.text.trim(),
      zh: _zh,
      def: _def.text.trim(),
      ex: _ex.text.trim(),
      exZh: _exZh.text.trim(),
      lv: widget.entry.lv,
    );
    widget.onSave(e, _selected.isEmpty ? _zh.take(1).toList() : _selected);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return NavPage(
      title: '確認單字',
      // iOS：左上 xmark、右上勾號，都是圓形圖示鈕
      leading: BarIcon(
        icon: SFIcons.xmark,
        label: '取消',
        onTap: () => Navigator.of(context).pop(),
      ),
      actions: [
        BarIcon(
          icon: SFIcons.checkmark,
          label: '完成',
          color: p.accent,
          onTap: _w.text.trim().isEmpty ? null : _done,
        ),
      ],
      slivers: [
        Sec(
          header: '單字',
          children: [
            _field(
              _w,
              '單字',
              style: ts(F.title3, w: w7, c: p.ink),
            ),
          ],
        ),
        Sec(
          header: '選擇要保留的意思',
          children: [
            for (final (i, m) in _zh.indexed)
              RowTile(
                leading: Icon(
                  _selected.contains(m)
                      ? SFIcons.checkmarkCircleFill
                      : SFIcons.circle,
                  size: 23,
                  color: _selected.contains(m) ? p.accent : p.sec,
                ),
                titleWidget: Text(m, style: ts(F.headline, w: w6)),
                subtitle: entry.pos.isEmpty ? null : entry.pos,
                trailing: i == 0
                    ? Text('最常用', style: ts(F.cap, c: p.sec))
                    : null,
                onTap: () => setState(
                  () => _selected.contains(m)
                      ? _selected.remove(m)
                      : _selected.add(m),
                ),
              ),
            Row(
              children: [
                Expanded(child: _field(_custom, '新增自己的意思')),
                // iOS：只有一顆加號圓鈕，沒有 AI 按鈕
                Tap(
                  label: '新增這個意思',
                  onTap: _custom.text.trim().isEmpty ? null : _addCustom,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Icon(
                      SFIcons.plusCircleFill,
                      size: 26,
                      color: _custom.text.trim().isEmpty ? p.sec : p.accent,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        Sec(
          header: '詞性與音標',
          children: [_field(_pos, '詞性，如 n. / v. / adj.'), _field(_ipa, '音標')],
        ),
        Sec(
          header: '英文解釋',
          children: [_field(_def, 'Definition', lines: null)],
        ),
        Sec(
          header: '例句',
          children: [
            _field(_ex, 'English example', lines: null),
            _field(_exZh, '中文翻譯', lines: null),
          ],
        ),
      ],
    );
  }

  DictEntry get entry => widget.entry;
}

// MARK: 單字頁（底部頁面版）

Future<void> showWordDetail(BuildContext c, Word w) =>
    presentSheet(c, (_) => WordDetailPage(word: w, inSheet: true));

// MARK: 學習紀錄

Future<void> showHistory(BuildContext c, List<ReviewLog> logs) =>
    presentSheet(c, (_) => _HistorySheet(logs));

class _HistorySheet extends StatelessWidget {
  const _HistorySheet(this.logs);

  /// 由新到舊
  final List<ReviewLog> logs;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final groups = <DateTime, List<ReviewLog>>{};
    for (final l in logs.take(500)) {
      (groups[startOfDay(l.date)] ??= []).add(l);
    }
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    Color ink(int r) => [p.againInk, p.unsureInk, p.knowInk][r];
    return NavPage(
      title: '學習紀錄',
      close: true,
      slivers: [
        if (logs.isEmpty)
          const SliverToBoxAdapter(
            child: EmptyState('還沒有學習紀錄', icon: SFIcons.clock),
          ),
        for (final d in days)
          Sec(
            header: monthDayWeek(d),
            children: [
              for (final l in groups[d]!)
                Builder(
                  builder: (c) {
                    final w = _store.word(l.term);
                    return RowTile(
                      titleWidget: Row(
                        children: [
                          Flexible(
                            child: Text(
                              l.term,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ts(F.headline, w: w6),
                            ),
                          ),
                          if (l.wasNew) ...[
                            const SizedBox(width: 6),
                            Text(
                              '新字',
                              style: ts(F.cap2, w: w7, c: p.accent),
                            ),
                          ],
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (l.result >= 0 && l.result <= 2)
                            Text(
                              Grade.values[l.result].label,
                              style: ts(F.sub, w: w6, c: ink(l.result)),
                            ),
                          const SizedBox(width: 8),
                          Text(hourMinute(l.date), style: ts(F.cap, c: p.sec)),
                        ],
                      ),
                      chevron: w != null,
                      onTap: w == null ? null : () => showWordDetail(c, w),
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }
}

// MARK: 匯入

/// 文字或檔案裡找到的單字
class Candidates {
  Candidates(String text, {required bool fromFile}) {
    final seen = <String>{};
    final nonLetters = RegExp(r'[^\p{L}]+', unicode: true);
    final ascii = RegExp(r'^[a-z]+$');
    final lines = const LineSplitter().convert(text);
    // 照 iOS OCRCandidates：只要有一行又長又有逗號（像文章），整份就不當成「單字,意思」清單，逗號不是分欄
    final hasProse = lines.any((l) {
      if (!(l.contains(',') || l.contains('\t'))) return false;
      final first = l.split(RegExp('[,\t]')).first.trim();
      final firstWords = first
          .split(RegExp(r'\s+'))
          .where((s) => s.isNotEmpty)
          .length;
      return l.length > 80 || firstWords > 3;
    });
    for (final line in lines) {
      if (fromFile &&
          !hasProse &&
          (line.contains(',') || line.contains('\t'))) {
        final parts = line.split(RegExp('[,\t]'));
        final term = parts.first.trim().toLowerCase();
        // 只有第一格是單一英文字才當成「單字,意思」；一般句子含逗號時照下面逐字抓，不把整句當成單字
        if (RegExp(r"^[a-z][a-z'\-]*$").hasMatch(term)) {
          final meaning = parts.skip(1).join(' ').trim();
          if (!seen.add(term)) continue;
          final e = Dict.lookup(term);
          e != null ? known.add(e) : unknown.add((term, meaning));
          continue;
        }
      }
      for (final token in line.split(nonLetters)) {
        final t = token.toLowerCase();
        if (t.length < 3 ||
            !ascii.hasMatch(t) ||
            stopwords.contains(t) ||
            !seen.add(t)) {
          continue;
        }
        final e = Dict.lookup(t);
        if (e == null) {
          unknown.add((t, ''));
        } else if (!known.contains(e)) {
          known.add(e);
        }
      }
    }
  }

  final known = <DictEntry>[];
  final unknown = <(String, String)>[];

  static const stopwords = {
    'the',
    'and',
    'for',
    'are',
    'was',
    'were',
    'with',
    'that',
    'this',
    'from',
    'have',
    'has',
    'you',
    'your',
    'his',
    'her',
    'its',
    'our',
    'their',
    'they',
    'them',
    'she',
    'him',
    'but',
    'not',
    'all',
    'can',
    'will',
    'would',
    'should',
    'could',
    'into',
    'about',
    'there',
    'here',
    'what',
    'when',
    'where',
    'which',
    'who',
    'how',
    'than',
    'then',
    'also',
    'very',
    'just',
    'been',
    'being',
    'had',
    'did',
    'does',
    'out',
    'one',
    'two',
    'some',
    'any',
    'more',
    'many',
    'much',
    'every',
    'make',
  };
}

Future<void> showCandidates(
  BuildContext c,
  Candidates cands, {
  WordList? destination,
  ValueChanged<int>? onDone,
}) => presentSheet(c, (_) => _CandidatesSheet(cands, destination, onDone));

class _CandidatesSheet extends StatefulWidget {
  const _CandidatesSheet(this.cands, this.destination, this.onDone);
  final Candidates cands;
  final WordList? destination;
  final ValueChanged<int>? onDone;
  @override
  State<_CandidatesSheet> createState() => _CandidatesSheetState();
}

class _CandidatesSheetState extends State<_CandidatesSheet> {
  // 字典裡的一般字預設全選；同形異義字要先選意思，選了才會加入
  late final _selected = _plain.map((e) => e.w).toSet();
  final _chosen = <String, DictEntry>{};

  List<DictEntry> get _plain => [
    for (final e in widget.cands.known)
      if (!SenseStore.shared.isContrast(e.w)) e,
  ];
  List<String> get _contrast => [
    for (final e in widget.cands.known)
      if (SenseStore.shared.isContrast(e.w)) e.w,
  ];

  /// 同形異義字：開選意思的頁面，選定後才加入
  Future<void> _pickSense(String term) => presentSheet<void>(
    context,
    (_) => SenseChoiceSheet(
      terms: [term],
      onChoose: (m) => setState(() {
        final s = m[term];
        if (s == null) return;
        _chosen[term] = s.dictEntry(term);
        _selected.add(term);
      }),
    ),
  );

  Widget _row(Palette p, String term, String meaning, String? level) {
    final on = _selected.contains(term);
    return RowTile(
      leading: Icon(
        on ? SFIcons.checkmarkCircleFill : SFIcons.circle,
        size: 23,
        color: on ? p.accent : p.sec,
      ),
      // 單字和意思都能收縮：長句最多兩行、超過省略，不會超出卡片
      titleWidget: Row(
        children: [
          Flexible(
            child: Text(
              term,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: ts(F.headline, w: w6),
            ),
          ),
          if (meaning.isNotEmpty) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                meaning,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(F.body, c: p.sec),
              ),
            ),
          ],
        ],
      ),
      trailing: level == null
          ? null
          : Text(
              level,
              style: ts(F.cap, w: w7, c: p.sec),
            ),
      onTap: () =>
          setState(() => on ? _selected.remove(term) : _selected.add(term)),
    );
  }

  void _tryAdd() {
    final entries = [
      for (final e in widget.cands.known)
        if (_selected.contains(e.w)) _chosen[e.w] ?? e,
      for (final (term, meaning) in widget.cands.unknown)
        if (_selected.contains(term)) DictEntry.custom(term, meaning),
    ];
    addWithinQuota(context, entries, _add, toList: widget.destination != null);
  }

  void _add() {
    var n = 0;
    for (final e in widget.cands.known) {
      if (_selected.contains(e.w) &&
          _store.add(_chosen[e.w] ?? e, list: widget.destination) != null) {
        n += 1;
      }
    }
    for (final (term, meaning) in widget.cands.unknown) {
      if (_selected.contains(term) &&
          _store.add(
                DictEntry.custom(term, meaning),
                list: widget.destination,
              ) !=
              null) {
        n += 1;
      }
    }
    // 先關面板再通知：onDone 會跳出「已加入」提示，要是先通知，pop 會把提示關掉，面板留在畫面上
    Navigator.of(context).pop();
    widget.onDone?.call(n);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = widget.cands;
    final plain = _plain;
    final allKnown = plain.every((e) => _selected.contains(e.w));
    return NavPage(
      title: '選擇要加入的單字',
      leading: BarIcon(
        icon: SFIcons.xmark,
        label: '取消',
        onTap: () => Navigator.of(context).pop(),
      ),
      // 右上角同一顆膠囊（照 iOS 的 ownBarItems）：全選／全不選、加入 N 個；都沒有就不畫
      actions: [
        if (c.known.isNotEmpty || _selected.isNotEmpty)
          OwnBar(
            children: [
              if (c.known.isNotEmpty)
                OwnBarIcon(
                  icon: SFIcons.checklist,
                  label: allKnown ? '全不選' : '選取字典收錄的單字',
                  color: p.accent,
                  onTap: () => setState(() {
                    _selected
                      ..clear()
                      ..addAll(allKnown ? const [] : plain.map((e) => e.w));
                  }),
                ),
              if (_selected.isNotEmpty)
                OwnBarIcon(
                  icon: SFIcons.checkmark,
                  label: '加入 ${_selected.length} 個',
                  color: p.accent,
                  onTap: _tryAdd,
                ),
            ],
          ),
      ],
      slivers: [
        if (c.known.isEmpty && c.unknown.isEmpty)
          // iOS 的 text.viewfinder：CupertinoIcons 沒有這個符號，先用最接近的 doc.viewfinder
          const SliverToBoxAdapter(
            child: EmptyState(
              '未找到英文單字',
              icon: SFIcons.docViewfinder,
              message: '請改用更清晰的照片後再試一次。',
            ),
          ),
        if (_contrast.isNotEmpty)
          Sec(
            header: '同形異義字需選擇意思',
            footer: '這些單字有兩種意思，請選擇要加入的詞義。',
            children: [
              for (final term in _contrast)
                RowTile(
                  leading: Icon(
                    _chosen.containsKey(term)
                        ? SFIcons.checkmarkCircleFill
                        : SFIcons.circle,
                    size: 23,
                    color: _chosen.containsKey(term) ? p.accent : p.sec,
                  ),
                  title: term,
                  value: _chosen[term]?.zh.firstOrNull ?? '請選意思',
                  onTap: () => _pickSense(term),
                ),
            ],
          ),
        if (plain.isNotEmpty)
          Sec(
            header: '字典已收錄的單字',
            count: plain.length,
            builder: (_, i) {
              final e = plain[i];
              return _row(
                p,
                e.w,
                e.zh.isEmpty ? '' : e.zh.first,
                levelLabel(e.lv),
              );
            },
          ),
        if (c.unknown.isNotEmpty)
          Sec(
            header: '其他字',
            count: c.unknown.length,
            builder: (_, i) => _row(p, c.unknown[i].$1, c.unknown[i].$2, null),
          ),
      ],
    );
  }
}

/// 確認要不要把備份或清單檔加進來
/// 分享清單放不下免費版上限時，只加入放得下的字
Future<void> confirmImport(
  BuildContext c,
  BackupFile f,
  ValueChanged<String> onDone,
) {
  Set<String>? only;
  if (!f.isBackup) {
    final entries = [
      for (final r in (f.json['words'] as List).cast<Map<String, dynamic>>())
        DictEntry(
          w: r['term'] as String? ?? '',
          ipa: '',
          pos: '',
          zh: const [],
          def: '',
          ex: '',
          exZh: '',
          lv: r['cefr'] as String? ?? '',
        ),
    ];
    final ok = WordQuota.admitted(entries);
    if (ok.isEmpty && entries.isNotEmpty) {
      WordQuota.stopped();
      return Future.value();
    }
    if (ok.length < entries.length) only = {for (final e in ok) e.w};
  }
  // 文字照 iOS Backup.swift 的 BackupImportConfirm
  final String message;
  final String label;
  if (f.isBackup) {
    message = '${f.summary}。將與此裝置上的資料合併，不會刪除任何資料；相同單字保留最近一次複習的進度，設定將改用備份內容。';
    label = '合併還原';
  } else if (only != null) {
    message = '${f.summary}。僅能加入前 ${only.length} 個，${WordQuota.fullMessage}。';
    label = '加入前 ${only.length} 個';
  } else {
    message = '${f.summary}。將加入「我的單字」與同名清單，您原有的進度不受影響。';
    label = '加入清單';
  }
  return confirmAction(
    c,
    f.title,
    message: message,
    label: label,
    destructive: false,
    onConfirm: () => onDone(_store.restore(f, only: only)),
  );
}

/// 選檔案並讀成文字；取消時回傳 null
Future<(String name, String text)?> pickTextFile({
  List<String> extensions = const ['txt', 'csv', 'json'],
}) async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: extensions,
  );
  if (files.isEmpty) return null;
  final path = files.single.path;
  if (path == null) return null;
  return (files.single.name, await File(path).readAsString());
}

/// 選日期：年、月、日三個滾輪，從今年到三年後
Future<void> showDateWheel(
  BuildContext c,
  String title,
  DateTime initial,
  ValueChanged<DateTime> onDone,
) {
  final now = DateTime.now();
  final first = now.year;
  final year = FixedExtentScrollController(
    initialItem: (initial.year - first).clamp(0, 3),
  );
  final month = FixedExtentScrollController(initialItem: initial.month - 1);
  final day = FixedExtentScrollController(initialItem: initial.day - 1);
  return presentSheet(c, height: 340, (ctx) {
    final p = Palette.of(ctx);
    Widget wheel(
      FixedExtentScrollController ctrl,
      List<String> items,
      String label,
    ) => Expanded(
      child: Semantics(
        label: label,
        child: ListWheelScrollView(
          controller: ctrl,
          itemExtent: 44,
          physics: const FixedExtentScrollPhysics(),
          perspective: .004,
          children: [
            for (final t in items)
              Center(
                child: Text(t, style: ts(F.title2, w: w6)),
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      child: Column(
        children: [
          Text(title, style: ts(F.title3, w: w7)),
          const SizedBox(height: 12),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 44,
                  decoration: inkDecoration(
                    p,
                    fill: Color.alphaBlend(p.fill, p.card),
                    radius: Radii.md,
                  ),
                ),
                Row(
                  children: [
                    wheel(year, [
                      for (var y = first; y <= first + 3; y++) '$y年',
                    ], '年'),
                    wheel(month, [for (var m = 1; m <= 12; m++) '$m月'], '月'),
                    wheel(day, [for (var d = 1; d <= 31; d++) '$d日'], '日'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: '完成',
            width: double.infinity,
            onTap: () {
              final y = first + year.selectedItem, m = month.selectedItem + 1;
              // 2 月 30 日這類不存在的日子改成那個月的最後一天；早於今天就用今天
              final last = DateTime(y, m + 1, 0).day;
              var d = DateTime(y, m, min(day.selectedItem + 1, last));
              if (d.isBefore(startOfDay(now))) d = startOfDay(now);
              onDone(d);
              Navigator.of(ctx).pop();
            },
          ),
        ],
      ),
    );
  }).whenComplete(() {
    year.dispose();
    month.dispose();
    day.dispose();
  });
}

/// 選時間：Material 內建的時鐘是英文介面，這裡用兩個滾輪，文字和字體都跟著 App
Future<void> showTimeWheel(
  BuildContext c,
  int minutes,
  ValueChanged<int> onDone,
) {
  final hour = FixedExtentScrollController(initialItem: minutes ~/ 60);
  final minute = FixedExtentScrollController(initialItem: minutes % 60);
  return presentSheet(c, height: 340, (ctx) {
    final p = Palette.of(ctx);
    Widget wheel(FixedExtentScrollController ctrl, int count, String label) =>
        Expanded(
          child: Semantics(
            label: label,
            child: ListWheelScrollView.useDelegate(
              controller: ctrl,
              itemExtent: 44,
              physics: const FixedExtentScrollPhysics(),
              perspective: .004,
              childDelegate: ListWheelChildLoopingListDelegate(
                children: [
                  for (var i = 0; i < count; i++)
                    Center(
                      child: Text(
                        i.toString().padLeft(2, '0'),
                        style: ts(F.title2, w: w6),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      child: Column(
        children: [
          Text('提醒時間', style: ts(F.title3, w: w7)),
          const SizedBox(height: 12),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 44,
                  decoration: inkDecoration(
                    p,
                    fill: Color.alphaBlend(p.fill, p.card),
                    radius: Radii.md,
                  ),
                ),
                Row(
                  children: [
                    wheel(hour, 24, '小時'),
                    Text(':', style: ts(F.title2, w: w7)),
                    wheel(minute, 60, '分鐘'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: '完成',
            width: double.infinity,
            onTap: () {
              onDone((hour.selectedItem % 24) * 60 + minute.selectedItem % 60);
              Navigator.of(ctx).pop();
            },
          ),
        ],
      ),
    );
  }).whenComplete(() {
    hour.dispose();
    minute.dispose();
  });
}
