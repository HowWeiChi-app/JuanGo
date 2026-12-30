// 進階分析（捲字 Pro）的算法：學習建議、考試進度預估、弱點。全部用手機裡的作答紀錄算，不問 AI。
// iOS 的在 StudyAnalysis.swift，算法和文字兩邊要一樣。

import 'dart:math';

import 'models.dart';

/// 要準備的考試：範圍是大考第 1 至 top 級。need：目標是第 1 至 n 級時每天要幾個新字，
/// 由考前倒數（ExamPlan）算好傳進來，兩個畫面的數字才會一樣；超過 100 個的記 101
typedef Exam = ({String name, int top, int days, Map<int, int> need});

/// 查單字的原形、級數和詞性
typedef WordInfo = ({String word, String level, String pos});

/// 照近 14 天學新字的速度，考前學得完多少
class Forecast {
  Forecast(this.exam);
  final Exam exam;
  int learned = 0, total = 0;

  /// 近 14 天（剛開始用的人從第一次練習算起）新學會幾個字、一共幾天；不到 3 天不預估
  int recent = 0, span = 0;

  /// 考前學得完的範圍（第 1 至幾級）和每天幾個新字，都學不完是 0；from 是還沒學完的最低一級
  int from = 1, goal = 0, perDay = 0;

  /// 能學新字的天數：最後兩週只複習，和考前倒數（ExamPlan）一樣
  int get studyDays => max(0, exam.days - StudyAnalysis.reviewDays);
  bool get known => span >= StudyAnalysis.minSpan;
  int get predicted =>
      min(total, learned + (span == 0 ? 0 : recent * studyDays ~/ span));

  /// 每天新學幾個；有學但不到 1 個算 1
  int get pace =>
      recent == 0 || span == 0 ? 0 : max(1, (recent / span).round());

  /// 全部學完每天要幾個；超過 100 個是 101
  int get needed => exam.need[exam.top] ?? 0;

  /// 每天學到上限 100 個也學不完
  bool get tooLate => needed > 100;

  /// 值得改成比較小的目標：時間不夠，或照近期速度跟不上
  bool get suggests => goal > 0 && goal < exam.top && (known || tooLate);
  bool get finished => learned >= total;
}

/// 一類單字的複習結果
class WeakGroup {
  const WeakGroup({
    this.level,
    this.pos,
    this.answers = 0,
    this.good = 0,
    this.words = 0,
    this.missed = const [],
  });
  final String? level, pos;

  /// words：練過幾個不同的字
  final int answers, good, words;

  /// 錯越多越前面，最多 20 個
  final List<String> missed;
  String get name =>
      '${level == null ? '' : '第$level級'}${StudyAnalysis.posNames[pos] ?? ''}';
  int get accuracy => StudyAnalysis.percent(good, answers);
}

enum AdviceAction { due, weak }

typedef Advice = ({String text, AdviceAction? action});

class _Tally {
  int answers = 0, good = 0;
  final words = <String>{};
  final missed = <String, (int, DateTime)>{};
}

class StudyAnalysis {
  static const reviewDays = 14, paceDays = 14, minSpan = 3;

  /// 弱點看近 60 天的複習；一類至少 10 次作答、5 個字才列；比整體低 5% 以上、多錯 3 題以上才算弱
  static const weakDays = 60,
      minAnswers = 10,
      minWords = 5,
      weakGap = 5,
      practiceMax = 20,
      dueMany = 30;
  static const minExtra = 3.0;
  static const posOrder = ['n.', 'v.', 'adj.', 'adv.'];
  static const posNames = {'n.': '名詞', 'v.': '動詞', 'adj.': '形容詞', 'adv.': '副詞'};

  static int percent(int n, int of) => of == 0 ? 0 : (n * 100 / of).round();
  static String range(int top) => '第 1 至 $top 級';

