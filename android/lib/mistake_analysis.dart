// AI 錯因分析（捲字 Pro）：挑出常錯的單字，請 AI 說明可能錯在哪裡。這個檔只有挑字和檢查回覆，不連網路；提示詞在伺服器（functions/ai）。
// iOS 的在 MistakeAnalysis.swift，挑字和檢查回覆的規則兩邊要一樣。

import 'dart:convert';

import 'package:flutter/widgets.dart' show Characters;

import 'models.dart';

/// 一個常錯的字：近 60 天沒答對幾次、當時答成什麼（最近的在前，最多 3 個）
class Mistake {
  const Mistake(this.term, this.count, [this.answers = const []]);
  final String term;
  final int count;
  final List<String> answers;

  /// 近 60 天，最多送 20 個字，至少 3 個才分析
  static const days = 60, top = 20, minWords = 3;

  /// 新字第一次答不出來不算；有選錯或拼錯的答案才算
  static List<Mistake> pick(
    Iterable<ReviewLog> logs, {
    required Set<String> saved,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final since = addDays(startOfDay(at), 1 - days);
    final found = <String, _Found>{};
    for (final l in logs) {
      if (l.result == 2 ||
          l.date.isBefore(since) ||
          l.date.isAfter(at) ||
          !saved.contains(l.term) ||
          (l.wasNew && l.answer == null)) {
        continue;
      }
      final f = found.putIfAbsent(l.term, () => _Found(l.date))..n += 1;
      if (l.date.isAfter(f.last)) f.last = l.date;
      if (l.answer != null) f.answers.add((l.answer!, l.date));
    }
    final rows = found.entries.toList()
      ..sort((a, b) {
        final n = b.value.n.compareTo(a.value.n);
        if (n != 0) return n;
        final d = b.value.last.compareTo(a.value.last);
        return d != 0 ? d : a.key.compareTo(b.key);
      });
    return [
      for (final e in rows.take(top))
        Mistake(e.key, e.value.n, e.value.recent()),
    ];
  }

  /// 存下來的答案：小寫、收掉多餘空白，最多 40 字；空白或根本答對的回 null
  static String? clean(String? answer, String term) {
    if (answer == null) return null;
    final a = Characters(
      answer
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .where((x) => x.isNotEmpty)
          .join(' '),
    ).take(40).toString();
    return a.isEmpty || a == term.toLowerCase() ? null : a;
  }
}

class _Found {
  _Found(this.last);
  int n = 0;
  DateTime last;
  final answers = <(String, DateTime)>[];

  List<String> recent() {
    final sorted = List.of(answers)
      ..sort((a, b) {
        final d = b.$2.compareTo(a.$2);
        return d != 0 ? d : a.$1.compareTo(b.$1);
      });
    return {for (final a in sorted) a.$1}.take(3).toList();
  }
}

class MistakeGroup {
  const MistakeGroup(this.title, this.why, this.tip, this.words);
  final String title, why, tip;
  final List<String> words;
}

class MistakeReport {
  const MistakeReport(this.groups, this.date);
  final List<MistakeGroup> groups;
  final DateTime date;

  static MistakeReport? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = parseDate(j['date']), raw = j['groups'];
    if (at == null || raw is! List) return null;
    final groups = [for (final g in raw) ?_group(g)];
    return groups.isEmpty ? null : MistakeReport(groups, at);
  }

  Map<String, dynamic> toJson() => {
    'date': dateJson(date),
    'groups': [
      for (final g in groups)
        {'title': g.title, 'why': g.why, 'tip': g.tip, 'words': g.words},
    ],
  };

  static MistakeGroup? _group(Object? g) {
    if (g is! Map) return null;
    String text(String k) => g[k] is String ? g[k] as String : '';
    final words = g['words'];
    return MistakeGroup(text('title'), text('why'), text('tip'), [
      if (words is List)
        for (final w in words)
          if (w is String) w,
    ]);
  }

  static List? _raw(String text) {
    final a = text.indexOf('{'), b = text.lastIndexOf('}');
    if (a < 0 || b <= a) return null;
    try {
      final o = jsonDecode(text.substring(a, b + 1));
      return o is Map && o['groups'] is List ? o['groups'] as List : null;
    } catch (_) {
      return null;
    }
  }

  /// AI 明確回答「沒有共同原因」；格式壞掉、或寫了但都不能用的不算
  static bool foundNone(String text) => _raw(text)?.isEmpty ?? false;

  /// AI 的回覆 → 最多 3 組。每組至少要有一個送出去的字；其他的字要在字典裡查得到，免得顯示 AI 編出來的字
  static List<MistakeGroup> parse(
    String text, {
    required Set<String> sent,
    required bool Function(String) known,
  }) {
    final mine = {for (final s in sent) s.toLowerCase()};
    String trim(String s, int n) => Characters(s.trim()).take(n).toString();
    final out = <MistakeGroup>[];
    for (final raw in _raw(text) ?? const []) {
      final g = _group(raw);
      if (g == null) continue;
      final words = <String>[];
      for (final x in g.words) {
        final w = x.trim().toLowerCase();
        if (!words.contains(w) &&
            words.length < 6 &&
            (mine.contains(w) || known(w))) {
          words.add(w);
        }
      }
      final title = trim(g.title, 20), why = trim(g.why, 160);
      if (title.isEmpty || why.isEmpty || !words.any(mine.contains)) continue;
      out.add(MistakeGroup(title, why, trim(g.tip, 120), words));
      if (out.length == 3) break;
    }
    return out;
  }
}
