// 登入後還沒有通行密鑰的人：提醒一次，按了就不再問；已經有的人不問。
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:juango/cloud.dart';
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

http.Response _json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

void main() {
  setUpAll(setUpData);

  /// 開著 App、已登入，過幾秒看有沒有問；[added] 收到送去新增的請求
  Future<void> open(
    WidgetTester t, {
    required List<Object> keys,
    required List<String> added,
  }) async {
    await t.runAsync(() => resetState(onboarded: true));
    AppSettings.shared.reminderAsked = true;
    Cloud.resetForTest(
      MockClient((r) async {
        final path = r.url.path;
        if (path == '/auth/v1/settings')
          return _json({'passkeys_enabled': true});
        if (path == '/auth/v1/passkeys') return _json(keys);
        if (path.endsWith('/options')) {
          return _json({
            'challenge_id': 'c1',
            'options': {'challenge': 'abc'},
          });
        }
        if (path == '/auth/v1/passkeys/registration/verify') added.add(path);
        return _json(path.startsWith('/rest/v1/') ? [] : {});
      }),
      _Vault(),
    );
    Cloud.shared.session = CloudSession(
      accessToken: 'a',
      refreshToken: 'r',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
      userId: 'user-1',
      email: 'a@example.com',
    );
    Cloud.shared.passkeyPrompt = (_, _) async => '{"id":"k1"}';
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: appNavigator,
        theme: buildTheme(Brightness.light),
        home: const RootView(),
      ),
    );
    await _wait(t);
  }

  testWidgets('按「新增」就去新增，之後不再問', (t) async {
    final added = <String>[];
    await open(t, keys: [], added: added);
    expect(find.text('新增通行密鑰？'), findsOneWidget);
    await t.tap(find.text('新增').last);
    await _wait(t);
    expect(added, hasLength(1));
    expect(find.text('已新增通行密鑰'), findsOneWidget);
    expect(await Cloud.shared.shouldOfferPasskey(), isFalse);
    await _close(t);
  });

  testWidgets('按「暫不」就不再問', (t) async {
    final added = <String>[];
    await open(t, keys: [], added: added);
    await t.tap(find.text('暫不'));
    await _wait(t);
    expect(find.text('新增通行密鑰？'), findsNothing);
    expect(added, isEmpty);
    expect(await Cloud.shared.shouldOfferPasskey(), isFalse);
    await _close(t);
  });

  testWidgets('已經有通行密鑰的人不問', (t) async {
    await open(
      t,
      keys: [
        {'id': 'k1', 'created_at': '2027-01-01T00:00:00Z'},
      ],
      added: [],
    );
    expect(find.text('新增通行密鑰？'), findsNothing);
    await _close(t);
  });
}

Future<void> _wait(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _close(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump(const Duration(seconds: 12));
}
