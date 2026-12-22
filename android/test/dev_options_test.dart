// 開發者選項：要「捲字 Dev」而且登入開發者帳號才有，只有其中一項就和一般使用者一樣
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:juango/book_words.dart';
import 'package:juango/cloud.dart';
import 'package:juango/cloud_ai.dart';
import 'package:juango/dev_demo.dart';
import 'package:juango/friends.dart';
import 'package:juango/lesson_scan.dart';
import 'package:juango/models.dart';
import 'package:juango/pro.dart';
import 'package:juango/profile_tab.dart';
import 'package:juango/theme.dart';
import 'package:juango/word_quota.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

class _Vault implements CloudVault {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String? v) async {}
}

void main() {
  setUpAll(setUpData);

  /// [dev]：是不是「捲字 Dev」；[tester]：登入的是不是開發者帳號
  Future<ProStore> open({required bool dev, required bool tester}) async {
    await resetState(onboarded: true);
    Cloud.resetForTest(
      MockClient(
        (r) async => http.Response(
          jsonEncode({'message': 'Could not find the function'}),
          404,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
      _Vault(),
    );
    Cloud.shared
      ..session = CloudSession(
        accessToken: 'x',
        refreshToken: 'r',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
        userId: 'u1',
        email: 'a@example.com',
      )
      ..account = {'tester': tester};
    isDevApp = dev;
    final pro = ProStore.shared;
    pro.devOn
      ..clear()
      ..addAll(DevSwitch.values);
    pro.devOff.clear();
    pro.devPro = true;
    addTearDown(() {
      isDevApp = false;
      pro.devOn.clear();
      pro.devOff.clear();
      pro.devPro = true;
    });
    return pro;
  }

  Widget app() => MaterialApp(
    theme: buildTheme(Brightness.light),
    home: const Material(child: DevOptionsPage()),
  );

  for (final (dev, tester) in const [
    (true, false),
    (false, true),
    (false, false),
  ]) {
    testWidgets('Dev 版 $dev、開發者帳號 $tester：什麼都不顯示', (t) async {
      final pro = await open(dev: dev, tester: tester);
      expect(pro.devUnlocked, isFalse);
      expect(pro.plan, isNull);
      // 開關就算存著是開的，也不會有作用
      for (final s in DevSwitch.values) {
        expect(devOn(s), isFalse, reason: s.name);
      }
      expect(LessonScan.markWords, isFalse);
      expect(QuotaBanner.showing, isFalse);
      expect(devDemo('battle_friend_list'), isNull);
      expect(BadgeKind.all.first.value(Stats([], [])), 0);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const SettingsPage(),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      expect(find.text('帳號'), findsWidgets);
      expect(find.text('開發者選項'), findsNothing);
      expect(find.text('免費版'), findsOneWidget);
    });
  }

  testWidgets('兩項都有才出現；Pro 總開關關掉就是免費版', (t) async {
    t.view
      ..physicalSize = const Size(360, 3400)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final pro = await open(dev: true, tester: true);
    expect(pro.plan, ProPlan.gos);
    await t.pumpWidget(app());
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
    for (final s in DevSwitch.values) {
      expect(find.text(s.title), findsOneWidget);
    }
    expect(find.text(ProFeature.words.title), findsOneWidget);
    await t.runAsync(() => pro.setDevPro(false));
    await t.pump();
    expect(pro.plan, isNull);
    expect(pro.has(ProFeature.words), isFalse);
    expect(find.text(ProFeature.words.title), findsNothing);
    // 總開關關著時，選項本身還在，才開得回來
    expect(find.text('捲字 Pro'), findsOneWidget);
    // 「開啟畫面」在最後
    expect(
      t.getTopLeft(find.text('開啟畫面')).dy,
      greaterThan(t.getTopLeft(find.text('Log 紀錄')).dy),
    );
    await t.runAsync(() => pro.setDevPro(true));
    expect(pro.plan, ProPlan.gos);
  });

  test('同一組只能擇一的，開一個就關掉其他的', () async {
    final pro = await open(dev: true, tester: true);
    pro.devOn.clear();
    await pro.setDevSwitch(DevSwitch.quotaUsing, true);
    await pro.setDevSwitch(DevSwitch.badgesTop, true);
    await pro.setDevSwitch(DevSwitch.quotaFull, true);
    expect(pro.devOn, {DevSwitch.badgesTop, DevSwitch.quotaFull});
    expect((await AIQuota.load())!.day.percent, 100);
    // 可以同時開的不互相影響
    await pro.setDevSwitch(DevSwitch.markWords, true);
    expect(LessonScan.markWords, isTrue);
    expect(LessonScan.markPhrases, isFalse);
    await pro.setDevSwitch(DevSwitch.markPhrases, true);
    expect(LessonScan.markWords && LessonScan.markPhrases, isTrue);
  });

  test('測試功能的開關各自有作用', () async {
    final pro = await open(dev: true, tester: true);
    pro.devOn.removeAll([
      DevSwitch.quotaFull,
      DevSwitch.badgesNone,
      DevSwitch.badgesTop,
    ]);
    expect(LessonScan.markGrammar, isTrue);
    expect(QuotaBanner.showing, isTrue);
    expect((await Social.friends()).length, 4);
    expect((await BookWords.search('')).single.book, '高中英文 第三冊');
    expect((await AIQuota.load())!.day.percent, 32);
    final none = Stats([], []);
    expect(
      {for (final k in BadgeKind.all) k.earned(k.value(none))},
      {1, 2, 3, 4, 5},
      reason: '五種等級都看得到',
    );
    pro.devOn.clear();
    expect(LessonScan.markGrammar, isFalse);
    expect(QuotaBanner.showing, isFalse);
    expect(await AIQuota.load(), isNull);
    expect(BadgeKind.all.first.value(none), 0);
    await expectLater(Social.friends(), throwsA(anything));
  });
}
