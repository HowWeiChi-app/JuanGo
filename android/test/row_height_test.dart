// 照 iOS 的尺寸：單列卡片（按鈕、提示文字）都是 56，搜尋框 48
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:juango/book_words.dart';
import 'package:juango/cloud.dart';
import 'package:juango/ink.dart';
import 'package:juango/theme.dart';
import 'package:juango/widgets.dart';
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

  testWidgets('課本單字：投稿和提示兩張卡片一樣高，尺寸和 iOS 相同', (t) async {
    t.view
      ..physicalSize = const Size(411, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() => resetState(onboarded: true));
    Cloud.resetForTest(
      MockClient(
        (_) async =>
            http.Response('{"message":"Could not find the function"}', 404),
      ),
      _Vault(),
    );
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const Material(child: BookWordsPage()),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    double height(Finder inside) => t
        .getSize(find.ancestor(of: inside, matching: find.byType(InkBox)).first)
        .height;
    // 外框下面多留 2 給硬陰影
    expect(height(find.text('投稿課本單字')), 56 + inkShiftY);
    expect(height(find.byType(NoteRow)), 56 + inkShiftY);
    expect(height(find.byType(TextField)), 48 + inkShiftY);
  });
}
