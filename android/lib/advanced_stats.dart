// 進階統計（捲字 Pro）：每週報告、常錯字、學測詞彙涵蓋率。iOS 的在 AdvancedStats.swift，算法和文字兩邊要一樣。

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'badges.dart' show ThinBar;
import 'dev_demo.dart';
import 'dictionary.dart';
import 'ink.dart';
import 'models.dart';
import 'pro.dart';
import 'sheets.dart';
import 'store.dart';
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

  /// [learnedTerms]：學過（答對過一次）的單字；[saved]：字庫裡現有的單字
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

class AdvancedStatsPage extends StatefulWidget {
  const AdvancedStatsPage({super.key});

  @override
  State<AdvancedStatsPage> createState() => _AdvancedStatsPageState();
}

class _AdvancedStatsPageState extends State<AdvancedStatsPage> {
  static const _names = ['一', '二', '三', '四', '五', '六', '日'];
  bool _last = false;
  AdvancedStats? _stats;
  (int, int, bool)? _seen;

  /// 練完、同步進來新紀錄才重算，不是每次重畫都掃一遍
  AdvancedStats get _current {
    final s = AppStore.shared;
    final now = (s.logs.length, s.wordList.length, devOn(DevSwitch.stats));
    if (_stats == null || _seen != now) {
      _stats = AdvancedStats.current();
      _seen = now;
    }
    return _stats!;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([AppStore.shared, ProStore.shared]),
    builder: (context, _) {
      final p = Palette.of(context);
      final s = _current;
      final missed = [
        for (final m in s.missed)
          if (AppStore.shared.word(m.term) case final w?) (m.count, w),
      ];
      return NavPage(
        title: '進階統計',
        large: true,
        slivers: [
          Sec(
            header: '每週報告',
            children: [_week(p, _last ? s.lastWeek : s.thisWeek)],
          ),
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
            footer: '依大考中心《高中英文參考詞彙表》第 1 至 6 級計算，答對過一次即計入。',
            children: [_coverage(p, s)],
          ),
        ],
      );
    },
  );

  Widget _week(Palette p, WeekReport w) {
    final top = max(1, w.days.reduce(max));
    final note = w.comparison(partial: !_last);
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
                          AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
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
          Row(
            children: [
              for (final (n, label) in [
                ('${w.words}', '單字'),
                (w.accuracy == null ? '—' : '${w.accuracy}%', '答對率'),
                ('${w.fresh}', '新學'),
                ('${w.active} 天', '有練習'),
              ])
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
          ),
          const SizedBox(height: 16),
          Text(
            note ?? (_last ? '上週沒有練習紀錄。' : '本週尚未練習。'),
            style: ts(F.sub, c: p.sec),
          ),
        ],
      ),
    );
  }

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
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 8,
          children: [
            Text(
              '${Coverage.percentOf(s.learned, s.total)}%',
              style: ts(40, w: w7),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Text(
                '學過 ${s.learned} / ${s.total} 個單字',
                style: ts(F.sub, c: p.sec),
              ),
            ),
          ],
        ),
        for (final c in s.coverage) ...[
          const SizedBox(height: 14),
          MergeSemantics(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(levelLabel(c.level), style: ts(F.sub, w: w6)),
                    ),
                    Text(
                      '${c.learned} / ${c.total}・${c.percent}%',
                      style: ts(F.foot, w: w6, c: p.sec),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ThinBar(value: c.total == 0 ? 0 : c.learned / c.total),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}
