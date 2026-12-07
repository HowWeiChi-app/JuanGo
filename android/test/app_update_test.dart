import 'package:flutter_test/flutter_test.dart';
import 'package:juango/app_update.dart';

void main() {
  test('先比版號再比 build', () {
    expect(AppUpdate.isNewer('1.1.0', 1, '1.0.0', 14), isTrue);
    expect(AppUpdate.isNewer('1.0.0', 15, '1.0.0', 14), isTrue);
    expect(AppUpdate.isNewer('1.0.0', 14, '1.0.0', 14), isFalse);
    expect(AppUpdate.isNewer('0.2.2', 18, '1.0.0', 2), isFalse);
    expect(AppUpdate.isNewer('1.10.0', 1, '1.9.0', 99), isTrue);
  });
}
