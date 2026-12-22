import 'dart:io';
import 'dart:ui' show Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:juango/models.dart';
import 'package:juango/senses.dart';
import 'package:juango/store.dart';
import 'package:juango/textbook.dart';
import 'package:juango/textbook_structure.dart';
import 'package:juango/word_scan.dart';
import 'package:juango/word_scan_page.dart';
import 'package:juango/word_translator.dart';
import 'package:shared_preferences/shared_preferences.dart';

DictEntry _entry(String w, {String pos = '', String lv = '3'}) =>
    DictEntry(w: w, pos: pos, lv: lv);

/// 一行字：每個詞寬 .1、間隔 .02
OcrLine _line(List<String> words, double y) => OcrLine([
  for (final (i, w) in words.indexed)
    TBWord(w, box: [.1 + i * .12, y, .1, .03]),
], Rect.fromLTWH(.1, y, words.length * .12 - .02, .03));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final lib = {
    for (final w in ['garden', 'journey', 'transportation', 'known'])
      w: _entry(w),
  };
  DictEntry? lookup(String t) => lib[t.toLowerCase()];

  group('照片上的字', () {
    test('兩個字母以上都能點選，字典字標上 entry，標點不算在字裡', () {
      final words = buildScanWords([
        _line(['The', 'garden,', 'a', '123', 'zxqv'], .1),
      ], lookup: lookup);
      expect(words.map((w) => w.text), ['The', 'garden', 'zxqv']);
      expect(words[1].entry, isNotNull);
      expect(words[2].entry, isNull);
      // "garden," 七個字元，框只包前六個
      expect(words[1].box.width, closeTo(.1 * 6 / 7, 1e-9));
    });

    test('同一個字的每次出現共用一個選取鍵', () {
      final words = buildScanWords([
        _line(['garden'], .1),
        _line(['Garden'], .2),
      ], lookup: lookup);
      expect(words.map((w) => w.key).toSet(), {'garden'});
    });

    test('行尾用連字號斷開的字接回來，連字號寫在中間的切成兩個字', () {
      final words = buildScanWords([
        _line(['trans-'], .1),
        _line(['portation', 'well-known'], .2),
      ], lookup: lookup);
      expect(words.first.key, 'transportation');
      expect(words.map((w) => w.text), contains('known'));
      expect(words.map((w) => w.text), contains('well'));
    });
  });

  group('照片上的片語', () {
    setUpAll(() async {
      SenseStore.fileOverride = () async =>
          File('${Directory.systemTemp.createTempSync().path}/senses.json');
      SenseStore.bundledOverride = () async =>
          File('assets/phrases.json').readAsStringSync();
      await SenseStore.shared.load();
    });

    test('認變化形，跨行每行一個框，不跨標點', () {
      final found = buildScanPhrases([
        _line(['The', 'farm', 'ran'], .1),
        _line(['out', 'of', 'water.'], .2),
        _line(['They', 'run,', 'out', 'there'], .3),
      ]);
      expect(found.map((p) => p.term), ['run out']);
      expect(found.single.boxes.length, 2);
      expect(found.single.meaning, isNotEmpty);
    });

    test('單字統整頁印的片語照頁面的寫法，列和列不會接成片語', () {
      final found = buildScanPhrases(
        [
          _line(['1.', 'pay', 'the', 'price'], .1),
          _line(['run'], .2),
          _line(['out'], .3),
        ],
        listed: [
          GlossaryEntry('pay the price', 'phr.', ['付出代價']),
        ],
      );
      expect(found.map((p) => (p.term, p.meaning)), [
        ('pay the price', '付出代價'),
      ]);
    });

    test('點片語裡的字：先選片語，再點改選單字，再點取消', () {
      final run = ScanWord('ran', Rect.zero, _entry('run'));
      const phrase = ScanPhrase('run out', [Rect.zero], meaning: '用完');
      final m = ScanModel(
        ScanResult(
          path: '',
          size: const Size(1, 1),
          words: [run],
          phrases: const [phrase],
        ),
        ScanFilter(),
      );
      m.tapPhrase(phrase, run);
      expect(m.selected, ['run out']);
      expect(m.phraseEntry('run out')?.zh, ['用完']);
      m.tapPhrase(phrase, run);
      expect(m.selected, ['run']);
      m.tapPhrase(phrase, run);
      expect(m.selected, isEmpty);
    });
  });

  group('篩選', () {
    bool no(String _) => false;
    ScanWord word(String t, {String pos = '', String lv = '3'}) =>
        ScanWord(t, Rect.zero, _entry(t, pos: pos, lv: lv));

    test('「片語」是選片語', () {
      expect(
        parseInstruction('片語', ScanFilter(), const [])?.action,
        ScanAction.phrases,
      );
    });

    test('選動詞不會選到副詞', () {
      final f = ScanFilter(pos: {'v.'});
      expect(f.accepts(word('quickly', pos: 'adv.'), no), isFalse);
      expect(f.accepts(word('run', pos: 'n./v.'), no), isTrue);
    });

    test('沒有大考等級的字和字典沒有的字，要開「包含 7000 單以外」才找', () {
      final off = ScanFilter(), on = ScanFilter(offList: true);
      final toeic = word('invoice', lv: '多益');
      const unknown = ScanWord('zxqv', Rect.zero, null);
      expect(off.accepts(toeic, no), isFalse);
      expect(off.accepts(unknown, no), isFalse);
      expect(on.accepts(toeic, no), isTrue);
      expect(on.accepts(unknown, no), isTrue);
    });

    test('已加入的字只有在「僅尋找尚未加入」關掉時才找', () {
      final w = word('garden');
      expect(ScanFilter().accepts(w, (_) => true), isFalse);
      expect(ScanFilter(onlyNew: false).accepts(w, (_) => true), isTrue);
    });
  });

  group('條件句子', () {
    final tokens = [ScanWord('Garden', Rect.zero, _entry('garden'))];
    ScanFilter? parse(String s) =>
        parseInstruction(s, ScanFilter(min: 2), tokens)?.filter;

    test('等級', () {
      for (final (s, a, b) in [
        ('第5級以上的動詞', 5, 6),
        ('3到5級', 3, 5),
        ('三級以下', 1, 3),
        ('第4級', 4, 4),
        ('難的字', 5, 6),
        ('高中程度', 3, 4),
      ]) {
        final f = parse(s)!;
        expect((f.min, f.max), (a, b), reason: s);
      }
    });

    test('詞性：副詞和 adverb 不算動詞，代名詞不算名詞', () {
      expect(parse('只要動詞')!.pos, {'v.'});
      expect(parse('adverb')!.pos, {'adv.'});
      expect(parse('代名詞')!.pos, {'pron.'});
    });

    test('課外字、全部選取、清除、點名、看不懂', () {
      expect(parse('課外字也要')!.offList, isTrue);
      expect(
        parseInstruction('全部選取', ScanFilter(), tokens)!.action,
        ScanAction.selectAll,
      );
      expect(
        parseInstruction('清除', ScanFilter(), tokens)!.action,
        ScanAction.clear,
      );
      final named = parseInstruction('選 garden', ScanFilter(), tokens)!;
      expect(named.action, ScanAction.keepSelection);
      expect(named.words, ['garden']);
      expect(parseInstruction('嗯嗯', ScanFilter(), tokens), isNull);
    });
  });

  test('沒翻好的字在背景補上意思；使用者自己填的不動', () async {
    SharedPreferences.setMockInitialValues({});
    AppStore.resetForTest();
    final store = AppStore.shared;
    final a = store.add(DictEntry.custom('zxqv', ''))!;
    final b = store.add(DictEntry.custom('qwvk', '自己填的'))!;
    final c = store.add(DictEntry.custom('vkkz', ''))!;
    await WordTranslator.fill([
      a,
      b,
      c,
    ], lookup: (t) async => t == 'zxqv' ? (text: '測試', source: 'x') : null);
    expect(a.meanings, ['測試']);
    expect(b.meanings, ['自己填的']);
    expect(WordTranslator.hasMeaning(c), isFalse);
    expect(WordTranslator.usable('zxqv'), isNull);
  });

  group('單字統整頁', () {
    test('三列以上的「英文 詞性 中文」才算', () {
      const rows = [
        '1. pressure n. 壓力；壓迫',
        '2. capable (adj.) 有能力的 *5',
        '3. run out (of…) phr. 用完',
        '4. civilization n. [U, C] 文明 第4級',
      ];
      final g = GlossaryParser.parse(rows);
      expect(g.map((e) => e.term), [
        'pressure',
        'capable',
        'run out',
        'civilization',
      ]);
      expect(g.map((e) => e.pos), ['n.', 'adj.', 'phr.', 'n.']);
      expect(g.map((e) => e.meanings.join('/')), ['壓力/壓迫', '有能力的', '用完', '文明']);
      expect(GlossaryParser.parse(rows.take(2)), isEmpty);
    });

    test('頁面印的字用自己的鍵，不會變成字典的原形', () {
      final m = ScanModel(
        ScanResult(
          path: '',
          size: const Size(1, 1),
          words: const [],
          glossary: [
            GlossaryEntry('approximately', 'adv.', ['大約']),
          ],
        ),
        ScanFilter(),
      );
      expect(m.page.keys, ['approximately']);
      m.toggle('approximately');
      expect(m.selected, ['approximately']);
    });
  });
}
