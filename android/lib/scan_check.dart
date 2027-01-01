// 單字表看錯字的檢查：掃描的清單和投稿頁共用。只提醒，不自動改。
// 規則和 iOS 的 ScanCheck.swift 一樣，兩邊都用 tools/tests/單字檢查案例.json 測。

import 'dart:math';

import 'dictionary.dart';
import 'models.dart';
import 'textbook_structure.dart';

enum ScanIssueKind { spelling, pos }

/// 掃描或投稿的單字裡可疑的地方。課本可能真的教別的用法，由使用者決定
class ScanIssue {
  const ScanIssue(this.kind, this.suggestion);
  final ScanIssueKind kind;

  /// 建議的拼字或詞性
  final String suggestion;
}

class ScanCheck {
  static const _main = {'n.', 'v.', 'adj.', 'adv.'};
  static final _plain = RegExp(r'^[a-z]+$');

  /// 先看拼字，拼字沒問題再看詞性
  static ScanIssue? issue(GlossaryEntry g) {
    final s = spelling(g.term, g.meanings, readings: g.otherTerms);
    if (s != null) return ScanIssue(ScanIssueKind.spelling, s);
    final p = pos(g.term, g.pos, g.meanings, readings: g.otherPos);
    return p == null ? null : ScanIssue(ScanIssueKind.pos, p);
  }

  /// 加入或送出前的提醒：列出前幾個還沒確認的字
  static String summary(List<String> terms) =>
      '拼字或詞性可能有誤：${terms.take(5).join('、')}${terms.length > 5 ? '⋯' : ''}';

  // MARK: 拼字

  /// 字典沒有的字：英文辨識器的讀法字典有就用它，否則是只差一個字母的字。分不出是哪一個就不猜
  static String? spelling(
    String term,
    List<String> meanings, {
    List<String> readings = const [],
  }) {
    bool known(String w) => Dict.lookup(w) != null;
    final t = term.toLowerCase();
    if (known(t)) return null;
    final words = t.split(' ').where((w) => w.isNotEmpty).toList();
    final bad = words.indexWhere(
      (w) => w.length >= 4 && _plain.hasMatch(w) && !known(w),
    );
    if (bad < 0) return null;
    for (final r in readings.map((r) => r.toLowerCase())) {
      final parts = r.split(' ').where((w) => w.isNotEmpty);
      if (r != t &&
          parts.length == words.length &&
          parts.every(known) &&
          GlossaryParser.distance(t, r) <= 2) {
        return r;
      }
    }
    final fixed = _nearest(words[bad], words.length == 1 ? meanings : const []);
    if (fixed == null) return null;
    words[bad] = fixed;
    return words.join(' ');
  }

  /// 只差一個字母的字典字：中文意思和頁面對得上的優先；都對不上時，要只有一個、而且字夠長才算
  static String? _nearest(String w, List<String> meanings) {
    final near = [
      for (final e in Dict.all)
        if ((e.w.length - w.length).abs() <= 1 && e.zh.isNotEmpty)
          if (e.w.toLowerCase() case final x
              when _plain.hasMatch(x) && withinOneEdit(x, w))
            e,
    ];
    final same = near
        .where((e) => meanings.any((m) => e.zh.any((z) => _sameMeaning(m, z))))
        .toList();
    if (same.isNotEmpty) {
      return same.length == 1 ? same.single.w.toLowerCase() : null;
    }
    return near.length == 1 && w.length >= 5
        ? near.single.w.toLowerCase()
        : null;
  }

  /// 「著名的」和「著名」、「有名的；著名的」算同一個意思
  static bool _sameMeaning(String a, String b) {
    String core(String s) {
      final t = s.trim();
      return t.length > 1 && (t.endsWith('的') || t.endsWith('地'))
          ? t.substring(0, t.length - 1)
          : t;
    }

    final x = core(a), y = core(b);
    return x == y ||
        min(x.length, y.length) >= 2 && (x.contains(y) || y.contains(x));
  }

  /// 換、多、少一個字母
  static bool withinOneEdit(String x, String y) {
    if ((x.length - y.length).abs() > 1) return false;
    var i = 0, j = 0, edits = 0;
    while (i < x.length && j < y.length) {
      if (x[i] == y[j]) {
        i++;
        j++;
        continue;
      }
      if (++edits > 1) return false;
      if (x.length >= y.length) i++;
      if (y.length >= x.length) j++;
    }
    return edits + (x.length - i) + (y.length - j) <= 1;
  }

  // MARK: 詞性

  /// 頁面的詞性和字典完全對不上時，回傳建議的詞性。只比名詞、動詞、形容詞、副詞；有一個對得上就不提醒
  static String? pos(
    String term,
    String pos,
    List<String> meanings, {
    List<String> readings = const [],
  }) {
    final t = term.toLowerCase(), page = tags(pos);
    if (t.contains(' ') || page.isEmpty || !page.every(_main.contains)) {
      return null;
    }
    final saysAdj =
        meanings.isNotEmpty && meanings.every((m) => m.endsWith('的'));
    final saysAdv =
        meanings.isNotEmpty && meanings.every((m) => m.endsWith('地'));
    final only = page.length == 1 ? page.single : '';
    final e = Dict.lookup(t);
    // 字典沒有：只剩中文可以判斷，「…的」標成副詞才提醒
    if (e == null) return only == 'adv.' && saysAdj ? 'adj.' : null;
    final ok = _allowed(t, e, saysAdj);
    if (ok == null || page.any(ok.contains)) return null;
    for (final r in readings.map(tags)) {
      if (r.isNotEmpty && r.every(ok.contains)) return r.join('/');
    }
    if (saysAdj && ok.contains('adj.')) return 'adj.';
    if (saysAdv && ok.contains('adv.')) return 'adv.';
    // adj. 和 adv. 印出來很像，最常互相看錯
    if (only == 'adv.' && ok.contains('adj.')) return 'adj.';
    if (only == 'adj.' && ok.contains('adv.')) return 'adv.';
    return ok.join('/');
  }

  /// 這個字可以是哪些詞性；null 是沒辦法判斷。變化形（penetrating）查到的是原形（penetrate v.），能當的詞性比原形多
  static List<String>? _allowed(String t, DictEntry e, bool saysAdj) {
    final own = tags(e.pos);
    if (own.isEmpty || !own.every(_main.contains)) return null;
    if (e.w.toLowerCase() == t || e.alt.any((a) => a.toLowerCase() == t)) {
      return own;
    }
    if (t.endsWith('ly')) return [if (saysAdj) 'adj.', 'adv.'];
    if (t.endsWith('er') || t.endsWith('est')) return null;
    if (t.endsWith('s')) return own;
    if (own.contains('v.')) return const ['v.', 'adj.', 'n.'];
    return own.contains('adj.') ? const ['adj.', 'adv.', 'n.'] : own;
  }

  static List<String> tags(String pos) => {
    for (final p in pos.toLowerCase().split(RegExp('[^a-z]+')))
      ?GlossaryParser.posMap[p],
  }.toList();
}
