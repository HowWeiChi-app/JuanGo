import 'package:flutter_test/flutter_test.dart';
import 'package:juango/battle_season.dart';
import 'package:juango/dictionary.dart';
import 'package:juango/models.dart';

// 考試倒數（台灣日期）與同義字配對的純邏輯測試，不連網路。

void main() {
  const gsat = BattleExamDate(
    examKey: 'gsat',
    startsOn: '2027-01-16',
    endsOn: '2027-01-17',
  );

  test('倒數天數以台灣日期計', () {
    // 台灣 2027-01-06 00:30 = UTC 2027-01-05 16:30
    final now = DateTime.utc(2027, 1, 5, 16, 30);
    final next = BattleSeasonStore.nextExam([gsat], now: now);
    expect(next?.name, '學測');
    expect(next?.days, 10);
  });

  test('考試中回傳 0 天', () {
    final now = DateTime.utc(2027, 1, 16, 2); // 台灣 1-16 10:00
    final next = BattleSeasonStore.nextExam([gsat], now: now);
    expect(next?.name, '學測');
    expect(next?.days, 0);
  });

  test('考完了或超過 100 天就不顯示', () {
    expect(
      BattleSeasonStore.nextExam([gsat], now: DateTime.utc(2027, 2, 1)),
      isNull,
    );
    expect(
      BattleSeasonStore.nextExam([gsat], now: DateTime.utc(2026, 8, 1)),
      isNull,
    );
  });

  test('不認得的考試類型不顯示', () {
    const other = BattleExamDate(
      examKey: 'toeic',
      startsOn: '2027-01-16',
      endsOn: '2027-01-17',
    );
    expect(
      BattleSeasonStore.nextExam([other], now: DateTime.utc(2027, 1, 1)),
      isNull,
    );
  });

  test('查不到的字：只差一個字母的內建字', () {
    Dict.setEntries([
      DictEntry(w: 'dump', zh: const ['傾倒']),
      DictEntry(w: 'record', zh: const ['紀錄']),
    ]);
    addTearDown(() => Dict.setEntries(const []));
    expect(Dict.nearSpelling('dumpp'), 'dump'); // 多一個字母
    expect(Dict.nearSpelling('dunp'), 'dump'); // 少一個字母
    expect(Dict.nearSpelling('dump'), isNull); // 本身就是字，不提示
    expect(Dict.nearSpelling('recrd'), 'record');
    expect(Dict.nearSpelling('zzzzz'), isNull);
    expect(Dict.nearSpelling('ab'), isNull); // 太短不提示
    expect(Dict.nearSpelling('12345'), isNull);
  });

  test('同義字中文對到這個字的意思', () {
    final candidate = DictEntry(
      w: 'capacity',
      pos: 'n.',
      zh: const ['口徑', '才幹', '容量'],
    );
    expect(Dict.matchingMeaning(candidate, const ['才幹']), '才幹');
    expect(Dict.matchingMeaning(candidate, const ['容量', '體積']), '容量');
    expect(Dict.matchingMeaning(candidate, const []), '口徑');
  });
}
