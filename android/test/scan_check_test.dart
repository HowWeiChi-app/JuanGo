// 單字表看錯字的檢查；案例和 iOS 共用（tools/tests/單字檢查案例.json，iOS 用 tools/tests/單字檢查測試.sh 跑）
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:juango/dictionary.dart';
import 'package:juango/scan_check.dart';
import 'package:juango/textbook.dart';
import 'package:juango/textbook_structure.dart';
import 'package:juango/word_scan.dart';
import 'package:juango/word_scan_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final cases = jsonDecode(
    File('../tools/tests/單字檢查案例.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  List<String> strings(Object? j) => (j as List? ?? const []).cast<String>();
  setUpAll(
    () => Dict.loadFromJson(File('assets/words.json').readAsStringSync()),
  );

  test('可疑的拼字和詞性', () {
    for (final c in (cases['issues'] as List).cast<Map<String, dynamic>>()) {
      final got = ScanCheck.issue(
        GlossaryEntry(
          c['term'] as String,
          c['pos'] as String,
          strings(c['zh']),
          otherTerms: strings(c['otherTerms']),
          otherPos: strings(c['otherPos']),
        ),
      );
      expect(
        got == null ? null : [got.kind.name, got.suggestion],
        c['want'],
        reason: '${c['note']}：${c['term']}',
      );
    }
  });

  test('一列的解析', () {
    for (final c in (cases['rows'] as List).cast<Map<String, dynamic>>()) {
      expect(
        [
          for (final e in GlossaryParser.entries(c['row'] as String) ?? [])
            [e.term, e.pos, e.meanings.join('/')],
        ],
        c['want'],
        reason: c['note'] as String,
      );
    }
  });

  test('兩個辨識器的讀法合在一起', () {
    for (final c in (cases['merge'] as List).cast<Map<String, dynamic>>()) {
      expect(
        GlossaryParser.merge(c['line'] as String, c['latin'] as String),
        c['want'],
        reason: c['note'] as String,
      );
    }
    final r = cases['readings'] as Map<String, dynamic>;
    expect([
      for (final e in GlossaryParser.parse(
        strings(r['rows']),
        others: [for (final o in r['others'] as List) strings(o)],
      ))
        [e.term, e.otherTerms, e.otherPos],
    ], r['want']);
  });

  test('照位置對到英文辨識器的同一行', () {
    OcrLine line(String t, double x, double y) =>
        OcrLine([TBWord(t)], Rect.fromLTWH(x, y, .4, .03));
    final got = GlossaryParser.secondReading(
      [line('renownea adj. 著名的', .05, .1), line('garden n. 花園', .55, .1)],
      [
        line('gardens n.', .55, .101),
        line('renowned adj.', .05, .102),
        line('renounced v.', .05, .2),
      ],
    );
    expect(got.map((l) => l.words.single.t), [
      'renowned adj. 著名的',
      'gardens n. 花園',
    ]);
    expect(got.first.box, const Rect.fromLTWH(.05, .1, .4, .03));
  });

  group('掃描清單', () {
    ScanModel model() => ScanModel(
      ScanResult(
        path: '',
        size: const Size(1, 1),
        words: const [ScanWord('renownea', Rect.zero, null)],
        glossary: [
          GlossaryEntry('renownea', 'adv.', ['著名的']),
          GlossaryEntry('contemporary', 'adv.', ['當代的']),
          GlossaryEntry('garden', 'n.', ['花園']),
        ],
      ),
      ScanFilter(offList: true),
    )..selected.addAll(['renownea', 'contemporary', 'garden']);

    test('只標可疑的，沒有確認前不改', () {
      final m = model();
      expect(m.unconfirmed, ['renownea', 'contemporary']);
      expect(m.page['contemporary']!.pos, 'adv.');
      m.toggle('renownea');
      expect(m.unconfirmed, ['contemporary']);
    });

    test('改拼字：換成新的鍵、位置不變，照片上點到的也是新的字，詞性接著檢查', () {
      final m = model()..accept('renownea');
      expect(m.selected, ['renowned', 'contemporary', 'garden']);
      expect(m.page.containsKey('renownea'), isFalse);
      expect(m.page['renowned']!.meanings, ['著名的']);
      expect(m.keyOf(m.result.words.single), 'renowned');
      expect(m.matches, {'renowned'});
      expect(m.issues['renowned']!.suggestion, 'adj.');
      m.accept('renowned');
      expect(m.page['renowned']!.pos, 'adj.');
      expect(m.unconfirmed, ['contemporary']);
    });

    test('改成清單上已經有的字：只留一個', () {
      final m = model();
      m.page['renowned'] = GlossaryEntry('renowned', 'adj.', ['有名望的']);
      m.selected.add('renowned');
      m.accept('renownea');
      expect(m.selected, ['contemporary', 'garden', 'renowned']);
      expect(m.page['renowned']!.meanings, ['有名望的']);
    });

    test('英文辨識器讀到的詞性字典有：建議用它', () {
      final m = ScanModel(
        ScanResult(
          path: '',
          size: const Size(1, 1),
          words: const [],
          glossary: [
            GlossaryEntry('contemporary', 'v.', ['同時代的人'], otherPos: ['n.']),
          ],
        ),
        ScanFilter(),
      );
      expect(m.issues['contemporary']!.suggestion, 'n.');
    });

    test('保留：不改也不再提醒', () {
      final m = model()..keep('contemporary');
      expect(m.page['contemporary']!.pos, 'adv.');
      expect(m.unconfirmed, ['renownea']);
    });
  });
}
