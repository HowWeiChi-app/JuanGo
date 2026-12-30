// 考古題：學測、統測、會考英文的選擇題。題目和答案在 assets/exams.json，排版照 iOS 版 ExamView。

import 'dart:async';
import 'dart:convert';

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ink.dart';
import 'content_patch.dart';
import 'dictionary.dart';
import 'models.dart';
import 'services.dart';
import 'sheets.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'squircle.dart';
import 'sf_icons.dart';

class ExamQuestion {
  ExamQuestion.fromJson(Map<String, dynamic> j)
    : n = j['n'] as int,
      stem = j['stem'] as String? ?? '',
      options = List<String>.from(j['options'] as List? ?? const []),
      answer = j['answer'] as int;
  final int n, answer;
  final String stem;
  final List<String> options;
}

class ExamGroup {
  ExamGroup.fromJson(Map<String, dynamic> j)
    : section = j['section'] as String,
      kind = j['kind'] as String,
      passage = j['passage'] as String?,
      shared = (j['shared'] as List?)?.cast<String>(),
      questions = (j['questions'] as List)
          .map((q) => ExamQuestion.fromJson(q as Map<String, dynamic>))
          .toList();
  final String section;

  /// vocab、dialog、cloze、fill、structure、reading
  final String kind;

  /// 段落以空行分開；有編號的空格寫成 ⟨n⟩，劃底線的字寫成 ‹這樣›
  final String? passage;

  /// 文意選填和篇章結構：同一組空格共用一份選項
  final List<String>? shared;
  final List<ExamQuestion> questions;

  List<String> optionsOf(ExamQuestion q) => shared ?? q.options;
}

/// 收錄的三種考試；出處和授權在 tools/exams/來源.json
enum ExamKind {
  gsat('學測', '大考中心'),
  tve('統測', '技專校院入學測驗中心'),
  cap('會考', '臺師大心測中心');

  const ExamKind(this.label, this.org);
  final String label, org;

  /// 沒有寫的是學測：1.1.0 以前只有學測，那時的分數、進度和線上修正檔都只記年份
  static ExamKind of(Object? name) =>
      values.firstWhere((k) => k.name == name, orElse: () => gsat);
}

class Exam {
  Exam.fromJson(Map<String, dynamic> j)
    : kind = ExamKind.of(j['exam']),
      year = j['year'] as int,
      title = j['title'] as String,
      groups = (j['groups'] as List)
          .map((g) => ExamGroup.fromJson(g as Map<String, dynamic>))
          .toList();
  final ExamKind kind;
  final int year;
  final String title;
  final List<ExamGroup> groups;
  String get id => kind == ExamKind.gsat ? '$year' : '${kind.name}-$year';

  /// 這份考卷有的題型，照出現的順序
  List<String> get sections => {for (final g in groups) g.section}.toList();
  int get questionCount => groups.fold(0, (n, g) => n + g.questions.length);
}

class ExamStore {
  static const _vocabKinds = {'vocab', 'cloze', 'fill'};
  static const _key = 'examScores';

  static List<Exam> all = const [];

  /// 主頁上選的考試，下次打開還在
  static final kind = ValueNotifier(ExamKind.gsat);
  static const _kindKey = 'examKind';
  static Future<void> choose(ExamKind k) async {
    kind.value = k;
    (await SharedPreferences.getInstance()).setString(_kindKey, k.name);
  }

  static Map<String, String> _scores = {};
  static Map<String, List<int>>? _years;
  static const _progressKey = 'examProgress';
  static Map<String, List<int>> _progress = {};

