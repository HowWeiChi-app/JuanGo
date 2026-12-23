import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:juango/dictionary.dart';
import 'package:juango/models.dart';

void main() {
  setUpAll(
    () => Dict.loadFromJson(File('assets/words.json').readAsStringSync()),
  );

  test('變化形查得到原形', () {
    const forms = {
      'became': 'become',
      'goes': 'go',
      'heavily': 'heavy',
      'gently': 'gentle',
      'automatically': 'automatic',
      'easier': 'easy',
      'busiest': 'busy',
      'surveyors': 'surveyor',
      'fishermen': 'fisherman',
      'craftsmen': 'craftsman',
      'flawlessly': 'flawless',
      'suppliers': 'supplier',
      'don’t': "don't",
      'their': 'their',
    };
    forms.forEach((t, w) => expect(Dict.lookup(t)?.w, w, reason: t));
    expect(Dict.lookup('skier')?.w, isNot('sky'));
  });

  test('沒有分級的字：不進任何字庫，內容齊全，例句裡找得到那個字', () {
    final list = Dict.entriesOfLevel('—');
    expect(list.length, greaterThan(400));
    for (final e in list) {
      expect(Deck.values.any((d) => d.contains(e)), isFalse, reason: e.w);
      expect(
        [e.ipa, e.pos, e.def, ...e.zh].every((s) => s.trim().isNotEmpty),
        isTrue,
        reason: e.w,
      );
      for (final s in [e.ex, e.ex2]) {
        expect(WordMatch.found(e.w, s), isTrue, reason: '${e.w}：$s');
      }
    }
  });
}
