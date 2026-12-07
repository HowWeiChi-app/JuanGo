// 字庫戰爭的小元件：有護盾、有血量框時不會丟例外
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/theme.dart';
import 'package:juango/wordwar/ww_engine.dart';
import 'package:juango/wordwar/ww_widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('護盾與血量框能畫出來', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) {
        final p = Palette.of(c);
        final u = WWUnit(name: 'project', atk: 10, spd: 100, hp: 100);
        return Scaffold(
          body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 90, height: 82, child: wwShield(p, 25, wwToken(p, u, 70, hp: 40))),
              SizedBox(width: 90, height: 82, child: wwFoeToken(p, u, hp: 0, h: 62)),
            ]),
          ),
        );
      }),
    ));
    expect(tester(t), isNull);
  });
}

Object? tester(WidgetTester t) => t.takeException();
