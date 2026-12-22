// 好友積分榜、群組、房間邀請、課本單字投稿、分享期限：用假的伺服器走一遍，
// 小螢幕和大螢幕都不能爆版。加 --dart-define=SHOTS=資料夾 會輸出截圖。
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:juango/battle.dart';
import 'package:juango/book_words.dart';
import 'package:juango/cloud.dart';
import 'package:juango/friends.dart';
import 'package:juango/groups.dart';
import 'package:juango/settings.dart';
import 'package:juango/sheets.dart';
import 'package:juango/store.dart';
import 'package:juango/theme.dart';
import 'package:juango/word_quota.dart' show appNavigator;
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

const _shots = String.fromEnvironment('SHOTS');
final _root = GlobalKey();

class _Vault implements CloudVault {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String? v) async => value = v;
}

Map<String, dynamic> _side(
  String name,
  String pid,
  int rating, [
  Map<String, dynamic> more = const {},
]) => {
  'name': name,
  'pid': pid,
  'rating': rating,
  'tier': 3,
  'tier_name': '至尊星耀',
  ...more,
};

final _friends = [
  _side('柚子', 'p1', 1342, {'status': 'online', 'room': null}),
  _side('單字狂人', 'p2', 1684, {'status': 'playing', 'room': null}),
  _side('小海', 'p3', 1100, {'status': 'offline', 'room': null}),
  _side('阿光', 'p4', 1250, {'status': 'online', 'room': 'AB12'}),
];

final _me = _side('我自己', 'me1', 1342, {'wins': 12, 'losses': 8, 'draws': 1});

/// 每個 rpc 的回覆；沒寫的當作伺服器還沒有這個函式
Future<List<(String, Map<String, dynamic>)>> _server(
  Map<String, Object? Function(Map<String, dynamic>)> on,
) async {
  final calls = <(String, Map<String, dynamic>)>[];
  final claims = base64Url
      .encode(utf8.encode(jsonEncode({'sub': 'u1', 'email': 'a@example.com'})))
      .replaceAll('=', '');
  Cloud.resetForTest(
    MockClient((req) async {
      final name = req.url.pathSegments.last;
      final body = req.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(req.body) as Map<String, dynamic>;
      calls.add((name, body));
      final f = on[name];
      if (f == null) {
        return http.Response(
          jsonEncode({'message': 'Could not find the function public.$name'}),
          404,
        );
      }
      final r = f(body);
      if (r is Exception) {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({'message': '$r'.replaceFirst('Exception: ', '')}),
          ),
          400,
        );
      }
      return http.Response.bytes(utf8.encode(jsonEncode(r)), 200);
    }),
    _Vault(),
  );
  Cloud.shared.handle(
    Uri.parse(
      'juango://login-callback#access_token=x.$claims.y&refresh_token=r&expires_in=3600',
    ),
  );
  return calls;
}

extension on WidgetTester {
  Future<void> settle([int ms = 600]) async {
    for (var i = 0; i < 4; i++) {
      await pump(Duration(milliseconds: ms ~/ 4));
    }
  }

