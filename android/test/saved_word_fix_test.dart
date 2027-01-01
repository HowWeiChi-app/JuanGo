import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:juango/content_patch.dart';
import 'package:juango/dictionary.dart';
import 'package:juango/models.dart';
import 'package:juango/store.dart';

import 'harness.dart';

// 和 iOS 用同一份案例：tools/tests/已存單字修正案例.json（iOS 用 tools/tests/已存單字修正測試.sh 跑）
void main() {
  setUpAll(setUpData);
  setUp(resetState);

  Word word(Map<String, dynamic> j) => Word.fromJson({'term': 'x', ...j});
  Map<String, dynamic> fields(Word w) => {
    'meanings': w.meanings,
    'definition': w.definition,
    'pos': w.pos,
    'ipa': w.ipa,
    'example': w.example,
    'exampleZh': w.exampleZh,
  };

  test('共用案例', () {
    final cases = jsonDecode(
      File('../tools/tests/已存單字修正案例.json').readAsStringSync(),
    ) as List;
    for (final c in cases.cast<Map<String, dynamic>>()) {
      final w = word(c['saved'] as Map<String, dynamic>);
      final patch = c['patch'] as Map<String, dynamic>;
      final changed = SavedWordFix.apply(w, patch);
      expect(fields(w), c['want'], reason: c['note'] as String);
      expect(changed, !_same(c['saved'], c['want']), reason: '${c['note']}：回傳值');
      expect(SavedWordFix.apply(w, patch), false, reason: '${c['note']}：再跑一次');
    }
  });

  test('整份修正檔：意思一起換，例句全部重換時不蓋掉自己寫的意思', () {
    final s = AppStore.shared;
    final a = s.add(Dict.lookup('abandon')!)!
      ..meanings = ['舊']
      ..definition = 'old'
      ..example = 'new ex';
    final b = s.add(Dict.lookup('benefit')!)!
      ..meanings = ['我寫的']
      ..definition = 'mine';
    Map<String, dynamic> entry(String w) => {
      'w': w,
      'set': {
        'zh': ['新'],
        'def': 'new',
        'ex': 'new ex',
        'exZh': '新句',
      },
      'was': {
        'zh': [
          ['舊'],
        ],
        'def': ['old'],
        'ex': ['old ex'],
      },
    };
    s.applyContentPatch([entry('abandon'), entry('benefit')], reset: 99);
    expect(a.meanings, ['新']);
    expect(a.definition, 'new');
    expect(b.meanings, ['我寫的']);
    expect(b.definition, 'mine');
    expect(b.example, 'new ex');
  });
}

bool _same(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);
