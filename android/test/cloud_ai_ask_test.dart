// 「使用雲端 AI？」：登入的 Pro 用戶只問一次，沒同意前不會送任何內容；沒有 Pro 的不問。
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:juango/cloud.dart';
import 'package:juango/cloud_ai.dart';
import 'package:juango/main.dart';
import 'package:juango/settings.dart';
import 'package:juango/theme.dart';
import 'package:juango/word_quota.dart' show appNavigator;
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

  Future<void> open(WidgetTester t, {String? plan}) async {
    await t.runAsync(() => resetState(onboarded: true));
    Cloud.resetForTest(
      MockClient((_) async => http.Response('{"message":"offline"}', 500)),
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
      ..account = {'plan': plan};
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
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 1));
  }

  for (final (choice, on) in const [('同意', true), ('不同意', false)]) {
    testWidgets('Pro 登入後問一次，按「$choice」', (t) async {
      await open(t, plan: 'juango');
      expect(find.text('使用雲端 AI？'), findsOneWidget);
      expect(find.text(CloudAI.disclosure), findsOneWidget);
      expect(CloudAI.available, isFalse);
      await t.tap(find.text(choice));
      await t.pumpAndSettle();
      expect(AppSettings.shared.cloudAI, on);
      expect(CloudAI.available, on);
      // 換分頁、回到 App 都會再檢查，但不會再問
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('使用雲端 AI？'), findsNothing);
      await close(t);
    });
  }

  testWidgets('沒有 Pro 就不問', (t) async {
    await open(t);
    expect(find.text('使用雲端 AI？'), findsNothing);
    await close(t);
  });
}
