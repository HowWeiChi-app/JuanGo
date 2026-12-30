// 成就徽章：習慣統計、每枚都有圖、點了會轉一圈、限時動態挑等級最高的四枚。
// 加 --dart-define=SHOTS=資料夾 會輸出截圖。
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/story_card.dart';
import 'package:juango/badges.dart';
import 'package:juango/models.dart';
import 'package:juango/settings.dart';
import 'package:juango/theme.dart';
import 'package:material_ui/material_ui.dart';

const _shots = String.fromEnvironment('SHOTS');

ReviewLog log(String term, DateTime at, {int result = 2}) =>
    ReviewLog(term: term, result: result, wasNew: false, date: at);

void main() {
  test('夜貓子、早起鳥、全對日、週末、單日最多都從練習紀錄算', () {
    final s = Stats([
      // 2026-12-19 是週六：早上 6 點練 10 個，全對
      for (var i = 0; i < 10; i++) log('a$i', DateTime(2026, 12, 19, 6, i)),
      // 週日 10 個但錯一個，不算全對日
      for (var i = 0; i < 10; i++)
        log('b$i', DateTime(2026, 12, 20, 12, i), result: i == 0 ? 0 : 2),
      // 週一晚上 11 點練到週二凌晨 1 點，是同一晚
      log('c1', DateTime(2026, 12, 21, 23)),
      log('c2', DateTime(2026, 12, 22, 1)),
      // 清晨 4 點既不是夜貓子也不是早起鳥，8 點也不算早起
      log('c3', DateTime(2026, 12, 22, 4)),
      log('c4', DateTime(2026, 12, 22, 8)),
    ], []);
    expect(s.night, 1);
    expect(s.early, 1);
    expect(s.perfect, 1);
    expect(s.weekend, 2);
    expect(s.best, 10);
    expect(s.reviews, 24);
    expect(s.activeDays.length, 4);
  });

  test('限時動態挑等級最高的四枚，同級照原本順序', () {
    final s = Stats([
      for (var i = 0; i < 100; i++) log('w$i', DateTime(2020, 1, 1, 12)),
    ], []);
    // 單日最多 100 是第 3 級，累積作答和全對日是第 1 級，其餘 0 級
    expect(BadgeKind.best(4, s).map((k) => k.id), [
      'best',
      'reviews',
      'perfect',
      'streak',
    ]);
  });

  test('每種徽章都有五級，數字越來越大', () {
    expect({for (final k in BadgeKind.all) k.id}.length, BadgeKind.all.length);
    for (final k in BadgeKind.all) {
      expect(k.tiers.length, 5, reason: k.id);
      expect([...k.tiers]..sort(), k.tiers, reason: k.id);
      expect(k.earned(k.tiers.last), 5);
      expect(k.earned(k.tiers.first - 1), 0);
    }
  });

  Widget host(Widget child, Brightness b) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(b),
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    ),
  );

  Future<void> shot(WidgetTester t, String name) async {
    if (_shots.isEmpty) return;
    final view = t.renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    await t.runAsync(() async {
      final image = await view.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  for (final b in Brightness.values) {
    testWidgets('每一枚、每一級都畫得出來（${b.name}）', (t) async {
      t.view
        ..physicalSize = const Size(390, 1040)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        host(
          Wrap(
            children: [
              for (final k in BadgeKind.all)
                for (var tier = 0; tier <= 5; tier++)
                  MedalCoin(kind: k, tier: tier, size: 58),
            ],
          ),
          b,
        ),
      );
      expect(t.takeException(), isNull);
      await shot(t, 'badges_${b.name}');
    });
  }

  testWidgets('徽章架滑動時不會蓋到卡片邊框，停下來都是完整的', (t) async {
    t.view
      ..physicalSize = const Size(390, 400)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = Stats([
      for (var d = 0; d < 120; d++)
        for (var i = 0; i < 40; i++)
          log('w${d * 40 + i}', DateTime(2026, 1, 1 + d, i.isEven ? 6 : 23)),
    ], []);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: BadgeShelf(
            stats: s,
            share: const SizedBox.square(dimension: 32),
          ),
        ),
      ),
    );
    final view = find.descendant(
      of: find.byType(BadgeShelf),
      matching: find.byType(SingleChildScrollView),
    );
    expect(t.getRect(view).left, 16);
    expect(t.getRect(view).right, 390 - 16);
    final pos = t
        .state<ScrollableState>(
          find.descendant(of: view, matching: find.byType(Scrollable)),
        )
        .position;
    final item = t.getRect(view).width / 4;
    void whole() {
      final n = pos.pixels / item;
      expect(n, moreOrLessEquals(n.roundToDouble(), epsilon: .02));
    }

    await t.drag(view, const Offset(-110, 0));
    await t.pumpAndSettle();
    expect(pos.pixels, greaterThan(0));
    whole();
    await t.fling(view, const Offset(-60, 0), 900);
    await t.pumpAndSettle();
    whole();
    await t.fling(view, const Offset(-300, 0), 4000);
    await t.pumpAndSettle();
    expect(pos.pixels, moreOrLessEquals(pos.maxScrollExtent, epsilon: 1));
    whole();
  });

  testWidgets('「我的」只放拿到的，點進去看全部；點了轉一圈就停；關掉動畫的人不轉', (t) async {
    t.view
      ..physicalSize = const Size(390, 940)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = Stats([
      for (var i = 0; i < 60; i++) log('w$i', DateTime(2020, 1, 1, 6)),
    ], []);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: BadgeShelf(
            stats: s,
            share: const SizedBox.square(dimension: 32),
          ),
        ),
      ),
    );
    // 60 個單字同一天全對：只拿到單日最多和全對日
    expect(find.byType(MedalCoin), findsNWidgets(2));
    expect(find.text('已取得 2 / 12'), findsOneWidget);
    await shot(t, 'badge_shelf');
    await t.tap(find.text('成就'));
    await t.pumpAndSettle();
    expect(find.byType(BadgesPage), findsOneWidget);
    // 先選等級最高的那枚
    expect(find.textContaining('再 40 個單字升到第 3 級'), findsOneWidget);
    await shot(t, 'badge_page');
    final coin = find.byWidgetPredicate(
      (w) => w is MedalCoin && w.kind.id == 'perfect' && w.size == 68,
    );
    double turn() => t
        .widget<Transform>(
          find.descendant(of: coin, matching: find.byType(Transform)),
        )
        .transform
        .entry(0, 0);
    expect(turn(), 1);
    await t.tap(coin);
    await t.pump();
    var narrowest = 1.0;
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 50));
      if (turn().abs() < narrowest) narrowest = turn().abs();
      if (i == 9) await shot(t, 'badge_back');
    }
    expect(narrowest, lessThan(.7));
    await t.pumpAndSettle();
    expect(turn(), closeTo(1, 1e-9));
    expect(find.text('練習至少 10 個單字且全部答「會」的天數'), findsOneWidget);

    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Theme(
          data: buildTheme(Brightness.light),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(child: MedalCoin(kind: BadgeKind.all[0], tier: 1)),
          ),
        ),
      ),
    );
    await t.tap(find.byType(MedalCoin));
    await t.pump();
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('限時動態圖放得下四枚徽章', (t) async {
    t.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = Stats([
      for (var i = 0; i < 60; i++) log('w$i', DateTime(2020, 1, 1, 6)),
    ], []);
    // 用真的字體量：手寫字體行高比較高，之前卡片底部在 Instagram 裡被切掉
    await t.runAsync(() async {
      for (final (family, path) in const [
        ('PatrickHand', 'assets/fonts/PatrickHand.ttf'),
        ('Xiaolai', 'assets/fonts/Xiaolai.ttf'),
        ('Huninn', 'assets/fonts/Huninn-Regular.ttf'),
      ]) {
        final bytes = File(path).readAsBytesSync();
        await (FontLoader(
          family,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      }
    });
    addTearDown(() => AppSettings.shared.fontStyle = 0);
    // 系統字級放大也不影響這張圖
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    for (final style in [0, 1, 4]) {
      AppSettings.shared.fontStyle = style;
      await t.pumpWidget(
        MaterialApp(
          key: ValueKey(style),
          debugShowCheckedModeBanner: false,
          home: Material(child: AchievementCard(s)),
        ),
      );
      expect(t.takeException(), isNull);
      expect(find.byType(MedalCoin), findsNWidgets(4));
      final bottom = t.getRect(find.byKey(AchievementCard.panel)).bottom;
      expect(bottom, lessThan(640 - 24), reason: '字體 $style');
      if (style == 1) await shot(t, 'story_hand');
    }
    await shot(t, 'story');
    // 沒有連續天數時改放學過的單字，標題、單位要一起換
    expect(find.text('學過單字'), findsWidgets);
    expect(find.text('連續學習'), findsNothing);
    await t.pumpWidget(
      MaterialApp(
        home: Material(
          child: AchievementCard(Stats([log('a', DateTime.now())], [])),
        ),
      ),
    );
    expect(find.text('連續學習'), findsOneWidget);
    expect(find.text('天'), findsOneWidget);
  });
}
