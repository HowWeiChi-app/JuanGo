import 'package:flutter_test/flutter_test.dart';
import 'package:juango/app_update.dart';
import 'package:juango/whats_new.dart';

void main() {
  test('先比版號再比 build', () {
    expect(AppUpdate.isNewer('1.1.0', 1, '1.0.0', 14), isTrue);
    expect(AppUpdate.isNewer('1.0.0', 15, '1.0.0', 14), isTrue);
    expect(AppUpdate.isNewer('1.0.0', 14, '1.0.0', 14), isFalse);
    expect(AppUpdate.isNewer('0.2.2', 18, '1.0.0', 2), isFalse);
    expect(AppUpdate.isNewer('1.10.0', 1, '1.9.0', 99), isTrue);
  });

  test('本次更新內容：只列沒看過、而且已發的項目', () {
    WhatsNew.items = const [
      WhatsNewItem(1, '1.1.0', 'sparkles', '甲', ''),
      WhatsNewItem(6, '1.1.0', 'sparkles', '乙', ''),
      WhatsNewItem(14, '1.0.0', 'sparkles', '丙', ''),
      WhatsNewItem(1, '9.0.0', 'sparkles', '還沒發', ''),
    ];
    expect(WhatsNew.since('1.1.0 6'), isEmpty);
    expect(WhatsNew.since('1.0.0 14').map((i) => i.title), ['甲', '乙']);
    expect(WhatsNew.since('').length, 3);
  });
}
