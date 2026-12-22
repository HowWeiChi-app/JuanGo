// 火星贊助者徽章、購買後的慶祝畫面、進階分析
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:juango/advanced_stats.dart';
import 'package:juango/badges.dart';
import 'package:juango/cloud.dart';
import 'package:juango/cloud_ai.dart';
import 'package:juango/dev_demo.dart';
import 'package:juango/dictionary.dart';
import 'package:juango/friends.dart';
import 'package:juango/mistake_analysis.dart';
import 'package:juango/models.dart';
import 'package:juango/pro.dart';
import 'package:juango/pro_celebration.dart';
import 'package:juango/settings.dart';
import 'package:juango/sheets.dart';
import 'package:juango/store.dart';
import 'package:juango/study_analysis.dart';
import 'package:juango/study_flow.dart';
import 'package:juango/story_card.dart';
import 'package:juango/theme.dart';
import 'package:juango/widgets.dart';
import 'package:juango/word_families.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

const _shots = String.fromEnvironment('SHOTS');
final _root = GlobalKey();

Future<void> shot(WidgetTester t, String name) async {
  if (_shots.isEmpty) return;
  await t.runAsync(() async {
    final box =
        _root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final data = await (await box.toImage(pixelRatio: 1.5))
        .toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await setUpData();
    for (final (family, path) in [
      ('PatrickHand', 'assets/fonts/PatrickHand.ttf'),
      ('Xiaolai', 'assets/fonts/Xiaolai.ttf'),
      ('Huninn', 'assets/fonts/Huninn-Regular.ttf'),
      ('JuanIcons', 'assets/fonts/JuanIcons.ttf'),
      if (_shots != '')
        for (final f in ['Roboto', 'monospace'])
          (f, '/System/Library/Fonts/Supplemental/Arial Unicode.ttf'),
    ]) {
      final bytes = File(path).readAsBytesSync();
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  /// 開發者選項打開 [on]
  Future<ProStore> open([Set<DevSwitch> on = const {}]) async {
    await resetState(onboarded: true);
    isDevApp = true;
    Cloud.shared
      ..session = CloudSession(
        accessToken: 'x',
        refreshToken: 'r',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
        userId: 'u1',
        email: 'a@example.com',
      )
      ..account = {'tester': true};
    final pro = ProStore.shared
      ..devPro = true
      ..devOff.clear()
      ..devOn.clear()
      ..devOn.addAll(on);
    addTearDown(() {
      isDevApp = false;
      pro.devOn.clear();
      Cloud.shared
        ..session = null
        ..account = null;
    });
    return pro;
  }

  void screen(WidgetTester t, [Size size = const Size(390, 844)]) {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Widget app(Widget home, {bool dark = false, Key? key}) => MaterialApp(
    key: key,
    debugShowCheckedModeBanner: false,
    theme: buildTheme(dark ? Brightness.dark : Brightness.light),
    builder: (_, child) => RepaintBoundary(key: _root, child: child),
    home: Builder(
      builder: (c) => Material(color: Palette.of(c).bg, child: home),
    ),
  );

  testWidgets('好友代碼的限時動態圖：最長的字也不出界', (t) async {
    await resetState();
    screen(t, const Size(360, 640));
    for (final style in [0, 1, 4]) {
      AppSettings.shared.fontStyle = style;
      await t.pumpWidget(
        app(
          key: ValueKey(style),
          const InviteCard(
            title: '加我好友',
            code: 'A1B2C3D4E5',
            link: 'juango://friend/A1B2C3D4E5',
            hint: '以相機掃描 QR code，\n或於捲字「好友與群組」輸入代碼',
          ),
        ),
      );
      expect(t.takeException(), isNull);
      final card = t.getRect(find.byKey(StoryCard.panel));
      expect(card.top, greaterThan(78), reason: '字體 $style');
      expect(card.bottom, lessThan(t.getRect(find.text('@HowWeiChi')).top));
      if (style != 4) await shot(t, 'invite_$style');
    }
    AppSettings.shared.fontStyle = 0;
  });

  testWidgets('QR code：每個主題色各畫一張（SHOTS 輸出給掃描程式驗證）', (t) async {
    await open();
    screen(t, const Size(220, 220));
    final old = AppSettings.shared.themeID;
    addTearDown(() => AppSettings.shared.themeID = old);
    for (final theme in AppTheme.all) {
      AppSettings.shared.themeID = theme.id;
      await t.pumpWidget(
        app(
          Center(child: QrView(data: 'juango://friend/A1B2C3D4E5', size: 150)),
          dark: true,
          key: ValueKey(theme.id),
        ),
      );
      expect(t.takeException(), isNull);
      await shot(t, 'qr_${theme.id}');
    }
  });

  group('火星贊助者', () {
    testWidgets('沒贊助時任何地方都沒有，總數也不算', (t) async {
      // 「全部最高級」也不會把它帶出來
      await open({DevSwitch.badgesTop});
      screen(t);
      final s = Stats([], []);
      expect(BadgeKind.visible, BadgeKind.all);
      await t.pumpWidget(app(BadgeShelf(stats: s, share: const SizedBox())));
      expect(find.text('已取得 12 / 12'), findsOneWidget);
      expect(find.text('火星贊助者'), findsNothing);
      await t.pumpWidget(app(BadgesPage(stats: s)));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('火星贊助者'), findsNothing);
    });

    testWidgets('贊助後排在最前面；沒有等級、進度，背面是「火星」', (t) async {
      await open({DevSwitch.marsBadge, DevSwitch.badgesNone});
      screen(t);
      final s = Stats([], []);
      await t.pumpWidget(app(BadgeShelf(stats: s, share: const SizedBox())));
      expect(find.text('已取得 1 / 13'), findsOneWidget);
      expect(find.text('火星贊助者'), findsOneWidget);
      expect(find.text('已取得'), findsOneWidget);
      // 限時動態圖只放學習成就
      expect(BadgeKind.best(12, s), isNot(contains(BadgeKind.mars)));

      await t.pumpWidget(app(BadgesPage(stats: s)));
      await t.pump(const Duration(seconds: 1));
      await t.scrollUntilVisible(find.text('火星贊助者'), 200);
      await t.pump();
      await t.tap(
        find.byWidgetPredicate(
          (w) => w is MedalCoin && w.kind == BadgeKind.mars,
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 500)); // 轉到背面
      expect(t.takeException(), isNull);
      await t.pumpAndSettle();
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, 900));
      await t.pumpAndSettle();
      expect(find.text('感謝您贊助捲字'), findsOneWidget);
      expect(find.textContaining('最高級'), findsNothing);
      expect(find.byType(ThinBar), findsNothing);
      await shot(t, 'mars');
    });
  });

  group('火星贊助者：伺服器上的紀錄', () {
    void serve(String user, Object reply) {
      Cloud.resetForTest(
        MockClient(
          (r) async => http.Response(
            jsonEncode(r.url.path.endsWith('my_subscription') ? reply : {}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
        _Vault(),
      );
      Cloud.shared.session = CloudSession(
        accessToken: 'x',
        refreshToken: 'r',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
        userId: user,
        email: 'a@example.com',
      );
    }

    test('換手機登入也有；換帳號就沒有；退款後消失', () async {
      final pro = await open();
      serve('u1', {'plan': null, 'supporter': true});
      expect(pro.supporter, isFalse);
      await pro.loadSupporter('u1');
      expect(pro.supporter, isTrue);
      expect(BadgeKind.visible, contains(BadgeKind.mars));

      serve('u2', {'plan': null, 'supporter': false});
      expect(pro.supporter, isFalse, reason: '別人的帳號');
      await pro.loadSupporter('u2');
      expect(pro.supporter, isFalse);

      serve('u1', {'plan': null, 'supporter': false});
      await pro.loadSupporter('u1');
      expect(pro.supporter, isFalse, reason: '退款了');
    });
  });

  testWidgets('最大字級、最小的螢幕：慶祝畫面和進階分析都放得下', (t) async {
    await open({DevSwitch.stats});
    seedWords();
    screen(t, const Size(360, 640));
    for (final page in <Widget>[
      for (final k in ProPurchaseKind.values)
        ProCelebrationPage(
          ProPurchase(k, note: ProStore.localDone),
          key: ValueKey(k),
        ),
      const AdvancedStatsPage(),
    ]) {
      await t.pumpWidget(
        app(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              disableAnimations: true,
              textScaler: TextScaler.linear(1.3),
            ),
            child: page,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: '$page');
      final list = find.byType(Scrollable).first;
      await t.drag(list, const Offset(0, -3000));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: '$page 捲到底');
    }
  });

  for (final kind in ProPurchaseKind.values) {
    testWidgets('慶祝畫面 ${kind.name}：播完不爆版，按鈕關得掉', (t) async {
      await open();
      final small = kind == ProPurchaseKind.gos;
      screen(t, small ? const Size(360, 640) : const Size(390, 844));
      late BuildContext root;
      await t.pumpWidget(
        app(
          Builder(
            builder: (c) {
              root = c;
              return const SizedBox();
            },
          ),
        ),
      );
      unawaited(
        presentFull(
          root,
          ProCelebrationPage(
            ProPurchase(
              kind,
              note: kind == ProPurchaseKind.pass180 ? ProStore.localDone : null,
            ),
          ),
        ),
      );
      await t.pump();
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 50));
        if (i == 5 || i == 22 || i == 46)
          await shot(t, 'celebrate_${kind.name}_$i');
      }
      expect(t.takeException(), isNull);
      expect(
        find.text('進階分析').evaluate().isEmpty,
        kind == ProPurchaseKind.mars,
      );
      expect(find.textContaining('已扣款'), findsNothing, reason: '試用期間還沒有扣款');
      await t.tap(find.byType(PrimaryButton));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(ProCelebrationPage), findsNothing);
    });
  }

  testWidgets('減少動態效果：慶祝畫面直接是最後的樣子', (t) async {
    await open();
    screen(t);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        builder: (_, child) => MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const Material(
          child: ProCelebrationPage(ProPurchase(ProPurchaseKind.gos)),
        ),
      ),
    );
    // 沒有一直跑的動畫，pumpAndSettle 才停得下來
    await t.pumpAndSettle();
    expect(find.text('歡迎加入 GOs PRO'), findsOneWidget);
  });

  group('進階分析', () {
    // 2026-12-23 是星期三
    final now = DateTime(2026, 12, 23, 12);
    ReviewLog log(
      String term,
      int day,
      int hour,
      int result, [
      bool n = false,
    ]) => ReviewLog(
      term: term,
      result: result,
      wasNew: n,
      date: DateTime(2026, 12, day, hour),
    );

    test('每週報告：週一開始，本週和上週同期比', () {
      final s = AdvancedStats(
        logs: [
          log('a', 21, 9, 2, true),
          log('a', 21, 10, 0),
          log('b', 21, 9, 2),
          log('a', 23, 9, 2),
          log('c', 20, 23, 2, true), // 星期日，算上週
          log('a', 14, 9, 0), // 上週一，同期內
          log('b', 16, 11, 2), // 上週三中午前，同期內
          log('d', 16, 13, 2), // 上週三中午後，不算同期
          log('z', 13, 9, 2), // 再前一週
        ],
        learnedTerms: [],
        saved: {},
        now: now,
      );
      final w = s.thisWeek;
      expect(w.start, DateTime(2026, 12, 21));
      expect(w.days, [2, 0, 1, 0, 0, 0, 0]);
      expect((w.words, w.answers, w.good, w.fresh, w.active), (2, 4, 3, 1, 2));
      expect(w.accuracy, 75);
      expect((w.beforeWords, w.beforeAnswers, w.beforeGood), (2, 2, 1));
      expect(w.comparison(partial: true), '練習的單字數和上週同期相同，答對率提高 25%。');
      final l = s.lastWeek;
      expect(l.days, [1, 0, 2, 0, 0, 0, 1]);
      expect((l.words, l.fresh, l.beforeWords), (4, 1, 1));
      expect(l.comparison(partial: false), '比前一週多練 3 個單字，答對率降低 25%。');
      final none = AdvancedStats(
        logs: [],
        learnedTerms: [],
        saved: {},
        now: now,
      );
      expect(none.thisWeek.comparison(partial: true), isNull);
      expect(none.thisWeek.accuracy, isNull);
    });

    test('常錯字：30 天內、至少 2 次、還在字庫裡，錯最多的在前', () {
      final s = AdvancedStats(
        logs: [
          for (var i = 0; i < 3; i++) log('often', 10 + i, 9, 0),
          for (var i = 0; i < 2; i++) log('late', 20 + i, 9, 0),
          for (var i = 0; i < 2; i++) log('early', 12 + i, 9, 0),
          for (var i = 0; i < 5; i++) log('deleted', 20, 9 + i, 0),
          log('once', 20, 9, 0),
          for (var i = 0; i < 4; i++) log('unsure', 20, 9 + i, 1),
          ReviewLog(
            term: 'old',
            result: 0,
            wasNew: false,
            date: DateTime(2026, 11, 23),
          ),
          ReviewLog(
            term: 'old',
            result: 0,
            wasNew: false,
            date: DateTime(2026, 11, 24),
          ),
        ],
        learnedTerms: [],
        saved: {'often', 'late', 'early', 'once', 'unsure', 'old'},
        now: now,
      );
      expect(s.missed, [
        (term: 'often', count: 3),
        (term: 'late', count: 2),
        (term: 'early', count: 2),
      ]);
    });

    test('涵蓋率：只算第 1 至 6 級，同一個字不重複算', () {
      final one = Dict.entriesOfLevel('1'), six = Dict.entriesOfLevel('6');
      final toefl = Dict.all.firstWhere((e) => e.lv == '托福');
      final s = AdvancedStats(
        logs: [],
        learnedTerms: [one[0].w, one[0].w, one[1].w, six[0].w, toefl.w, '不是單字'],
        saved: {},
        now: now,
      );
      expect([for (final c in s.coverage) c.learned], [2, 0, 0, 0, 0, 1]);
      expect(s.learned, 3);
      expect(s.total, Dict.all.where((e) => examLevels.contains(e.lv)).length);
      expect(Coverage.percentOf(0, 100), 0);
      expect(Coverage.percentOf(1, 6000), 1);
      expect(Coverage.percentOf(5999, 6000), 99);
      expect(Coverage.percentOf(6000, 6000), 100);
    });

    StudyAnalysis analyse({
      List<ReviewLog> logs = const [],
      List<String> learned = const [],
      int due = 0,
      Exam? exam,
    }) => StudyAnalysis(
      logs: logs,
      learned: learned,
      saved: {for (final l in logs) l.term},
      due: due,
      exam: exam,
      totals: {for (final lv in examLevels) lv: 100},
      // a 開頭是第 1 級名詞，b 開頭是第 3 級形容詞
      lookup: (t) => (
        word: t,
        level: t.startsWith('a') ? '1' : '3',
        pos: t.startsWith('a') ? 'n.' : 'adj./n.',
      ),
      now: now,
    );
    Exam exam(int days, {Map<int, int> need = const {2: 5, 3: 15, 4: 40}}) =>
        (name: '學測', top: 4, days: days, need: need);

    test('進度預估：照近 14 天的速度，最後兩週不算新字', () {
      final fresh = [
        for (var i = 0; i < 10; i++) log('a$i', 14 + i % 10, 9, 2, true),
      ];
      final learned = [for (var i = 0; i < 10; i++) 'a$i'];
      final f = analyse(
        logs: fresh,
        learned: learned,
        exam: exam(34),
      ).forecast!;
      expect((f.learned, f.total, f.recent, f.span), (10, 400, 10, 10));
      expect((f.studyDays, f.pace, f.predicted, f.needed), (20, 1, 30, 40));
      expect((f.from, f.goal, f.perDay), (1, 3, 15));
      expect(analyse().forecast, isNull, reason: '沒設考試就不預估');
      final early = analyse(
        logs: [log('a1', 22, 9, 2, true)],
        learned: ['a1'],
        exam: exam(34),
      ).forecast!;
      expect(early.known, isFalse, reason: '不到 3 天');
    });

    test('建議：沒設考試不催進度，考前兩週只複習，考試當天不派功課', () {
      List<String> text(StudyAnalysis a) => [for (final x in a.advice) x.text];
      expect(text(analyse()), ['再多複習幾次，即可分析弱點。']);
      expect(text(analyse(due: 29)), ['再多複習幾次，即可分析弱點。']);
      expect(text(analyse(due: 30)), ['有 30 個單字待複習，請先複習，再學習新字。']);
      expect(text(analyse(due: 5, exam: exam(14))), [
        '距學測還有 14 天，請先複習到期的 5 個單字，暫停學習新字。',
      ]);
      expect(text(analyse(due: 5, exam: exam(0))), ['今天就是學測，請放鬆心情。']);
      // 剛開始用、還沒有速度：只講每天要幾個，和考前倒數一樣
      expect(text(analyse(exam: exam(60))), [
        '每天新學 40 個單字，即可在考前兩週學完第 1 至 4 級。',
      ]);
      List<String> paced(Map<int, int> need) => text(
        analyse(
          logs: [for (var i = 0; i < 9; i++) log('a$i', 14 + i, 9, 2, true)],
          exam: exam(60, need: need),
        ),
      );
      expect(paced({2: 5, 3: 15, 4: 38}), [
        '依近期速度難以學完第 1 至 4 級，建議改以第 1 至 3 級為目標，每天新學 15 個單字。',
      ]);
      expect(paced({2: 30, 3: 35, 4: 38}), [
        '每天需新學 38 個單字才能學完第 1 至 4 級，請從第 1 級開始學習。',
      ]);
      expect(paced({2: 5, 3: 15, 4: 101}), [
        '剩餘時間不足以學完第 1 至 4 級，建議改以第 1 至 3 級為目標，每天新學 15 個單字。',
      ]);
      expect(text(analyse(exam: exam(60, need: {2: 30, 3: 60, 4: 101}))), [
        '剩餘時間不足以學完第 1 至 4 級，請從第 1 級開始學習。',
      ]);
      // 10 次作答但只有 4 個字：還不能說沒有弱點
      final few = analyse(
        logs: [for (var i = 0; i < 10; i++) log('a${i % 4}', 20, 9, 2)],
      );
      expect(few.hasGroups, isFalse);
      expect(text(few), ['再多複習幾次，即可分析弱點。']);
    });

    test('弱點：新字第一次不算，差距太小不算弱', () {
      List<ReviewLog> logs(int wrong) => [
        for (var i = 0; i < 40; i++) log('a${i % 8}', 20, 9, 2),
        for (var i = 0; i < 20; i++) log('b${i % 6}', 21, 9, i < wrong ? 0 : 2),
        for (var i = 0; i < 30; i++) log('b${i % 6}', 21, 9, 0, true),
      ];
      final a = analyse(logs: logs(9));
      expect(a.answers, 60);
      expect((a.weakest!.name, a.weakest!.accuracy), ('第3級形容詞', 55));
      expect(a.weakest!.missed, ['b0', 'b1', 'b2', 'b3', 'b4', 'b5']);
      expect(a.advice.single.action, AdviceAction.weak);
      expect(analyse(logs: logs(3)).weakest, isNull);
    });

    testWidgets('沒設考試時可以去設定，預估跟著出現', (t) async {
      final pro = await open();
      seedWords();
      screen(t, const Size(360, 2700));
      final s = AppSettings.shared..examOn = false;
      await t.pumpWidget(app(const AdvancedStatsPage()));
      await t.pumpAndSettle();
      await t.tap(find.text('設定考試日期'));
      await t.pumpAndSettle();
      expect(find.text('每日計畫'), findsWidgets);
      s.update(
        (x) => x
          ..examOn = true
          ..examTop = 6
          ..examDate = DateTime.now().add(const Duration(days: 120)),
      );
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(app(const AdvancedStatsPage()));
      await t.pumpAndSettle();
      expect(find.text('設定考試日期'), findsNothing);
      expect(find.text('120 天'), findsOneWidget);
      // 改考試設定，不必有新紀錄也要重算
      s.update((x) => x.examTop = 2);
      await t.pumpAndSettle();
      expect(
        find.textContaining(
          '/ ${Dict.entriesOfLevel('1').length + Dict.entriesOfLevel('2').length} 個單字',
        ),
        findsOneWidget,
      );
      s.update((x) => x.examOn = false);
      pro.devOn.clear();
    });

    testWidgets('頁面：示範資料、空資料都放得下', (t) async {
      final pro = await open({DevSwitch.stats});
      seedWords();
      screen(t, const Size(360, 3600));
      await t.pumpWidget(app(const AdvancedStatsPage()));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('練習這 6 個單字'), findsOneWidget);
      expect(find.text('79%'), findsOneWidget);
      await shot(t, 'stats');
      // 本週、上週（含完全沒練的一週）一樣高，切換時下面的內容不會跳
      double height({bool note = true}) =>
          (note ? t.getBottomLeft : t.getTopLeft)(find.byType(IndexedStack))
              .dy -
          t.getTopLeft(find.text('本週').first).dy;
      final before = height(), chart = height(note: false);
      await t.tap(find.text('上週').first);
      await t.pumpAndSettle();
      expect(find.text('74%'), findsOneWidget);
      expect(height(), before);
      pro.devOn.clear();
      AppStore.resetForTest();
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(app(const AdvancedStatsPage(), dark: true));
      await t.pumpAndSettle();
      expect(find.text('目前沒有常錯的單字。'), findsOneWidget);
      expect(find.text('本週尚未練習。'), findsOneWidget);
      expect(height(note: false), chart);
      await shot(t, 'stats_empty_dark');
      expect(AppSettings.shared.onboarded, isTrue);
    });
  });

  group('AI 錯因分析', () {
    ReviewLog log(String t, int day, {int r = 0, bool n = false, String? a}) =>
        ReviewLog(
          term: t,
          result: r,
          wasNew: n,
          answer: a,
          date: DateTime(2026, 12, 23, 8).subtract(Duration(days: day)),
        );
    final now = DateTime(2026, 12, 23, 9);

    test('挑字：錯最多的在前，答對、過期、刪掉的、新字第一次不算', () {
      final got = Mistake.pick(
        [
          for (var i = 0; i < 3; i++) log('adapt', i, a: 'adopt'),
          log('adapt', 9, r: 1, a: 'adept'),
          log('affect', 2),
          log('affect', 1, r: 2),
          log('gone', 1),
          log('old', 60),
          log('brandnew', 1, n: true),
          log('newwrong', 1, n: true, a: 'x'),
        ],
        saved: {'adapt', 'affect', 'old', 'brandnew', 'newwrong'},
        now: now,
      );
      expect(
        [for (final m in got) (m.term, m.count)],
        [('adapt', 4), ('newwrong', 1), ('affect', 1)],
      );
      expect(got.first.answers, ['adopt', 'adept']);
    });

    test('答案：答對的、空白不記，太長截短', () {
      expect(Mistake.clean(' Adopt ', 'adapt'), 'adopt');
      expect(Mistake.clean('Adapt', 'adapt'), isNull);
      expect(Mistake.clean('  ', 'adapt'), isNull);
      expect(Mistake.clean('a' * 99, 'adapt')!.length, 40);
    });

    test('答錯的答案只留在這支手機：不進備份；撤銷一起清掉；答對不記', () async {
      await resetState();
      final s = AppStore.shared;
      final e = SessionEngine([s.add(Dict.lookup('adapt')!)!]);
      e.grade(Grade.again, answer: 'adopt');
      expect(s.logs.single.answer, 'adopt');
      expect(s.logs.single.toJson().containsKey('answer'), isFalse);
      final back = ReviewLog.fromJson(s.logs.single.toJson(local: true));
      expect(back.answer, 'adopt');
      e.undo();
      expect(s.logs, isEmpty);
      e.grade(Grade.good, answer: 'adopt');
      expect(s.logs.single.answer, isNull);
    });

    test('AI 回覆：編出來的字拿掉，沒提到送出去的字、格式壞掉都不收', () {
      List<MistakeGroup> parse(String t) =>
          MistakeReport.parse(t, sent: {'adapt'}, known: (w) => w == 'adopt');
      final g = parse(
        '好的：{"groups":[{"title":"字形相近","why":"a","tip":"b","words":["Adapt","adopt","adxpt",3]},'
        '{"title":"x","why":"y","words":["adopt"]},{"title":"","why":"y","words":["adapt"]},7]}',
      );
      expect(g.single.words, ['adapt', 'adopt']);
      for (final bad in ['', '{', '{"groups":3}', '[]', '{"groups":[]}']) {
        expect(parse(bad), isEmpty);
      }
    });

    testWidgets('先問過才送；不同意就不送；結果存下來', (t) async {
      final pro = await open();
      final s = AppStore.shared;
      AppSettings.shared.cloudAI = true;
      for (final w in ['adapt', 'affect', 'principal']) {
        s.add(Dict.lookup(w)!);
        s.logs.add(
          ReviewLog(term: w, result: 0, wasNew: false, answer: 'adopt'),
        );
      }
      final sent = <Map<String, Object?>>[];
      CloudAI.fake = (b) async {
        sent.add(b);
        return '{"groups":[{"title":"字形相近","why":"可能看錯","tip":"記法","words":["adapt","adopt"]}]}';
      };
      screen(t, const Size(360, 3200));
      await t.pumpWidget(app(const AdvancedStatsPage()));
      await t.pumpAndSettle();
      await t.tap(find.text('分析錯因'));
      await t.pumpAndSettle();
      await t.tap(find.text('不同意'));
      await t.pumpAndSettle();
      expect(sent, isEmpty);
      await t.tap(find.text('分析錯因'));
      await t.pumpAndSettle();
      await t.tap(find.text('同意'));
      await t.pumpAndSettle();
      expect(sent.single['task'], 'mistakes');
      expect((sent.single['words'] as List).length, 3);
      expect(find.text('字形相近'), findsOneWidget);
      expect(find.text('重新分析'), findsOneWidget);
      await shot(t, 'mistakes');
      expect(s.mistakeReport!.groups.single.words, ['adapt', 'adopt']);
      s.resetProgress();
      expect(s.mistakeReport, isNull);
      await t.pumpAndSettle(const Duration(seconds: 1));
      CloudAI.fake = null;
      AppSettings.shared.cloudAI = false;
      pro.devOn.clear();
    });
  });

  group('同字族', () {
    List<(String, bool)> arrange(List<String> w) =>
        WordFamilies.arrange(w, (x) => x);

    test('原字在前、延伸字縮排；沒有原字就由最先出現的帶頭', () {
      expect(arrange(['demonstration', 'tail', 'demonstrate', 'tailor']), [
        ('demonstrate', false),
        ('demonstration', true),
        ('tail', false),
        ('tailor', false),
      ]);
      expect(arrange(['decision', 'abc', 'decisive']), [
        ('decision', false),
        ('decisive', true),
        ('abc', false),
      ]);
    });

    test('對照表：原字和延伸字都在字典裡，原字不會又是別人的延伸字', () {
      final raw = File('assets/families.json').readAsStringSync();
      expect(raw, File('../ios/JuanGo/families.json').readAsStringSync());
      final m = (jsonDecode(raw) as Map).cast<String, String>();
      for (final MapEntry(:key, :value) in m.entries) {
        expect(Dict.lookup(key)?.w, key);
        expect(Dict.lookup(value)?.w, value);
        expect(m.containsKey(value), isFalse, reason: '$key > $value');
      }
    });
  });

  testWidgets('加入到：資料夾一層一層點進去，返回鍵往上一層，新清單建在這一層', (t) async {
    await open();
    final s = AppStore.shared;
    s.createFolder('高二/英文');
    final l7 = s.createList('L7');
    s.moveToFolder(l7, '高二/英文');
    s.createList('隨手記');
    WordList? got;
    screen(t, const Size(360, 780));
    await t.pumpWidget(
      app(
        Scaffold(body: Material(child: DestinationRow(null, (l) => got = l))),
      ),
    );
    await t.tap(find.text('加入到'));
    await t.pumpAndSettle();
    expect(find.text('隨手記'), findsOneWidget);
    expect(find.text('L7'), findsNothing);
    await t.tap(find.text('高二'));
    await t.pumpAndSettle();
    await t.tap(find.text('英文'));
    await t.pumpAndSettle();
    expect(find.text('L7'), findsOneWidget);
    expect(find.text('隨手記'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('英文'), findsOneWidget);
    await t.tap(find.text('英文'));
    await t.pumpAndSettle();
    await t.tap(find.text('L7'));
    await t.pumpAndSettle();
    expect(got?.id, l7.id);
  });
}

class _Vault implements CloudVault {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String? value) async {}
}
