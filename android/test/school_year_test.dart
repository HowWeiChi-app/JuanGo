// 每年 8 月初，單字程度自動提高一級
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/settings.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpData);

  final july = DateTime(2027, 7, 31, 23, 59), august = DateTime(2027, 8);

  Future<AppSettings> start(String level) async {
    await resetState(onboarded: true);
    final s = AppSettings.shared..update((x) => x.level = level);
    s.levelYear = 0;
    // 第一次只記下現在的學年
    expect(s.raiseLevelForNewYear(DateTime(2026, 12, 22)), isNull);
    expect((s.level, s.levelYear), (level, 2026));
    return s;
  }

  test('8 月 1 日才升，一年只升一次', () async {
    final s = await start('3');
    expect(s.raiseLevelForNewYear(july), isNull);
    expect(s.raiseLevelForNewYear(august), '4');
    expect(s.raiseLevelForNewYear(DateTime(2027, 8, 2)), isNull);
    expect(s.raiseLevelForNewYear(DateTime(2028, 2)), isNull);
    expect(s.level, '4');
    // 升完自己改回來，同一年不會再升
    s.update((x) => x.level = '3');
    expect(s.raiseLevelForNewYear(DateTime(2028, 7)), isNull);
    expect(s.level, '3');
    // 兩年沒打開：補兩級
    expect(s.raiseLevelForNewYear(DateTime(2029, 9)), '5');
  });

  test('第 6 級不再往上，也不跳通知', () async {
    final s = await start('6');
    expect(s.raiseLevelForNewYear(august), isNull);
    expect(s.level, '6');
  });

  test('升過級的雲端備份套用到另一支手機，不會再升一次', () async {
    final s = await start('3');
    s.raiseLevelForNewYear(august);
    final backup = s.backupValues;
    final other = await start('3');
    other.applyBackup(backup);
    expect(other.raiseLevelForNewYear(DateTime(2027, 9)), isNull);
    expect(other.level, '4');
    // 舊版 App 的備份沒有學年：程度照備份，不重算
    other.applyBackup({...backup, 'level': '2'}..remove('levelYear'));
    expect(other.raiseLevelForNewYear(DateTime(2027, 9)), isNull);
    expect(other.level, '2');
  });
}
