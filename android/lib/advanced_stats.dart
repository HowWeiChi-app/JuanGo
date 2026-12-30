// 進階分析（捲字 Pro）：學習建議、考試進度預估、弱點（算法在 study_analysis.dart），AI 錯因分析（mistake_analysis.dart），再加常錯字、學測詞彙涵蓋率、每週報告。
// iOS 的在 AdvancedStats.swift，算法和文字兩邊要一樣。

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'badges.dart' show ThinBar;
import 'dev_demo.dart';
import 'cloud.dart' show CloudFailure;
import 'cloud_ai.dart';
import 'dictionary.dart';
import 'ink.dart';
import 'mistake_analysis.dart';
import 'models.dart';
import 'pro.dart';
import 'profile_tab.dart' show SettingsPage, dailyPlanPage;
import 'settings.dart';
import 'sheets.dart';
import 'store.dart';
import 'study_analysis.dart';
import 'study_flow.dart';
import 'theme.dart';
import 'widgets.dart';

int? _percent(int n, int of) => of == 0 ? null : (n * 100 / of).round();

/// 一週（週一開始）。before 是拿來比較的前一週；還沒過完的本週只和上週的同一段時間比
class WeekReport {
  WeekReport(this.start);
  final DateTime start;

  /// 週一到週日，每天練了幾個不同的單字
  List<int> days = List.filled(7, 0);
  int words = 0, answers = 0, good = 0, fresh = 0;
  int beforeWords = 0, beforeAnswers = 0, beforeGood = 0;

  int get active => days.where((n) => n > 0).length;
  int? get accuracy => _percent(good, answers);
  int? get beforeAccuracy => _percent(beforeGood, beforeAnswers);

  /// 和前一週比的一句話；兩週都沒練就不寫
  String? comparison({required bool partial}) {
    if (answers == 0 && beforeAnswers == 0) return null;
    final than = partial ? '上週同期' : '前一週';
    if (beforeAnswers == 0) return '$than沒有練習紀錄。';
    final d = words - beforeWords;
    var s = d == 0
        ? '練習的單字數和$than相同'
        : '比$than${d > 0 ? '多' : '少'}練 ${d.abs()} 個單字';
    final a = accuracy, b = beforeAccuracy;
    if (a != null && b != null) {
      s += a == b ? '，答對率相同' : '，答對率${a > b ? '提高' : '降低'} ${(a - b).abs()}%';
    }
    return '$s。';
  }
}

typedef Missed = ({String term, int count});

class Coverage {
  const Coverage(this.level, this.learned, this.total);
  final String level;
  final int learned, total;
  int get percent => percentOf(learned, total);

  /// 學過就至少 1%，沒全部學完不寫 100%
  static int percentOf(int n, int of) => n <= 0 || of <= 0
      ? 0
      : n >= of
      ? 100
      : (n * 100 / of).round().clamp(1, 99);
}

class AdvancedStats {
  /// 常錯字：近 30 天答「不會」至少 2 次、還在字庫裡的字，最多 10 個
  static const missedDays = 30, missedMin = 2, missedTop = 10;