  Future<void> open(Widget page, Size size) async {
    view.physicalSize = size * 3;
    view.devicePixelRatio = 3;
    addTearDown(view.reset);
    if (_shots.isNotEmpty) {
      await runAsync(() async {
        for (final f in ['Roboto', 'monospace']) {
          final bytes = File(
            '/System/Library/Fonts/Supplemental/Arial Unicode.ttf',
          ).readAsBytesSync();
          await (FontLoader(
            f,
          )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
        }
      });
    }
    await pumpWidget(
      RepaintBoundary(
        key: _root,
        child: MaterialApp(
          navigatorKey: appNavigator,
          theme: ThemeData(fontFamily: 'Roboto'),
          home: Builder(
            builder: (c) => Material(color: Palette.of(c).bg, child: page),
          ),
        ),
      ),
    );
    await settle();
  }

  Future<void> tapText(String s) async {
    final f = find.text(s).last;
    await ensureVisible(f);
    await pump();
    await tap(f);
    await settle();
  }

  Future<void> shot(String name) async {
    expect(takeException(), isNull);
    if (_shots.isEmpty) return;
    await runAsync(() async {
      final image =
          await (_root.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/social_$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Future<void> close() async {
    await pumpWidget(const SizedBox());
    await pump(const Duration(seconds: 1));
  }
}

void main() {
  setUpAll(setUpData);
  setUp(() async {
    await resetState(onboarded: true);
    Groups.shared.seed(null);
  });

  test('積分榜：分數高的在前，同分同名次', () {
    final r = ranked([
      for (final f in [..._friends, _me]) BattleSide(f),
    ]);
    expect(r.map((x) => (x.rank, x.side.name)), [
      (1, '單字狂人'),
      (2, '柚子'),
      (2, '我自己'),
      (4, '阿光'),
      (5, '小海'),
    ]);
  });

  test('不在線上或對戰中不能邀請；舊伺服器沒有狀態時不擋', () {
    bool can(String? s) => Friend(_side('a', 'b', 1, {'status': s})).canInvite;
    expect(
      [can('online'), can('playing'), can('offline'), can(null)],
      [true, false, false, true],
    );
  });

  test('邀請：對方的回覆會更新，失敗退回原本的狀態', () async {
    var fail = false;
    var status = 'seen';
    await _server({
      'battle_room_invite': (_) => fail ? Exception('好友目前不在線上，無法邀請') : null,
      'battle_room_invites': (_) => [
        {'pid': 'p1', 'status': status},
      ],
    });
    final m = BattleModel(level: '4')
      ..roomMatch = 'r1'
      ..roomHost = true;
    await m.invite('p1');
    expect(m.invites['p1'], 'sent');
    expect(m.justInvited('p1'), isTrue);
    await m.loadInvites();
    expect(m.invites['p1'], 'seen');
    status = 'declined';
    await m.loadInvites();
    expect(m.invites['p1'], 'declined');
    fail = true;
    await m.invite('p1');
    expect(m.invites['p1'], 'declined');
    expect(m.error, '好友目前不在線上，無法邀請');
    expect(m.justInvited('p1'), isFalse);
    m.dispose();
  });

  test('共用的單字做成清單檔：字典有的補齊，沒有的照傳來的內容', () {
    final f = SharedWord.file('龍騰 L2', const [
      SharedWord('harbor', 'n.', ['港口']),
      SharedWord('zzyzx road', 'phr.', ['某條路']),
    ]);
    AppStore.shared.restore(f);
    final s = AppStore.shared;
    expect(s.word('harbor')?.meanings, ['港口']);
    expect(s.word('harbor')?.cefr, isNot('—'));
    expect(s.word('zzyzx road')?.meanings, ['某條路']);
    final list = s.lists.singleWhere((l) => l.name == '龍騰 L2');
    expect(s.wordsIn(list).length, 2);
  });

  for (final size in const [Size(320, 568), Size(412, 892)]) {
    final tag = '${size.width.toInt()}';

    testWidgets('好友頁的個人資料卡可以改名（$tag）', (t) async {
      final calls = await _server({
        'battle_me': (_) => _me,
        'battle_friend_list': (_) => _friends,
        'battle_set_name': (a) => a['p_name'] == '柚子'
            ? Exception('這個名稱已經有人使用')
            : {..._me, 'name': a['p_name']},
      });
      await t.open(const FriendsPage(), size);
      await t.tap(find.bySemanticsLabel('修改對戰名稱'));
      await t.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(RenamePage),
        matching: find.byType(EditableText),
      );
      await t.enterText(field, '柚子');
      await t.tap(find.bySemanticsLabel('確認'));
      await t.settle();
      expect(find.text('這個名稱已經有人使用'), findsOneWidget);
      await t.enterText(field, '王熊熊');
      await t.tap(find.bySemanticsLabel('確認'));
      await t.settle();
      expect(find.byType(RenamePage), findsNothing);
      expect(find.text('王熊熊'), findsOneWidget);
      expect(find.text('王熊熊（您）'), findsOneWidget);
      expect(calls.where((c) => c.$1 == 'battle_set_name').last.$2, {
        'p_name': '王熊熊',
        'p_level': null,
      });
      await t.close();
    });

    testWidgets('好友與群組（$tag）', (t) async {
      final calls = await _server({
        'battle_me': (_) => _me,
        'battle_friend_list': (_) => _friends,
        'battle_remove_friend': (_) => null,
      });
      await t.open(const FriendsPage(), size);
      expect(find.text('好友積分榜'), findsOneWidget);
      expect(find.text('我自己（您）'), findsOneWidget);
      expect(find.textContaining('在房間等待'), findsOneWidget);
      await t.shot('friends_$tag');
      await t.tapText('柚子');
      expect(find.text('加入房間'), findsNothing);
      await t.tapText('刪除好友');
      await t.tapText('刪除');
      expect(calls.where((c) => c.$1 == 'battle_remove_friend').single.$2, {
        'p_pid': 'p1',
      });
      await t.close();
    });

    testWidgets('群組：建立、積分榜、共同清單（$tag）', (t) async {
      seedWords();
      var groups = <Map<String, dynamic>>[];
      final calls = await _server({
        'group_mine': (_) => groups,
        'group_create': (b) {
          groups = [
            {
              'id': 'g1',
              'name': b['p_name'],
              'code': 'K7Q3P9XM',
              'owner': true,
              'members': [
                {..._me, 'owner': true, 'me': true},
                {..._friends[1], 'owner': false, 'me': false},
              ],
              'lists': [
                {'id': 5, 'name': '第一次段考', 'count': 2},
              ],
            },
          ];
          return 'g1';
        },
        'group_list_words': (_) => [
          {
            'w': 'harbor',
            'pos': 'n.',
            'zh': ['港口'],
          },
          {'w': 'dawn', 'pos': '', 'zh': <String>[]},
        ],
        'group_words_add': (b) => (b['p_words'] as List).length,
      });
      await t.open(const GroupsPage(), size);
      expect(find.text('尚未加入任何群組。'), findsOneWidget);
      await t.tapText('建立群組');
      await t.enterText(find.byType(EditableText).last, '二年三班');
      await t.pump();
      await t.tapText('建立');
      expect(find.text('K7Q3-P9XM'), findsOneWidget);
      await t.shot('group_$tag');
      await t.tapText('第一次段考');
      expect(find.text('harbor'), findsOneWidget);
      await t.shot('group_list_$tag');
      await t.tap(find.bySemanticsLabel('加入單字'));
      await t.settle();
      await t.tapText('從我的清單加入');
      await t.tapText('我的單字');
      final sent = calls.lastWhere((c) => c.$1 == 'group_words_add').$2;
      expect(sent['p_list'], 5);
      expect((sent['p_words'] as List).first, contains('zh'));
      expect(find.textContaining('已加入'), findsOneWidget);
      await t.tapText('好');
      await t.close();
    });

    testWidgets('伺服器還沒開通時說清楚（$tag）', (t) async {
      await _server(const {});
      await t.open(const GroupsPage(), size);
      expect(find.text('此功能尚未開通'), findsOneWidget);
      await t.close();
    });

    testWidgets('課本單字：搜尋、我的投稿、送出（$tag）', (t) async {
      seedWords();
      final calls = await _server({
        'book_search': (_) => [
          {
            'id': 1,
            'publisher': '龍騰',
            'book': '高中英文 第三冊',
            'lesson': '第 2 課',
            'word_count': 24,
          },
        ],
        'book_submissions_mine': (_) => [
          {
            'id': 2,
            'publisher': '',
            'book': '高中英文 第三冊',
            'lesson': '第 4 課',
            'word_count': 18,
            'status': 'rejected',
            'note': '第 3 個字的中文有誤',
          },
        ],
        'book_words': (_) => [
          {
            'w': 'harbor',
            'pos': 'n.',
            'zh': ['港口'],
          },
        ],
        'book_submit': (_) => 3,
      });
      await t.open(const BookWordsPage(), size);
      expect(find.textContaining('未通過'), findsOneWidget);
      await t.shot('books_$tag');
      await t.tapText('高中英文 第三冊・第 2 課');
      expect(find.text('存到我的字庫（1 個）'), findsOneWidget);
      await t.shot('book_$tag');
      appNavigator.currentState!.pop();
      await t.settle();
      await t.tapText('投稿課本單字');
      await t.tapText('我的單字');
      await t.enterText(find.byType(EditableText).first, '高中英文 第三冊');
      await t.enterText(find.byType(EditableText).at(1), '第 5 課');
      await t.pump();
      await t.shot('book_submit_$tag');
      await t.tapText('送出 10 個單字');
      final sent = calls.lastWhere((c) => c.$1 == 'book_submit').$2;
      expect(sent['p_lesson'], '第 5 課');
      expect((sent['p_words'] as List).length, 10);
      expect((sent['p_words'] as List).first.keys, {'w', 'pos', 'zh'});
      expect(find.text('已送出投稿'), findsOneWidget);
      await t.tapText('好');
      await t.close();
    });

    testWidgets('課本單字：投稿時當場加入單字（$tag）', (t) async {
      seedWords();
      await _server({
        'book_search': (_) => const [],
        'book_submissions_mine': (_) => const [],
      });
      final store = AppStore.shared;
      final lists = store.lists.length;
      await t.open(const BookWordsPage(), size);
      await t.tapText('投稿課本單字');
      expect(find.text('立即加入'), findsOneWidget);
      for (final way in ['輸入單字', '拍照掃描', '從相簿選取照片', '匯入檔案', '輸入分享代碼']) {
        expect(find.text(way), findsOneWidget);
      }
      await t.shot('book_pick_$tag');
      // 打開又取消：不留下空清單
      await t.tapText('輸入單字');
      await t.tapText('取消');
      expect(store.lists.length, lists);
      // 新的字、字庫原本就有的字都放進同一個清單
      final old = store.words.first.term;
      for (final w in ['harbor', old]) {
        await t.tapText('輸入單字');
        await t.enterText(find.byType(TextField).last, w);
        await t.settle();
        await t.tapText('查詢');
        if (w != old) await t.tapText('加入「${BookWords.quickList}」');
      }
      final list = store.lists.singleWhere(
        (l) => l.name == BookWords.quickList,
      );
      expect({for (final w in store.wordsIn(list)) w.term}, {'harbor', old});
      await t.drag(find.text('匯入檔案'), const Offset(0, 600));
      await t.settle();
      expect(find.text('投稿剛加入的 2 個單字'), findsOneWidget);
      await t.shot('book_pick_added_$tag');
      await t.tapText('投稿剛加入的 2 個單字');
      expect(find.byType(BookSubmitPage), findsOneWidget);
      await t.shot('book_pick_submit_$tag');
      await t.close();
    });

    testWidgets('課本單字：免費版存 1 課，自己投稿的不算（$tag）', (t) async {
      await _server({
        'book_words': (_) => [
          {
            'w': 'harbor',
            'pos': 'n.',
            'zh': ['港口'],
          },
        ],
      });
      BookSubmission book(int id) =>
          BookSubmission({'id': id, 'book': '高中英文 第三冊', 'lesson': '第 $id 課'});
      const locked = '免費版可存 1 課，升級 Pro 即不限課數。';
      await t.open(BookSubmissionPage(book: book(1)), size);
      expect(find.text(locked), findsNothing);
      await t.tapText('存到我的字庫（1 個）');
      await t.tapText('取消');
      expect(await BookWords.canSave(2), isTrue, reason: '按了取消不算用掉');
      await t.tapText('存到我的字庫（1 個）');
      await t.tapText('加入清單');
      await t.settle();
      expect(await BookWords.canSave(1), isTrue, reason: '存過的那一課可以再存');
      expect(await BookWords.canSave(2), isFalse);
      await t.close();
      await t.open(BookSubmissionPage(book: book(2)), size);
      expect(find.text(locked), findsOneWidget);
      await t.shot('book_locked_$tag');
      await t.close();
      await t.open(BookSubmissionPage(book: book(3), mine: true), size);
      expect(find.text(locked), findsNothing);
      await t.close();
    });

    testWidgets('分享期限：快速選和滾輪（$tag）', (t) async {
      int? got;
      await t.open(const SizedBox(), size);
      showShareHours(appNavigator.currentContext!, (h) => got = h);
      await t.settle();
      expect(find.text('分享 3 天'), findsOneWidget);
      await t.shot('hours_$tag');
      await t.tapText('6 小時');
      expect(find.text('分享 6 小時'), findsOneWidget);
      await t.tapText('分享 6 小時');
      expect(got, 6);
      expect(AppSettings.shared.shareHours, 6);
      await t.close();
    });

    testWidgets('房間：線上狀態和邀請進度（$tag）', (t) async {
      await _server(const {});
      final m = BattleModel(level: '4')..demo('room');
      m.invites['d2'] = 'declined';
      await t.open(BattlePage(model: m), size);
      await t.scrollUntilVisible(
        find.text('再次邀請'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('已拒絕'), findsOneWidget);
      expect(find.text('離線'), findsOneWidget);
      await t.shot('room_$tag');
      await t.tapText('再次邀請');
      expect(m.invites['d2'], 'sent');
      expect(find.text('已邀請'), findsOneWidget);
      await t.close();
    });
  }
}
