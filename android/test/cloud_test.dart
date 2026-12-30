import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:juango/cloud.dart';
import 'package:juango/dictionary.dart';
import 'package:juango/models.dart';
import 'package:juango/settings.dart';
import 'package:juango/store.dart';
import 'package:juango/textbook.dart';

import 'harness.dart';

class _MemoryVault implements CloudVault {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String? v) async => value = v;
}

String _jwt(Map<String, dynamic> claims) =>
    'x.${base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '')}.y';

Uri _link({int expiresIn = 3600, String user = 'user-1'}) => Uri.parse(
  'juango://login-callback#access_token=${_jwt({'sub': user, 'email': 'a@example.com'})}&refresh_token=r1&expires_in=$expiresIn',
);

http.Response _json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

/// 假的 Supabase Auth 通行密鑰端點
Future<http.Response> _passkeyServer(
  http.Request r,
  List<String> calls,
) async {
  if (r.url.path.startsWith('/auth/v1/passkeys')) {
    calls.add('${r.method} ${r.url.path}');
  }
  if (r.url.path.endsWith('/options')) {
    return _json({
      'challenge_id': 'c1',
      'options': {'challenge': 'abc'},
    });
  }
  if (r.url.path == '/auth/v1/passkeys/authentication/verify') {
    expect(jsonDecode(r.body), {
      'challenge_id': 'c1',
      'credential': {'id': 'k1'},
    });
    return _json({
      'access_token': _jwt({'sub': 'user-1', 'email': 'a@example.com'}),
      'refresh_token': 'r1',
      'expires_in': 3600,
    });
  }
  if (r.url.path == '/auth/v1/passkeys/registration/verify') {
    return http.Response.bytes(
      utf8.encode(jsonEncode({'error_code': 'too_many_passkeys', 'msg': 'x'})),
      422,
    );
  }
  return _json(r.url.path.startsWith('/rest/v1/juango_user_backups') ? [] : {});
}

/// 假的 juango_user_backups：只有一個帳號的一列，PATCH 照 updated_at 比對
class _Server {
  Map<String, dynamic>? row;
  var offline = false;

  /// 設了的話，下載會等到它完成
  Completer<void>? hold;

  /// 寫進雲端的請求
  final writes = <String>[];

  List<String> get terms => [
    for (final w in (row!['data'] as Map)['words'] as List)
      (w as Map)['term'] as String,
  ];

  Future<http.Response> handle(http.Request r) async {
    if (r.url.path != '/rest/v1/juango_user_backups') return _json({});
    if (offline) throw http.ClientException('offline');
    if (r.method == 'GET') {
      final now = row == null
          ? <Object>[]
          : [
              {'data': row!['data']},
            ];
      await hold?.future;
      return _json(now);
    }
    final body = jsonDecode(r.body) as Map<String, dynamic>;
    if (r.method == 'PATCH') {
      if (row == null ||
          r.url.queryParameters['updated_at'] != 'eq.${row!['updated_at']}') {
        return _json([]);
      }
      writes.add(r.method);
      row = {...row!, ...body};
      return _json([
        {'user_id': row!['user_id']},
      ]);
    }
    writes.add(r.method);
    row = body;
    return http.Response('', 201);
  }
}

/// 一支手機：自己的單字和登入狀態，共用同一個假雲端
class _Phone {
  _Phone(_Server server, {String user = 'user-1'}) {
    AppStore.resetForTest();
    Cloud.resetForTest(MockClient(server.handle), _MemoryVault());
    store = AppStore.shared;
    cloud = Cloud.shared..handle(_link(user: user));
  }

  late final AppStore store;
  late final Cloud cloud;

  /// 接下來的操作是在這支手機上
  AppStore use() {
    Cloud.shared = cloud;
    return AppStore.shared = store;
  }

  Future<void> sync() async {
    use();
    await cloud.sync();
  }
}