  /// [learned]：學過（練過一次）的單字；[totals]：第 1 至 6 級各有幾個字；[lookup]：字典裡沒有就回 null
  StudyAnalysis({
    required List<ReviewLog> logs,
    required Iterable<String> learned,
    required Set<String> saved,
    required int due,
    required Exam? exam,
    required Map<String, int> totals,
    required WordInfo? Function(String) lookup,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final today = startOfDay(at);
    DateTime ago(int n) => addDays(today, -n);

    final seen = <String, WordInfo?>{};
    WordInfo? info(String t) => seen.putIfAbsent(t, () => lookup(t));

    if (exam != null) {
      forecast = _forecast(exam, logs, learned, totals, info, at);
    }

    // 弱點：第一次學的新字答不出來是正常的，不算
    final tally = <String, _Tally>{};
    for (final l in logs) {
      if (l.wasNew ||
          l.date.isBefore(ago(weakDays - 1)) ||
          l.date.isAfter(at)) {
        continue;
      }
      final i = info(l.term);
      if (i == null) continue;
      answers++;
      if (l.result == 2) good++;
      final level = examLevels.contains(i.level) ? i.level : '';
      final main = i.pos.split('/').first;
      final pos = posNames.containsKey(main) ? main : '';
      for (final key in {'$level|', '|$pos', '$level|$pos'}) {
        final t = tally.putIfAbsent(key, _Tally.new)
          ..answers += 1
          ..words.add(i.word);
        if (l.result == 2) {
          t.good++;
        } else if (saved.contains(l.term)) {
          final m = t.missed[l.term];
          t.missed[l.term] = (
            (m?.$1 ?? 0) + 1,
            m != null && m.$2.isAfter(l.date) ? m.$2 : l.date,
          );
        }
      }
    }
    WeakGroup? group(String? level, String? pos) {
      final t = tally['${level ?? ''}|${pos ?? ''}'];
      if (t == null || t.answers < minAnswers || t.words.length < minWords) {
        return null;
      }
      final missed = t.missed.entries.toList()
        ..sort((a, b) {
          final n = b.value.$1.compareTo(a.value.$1);
          if (n != 0) return n;
          final d = b.value.$2.compareTo(a.value.$2);
          return d != 0 ? d : a.key.compareTo(b.key);
        });
      return WeakGroup(
        level: level,
        pos: pos,
        answers: t.answers,
        good: t.good,
        words: t.words.length,
        missed: [for (final e in missed.take(practiceMax)) e.key],
      );
    }

    byLevel = [for (final lv in examLevels) ?group(lv, null)];
    byPos = [for (final p in posOrder) ?group(null, p)];
    // 比整體多錯最多題的那一類；先看「級數＋詞性」，資料不夠細才看單一級數或詞性
    final overall = answers == 0 ? 0.0 : good / answers;
    WeakGroup? worst(List<WeakGroup> groups) {
      WeakGroup? best;
      var most = 0.0;
      for (final g in groups) {
        if (g.missed.isEmpty || percent(good, answers) - g.accuracy < weakGap) {
          continue;
        }
        final extra = overall * g.answers - g.good;
        if (extra >= minExtra - 1e-9 && extra > most + 1e-9) {
          best = g;
          most = extra;
        }
      }
      return best;
    }

    weakest =
        worst([
          for (final lv in examLevels)
            for (final p in posOrder) ?group(lv, p),
        ]) ??
        worst([...byLevel, ...byPos]);
    advice = advise(forecast, weakest, due: due, enough: hasGroups);
  }

  /// 沒開考前倒數、考試日期已過時是 null
  Forecast? forecast;
  int answers = 0, good = 0;
  List<WeakGroup> byLevel = [], byPos = [];
  WeakGroup? weakest;
  List<Advice> advice = [];

  /// 有任何一類的資料夠多，可以談弱點
  bool get hasGroups => byLevel.isNotEmpty || byPos.isNotEmpty;
  int? get accuracy => answers == 0 ? null : percent(good, answers);

  static Forecast _forecast(
    Exam exam,
    List<ReviewLog> logs,
    Iterable<String> learned,
    Map<String, int> totals,
    WordInfo? Function(String) info,
    DateTime at,
  ) {
    final today = startOfDay(at);
    DateTime ago(int n) => addDays(today, -n);
    final range = examLevels.take(max(1, exam.top)).toList();
    final known = {for (final lv in range) lv: <String>{}};
    for (final t in learned) {
      final i = info(t);
      if (i != null) known[i.level]?.add(i.word);
    }
    final f = Forecast(exam)
      ..total = range.fold(0, (n, lv) => n + (totals[lv] ?? 0))
      ..learned = known.values.fold(0, (n, s) => n + s.length);
    DateTime? first;
    for (final l in logs) {
      if (first == null || l.date.isBefore(first)) first = l.date;
    }
    if (first != null && !first.isAfter(at)) {
      final d = startOfDay(first);
      f.span = min(
        paceDays,
        DateTime.utc(
              today.year,
              today.month,
              today.day,
            ).difference(DateTime.utc(d.year, d.month, d.day)).inDays +
            1,
      );
    }
    final fresh = <String>{};
    for (final l in logs) {
      if (!l.wasNew ||
          l.date.isBefore(ago(paceDays - 1)) ||
          l.date.isAfter(at)) {
        continue;
      }
      final i = info(l.term);
      if (i != null && (known[i.level]?.contains(i.word) ?? false)) {
        fresh.add(i.word);
      }
    }
    f.recent = fresh.length;
    plan(f, [for (final lv in range) (totals[lv] ?? 0) - known[lv]!.length]);
    return f;
  }

  /// 考前學得完的範圍：每天的新字不超過平常的 1.5 倍（至少 20、最多 100 個）
  static void plan(Forecast f, List<int> left) {
    final first = left.indexWhere((n) => n > 0);
    if (first < 0) return;
    f.from = first + 1;
    if (f.studyDays == 0) return;
    final limit = min(
      100,
      max(
        20,
        f.span == 0 ? 0 : (f.recent * 3 + f.span * 2 - 1) ~/ (f.span * 2),
      ),
    );
    // 考前倒數的目標最少是第 1 至 2 級；已經學完的範圍不必再當目標
    for (var top = left.length; top > max(1, first); top--) {
      final n = f.exam.need[top];
      if (n != null && n <= limit) {
        f
          ..goal = top
          ..perDay = n;
        return;
      }
    }
  }

  static String _pace(Forecast f) {
    final all = range(f.exam.top);
    final goal = '建議改以${range(f.goal)}為目標，每天新學 ${f.perDay} 個單字。';
    if (f.goal == f.exam.top || (!f.known && !f.tooLate)) {
      return '每天新學 ${f.needed} 個單字，即可在考前兩週學完$all。';
    }
    if (f.tooLate) {
      return '剩餘時間不足以學完$all，${f.goal > 0 ? goal : '請從第 ${f.from} 級開始學習。'}';
    }
    if (f.goal > 0) return '依近期速度難以學完$all，$goal';
    return '每天需新學 ${f.needed} 個單字才能學完$all，請從第 ${f.from} 級開始學習。';
  }

  static List<Advice> advise(
    Forecast? f,
    WeakGroup? weak, {
    required int due,
    required bool enough,
  }) {
    if (f != null && f.exam.days == 0) {
      return [(text: '今天就是${f.exam.name}，請放鬆心情。', action: null)];
    }
    final left = f == null ? '' : '距${f.exam.name}還有 ${f.exam.days} 天，';
    final list = <Advice>[
      if (f != null && f.studyDays == 0)
        due > 0
            ? (text: '$left請先複習到期的 $due 個單字，暫停學習新字。', action: AdviceAction.due)
            : (text: '$left請以複習為主，暫停學習新字。', action: null)
      else if (due >= dueMany)
        (text: '有 $due 個單字待複習，請先複習，再學習新字。', action: AdviceAction.due),
      if (weak != null)
        (
          text: '「${weak.name}」是目前最弱的部分，請練習近期未答對的 ${weak.missed.length} 個單字。',
          action: AdviceAction.weak,
        ),
      if (f != null && f.studyDays > 0 && !f.finished)
        (text: _pace(f), action: null),
    ];
    if (list.isEmpty) {
      list.add((
        text: enough ? '目前沒有明顯的弱點，請維持每天練習。' : '再多複習幾次，即可分析弱點。',
        action: null,
      ));
    }
    return list;
  }
}
