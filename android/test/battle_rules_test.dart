// 對戰規則：用伺服器同一份規則檔解得開；下載失敗或格式不對，留著上一次的
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:juango/battle_rules.dart';
import 'package:juango/cloud.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Vault implements CloudVault {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String? v) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final rules = jsonDecode(
    File('../supabase/對戰規則.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  void serve(int status, Object body) {
    Cloud.resetForTest(
      MockClient(
        (_) async => http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
      _Vault(),
    );
    Cloud.shared.session = CloudSession(
      accessToken: 'x',
      refreshToken: 'r',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
      userId: 'u1',
      email: 'a@example.com',
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BattleRules.current = const BattleRules();
  });

  test('內建值和伺服器的規則檔相同', () {
    final r = BattleRules.fromJson(rules);
    const d = BattleRules();
    expect(
      [r.rounds, r.roundMs, r.start, r.grow, r.growS],
      [d.rounds, d.roundMs, d.start, d.grow, d.growS],
    );
  });

  test('下載新規則後存著，之後離線也用新的', () async {
    serve(200, {...rules, 'rounds': 12, 'round_ms': 8000});
    await BattleRules.refresh();
    expect(BattleRules.current.rounds, 12);
    BattleRules.current = const BattleRules();
    serve(500, {'message': 'down'});
    await BattleRules.refresh();
    expect(BattleRules.current.rounds, 12);
    expect(BattleRules.current.roundMs, 8000);
  });

  test('格式不對就留著原本的', () async {
    serve(200, {'rounds': 'x'});
    await BattleRules.refresh();
    expect(BattleRules.current.rounds, 10);
  });
}
