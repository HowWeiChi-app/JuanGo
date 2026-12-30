// 沒拍單字表的課也能在句子上標註：重點單字看大考等級、片語對內建的片語表、文法比對常見句型。
// 只在畫面上算，不寫進頁面資料；拍了單字表就以課本列的為準。規則照 iOS 版 LessonScan.swift，
// 句型兩邊共用 grammar_patterns.json。

import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import 'dev_demo.dart';
import 'dictionary.dart';
import 'models.dart';
import 'senses.dart';
import 'textbook.dart';
import 'textbook_structure.dart';

class LessonScan {
  /// 先關閉：等之後訓練的模型好了再開（使用者 2026-12-22 決定）。關閉時只標課本單字表列的生字、片語和文法。
  /// iOS 的開關在 LessonScan.swift，兩邊要一起改；開發者選項能打開來測
  static bool _on = false;
  static bool get markWords => _on || devOn(DevSwitch.markWords);
  static bool get markPhrases => _on || devOn(DevSwitch.markPhrases);
  static bool get markGrammar => _on || devOn(DevSwitch.markGrammar);

  /// 給測試用：三種一起開關
  static set enabled(bool v) => _on = v;

  static List<({TBGrammar grammar, RegExp re})> patterns = const [];
  static List<TBGrammar> get points => [for (final p in patterns) p.grammar];

  static Future<void> load([String? json]) async {
    final text =
        json ?? await rootBundle.loadString('assets/grammar_patterns.json');
    patterns = [
      for (final p in jsonDecode(text) as List)
        (
          grammar: TBGrammar(p['title'] as String, note: p['note'] as String?),
          re: RegExp(p['re'] as String, caseSensitive: false),
        ),
    ];
  }

  /// 用到常見句型的句子
  static List<TBMark> grammar(TBPage page) => [
    if (markGrammar)
      for (final (p, para) in page.content.paragraphs.indexed)
        if (para.style != 'title')
          for (var s = 0; s < para.sentences.length; s++)
            for (final g in patterns)
              if (g.re.firstMatch(page.sentence(p, s).replaceAll('’', "'"))
                  case final m?)
                TBMark(
                  p: p,
                  s: s,
                  g: g.grammar.title,
                  why: [for (var i = 1; i <= m.groupCount; i++) ?m.group(i)]
                      .join(' … '),
                ),
  ];

  static String bare(String s) =>
      s.toLowerCase().replaceAll('’', "'").replaceAll(_notWord, '');

  /// 一串字裡的內建片語：最長的優先，不重疊，不跨過 [stops] 裡的字（後面有逗號、句號）。
  /// 課文和拍照掃描（word_scan.dart）共用；words 要先用 [bare] 處理過
  static List<({int start, int length, PhraseMatch match})> matchPhrases(
    List<String> words, {
    Set<int> stops = const {},
  }) {
    final out = <({int start, int length, PhraseMatch match})>[];
    var i = 0;
    while (i < words.length) {
      var step = 1;
      for (var len = min(6, words.length - i); len >= 2; len--) {
        final part = words.sublist(i, i + len);
        if (part.contains('')) continue;
        if ([for (var k = i; k < i + len - 1; k++) k].any(stops.contains)) {
          continue;
        }
        final text = part.join(' ');
        final hit = SenseStore.shared.phraseMatching(text);
        if (hit == null || _misread(hit.phraseKey, words, i, len)) continue;
        out.add((start: i, length: len, match: PhraseMatch(hit, text)));
        step = len;
        break;
      }
      i += step;
    }
    return out;
  }

  static const _be = {'be', 'is', 'am', 'are', 'was', 'were', 'been', 'being'};
  static final _notWord = RegExp(r"[^\p{L}']", unicode: true);
  static final _stop = RegExp(r'[,;:.!?]$');

  /// 內建片語在這頁的位置：最長的優先，不重疊，不跨過逗號和句尾
  static Map<TBPos, PhraseMatch> phrases(TBPage page) {
    if (!markPhrases) return const {};
    final out = <TBPos, PhraseMatch>{};
    for (final (p, para) in page.content.paragraphs.indexed) {
      for (var s = 0; s < para.sentences.length; s++) {
        out.addAll(phrasesIn(page, p, s));
      }
    }
    return out;
  }

  /// 一句裡的內建片語。使用者點到那個字才查，不算自動標註，所以不看 [markPhrases]
  static Map<TBPos, PhraseMatch> phrasesIn(TBPage page, int p, int s) {
    final sen = page.content.paragraphs[p].sentences[s];
    final words = [
      for (var w = 0; w < sen.words.length; w++)
        bare(page.shown((p: p, s: s, w: w))),
    ];
    return {
      for (final m in matchPhrases(
        words,
        stops: {
          for (final (w, word) in sen.words.indexed)
            if (_stop.hasMatch(word.t)) w,
        },
      ))
        for (var w = m.start; w < m.start + m.length; w++)
          (p: p, s: s, w: w): m.match,
    };
  }

  /// "is used to slash costs" 是「被用來」，不是 be used to（習慣於）也不是 used to（過去曾經）
  static bool _misread(String key, List<String> words, int i, int len) {
    if (key == 'used to') return i > 0 && _be.contains(words[i - 1]);
    if (key != 'be used to' || i + len >= words.length) return false;
    final next = words[i + len];
    return !next.endsWith('ing') &&
        Dict.lookup(next)?.pos.contains('v') == true;
  }