/// iOS 版傳上來的備份：日期是到秒的 ISO 8601，設定值混合各種型別
Map<String, dynamic> _iosBackup() => {
  'app': 'JuanGo',
  'format': 1,
  'kind': 'backup',
  'exportedAt': '2026-11-18T08:00:00Z',
  'words': [
    {
      'term': 'resilient',
      'ipa': 'rɪˈzɪliənt',
      'pos': 'adj.',
      'meanings': ['有韌性的'],
      'definition': '',
      'example': '',
      'exampleZh': '',
      'cefr': '6',
      'srsLevel': 3,
      'dueDate': '2030-01-02T00:00:00Z',
      'lastReviewed': '2026-11-18T07:00:00Z',
      'addedAt': '2026-11-01T07:00:00Z',
      'favorite': true,
      'inMyWords': true,
      'reviewCount': 4,
    },
  ],
  'lists': [
    {
      'name': '期中考',
      'createdAt': '2026-11-02T07:00:00Z',
      'terms': ['resilient'],
    },
  ],
  'logs': [
    {
      'term': 'resilient',
      'date': '2026-11-18T07:00:00Z',
      'result': 2,
      'wasNew': false,
    },
  ],
  'settings': {'dailyGoal': 99},
};

http.Response _rows(Map<String, dynamic> data) => http.Response.bytes(
  utf8.encode(
    jsonEncode([
      {'data': data},
    ]),
  ),
  200,
);

