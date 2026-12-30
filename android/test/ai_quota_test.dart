// 雲端 AI：額度條、優先順序、額度用完的說明。伺服器還沒開通時設定頁寫目前無法讀取
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:juango/ai_translate.dart';
import 'package:juango/cloud.dart';
import 'package:juango/cloud_ai.dart';
import 'package:juango/profile_tab.dart';
import 'package:juango/settings.dart';
import 'package:juango/theme.dart';
import 'package:juango/word_translator.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

class _Vault implements CloudVault {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String? v) async {}
}

http.Response _json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  setUpAll(setUpData);
  final asked = <String>[];

  Future<void> serve(Future<http.Response> Function(http.Request) f) async {
    await resetState(onboarded: true);
    Cloud.resetForTest(
      MockClient((r) {
        asked.add(r.url.pathSegments.last);
        return f(r);
      }),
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
      ..account = {'plan': 'juango'};
    AppSettings.shared
      ..cloudAI = true
      ..aiFirst = '';
    WordTranslator.forget();
    asked.clear();
  }

  tearDown(() => AiTranslate.fake = null);

  test('百分比和重置的時間', () {
    final at = DateTime(2026, 12, 28);
    AIQuotaWindow w(int used, [int limit = 100]) =>
        AIQuotaWindow(used, limit, at);
    expect(
      [
        w(0),
        w(1, 500),
        w(32),
        w(499, 500),
        w(100),
        w(120),
      ].map((x) => x.percent),
      [0, 1, 32, 99, 100, 100],
    );
    expect(w(0).resetText(DateTime(2026, 12, 25, 9)), '週一 00:00 重置');
    expect(w(0).resetText(DateTime(2026, 12, 27, 20, 40)), '3 小時 20 分後重置');
    expect(w(0).resetText(DateTime(2026, 12, 27, 23, 55)), '5 分鐘後重置');
    expect(w(0).resetText(at), '即將重置');
  });

  test('先用哪個照設定，查不到才換另一個', () async {
    var cloud = '雲端', device = '離線';
    await serve(
      (_) async => _json(200, {
        'choices': [
          {
            'message': {
              'content': jsonEncode({
                'zorpal': {
                  'meanings': [if (cloud.isNotEmpty) cloud],
                },
              }),
            },
          },
        ],
      }),
    );
    AiTranslate.fake = (_) async => device.isEmpty ? null : device;
    Future<String?> look() async {
      WordTranslator.forget();
      asked.clear();
      return (await WordTranslator.meaning('zorpal'))?.text;
    }

    expect(await look(), '雲端');
    cloud = '';
    expect(await look(), '離線');
    cloud = '雲端';
    AppSettings.shared.aiFirst = 'device';
    expect(await look(), '離線');
    expect(asked, isEmpty, reason: '離線翻譯查到了就不花雲端額度');
    device = '';
    expect(await look(), '雲端');
    AppSettings.shared.cloudAI = false;
    expect(await look(), isNull);
    expect(asked, isEmpty, reason: '關掉雲端 AI 就不送任何內容');
  });

  test('額度用完：顯示伺服器說的今天或本週', () async {
    const message = '今日雲端 AI 額度已用完，明天 00:00 重置';
    await serve(
      (_) async => _json(429, {
        'error': {'code': 'quota', 'message': message},
      }),
    );
    await expectLater(
      CloudAI.translateWord('zorpal'),
      throwsA(isA<CloudFailure>().having((e) => e.message, 'message', message)),
    );
  });

  for (final open in [true, false]) {
    // 網路回應要走真的時間，和畫面更新交替等
    testWidgets(open ? '設定頁顯示額度' : '伺服器還沒開通：寫目前無法讀取', (t) async {
      final reset = DateTime.now().add(const Duration(hours: 3, minutes: 20));
      final seconds = reset.millisecondsSinceEpoch ~/ 1000;
      t.view
        ..physicalSize = const Size(390, 1000)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.runAsync(
        () => serve(
          (_) async => open
              ? _json(200, {
                  'day': {'used': 32, 'limit': 100, 'resets_at': seconds},
                  'week': {'used': 210, 'limit': 500, 'resets_at': seconds},
                })
              : _json(404, {'message': 'Could not find the function'}),
        ),
      );
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const SettingsPage(openAI: true),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(asked, contains('ai_quota'));
      expect(find.text('優先使用'), findsOneWidget);
      expect(find.text('已使用 32%'), open ? findsOneWidget : findsNothing);
      expect(find.text('已使用 42%'), open ? findsOneWidget : findsNothing);
      // 不寫次數
      expect(find.textContaining(' 次'), findsNothing);
      expect(
        find.text('目前無法讀取用量，請稍後再試。'),
        open ? findsNothing : findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });
  }
}