  static bool _isUpper(String s) => s.isNotEmpty && s[0] != s[0].toLowerCase();

  static bool isKey(DictEntry e) =>
      (int.tryParse(e.lv) ?? 0) >= 4 ||
      ((e.lv == '雅思' || e.lv == '托福') && e.w != 'might');

  /// 重點單字：大考 4 級以上，和大考字表外的雅思、托福字；課文某處句中大寫的當人名地名，不算
  static Map<TBPos, String> words(TBPage page, Set<String> names) => {
    for (final (pos, _) in page.content.allWords)
      if (page.shown(pos) case final core
          when core.length >= 3 &&
              !names.contains(core.toLowerCase()) &&
              (switch (Dict.lookup(core)) {
                final e? => isKey(e),
                _ => false,
              }))
        pos: 'key',
  };

  /// 句中大寫的字（"Lily"）；標題每個字都大寫，不看標題
  static Set<String> names(Iterable<TBPage> pages) => {
    for (final p in pages)
      for (final (pos, _) in p.content.allWords)
        if (pos.w > 0 && p.content.paragraphs[pos.p].style != 'title')
          if (p.shown(pos) case final core when _isUpper(core))
            core.toLowerCase(),
  };
}

/// 一頁課文畫面上的所有標註
class LessonMarks {
  const LessonMarks(
    this.kinds,
    this.phrase,
    this.grammar, {
    this.scanned = false,
  });
  final Map<TBPos, String> kinds;
  final Set<TBPos> phrase;
  final List<TBMark> grammar;

  /// 文法是用常見句型找的（課本沒有列，或列的在課文裡一句都沒找到）
  final bool scanned;
}

/// 課文裡的一個片語：課本單字表列的，或內建片語表有的
class LessonPhrase {
  const LessonPhrase(this.term, {this.listed, this.match, this.sentence});

  /// 單字表上的片語（課本印的詞性和意思）
  LessonPhrase.listed(TBEntry e, {String? sentence})
    : this(
        e.t,
        listed: e,
        match: SenseStore.shared.phraseLike(e.t),
        sentence: sentence ?? e.ex,
      );
  final String term;
  final TBEntry? listed;
  final PhraseMatch? match;
  final String? sentence;

  List<String> get meanings => listed?.zh?.isNotEmpty == true
      ? listed!.zh!
      : [for (final s in match?.phrase.senses ?? const <Sense>[]) s.meaningZh];
}

extension LessonWordPhrase on LessonWord {
  LessonPhrase get phrase => LessonPhrase(
    entry.w,
    listed: meanings == null
        ? null
        : TBEntry(
            entry.w,
            pos: entry.pos.isEmpty ? null : entry.pos,
            zh: meanings,
            kind: 'phrase',
          ),
    match: SenseStore.shared.phraseLike(entry.w),
    sentence: example,
  );
}

extension ShelfMarks on Shelf {
  /// 這個字屬於哪個片語，課本列的優先
  LessonPhrase? phraseAt(TBPage page, TBPos pos) {
    final sentence = page.sentence(pos.p, pos.s);
    if (index(page.lessonId).marks(page).entries[pos] case final e?) {
      return LessonPhrase.listed(e, sentence: sentence);
    }
    final m = LessonScan.phrasesIn(page, pos.p, pos.s)[pos];
    return m == null
        ? null
        : LessonPhrase(m.phrase.phrase, match: m, sentence: sentence);
  }

  /// 課本單字表列的優先；沒有的那一類才用內建資料標
  LessonMarks lessonMarks(TBPage page) {
    final ps = pagesIn(page.lessonId);
    final key =
        '${ps.map((p) => '${p.id}${p.updatedAt.microsecondsSinceEpoch}').join()}${SenseStore.shared.phrases.length}';
    final c = marksCache[page.id];
    if (c != null && c.$1 == key) return c.$2 as LessonMarks;
    final idx = index(page.lessonId), listed = idx.marks(page);
    final scan =
        LessonScan.markGrammar &&
        !page.content.isVocab &&
        ps.every((p) => (p.content.marks ?? const []).isEmpty);
    final out = page.content.isVocab
        ? LessonMarks(
            listed.kinds,
            listed.phrase,
            page.content.marks ?? const [],
          )
        : LessonMarks(
            LessonScan.markWords && idx.entries.isEmpty
                ? LessonScan.words(
                    page,
                    LessonScan.names(ps.where((p) => !p.content.isVocab)),
                  )
                : listed.kinds,
            !LessonScan.markPhrases || idx.entries.any((e) => e.t.contains(' '))
                ? listed.phrase
                : LessonScan.phrases(page).keys.toSet(),
            scan ? LessonScan.grammar(page) : page.content.marks ?? const [],
            scanned: scan,
          );
    marksCache[page.id] = (key, out);
    return out;
  }

  /// 這課的文法重點：課本列的，加上課文裡找到的常見句型
  List<TBGrammar> grammarPoints(String lessonId) {
    final out = [...index(lessonId).grammar];
    for (final p in pagesIn(lessonId).where((p) => !p.content.isVocab)) {
      final marks = lessonMarks(p);
      if (!marks.scanned) continue;
      for (final m in marks.grammar) {
        if (out.any((g) => g.title == m.g)) continue;
        out.addAll(LessonScan.points.where((g) => g.title == m.g));
      }
    }
    return out;
  }
}
