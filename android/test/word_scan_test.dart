import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:juango/models.dart';
import 'package:juango/word_scan.dart';

DictEntry _entry(String w) => DictEntry(
  w: w, ipa: '', pos: '', zh: const [], lv: '', ex: '', exZh: '', def: '', alt: const [], tags: const [],
);

void main() {
  final lib = {'garden': _entry('garden'), 'journey': _entry('journey')};
  DictEntry? lookup(String t) => lib[t];

  test('只留 3 個字母以上的英文、排除功能字，字典字標上 entry', () {
    final words = buildScanWords([
      ('The', const Rect.fromLTWH(0, 0, 10, 10)),
      ('garden,', const Rect.fromLTWH(10, 0, 40, 10)),
      ('is', const Rect.fromLTWH(60, 0, 10, 10)),
      ('Journey.', const Rect.fromLTWH(0, 20, 50, 10)),
      ('zxqv', const Rect.fromLTWH(0, 40, 30, 10)),
      ('123', const Rect.fromLTWH(0, 60, 20, 10)),
    ], lookup: lookup);
    expect(words.map((w) => w.key), ['garden', 'journey', 'zxqv']);
    expect(words[0].entry, isNotNull);
    expect(words[1].entry, isNotNull);
    expect(words[2].entry, isNull);
  });

  test('同一個字的每次出現共用一個選取鍵', () {
    final words = buildScanWords([
      ('garden', const Rect.fromLTWH(0, 0, 10, 10)),
      ('Garden', const Rect.fromLTWH(0, 20, 10, 10)),
    ], lookup: lookup);
    expect(words.length, 2);
    expect(words[0].key, words[1].key);
    expect(words[0].key, 'garden');
  });
}