  /// [learnedTerms]：學過（練過一次）的單字；[saved]：字庫裡現有的單字
  AdvancedStats({
    required List<ReviewLog> logs,
    required Iterable<String> learnedTerms,
    required Set<String> saved,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final today = startOfDay(at);
    final monday = addDays(today, 1 - today.weekday);
    thisWeek = _week(
      logs,
      monday,
      DateTime(at.year, at.month, at.day - 7, at.hour, at.minute, at.second),
    );
    lastWeek = _week(logs, addDays(monday, -7), addDays(monday, -7));

    final since = addDays(today, 1 - missedDays);
    final wrong = <String, (int, DateTime)>{};
    for (final l in logs) {
      if (l.result != 0 || l.date.isBefore(since) || !saved.contains(l.term)) {
        continue;
      }
      final w = wrong[l.term];
      wrong[l.term] = (
        (w?.$1 ?? 0) + 1,
        w != null && w.$2.isAfter(l.date) ? w.$2 : l.date,
      );
    }
    // 錯最多的在前；一樣多就最近錯的在前，再一樣照字母
    final rows = wrong.entries.where((e) => e.value.$1 >= missedMin).toList()
      ..sort((a, b) {
        final n = b.value.$1.compareTo(a.value.$1);
        if (n != 0) return n;
        final d = b.value.$2.compareTo(a.value.$2);
        return d != 0 ? d : a.key.compareTo(b.key);
      });
    missed = [
      for (final e in rows.take(missedTop)) (term: e.key, count: e.value.$1),
    ];

    final known = {for (final lv in examLevels) lv: <String>{}};
    for (final t in learnedTerms) {
      final e = Dict.lookup(t);
      if (e != null) known[e.lv]?.add(e.w);
    }
    coverage = [
      for (final lv in examLevels)
        Coverage(lv, known[lv]!.length, Dict.entriesOfLevel(lv).length),
    ];
  }

  late WeekReport thisWeek, lastWeek;
  late List<Missed> missed;
  late List<Coverage> coverage;
  int get learned => coverage.fold(0, (n, c) => n + c.learned);
  int get total => coverage.fold(0, (n, c) => n + c.total);

  static WeekReport _week(
    List<ReviewLog> logs,
    DateTime start,
    DateTime beforeEnd,
  ) {
    final w = WeekReport(start);
    final end = addDays(start, 7), before = addDays(start, -7);
    final days = List.generate(7, (_) => <String>{});
    final fresh = <String>{}, old = <String>{};
    for (final l in logs) {
      if (!l.date.isBefore(start) && l.date.isBefore(end)) {
        days[l.date.weekday - 1].add(l.term);
        w.answers++;
        if (l.result == 2) w.good++;
        if (l.wasNew) fresh.add(l.term);
      } else if (!l.date.isBefore(before) && l.date.isBefore(beforeEnd)) {
        old.add(l.term);
        w.beforeAnswers++;
        if (l.result == 2) w.beforeGood++;
      }
    }
    return w
      ..days = [for (final d in days) d.length]
      ..words = {for (final d in days) ...d}.length
      ..fresh = fresh.length
      ..beforeWords = old.length;
  }

  factory AdvancedStats.current() {
    final store = AppStore.shared;
    if (devOn(DevSwitch.stats)) return AdvancedStats._demo(store.wordList);
    return AdvancedStats(
      logs: store.logs,
      learnedTerms: [
        for (final w in store.wordList)
          if (w.srsLevel > 0) w.term,
      ],
      saved: {for (final w in store.wordList) w.term},
    );
  }

  /// 開發者選項的示範資料
  factory AdvancedStats._demo(List<Word> words) {
    final s = AdvancedStats(logs: [], learnedTerms: [], saved: {});
    s.thisWeek
      ..days = [24, 18, 0, 31, 12, 0, 0]
      ..words = 71
      ..answers = 128
      ..good = 101
      ..fresh = 35
      ..beforeWords = 59
      ..beforeAnswers = 96
      ..beforeGood = 70;
    s.lastWeek
      ..days = [15, 22, 20, 0, 16, 30, 8]
      ..words = 88
      ..answers = 150
      ..good = 111
      ..fresh = 42
      ..beforeWords = 90
      ..beforeAnswers = 140
      ..beforeGood = 104;
    final terms = [for (final w in words) w.term]..sort();
    s.missed = [
      for (final (i, t) in terms.take(6).indexed)
        (term: t, count: const [7, 5, 4, 3, 2, 2][i]),
    ];
    s.coverage = [
      for (final (i, c) in s.coverage.indexed)
        Coverage(
          c.level,
          c.total * const [82, 61, 38, 19, 7, 2][i] ~/ 100,
          c.total,
        ),
    ];
    return s;
  }
}

/// 和主頁「今日學習」同一批到期的單字
List<Word> _dueWords() => [
  for (final w in AppStore.shared.studyable)
    if (w.isDue) w,
];

StudyAnalysis _analyse() {
  final store = AppStore.shared, settings = AppSettings.shared;
  if (devOn(DevSwitch.stats)) return _demoAnalysis(store.wordList);
  final newToday = store.stats.newToday;
  final plan = ExamPlan.of(settings, store.wordList, newToday);
  final need = <int, int>{};
  for (var top = 2; plan != null && top <= max(2, plan.top); top++) {
    final p = ExamPlan.of(settings, store.wordList, newToday, goal: top);
    if (p != null) need[top] = p.capped ? 101 : p.perDay;
  }
  return StudyAnalysis(
    logs: store.logs,
    learned: [
      for (final w in store.wordList)
        if (w.srsLevel > 0) w.term,
    ],
    saved: {for (final w in store.wordList) w.term},
    due: _dueWords().length,
    exam: plan == null
        ? null
        : (name: plan.name, top: plan.top, days: plan.daysLeft, need: need),
    totals: {for (final lv in examLevels) lv: Dict.entriesOfLevel(lv).length},
    lookup: (t) {
      final e = Dict.lookup(t);
      return e == null ? null : (word: e.w, level: e.lv, pos: e.pos);
    },
  );
}

/// 開發者選項的示範資料，和 AdvancedStats 的示範數字對得上
StudyAnalysis _demoAnalysis(List<Word> words) {
  final f =
      Forecast((
          name: '學測',
          top: 6,
          days: 120,
          need: const {2: 6, 3: 12, 4: 20, 5: 29, 6: 38},
        ))
        ..learned = 2109
        ..total = 6064
        ..recent = 210
        ..span = 14;
  StudyAnalysis.plan(f, [182, 396, 626, 826, 936, 989]);
  final terms = [for (final w in words) w.term]..sort();
  final weak = WeakGroup(
    level: '3',
    pos: 'adj.',
    answers: 52,
    good: 30,
    words: 21,
    missed: terms.take(12).toList(),
  );
  return StudyAnalysis(
      logs: [],
      learned: [],
      saved: {},
      due: 0,
      exam: null,
      totals: {},
      lookup: (_) => null,
    )
    ..answers = 620
    ..good = 490
    ..byLevel = [
      for (final (lv, n, good) in const [
        ('1', 160, 147),
        ('2', 170, 143),
        ('3', 180, 122),
        ('4', 110, 78),
      ])
        WeakGroup(level: lv, answers: n, good: good, words: 40),
    ]
    ..byPos = [
      for (final (pos, n, good) in const [
        ('n.', 280, 238),
        ('v.', 180, 144),
        ('adj.', 120, 78),
        ('adv.', 40, 30),
      ])
        WeakGroup(pos: pos, answers: n, good: good, words: 30),
    ]
    ..weakest = weak
    ..forecast = f
    ..advice = StudyAnalysis.advise(f, weak, due: 34, enough: true);
}

class AdvancedStatsPage extends StatefulWidget {
  const AdvancedStatsPage({super.key});

