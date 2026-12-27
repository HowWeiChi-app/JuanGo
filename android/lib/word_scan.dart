// 掃描單字：拍照（camera_page.dart）或從相簿選的照片 → 文字辨識 → 照片上每個英文字的位置，和單字統整頁印的詞性、中文。
// 規則照 iOS 的 PhotoScanner。圈選的畫面在 word_scan_page.dart。
// 和 iOS 不同的地方：Android 沒有判斷句中詞性的 NaturalLanguage，詞性一律用字典列的。

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'dev_log.dart';
import 'dictionary.dart';
import 'lesson_scan.dart';
import 'models.dart';
import 'textbook.dart';
import 'textbook_structure.dart';

/// 照片上一個辨識出的英文字。box 是照片上的位置（0~1，左上角為原點）
class ScanWord {
  const ScanWord(this.text, this.box, this.entry);
  final String text;
  final ui.Rect box;
  final DictEntry? entry;

  /// 同一個字的每次出現共用一個選取鍵（跟 iOS 的 ScanToken.key 一樣）
  String get key => entry?.w ?? text.toLowerCase();

  /// 這個字算哪些詞性
  List<String> get usedAs => entry?.posTags ?? const [];
}

/// 照片上的一個片語。內建片語表有的，或單字統整頁印的；跨行時每行一個框
class ScanPhrase {
  const ScanPhrase(this.term, this.boxes, {this.meaning = ''});

  /// 選取和加入時用的寫法（片語表的原形，或頁面上印的樣子）
  final String term;
  final List<ui.Rect> boxes;
  final String meaning;
}

/// 一張照片的辨識結果
class ScanResult {
  const ScanResult({
    required this.path,
    required this.size,
    required this.words,
    this.phrases = const [],
    this.glossary = const [],
  });

  /// 轉正後的照片（暫存檔，圈選頁關掉就刪）
  final String path;
  final ui.Size size;
  final List<ScanWord> words;
  final List<ScanPhrase> phrases;

  /// 照片是單字統整頁時，頁面上印的詞性和中文
  final List<GlossaryEntry> glossary;

  void discard() =>
      unawaited(File(path).delete().then((_) {}, onError: (_) {}));
}

/// 字後面的標點（中文、數字也算）：片語不會跨過去
final _stops = RegExp(r"[^\sA-Za-z'’\-‐]");
final _word = RegExp(r"[A-Za-z]+(?:['’][A-Za-z]+)*");

/// 辨識到的行 → 每個英文字和它的位置。行尾用連字號斷開的字（"trans-" / "portation"）接回一個字。
/// lookup 可以換掉，測試時用假的字典。
List<ScanWord> buildScanWords(
  Iterable<OcrLine> lines, {
  DictEntry? Function(String)? lookup,
}) {
  final find = lookup ?? Dict.lookup;
  return [
    for (final w in _printed(lines))
      if (w.text.length >= 2) ScanWord(w.text, w.box, find(w.text)),
  ];
}

typedef _Printed = ({String text, ui.Rect box, int line, bool stop});

/// 照片上的片語。先找單字統整頁印的（[listed]），再對內建片語表；和課文書架同一套規則
List<ScanPhrase> buildScanPhrases(
  Iterable<OcrLine> lines, {
  Iterable<GlossaryEntry> listed = const [],
}) {
  final printed = _printed(lines);
  final words = [for (final w in printed) LessonScan.bare(w.text)];
  final taken = <int>{};
  final out = <(int, ScanPhrase)>[];
  void add(int start, int length, String term, String meaning) {
    final boxes = <int, ui.Rect>{};
    for (final w in printed.sublist(start, start + length)) {
      boxes[w.line] = boxes[w.line]?.expandToInclude(w.box) ?? w.box;
    }
    taken.addAll([for (var k = 0; k < length; k++) start + k]);
    out.add((start, ScanPhrase(term, [...boxes.values], meaning: meaning)));
  }

  for (final g in listed) {
    final parts = [
      for (final m in _word.allMatches(g.term)) LessonScan.bare(m[0]!),
    ];
    if (parts.length < 2) continue;
    for (var i = 0; i + parts.length <= words.length; i++) {
      if ([for (var k = 0; k < parts.length; k++) k]
          .every((k) => words[i + k] == parts[k] && !taken.contains(i + k))) {
        add(i, parts.length, g.term, g.meanings.join('・'));
        break;
      }
    }
  }
  for (final m in LessonScan.matchPhrases(
    words,
    stops: {
      for (final (i, w) in printed.indexed)
        // 單字表一列一個詞，不會跨列
        if (w.stop ||
            listed.isNotEmpty &&
                i + 1 < printed.length &&
                printed[i + 1].line != w.line)
          i,
    },
  )) {
    if ([for (var k = 0; k < m.length; k++) m.start + k].any(taken.contains)) {
      continue;
    }
    add(
      m.start,
      m.length,
      m.match.phrase.phrase,
      m.match.phrase.senses.firstOrNull?.meaningZh ?? '',
    );
  }
  out.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, p) in out) p];
}