  static Future<void> load() async {
    await ContentPatch.load();
    final raw = await rootBundle.loadString('assets/exams.json');
    loadFromJson(
      jsonEncode(
        ContentPatch.applyExams(jsonDecode(raw) as List, ContentPatch.exams),
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    kind.value = ExamKind.of(prefs.getString(_kindKey));
    final saved = prefs.getString(_key);
    if (saved != null) {
      _scores = Map<String, String>.from(jsonDecode(saved) as Map);
    }
    final kept = prefs.getString(_progressKey);
    if (kept != null) {
      _progress = (jsonDecode(kept) as Map).map(
        (k, v) => MapEntry('$k', List<int>.from(v as List)),
      );
    }
  }

  static void loadFromJson(String json) {
    all = (jsonDecode(json) as List)
        .map((e) => Exam.fromJson(e as Map<String, dynamic>))
        .toList();
    _years = null;
  }

  /// 這個字在哪幾年學測的詞彙、綜合、文意選項出現過。要等字典載入，所以第一次用到才算
  static List<int> years(String term) {
    final map = _years ??= () {
      final m = <String, Set<int>>{};
      for (final e in all.where((e) => e.kind == ExamKind.gsat)) {
        for (final g in e.groups.where((g) => _vocabKinds.contains(g.kind))) {
          for (final o in [
            ...?g.shared,
            for (final q in g.questions) ...q.options,
          ]) {
            if (o.contains(' ')) continue;
            final d = Dict.lookup(o);
            if (d != null) (m[d.w.toLowerCase()] ??= {}).add(e.year);
          }
        }
      }
      return m.map((k, v) => MapEntry(k, v.toList()..sort((a, b) => b - a)));
    }();
    return map[term.toLowerCase()] ?? const [];
  }

  static String? score(Exam exam, String section) =>
      _scores['${exam.id}-$section'];

  /// 還沒做完的那次：目前第幾題和已經選的答案
  static ({int index, Map<int, int> picks})? progress(
    Exam exam,
    String section,
  ) {
    final a = _progress['${exam.id}-$section'];
    if (a == null || a.length.isEven) return null;
    return (
      index: a[0],
      picks: {for (var i = 1; i < a.length; i += 2) a[i]: a[i + 1]},
    );
  }

  /// picks 是空的就清掉
  static Future<void> keep(
    Exam exam,
    String section,
    int index,
    Map<int, int> picks,
  ) async {
    if (picks.isEmpty) {
      _progress.remove('${exam.id}-$section');
    } else {
      _progress['${exam.id}-$section'] = [
        index,
        for (final e in picks.entries) ...[e.key, e.value],
      ];
    }
    (await SharedPreferences.getInstance()).setString(
      _progressKey,
      jsonEncode(_progress),
    );
  }

  static Future<void> save(
    Exam exam,
    String section,
    int right,
    int total,
  ) async {
    _scores['${exam.id}-$section'] = '$right/$total';
    (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode(_scores),
    );
  }
}

/// 單字考過的年份標籤，例如「考過 115・114 學測」
class ExamYearsTag extends StatelessWidget {
  const ExamYearsTag({super.key, required this.term, this.onCard = false});
  final String term;

  /// 探索字卡上：和旁邊的級數、詞性一樣大
  final bool onCard;
  @override
  Widget build(BuildContext context) {
    final ys = ExamStore.years(term);
    if (ys.isEmpty) return const SizedBox.shrink();
    final p = Palette.of(context);
    final text = '考過 ${ys.join('・')} 學測';
    if (onCard) {
      return CardTag(text, color: p.hsnuMagenta, fill: p.hsnuMagentaFill);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: ShapeDecoration(
        color: p.hsnuMagentaFill,
        shape: SquircleBorder(radius: Radii.section, side: BorderSide.none),
      ),
      child: Text(
        text,
        style: ts(F.cap, w: w7, c: p.hsnuMagenta),
      ),
    );
  }
}

class _Item {
  const _Item(this.group, this.q);
  final int group;
  final ExamQuestion q;
}

class ExamView extends StatefulWidget {
  const ExamView({super.key, required this.exam});
  final Exam exam;
  @override
  State<ExamView> createState() => _ExamViewState();
}

class _ExamViewState extends State<ExamView> {
  List<_Item> _run = const [];
  String _section = '';
  int _index = 0;

  /// 題號 → 選的選項；-1 是「不知道」
  final _picks = <int, int>{};
  bool _finished = false, _added = false;
  Timer? _auto;

  Exam get exam => widget.exam;
  _Item? get _current => _index < _run.length ? _run[_index] : null;
  bool _right(_Item i) => _picks[i.q.n] == i.q.answer;
  int _rightIn(Iterable<_Item> items) => items.where(_right).length;
  Iterable<_Item> _part(String s) =>
      _run.where((i) => exam.groups[i.group].section == s);

  @override
  void dispose() {
    _auto?.cancel();
    super.dispose();
  }

  void _start(String? s) {
    setState(() {
      _section = s ?? '整份';
      _run = [
        for (final (i, g) in exam.groups.indexed)
          if (s == null || g.section == s)
            for (final q in g.questions) _Item(i, q),
      ];
      final saved = ExamStore.progress(exam, _section);
      _index = (saved?.index ?? 0).clamp(0, _run.length - 1);
      _picks
        ..clear()
        ..addAll(saved?.picks ?? const {});
      _finished = _added = false;
    });
    // 離開前剛好答對、還沒跳到下一題的話，直接接下去
    if (_current != null && _right(_current!)) _advance();
  }

  void _keep() => ExamStore.keep(exam, _section, _index, _picks);

  void _toMenu() {
    _auto?.cancel();
    setState(() => _run = const []);
  }

  void _choose(int i, _Item item) {
    if (_picks.containsKey(item.q.n)) return;
    setState(() => _picks[item.q.n] = i);
    _keep();
    if (i == item.q.answer) {
      Feedback2.success();
      // 答對自己往下；答錯要停著，讓人看清楚正確答案
      _auto = Timer(const Duration(milliseconds: 800), _advance);
    } else {
      Feedback2.error();
    }
  }

  void _advance() {
    _auto?.cancel();
    if (_index + 1 < _run.length) {
      setState(() => _index += 1);
      _keep();
    } else {
      _finish();
    }
  }

  void _finish() {
    ExamStore.keep(exam, _section, 0, const {});
    ExamStore.save(exam, _section, _rightIn(_run), _run.length);
    if (_section == '整份') {
      for (final s in exam.sections) {
        final part = _part(s).toList();
        if (part.isNotEmpty) {
          ExamStore.save(exam, s, _rightIn(part), part.length);
        }
      }
    }
    setState(() => _finished = true);
  }

  /// 答錯的詞彙、綜合、文意題，正確答案是字典裡的字
  List<DictEntry> get _missed {
    final seen = <String>{};
    final out = <DictEntry>[];
    for (final item in _run) {
      final g = exam.groups[item.group];
      if (!ExamStore._vocabKinds.contains(g.kind) || _right(item)) continue;
      final opts = g.optionsOf(item.q);
      if (item.q.answer >= opts.length) continue;
      final e = Dict.lookup(opts[item.q.answer]);
      if (e != null && seen.add(e.w)) out.add(e);
    }
    return out;
  }

  // MARK: 畫面

  Widget _header(Palette p) {
    final top = _run.isEmpty || _finished;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: pageX, vertical: 8),
      child: Row(
        children: [
          CircleBtn(
            icon: top ? SFIcons.xmark : SFIcons.chevronLeft,
            label: top ? '關閉' : '回到題型',
            onTap: top ? () => Navigator.of(context).pop() : _toMenu,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              children: [
                Text(
                  exam.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(F.headline, w: w6),
                ),
                if (!top)
                  Text(
                    '$_section・第 ${_index + 1 > _run.length ? _run.length : _index + 1} / ${_run.length} 題',
                    style: ts(F.cap, c: p.sec),
                  ),
              ],
            ),
          ),
          // 右邊留一樣寬，標題才會在正中間（同 iOS）
          const SizedBox(width: 52),
        ],
      ),
    );
  }

  Widget _menu(Palette p, double bottom) => CustomScrollView(
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(pageX, 8, pageX, 18),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PrimaryButton(
                label: switch (ExamStore.progress(exam, '整份')) {
                  final saved? =>
                    '繼續整份作答・已答 ${saved.picks.length} / ${exam.questionCount} 題',
                  null => '整份作答・${exam.questionCount} 題',
                },
                icon: SFIcons.docTextFill,
                onTap: () => _start(null),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  '僅收錄${exam.kind.org}公布試題的選擇題，需要看圖作答的題目未收錄。',
                  style: ts(F.foot, c: p.sec),
                ),
              ),
            ],
          ),
        ),
      ),
      Sec(
        header: '依題型練習',
        children: [
          for (final s in exam.sections)
            if (exam.groups
                    .where((g) => g.section == s)
                    .fold<int>(0, (n, g) => n + g.questions.length)
                case final n when n > 0)
              RowTile(
                title: s,
                subtitle: switch (ExamStore.progress(exam, s)) {
                  final saved? => '$n 題・作答中，已答 ${saved.picks.length} 題',
                  null =>
                    '$n 題${ExamStore.score(exam, s) == null ? '' : '・上次答對 ${ExamStore.score(exam, s)}'}',
                },
                chevron: true,
                onTap: () => _start(s),
              ),
        ],
      ),
      SliverToBoxAdapter(child: SizedBox(height: bottom + 24)),
    ],
  );

  Widget _question(Palette p, double bottom) {
    final item = _current!;
    final g = exam.groups[item.group];
    final body = [
      Text(
        '第 ${item.q.n} 題・${g.section}',
        style: ts(F.cap, w: w7, c: p.hsnuNavy),
      ),
      const SizedBox(height: 12),
      StaggerIn(
        index: 0,
        child: const {'cloze', 'fill', 'structure'}.contains(g.kind)
            ? Text('選出最適合填入空格 (${item.q.n}) 的選項', style: ts(F.headline, w: w6))
            : PassageText(
                text: item.q.stem,
                style: ts(F.title3, w: w6),
                onWord: (w) => showWordConfirm(context, w),
              ),
      ),
      const SizedBox(height: 12),
      ..._options(p, item, g),
      if (_picks[item.q.n] case final picked? when picked != item.q.answer) ...[
        const SizedBox(height: 18),
        PrimaryButton(
          label: _index + 1 < _run.length ? '下一題' : '看結果',
          onTap: _advance,
        ),
      ],
    ];
    if (g.passage == null) {
      return ListView(
        key: ValueKey(_index),
        padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 24),
        children: body,
      );
    }
    return _PassageQuestion(
      key: ValueKey(item.group),
      // 閱讀測驗先讀文章再看題目；其他題型要對著空格選，直接打開
      open: g.kind != 'reading' || _picks.containsKey(item.q.n),
      index: _index,
      bottom: bottom,
      passage: (height) => _Passage(
        group: g,
        current: item.q.n,
        picks: _picks,
        bottom: height,
        onWord: (w) => showWordConfirm(context, w),
      ),
      question: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: body,
      ),
    );
  }

  List<Widget> _options(Palette p, _Item item, ExamGroup g) {
    final opts = g.optionsOf(item.q);
    final picked = _picks[item.q.n];
    // 整組共用選項的（文意選填、篇章結構）用過的變淡，和紙本一樣每個只用一次；其他題型各有各的選項，不能變淡
    final used = {
      if (g.shared != null)
        for (final q in g.questions)
          if (q.n != item.q.n && _picks.containsKey(q.n)) q.answer,
    };
    final rows = [
      for (final (i, o) in opts.indexed)
        StaggerIn(
          index: i + 1,
          child: AnswerOption(
            letter: String.fromCharCode(65 + i),
            text: o,
            state: picked == null
                ? (used.contains(i) ? AnswerState.used : AnswerState.idle)
                : i == item.q.answer
                ? AnswerState.right
                : picked == i
                ? AnswerState.wrong
                : AnswerState.idle,
            onTap: picked == null ? () => _choose(i, item) : null,
          ),
        ),
    ];
    return [
      if (g.kind == 'fill')
        StackGrid(columns: 2, spacing: 10, children: rows)
      else
        for (final (i, r) in rows.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
            child: r,
          ),
      if (picked == null)
        Tap(
          onTap: () => _choose(-1, item),
          child: SizedBox(
            height: 44,
            child: Center(
              child: Text(
                '不知道',
                style: ts(F.sub, w: w6, c: p.accent),
              ),
            ),
          ),
        ),
    ];
  }

  Widget _results(Palette p, double bottom) {
    final right = _rightIn(_run);
    final missed = _missed;
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottom + 30),
      children: [
        Center(
          child: Text(
            _section == '整份' ? '整份作答' : _section,
            style: ts(F.headline, w: w6, c: p.sec),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '$right',
              style: ts(64, w: w6, c: p.hsnuNavy, h: 1.15),
            ),
            const SizedBox(width: 4),
            Text(
              '/ ${_run.length} 題',
              style: ts(F.title3, w: w6, c: p.sec),
            ),
          ],
        ),
        const SizedBox(height: 18),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final (i, item) in _run.indexed) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(
                  child: Container(
                    height: 14,
                    decoration: ShapeDecoration(
                      color: _right(item) ? p.hsnuSky : p.hsnuMagenta,
                      shape: SquircleBorder(radius: 2, side: BorderSide.none),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        for (final s in exam.sections)
          if (_part(s).isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(child: Text(s, style: ts(F.body))),
                  Text(
                    '${_rightIn(_part(s))} / ${_part(s).length}',
                    style: ts(F.body, c: p.sec),
                  ),
                ],
              ),
            ),
            Container(height: .5, color: p.separator),
          ],
        if (missed.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('答錯的單字', style: ts(F.sub, w: w7)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in missed)
                Tap(
                  dim: false,
                  onTap: () => showWordConfirm(context, e.w),
                  card: (shift) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: inkDecoration(
                      p,
                      shift: shift,
                      fill: p.hsnuMagentaFill,
                      radius: 100,
                    ),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: e.w,
                            style: ts(F.sub, w: w6),
                          ),
                          TextSpan(
                            text: '  ${e.zh.isEmpty ? '' : e.zh.first}',
                            style: ts(F.cap, c: p.sec),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          PillButton(
            label: _added ? '已加入我的單字' : '全部加入我的單字',
            onTap: _added
                ? null
                : () {
                    for (final e in missed) {
                      AppStore.shared.add(e, fromExam: true);
                    }
                    setState(() => _added = true);
                  },
          ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: PillButton(label: '其他題型', onTap: _toMenu),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PrimaryButton(
                label: '完成',
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final media = MediaQuery.of(context);
    final bottom = media.padding.bottom;
    return PopScope(
      canPop: _run.isEmpty || _finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _toMenu();
      },
      child: Padding(
        padding: EdgeInsets.only(top: media.padding.top),
        child: Column(
          children: [
            _header(p),
            Expanded(
              child: _run.isEmpty
                  ? _menu(p, bottom)
                  : _finished
                  ? _results(p, bottom)
                  : _question(p, bottom),
            ),
          ],
        ),
      ),
    );
  }
}

/// 文章區：題目換到下一段時，自動捲到那一段
class _Passage extends StatefulWidget {
  const _Passage({
    required this.group,
    required this.current,
    required this.picks,
    required this.onWord,
    required this.bottom,
  });
  final ExamGroup group;

  /// 底部題目卡片的高度：最後一行要能捲到它上面
  final double bottom;
  final int current;
  final Map<int, int> picks;
  final ValueChanged<String> onWord;
  @override
  State<_Passage> createState() => _PassageState();
}

class _PassageState extends State<_Passage> {
  late List<String> _paras;
  late List<GlobalKey> _keys;

  void _prepare() {
    _paras = widget.group.passage!.split('\n\n');
    _keys = [for (final _ in _paras) GlobalKey()];
  }

  void _scroll(Duration d) {
    final i = _paras.indexWhere((p) => p.contains('⟨${widget.current}⟩'));
    final ctx = i < 0 ? null : _keys[i].currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: d, curve: Curves.easeOutCubic);
    }
  }

  @override
  void initState() {
    super.initState();
    _prepare();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scroll(Duration.zero);
    });
  }

  @override
  void didUpdateWidget(_Passage old) {
    super.didUpdateWidget(old);
    if (old.group != widget.group) _prepare();
    if (old.current != widget.current) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scroll(const Duration(milliseconds: 300));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final filled = <int, (String, bool)>{};
    for (final q in g.questions) {
      final pick = widget.picks[q.n];
      if (pick == null) continue;
      final opts = g.optionsOf(q);
      filled[q.n] = (
        q.answer < opts.length ? opts[q.answer] : '',
        pick == q.answer,
      );
    }
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(22, 12, 22, widget.bottom + 16),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, para) in _paras.indexed)
              Padding(
                key: _keys[i],
                padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                child: PassageText(
                  text: para,
                  current: g.kind == 'reading' ? null : widget.current,
                  filled: filled,
                  onWord: widget.onWord,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 文章鋪滿整頁，題目在底部可上下拉的卡片裡：收起來專心讀，拉上來作答（同 iOS）
class _PassageQuestion extends StatefulWidget {
  const _PassageQuestion({
    super.key,
    required this.open,
    required this.index,
    required this.bottom,
    required this.passage,
    required this.question,
  });
  final bool open;
  final int index;
  final double bottom;
  final Widget Function(double height) passage;
  final Widget question;
  @override
  State<_PassageQuestion> createState() => _PassageQuestionState();
}

class _PassageQuestionState extends State<_PassageQuestion> {
  static const _handle = 26.0;
  late bool _open = widget.open;
  double _drag = 0, _content = 0;
  bool _dragging = false;
  final _key = GlobalKey();

  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final h = _key.currentContext?.size?.height ?? 0;
    if ((h - _content).abs() > .5) setState(() => _content = h);
  });

  void _set(bool open) => setState(() {
    _open = open;
    _drag = 0;
    _dragging = false;
  });

  Widget _grip(Widget child) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => _set(!_open),
    onVerticalDragUpdate: (d) => setState(() {
      _dragging = true;
      _drag += d.delta.dy;
    }),
    onVerticalDragEnd: (d) {
      final v = d.primaryVelocity ?? 0;
      final go = _drag + v * .15;
      _set(go < -40 || (go <= 40 && _open));
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    _measure();
    return LayoutBuilder(
      builder: (context, box) {
        final closed = 104 + widget.bottom;
        final open = min(_handle + _content, box.maxHeight * .68);
        final rest = _open ? max(open, closed) : closed;
        final height = (rest - _drag).clamp(
          closed,
          max(closed, box.maxHeight * .86),
        );
        final shape = BorderRadius.vertical(
          top: Radius.circular(Radii.section),
        );
        return Stack(
          children: [
            Positioned.fill(child: widget.passage(rest)),
            Positioned(
              left: -inkLine,
              right: -inkLine,
              bottom: -inkLine,
              child: AnimatedContainer(
                duration: _dragging
                    ? Duration.zero
                    : const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                height: height.toDouble(),
                clipBehavior: Clip.antiAlias,
                foregroundDecoration: BoxDecoration(
                  borderRadius: shape,
                  border: Border.all(color: p.inkOutline, width: inkLine),
                ),
                decoration: BoxDecoration(color: p.bg, borderRadius: shape),
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: IgnorePointer(child: PaperGrain()),
                    ),
                    Positioned.fill(
                      child: Column(
                        children: [
                          Semantics(
                            button: true,
                            label: _open ? '收起題目' : '展開題目',
                            child: _grip(
                              SizedBox(
                                height: _handle,
                                width: double.infinity,
                                child: Center(
                                  child: Container(
                                    width: 40,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: p.sec.withValues(alpha: .45),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Stack(
                              children: [
                                SingleChildScrollView(
                                  key: ValueKey(widget.index),
                                  physics: _open
                                      ? null
                                      : const NeverScrollableScrollPhysics(),
                                  child:
                                      NotificationListener<
                                        SizeChangedLayoutNotification
                                      >(
                                        onNotification: (_) {
                                          _measure();
                                          return true;
                                        },
                                        child: SizeChangedLayoutNotifier(
                                          child: Padding(
                                            key: _key,
                                            padding: EdgeInsets.fromLTRB(
                                              20 + inkLine,
                                              0,
                                              20 + inkLine,
                                              widget.bottom + 16,
                                            ),
                                            child: widget.question,
                                          ),
                                        ),
                                      ),
                                ),
                                // 收起來時整張都是拉柄：點一下就展開，不會誤選到露出來的選項
                                if (!_open)
                                  Positioned.fill(
                                    child: _grip(const SizedBox.expand()),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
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

/// 試題文字：每個字都能點來查，⟨n⟩ 畫成有編號的空格，答完填入答案；‹這樣› 的字劃底線
class PassageText extends StatefulWidget {
  const PassageText({
    super.key,
    required this.text,
    this.current,
    this.filled = const {},
    this.style,
    required this.onWord,
  });
  final String text;
  final int? current;
  final Map<int, (String, bool)> filled;
  final TextStyle? style;
  final ValueChanged<String> onWord;
  @override
  State<PassageText> createState() => _PassageTextState();
}

class _PassageTextState extends State<PassageText> {
  static final _blank = RegExp(r'⟨(\d+)⟩');

  /// 會考的註解是「address 地址」：點字典要查的只有英文那段
  static final _notWord = RegExp('[‹›\u3000-\u9fff\uff00-\uffef]');
  final _taps = <TapGestureRecognizer>[];

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    _clear();
    final style = widget.style ?? ts(F.body, h: 1.5);
    final spans = <InlineSpan>[];
    var underlined = false;
    void add(String piece, [GestureRecognizer? tap]) {
      if (piece.isEmpty) return;
      spans.add(
        TextSpan(
          text: piece,
          recognizer: tap,
          style: underlined
              ? const TextStyle(decoration: TextDecoration.underline)
              : null,
        ),
      );
    }

    // 換行自己算一個，前後才不會跟單字黏在一起
    final tokens = widget.text
        .replaceAll('\n', ' \n ')
        .split(' ')
        .where((t) => t.isNotEmpty);
    var lineStart = true;
    for (final s in tokens) {
      if (s == '\n') {
        spans.add(const TextSpan(text: '\n'));
        lineStart = true;
        continue;
      }
      if (!lineStart) add(' ');
      lineStart = false;
      final m = _blank.firstMatch(s);
      if (m != null) {
        final n = int.parse(m[1]!);
        final fill = widget.filled[n];
        spans
          ..add(TextSpan(text: s.substring(0, m.start)))
          ..add(
            TextSpan(
              text: fill != null ? '($n) ${fill.$1}' : ' ($n) ______',
              style: TextStyle(
                fontWeight: w7,
                color: fill == null
                    ? p.hsnuNavy
                    : (fill.$2 ? p.hsnuSky : p.hsnuMagenta),
                backgroundColor: fill == null && n == widget.current
                    ? p.hsnuSkyFill
                    : null,
              ),
            ),
          )
          ..add(TextSpan(text: s.substring(m.end)));
        continue;
      }
      final word = stripPunct(s.replaceAll(_notWord, ''));
      TapGestureRecognizer? tap;
      if (word.contains(RegExp('[A-Za-z]'))) {
        _taps.add(
          tap = TapGestureRecognizer()..onTap = () => widget.onWord(word),
        );
      }
      s.splitMapJoin(
        RegExp('[‹›]'),
        onMatch: (m) {
          underlined = m[0] == '‹';
          return '';
        },
        onNonMatch: (piece) {
          add(piece, tap);
          return '';
        },
      );
    }
    return Text.rich(
      TextSpan(children: spans),
      style: style,
      // 彎引號、破折號會換到備用字體，行高固定才不會忽寬忽窄
      strutStyle: StrutStyle.fromTextStyle(style, forceStrutHeight: true),
      semanticsLabel: widget.text
          .replaceAll(RegExp('[‹›]'), '')
          .replaceAllMapped(_blank, (m) => '第${m[1]}題空格'),
    );
  }
}

enum AnswerState { idle, used, right, wrong }

/// 答案卡選項：字母方格像鉛筆塗卡，答對塗天藍、答錯塗紫紅
class AnswerOption extends StatelessWidget {
  const AnswerOption({
    super.key,
    required this.letter,
    required this.text,
    required this.state,
    this.onTap,
    this.minHeight = 54,
  });
  final String letter, text;
  final AnswerState state;
  final VoidCallback? onTap;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final right = state == AnswerState.right,
        wrong = state == AnswerState.wrong;
    final marked = right || wrong;
    return Tap(
      dim: false,
      onTap: onTap,
      card: (shift) => Opacity(
        opacity: state == AnswerState.used ? .45 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: BoxConstraints(minHeight: minHeight),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: inkDecoration(
            p,
            shift: shift,
            fill: Color.alphaBlend(
              right ? p.hsnuSkyFill : (wrong ? p.hsnuMagentaFill : p.card),
              p.card,
            ),
            radius: Radii.lg,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: right
                      ? p.hsnuSky
                      : (wrong ? p.hsnuMagenta : Colors.transparent),
                  shape: CircleBorder(
                    side: BorderSide(
                      color: marked
                          ? Colors.transparent
                          : p.hsnuNavy.withValues(alpha: .5),
                      width: 1.5,
                    ),
                  ),
                ),
                child: Text(
                  letter,
                  style: ts(
                    F.sub,
                    w: w7,
                    mono: true,
                    c: marked ? Colors.white : p.hsnuNavy,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // 單字選項太長就縮小，不要從字中間斷行
              Expanded(
                child: text.contains(' ')
                    ? Text(text, style: ts(F.headline, w: w6))
                    : FitText(text, style: ts(F.headline, w: w6)),
              ),
              if (right)
                Icon(
                  SFIcons.checkmark,
                  size: 20,
                  color: p.hsnuSky,
                  semanticLabel: '正確答案',
                ),
              if (wrong)
                Icon(
                  SFIcons.xmark,
                  size: 20,
                  color: p.hsnuMagenta,
                  semanticLabel: '答錯',
                ),
            ],
          ),
        ),
      ),
    );
  }
}