void main() {
  test('通行密鑰：拿 challenge、簽名、驗證後就是登入狀態', () async {
    AppStore.resetForTest();
    final calls = <String>[];
    Cloud.resetForTest(
      MockClient((r) => _passkeyServer(r, calls)),
      _MemoryVault(),
    );
    final cloud = Cloud.shared;

    // 使用者關掉系統視窗：不送驗證
    cloud.passkeyPrompt = (_, _) async => null;
    expect(await cloud.signInWithPasskey(), isNull);
    expect(calls, ['POST /auth/v1/passkeys/authentication/options']);

    cloud.passkeyPrompt = (method, options) async {
      expect(method, 'get');
      expect(jsonDecode(options), {'challenge': 'abc'});
      return jsonEncode({'id': 'k1'});
    };
    expect(await cloud.signInWithPasskey(), startsWith('已登入 a@example.com'));
    expect(cloud.session?.userId, 'user-1');

    cloud.passkeyPrompt = (_, _) async => '{}';
    await expectLater(
      cloud.addPasskey(),
      throwsA(
        isA<CloudFailure>().having((e) => e.message, 'message', contains('上限')),
      ),
    );
  });

  setUpAll(setUpData);
  // 登出會清書架；測試環境沒有 App 資料夾，書架只在記憶體裡動
  setUp(() async {
    Shelf.shared.ephemeral = true;
    await resetState();
  });

  Cloud cloud(MockClientHandler handler, [_MemoryVault? vault]) {
    Cloud.resetForTest(MockClient(handler), vault ?? _MemoryVault());
    return Cloud.shared;
  }

  test('寄驗證碼：不帶回呼網址', () async {
    late http.Request sent;
    await cloud((r) async {
      sent = r;
      return http.Response('{}', 200);
    }).sendCode(' A@example.com ');
    expect(sent.url.path, '/auth/v1/otp');
    expect(sent.url.queryParameters.containsKey('redirect_to'), isFalse);
    expect(jsonDecode(sent.body), {
      'email': 'a@example.com',
      'create_user': true,
    });
  });

  test('寄驗證碼：伺服器寄不出信時說中文，不露出原文和代碼', () async {
    final c = cloud(
      (_) async => http.Response('{"msg":"Error sending confirmation email"}', 500),
    );
    await expectLater(
      c.sendCode('a@example.com'),
      throwsA(predicate((e) => '$e' == '驗證碼暫時無法寄出，請過幾分鐘再試')),
    );
  });

  test('輸入 6 位數驗證碼登入', () async {
    final vault = _MemoryVault();
    Map<String, dynamic>? verifyBody;
    final c = cloud((r) async {
      if (r.url.path == '/auth/v1/verify') {
        verifyBody = jsonDecode(r.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'access_token': _jwt({'sub': 'user-1', 'email': 'a@example.com'}),
            'refresh_token': 'r1',
            'expires_in': 3600,
          }),
          200,
        );
      }
      return http.Response('[]', 200);
    }, vault);
    final msg = await c.verify('a@example.com', '12 34 56');
    expect(verifyBody, {
      'type': 'email',
      'email': 'a@example.com',
      'token': '123456',
    });
    expect(c.session?.userId, 'user-1');
    expect(msg, startsWith('已登入 a@example.com'));
  });

  test('驗證碼錯誤', () async {
    final c = cloud(
      (_) async =>
          http.Response('{"msg":"Token has expired or is invalid"}', 403),
    );
    await expectLater(
      c.verify('a@example.com', '000000'),
      throwsA(
        isA<CloudFailure>().having(
          (e) => e.message,
          'message',
          '驗證碼錯誤或已過期，請重新寄送',
        ),
      ),
    );
    expect(c.session, isNull);
  });

  test('讀得懂登入連結，並存進安全儲存', () async {
    final vault = _MemoryVault();
    final c = cloud((_) async => http.Response('[]', 200), vault);
    expect(c.handle(_link()), isTrue);
    expect(c.session?.userId, 'user-1');
    expect(c.session?.email, 'a@example.com');
    await Future<void>.delayed(Duration.zero);
    expect(vault.value, contains('user-1'));

    Cloud.resetForTest(
      MockClient((_) async => http.Response('[]', 200)),
      vault,
    );
    await Cloud.shared.load();
    expect(Cloud.shared.session?.email, 'a@example.com');
  });

  test('過期的連結給看得懂的訊息', () {
    final c = cloud((_) async => http.Response('', 200));
    final ok = c.handle(
      Uri.parse(
        'juango://login-callback#error=access_denied&error_description=Email+link+is+invalid+or+has+expired',
      ),
    );
    expect(ok, isFalse);
    expect(c.signedIn, isFalse);
    expect(c.notice, '登入連結已過期，請重新寄送');
  });

  test('同步會合併 iOS 的資料，再把結果傳回去', () async {
    Map<String, dynamic>? uploaded;
    final c = cloud((r) async {
      if (r.method == 'GET') return _rows(_iosBackup());
      expect(r.url.path, '/rest/v1/juango_user_backups');
      expect(r.headers['Prefer'], contains('merge-duplicates'));
      uploaded = jsonDecode(r.body) as Map<String, dynamic>;
      return http.Response('', 201);
    });
    AppStore.shared.add(Dict.all.first);
    c.handle(_link());

    expect(await c.sync(), startsWith('已同步'));
    final w = AppStore.shared.word('resilient')!;
    expect(w.srsLevel, 3);
    expect(w.favorite, isTrue);
    expect(AppStore.shared.lists.single.name, '期中考');
    expect(AppStore.shared.logs, hasLength(1));
    expect(c.lastSync, isNotNull);

    expect(uploaded!['user_id'], 'user-1');
    final data = uploaded!['data'] as Map<String, dynamic>;
    final terms = (data['words'] as List)
        .map((e) => (e as Map)['term'])
        .toList();
    expect(terms, containsAll(['resilient', Dict.all.first.w]));
    // iOS 的日期解析不接受小數秒
    final date =
        (data['words'] as List).cast<Map>().firstWhere(
              (e) => e['term'] == 'resilient',
            )['lastReviewed']
            as String;
    expect(date, matches(RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$')));
  });

  test('登入後第一次同步拿帳號的設定，之後不蓋掉這台裝置改的', () async {
    final c = cloud(
      (r) async =>
          r.method == 'GET' ? _rows(_iosBackup()) : http.Response('', 201),
    );
    c.handle(_link());
    await c.sync();
    expect(AppSettings.shared.dailyGoal, 99);
    AppSettings.shared.update((s) => s.dailyGoal = 15);
    await c.sync();
    expect(AppSettings.shared.dailyGoal, 15);
  });

  test('token 過期會自動更新，同時的請求只更新一次', () async {
    var refreshes = 0;
    final seen = <String?>[];
    final c = cloud((r) async {
      if (r.url.path == '/auth/v1/token') {
        refreshes += 1;
        expect(jsonDecode(r.body)['refresh_token'], 'r1');
        return http.Response(
          jsonEncode({
            'access_token': 'new',
            'refresh_token': 'r2',
            'expires_in': 3600,
          }),
          200,
        );
      }
      seen.add(r.headers['Authorization']);
      return http.Response(
        r.method == 'GET' ? '[]' : '',
        r.method == 'GET' ? 200 : 201,
      );
    });
    c.handle(_link(expiresIn: 0));
    await Future.wait([c.sync(), c.backgroundPush()]);
    expect(refreshes, 1);
    expect(seen, everyElement('Bearer new'));
    expect(c.session?.refreshToken, 'r2');
  });

  test('refresh token 失效就登出，並說明原因', () async {
    final c = cloud(
      (_) async => http.Response(
        jsonEncode({'error_description': 'Invalid Refresh Token'}),
        400,
      ),
    );
    c.handle(_link(expiresIn: 0));
    await expectLater(
      c.sync(),
      throwsA(predicate((e) => '$e' == '登入已過期，請重新登入')),
    );
    expect(c.signedIn, isFalse);
    expect(c.syncing, isFalse);
  });

  test('更新 token 沒收到回覆會馬上重試，並把新 token 存好', () async {
    var refreshes = 0;
    final vault = _MemoryVault();
    final c = cloud((r) async {
      if (r.url.path == '/auth/v1/token') {
        refreshes += 1;
        if (refreshes == 1) throw http.ClientException('connection lost');
        return http.Response(
          jsonEncode({
            'access_token': 'new',
            'refresh_token': 'r2',
            'expires_in': 3600,
          }),
          200,
        );
      }
      return http.Response(
        r.method == 'GET' ? '[]' : '',
        r.method == 'GET' ? 200 : 201,
      );
    }, vault);
    c.handle(_link(expiresIn: 0));
    await c.sync();
    expect(refreshes, 2);
    expect(c.session?.refreshToken, 'r2');
    expect(vault.value, contains('r2'));
  });

  test('連不上或伺服器出錯時不會登出', () async {
    for (final fail in <Future<http.Response> Function()>[
      () async => throw http.ClientException('offline'),
      () async => http.Response('{}', 500),
    ]) {
      final vault = _MemoryVault();
      final c = cloud((_) => fail(), vault);
      c.handle(_link(expiresIn: 0));
      await expectLater(c.sync(), throwsA(isA<CloudFailure>()));
      expect(c.signedIn, isTrue);
      expect(vault.value, contains('r1'));
    }
  });

  test('進背景時 token 已過期就不更新，留到下次打開', () async {
    var requests = 0;
    final c = cloud((_) async {
      requests += 1;
      return http.Response('', 201);
    });
    c.handle(_link(expiresIn: 0));
    await c.backgroundPush();
    expect(requests, 0);
    expect(c.session?.refreshToken, 'r1');
  });

  test('分享代碼：第一次建立，同一個清單再分享就更新同一個代碼', () async {
    final sent = <String>[];
    final c = cloud((r) async {
      sent.add('${r.method} ${r.url.path}?${r.url.query}');
      if (r.method == 'POST') {
        expect((jsonDecode(r.body) as Map)['name'], '期中考');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode([
              {'code': 'K7Q3P9XM'},
            ]),
          ),
          201,
        );
      }
      return http.Response.bytes(
        utf8.encode(
          jsonEncode([
            {'code': 'K7Q3P9XM'},
          ]),
        ),
        200,
      );
    });
    c.handle(_link());
    AppStore.shared.add(Dict.all.first);
    final file = AppStore.shared.listFile('期中考', AppStore.shared.wordList);
    expect((await c.share(file, 'custom:1')).code, 'K7Q3P9XM');
    expect((await c.share(file, 'custom:1')).code, 'K7Q3P9XM');
    sent.removeWhere((l) => l.contains('rpc/my_account'));
    expect(sent.first, startsWith('POST /rest/v1/juango_shared_lists'));
    expect(
      sent.last,
      startsWith('PATCH /rest/v1/juango_shared_lists?code=eq.K7Q3P9XM'),
    );
    expect(Cloud.pretty('k7q3p9xm'), 'K7Q3-P9XM');
  });

  test('分享期限：送出選的小時數；伺服器還沒有這個欄位就照舊送', () async {
    final bodies = <Map<String, dynamic>>[];
    final c = cloud((r) async {
      if (!r.url.path.endsWith('juango_shared_lists')) {
        return http.Response('{}', 200);
      }
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      bodies.add(body);
      if (body.containsKey('hours')) {
        return http.Response(
          jsonEncode({
            'code': 'PGRST204',
            'message': "Could not find the 'hours' column of 'juango_shared_lists' in the schema cache",
          }),
          400,
        );
      }
      return http.Response(
        jsonEncode([
          {'code': 'K7Q3P9XM', 'word_count': 1},
        ]),
        201,
      );
    });
    c.handle(_link());
    AppStore.shared.add(Dict.all.first);
    final file = AppStore.shared.listFile('期中考', AppStore.shared.wordList);
    final made = await c.share(file, 'custom:9', hours: 5);
    expect(bodies.map((b) => b['hours']), [5, null]);
    expect(made.hoursLeft, 72);
    expect([1, 5, 24, 30, 72, 167, 168].map(hoursText), [
      '1 小時',
      '5 小時',
      '1 天',
      '1 天 6 小時',
      '3 天',
      '6 天 23 小時',
      '1 週',
    ]);
  });

  test('過期或打錯的代碼給看得懂的訊息；拿得到的清單能讀', () async {
    final list = AppStore.shared.listFile('朋友的', [
      Word.fromEntry(Dict.all.first),
    ]);
    var rows = <Object>[];
    final c = cloud(
      (_) async => http.Response.bytes(utf8.encode(jsonEncode(rows)), 200),
    );
    await expectLater(
      c.fetch('K7Q3-P9XM'),
      throwsA(predicate((e) => '$e'.contains('分享期限'))),
    );
    rows = [
      {'data': list},
    ];
    final f = await c.fetch('K7Q3-P9XM');
    expect(f.isBackup, isFalse);
    expect(f.listName, '朋友的');
  });

  test('分享中的清單顯示還剩幾小時，過期的是 0', () {
    final now = DateTime.now();
    expect(
      SharedList(
        code: 'A',
        name: 'a',
        wordCount: 1,
        expiresAt: now.add(const Duration(hours: 71, minutes: 10)),
      ).hoursLeft,
      72,
    );
    expect(
      SharedList(
        code: 'A',
        name: 'a',
        wordCount: 1,
        expiresAt: now.add(const Duration(minutes: 5)),
      ).hoursLeft,
      1,
    );
    expect(
      SharedList(
        code: 'A',
        name: 'a',
        wordCount: 1,
        expiresAt: now.subtract(const Duration(minutes: 1)),
      ).hoursLeft,
      0,
    );
  });

  test('比 App 新的備份格式不會被硬讀', () async {
    final c = cloud((_) async => _rows({..._iosBackup(), 'format': 3}));
    c.handle(_link());
    await expectLater(
      c.sync(),
      throwsA(predicate((e) => '$e'.contains('較新版'))),
    );
    expect(AppStore.shared.word('resilient'), isNull);
  });

  group('備份不會被蓋掉', () {
    test('第一次同步失敗後進背景，不會用這支手機的資料蓋掉雲端', () async {
      for (final broken in ['offline', 'newer']) {
        final server = _Server()
          ..row = {
            'user_id': 'user-1',
            'updated_at': 't0',
            'data': {..._iosBackup(), if (broken == 'newer') 'format': 3},
          };
        server.offline = broken == 'offline';
        final phone = _Phone(server);
        phone.store.add(Dict.all.first);
        await expectLater(phone.cloud.sync(), throwsA(isA<CloudFailure>()));
        server.offline = false;
        await phone.cloud.backgroundPush();
        expect(server.writes, isEmpty, reason: broken);
        expect(server.terms, ['resilient']);
        expect(phone.cloud.lastSync, isNull);
      }
    });

    test('背景上傳只蓋自己上次寫的那份，別台傳過就等下次同步合併', () async {
      final server = _Server();
      final a = _Phone(server);
      a.store.add(Dict.all[0]);
      await a.sync();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      a.use().add(Dict.all[1]);
      await a.cloud.backgroundPush();
      expect(server.writes, ['POST', 'PATCH']);
      expect(server.terms, hasLength(2));

      final b = _Phone(server);
      b.store.add(Dict.all[2]);
      await b.sync();
      final theirs = server.row;

      a.use().add(Dict.all[3]);
      await a.cloud.backgroundPush();
      expect(server.row, theirs);
      await a.sync();
      expect(server.terms, hasLength(4));
    });

    test('背景上傳失敗不會顯示成已同步', () async {
      final server = _Server();
      final a = _Phone(server);
      await a.sync();
      final at = a.cloud.lastSync;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      server.offline = true;
      await a.cloud.backgroundPush();
      expect(a.cloud.lastSync, at);
    });
  });

  group('登出', () {
    test('同步中按登出：等它跑完再同步一次，新單字有上傳、手機清乾淨', () async {
      final server = _Server();
      final a = _Phone(server);
      a.store.add(Dict.all[0]);
      await a.sync();

      server.hold = Completer<void>();
      final running = a.cloud.sync();
      final again = a.cloud.sync();
      a.store.add(Dict.all[1]);
      final out = a.cloud.signOut();
      expect(await a.cloud.sync(), '');
      server.hold!.complete();
      await Future.wait([running, again, out]);

      expect(server.terms, containsAll([Dict.all[0].w, Dict.all[1].w]));
      expect(a.store.words, isEmpty);
      expect(a.cloud.signedIn, isFalse);
      expect(a.cloud.syncing, isFalse);
    });

    test('傳不上去就不登出，單字留著', () async {
      final server = _Server();
      final a = _Phone(server);
      a.store.add(Dict.all[0]);
      server.offline = true;
      await expectLater(a.cloud.signOut(), throwsA(isA<CloudFailure>()));
      expect(a.cloud.signedIn, isTrue);
      expect(a.store.words, hasLength(1));
      server.offline = false;
      await a.sync();
      expect(server.terms, [Dict.all[0].w]);
    });

    test('同步到一半登入失效，雲端的資料不會放進手機', () async {
      final server = _Server()
        ..row = {'user_id': 'user-1', 'updated_at': 't0', 'data': _iosBackup()}
        ..hold = Completer<void>();
      final a = _Phone(server);
      final running = a.cloud.sync();
      await Future<void>.delayed(Duration.zero);
      await a.cloud.deleteAccount();
      server.hold!.complete();
      await expectLater(running, throwsA(isA<CloudFailure>()));
      expect(a.store.words, isEmpty);
      expect(server.writes, isEmpty);
    });
  });

  group('刪除同步到別台裝置', () {
    late final one = Dict.all[0];
    late final two = Dict.all[1];

    /// 兩支手機都有 one、two，而且都在清單「期中考」和喜歡裡
    Future<(_Server, _Phone, _Phone)> pair() async {
      final server = _Server();
      final a = _Phone(server);
      final list = a.store.createList('期中考');
      for (final e in [one, two]) {
        a.store.toggleFavorite(a.store.add(e, list: list)!);
      }
      await a.sync();
      final b = _Phone(server);
      await b.sync();
      expect(b.store.words, hasLength(2));
      return (server, a, b);
    }

    test('一台刪掉的字，另一台同步後也刪掉，而且不會復活', () async {
      final (server, a, b) = await pair();
      await a.sync();
      a.use().remove(a.store.word(one.w)!);
      await a.cloud.backgroundPush();
      expect(server.terms, [two.w]);
      await b.sync();
      expect(b.store.word(one.w), isNull);
      expect(server.terms, [two.w]);

      b.use().removeAll([b.store.word(two.w)!]);
      await b.sync();
      await a.sync();
      expect(a.store.words, isEmpty);
      expect(server.terms, isEmpty);
    });

    test('另一台還沒同步就刪：自己按同步也不會把字帶回來', () async {
      final (server, a, _) = await pair();
      a.use().remove(a.store.word(one.w)!);
      await a.sync();
      expect(a.store.word(one.w), isNull);
      expect(server.terms, [two.w]);
    });

    test('刪掉又加回來的字留著', () async {
      final (_, a, b) = await pair();
      a.use().remove(a.store.word(one.w)!);
      a.store.add(one);
      await a.sync();
      expect(a.store.word(one.w), isNotNull);
      await b.sync();
      expect(b.store.word(one.w), isNotNull);

      // 在 A 刪掉、同步過，之後在 B 加回來
      a.use().remove(a.store.word(two.w)!);
      await a.sync();
      await b.sync();
      expect(b.store.word(two.w), isNull);
      b.use().add(two);
      await b.sync();
      await a.sync();
      expect(a.store.word(two.w), isNotNull);
    });

    test('取消喜歡和從清單拿掉會同步，再加回去也會', () async {
      final (_, a, b) = await pair();
      a.use();
      final w = a.store.word(one.w)!;
      final list = a.store.lists.single;
      a.store.toggleFavorite(w);
      a.store.unfile(w, list);
      a.store.unfile(w, null);
      await a.sync();
      await b.sync();
      final bw = b.store.word(one.w)!;
      expect(bw.favorite, isFalse);
      expect(bw.lists, isEmpty);
      expect(bw.inMyWords, isFalse);
      expect(b.store.word(two.w)!.favorite, isTrue);
      expect(b.store.word(two.w)!.lists, hasLength(1));

      b.use();
      b.store.toggleFavorite(bw);
      b.store.file(bw, b.store.lists.single);
      b.store.file(bw, null);
      await b.sync();
      await a.sync();
      expect(w.favorite, isTrue);
      expect(w.lists, {list.id});
      expect(w.inMyWords, isTrue);
    });

    test('刪掉的清單不會復活，同名清單可以重新建', () async {
      final (_, a, b) = await pair();
      a.use().deleteList(a.store.lists.single);
      await a.sync();
      await b.sync();
      expect(b.store.lists, isEmpty);
      expect(b.store.words, hasLength(2));
      await a.sync();
      expect(a.store.lists, isEmpty);

      final again = b.use().createList('期中考');
      b.store.file(b.store.word(two.w)!, again);
      await b.sync();
      await a.sync();
      expect(a.store.lists.single.name, '期中考');
      expect(a.store.wordsIn(a.store.lists.single).single.term, two.w);
    });

    test('重設進度和清除全部也會同步', () async {
      final (server, a, b) = await pair();
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      for (final phone in [a, b]) {
        final w = phone.use().word(one.w)!
          ..srsLevel = 4
          ..reviewCount = 6
          ..lastReviewed = yesterday;
        phone.store.addLog(
          ReviewLog(term: w.term, date: yesterday, result: 2, wasNew: false),
        );
      }
      a.use().resetProgress();
      await a.sync();
      await b.sync();
      expect(b.store.word(one.w)!.srsLevel, 0);
      expect(b.store.logs, isEmpty);
      await a.sync();
      expect(a.store.logs, isEmpty);

      b.use().wipe();
      await b.sync();
      await a.sync();
      expect(a.store.words, isEmpty);
      expect(a.store.lists, isEmpty);
      expect(server.terms, isEmpty);
    });

    test('匯入備份檔不刪東西；拿回刪掉的字和進度，同步後還在', () async {
      final (_, a, b) = await pair();
      a.use().word(one.w)!
        ..srsLevel = 3
        ..lastReviewed = DateTime.now().subtract(const Duration(days: 1))
        ..addedAt = DateTime.now().subtract(const Duration(days: 2));
      a.store.addLog(
        ReviewLog(
          term: one.w,
          date: DateTime.now().subtract(const Duration(days: 1)),
          result: 2,
          wasNew: false,
        ),
      );
      final file = jsonEncode(a.store.fullBackup());
      a.store.wipe();
      await a.sync();
      await b.sync();
      expect(b.store.words, isEmpty);

      a.use().restore(AppStore.parseFile(file));
      expect(a.store.words, hasLength(2));
      await a.sync();
      await b.sync();
      for (final phone in [a, b]) {
        phone.use();
        expect(phone.store.word(one.w)!.srsLevel, 3);
        expect(phone.store.word(one.w)!.favorite, isTrue);
        expect(phone.store.logs, hasLength(1));
        expect(phone.store.lists.single.name, '期中考');
        expect(phone.store.words, hasLength(2));
      }

      // 檔案裡的刪除紀錄不會讓匯入刪掉東西
      a.use().remove(a.store.word(two.w)!);
      final withRemoval = jsonEncode(a.store.fullBackup());
      b.use().restore(AppStore.parseFile(withRemoval));
      expect(b.store.words, hasLength(2));
    });

    test('換別的帳號登入或刪帳號，之前的刪除紀錄不帶過去', () async {
      final (_, a, _) = await pair();
      a.use().remove(a.store.word(one.w)!);
      expect(a.store.removed, isNotEmpty);
      a.cloud.handle(_link(user: 'user-1'));
      expect(a.store.removed, isNotEmpty);
      a.cloud.handle(_link(user: 'user-2'));
      expect(a.store.removed, isEmpty);
      expect(a.cloud.lastSync, isNull);

      a.store.remove(a.store.word(two.w)!);
      await a.cloud.deleteAccount();
      expect(a.store.removed, isEmpty);
      expect(a.store.changes, isEmpty);
    });

    test('沒登入時刪的字，第一次登入不會把帳號裡的刪掉', () async {
      final (server, _, _) = await pair();
      final c = _Phone(server);
      c.use();
      c.store.recordsOwner = null;
      Cloud.resetForTest(MockClient(server.handle), _MemoryVault());
      c.store.remove(c.store.add(one)!);
      Cloud.shared.handle(_link());
      await Cloud.shared.sync();
      expect(c.store.word(one.w), isNotNull);
      expect(server.terms, hasLength(2));
    });
  });
}