/// 每個英文字、位置、在第幾行，後面是不是有標點（片語不能跨過去）
List<_Printed> _printed(Iterable<OcrLine> lines) {
  final out = <_Printed>[];
  int? broken; // 行尾斷開的字是第幾個
  for (final (row, line) in lines.indexed) {
    final found = <(String, ui.Rect, bool, bool)>[];
    for (final (n, w) in line.words.indexed) {
      final box = w.rect;
      if (box == null || w.t.isEmpty) continue;
      for (final m in _word.allMatches(w.t)) {
        // 一格裡不只一個字（"well-known"、"word,"）：照字母的位置切開
        final a = m.start / w.t.length, b = m.end / w.t.length;
        final rect = ui.Rect.fromLTRB(
          box.left + box.width * a,
          box.top,
          box.left + box.width * b,
          box.bottom,
        );
        final rest = w.t.substring(m.end);
        found.add((
          m[0]!,
          rect,
          n == line.words.length - 1 && (rest == '-' || rest == '‐'),
          _stops.hasMatch(rest),
        ));
      }
    }
    for (final (n, (text, rect, hyphen, stop)) in found.indexed) {
      var word = text;
      if (n == 0 && broken != null) {
        final first = out[broken];
        word = first.text + word;
        out[broken] = (
          text: word,
          box: first.box,
          line: first.line,
          stop: false,
        );
        broken = null;
      }
      out.add((text: word, box: rect, line: row, stop: stop));
      if (n == found.length - 1) broken = hyphen ? out.length - 1 : null;
    }
  }
  return out;
}

/// 辨識一張照片；讀不出來回傳 null
Future<ScanResult?> scanPhoto(String source) async {
  final photo = await PageImporter.upright(source);
  if (photo == null) return null;
  final (:path, :bytes, :width, :height) = photo;
  try {
    // 中文辨識器用來讀單字表和找出中文在哪裡，英文字用拉丁文辨識器（比較準）
    final latin = PageImporter.recognize(path, width, height);
    final chinese = PageImporter.recognize(path, width, height, chinese: true)
        .catchError((Object e) {
          DevLog.add('scan', '中文辨識失敗：$e');
          return <OcrLine>[];
        });
    final (_, picture) = await compute(PageImage.analyze, (
      bytes,
      const <List<double>?>[],
    ));
    final zh = await chinese, english = await latin;
    // 被照片邊緣切到的行、印在圖片上的字不列入
    final lines = PageCleaner.clean(
      PageCleaner.dropChinese(english, zh),
      picture,
      CleanMode.list,
    );
    final list = PageCleaner.clean(zh, picture, CleanMode.list);
    List<String> rows(List<OcrLine> l) => [
      for (final r in VocabPage.rows(l)) r.text,
    ];
    final glossary = [
      for (final e in GlossaryParser.parse(
        rows(list),
        others: [rows(GlossaryParser.secondReading(list, english))],
      ))
        GlossaryEntry(
          GlossaryParser.cleanTerm(e.term),
          e.pos,
          e.meanings,
          otherTerms: [
            for (final t in e.otherTerms) GlossaryParser.cleanTerm(t),
          ],
          otherPos: e.otherPos,
        ),
    ];
    return ScanResult(
      path: path,
      size: ui.Size(width, height),
      words: buildScanWords(lines),
      phrases: buildScanPhrases(lines, listed: glossary),
      glossary: glossary,
    );
  } catch (e) {
    DevLog.add('scan', '辨識失敗：$e');
    unawaited(File(path).delete().then((_) {}, onError: (_) {}));
    return null;
  }
}
