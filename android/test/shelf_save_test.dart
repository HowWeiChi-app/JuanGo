// 書架連續改很多次：每次存檔排隊寫，最後檔案裡是最新的內容，不會互相撞到。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/textbook.dart';

import 'harness.dart';

void main() {
  test('連續改名 20 次，檔案留下最後一次', () async {
    await setUpData();
    final dir = Directory.systemTemp.createTempSync().path;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir,
        );
    final shelf = Shelf.shared;
    final b = shelf.addBook('第 0 次', null);
    for (var i = 1; i <= 20; i++) {
      shelf.updateBook(b.id, '第 $i 次', null);
    }
    final f = File('$dir/textbook/shelf.json');
    String title() => f.existsSync()
        ? ((jsonDecode(f.readAsStringSync()) as Map)['books'] as List)
                  .first['title']
              as String
        : '';
    for (var i = 0; i < 100 && title() != '第 20 次'; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(title(), '第 20 次');
    expect(File('${f.path}.tmp').existsSync(), isFalse);
  });
}
