// 段位頁的「賽季重置」：賽季剩 30 天以內才顯示，用台北日期算。
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/battle.dart';

void main() {
  test('賽季最後一天前 30 天開始顯示', () {
    final end = DateTime.parse('2027-03-31');
    expect(seasonResetSoon(end, DateTime.utc(2027, 1, 1)), isFalse);
    // 台北 2/28 23:59（剩 31 天）與 3/1 00:00（剩 30 天）
    expect(seasonResetSoon(end, DateTime.utc(2027, 2, 28, 15, 59)), isFalse);
    expect(seasonResetSoon(end, DateTime.utc(2027, 2, 28, 16)), isTrue);
    expect(seasonResetSoon(end, DateTime.utc(2027, 3, 31)), isTrue);
    expect(seasonResetSoon(null, DateTime.utc(2027, 3, 31)), isFalse);
  });
}
