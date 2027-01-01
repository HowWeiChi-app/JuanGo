// 還沒登入就打開群組邀請連結：要說登入後再打開一次連結，也要能關掉這頁。

import 'package:flutter_test/flutter_test.dart';
import 'package:juango/friends.dart';
import 'package:juango/theme.dart';
import 'package:juango/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpData);
  setUp(() => resetState(onboarded: true));

  for (final (code, text) in [
    (null, '登入後即可新增好友、查看好友積分榜，並與群組共用單字清單。'),
    ('K7Q3P9XM', '請先到「我的 › 設定」登入，再打開一次邀請連結加入群組。'),
  ]) {
    testWidgets('好友頁沒登入的說明（群組代碼 $code）', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: FriendsPage(groupCode: code),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(text), findsOneWidget);
      expect(tester.widget<NavPage>(find.byType(NavPage)).close, code != null);
    });
  }
}
