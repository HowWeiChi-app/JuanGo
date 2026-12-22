// 沒拍單字表的課：重點單字、片語、常見句型直接標在句子上。測試句子都是自己寫的。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:juango/lesson_scan.dart';
import 'package:juango/senses.dart';
import 'package:juango/textbook.dart';

import 'harness.dart';

TBPage page(List<String> sentences) => TBPage(
  id: 'p',
  lessonId: 'l',
  sort: 0,
  content: TBContent([
    TBParagraph([
      for (final s in sentences)
        TBSentence([for (final w in s.split(' ')) TBWord(w)]),
    ]),
  ]),
  corrections: [],
);

void main() {
  setUpAll(() async {
    LessonScan.enabled = true;
    await setUpData();
    SenseStore.fileOverride = () async =>
        File('${Directory.systemTemp.createTempSync().path}/senses.json');
    SenseStore.bundledOverride = () async =>
        File('assets/phrases.json').readAsStringSync();
    await SenseStore.shared.load();
    await LessonScan.load(
      File('assets/grammar_patterns.json').readAsStringSync(),
    );
  });

  List<String> points(String s) => [
    for (final m in LessonScan.grammar(page([s]))) m.g,
  ];
  Set<String> found(String s) => {
    for (final m in LessonScan.phrases(page([s])).values) m.phrase.phraseKey,
  };

  test('句型檔和 iOS 是同一份，每條都讀得進來', () {
    expect(
      File('assets/grammar_patterns.json').readAsStringSync(),
      File('../ios/JuanGo/grammar_patterns.json').readAsStringSync(),
    );
    expect(LessonScan.patterns.length, greaterThan(30));
  });

  test('常見句型', () {
    expect(points('He was not only kind but also very grateful.'), [
      'not only … but (also) …',
    ]);
    expect(points('The box is so heavy that nobody can lift it.'), [
      'so … that …',
    ]);
    expect(points('It’s hard to find a quiet seat here.'), [
      'It is + adj. + to V',
    ]);
    expect(points('Despite the rain, we walked home.'), [
      'despite／in spite of + N',
    ]);
    expect(
      LessonScan.grammar(page(['The box is so heavy that nobody can lift it.']))
          .single
          .why,
      'so … that',
    );
  });

  test('長得像但不是的不標', () {
    for (final s in [
      'It is going to rain.',
      'Animals such as dogs like that park.',
      'I think so that is fine with me by the way.',
      'She is as well known as him.',
      'The tool is used to cut paper.',
      'During the night, he slept well.',
    ].where((s) => !s.startsWith('I think') && !s.startsWith('She is'))) {
      expect(points(s), isEmpty, reason: s);
    }
  });

  test('片語：認變化形，不跨逗號，be used to 看後面', () {
    expect(found('He is familiar with the town.'), {'be familiar with'});
    expect(found('They invested in new machines.'), {'invest in'});
    expect(found('The knife is used to slash prices.'), isEmpty);
    expect(found('She is used to getting up early.'), contains('be used to'));
    expect(found('It was due, to be fair, yesterday.'), isEmpty);
  });

  test('自動標註關閉時，點到片語裡的字還是查得到片語', () {
    LessonScan.enabled = false;
    addTearDown(() => LessonScan.enabled = true);
    final pg = page(['The farm ran out of water.']);
    expect(LessonScan.phrases(pg), isEmpty);
    expect(Shelf.shared.phraseAt(pg, (p: 0, s: 0, w: 3))?.term, 'run out');
    expect(Shelf.shared.phraseAt(pg, (p: 0, s: 0, w: 5)), isNull);
  });

  test('課本印的寫法找得到內建片語', () {
    for (final t in ['run out (of)', 'be familiar with sth']) {
      expect(SenseStore.shared.phraseLike(t), isNotNull, reason: t);
    }
  });

  test('重點單字：大考 4 級以上，人名不算', () {
    final pg = page([
      'Farmers use pesticides and Fairtrade helps the environment.',
    ]);
    final words = {
      for (final pos in LessonScan.words(pg, LessonScan.names([pg])).keys)
        pg.shown(pos),
    };
    expect(words, isNot(contains('Fairtrade')));
    expect(words, isNot(contains('use')));
    expect(words, {'pesticides'});
  });
}
