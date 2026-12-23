// 通知預設開啟之前就在用、沒被問過的人：打開 App 問一次「開啟通知？」。
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/main.dart';
import 'package:juango/settings.dart';
import 'package:juango/theme.dart';
import 'package:juango/word_quota.dart' show appNavigator;
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpData);

  for (final (choice, on) in const [('開啟', true), ('暫不', false)]) {
    testWidgets('舊使用者問一次，按「$choice」', (t) async {
      await t.runAsync(() => resetState(onboarded: true));
      AppSettings.shared.reminderAsked = false;
      AppSettings.shared.reminderOn = false;
      await t.pumpWidget(
        MaterialApp(
          navigatorKey: appNavigator,
          theme: buildTheme(Brightness.light),
          home: const RootView(),
        ),
      );
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('開啟通知？'), findsOneWidget);
      await t.tap(find.text(choice));
      await t.pumpAndSettle();
      expect(AppSettings.shared.reminderAsked, isTrue);
      expect(AppSettings.shared.reminderOn, on);
      expect(find.text('開啟通知？'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 1));
    });
  }
}