  @override
  State<AdvancedStatsPage> createState() => _AdvancedStatsPageState();
}

class _AdvancedStatsPageState extends State<AdvancedStatsPage> {
  static const _names = ['一', '二', '三', '四', '五', '六', '日'];
  bool _last = false;
  late AdvancedStats _stats;
  late StudyAnalysis _analysis;
  late List<Mistake> _mistakes;
  bool _running = false;
  String? _error;
  Object? _seen;

  /// 練完、同步進來新紀錄、改了考試設定或換了一天才重算，不是每次重畫都掃一遍
  void _refresh() {
    final s = AppStore.shared, e = AppSettings.shared;
    final now = (
      s.logs.length,
      s.wordList.length,
      devOn(DevSwitch.stats),
      _dueWords().length,
      startOfDay(DateTime.now()),
      (e.examOn, e.examName, e.examTop, e.examDate),
    );
    if (_seen == now) return;
    _stats = AdvancedStats.current();
    _analysis = _analyse();
    _mistakes = Mistake.pick(
      s.logs,
      saved: {for (final w in s.wordList) w.term},
    );
    _seen = now;
  }

  void _start(AdviceAction action) {
    final words = action == AdviceAction.due
        ? _dueWords()
        : [
            for (final t in _analysis.weakest?.missed ?? const <String>[])
              ?AppStore.shared.word(t),
          ];
    if (words.isEmpty) return;
    unawaited(
      startStudy(context, action == AdviceAction.due ? '待複習' : '弱點練習', words),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([appData, ProStore.shared]),
    builder: (context, _) {
      final p = Palette.of(context);
      _refresh();
      final s = _stats, a = _analysis;
      final missed = [
        for (final m in s.missed)
          if (AppStore.shared.word(m.term) case final w?) (m.count, w),
      ];
      return NavPage(
        title: '進階分析',
        large: true,
        slivers: [
          Sec(
            header: '學習建議',
            children: [
              for (final x in a.advice)
                RowTile(
                  titleWidget: Text(x.text, style: ts(F.body)),
                  chevron: x.action != null,
                  onTap: x.action == null ? null : () => _start(x.action!),
                ),
            ],
          ),
          _forecast(p, a.forecast),
          _weak(p, a),
          _causes(p),
          Sec(
            header: '常錯字',
            footer:
                '近 ${AdvancedStats.missedDays} 天答「不會」至少 ${AdvancedStats.missedMin} 次的單字。',
            children: [
              if (missed.isEmpty)
                RowTile(title: '目前沒有常錯的單字。', titleColor: p.sec),
              for (final (n, w) in missed) _missedRow(p, n, w),
              if (missed.isNotEmpty)
                RowTile(
                  title: '練習這 ${missed.length} 個單字',
                  titleColor: p.accent,
                  onTap: () => unawaited(
                    startStudy(context, '常錯字', [for (final m in missed) m.$2]),
                  ),
                ),
            ],
          ),
          Sec(
            header: '學測詞彙涵蓋率',
            footer: '依大考中心《高中英文參考詞彙表》第 1 至 6 級計算，練習過一次即計入。',
            children: [_coverage(p, s)],
          ),
          Sec(header: '每週報告', children: [_week(p, s)]),
        ],
      );
    },
  );

  Widget _week(Palette p, AdvancedStats s) {
    final w = _last ? s.lastWeek : s.thisWeek;
    final top = max(1, w.days.reduce(max));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Segmented<bool>(
            items: const [(false, '本週'), (true, '上週')],
            value: _last,
            onChanged: (v) => setState(() => _last = v),
          ),
          const SizedBox(height: 16),
          Text(
            '${monthDay(w.start)} – ${monthDay(addDays(w.start, 6))}',
            style: ts(F.sub, w: w6, c: p.sec),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, n) in w.days.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    label: '週${_names[i]}，練了 $n 個單字',
                    child: ExcludeSemantics(
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$n',
                              style: ts(F.cap, w: w7, c: n > 0 ? p.ink : p.ter),
                            ),
                          ),
                          const SizedBox(height: 6),
                          // 整欄固定一樣高，切換本週、上週時卡片不會忽高忽低
                          SizedBox(
                            height: 80,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: AnimatedContainer(
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                                height: 6 + 74 * n / top,
                                decoration: ShapeDecoration(
                                  color: n == 0
                                      ? p.sec.withValues(alpha: .18)
                                      : p.accent.withValues(
                                          alpha: n == top ? 1 : .55,
                                        ),
                                  shape: inkShape(Radii.sm),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _names[i],
                            style: ts(F.cap2, w: w7, c: p.sec),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          _numbers(p, [
            ('${w.words}', '單字'),
            (w.accuracy == null ? '—' : '${w.accuracy}%', '答對率'),
            ('${w.fresh}', '新學'),
            ('${w.active} 天', '有練習'),
          ]),
          const SizedBox(height: 16),
          // 兩週的說明疊在一起、只顯示一句：高度取比較長的那句
          IndexedStack(
            index: _last ? 1 : 0,
            children: [
              Text(
                s.thisWeek.comparison(partial: true) ?? '本週尚未練習。',
                style: ts(F.sub, c: p.sec),
              ),
              Text(
                s.lastWeek.comparison(partial: false) ?? '上週沒有練習紀錄。',
                style: ts(F.sub, c: p.sec),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _numbers(Palette p, List<(String, String)> items) => Row(
    children: [
      for (final (i, (n, label)) in items.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: MergeSemantics(
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(n, style: ts(F.title3, w: w7)),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: ts(F.cap, w: w6, c: p.sec),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );

  Widget _forecast(Palette p, Forecast? f) {
    if (f == null) {
      return Sec(
        header: '考試進度預估',
        footer: '設定考試日期後，即可預估考前能學完多少單字。',
        children: [
          RowTile(
            title: '設定考試日期',
            titleColor: p.accent,
            chevron: true,
            onTap: () => pushPage(context, dailyPlanPage()),
          ),
        ],
      );
    }
    final n = f.known ? f.predicted : f.learned;
    return Sec(
      header: '考試進度預估',
      footer: '依近 14 天學習新字的速度計算；最後兩週僅複習，不計入新字。',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _headline(
                p,
                '${Coverage.percentOf(n, f.total)}%',
                f.known
                    ? '預計考前學過 $n / ${f.total} 個單字'
                    : '目前學過 $n / ${f.total} 個單字，練習滿 3 天即可預估',
              ),
              const SizedBox(height: 14),
              ThinBar(
                value: f.total == 0 ? 0 : f.learned / f.total,
                ghost: f.total == 0 ? 0 : n / f.total,
                height: 8,
              ),
              const SizedBox(height: 14),
              _numbers(p, [
                ('${f.exam.days} 天', '距${f.exam.name}'),
                ('${Coverage.percentOf(f.learned, f.total)}%', '目前'),
                (f.known ? '${f.pace} 個' : '—', '平均每天'),
                (
                  f.studyDays == 0 || f.finished
                      ? '—'
                      : f.needed > 100
                      ? '100+ 個'
                      : '${f.needed} 個',
                  '學完每天需',
                ),
              ]),
            ],
          ),
        ),
        if (f.suggests)
          RowTile(
            titleWidget: Text(
              '將考前倒數的目標改為${StudyAnalysis.range(f.goal)}',
              style: ts(F.body, c: p.accent),
            ),
            onTap: () {
              if (!devOn(DevSwitch.stats)) {
                AppSettings.shared.update((x) => x.examTop = f.goal);
              }
            },
          ),
      ],
    );
  }

  Widget _weak(Palette p, StudyAnalysis a) {
    final w = a.weakest;
    return Sec(
      header: '弱點分析',
      footer: '依近 ${StudyAnalysis.weakDays} 天的複習計算，不含第一次學習的新字。',
      children: [
        if (!a.hasGroups)
          RowTile(title: '再多複習幾次，即可分析弱點。', titleColor: p.sec)
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  w == null ? '目前沒有明顯的弱點' : '最弱：${w.name}',
                  style: ts(F.title3, w: w7),
                ),
                const SizedBox(height: 2),
                Text(
                  '${w == null ? '' : '答對率 ${w.accuracy}%，'}整體答對率 ${a.accuracy ?? 0}%',
                  style: ts(F.sub, c: p.sec),
                ),
                for (final (title, groups) in [
                  ('依級數', a.byLevel),
                  ('依詞性', a.byPos),
                ])
                  if (groups.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      title,
                      style: ts(F.foot, w: w6, c: p.sec),
                    ),
                    for (final g in groups)
                      _bar(p, g.name, '答對率 ${g.accuracy}%', g.good / g.answers),
                  ],
              ],
            ),
          ),
        if (w != null && w.missed.isNotEmpty)
          RowTile(
            titleWidget: Text(
              '練習${w.name}近期未答對的 ${w.missed.length} 個單字',
              style: ts(F.body, c: p.accent),
            ),
            onTap: () => _start(AdviceAction.weak),
          ),
      ],
    );
  }

  /// 開發者選項的示範資料
  static final _demoReport = MistakeReport([
    const MistakeGroup(
      '字形相近',
      'adapt 與 adopt 只差一個母音，您曾將 adapt 選成 adopt；兩者意思完全不同。',
      'adapt 含有 apt（合適的），表示調整到合適；adopt 含有 opt（選擇），表示選擇採用。',
      ['adapt', 'adopt'],
    ),
    const MistakeGroup(
      '字尾不同',
      'considerable 與 considerate 可能因開頭相同而混淆，前者形容數量或程度，後者形容人。',
      '-ate 結尾的 considerate 用來形容體貼的人。',
      ['considerable', 'considerate'],
    ),
  ], DateTime.now());

  Widget _causes(Palette p) {
    final store = AppStore.shared, demo = devOn(DevSwitch.stats);
    final report = demo ? _demoReport : store.mistakeReport;
    return Sec(
      header: 'AI 錯因分析',
      footer: '由 AI 依近 ${Mistake.days} 天答錯的單字推測，內容可能有誤。',
      children: [
        if (report != null) ...[
          for (final g in report.groups) _cause(p, g),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Text(
              '${monthDay(report.date)}・${demo ? '示範資料' : CloudAI.sourceName(true)}',
              style: ts(F.foot, c: p.sec),
            ),
          ),
        ],
        if (_error != null && !demo)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            // 灰字：主題色是紅色時，紅字會和下面的按鈕分不出來
            child: Text(_error!, style: ts(F.sub, c: p.sec)),
          ),
        if (_running && !demo)
          RowTile(
            leading: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
            ),
            title: '正在分析…',
            titleColor: p.sec,
          )
        else if (_mistakes.length < Mistake.minWords && !demo) ...[
          if (report == null)
            RowTile(
              titleWidget: Text(
                '答錯的單字滿 ${Mistake.minWords} 個後，即可分析錯因。',
                style: ts(F.body, c: p.sec),
              ),
            ),
        ] else if (!CloudAI.available && !demo)
          RowTile(
            title: '開啟雲端 AI',
            titleColor: p.accent,
            chevron: true,
            onTap: () =>
                presentSheet(context, (_) => const SettingsPage(openAI: true)),
          )
        else
          RowTile(
            title: report == null ? '分析錯因' : '重新分析',
            titleColor: p.accent,
            onTap: demo ? null : _askCauses,
          ),
      ],
    );
  }

  /// 第一次先說明會送出什麼，同意了才送
  Future<void> _askCauses() async {
    final store = AppStore.shared;
    if (!store.mistakeConsent) {
      var yes = false;
      await showAlert(
        context,
        '傳送常錯的單字？',
        message: '常錯的單字（含詞性、意思）、錯誤次數與答錯時的答案會傳送至捲字伺服器及 Anthropic 公司的 Claude AI 進行分析，不會附上您的姓名或 Email。分析結果僅儲存於此手機。',
        actions: [
          const AlertAction('不同意'),
          AlertAction('同意', bold: true, onTap: () => yes = true),
        ],
      );
      if (!yes || !mounted) return;
      store.mistakeConsent = true;
      store.save();
    }
    if (_running) return;
    final list = _mistakes, round = store.mistakeRound;
    setState(() {
      _running = true;
      _error = null;
    });
    String? error;
    try {
      final groups = await CloudAI.mistakes(list, store.word);
      if (round == store.mistakeRound) {
        // 沒有共同原因：舊的結果不能留著，和這句話會矛盾
        store.mistakeReport = groups.isEmpty
            ? null
            : MistakeReport(groups, DateTime.now());
        if (groups.isEmpty) error = '近期答錯的單字沒有明顯的共同原因，累積更多練習後可再分析一次。';
        store.save();
      }
    } on CloudFailure catch (e) {
      error = e.message;
    } catch (_) {
      error = '回應格式錯誤';
    }
    if (mounted) {
      setState(() {
        _running = false;
        _error = error;
      });
    }
  }

  Widget _cause(Palette p, MistakeGroup g) {
    final store = AppStore.shared;
    final mine = [for (final w in g.words) ?store.word(w)];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(g.title, style: ts(F.headline, w: w6)),
          const SizedBox(height: 4),
          for (final w in g.words)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Flexible(
                    child: Text(w, style: ts(F.sub, w: w6)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      store.word(w)?.primaryMeaning ??
                          Dict.lookup(w)?.zh.firstOrNull ??
                          '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(F.sub, c: p.sec),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(g.why, style: ts(F.sub)),
          if (g.tip.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('記法：${g.tip}', style: ts(F.sub, c: p.sec)),
          ],
          if (mine.isNotEmpty)
            Tap(
              onTap: () => unawaited(startStudy(context, '錯因練習', mine)),
              child: Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 6),
                child: Text(
                  '練習這 ${mine.length} 個單字',
                  style: ts(F.sub, w: w6, c: p.accent),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _headline(Palette p, String big, String text) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.end,
    spacing: 8,
    children: [
      Text(big, style: ts(40, w: w7)),
      Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(text, style: ts(F.sub, c: p.sec)),
      ),
    ],
  );

  Widget _bar(Palette p, String name, String text, double value) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: MergeSemantics(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(name, style: ts(F.sub, w: w6)),
              ),
              Text(
                text,
                style: ts(F.foot, w: w6, c: p.sec),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ThinBar(value: value),
        ],
      ),
    ),
  );

  Widget _missedRow(Palette p, int n, Word w) => RowTile(
    titleWidget: Row(
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(w.term, maxLines: 1, style: ts(F.headline, w: w6)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            w.primaryMeaning,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ts(F.sub, c: p.sec),
          ),
        ),
      ],
    ),
    trailing: Text(
      '錯 $n 次',
      style: ts(F.sub, w: w6, c: p.againInk),
    ),
    chevron: true,
    onTap: () => showWordDetail(context, w),
  );

  Widget _coverage(Palette p, AdvancedStats s) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _headline(
          p,
          '${Coverage.percentOf(s.learned, s.total)}%',
          '學過 ${s.learned} / ${s.total} 個單字',
        ),
        for (final c in s.coverage)
          _bar(
            p,
            levelLabel(c.level),
            '${c.learned} / ${c.total}・${c.percent}%',
            c.total == 0 ? 0 : c.learned / c.total,
          ),
      ],
    ),
  );
}
