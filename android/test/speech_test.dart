// 自動朗讀：答完不念、靜音時什麼都不自動念
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/models.dart';
import 'package:juango/questions.dart';
import 'package:juango/settings.dart';
import 'package:juango/store.dart';
import 'package:juango/theme.dart';
import 'package:juango/words_tab.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  final said = <Object?>[], graded = <Grade>[];

  setUpAll(setUpData);
  setUp(() async {
    await resetState(onboarded: true);
    seedWords();
    said.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
          c,
        ) async {
          if (c.method == 'speak') said.add(c.arguments);
          return 1;
        });
  });

  Word word() => AppStore.shared.word('abandon')!;

  Future<void> show(WidgetTester t, Widget child) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: child),
      ),
    );
    await t.pump(const Duration(seconds: 1));
  }

  Widget choice(QType type) => ChoiceQuestion(
    key: UniqueKey(),
    word: word(),
    type: type,
    canUndo: false,
    onUndo: () {},
    onGrade: (g, [_]) => graded.add(g),
  );

  testWidgets('選擇題：出題念一次，答對、答錯、不知道都不再念', (t) async {
    final right = word().primaryMeaning;
    for (final answer in ['對', '錯', '不知道']) {
      said.clear();
      graded.clear();
      await show(t, choice(QType.enToZh));
      expect(said, hasLength(1), reason: '出題時照設定念');
      final options = [
        for (final e in t.widgetList<Text>(find.byType(Text))) ?e.data,
      ];
      final target = switch (answer) {
        '對' => right,
        '錯' => options.firstWhere(
          (o) => RegExp(r'[一-龥]').hasMatch(o) && o != right && o != '不知道',
        ),
        _ => '不知道',
      };
      await t.tap(find.text(target).first);
      await t.pump(const Duration(seconds: 1));
      // 真的有作答：答對會自動給分，其他要按下一題
      expect(graded, hasLength(answer == '對' ? 1 : 0));
      expect(find.text('下一題'), answer == '對' ? findsNothing : findsOneWidget);
      expect(said, hasLength(1), reason: answer);
    }
  });

  testWidgets('拼字題：檢查和想不起來都不念', (t) async {
    for (final typed in ['abandon', 'zzz', null]) {
      said.clear();
      graded.clear();
      await show(
        t,
        SpellingQuestion(
          key: UniqueKey(),
          word: word(),
          listen: false,
          canUndo: false,
          onUndo: () {},
          onGrade: (g, [_]) => graded.add(g),
        ),
      );
      if (typed == null) {
        await t.tap(find.text('想不起來'));
      } else {
        await t.enterText(find.byType(EditableText), typed);
        await t.pump();
        await t.tap(find.text('檢查'));
      }
      await t.pump(const Duration(seconds: 1));
      expect(graded, hasLength(typed == 'abandon' ? 1 : 0));
      expect(
        find.text('下一題'),
        typed == 'abandon' ? findsNothing : findsOneWidget,
      );
      expect(said, isEmpty, reason: '$typed');
    }
  });

  testWidgets('探索頁靜音後，出題和單字詳情都不念；聽力題照念', (t) async {
    final s = AppSettings.shared;
    s.update((x) => x.detailAutoSpeak = true);
    await show(t, WordDetailPage(key: UniqueKey(), word: word()));
    expect(said, hasLength(1));
    s.update((x) => x.muted = true);
    said.clear();
    await show(t, WordDetailPage(key: UniqueKey(), word: word()));
    await show(t, choice(QType.enToZh));
    expect(said, isEmpty);
    await show(t, choice(QType.listenZh));
    expect(said, hasLength(1));
  });
}
