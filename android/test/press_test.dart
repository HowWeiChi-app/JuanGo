import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/ink.dart';
import 'package:juango/widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late int buzz;
  setUp(() {
    buzz = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (c) async {
          if (c.method == 'HapticFeedback.vibrate') buzz++;
          return null;
        });
  });

  Future<List<Offset>> show(WidgetTester t, {VoidCallback? onTap}) async {
    final shifts = <Offset>[];
    await t.pumpWidget(
      MaterialApp(
        home: ListView(
          children: [
            Tap(
              onTap: onTap,
              card: (shift) {
                shifts.add(shift);
                return const SizedBox(height: 60, child: Text('卡片'));
              },
            ),
            Tap(
              onTap: onTap,
              child: const SizedBox(height: 60, child: Text('列')),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    return shifts;
  }

  double opacityOf(WidgetTester t, String s) => t
      .widget<AnimatedOpacity>(
        find
            .ancestor(of: find.text(s), matching: find.byType(AnimatedOpacity))
            .first,
      )
      .opacity;

  testWidgets('墨線卡片按下時變淡、陰影收起，放開回復，點一下只震一次', (t) async {
    var taps = 0;
    final shifts = await show(t, onTap: () => taps++);
    final rest = t.getTopLeft(find.text('卡片'));
    final g = await t.startGesture(t.getCenter(find.text('卡片')));
    await t.pump(const Duration(milliseconds: 120));
    await t.pump(const Duration(milliseconds: 200));
    expect(opacityOf(t, '卡片'), .72);
    expect(shifts.last, Offset.zero);
    expect(t.getTopLeft(find.text('卡片')) - rest, inkShift);
    await g.up();
    await t.pump(const Duration(milliseconds: 200));
    await t.pump(const Duration(milliseconds: 200));
    expect(opacityOf(t, '卡片'), 1);
    expect(shifts.last, inkShift);
    expect(t.getTopLeft(find.text('卡片')), rest);
    expect((taps, buzz), (1, 1));
  });

  testWidgets('清單列按下時變淡；從列上開始捲動不會震', (t) async {
    await show(t, onTap: () {});
    final g = await t.startGesture(t.getCenter(find.text('列')));
    await t.pump(const Duration(milliseconds: 150));
    expect(opacityOf(t, '列'), .72);
    await g.moveBy(const Offset(0, -80));
    await t.pump(const Duration(milliseconds: 200));
    await g.up();
    await t.pumpAndSettle();
    expect(opacityOf(t, '列'), 1);
    expect(buzz, 0);
  });
}
