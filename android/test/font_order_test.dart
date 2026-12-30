import 'package:flutter_test/flutter_test.dart';
import 'package:juango/settings.dart';

// 字體順序和 iOS（main110 的 FontOrder）相同：新順序 系統、手札、襯線、等寬、圓體；
// 舊索引經過 fromOld 對調 1 和 4，而且對調兩次會回到原值。
void main() {
  test('版本號和 iOS FontOrder.version 相同（2）', () {
    expect(fontStyleOrderVersion, 2);
  });

  test('舊索引對調 1 和 4，其餘不動', () {
    expect(fontStyleFromOld(0), 0);
    expect(fontStyleFromOld(1), 4);
    expect(fontStyleFromOld(2), 2);
    expect(fontStyleFromOld(3), 3);
    expect(fontStyleFromOld(4), 1);
    expect(fontStyleFromOld(9), 0);
  });

  test('對調兩次是恆等', () {
    for (final i in [0, 1, 2, 3, 4]) {
      expect(fontStyleFromOld(fontStyleFromOld(i)), i);
    }
  });
}
