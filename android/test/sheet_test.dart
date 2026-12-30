import 'package:flutter_test/flutter_test.dart';
import 'package:juango/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// 兩段高度的底部頁面：小橫條往上拉變全高，往下拉關閉
void main() {
  testWidgets('expandable sheet grows, then closes', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    const key = Key('body');
    presentSheet<void>(
      ctx,
      (_) => const SizedBox.expand(key: key),
      height: 300,
      expandable: true,
    );
    await t.pumpAndSettle();
    final small = t.getSize(find.byKey(key)).height;
    final handle = find.bySemanticsLabel('展開');
    await t.drag(handle, const Offset(0, -250));
    await t.pumpAndSettle();
    expect(t.getSize(find.byKey(key)).height, greaterThan(small + 100));
    await t.drag(find.bySemanticsLabel('縮小'), const Offset(0, 520));
    await t.pumpAndSettle();
    expect(find.byKey(key), findsNothing);
  });
}
