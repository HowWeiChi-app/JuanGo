import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:juango/dictionary.dart';
import 'package:juango/models.dart';
import 'package:juango/store.dart';
import 'package:juango/word_quota.dart';

import 'harness.dart';

// 和 iOS 用同一份案例：tools/tests/單字上限案例.json（iOS 用 tools/tests/單字上限測試.sh 跑）
void main() {
  setUpAll(setUpData);
  setUp(resetState);
  final cases = jsonDecode(
    File('../tools/tests/單字上限案例.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  test('哪些字算進 1000 個', () {
    for (final c in (cases['counts'] as List).cast<Map<String, dynamic>>()) {
      final got = WordQuota.counts(
        cefr: c['cefr'] as String,
        fromExam: c['fromExam'] as bool,
        inMyWords: c['inMyWords'] as bool,
        favorite: c['favorite'] as bool,
        inList: c['inList'] as bool,
      );
      expect(got, c['counts'], reason: c['note'] as String);
    }
  });

  test('名額不夠時只加前面的字', () {
    for (final c in (cases['fit'] as List).cast<Map<String, dynamic>>()) {
      final got = WordQuota.fit(
        (c['wanted'] as List).cast<bool>(),
        used: c['used'] as int,
        unlimited: c['unlimited'] as bool,
      );
      expect(
        got,
        (c['allowed'] as List).cast<bool>(),
        reason: c['note'] as String,
      );
    }
  });

  test('已用 x / 1000 從 900 個開始顯示', () {
    for (final c in (cases['usage'] as List).cast<Map<String, dynamic>>()) {
      expect(
        WordQuota.usage(c['used'] as int, unlimited: c['unlimited'] as bool),
        c['text'],
      );
    }
  });

  test('超過上限後的狀態和提醒次數', () {
    final now = DateTime.now();
    for (final c in (cases['grace'] as List).cast<Map<String, dynamic>>()) {
      final days = c['daysSince'] as num?;
      final got = WordQuota.status(
        used: c['used'] as int,
        since: days == null
            ? null
            : now.subtract(Duration(minutes: (days * 1440).round())),
        hadPro: c['hadPro'] as bool,
        now: now,
        unlimited: c['unlimited'] as bool,
      );
      final note = c['note'] as String;
      expect(got.state.name, c['status'], reason: note);
      if (got.state == QuotaState.grace) {
        expect(got.daysLeft, c['daysLeft'], reason: note);
        expect(WordQuota.warning(got.daysLeft), c['warning'], reason: note);
      }
    }
  });

  test('滿 1000 個後擋下新字，大考字和考古題的字照樣加入', () {
    final s = AppStore.shared;
    final others = Dict.all
        .where((e) => !examLevels.contains(e.lv))
        .take(1001)
        .toList();
    for (final e in others.take(1000)) {
      expect(s.add(e), isNotNull);
    }
    expect(WordQuota.used(), 1000);
    var stops = WordQuota.stops.value;
    expect(s.add(others.last), isNull);
    expect(WordQuota.stops.value, stops + 1);
    expect(s.word(others.last.w), isNull);

    final ceec = Dict.all.firstWhere(
      (e) => examLevels.contains(e.lv) && s.word(e.w) == null,
    );
    expect(s.add(ceec), isNotNull);
    expect(s.add(others.last, fromExam: true)?.fromExam, isTrue);
    expect(WordQuota.used(), 1000);

    // 已經存在的字再加一次不多佔名額
    expect(s.add(others.first), isNotNull);

    // 一批 3 個裡有 1 個大考字：只放得下大考字
    final batch = [
      Dict.all.firstWhere(
        (e) => !examLevels.contains(e.lv) && s.word(e.w) == null,
      ),
      ceec,
    ];
    expect(WordQuota.admitted(batch).map((e) => e.w), [ceec.w]);

    stops = WordQuota.stops.value;
    WordQuota.quietly(() => s.add(batch.first));
    expect(WordQuota.stops.value, stops);
  });

  test('考古題標記會寫進備份', () {
    final w = AppStore.shared.add(Dict.lookup('maintain')!, fromExam: true)!;
    expect(w.toJson()['fromExam'], isTrue);
    expect(Word.fromJson(w.toJson()).fromExam, isTrue);
    expect(Word.fromJson({'term': 'x'}).fromExam, isFalse);
  });

  test('超過上限（例如 Pro 到期）：30 天內照樣能加，之後唯讀，不刪任何字', () async {
    final s = AppStore.shared;
    final others = Dict.all
        .where((e) => !examLevels.contains(e.lv))
        .take(1004)
        .toList();
    s.restore(
      BackupFile({
        'app': 'JuanGo',
        'format': 2,
        'kind': 'backup',
        'words': [
          for (final (i, e) in others.take(1003).indexed)
            (Word.fromEntry(e)
                  ..addedAt = DateTime(2026, 1, 1).add(Duration(minutes: i)))
                .toJson(),
        ],
        'lists': [],
      }),
      settings: false,
    );
    expect(WordQuota.used(), 1003);
    // 舊版留下、已經到期的刪字倒數
    s.countdown = const Countdown(overSince: 1, deleteOn: 2, lastStart: 1);
    expect(QuotaBanner.showing, isTrue);
    // 沒訂過 Pro（例如匯入備份檔）：直接暫停新增，開 App 也不會給寬限期
    expect(WordQuota.hasRoom, isFalse);
    await QuotaCountdown.check();
    expect(s.overSince, isNull);
    // Pro 到期的寬限期內
    s.hadPro = true;
    s.overSince = DateTime.now().subtract(const Duration(days: 29));
    expect(WordQuota.hasRoom, isTrue);
    expect(WordQuota.admitted([others.last]), [others.last]);
    // 滿 30 天
    s.overSince = DateTime.now().subtract(const Duration(days: 30, minutes: 1));
    expect(WordQuota.hasRoom, isFalse);
    expect(WordQuota.admitted([others.last]), isEmpty);
    // 大考詞彙不佔名額，照樣可以加
    final ceec = Dict.all.firstWhere((e) => examLevels.contains(e.lv));
    expect(WordQuota.admitted([ceec]), [ceec]);
    expect(WordQuota.used(), 1003);
    expect(s.word(others.first.w), isNotNull);
    // 開 App 時舊版的倒數清掉了
    expect(s.countdown.isEmpty, isTrue);
  });

  test('Pro 到期後記下超過的時間；刪掉再匯入不會重新算', () async {
    final s = AppStore.shared;
    final others = Dict.all
        .where((e) => !examLevels.contains(e.lv))
        .take(1001)
        .toList();
    final backup = BackupFile({
      'app': 'JuanGo',
      'format': 2,
      'kind': 'backup',
      'words': [for (final e in others) Word.fromEntry(e).toJson()],
      'lists': [],
    });
    s.hadPro = true;
    s.restore(backup, settings: false);
    await QuotaCountdown.check();
    final first = s.overSince;
    expect(first, isNotNull);
    s.wipe();
    await QuotaCountdown.check();
    expect(s.overSince, first);
    s.restore(backup, settings: false);
    await QuotaCountdown.check();
    expect(s.overSince, first);
  });

  test('滿 1000 個時，取消喜歡再重新喜歡不能繞過上限', () {
    final s = AppStore.shared;
    final others = Dict.all
        .where((e) => !examLevels.contains(e.lv))
        .take(1001)
        .toList();
    final loose = s.add(others.first, myWords: false)!;
    for (final e in others.skip(1)) {
      s.add(e);
    }
    expect(WordQuota.used(), 1000);
    s.toggleFavorite(loose);
    expect(loose.favorite, isFalse);
    expect(WordQuota.used(), 1000);
  });
}
