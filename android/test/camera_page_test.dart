import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/camera_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> open(
    WidgetTester t,
    Future<List<CameraDescription>> Function() cameras,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Material(child: CameraPage(cameras: cameras)),
      ),
    );
    await t.pump();
  }

  testWidgets('沒有相機：說明改用相簿', (t) async {
    await open(t, () async => []);
    expect(find.textContaining('從相簿選取照片'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('相機服務沒有回應：先顯示開啟中，逾時後說明', (t) async {
    await open(t, () => Completer<List<CameraDescription>>().future);
    expect(find.text('正在開啟相機…'), findsOneWidget);
    await t.pump(const Duration(seconds: 9));
    expect(find.textContaining('無法開啟相機'), findsOneWidget);
  });

  testWidgets('拒絕權限：說明去哪裡打開', (t) async {
    await open(t, () async => throw CameraException('CameraAccessDenied', ''));
    expect(find.textContaining('未允許使用相機'), findsOneWidget);
    expect(find.bySemanticsLabel('關閉'), findsOneWidget);
  });
}
