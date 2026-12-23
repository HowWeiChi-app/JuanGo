import 'package:flutter_test/flutter_test.dart';
import 'package:juango/app_update.dart';
import 'package:juango/whats_new.dart';
import 'package:juango/word_report.dart';

void main() {
  test('先比版號再比 build', () {
    expect(AppUpdate.isNewer('1.1.0', 1, '1.0.0', 14), isTrue);
    expect(AppUpdate.isNewer('1.0.0', 15, '1.0.0', 14), isTrue);
    expect(AppUpdate.isNewer('1.0.0', 14, '1.0.0', 14), isFalse);
    expect(AppUpdate.isNewer('0.2.2', 18, '1.0.0', 2), isFalse);
    expect(AppUpdate.isNewer('1.10.0', 1, '1.9.0', 99), isTrue);
  });

  test('新版檢查：從 Supabase 列表挑比這支 App 新、最新的 android 安裝檔', () {
    final cur = appVersion;
    final rows = <dynamic>[
      {'version': '0.0.1', 'build': 99, 'notes': '舊', 'url': 'https://x/a.apk'},
      {
        'version': '9.0.0',
        'build': 1,
        'notes': '不是 https',
        'url': 'http://x/b.apk',
      },
      {'version': '9.0.0', 'build': 2, 'notes': '新', 'url': 'https://x/c.apk'},
      {
        'version': '9.0.0',
        'build': 1,
        'notes': '較舊的 9.0.0',
        'url': 'https://x/d.apk',
      },
      'not a map',
    ];
    expect(AppUpdate.newest(rows)?['notes'], '新');
    expect(AppUpdate.newest([rows[0], rows[1]]), isNull);
    expect(
      AppUpdate.newest([
        {'version': cur, 'build': appBuild, 'url': 'https://x/e.apk'},
      ]),
      isNull,
      reason: '同版本同 build 不算新',
    );
  });

  test('Play 版一天只提醒一次', () {
    final now = DateTime(2026, 12, 23, 22);
    expect(AppUpdate.dueToday(null, now), isTrue);
    expect(AppUpdate.dueToday('2026-12-23', now), isFalse);
    expect(AppUpdate.dueToday('2026-12-23', DateTime(2026, 12, 24)), isTrue);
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
