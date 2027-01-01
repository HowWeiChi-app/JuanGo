// 一輪結束的總結頁：從這裡打開單字頁刪掉的字要消失，也不算進「僅練習答錯的」。

import 'package:flutter_test/flutter_test.dart';
import 'package:juango/models.dart';
import 'package:juango/store.dart';
import 'package:juango/study_flow.dart';
import 'package:juango/summary.dart';
import 'package:juango/theme.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpData);
  setUp(() => resetState(onboarded: true));

  testWidgets('總結頁：刪掉的字不再列出，答錯的數量跟著少', (tester) async {
    tester.view.physicalSize = const Size(430, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    seedWords();
    final store = AppStore.shared;
    final a = store.word('maintain')!, b = store.word('benefit')!;
    List<Word>? retried;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: SummaryView(
            stats: Stats(store.logs, store.words.toList()),
            roundCount: 2,
            results: [RoundResult(a, Grade.again), RoundResult(b, Grade.again)],
            onAgain: () {},
            onDone: () {},
            onRetry: (w) => retried = w,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('maintain'), findsOneWidget);
    expect(find.text('僅練習答錯的 2 個單字'), findsOneWidget);

    store.remove(a);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('maintain'), findsNothing);
    expect(find.text('benefit'), findsOneWidget);
    await tester.tap(find.text('僅練習答錯的 1 個單字'));
    expect(retried, [b]);
    await tester.pump(const Duration(seconds: 10)); // 等延遲存檔、同步的計時器跑完
  });
}
