// 本輪設定：一開始就列出所有題型、上面的方塊一次選整區、下次記得上次練習的方式
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/models.dart';
import 'package:juango/settings.dart';
import 'package:juango/sf_icons.dart';
import 'package:juango/store.dart';
import 'package:juango/study_flow.dart';
import 'package:juango/theme.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

const _shots = String.fromEnvironment('SHOTS');

void main() {
  setUpAll(setUpData);

  for (final scale in [1.0, 1.3]) {
    testWidgets('全選、單獨關、記住上次的（字級 $scale）', (t) async {
      await resetState(onboarded: true);
      seedWords();
      t.view
        ..physicalSize = const Size(360, 900)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      List<QType>? started;
      Future<void> open() async {
        started = null;
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 900),
                textScaler: TextScaler.linear(scale),
              ),
              child: RepaintBoundary(
                child: Material(
                  child: SessionSetupView(
                    request: StudyRequest('今日學習', AppStore.shared.wordList),
                    onClose: () {},
                    onStart: (_, types, _, _) => started = types ?? const [],
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      Future<void> tap(String text) async {
        await t.ensureVisible(find.text(text).first);
        await t.tap(find.text(text).first);
        await t.pumpAndSettle();
      }

      await open();
      await tap('手動挑選');
      // 只選了翻卡片，其他題型也都看得到
      final sub = [
        for (final q in QType.values)
          if (q != QType.flashcard) q,
      ];
      for (final q in sub) {
        expect(find.text(q.label), findsOneWidget, reason: q.label);
      }
      expect(find.byIcon(SFIcons.circle), findsNWidgets(3 + sub.length));
      // 上面的方塊：全選；關掉一個變部分選取，再按一次補滿，再按才全部取消
      await tap('聽力');
      expect(find.byIcon(SFIcons.checkmarkCircleFill), findsNWidgets(2 + 3));
      await tap(QType.listenEn.label);
      expect(find.byIcon(SFIcons.minusCircleFill), findsOneWidget);
      await tap('聽力');
      expect(find.byIcon(SFIcons.minusCircleFill), findsNothing);
      expect(find.byIcon(SFIcons.checkmarkCircleFill), findsNWidgets(2 + 3));
      await tap(QType.listenEn.label);
      await tap('翻卡片');
      if (_shots.isNotEmpty) {
        final b = t.renderObject<RenderRepaintBoundary>(
          find.byType(RepaintBoundary).first,
        );
        await t.runAsync(() async {
          final img = await b.toImage();
          final d = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$_shots/setup_$scale.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(d!.buffer.asUint8List());
        });
      }
      await tap('開始練習');
      final want = {QType.listenZh, QType.listenSpell};
      expect(started!.toSet(), want);

      // 重開 App 再進來：直接停在手動挑選，題型一樣
      await AppSettings.shared.load();
      await open();
      expect(find.text('題目類型'), findsOneWidget);
      await tap('開始練習');
      expect(started!.toSet(), want);
      expect(t.takeException(), isNull);
    });
  }
}
